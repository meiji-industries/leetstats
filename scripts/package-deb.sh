#!/bin/sh
set -eu

if [ "$#" -ne 4 ]; then
    echo "Usage: $0 VERSION ARCH BINARY OUTPUT.deb" >&2
    exit 2
fi

version=$1
arch=$2
binary=$3
output=$4
case "$arch" in
    amd64|arm64) ;;
    *) echo "Unsupported Debian architecture: $arch" >&2; exit 2 ;;
esac
case "$version" in
    ''|*[!0-9.]*) echo "Expected a numeric release version" >&2; exit 2 ;;
esac

repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
package=$(mktemp -d)
trap 'rm -rf -- "$package"' EXIT
chmod 0755 "$package"
install -D -m 0755 "$binary" "$package/usr/bin/leetstats"
install -D -m 0644 "$repo/LICENSE" "$package/usr/share/doc/leetstats/copyright"
install -m 0644 "$repo/THIRD_PARTY_NOTICES" "$package/usr/share/doc/leetstats/THIRD_PARTY_NOTICES"
mkdir -p "$package/DEBIAN"
cat > "$package/DEBIAN/control" <<CONTROL
Package: leetstats
Version: $version
Architecture: $arch
Section: utils
Priority: optional
Maintainer: Meiji Industries <566793+adammeghji@users.noreply.github.com>
Homepage: https://github.com/meiji-industries/leetstats
Description: BBS-style system stats for terminal logins
 A compact status panel with load, disk, RAM, swap, and uptime.
CONTROL
dpkg-deb --root-owner-group --build "$package" "$output"
