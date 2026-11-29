#!/bin/sh
# Package a complete native bundle on the Debian/Ubuntu target architecture.
set -eu
bundle=$(realpath "$1")
version=$2
output=$3
dpkg --validate-version "$version"
test ! -e "$output"
for file in bin/paperclip-preview bin/paperclip-walletd lib/PaperclipLauncher/PaperclipLauncher lib/PaperclipJars/PaperclipJars lib/PaperclipTor/tor/tor; do
    test -x "$bundle/$file"
done
arch=$(dpkg --print-architecture)
case "$(LC_ALL=C readelf -h "$bundle/bin/paperclip-walletd" | sed -n 's/^ *Machine: *//p'):$arch" in
    'Advanced Micro Devices X86-64:amd64'|'AArch64:arm64') ;;
    *) echo "Bundle architecture does not match the build host" >&2; exit 1 ;;
esac
# A Nix-built ELF can run on the build host but fail immediately on Ubuntu.
daemon=$bundle/bin/paperclip-walletd
if LC_ALL=C readelf -lW "$daemon" | grep 'Requesting program interpreter' | grep -q '/nix/store/'; then
    echo "The wallet daemon requires the Nix store. Use the portable distribution daemon." >&2
    exit 1
fi
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
root=$stage/root
app=$root/usr/lib/paperclip-wallet
install -d -m 755 "$root/DEBIAN" "$app" "$root/usr/bin" "$root/usr/share/applications"
cp -a "$bundle/bin" "$bundle/lib" "$bundle/build-info.json" "$app/"
cat > "$root/usr/bin/paperclip-wallet" <<'LAUNCH'
#!/bin/sh
exec /usr/lib/paperclip-wallet/bin/paperclip-preview "$@"
LAUNCH
chmod 755 "$root/usr/bin/paperclip-wallet"
cat > "$root/usr/share/applications/paperclip-wallet.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Paperclip Wallet
Exec=paperclip-wallet
Terminal=false
Categories=Finance;
DESKTOP
cat > "$root/DEBIAN/control" <<CONTROL
Package: paperclip-wallet
Version: $version
Architecture: $arch
Maintainer: Paperclip Holdings LLC
Section: utils
Priority: optional
Depends: libc6, libgcc-s1, libstdc++6, libssl3t64 | libssl3, libsqlite3-0, libfontconfig1, libx11-6, libxext6, libxft2, libxss1, xdg-utils, ca-certificates
Description: Paperclip desktop XBT wallet with bundled Jars and Tor
CONTROL
dpkg-deb --root-owner-group -Zgzip -z1 --build "$root" "$stage/candidate.deb"
# Create the output only once the package is complete.
install -m 644 "$stage/candidate.deb" "$output"
