#!/bin/sh
# Installs the waiting updates, then the packages that 'mise' and 'mise install' fail without.
# Fedora gets only security updates, because all updates would probably break the size limit.
# Without --error-on=any and --best, an update that can't be read or installed is skipped silently.
set -eu

distro=${1:-}
case "$distro" in
  ubuntu | debian)
    apt-get update --error-on=any
    DEBIAN_FRONTEND=noninteractive apt-get upgrade -y --with-new-pkgs --no-install-recommends
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      ca-certificates curl git libatomic1
    rm -rf /var/lib/apt/lists/*
    ;;
  fedora)
    dnf upgrade -y --security --best --setopt=install_weak_deps=False
    dnf install -y --setopt=install_weak_deps=False git-core libatomic
    dnf clean all
    ;;
  *)
    echo "unknown distro: '$distro' (use ubuntu, debian or fedora)" >&2
    exit 1
    ;;
esac
