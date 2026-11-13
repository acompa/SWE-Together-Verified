# Agent and verifier image for hyperswitch-8084 (SWE-Together-Verified, MLE-86).
#
# Built on the prebuilt task image this task pinned at upstream 811a70a,
# referenced by digest so the build is reproducible. That image already holds
# the checkout at the base commit, the git seal and the DNS sinkhole; its
# recipe (FROM the private hyperswitch-dev base) is in this file's git
# history. The layers below add what tests/test.sh needs and the image lacks:
#   - python3: every test.sh computes its final reward in python3 blocks;
#   - nodejs: hyperswitch-9063 grades locale.js with node, and test.sh's own
#     `apt-get install nodejs` runs without `apt-get update` and fails.
FROM ghcr.io/togetherbench/multi-user-turn-codebench/hyperswitch-8084:4d27613167a4@sha256:f3f6da3cfe7523aadebeefee282e902deef6292606c19d0cd7760e85d6d24a82

RUN apt-get update -qq \
    && apt-get install -y -qq --no-install-recommends python3 nodejs > /dev/null \
    && rm -rf /var/lib/apt/lists/* \
    && python3 --version && node --version

WORKDIR /workspace/hyperswitch
