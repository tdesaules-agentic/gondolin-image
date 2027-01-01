#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
test "$(podman info --format '{{.Host.Security.Rootless}}')" = true
test -r /dev/kvm && test -w /dev/kvm || exit 1
# Hosted Ubuntu exercises KVM; SELinux enforcement is a separate Fedora check.
if [[ ${GITHUB_ACTIONS:-} != true || ${RUNNER_ENVIRONMENT:-} != github-hosted ]]; then
    test "$(getenforce)" = Enforcing
fi
guest=$(realpath "${GUEST_DIR:-.build/guest}")
test -s "$guest/manifest.json"
podman run --rm --pull=never --device=/dev/kvm --cap-drop=ALL \
    --security-opt=no-new-privileges --pids-limit=256 --memory=4g \
    -v "$guest:/opt/guest:ro,Z" -e PROBE_ONLY=container \
    "${PI_IMAGE:-ghcr.io/tdesaules-agentic/agentic-runtime@sha256:1cc8974762c75fe13d52b0cfa010bc71ca590733be1f7119dbb13aec1dc2e713}" \
    gondolin exec --image /opt/guest --vmm krun --allow-host example.org -- sh -ec '
        uname -r
        test "$(uname -r)" = 7.3.8+
        cat /etc/fedora-release
        . /etc/os-release
        test "$ID" = fedora
        test "$VERSION_ID" = "$1"
        getconf GNU_LIBC_VERSION
        test -z "${PROBE_ONLY:-}"
        test ! -e /opt/guest/manifest.json
        test ! -e /run/podman/podman.sock
        test "$GIT_SSL_CAINFO" = "$SSL_CERT_FILE"
        test -s "$GIT_SSL_CAINFO"
        mise --version
        test "$MISE_ALL_COMPILE" = false
        test "$MISE_PARANOID" = 1
        test "$MISE_DATA_DIR" = /opt/mise
        export GLAB_CHECK_UPDATE=false GH_NO_UPDATE_NOTIFIER=1
        for tool in bash git ssh curl jq rg python3 gh glab node; do
            case "$(readlink -f "$(command -v "$tool")")" in
                /opt/mise/installs/*) if [ "$tool" = ssh ]; then ssh -V; else "$tool" --version; fi ;;
                *) echo "Unexpected source: $tool" >&2; exit 1 ;;
            esac
        done
        for tool in go cargo rustc helm kubectl npm npx; do
            if command -v "$tool"; then exit 1; fi
        done
        mkdir /tmp/repo && cd /tmp/repo
        printf "[env]\nUNREVIEWED = \"yes\"\n" > mise.toml
        if MISE_OFFLINE=1 mise exec -- true 2>error; then exit 1; fi
        grep -q "not trusted" error
        git init -q -b main
        git -c user.name=test -c user.email=test@example.invalid commit -qm test --allow-empty
        test "$(git rev-list --count HEAD)" = 1
        node -e "require(\"node:fs\").writeFileSync(\"smoke.txt\", \"tested\")"
        python3 -c "assert open(\"smoke.txt\").read() == \"tested\""
        rg -q tested smoke.txt
        curl -fsS --max-time 15 -o /dev/null https://example.org/
        test "$(curl -sS --max-time 15 -o /dev/null -w "%{http_code}" https://example.com/)" = 403
    ' smoke "$(jq -er '.oci.image | split(":")[-1]' development.json)"
if [[ ${MISE_PROBE:-0} == 1 ]]; then
    podman run --rm --pull=never --device=/dev/kvm --cap-drop=ALL \
        --security-opt=no-new-privileges --pids-limit=256 --memory=4g \
        -v "$guest:/opt/guest:ro,Z" "${PI_IMAGE:?set PI_IMAGE for the online probe}" \
        gondolin exec --image /opt/guest --vmm krun \
        --allow-host github.com --allow-host api.github.com \
        --allow-host release-assets.githubusercontent.com \
        --allow-host mise-versions.jdx.dev --allow-host mise.jdx.dev \
        --allow-host tuf-repo.github.com --allow-host '*.sigstore.dev' -- sh -ec '
            cd /tmp
            git ls-remote --exit-code https://github.com/jdx/mise.git HEAD
            mise install fd@10.5.2
            test "$(MISE_OFFLINE=1 mise exec fd@10.5.2 -- fd --version)" = "fd 10.5.2"'
fi
