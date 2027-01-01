#!/usr/bin/env bash
# Tests one image with Docker only. Usage: test/smoke.sh <image>
# MAX_SIZE_MB sets the size limit on any architecture. The default is 200 on amd64 only.
set -euo pipefail

if [ $# -ne 1 ]; then
  echo "usage: $0 <image>" >&2
  exit 2
fi
image=$1
docker image inspect "$image" >/dev/null 2>&1 || docker pull "$image"

prefix="smoke-$$-$RANDOM"
shims=/home/vscode/.local/share/mise/shims
ws=/tmp/workspace
light=$prefix-light
path=$prefix-path
install=$prefix-install
first=$prefix-first
second=$prefix-second
volume=$prefix-volume
logs=$(mktemp -d)
pids=()

cleanup() {
  if [ ${#pids[@]} -gt 0 ]; then
    kill "${pids[@]}" 2>/dev/null || true
    wait "${pids[@]}" 2>/dev/null || true
  fi
  docker rm -f "$light" "$path" "$install" "$first" "$second" >/dev/null 2>&1 || true
  docker volume rm -f "$volume" >/dev/null 2>&1 || true
  rm -rf "$logs"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

fail() {
  echo "$*"
  exit 1
}

# write_config <container> <mise.toml content>
write_config() {
  docker exec "$1" bash -c 'mkdir -p "$1" && printf "%s\n" "$2" >"$1/mise.toml"' _ "$ws" "$2"
}

# in_ws <container> <command...>
in_ws() {
  docker exec -w "$ws" "$@"
}

check_user() {
  got=$(docker exec "$light" bash -c 'echo "$(id -un) $(id -u) $(id -g)"')
  [ "$got" = "vscode 1000 1000" ] || fail "expected 'vscode 1000 1000', got '$got'"
}

check_no_sudo() {
  if docker exec "$light" sudo -n true; then
    fail "sudo -n true succeeded"
  fi
}

check_excluded_tools() {
  docker exec "$light" bash -lc '
    status=0
    for tool in docker gcc node nvim claude; do
      if command -v "$tool"; then echo "$tool must not be in the image"; status=1; fi
    done
    exit $status'
}

check_default_settings() {
  docker exec "$light" mise --version
  for shell in -c -lc -ic; do
    vars=$(docker exec "$light" bash "$shell" env | grep '^MISE_' || true)
    [ -z "$vars" ] || fail "MISE variables in bash $shell: $vars"
  done
  # shellcheck disable=SC2016
  found=$(docker exec "$light" bash -c 'cd "$HOME" && ls -d /etc/mise* .config/mise* .mise* mise*.toml .tool-versions 2>/dev/null || true')
  [ -z "$found" ] || fail "mise configuration found: $found"
  configs=$(docker exec -w / "$light" mise config ls --no-header)
  [ -z "$configs" ] || fail "mise loads configuration: $configs"
}

# Run no 'mise install', 'run', 'exec' or 'watch' in this container: they trust the file.
# 'mise env' must run without a terminal, or it trusts the file too.
check_trust() {
  write_config "$light" '[env]
SMOKE = "1"'
  if out=$(in_ws "$light" mise env 2>&1); then
    fail "mise env loaded an untrusted file: $out"
  fi
  echo "$out"
  grep -q 'not trusted' <<<"$out" || fail "the error does not say the file is not trusted"
  grep -q 'mise trust' <<<"$out" || fail "the error does not say how to trust it"
}

check_path() {
  write_config "$path" '[tools]
jq = "latest"'
  in_ws "$path" mise install
  in_ws "$path" jq --version
  for shell in -lc -ic; do
    got=$(in_ws "$path" bash "$shell" 'command -v jq')
    [ "$got" = "$shims/jq" ] || fail "bash $shell finds jq at '$got'"
    in_ws "$path" bash "$shell" 'jq --version'
  done
  count=$(in_ws "$path" bash -lc 'echo "$PATH"' | tr : '\n' | grep -cx "$shims" || true)
  [ "$count" = 1 ] || fail "the shims folder is $count times on the login PATH"
}

check_volume() {
  config='[tools]
jq = "1.8.1"'
  docker start "$first" >/dev/null
  docker exec "$first" bash -c '[ "$(id -un)" = vscode ] && touch "$HOME/.local/share/mise/smoke"' ||
    fail "vscode cannot write to the empty volume"
  write_config "$first" "$config"
  in_ws "$first" mise install
  docker rm -f "$first" >/dev/null

  # This container has no network, so nothing can be downloaded again.
  docker start "$second" >/dev/null
  write_config "$second" "$config"
  got=$(in_ws "$second" jq --version)
  [ "$got" = "jq-1.8.1" ] || fail "expected jq-1.8.1, got '$got'"
}

check_install() {
  write_config "$install" '[tools]
node = "latest"
python = "latest"
go = "latest"
terraform = "latest"
"vfox:mise-plugins/vfox-yarn" = "latest"'
  in_ws "$install" mise install
  # shellcheck disable=SC2016
  in_ws "$install" bash -c '
    status=0
    check() {
      tool=$1
      shift
      want=$(mise current "$tool")
      out=$("$@" 2>&1) || { echo "$tool does not run: $out"; status=1; return; }
      got=$(echo "$out" | grep -Eo "[0-9]+\.[0-9]+\.[0-9]+" | head -n 1)
      echo "$tool: requested $want, reports $got"
      [ -n "$want" ] && [ "$got" = "$want" ] || status=1
    }
    check node node --version
    check python python --version
    check go go version
    check terraform terraform version
    check vfox:mise-plugins/vfox-yarn yarn --version
    exit $status'
}

check_size() {
  arch=$(docker image inspect -f '{{.Architecture}}' "$image")
  bytes=$(docker save "$image" | gzip | wc -c | tr -d ' ')
  echo "compressed size: $((bytes / 1000000)).$((bytes / 100000 % 10)) MB ($arch)"
  limit=${MAX_SIZE_MB:-}
  if [ -z "$limit" ] && [ "$arch" = amd64 ]; then
    limit=200
  fi
  [ -z "$limit" ] || [ "$bytes" -le $((limit * 1000000)) ] ||
    fail "the image is over the limit of $limit MB"
}

# Containers are created here, so that cleanup never races with a running check.
for name in "$light" "$path" "$install"; do
  docker run -d --name "$name" "$image" sleep infinity >/dev/null
done
docker volume create "$volume" >/dev/null
mount=$volume:/home/vscode/.local/share/mise
docker create --name "$first" -v "$mount" "$image" sleep infinity >/dev/null
docker create --name "$second" -v "$mount" --network none "$image" sleep infinity >/dev/null

checks="user no_sudo excluded_tools default_settings trust path volume install size"
for check in $checks; do
  "check_$check" >"$logs/$check" 2>&1 &
  pids+=($!)
done

failed=""
i=0
for check in $checks; do
  if wait "${pids[$i]}"; then
    echo "PASS $check"
    if [ "$check" = size ]; then
      cat "$logs/$check"
    fi
  else
    echo "FAIL $check"
    sed 's/^/  /' "$logs/$check"
    failed="$failed $check"
  fi
  i=$((i + 1))
done
pids=()

if [ -n "$failed" ]; then
  echo "FAILED for $image:$failed"
  exit 1
fi
echo "OK $image"
