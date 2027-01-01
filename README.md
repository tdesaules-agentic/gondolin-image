# Gondolin development guest

Linux x86_64 guest for `tdesaules-agentic/agentic-runtime`. The Alpine rootfs
contains mise and the router prerequisites; krun boots a separate libkrunfw
kernel. The Alpine `linux-virt` package is for QEMU, not the krun boot test.

## Local build

Use rootless Podman, Node.js 24 or newer, npm, Bash, curl, tar, cpio, lz4
and e2fsprogs. Local builds use the Containerfile's Alpine tools stage.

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

The npm lockfile pins the Gondolin builder including the x86_64 ELF boot
fix. Only its temporary copy is adapted to the multiarch library layout.
The build consumes the SHA-256 verified libkrunfw x86_64 shared archive
in a fresh cache. The krun kernel for v6.1.1 reports `7.3.8+`. The smoke
test checks the actual Alpine release and kernel separately.
Alpine packages resolve from live indexes; retain and promote the verified
guest files together rather than rebuilding from the same package names.

## Tool installation

The Alpine base supplies the kernel, boot services, shell, Git, SSH client,
curl, certificates, filesystem utilities and shared libraries. The verified
mise bootstrap installs prebuilt Node.js (with npm), Python and ripgrep from
`tools/mise.lock`. The router needs these even without network access.
The Fedora builder also installs its Node.js through the same lockfile.

Install other tools inside the VM only as needed. For example:

```sh
mise exec jq@1.8.2 -- jq --version
mise exec go@1.27.5 -- go test ./...
```

`MISE_PARANOID=1` requires explicit trust for new configuration files.
Inspect project configuration before trusting it. For reviewed projects,
prefer `mise install --locked`. Do not automatically trust a workspace.
Use prebuilt musl-compatible releases. Report unavailable binaries instead
of falling back to a source build or an installation on the coordinator.
Guest installations disappear at expiry. Large toolchains require the
disk-backed runtime; the workspace persists independently.
Set `MISE_PROBE=1` and `PI_IMAGE` for an extra KVM test that downloads jq,
checks its attestations and runs it a second time offline.

## Maintenance

The weekly `maintenance` workflow runs Renovate without automerge. It tracks
Alpine stable versions, the npm builder and lockfile, the firmware release
and its SHA-256 via `github-release-attachments`, mise, Fedora and workflow
pins. Review any new kernel string in `test.sh`. Refresh `tools/mise.lock`
with `mise lock -p linux-x64-musl` and `mise lock -p linux-x64 node` from
`tools/`. Check both Node URLs and SHA-256 against the official Node release.
The musl backend may suggest unofficial builds; keep the official archive.
Alpine packages resolve when building the guest. The SDK used by
the running coordinator is pinned separately in `agentic-runtime`.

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
tests the bootstrap tools and exercises mission isolation. Scans inventory
the extracted guest filesystem. Branch artifacts are for diagnostics only.

Dispatch `release` on `main` to prepare an annotated version tag. The tag
run rechecks the OCI transport and the booted tarball separately. It publishes
the tarball as one ORAS layer at `ghcr.io/tdesaules-agentic/gondolin-image`
and records the package digest in `release-evidence.json`. Rerun all jobs
if a new tag attempt needs fresh qualification.

Maintenance uses `BOT_APP_ID` and `BOT_APP_PRIVATE_KEY` on main.
