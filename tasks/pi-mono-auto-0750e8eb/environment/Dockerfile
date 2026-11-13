# Agent and verifier image for pi-mono-auto-0750e8eb (SWE-Together-Verified, MLE-86).
#
# Built on the prebuilt task image this task pinned at upstream 811a70a,
# referenced by digest so the build is reproducible. That image already holds
# the checkout at the base commit and the git seal; the recipe that produced
# it is in this file's git history.
FROM ghcr.io/togetherbench/multi-user-turn-codebench/pi-mono-auto-0750e8eb:98f2cb46fa0a@sha256:a8efdb6e8ea1dfbf2eda2ed00cf8205e9cd258b592f0185e6c610e2668a84df0

# The base image's default user is `agent`; the layers below need root.
USER root

# /workspace/pi-mono belongs to `agent`, but tests/test.sh runs as root, and
# git refuses a repository owned by another user. Every bare `git diff` or
# `git show` in test.sh then returned nothing, so diff-scoped gates (such as
# "typecheck the changed .ts files") passed without checking anything.
RUN git config --system --add safe.directory '*'

WORKDIR /workspace/pi-mono
USER agent
