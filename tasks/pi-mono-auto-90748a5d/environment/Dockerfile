# Agent and verifier image for pi-mono-auto-90748a5d (SWE-Together-Verified, MLE-86).
#
# Built on the prebuilt task image this task pinned at upstream 811a70a,
# referenced by digest so the build is reproducible. That image already holds
# the checkout at the base commit and the git seal; the recipe that produced
# it is in this file's git history.
FROM ghcr.io/togetherbench/multi-user-turn-codebench/pi-mono-auto-90748a5d:8f0e90291656@sha256:20f354e012a4f47f22809a229c777e42dea31e7dfa29e37f4c3b81e2105bd2e5

# The base image's default user is `agent`; the layers below need root.
USER root

# /workspace/pi-mono belongs to `agent`, but tests/test.sh runs as root, and
# git refuses a repository owned by another user. Every bare `git diff` or
# `git show` in test.sh then returned nothing, so diff-scoped gates (such as
# "typecheck the changed .ts files") passed without checking anything.
RUN git config --system --add safe.directory '*'

WORKDIR /workspace/pi-mono
USER agent
