#!/usr/bin/env bash
set -euo pipefail

image=${1:?Specify the image}
revision=${2:?Specify the full Git SHA}
[[ "$revision" =~ ^[0-9a-f]{40}$ ]]
test "$(docker image inspect -f '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$image")" = "$revision"
container=$(docker run --network none --detach --rm --tmpfs /data:rw,uid=1000,gid=1000,mode=0700 \
  --memory=1536m --cpus=1 --pids-limit=384 -e BB_TELEMETRY=false \
  -e BB_APP_URL=http://127.0.0.1:38886 -e BB_SERVER_BIND_HOST=127.0.0.1 "$image")
trap 'docker stop -t 10 "$container" >/dev/null 2>&1 || true' EXIT
for ((i=0;i<60;i++)); do
  if ! docker inspect -f '{{.State.Running}}' "$container" 2>/dev/null | grep -qx true; then
    echo "Smoke container exited" >&2
    exit 1
  fi
  if docker exec "$container" node -e 'fetch("http://127.0.0.1:38886/health",{signal:AbortSignal.timeout(2000)}).then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))'; then
    docker exec -i "$container" node --input-type=module - "$revision" <<'NODE'
import fs from "node:fs";
import assert from "node:assert/strict";
const root = "/opt/bb/node_modules/bb-app/app/dist";
assert.equal(fs.readFileSync("/opt/bb/REVISION", "utf8").trim(), process.argv[2]);
const read = async path => {
  const res = await fetch("http://127.0.0.1:38886" + path, {signal: AbortSignal.timeout(10000)});
  assert.equal(res.status, 200);
  return Buffer.from(await res.arrayBuffer());
};
const html = (await read("/")).toString();
const entry = html.match(/src="(\/assets\/index-[\w-]+\.js)"/)?.[1];
assert.ok(entry);
const thread = fs.readdirSync(root+"/assets").filter(n => /^thread-detail-[\w-]+\.js$/.test(n));
assert.equal(thread.length, 1);
for (const path of [entry, "/assets/"+thread[0]]) {
  assert.ok((await read(path)).equals(fs.readFileSync(root+path)));
  console.log(path);
}
console.log("BB smoke check passed", process.argv[2]);
NODE
    exit 0
  fi
  sleep 2
done
echo "Smoke check timed out" >&2
exit 1
