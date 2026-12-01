#!/usr/bin/env python3
"""Verify a signed Paperclip APK release and stage it in the private F-Droid repository."""
import argparse
from dataclasses import dataclass
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import ssl
import subprocess
import sys
import tempfile
import zipfile


APP = "xyz.paperclip.wallet.android"
URL = "https://ark.paperclip-xbt.xyz/fdroid/repo"
RELEASE_KEY = "AC121D21CE3BB408763DD608165128AF9E2F3216"
INDEX_CERT = "f75de5480ee003a815fc51acf296fba0fd9e54278ee4bdc6a407a43f66c905ca"
SOURCE = Path(__file__).resolve().parents[2]
SUPPORT = Path.home() / "Library/Application Support"
PASSWORD_ENV = "PAPERCLIP_FDROID_INDEX_PASSWORD"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read_command(args):
    return subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          check=True, text=True, stdin=subprocess.DEVNULL).stdout


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def cert_hash(pem):
    return hashlib.sha256(ssl.PEM_cert_to_DER_cert(pem)).hexdigest()


def cached_apks(repo):
    """Validate every APK name and reject links before assembling an upload inventory."""
    entries = {}
    require(not repo.is_symlink(), "Repository directory is a symbolic link.")
    for path in repo.rglob("*"):
        require(not path.is_symlink(), f"Unexpected symbolic link in the repository: {path.name}")
        if path.suffix.lower() == ".apk":
            match = re.fullmatch(rf"{re.escape(APP)}_([1-9][0-9]*)\.apk", path.name)
            require(match and path.parent == repo and path.is_file(), f"Unexpected APK path: {path.name}")
            entries[int(match[1])] = path
    return entries


@dataclass(frozen=True)
class Release:
    apk: Path
    digest: str
    version: str
    code: int
    cert: str

    @property
    def name(self):
        return f"{APP}_{self.code}.apk"


def verify_release(directory, build_tools):
    with tempfile.TemporaryDirectory(prefix="fdroid-release-", dir="/tmp") as scratch:
        scratch = Path(scratch)
        manifest = scratch / "SHA256SUMS"
        signature = scratch / "SHA256SUMS.asc"
        for target in (manifest, signature):
            shutil.copyfile(directory / target.name, target)
        gpg = ["gpg", "--no-options", "--batch", "--no-autostart", "--homedir", scratch]
        read_command([*gpg, "--import", SOURCE / "paperclip-release-signing-key.asc"])
        output = read_command([*gpg, "--status-fd", "1", "--verify", signature, manifest])
        signatures = [line.split() for line in output.splitlines() if line.startswith("[GNUPG:] VALIDSIG ")]
        require(len(signatures) == 1 and signatures[0][-1] == RELEASE_KEY,
                "Checksum signature must be from the Paperclip release key.")
        apk_rows = [line for line in manifest.read_text().splitlines() if line.endswith(".apk")]
    require(len(apk_rows) == 1, "Expected exactly one APK in the signed checksum manifest.")
    match = re.fullmatch(r"([0-9a-f]{64}) [ *](Paperclip-Wallet-[A-Za-z0-9._+-]+-android\.apk)", apk_rows[0])
    require(match, "Unexpected release APK filename or checksum format.")
    digest, name = match.groups()
    apk = directory / name
    require(sha256(apk) == digest, "APK differs from its signed release checksum.")
    cert = cert_hash((SOURCE / "deployment/signing/android-app.pem").read_text().strip())
    signature = read_command([build_tools / "apksigner", "verify", "--verbose", "--print-certs", apk])
    require(re.findall(r"^Signer #\d+ certificate SHA-256 digest: (\w+)$", signature, re.M) == [cert]
            and re.search(r"^Verified using v3 scheme.*: true$", signature, re.M),
            "APK must have the Paperclip app signature and verify with APK Signature Scheme v3.")
    info = read_command([build_tools / "aapt", "dump", "badging", apk])
    package = re.search(r"^package: name='([^']+)' versionCode='([1-9][0-9]*)' versionName='([^']+)'", info, re.M)
    require(package and package[1] == APP and "application-debuggable" not in info,
            "Expected a release APK for the Paperclip Android application ID.")
    return Release(apk, digest, package[3], int(package[2]), cert)


def verify_index(root, release):
    repo = root / "repo"
    retained = cached_apks(repo)
    jar = repo / "entry.jar"
    english = ["-J-Duser.language=en", "-J-Duser.country=US"]
    result = read_command(["jarsigner", *english, "-verify", "-verbose", jar])
    require("jar verified." in result and re.search(r"^sm\s+[^\n]+ entry\.json$", result, re.M),
            "The entry.json payload lacks a verified JAR signature.")
    output = read_command(["keytool", *english, "-printcert", "-rfc", "-jarfile", jar])
    certs = re.findall(r"-----BEGIN CERTIFICATE-----[\s\S]+?-----END CERTIFICATE-----", output)
    require(len(certs) == 1 and cert_hash(certs[0]) == INDEX_CERT, "Unexpected F-Droid index signing certificate.")
    with zipfile.ZipFile(jar) as archive:
        require(archive.namelist().count("entry.json") == 1, "Expected one signed index entry.")
        pointer = json.loads(archive.read("entry.json"))["index"]
    index = repo / "index-v2.json"
    require(pointer["name"] == "/index-v2.json" and pointer["size"] == index.stat().st_size
            and sha256(index) == pointer["sha256"], "Signed entry differs from index-v2.json.")
    data = json.loads(index.read_bytes())
    require(data["repo"]["address"] == URL, "The signed repository URL differs from the public feed.")
    require(set(data["packages"]) == {APP}, "Signed package IDs differ from the single-app repository.")
    versions = data["packages"][APP]["versions"]
    version = versions[release.digest]
    manifest = version["manifest"]
    apk = repo / release.name
    require(version["file"] == {"name": "/" + release.name, "size": apk.stat().st_size, "sha256": release.digest}
            and sha256(apk) == release.digest and manifest["versionCode"] == release.code
            and manifest["versionName"] == release.version and manifest["signer"]["sha256"] == [release.cert],
            "Signed index does not match the staged release APK.")
    indexed = {v["file"]["name"] for v in versions.values()}
    require(len(versions) == len(indexed) and indexed == {"/" + p.name for p in retained.values()},
            "Signed APK inventory differs from the local repository.")


def stage(root, release):
    repo = root / "repo"
    metadata = root / "metadata" / f"{APP}.yml"
    require((root / "config.yml").is_file() and repo.is_dir(), "Select the existing F-Droid repository.")
    with (root / ".stage.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        text = metadata.read_text()
        def field(key):
            values = re.findall(rf"^{key}:[ \t]*([^\n]+)$", text, re.M)
            require(len(values) == 1, f"Expected one {key} in app metadata.")
            return values[0].strip().strip("\"'")
        require(field("AllowedAPKSigningKeys") == release.cert, "Unexpected APK identity in app metadata.")
        current_code = int(field("CurrentVersionCode"))
        current_version = field("CurrentVersion")
        retained = cached_apks(repo)
        require(release.code >= max([current_code, *retained]), "Version code would roll back the repository.")
        apk = repo / release.name
        if release.code == current_code:
            require(release.version == current_version, "Version name changed for an existing version code.")
            fresh = not retained and not (repo / "entry.jar").exists()
            require(apk.exists() or fresh, "Current APK is missing from the repository cache.")
        if apk.exists():
            require(sha256(apk) == release.digest, "A different APK already uses this version code.")
        else:
            with tempfile.TemporaryDirectory(dir=repo) as scratch:
                copy = Path(scratch) / release.name
                shutil.copyfile(release.apk, copy)
                require(sha256(copy) == release.digest, "APK changed during staging.")
                copy.replace(apk)
        updated = re.sub(r"^CurrentVersion:.*$", lambda _: "CurrentVersion: " + json.dumps(release.version), text, flags=re.M)
        updated = re.sub(r"^CurrentVersionCode:.*$", f"CurrentVersionCode: {release.code}", updated, flags=re.M)
        if current_code != release.code:
            with tempfile.TemporaryDirectory(dir=metadata.parent) as scratch:
                new = Path(scratch) / metadata.name
                new.write_text(updated)
                new.replace(metadata)
        env = os.environ.copy()
        if not env.get(PASSWORD_ENV):
            helper = SUPPORT / "Paperclip Release Signing/keychain-helper"
            env[PASSWORD_ENV] = read_command([helper, "read", "fdroid-index"]).rstrip("\r\n")
        require(env.get(PASSWORD_ENV), "Missing F-Droid index password.")
        subprocess.run(["fdroid", "update"], cwd=root, env=env, check=True, stdin=subprocess.DEVNULL)
        require(all(old.is_file() for old in retained.values()), "An earlier APK was removed during index generation.")
        verify_index(root, release)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["check-release", "stage", "check-index"])
    parser.add_argument("release_directory", type=Path)
    parser.add_argument("--repo-dir", type=Path, default=SUPPORT / "Paperclip F-Droid")
    parser.add_argument("--build-tools", type=Path, help="Android SDK build-tools directory (default 36.0.0 in ANDROID_HOME)")
    parser.add_argument("--java-home", type=Path, help="Native JDK home (defaults to JAVA_HOME or PATH)")
    args = parser.parse_args()
    if args.java_home:
        os.environ["JAVA_HOME"] = str(args.java_home.resolve(strict=True))
    if os.environ.get("JAVA_HOME"):
        os.environ["PATH"] = str(Path(os.environ["JAVA_HOME"]) / "bin") + os.pathsep + os.environ.get("PATH", "")
    sdk = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT")
    require(args.build_tools or sdk, "Set ANDROID_HOME or supply --build-tools.")
    tools = args.build_tools or Path(sdk) / "build-tools/36.0.0"
    release = verify_release(args.release_directory.resolve(strict=True), tools)
    if args.action == "check-index":
        verify_index(args.repo_dir, release)
    elif args.action == "stage":
        stage(args.repo_dir, release)
    print(f"{args.action} passed for {release.name} ({release.version}), SHA-256 {release.digest}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError, zipfile.BadZipFile) as error:
        sys.exit(f"F-Droid staging failed: {error}")
