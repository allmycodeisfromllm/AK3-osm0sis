#!/bin/sh
# Pack a flashable zip for the Galaxy A55: ./pack.sh <path/to/Image or Image.gz> [output.zip]
# The kernel is shipped as a raw Image (the stock boot format) and the zip is built
# fresh from an explicit file list, so old zips or stray files never end up inside.
set -eu

[ $# -ge 1 ] || { echo "usage: $0 <Image|Image.gz> [output.zip]" >&2; exit 1; }
ak3=$(cd "$(dirname "$0")" && pwd)
kernel=$1

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT

if [ "$(od -An -tx1 -N2 "$kernel" | tr -d ' \n')" = 1f8b ]; then
  gzip -dc "$kernel" > "$stage/Image"
else
  cp "$kernel" "$stage/Image"
fi
# arm64 Image header carries the magic "ARMd" at offset 0x38
if [ "$(head -c 60 "$stage/Image" | tail -c 4 | tr -d '\000')" != ARMd ]; then
  echo "$kernel is not an arm64 kernel Image" >&2
  exit 1
fi
# the A55's modules are built for 6.1, this also catches the A13's 4.19 kernel
release=$(strings "$stage/Image" | grep -o 'Linux version [^ ]*' | head -n 1 | cut -d' ' -f3)
case $release in
  6.1.*) ;;
  *) echo "$kernel is Linux ${release:-(unknown version)}, the A55 needs a 6.1 kernel" >&2; exit 1;;
esac

out=${2:-A556B-$release-$(date +%Y%m%d-%H%M).zip}
case $out in /*) ;; *) out=$PWD/$out;; esac

cd "$ak3"
cp -R anykernel.sh version LICENSE META-INF tools "$stage/"
# The installer checks every file against this list before it flashes anything: Android's unzip
# ignores the checksums inside a zip, so a damaged kernel would go unnoticed.
sums=$(cd "$stage" && find * ! -type d -exec sha256sum {} +)
echo "$sums" > "$stage/SHA256SUMS"
rm -f "$out"
(cd "$stage" && zip -qr9 "$out" .)
echo "$out"
