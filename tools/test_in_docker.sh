#!/bin/bash
# Run the full suite with every toolchain in Docker, as GitHub Actions does.
# Needs only Docker and about 15 GB of disk. Compiles all 55 implementations from
# source and fails if any of them fails or is skipped.
#
# Files it creates belong to root; use a separate clone if that is a problem.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"

bash "$REPO/tools/build_docker_langs.sh" "$@"

docker build -f "$REPO/tools/Dockerfile.ci" -t oshash-ci "$REPO"

# Haskell has no build step in test_all.sh (the dev host has no GHC).
docker run --rm -v "$REPO:/repo" -w /repo -e OSHASH_REQUIRE_ALL=1 oshash-ci bash -c '
    set -e
    (cd implementations/haskell && ghc -O2 -o oshash oshash.hs)
    bash test_all.sh
'
