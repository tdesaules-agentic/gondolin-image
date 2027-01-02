# Gondolin development guest

Linux x86_64 guest for `tdesaules-agentic/agentic-runtime`. Fedora Minimal 45
supplies the glibc userland. The Gondolin SDK's `alpine` build mode supplies
the initramfs and QEMU kernel only. The krun backend boots libkrunfw.
The pinned 0.14 test controller uses DHCP through Fedora's BusyBox client.
Gondolin 0.15 supplies the guest network configuration on the kernel command
line and skips DHCP.

## Local build

Use rootless Podman, Bash, tar, zstd and sha256sum. The same Containerfile
builds the verified guest for local and hosted tests.

```sh
bash build.sh
bash test.sh
```

The test needs a local runtime image (`PI_IMAGE`), rootless Podman, KVM
and outbound HTTPS. Local runs also require SELinux enforcing. Hosted
Ubuntu exercises KVM without claiming Fedora SELinux coverage.
It boots `.build/guest` read-only under
krun with a disposable overlay. No forge credentials are required.

The npm lockfile pins the Gondolin builder including the x86_64 ELF boot
fix. Its temporary copy imports the staged Fedora filesystem without a
nested container engine and adapts the multiarch firmware library lookup.
The SDK retains its OCI symlink checks and produces all boot assets.
The build consumes the SHA-256 verified libkrunfw x86_64 shared archive
in a fresh cache. The krun kernel for v6.1.1 reports `7.3.8+`. The smoke
test checks the Fedora release, glibc and kernel separately.
Packages resolve from live indexes; retain and promote the verified
guest files together rather than rebuilding from the same package names.

## Tool installation

The Fedora base supplies the boot shell, certificate store, networking,
filesystem utilities and shared libraries. The default Bash, Git, OpenSSH
client and curl use the locked conda-forge backend of mise. The remaining
base tools are jq, ripgrep, Python, gh and glab, also provisioned by mise.
All nine are available without downloading anything when the VM starts.
Fedora's shell remains available as `/bin/sh` for boot and mise wrappers.
No SSH service runs in the guest.
Git verifies HTTPS through the guest CA bundle assembled at boot. The
conda-forge Git build needs `GIT_SSL_CAINFO` to select this bundle.

The project helper requires Node.js even for non-JavaScript repositories.
The builder reuses this locked binary. Activate npm or npx on demand with
`mise exec node@26.15.1 -- npm --version`.

Install other tools inside the VM only as needed. For example:

```sh
mise exec fd@10.5.2 -- fd --version
mise exec go@1.27.5 -- go test ./...
```

`MISE_PARANOID=1` requires explicit trust for new configuration files.
Inspect project configuration before trusting it. For reviewed projects,
prefer `mise install --locked`. Do not automatically trust a workspace.
Use prebuilt Linux x64 glibc releases. Report unavailable binaries instead
of falling back to a source build or an installation on the coordinator.
Guest installations disappear at expiry unless the runtime enables its
isolated per-mission mise volume. Large toolchains require the
disk-backed runtime; the workspace persists independently.
Set `MISE_PROBE=1` and `PI_IMAGE` for an extra KVM test that downloads fd,
checks its attestations and runs it a second time offline.

## Maintenance

The weekly `maintenance` workflow runs Renovate without automerge. It tracks
Alpine boot dependencies, the npm builder and lockfile, the firmware release
and its SHA-256 via `github-release-attachments`, mise, Fedora and workflow
pins. Review any new kernel string in `test.sh`. Refresh `tools/mise.lock`
with `mise lock -p linux-x64` from `tools/`. Check the Node SHA-256 against
the official release. Renovate groups Fedora in the Containerfile, OCI
metadata and builder check. Review new majors with the coordinator.
The native mise manager uses the conda-forge registry for Conda packages,
including OpenSSH's `p` suffix. Its maintenance runner needs a safe-mode
mise binary to regenerate the lock. Reject a version-only update if the
corresponding lock entries did not change.
The SDK used by
the running coordinator is pinned separately in `agentic-runtime`.

## Distribution

Inside the builder `bash package.sh` packs the six boot files.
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
