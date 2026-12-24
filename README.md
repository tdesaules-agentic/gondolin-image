# Gondolin development guest

Linux x86_64 guest for `tdesaules-agentic/agentic-runtime`. The Alpine rootfs
contains the development tools; the krun backend boots a separate libkrunfw
kernel. The Alpine `linux-virt` package is for QEMU, not the krun boot test.

## Local build

Use Node.js 24 or newer, npm, Bash, curl, tar, cpio, lz4 and e2fsprogs.

```sh
npm ci --ignore-scripts
npm run build
bash test.sh
```

The test needs a local runtime image (`PI_IMAGE`), rootless Podman, KVM
and outbound HTTPS. Local runs also require SELinux enforcing. Hosted
Ubuntu exercises KVM without claiming Fedora SELinux coverage.
It boots `.build/guest` read-only under
krun with a disposable overlay. No forge credentials are required.

The builder is pinned to the upstream x86_64 ELF boot fix. Its library lookup
is adapted to the multiarch layout of the verified v6.1.0 release archive.
The expected krun guest kernel is Linux 7.3.8. Update the
libkrunfw archive checksum and expected kernel alongside its version.
Alpine packages resolve from live indexes; retain and promote the verified
guest files together rather than rebuilding from the same package names.

## Distribution

`bash package.sh` packs the six boot files from a completed local build.
It verifies the extracted archive with the same Gondolin revision.
The branch workflow builds a scratch transport containing only
`gondolin-linux-amd64.tar.zst` and its SHA-256 file. This transport is not
a runnable image. The tarball is the ORAS payload.

After loading the candidate OCI archive into Podman, use its image ID:

```sh
set -eu
mkdir -p .build/candidate/guest
cid=$(podman create "$IMAGE_ID" /unused)
podman cp "$cid:/." .build/candidate/
podman rm "$cid"
(cd .build/candidate && sha256sum -c gondolin-linux-amd64.tar.zst.sha256)
tar --zstd -xf .build/candidate/gondolin-linux-amd64.tar.zst \
    -C .build/candidate/guest
GUEST_DIR=.build/candidate/guest PI_IMAGE="$RUNTIME_ID" bash test.sh
```

The `development` job for this guest boots it with the pinned runtime,
tests the developer tools and exercises mission isolation. Scans inventory
the extracted guest filesystem. Branch artifacts are for diagnostics only.

Dispatch `release` on `main` to prepare an annotated version tag. The tag
run rechecks the OCI transport and the booted tarball separately. It publishes
the tarball as one ORAS layer at `ghcr.io/tdesaules-agentic/gondolin-image`
and records the package digest in `release-evidence.json`. Rerun all jobs
if a new tag attempt needs fresh qualification.

Maintenance uses `BOT_APP_ID` and `BOT_APP_PRIVATE_KEY` on main.
