#!/usr/bin/env bash
set -euo pipefail
kubectl -n demo rollout status deployment/app --timeout=180s
kubectl -n demo rollout status deployment/prometheus --timeout=180s
kubectl -n demo rollout status deployment/grafana --timeout=180s
node_ip="$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')"
echo "Application response:"
curl -fsS "http://$node_ip:30080/"; echo
echo "Metrics endpoint:"
curl -fsS "http://$node_ip:30080/metrics" | sed -n '1,15p'
echo "Flux status:"
flux get sources git
flux get kustomizations
echo "Workloads:"
kubectl -n demo get pods,svc
