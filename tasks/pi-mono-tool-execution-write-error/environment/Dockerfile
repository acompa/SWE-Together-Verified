# Agent and verifier image for pi-mono-tool-execution-write-error (SWE-Together-Verified, MLE-86).
#
# Built on the prebuilt task image this task pinned at upstream 811a70a,
# referenced by digest so the build is reproducible. That image already holds
# the checkout at the base commit and the git seal; the recipe that produced
# it is in this file's git history.
FROM ghcr.io/togetherbench/multi-user-turn-codebench/pi-mono-tool-execution-write-error:a24ed80196fc@sha256:75f6b7081bd217b115ab616b3909ca3c848658da51a1029e3c42196c3cb227a5

# The base image's default user is `agent`; the layers below need root.
USER root

# /workspace/pi-mono belongs to `agent`, but tests/test.sh runs as root, and
# git refuses a repository owned by another user. Every bare `git diff` or
# `git show` in test.sh then returned nothing, so diff-scoped gates (such as
# "typecheck the changed .ts files") passed without checking anything.
RUN git config --system --add safe.directory '*'

WORKDIR /workspace/pi-mono
USER agent
