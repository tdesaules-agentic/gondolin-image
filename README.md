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

The test needs a local runtime image (`PI_IMAGE`), rootless Podman, SELinux
enforcing, KVM and outbound HTTPS. It boots `.build/guest` read-only under
krun with a disposable overlay. No forge credentials are required.

The builder is pinned to the upstream x86_64 ELF boot fix. Its library lookup
is adapted to the multiarch layout of the verified v6.1.0 release archive.
The expected krun guest kernel is Linux 7.3.8. Update the
libkrunfw archive checksum and expected kernel alongside its version.
Alpine packages resolve from live indexes; retain and promote the verified
guest files together rather than rebuilding from the same package names.
