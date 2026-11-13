# Agent and verifier image for hyperswitch-8389 (SWE-Together-Verified, MLE-86).
#
# Built on the prebuilt task image this task pinned at upstream 811a70a,
# referenced by digest so the build is reproducible. That image already holds
# the checkout at the base commit, the git seal and the DNS sinkhole; its
# recipe (FROM the private hyperswitch-dev base) is in this file's git
# history. The layers below add what tests/test.sh needs and the image lacks:
#   - python3: every test.sh computes its final reward in python3 blocks;
#   - nodejs: hyperswitch-9063 grades locale.js with node, and test.sh's own
#     `apt-get install nodejs` runs without `apt-get update` and fails.
FROM ghcr.io/togetherbench/multi-user-turn-codebench/hyperswitch-8389:3ce2a32f825c@sha256:907186177ef89f9adca0a4e398ff55e8098b09cb545f098cb04742516a0fde1d

RUN apt-get update -qq \
    && apt-get install -y -qq --no-install-recommends python3 nodejs > /dev/null \
    && rm -rf /var/lib/apt/lists/* \
    && python3 --version && node --version

WORKDIR /workspace/hyperswitch
