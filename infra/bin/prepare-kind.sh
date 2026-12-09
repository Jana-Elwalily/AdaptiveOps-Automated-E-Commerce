#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
mode="${1:?Specify cluster or platform}"
case "$mode" in
    cluster|platform) ;;
    *) echo "Specify cluster or platform." >&2; exit 2 ;;
esac

context=kind-adaptiveops
cluster=adaptiveops
kubectl_bin="${KUBECTL:-kubectl}"
node_image="kindest/node:v1.34.0@sha256:7416a61b42b1662ca6ca89f02028ac133a309a2a30ba309614e8ec94d976dc5a"
services=(user-service product-service cart-service order-service frontend)

kube() { "$kubectl_bin" --context "$context" "$@"; }

# One bootstrap per host. Jenkins manages image changes after initial deployment.
umask 077
mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/adaptiveops"
exec 9>"${XDG_STATE_HOME:-$HOME/.local/state}/adaptiveops/bootstrap.lock"
flock -n 9

docker info --format '{{.ServerVersion}}' >/dev/null
clusters=$(kind get clusters)
if ! grep -Fxq "$cluster" <<< "$clusters"; then
    kind create cluster --name "$cluster" --image "$node_image" --retain --wait 180s
    echo "[changed] Created kind cluster"
fi
kube wait --for=condition=Ready node --all --timeout=180s

if [[ "$mode" == cluster ]]; then
    exit 0
fi

if [[ -z "$(helm list -n traefik --kube-context "$context" --filter '^traefik$' -q)" ]]; then
    helm upgrade --install traefik traefik \
        --kube-context "$context" --namespace traefik --create-namespace \
        --repo https://traefik.github.io/charts --version 43.0.0 \
        -f k8s/ingress/traefik-values.yml --wait --timeout 4m
    echo "[changed] Installed Traefik"
fi
kube -n traefik patch deployment traefik --patch-file k8s/ingress/traefik-startup-patch.yml
kube -n traefik rollout status deployment/traefik --timeout=180s

# Preserve an existing StatefulSet, Service, Deployment or Secret, including any local changes.
create_missing() {
    local file=$1 object kind_name name
    while IFS= read -r object; do
        kind_name=$(jq -r '.kind' <<< "$object")
        name=$(jq -r '.metadata.name' <<< "$object")
        if [[ -z "$(kube -n default get "$kind_name" "$name" --ignore-not-found -o name)" ]]; then
            kube -n default create -f - <<< "$object"
            echo "[changed] Created $kind_name/$name"
        fi
    done < "$file"
}

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
kube -n default create --dry-run=client -f k8s/mongodb.yml -o json > "$tmp/mongo.json"
jq -c 'if .kind == "List" then .items[] else . end' "$tmp/mongo.json" > "$tmp/mongo.jsonl"
create_missing "$tmp/mongo.jsonl"
kube -n default rollout status statefulset/mongodb --timeout=180s

if [[ -z "$(kube -n default get secret adaptiveops-user-auth --ignore-not-found -o name)" ]]; then
    openssl rand -hex 32 | tr -d '\n' |
        kube -n default create secret generic adaptiveops-user-auth --from-file=jwt=/dev/stdin
    echo "[changed] Initialized the bootstrap JWT signing secret"
fi

missing=()
for service in "${services[@]}"; do
    if [[ -z "$(kube -n default get deployment "$service" --ignore-not-found -o name)" ]]; then
        missing+=("$service")
    fi
done

export IMAGE_TAG="${IMAGE_TAG:-bootstrap-$(git rev-parse --short=12 HEAD)}"
if (( ${#missing[@]} )); then
    bash ci/build-images.sh
    for service in "${missing[@]}"; do
        kind load docker-image --name "$cluster" "adaptiveops/$service:$IMAGE_TAG"
    done
    echo "[changed] Loaded bootstrap application images"
fi

for service in "${services[@]}"; do
    kube -n default create --dry-run=client -f "k8s/$service.yml" -o json > "$tmp/app.json"
    jq -c --arg service "$service" --arg tag "$IMAGE_TAG" '
        (if .kind == "List" then .items[] else . end) | if .kind == "Deployment" then
            .spec.template.spec.containers[0] |= (
                .image = ("adaptiveops/" + $service + ":" + $tag) |
                .imagePullPolicy = "IfNotPresent" |
                if $service == "user-service" then
                    .env += [{name:"JWT_SECRET",valueFrom:{secretKeyRef:{name:"adaptiveops-user-auth",key:"jwt"}}}]
                else . end
            )
        else . end
    ' "$tmp/app.json" > "$tmp/app.jsonl"
    create_missing "$tmp/app.jsonl"
done

kube -n default apply -f k8s/ingress/adaptiveops-ingress.yml -f k8s/ci/jenkins-rbac.yml
kube apply -k k8s/metrics-server
kube -n default apply -f k8s/cart-service-hpa.yml -f k8s/frontend-hpa.yml \
    -f k8s/order-service-hpa.yml -f k8s/product-service-hpa.yml -f k8s/user-service-hpa.yml
kube create namespace monitoring --dry-run=client -o yaml | kube apply -f -
if [[ -z "$(kube -n monitoring get secret grafana-admin --ignore-not-found -o name)" ]]; then
    openssl rand -hex 24 | tr -d '\n' |
        kube -n monitoring create secret generic grafana-admin --from-file=password=/dev/stdin
    echo "[changed] Initialized Grafana admin credential"
fi
kube apply -k monitoring
kube apply -f k8s/ci/jenkins-monitoring-rbac.yml

for service in "${services[@]}"; do
    kube -n default rollout status "deployment/$service" --timeout=180s
done
kube wait --for=condition=Available apiservice/v1beta1.metrics.k8s.io --timeout=180s
for service in prometheus grafana kube-state-metrics; do
    kube -n monitoring rollout status "deployment/$service" --timeout=180s
done
kube -n default get deployment,statefulset,pvc,hpa

# Verify the deployed catalog through the same ingress as the presentation.
(
    "$kubectl_bin" --context "$context" -n traefik port-forward --address 127.0.0.1 svc/traefik 18080:80 > "$tmp/traefik.log" 2>&1 &
    forward_pid=$!
    trap 'kill "$forward_pid" 2>/dev/null || true; wait "$forward_pid" 2>/dev/null || true' EXIT
    for _ in {1..25}; do
        if ! kill -0 "$forward_pid" 2>/dev/null; then
            cat "$tmp/traefik.log" >&2
            exit 1
        fi
        if grep -Fq 'Forwarding from 127.0.0.1:18080' "$tmp/traefik.log"; then
            python3 ci/smoke_test.py http://127.0.0.1:18080
            exit $?
        fi
        sleep 1
    done
    cat "$tmp/traefik.log" >&2
    exit 1
)
