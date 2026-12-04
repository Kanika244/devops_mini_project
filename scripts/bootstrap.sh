#!/usr/bin/env bash
set -euo pipefail
: "${GITHUB_USER:?Set GITHUB_USER to your GitHub username}"
REPO="${REPO:-devops-mini-project}"
for command in kubectl curl tar sha256sum; do command -v "$command" >/dev/null; done
kubectl wait --for=condition=Ready nodes --all --timeout=180s
minor="$(kubectl get --raw /version | python3 -c 'import json,sys; print(int(json.load(sys.stdin)["minor"].rstrip("+")))')"
# Retain compatibility with older playgrounds. The preflight check is authoritative.
if (( minor >= 35 )); then default_flux=2.10.1
elif (( minor >= 32 )); then default_flux=2.7.5
else echo "Use a Kubernetes 1.32+ playground." >&2; exit 1; fi
FLUX_VERSION="${FLUX_VERSION:-$default_flux}"
case "$(uname -m)" in x86_64) arch=amd64 ;; aarch64|arm64) arch=arm64 ;; *) echo "Unsupported architecture"; exit 1 ;; esac
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
asset="flux_${FLUX_VERSION}_linux_${arch}.tar.gz"
base="https://github.com/fluxcd/flux2/releases/download/v${FLUX_VERSION}"
curl -fsSL --retry 3 "$base/$asset" -o "$tmp_dir/$asset"
curl -fsSL --retry 3 "$base/flux_${FLUX_VERSION}_checksums.txt" -o "$tmp_dir/checksums.txt"
(cd "$tmp_dir"; awk -v asset="$asset" '$2 == asset {print}' checksums.txt > selected-checksum.txt
 test -s selected-checksum.txt
 sha256sum -c selected-checksum.txt)
tar -xzf "$tmp_dir/$asset" -C "$tmp_dir" flux
install -m 0755 "$tmp_dir/flux" /usr/local/bin/flux
flux check --pre
flux install --components=source-controller,kustomize-controller
kubectl create namespace demo --dry-run=client -o yaml | kubectl apply -f -
if ! kubectl -n demo get secret grafana-admin >/dev/null 2>&1; then
  password="$(python3 -c 'import secrets; print(secrets.token_urlsafe(24))')"
  kubectl -n demo create secret generic grafana-admin --from-literal=password="$password"
fi
flux create source git devops-mini \
  --url="https://github.com/${GITHUB_USER}/${REPO}.git" \
  --branch=master --interval=30s --export | kubectl apply -f -
flux create kustomization devops-mini \
  --source=GitRepository/devops-mini --path=./k8s \
  --prune=true --interval=30s --wait=true --health-check-timeout=5m \
  --export | kubectl apply -f -
flux reconcile kustomization devops-mini --with-source --timeout=6m
kubectl -n demo rollout status deployment/app --timeout=180s
kubectl -n demo rollout status deployment/prometheus --timeout=180s
kubectl -n demo rollout status deployment/grafana --timeout=180s
echo "Ready. App: Traffic port 30080; Grafana: Traffic port 30300."
echo "Grafana username: admin"
echo "Read password: kubectl -n demo get secret grafana-admin -o jsonpath='{.data.password}' | base64 -d; echo"
