ARG RUNTIME=bb-server:0.51.0
FROM ${RUNTIME}
ARG REVISION
USER root
RUN --mount=type=bind,target=/release,ro \
    set -eu; cd /release; \
    sha256sum --quiet -c SHA256SUMS; \
    test "$(cat REVISION)" = "$REVISION"; \
    printf '%s\n' "$REVISION" | grep -Eq '^[0-9a-f]{40}$'; \
    cd /opt/bb/node_modules; \
    test ! -e bb-app/node_modules; \
    mkdir bb-app.new; \
    tar -xzf /release/bb-app.tgz --strip-components=1 --no-same-owner -C bb-app.new; \
    node -e 'const a=require("node:assert/strict"); const old=require("./bb-app/package.json"), next=require("./bb-app.new/package.json"); for(const k of ["name","version","bin","dependencies","optionalDependencies"]) a.deepEqual(next[k],old[k],k)'; \
    test -s bb-app.new/app/dist/index.html; \
    test -x bb-app.new/dist/bb-server.js; \
    test -d bb-app.new/server/dist/builtin-plugins; \
    node -e 'const fs=require("node:fs");fs.rmSync("bb-app",{recursive:true});fs.renameSync("bb-app.new","bb-app")'; \
    cp /release/REVISION /opt/bb/REVISION
LABEL org.opencontainers.image.source="https://github.com/danil-bb/bb" \
      org.opencontainers.image.revision="${REVISION}"
USER node
