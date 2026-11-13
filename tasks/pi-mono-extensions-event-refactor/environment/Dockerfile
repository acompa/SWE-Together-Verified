# Agent and verifier image for pi-mono-extensions-event-refactor (SWE-Together-Verified, MLE-86).
#
# Built on the prebuilt task image this task pinned at upstream 811a70a,
# referenced by digest so the build is reproducible. That image already holds
# the checkout at the base commit and the git seal; the recipe that produced
# it is in this file's git history.
FROM ghcr.io/togetherbench/multi-user-turn-codebench/pi-mono-extensions-event-refactor:a0bfa0e501e9@sha256:3dee07a4e188085a6e274d904ad6333de6ea14cd3c329bdd3311ba9ce3d55fb8

# /workspace/pi-mono belongs to `agent`, but tests/test.sh runs as root, and
# git refuses a repository owned by another user. Every bare `git diff` or
# `git show` in test.sh then returned nothing, so diff-scoped gates (such as
# "typecheck the changed .ts files") passed without checking anything.
RUN git config --system --add safe.directory '*'

WORKDIR /workspace/pi-mono
