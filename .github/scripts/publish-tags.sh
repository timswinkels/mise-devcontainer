#!/usr/bin/env bash
# Usage: publish-tags.sh <folder with the digests-<distro>-<arch> artifacts>
set -euo pipefail

dir=${1:?digests folder}
image=ghcr.io/timswinkels/mise-devcontainer
scripts=$(cd "$(dirname "$0")" && pwd)
distros="ubuntu debian fedora"

fail() {
  echo "::error::$*" >&2
  exit 1
}

# Check everything before the first tag changes.
count=$(find "$dir" -type f -name digest.txt | wc -l)
[ "$count" -eq 6 ] || fail "expected 6 digests, found $count"

for distro in $distros; do
  for arch in amd64 arm64; do
    file="$dir/digests-$distro-$arch/digest.txt"
    [ -f "$file" ] || fail "missing $file"
    read -r digest version < "$file"
    [[ $digest =~ ^sha256:[0-9a-f]{64}$ ]] || fail "bad digest in $file"
    [[ $version =~ ^[0-9][0-9.]*$ ]] || fail "bad distro version in $file"
  done
  read -r _ amd64_version < "$dir/digests-$distro-amd64/digest.txt"
  read -r _ arm64_version < "$dir/digests-$distro-arm64/digest.txt"
  [ "$amd64_version" = "$arm64_version" ] || fail "$distro versions differ between amd64 and arm64"
done

# Only the latest commit on main may move tags.
latest=$(git ls-remote origin refs/heads/main | cut -f1)
[ -n "$latest" ] || fail "could not read the main branch"
if [ "${GITHUB_REF:?}" != refs/heads/main ] || [ "$latest" != "${GITHUB_SHA:?}" ]; then
  echo "::notice::Not tagging: this run is for $GITHUB_REF at $GITHUB_SHA, the latest commit on main is $latest."
  exit 0
fi

# Weekly runs can share a commit. A rerun of an older one passes the check above, but would move the tags back.
# A newer run that failed counts too, because it can have moved some tags.
runs="repos/${GITHUB_REPOSITORY:?}/actions/workflows/publish.yml/runs?branch=main&status=completed&per_page=100"
newest=$(gh api "$runs" --jq '[.workflow_runs[].run_number] | max // 0') || fail "could not read the publish runs"
[[ $newest =~ ^[0-9]+$ ]] || fail "the newest publish run is not a number"
if [ "$newest" -gt "${GITHUB_RUN_NUMBER:?}" ]; then
  echo "::notice::Not tagging: this is run $GITHUB_RUN_NUMBER, and run $newest is newer. To publish again, start a new run."
  exit 0
fi

date=$(date -u +%Y%m%d)
for distro in $distros; do
  read -r amd64_digest version < "$dir/digests-$distro-amd64/digest.txt"
  read -r arm64_digest _ < "$dir/digests-$distro-arm64/digest.txt"
  tags=$("$scripts/tags.sh" "$distro" "$version" "$date")
  options=()
  for tag in $tags; do
    options+=(--tag "$image:$tag")
  done
  docker buildx imagetools create "${options[@]}" "$image@$amd64_digest" "$image@$arm64_digest"
done
