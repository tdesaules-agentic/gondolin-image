FROM docker.io/library/alpine:3.25.1 AS tools
# hadolint ignore=DL3018
RUN apk add --no-cache ca-certificates curl bash libstdc++ libatomic
ARG MISE_VERSION=2026.12.23
ARG MISE_SHA256=e02e4b389c13a8fae2d1b1afcf8f090ead5cad0d38adbeb8b5dd77610669c0f2
RUN curl -fsSL --retry 3 "https://github.com/jdx/mise/releases/download/v${MISE_VERSION}/mise-v${MISE_VERSION}-linux-x64-musl" -o /usr/local/bin/mise \
    && echo "${MISE_SHA256}  /usr/local/bin/mise" > /tmp/mise.sha256 \
    && sha256sum -c /tmp/mise.sha256 && chmod 755 /usr/local/bin/mise
WORKDIR /opt/mise
COPY tools/mise.toml tools/mise.lock ./
ENV MISE_DATA_DIR=/opt/mise MISE_TRUSTED_CONFIG_PATHS=/opt/mise MISE_ALL_COMPILE=false
RUN mise install --locked \
    && for tool in node npm npx python python3 rg; do \
        source=$(mise which "$tool") && test -x "$source" && ln -s "$source" "/usr/local/bin/$tool" || exit 1; \
    done \
    && node --version && python3 --version && rg --version

# Quay retires superseded Fedora manifests; follow the major release tag.
FROM quay.io/fedora/fedora-minimal:46 AS build
# Fedora mirrors rotate patch levels; consume the current Fedora 45 fixes.
# hadolint ignore=DL3041
RUN microdnf install -y --setopt=install_weak_deps=0 \
    tar gzip xz cpio lz4 e2fsprogs libatomic libstdc++ findutils zstd which \
    && microdnf clean all
ENV PATH="/usr/local/bin:/usr/sbin:/usr/bin"
WORKDIR /src
COPY --from=tools /usr/local/bin/mise /usr/local/bin/mise
COPY tools/mise.toml tools/mise.lock ./
RUN MISE_TRUSTED_CONFIG_PATHS=/src mise install --locked node \
    && MISE_TRUSTED_CONFIG_PATHS=/src mise where node > /tmp/node-path \
    && ln -s "$(cat /tmp/node-path)/bin/node" /usr/local/bin/node \
    && ln -s "$(cat /tmp/node-path)/bin/npm" /usr/local/bin/npm
COPY package.json package-lock.json ./
RUN npm ci --ignore-scripts --no-audit --no-fund
COPY build.sh development.json package.sh ./
COPY --from=tools /opt/mise/installs/ .build/tools/opt/mise/installs/
COPY --from=tools /usr/local/bin/ .build/tools/usr/local/bin/
RUN GONDOLIN_STAGED_TOOLS=1 bash build.sh && bash package.sh

FROM scratch AS final
COPY --from=build /src/.build/dist/ /
