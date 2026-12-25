#!/usr/bin/env bash
# Build the whole lab: cluster, Substrate, CLI, parking demo, 4 actors.
# Warning: replaces any existing kind cluster named "kind".
set -euo pipefail
cd "$(dirname "$0")/.."
source ./lab.env
LAB="$PWD"
SRC="${SUBSTRATE_DIR:-$HOME/substrate}"

if [ ! -d "$SRC" ]; then
  git clone --branch "$SUBSTRATE_VERSION" --depth 1 \
    https://github.com/agent-substrate/substrate.git "$SRC"
fi
found="$(git -C "$SRC" describe --tags)"
if [ "$found" != "$SUBSTRATE_VERSION" ]; then
  echo "error: $SRC is at $found, expected $SUBSTRATE_VERSION" >&2
  exit 1
fi

cd "$SRC"
hack/create-kind-cluster.sh
go run ./cmd/ate-setup deploy ate-system \
  --credential-provider='{"name":"k8s.io"}' \
  --ingress-allowed-spiffe-ids=spiffe://cluster.local/ns/ate-system/sa/atenet-client
go install ./cmd/kubectl-ate
go run ./cmd/ate-setup deploy demo parking
for id in p1 p2 p3 p4; do
  kubectl ate create actor "$id" -a ate-demo-parking --template parking
done

kubectl apply -k "$LAB/monitoring"
kubectl -n monitoring rollout status deployment/grafana --timeout=5m

kubectl ate get actors -a ate-demo-parking
echo "Lab ready in $((SECONDS / 60))m $((SECONDS % 60))s"
