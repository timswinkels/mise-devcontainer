ARG DISTRO

FROM ubuntu:26.04 AS base-ubuntu
FROM debian:13-slim AS base-debian
FROM fedora:45 AS base-fedora

FROM ghcr.io/jdx/mise:2026.12.23@sha256:dd4b1599cfb3b0d7c06ce8bb91e1bae6d54a871c9734daab45143dfcd176f8b9 AS mise

FROM base-${DISTRO}
ARG DISTRO

RUN --mount=type=bind,source=scripts/install-packages.sh,target=/tmp/install-packages.sh \
    sh /tmp/install-packages.sh "${DISTRO}"

# Ubuntu already has a user with ID 1000.
RUN if id ubuntu >/dev/null 2>&1; then userdel -r ubuntu; fi \
    && groupadd -g 1000 vscode \
    && useradd -m -s /bin/bash -u 1000 -g 1000 vscode

COPY --from=mise /usr/local/bin/mise /usr/local/bin/mise

# Debian login shells reset PATH, so ENV alone is not enough.
RUN printf '%s\n' \
    'case ":$PATH:" in' \
    '  *:/home/vscode/.local/share/mise/shims:*) ;;' \
    '  *) export PATH="/home/vscode/.local/share/mise/shims:$PATH" ;;' \
    'esac' \
    >/etc/profile.d/mise.sh
ENV PATH="/home/vscode/.local/share/mise/shims:${PATH}"

LABEL devcontainer.metadata='[{"remoteUser":"vscode"}]'

# Without this folder, Docker creates a new volume here as root.
USER vscode
RUN mkdir -p /home/vscode/.local/share/mise
