ARG DISTRO

FROM ubuntu:26.04 AS base-ubuntu
FROM debian:13-slim AS base-debian
FROM fedora:45 AS base-fedora

FROM ghcr.io/jdx/mise:2026.12.16@sha256:56408e625c655ac0a9ae581fbfc88f986ac84c2493baa4ece90601d526d872e9 AS mise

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
