# Agent and verifier image for pi-mono-auto-6f8288bb (SWE-Together-Verified, MLE-86).
#
# Built on the prebuilt task image this task pinned at upstream 811a70a,
# referenced by digest so the build is reproducible. That image already holds
# the checkout at the base commit and the git seal; the recipe that produced
# it is in this file's git history.
FROM ghcr.io/togetherbench/multi-user-turn-codebench/pi-mono-auto-6f8288bb:ec87a685b3fd@sha256:074117c856a6c4ffd2a3191b8ce2062f9ee3484440fd2c6db14cd7b0fa6fd005

# /workspace/pi-mono belongs to `agent`, but tests/test.sh runs as root, and
# git refuses a repository owned by another user. Every bare `git diff` or
# `git show` in test.sh then returned nothing, so diff-scoped gates (such as
# "typecheck the changed .ts files") passed without checking anything.
RUN git config --system --add safe.directory '*'

# The base recipe ran `npm ci --ignore-scripts 2>/dev/null || true` and no
# build. At this base commit package-lock.json is out of sync with
# package.json, so `npm ci` failed silently: no node_modules, and the
# workspace packages (pi-ai, pi-agent-core, ...) were never built, so the
# test suites could not load. Install from the lockfile with `npm install`
# (then restore the lockfile it rewrites), build every workspace package in
# the order of the root `build` script, and fail the image build on any
# error. pi-ai is compiled with tsgo directly: its `build` script first
# regenerates src/models.generated.ts from live provider APIs, which would
# change a tracked file and make the build non-reproducible.
RUN set -eux; \
    cd /workspace/pi-mono; \
    npm install --ignore-scripts --no-audit --no-fund; \
    git checkout -- package-lock.json; \
    (cd packages/tui && npm run build); \
    (cd packages/ai && npx tsgo -p tsconfig.build.json); \
    for p in agent coding-agent mom web-ui pods; do (cd "packages/$p" && npm run build); done; \
    test -z "$(git status --porcelain)"; \
    chown -R agent:agent /workspace/pi-mono

WORKDIR /workspace/pi-mono
