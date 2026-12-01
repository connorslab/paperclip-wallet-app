"""Verify the two release image indexes against the native CI image configurations."""
import argparse
import gzip
import hashlib
import json
from pathlib import Path
import re
import tarfile
import zipfile


SOURCE = "981c78998c13874dfd21c19580180e228207e11c"
RELEASE_TAG = "v0.10.0-beta.2"
ARCHIVES = {
    "amd64": "4ce89681d73e5b2515c6fdcad2c9b7dfdb39bc49aebc14ea194a3622dcbfc14f",
    "arm64": "2ba3a9e4e57a20660b5b1f54cf39ffa8fc05bca4a791f559ac974dec200fa7b4",
}
IMAGES = {
    "wallet": ("v0.10.0-beta.2", "sha256:f09c9f1884f98c5443f7c3d97f7364bc0b0eeb2308a571b644ef225e3629bc69"),
    "jam": ("jam-v0.10.0-beta.2", "sha256:3ae6f754b1f221a2cd778328e338eb04af66744f65fd758a284946c42e3d840d"),
}
OCI_TAR_SHA256 = "5d7bf30fdb0a2e44dedc1de4821568021a208d273d65c889f6beb744089a47b6"


def digest(source):
    return hashlib.file_digest(source, "sha256").hexdigest()


def file_digest(path):
    with path.open("rb") as source:
        return digest(source)


def image_config_ids(path):
    with zipfile.ZipFile(path) as archive:
        rows = [row.split() for row in archive.read("IMAGE-IDS").decode("ascii").splitlines()]
    ids = {role: value for value, role in rows}
    assert len(rows) == 2 and set(ids) == set(IMAGES)
    assert all(re.fullmatch(r"sha256:[a-f0-9]{64}", value) for value in ids.values())
    return ids


def verify(oci_archive, export_root, destination):
    configs = {}
    for arch, expected in ARCHIVES.items():
        export = export_root / f"{arch}.zip"
        assert file_digest(export) == expected, "CI archive checksum mismatch"
        configs[arch] = image_config_ids(export)

    assert file_digest(oci_archive) == OCI_TAR_SHA256, "OCI transport checksum mismatch"
    destination.mkdir(mode=0o700)
    with tarfile.open(oci_archive, "r:") as archive:
        names = set()
        for member in archive:
            assert member.isfile() and member.name not in names
            assert member.name in ("oci-layout", "index.json") or re.fullmatch(r"blobs/sha256/[a-f0-9]{64}", member.name)
            names.add(member.name)
            archive.extract(member, destination, filter="data")

    assert json.loads((destination / "oci-layout").read_bytes()) == {"imageLayoutVersion": "1.0.0"}
    root = json.loads((destination / "index.json").read_bytes())
    descriptors = root["manifests"]
    tags = {d["annotations"]["org.opencontainers.image.ref.name"]: d for d in descriptors}
    assert len(descriptors) == 2 and set(tags) == {value[0] for value in IMAGES.values()}
    verified = set()

    def blob(descriptor):
        value = descriptor["digest"]
        assert re.fullmatch(r"sha256:[0-9a-f]{64}", value)
        path = destination / "blobs/sha256" / value[7:]
        assert path.stat().st_size == descriptor["size"]
        if path not in verified:
            assert file_digest(path) == value[7:], "OCI blob digest mismatch"
            verified.add(path)
        return path

    for role, (tag, expected_digest) in IMAGES.items():
        descriptor = tags[tag]
        assert descriptor["digest"] == expected_digest
        platforms = json.loads(blob(descriptor).read_bytes())["manifests"]
        assert len(platforms) == 2
        assert {p["platform"]["architecture"] for p in platforms} == set(ARCHIVES)
        for platform in platforms:
            arch = platform["platform"]["architecture"]
            assert platform["platform"]["os"] == "linux"
            manifest = json.loads(blob(platform).read_bytes())
            assert manifest["config"]["digest"] == configs[arch][role]
            config = json.loads(blob(manifest["config"]).read_bytes())
            assert config["config"]["Labels"]["org.opencontainers.image.revision"] == SOURCE
            assert (config["os"], config["architecture"]) == ("linux", arch)
            for compressed, original in zip(manifest["layers"], config["rootfs"]["diff_ids"], strict=True):
                with gzip.open(blob(compressed), "rb") as source:
                    assert "sha256:" + digest(source) == original, "Uncompressed filesystem layer mismatch"
    assert verified == set((destination / "blobs/sha256").iterdir()), "Unexpected OCI blobs"
    print("Verified both architectures, four native configurations and all filesystem layers.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("oci_archive", type=Path)
    parser.add_argument("export_root", type=Path)
    parser.add_argument("destination", type=Path)
    arguments = parser.parse_args()
    verify(arguments.oci_archive, arguments.export_root, arguments.destination)
