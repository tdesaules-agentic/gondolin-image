# Quay retires superseded Fedora manifests; follow the major release tag.
FROM quay.io/fedora/fedora-minimal:45 AS build
# Fedora mirrors rotate patch levels; consume the current Fedora 45 fixes.
# hadolint ignore=DL3041
RUN microdnf install -y --setopt=install_weak_deps=0 \
    tar gzip xz cpio lz4 e2fsprogs libatomic libstdc++ findutils zstd which \
    && microdnf clean all
ENV PATH="/usr/local/bin:/usr/sbin:/usr/bin"
WORKDIR /src
RUN curl -fsSL --retry 3 https://nodejs.org/dist/v26.13.1/node-v26.13.1-linux-x64.tar.xz -o node.tar.xz \
    && echo '5c063e46bab0fbc1c17cc445d7ff129cbdcd0471be6ed83b6ab864f8143bc864  node.tar.xz' > node.sha256 \
    && sha256sum -c node.sha256 \
    && tar -xJf node.tar.xz --strip-components=1 -C /usr/local
COPY package.json package-lock.json ./
RUN npm ci --ignore-scripts --no-audit --no-fund
COPY build.sh development.json package.sh ./
RUN bash build.sh && bash package.sh

FROM scratch AS final
COPY --from=build /src/.build/dist/ /
