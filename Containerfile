FROM quay.io/fedora/fedora-minimal:45 AS base
FROM base AS guest
# hadolint ignore=DL3041
RUN microdnf install -y --setopt=install_weak_deps=0 libatomic libstdc++ \
    iproute kmod e2fsprogs tar gzip ca-certificates busybox \
    && test -x /usr/bin/udhcpc \
    && microdnf clean all
COPY --chmod=755 udhcpc.script /usr/share/udhcpc/default.script
ARG MISE_VERSION=2026.12.23
ARG MISE_SHA256=de056bf64d652e1c35b1454f1ac17f4eea1ca03338aa05ec25aaba031509291b
RUN curl -fsSL --retry 3 "https://github.com/jdx/mise/releases/download/v${MISE_VERSION}/mise-v${MISE_VERSION}-linux-x64" -o /usr/bin/mise \
    && echo "${MISE_SHA256}  /usr/bin/mise" > /tmp/mise.sha256 \
    && sha256sum -c /tmp/mise.sha256 && chmod 755 /usr/bin/mise
WORKDIR /opt/mise
COPY tools/mise.toml tools/mise.lock ./
ENV MISE_DATA_DIR=/opt/mise MISE_TRUSTED_CONFIG_PATHS=/opt/mise MISE_ALL_COMPILE=false
RUN mise install --locked \
    && mv /usr/bin/bash /usr/bin/bash.fedora && ln -sf bash.fedora /usr/bin/sh \
    && mv /usr/bin/curl /usr/bin/curl.fedora \
    && for tool in bash git ssh ssh-keygen scp sftp curl jq rg python python3 gh glab node; do \
        source=$(mise which "$tool") && test -x "$source" && ln -s "$source" "/usr/bin/$tool" || exit 1; \
    done \
    && node --version && python3 --version && rg --version && git --version && bash --version \
    && rm -rf /root/.cache/mise /root/.local/state/mise /tmp/mise.sha256

# Quay retires superseded Fedora manifests; follow the major release tag.
FROM base AS build
# Fedora mirrors rotate patch levels; consume the current Fedora 45 fixes.
# hadolint ignore=DL3041
RUN microdnf install -y --setopt=install_weak_deps=0 \
    tar gzip xz cpio lz4 e2fsprogs libatomic libstdc++ findutils zstd which \
    && microdnf clean all
WORKDIR /src
COPY --from=guest / /fedora/
ENV PATH="/fedora/opt/mise/installs/node/latest/bin:/usr/local/bin:/usr/sbin:/usr/bin"
RUN test -x "$(command -v node)" && npm -v
COPY package.json package-lock.json ./
RUN npm ci --ignore-scripts --no-audit --no-fund
COPY build.sh development.json package.sh ./
RUN GONDOLIN_STAGED_FEDORA=1 bash build.sh && bash package.sh

FROM scratch AS final
COPY --from=build /src/.build/dist/ /
