#!/usr/bin/env bash
set -euo pipefail

kubectl_bin="${KUBECTL:-kubectl}"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/adaptiveops/presentation"
mode="${1:-check}"
umask 077
mkdir -p "$state_dir"
exec 9>"$state_dir/lock"
flock -n 9

kube() { "$kubectl_bin" --context kind-adaptiveops --request-timeout=12s "$@"; }

owned_forward() {
    local pid=$1 namespace=$2 service=$3 mapping=$4
    local -a args
    [[ "$pid" =~ ^[1-9][0-9]*$ && -r "/proc/$pid/cmdline" ]] || return 1
    mapfile -d '' -t args < "/proc/$pid/cmdline"
    [[ "${args[*]}" == *"--context kind-adaptiveops -n $namespace port-forward --address 127.0.0.1 svc/$service $mapping"* ]]
}

forward() {
    local namespace=$1 service=$2 mapping=$3 url=$4 pid_file="$state_dir/$2.pid"
    local pid=''
    if [[ -f "$pid_file" ]]; then
        read -r pid < "$pid_file"
    fi

    if [[ "$mode" == stop ]]; then
        if owned_forward "$pid" "$namespace" "$service" "$mapping"; then
            kill "$pid"
        fi
        rm -f -- "$pid_file"
        return
    fi

    if [[ "$mode" == start ]] && ! owned_forward "$pid" "$namespace" "$service" "$mapping"; then
        setsid nohup "$kubectl_bin" --context kind-adaptiveops -n "$namespace" port-forward \
            --address 127.0.0.1 "svc/$service" "$mapping" \
            > "$state_dir/$service.log" 2>&1 </dev/null 9>&- &
        pid=$!
        printf '%s\n' "$pid" > "$pid_file"
        local ready=false
        for _ in {1..20}; do
            if ! kill -0 "$pid" 2>/dev/null; then
                break
            fi
            if grep -Fq "Forwarding from 127.0.0.1:${mapping%%:*}" "$state_dir/$service.log"; then
                ready=true
                break
            fi
            sleep 0.5
        done
        if [[ "$ready" != true ]]; then
            echo "Could not start $service. Inspect $state_dir/$service.log." >&2
            if owned_forward "$pid" "$namespace" "$service" "$mapping"; then
                kill "$pid"
            fi
            rm -f -- "$pid_file"
            return 1
        fi
    fi

    if curl -fsS --max-time 5 "$url" >/dev/null; then
        local authority=${url#*://}
        printf '%-12s http://%s\n' "$service" "${authority%%/*}"
    else
        echo "Unavailable $url" >&2
        return 1
    fi
}

if [[ "$mode" == stop ]]; then
    forward traefik traefik 8081:80 http://127.0.0.1:8081/
    forward monitoring grafana 3000:3000 http://127.0.0.1:3000/api/health
    forward monitoring prometheus 9090:9090 http://127.0.0.1:9090/-/ready
    exit 0
fi
if [[ "$mode" != start && "$mode" != check ]]; then
    echo "Usage: $0 [start|check|stop]" >&2
    exit 2
fi

status=0
free -h
df -h "$PWD"
docker info --format 'Docker server {{.ServerVersion}}' || status=1
systemctl is-active jenkins || status=1
curl -fsS --max-time 5 http://127.0.0.1:8080/login >/dev/null && \
    echo 'jenkins      http://127.0.0.1:8080' || status=1
kube get node || status=1
kube -n default get deploy,statefulset,pvc,hpa || status=1
kube -n default top pods || status=1
kube -n monitoring get deploy || status=1

forward traefik traefik 8081:80 http://127.0.0.1:8081/ || status=1
forward monitoring grafana 3000:3000 http://127.0.0.1:3000/api/health || status=1
forward monitoring prometheus 9090:9090 http://127.0.0.1:9090/-/ready || status=1
exit "$status"
