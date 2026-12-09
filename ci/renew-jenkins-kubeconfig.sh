#!/usr/bin/env bash
set -euo pipefail

if (( EUID == 0 )); then
    echo "Run this from the cluster owner's regular Ubuntu terminal." >&2
    exit 1
fi

kubectl_bin="${KUBECTL:-kubectl}"
context=kind-adaptiveops
config=/var/lib/jenkins/.kube/config
sudo -v

umask 077
temp_dir=$(mktemp -d)
trap 'rm -rf -- "$temp_dir"' EXIT
"$kubectl_bin" --context "$context" config view --minify --flatten --raw -o json |
    jq -e '{apiVersion:"v1", kind:"Config", clusters, contexts, "current-context":."current-context"} |
           .contexts[0].context.user = "adaptiveops-jenkins"' > "$temp_dir/cluster.json"

"$kubectl_bin" --context "$context" -n default create token adaptiveops-jenkins --duration=24h |
    jq -eRs --slurpfile config "$temp_dir/cluster.json" '
        sub("\n$"; "") | select(length > 0) as $token |
        $config[0] + {users:[{name:"adaptiveops-jenkins",user:{token:$token}}]}'     > "$temp_dir/jenkins.json"

identity=$(sudo -u jenkins -- sh -ec '
    umask 077
    dir=$1
    mkdir -p -- "$dir"
    temp=$(mktemp "$dir/.config.XXXXXXXX")
    trap '\''rm -f -- "$temp"'\'' EXIT
    cat > "$temp"
    username=$("$2" --kubeconfig "$temp" --context kind-adaptiveops auth whoami -o json |
        jq -er ".status.userInfo.username")
    test "$username" = system:serviceaccount:default:adaptiveops-jenkins
    if test -f "$dir/config"; then
        backup=$(mktemp "$dir/config.backup.XXXXXXXX")
        cat "$dir/config" > "$backup"
        echo "Previous kubeconfig backup: $backup" >&2
    fi
    mv -- "$temp" "$dir/config"
    echo "$username"
' sh "$(dirname "$config")" "$kubectl_bin" < "$temp_dir/jenkins.json")
printf 'Verified Jenkins identity: %s\n' "$identity"
