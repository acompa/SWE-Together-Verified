# Agent and verifier image for hyperswitch-9465 (SWE-Together-Verified, MLE-86).
#
# Built on the prebuilt task image this task pinned at upstream 811a70a,
# referenced by digest so the build is reproducible. That image already holds
# the checkout at the base commit, the git seal and the DNS sinkhole; its
# recipe (FROM the private hyperswitch-dev base) is in this file's git
# history. The layers below add what tests/test.sh needs and the image lacks:
#   - python3: every test.sh computes its final reward in python3 blocks;
#   - nodejs: hyperswitch-9063 grades locale.js with node, and test.sh's own
#     `apt-get install nodejs` runs without `apt-get update` and fails.
FROM ghcr.io/togetherbench/multi-user-turn-codebench/hyperswitch-9465:2937634b1e2b@sha256:c138f880113e55224f4b76dc525c7942fb8d6b93f4de11f559ada1a675e44c33

RUN apt-get update -qq \
    && apt-get install -y -qq --no-install-recommends python3 nodejs > /dev/null \
    && rm -rf /var/lib/apt/lists/* \
    && python3 --version && node --version

# The workspace declares rust-version 1.85.0; the image ships only 1.82.0, so
# every `cargo check` exits 101 before compiling. Install 1.85.0 and make it
# the default.
ENV RUST_VERSION=1.85.0
RUN rustup toolchain install 1.85.0 --profile minimal \
    && rustup default 1.85.0 \
    && rustc --version | grep -q '^rustc 1\.85\.0'

# Cargo.lock pulls several crates from github.com, which the DNS sinkhole
# blocks at run time, so cargo cannot even resolve the workspace in the
# container. Fetch every locked dependency now, while the build has network.
RUN cd /workspace/hyperswitch \
    && cargo fetch --locked \
    && rm -rf /usr/local/cargo/registry/src

WORKDIR /workspace/hyperswitch
