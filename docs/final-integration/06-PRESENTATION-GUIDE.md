# Presentation guide

## Open the platform

**Do not reapply the legacy application Deployment manifests on the verified cluster.** They can replace the versioned Jenkins images and interfere with the HPA-managed application. The startup script accesses the existing release.

1. Start the Ubuntu VM and sign in as the regular owner. From the repository root, check the existing Docker and Jenkins services with `systemctl is-active docker jenkins`. If either is stopped, use the normal host terminal and start only that service. Verify the existing node container with `docker ps --filter name=adaptiveops-control-plane`. If Docker is active and the existing container is stopped, `docker start adaptiveops-control-plane` starts the same node and its storage.
2. Run `bash infra/bin/presentation.sh start`. It checks VM resources and application health, then establishes three loopback forwards. Run `bash infra/bin/presentation.sh check` to recheck. If the confined kubectl launcher fails, use an installed standalone kubectl. For this VM, the bundled executable also works with `KUBECTL=/snap/kubectl/current/kubectl bash infra/bin/presentation.sh start`.
3. Open [Jenkins](http://127.0.0.1:8080), the [store](http://127.0.0.1:8081), [Grafana](http://127.0.0.1:3000) and [Prometheus](http://127.0.0.1:9090). Jenkins uses the existing user login. Grafana uses user `admin` and the owner-controlled cluster Secret `monitoring/grafana-admin`, key `password`. Retrieve it in a private terminal or password manager away from the projector and screen recording. Do not put the credential in screenshots, shell command arguments, or the repo.

## Jenkins authentication

Use the owner terminal outside Codex to run `bash ci/renew-jenkins-kubeconfig.sh` whenever Jenkins reports Unauthorized at `auth whoami`. The helper asks for local sudo, requests a 24-hour token subject to the API server's policy, validates the correct identity as the Unix user `jenkins`, and saves a mode-0600 backup before replacement. It prints only the identity and backup path. The intended identity is `system:serviceaccount:default:adaptiveops-jenkins`.

## Demonstration sequence

1. Start with [the architecture](03-FINAL-ARCHITECTURE.md) and the source repository. Compare the local audit command `(cd infra/ansible && ansible-playbook site.yml --check)` with the optional AWS Terraform path. Use historical Terraform evidence to show a prior EC2 lifecycle without creating resources.
2. Browse the store and search the seeded catalog. Use `curl -fsS 'http://127.0.0.1:8081/api/products?search=Anker' | jq '.total'` for an API-level demonstration. Preserve the presentation database by doing registration, shopping carts, order creation, and simulated payments only in isolated CI.
3. In Jenkins, show checkout, the image tags, and the two test suites totaling 20 candidate checks. The main job’s Build 8 was the historical success and its Build 9 shows Poll SCM and the credential failure. In the separate local validation job, Build 4 is the repaired success and Build 5 shows deliberate candidate rejection with the store still available. Build 6 shows a simulated post-deployment failure, restoration of Build 4 and successful recovery checks. The temporary job is disabled and retains its build history. Use the [verification report](04-VERIFICATION-REPORT.md) and the [local validation job](http://127.0.0.1:8080/job/AdaptiveOps/job/CI-CD-Integration-Local/).
4. Show `kubectl --context kind-adaptiveops -n default get deploy,sts,pvc,hpa`, then `kubectl --context kind-adaptiveops -n default get ingressroute` and `kubectl --context kind-adaptiveops -n default top pods`. A bound PVC plus reads over Traefik demonstrates database use without restarting MongoDB.
5. In Prometheus, inspect Status → Targets, query `up`, then `sum by (pod) (rate(http_requests_total{service="product-service"}[1m]))`. In Grafana open `AdaptiveOps Overview` and compare request rate, p95 response time, available replicas and resource panels. Request-rate panels need recent instrumented traffic.
6. For a bounded load demonstration, wait for the current build to finish. Watch `kubectl --context kind-adaptiveops -n default get hpa product-service-hpa -w` and start `python3 infra/bin/autoscaling-demo.py --rps 5 --seconds 60` from another terminal. Use the verified 5 requests/s profile for the demo. During stabilization, use the static storefront or Kubernetes to observe availability. Look for pod-level request counters on multiple replicas, an HPA-driven replica change, ready pods and a return to two after the 60-second downscale stabilization period. Show only the transitions observed in the run.

## Troubleshooting and shutdown

- For a closed demo port, rerun the startup script. Its private log directory is `~/.local/state/adaptiveops/presentation/` unless XDG state is configured.
- For blank dashboards, check Prometheus target health, the release label, the selected time range and Grafana's provisioned datasource. Build 8 backend images serve the store and return HTTP 404 on `/metrics`. The newer backend images implement the metrics endpoint.
- For `<unknown>` HPA CPU, check `kubectl get apiservice v1beta1.metrics.k8s.io` and the Metrics Server Deployment. Check for VM or Docker resource pressure before rerunning any load.
- If a deployment is rejected, read the old and new image references and the recovery result. The rejection must still end in Jenkins FAILURE even if HTTP recovery passes. Rollback restores images. Application records remain in MongoDB.
- Run `bash infra/bin/presentation.sh stop` to close only the three script-owned forwards. Wait for active builds to finish before shutting down the VM normally. Keep the existing node, volumes, image tags and Jenkins history. Amer restarted Ubuntu after upgrading the VM. The original cluster recovered and the presentation forwards were re-established.

The rebuilt presentation forwards passed a stop/start cycle. Before starting any load test, check that MongoDB is Ready and that both product pods in the two-replica baseline are Ready. Keep the load demonstration separate from Jenkins builds. The successful live release and comparison builds are archived in the separate validation job.
