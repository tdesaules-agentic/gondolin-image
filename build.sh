#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
for tool in node curl tar sha256sum cpio lz4 mke2fs debugfs; do
    command -v "$tool" >/dev/null || { echo "Missing $tool" >&2; exit 1; }
done

# The npm 0.14.0 builder predates the x86_64 ELF boot fix (upstream PR 195).
revision=549505a8df7592f682f9d1167e2bccd98578c34d
mkdir -p .build
export XDG_CACHE_HOME="$PWD/.build/cache"
fetch() {
    local url=$1 file=$2 digest=$3
    if [[ ! -f $file ]]; then
        curl --fail --location --retry 3 --silent --show-error "$url" -o "$file.part"
        mv "$file.part" "$file"
    fi
    echo "$digest  $file" | sha256sum -c -
}
fetch "https://codeload.github.com/earendil-works/gondolin/tar.gz/$revision" \
    ".build/$revision.tar.gz" 85b08d40bcd367b87f0d52af7b1363971bbe4df667ea8b65d9015781c3942dac
tar -xzf ".build/$revision.tar.gz" -C .build
cli=".build/gondolin-$revision/host/bin/gondolin.ts"
# libkrunfw 6 packages the library in a multiarch subdirectory. Adapt only
# the pinned builder's lookup; leave the checksum-verified archive intact.
node --input-type=module - ".build/gondolin-$revision/host/src/build/native.ts" <<'JS'
import { readFileSync, writeFileSync } from "node:fs";
const path = process.argv[2];
const source = readFileSync(path, "utf8");
const lookup = 'path.join(extractDir, "lib", "libkrunfw.so")';
if (source.split(lookup).length !== 2) throw Error("Unexpected libkrunfw lookup");
writeFileSync(path, source.replace(lookup, 'path.join(extractDir, "lib", "x86_64-linux-gnu", "libkrunfw.so")'));
JS
fw=$(node -p 'require("./development.json").alpine.krunfwVersion')
dir="$XDG_CACHE_HOME/gondolin/build/libkrunfw/downloads/$fw/x86_64"
mkdir -p "$dir"
fetch "https://github.com/libkrun/libkrunfw/releases/download/$fw/libkrunfw-x86_64.tgz" \
    "$dir/libkrunfw-x86_64.tgz" 6ee4d04a9a08df85373de9f824323483fcebbad7a20f45dbf0f3be2658c898ab
node "$cli" build --config development.json --output .build/guest
node "$cli" build --verify .build/guest
