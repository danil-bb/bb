#!/usr/bin/env bash
set -euo pipefail

target=${1:?Specify the SSH alias of the Docker host}
[[ "$target" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.@-]*$ ]]
cd "$(git rev-parse --show-toplevel)"
revision=$(git rev-parse HEAD)
source_url=https://github.com/danil-bb/bb.git
verify_head() {
  test "$(git ls-remote --exit-code "$source_url" refs/heads/production | cut -f1)" = "$revision" || {
    echo 'This checkout is not the current production commit' >&2
    exit 1
  }
}
verify_head
release=$(mktemp -d)
trap 'rm -r -- "$release"' EXIT
bash ops/bb-server/build.sh "$release/context"
verify_head
cp ops/bb-server/smoke.sh "$release/smoke.sh"
COPYFILE_DISABLE=1 tar -C "$release" -czf - context smoke.sh |
  ssh -T -o BatchMode=yes "$target" '
    set -eu
    dir=$(mktemp -d)
    trap "rm -r -- \"$dir\"" EXIT
    tar -xzf - -C "$dir" --no-same-owner
    cd "$dir"
    revision=$(cat context/REVISION)
    printf "%s\\n" "$revision" | grep -Eq "^[0-9a-f]{40}$"
    image=bb-server:git-$revision
    if docker image inspect "$image" >/dev/null 2>&1; then
      echo "Image exists, verifying it"
    else
      docker build --network=none --build-arg REVISION="$revision" -t "$image" context
    fi
    bash smoke.sh "$image" "$revision"
    echo "Ready: $image"
  '
