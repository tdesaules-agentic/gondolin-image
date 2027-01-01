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
        cat /etc/alpine-release
        test "$(cat /etc/alpine-release)" = "$1"
        test -z "${PROBE_ONLY:-}"
        test ! -e /opt/guest/manifest.json
        test ! -e /run/podman/podman.sock
        git --version
        gh --version
        GLAB_CHECK_UPDATE=false glab --version
        go version
        rustc --version
        cargo --version
        node --version
        helm version --short
        kubectl version --client
        mkdir /tmp/repo && cd /tmp/repo
        git init -q -b main
        git -c user.name=test -c user.email=test@example.invalid commit -qm test --allow-empty
        test "$(git rev-list --count HEAD)" = 1
        echo "fn main() { println!(\"rust\"); }" > smoke.rs
        rustc smoke.rs
        test "$(./smoke)" = rust
        printf "package main\nfunc main() { println(\"go\") }\n" > smoke.go
        test "$(GOMAXPROCS=2 go run smoke.go 2>&1)" = go
        curl -fsS --max-time 15 -o /dev/null https://example.org/
        test "$(curl -sS --max-time 15 -o /dev/null -w "%{http_code}" https://example.com/)" = 403
    ' smoke "$(jq -er .alpine.version development.json)"
