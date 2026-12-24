#!/usr/bin/env bash
# Usage: tags.sh <distro> <distro version> <date as YYYYMMDD>
set -euo pipefail

distro=${1:?distro}
version=${2:?distro version}
date=${3:?date}

echo "$distro"
echo "$distro-$version"
echo "$distro-$version-$date.${GITHUB_RUN_NUMBER:?}.${GITHUB_RUN_ATTEMPT:?}"
