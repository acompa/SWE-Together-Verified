# Agent and verifier image for hyperswitch-8377 (SWE-Together-Verified, MLE-86).
#
# Built on the prebuilt task image this task pinned at upstream 811a70a,
# referenced by digest so the build is reproducible. That image already holds
# the checkout at the base commit, the git seal and the DNS sinkhole; its
# recipe (FROM the private hyperswitch-dev base) is in this file's git
# history. The layers below add what tests/test.sh needs and the image lacks:
#   - python3: every test.sh computes its final reward in python3 blocks;
#   - nodejs: hyperswitch-9063 grades locale.js with node, and test.sh's own
#     `apt-get install nodejs` runs without `apt-get update` and fails.
FROM ghcr.io/togetherbench/multi-user-turn-codebench/hyperswitch-8377:b71a4463b2a7@sha256:3007ad54289158a9ae002b1fae843051f37a58c060636c531f5d18114181e266

RUN apt-get update -qq \
    && apt-get install -y -qq --no-install-recommends python3 nodejs > /dev/null \
    && rm -rf /var/lib/apt/lists/* \
    && python3 --version && node --version

WORKDIR /workspace/hyperswitch
