#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 || "$1" != /* || -e "$1" ]]; then
  echo "Usage: bash ops/bb-server/build.sh /absolute/path/to/new-output-directory" >&2
  exit 2
fi
out=$1
cd "$(git rev-parse --show-toplevel)"
revision=$(git rev-parse HEAD)
if [[ -n $(git status --porcelain --untracked-files=normal) ]]; then
  echo 'Build from a clean checkout.' >&2
  exit 1
fi
test "pnpm@$(pnpm --version)" = "$(node -p 'require("./package.json").packageManager')"
export TURBO_TELEMETRY_DISABLED=1
pnpm install --filter bb --filter bb-app... --filter @bb/db... \
  --filter @bb/app... --filter @bb/server... --filter @bb/bundled-plugins... \
  --filter @bb/host-daemon... --filter @bb/cli... --filter @bb/sdk... \
  --filter @get-bb/plugin-sdk... --filter @bb/scripts... \
  --frozen-lockfile --ignore-scripts --prefer-offline
pnpm exec turbo run test typecheck --filter=@bb/thread-view --cache=local:rw
pnpm exec turbo run typecheck --filter=@bb/app --cache=local:rw
pnpm exec turbo run test --filter=@bb/app --cache=local:rw -- \
  src/components/thread/timeline/ThreadTimelineRows.deferred-details.test.tsx \
  src/components/thread/pending-interactions/ThreadPendingInteractionBanner.test.tsx
pnpm exec turbo run build --filter=bb-app --concurrency=2 --cache=local:rw
test "$(git rev-parse HEAD)" = "$revision"
git diff --exit-code HEAD -- .
mkdir -p "$out"
(
  cd packages/bb-app
  npm pack --pack-destination "$out" --silent
)
mv "$out"/bb-app-*.tgz "$out/bb-app.tgz"
cp ops/bb-server/Dockerfile "$out/"
printf '%s\n' "$revision" > "$out/REVISION"
(
  cd "$out"
  shasum -a 256 Dockerfile bb-app.tgz REVISION > SHA256SUMS
)
echo "Prepared $revision"
