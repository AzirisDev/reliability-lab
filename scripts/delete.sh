#!/usr/bin/env bash
# Delete the lab cluster and its local registry. All actors are lost.
set -euo pipefail
cd "$(dirname "$0")/.."
source ./lab.env
cd "${SUBSTRATE_DIR:-$HOME/substrate}"
./hack/delete-kind-cluster.sh
