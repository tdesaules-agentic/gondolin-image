#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/dist
tmp=$(mktemp -d .build/package.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
archive=gondolin-linux-amd64.tar.zst
tar --format=ustar --mtime=@0 --owner=0 --group=0 --numeric-owner \
    --mode=0644 --create -C .build/guest manifest.json initramfs.cpio.lz4 \
    krun-empty-initrd krun-kernel rootfs.ext4 vmlinuz-virt |
    zstd -q -T1 -3 -o "$tmp/$archive"
mkdir "$tmp/check"
tar --zstd -xf "$tmp/$archive" -C "$tmp/check"
node .build/gondolin-549505a8df7592f682f9d1167e2bccd98578c34d/host/bin/gondolin.ts build --verify "$tmp/check"
(cd "$tmp" && sha256sum "$archive" > "$archive.sha256")
mv "$tmp/$archive" "$tmp/$archive.sha256" .build/dist/
