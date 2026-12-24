#!/usr/bin/env bash
# Test an image with the dev container CLI: test/devcontainer.sh <image>
set -eu

image=${1:?usage: test/devcontainer.sh <image>}
tmp="$(cd "$(dirname "$0")" && pwd)/.tmp"
name="mdc-$$-$RANDOM"
dir="$tmp/$name"

cleanup() {
  status=$?
  docker ps -aq --filter "label=mise-devcontainer.test=$name" | while read -r id; do
    docker rm -fv "$id" >/dev/null || true
  done
  # Only images the CLI built for these workspaces, never the image under test.
  docker images --format '{{.Repository}}:{{.Tag}}' | { grep "^vsc-$name-" || true; } | while read -r built; do
    docker rmi "$built" >/dev/null || true
  done
  rm -rf "$dir"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

distro=$(docker run --rm "$image" sh -c '. /etc/os-release && echo "$ID"')
case $distro in
  ubuntu | debian)
    feature='"ghcr.io/devcontainers/features/github-cli:1": {}'
    check='gh --version'
    ;;
  fedora)
    feature='"ghcr.io/devcontainers/features/go:1": { "installGoTools": false }'
    check='go version'
    ;;
  *) fail "unknown distro: $distro" ;;
esac

# start <case> <devcontainer.json>
start() {
  workspace="$dir/$name-$1"
  options=(--workspace-folder "$workspace" --mount-workspace-git-root false
    --id-label "mise-devcontainer.test=$name" --id-label "mise-devcontainer.case=$1")
  mkdir -p "$workspace/.devcontainer"
  echo "$2" >"$workspace/.devcontainer/devcontainer.json"
  if [ "$1" = feature ]; then
    printf '[tools]\njq = "latest"\n' >"$workspace/mise.toml"
  fi
  devcontainer up "${options[@]}" || fail "devcontainer up ($1)"
}

inside() {
  devcontainer exec "${options[@]}" "$@"
}

check_user() {
  user=$(inside id -un) || fail "could not run id in the container"
  [ "$user" = vscode ] || fail "expected user vscode, got '$user'"
}

echo "== $distro: one-line configuration"
start plain "{ \"image\": \"$image\" }"
check_user
inside sh -c 'if sudo -n true 2>/dev/null; then exit 1; fi' || fail "vscode can use sudo"

echo "== $distro: with a feature"
# Also check that a lifecycle command finds tools installed with mise.
start feature "{ \"image\": \"$image\", \"features\": { $feature }, \"postCreateCommand\": \"mise install && jq --version\" }"
check_user
inside sh -c "$check" || fail "$check"

echo "PASS: $image"
