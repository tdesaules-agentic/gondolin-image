#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ ${GONDOLIN_STAGED_FEDORA:-0} != 1 ]]; then
    mkdir -p .build
    image=$(podman build --quiet .)
    cid=$(podman create "$image" /unused)
    stage=$(mktemp -d .build/export.XXXXXXXX)
    trap 'podman rm -v "$cid" >/dev/null; rm -rf "$stage"' EXIT
    podman cp "$cid:/." "$stage/"
    (cd "$stage" && sha256sum -c gondolin-linux-amd64.tar.zst.sha256)
    mkdir -p .build/guest
    tar --zstd -xf "$stage/gondolin-linux-amd64.tar.zst" -C .build/guest
    exit 0
fi
for tool in node curl tar sha256sum cpio lz4 mke2fs debugfs; do
    command -v "$tool" >/dev/null || { echo "Missing $tool" >&2; exit 1; }
done

mkdir -p .build
test -x /fedora/usr/bin/mise
builder=$(mktemp -d "$PWD/.build/builder.XXXXXXXX")
trap 'rm -rf "$builder"' EXIT
export XDG_CACHE_HOME="$builder/cache"
fetch() {
    local url=$1 file=$2 digest=$3
    if [[ ! -f $file ]]; then
        curl --fail --location --retry 3 --silent --show-error "$url" -o "$file.part"
        mv "$file.part" "$file"
    fi
    echo "$digest  $file" | sha256sum -c -
}
cp -R node_modules/@earendil-works/gondolin "$builder/gondolin"
# Reuse the staged OCI filesystem. The builder has no nested container
# engine or socket. Keep the SDK's symlink checks and boot assembly.
node --input-type=module - "$builder/gondolin/dist/src/alpine/oci.js" <<'JS'
import { readFileSync, writeFileSync } from "node:fs";
const path = process.argv[2];
const source = readFileSync(path, "utf8");
const entry = "export function exportOciRootfs(opts) {";
if (source.split(entry).length !== 2) throw Error("Review upstream OCI import");
writeFileSync(path, source.replace(entry, `${entry}
    if (opts.image !== "quay.io/fedora/fedora-minimal:45") throw Error("Unexpected Fedora source");
    execFileSync("cp", ["-a", "/fedora/.", opts.targetDir]);
    return;
`));
JS
cli="$builder/gondolin/bin/gondolin.js"
# libkrunfw 6 packages the library in a multiarch subdirectory. Adapt only
# the pinned builder's lookup; leave the checksum-verified archive intact.
node --input-type=module - "$builder/gondolin/dist/src/build/native.js" <<'JS'
import { readFileSync, writeFileSync } from "node:fs";
const path = process.argv[2];
const source = readFileSync(path, "utf8");
const lookup = 'path.join(extractDir, "lib", "libkrunfw.so")';
const download = "await download(prebuiltUrl, prebuiltPath);";
if (source.split(lookup).length !== 2 || source.split(download).length !== 2) {
  throw Error("Review upstream libkrunfw handling");
}
// Only consume the pinned shared library, even if a prebuilt asset appears.
writeFileSync(path, source
  .replace(lookup, 'path.join(extractDir, "lib", "x86_64-linux-gnu", "libkrunfw.so")')
  .replace(download, 'return {archivePath: path.join(releaseDir, "libkrunfw-x86_64.tgz"), kind: "shared"};'));
JS
fw=$(node -p 'require("./development.json").alpine.krunfwVersion')
digest=$(node -p 'require("./development.json").alpine.krunfwSha256')
[[ $fw =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ && $digest =~ ^[0-9a-f]{64}$ ]]
dir="$XDG_CACHE_HOME/gondolin/build/libkrunfw/downloads/$fw/x86_64"
mkdir -p "$dir"
fetch "https://github.com/libkrun/libkrunfw/releases/download/$fw/libkrunfw-x86_64.tgz" \
    "$dir/libkrunfw-x86_64.tgz" "$digest"
node "$cli" build --config development.json --output .build/guest
node "$cli" build --verify .build/guest
