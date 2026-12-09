# Verification report

Statuses describe the evidence collected on the Ubuntu VM during integration unless marked historical. See [evidence files](evidence/) and the [journal](02-IMPLEMENTATION-JOURNAL.md) for commands and the recovery sequence.

## Infrastructure

| Capability | Status | Test and observation |
|---|---|---|
| Terraform formatting, init, validation | PASS | Ran `fmt -check -recursive`, `init -backend=false -lockfile=readonly`, and `validate` in an isolated copy with AWS 5.100.0 and random 3.9.1. [Static evidence](evidence/static-validation.txt) |
| Earlier AWS lifecycle | PASS | Original T10 evidence records initial plan, create, remote Ansible run and destroy for the original infrastructure sizing. [Team evidence](../../infra/terraform/evidence/) |
| Repaired live AWS plan and provisioning | BLOCKED | Requires approved AWS authentication, VPC/subnet and explicit authorization. No cloud resources were created or changed during integration. |
| Ansible configuration, syntax and inventory | PASS | Playbook syntax, inventory graph, check mode and normal read-only audit all passed. The latter two returned zero changes. [Static evidence](evidence/static-validation.txt) · [final rerun](evidence/final-static-validation.txt) |
| Local dependency access | PASS | Docker, Compose, kind, Helm, kubectl and Python requests ran through the local audit. The confined snap launcher failed in the Codex process. The executable reached the API. |
| Existing kind bootstrap and idempotence | PASS | Ran cluster mode twice against the existing node. Both returned Ready and kept its original UID. [Bootstrap evidence](evidence/local-bootstrap-rbac.txt) |
| Fresh Ubuntu dependency installation and full kind creation | NOT TESTED | Static syntax and client render checked. Requires the approved fresh-host scenario. No second cluster was created on the constrained presentation VM. |
| Existing-cluster add-on integration | PASS | Monitoring manifests and Metrics Server applied to the original cluster. Metrics API became available. RBAC behavior matched the permitted and denied operations. [Bootstrap evidence](evidence/local-bootstrap-rbac.txt) |

## Application and traffic management

| Capability | Status | Test and observation |
|---|---|---|
| kind node and workloads | PASS | Kubernetes 1.34 was Ready with ten available application replicas after the final HPA trial. Verified the live image digest for both running pods per service against the Build 4 reference inside kind. [Initial state](evidence/initial-cluster.txt) · [final state](evidence/final-platform.txt) |
| MongoDB and persistent claim | PASS | StatefulSet ready and original claim bound. Product and category reads use its stored data. The same PVC was present after the VM restart and the storefront still served its catalog. |
| MongoDB readiness and persistence after rollout | PASS | The approved rollout changed only the timeout and period, both to 20 seconds. The StatefulSet UID, image ID, PVC and PV UIDs matched. The backup restored 43 documents with matching collection counts and fingerprints, and those fingerprints stayed identical after the live rollout. The endpoint stayed Ready during the 60-second observation. [Restore rehearsal](evidence/mongodb-backup-rehearsal.txt) · [rollout](evidence/mongodb-controlled-rollout.txt) · [timeline](evidence/mongodb-rollout-timeline.txt) |
| Application recovery and re-verification | PASS | All five workloads returned to 2/2 Ready at Build 4. The live store passed three read-only checks and returned one Anker result. A separate Compose database passed seven smoke and thirteen functional checks including payment simulation. Its resources were removed. [Post-MongoDB checks](evidence/application-after-mongodb.txt) |
| Traefik recovery and routing manifests | PASS | The startup probe repair allowed a successful Traefik rollout. The storefront, products, categories and Anker search returned HTTP 200. The unauthenticated current-user and profile endpoints returned 401. [HTTP evidence](evidence/http-and-grafana.txt) · [Authorization assessment](12-SECURITY-ASSESSMENT.md#inherited-authorization-and-network-exposure) |
| Metrics Server and all five HPA targets | PASS | Aggregated API available, `kubectl top` provided pod CPU and memory, and all HPAs reported live CPU utilization. [Final state](evidence/final-platform.txt) |
| Traffic distribution across pods | PASS | The Build 4 gate observed traffic on two product pods. The final controlled test independently measured counter increases on both original pods and the third Ready replica. [Per-pod counts](evidence/hpa-final-5rps.txt) |
| HPA automatic scale-up | PASS | In the final trial, the controller requested three replicas at 12:02:28 UTC. Three pods were observed Ready by 12:02:50. [Controller events](evidence/hpa-final-controller-events.txt) |
| HPA automatic scale-down | PASS | After the traffic generator stopped, the controller requested two replicas at 12:04:29 UTC. The last observation at 12:04:55 showed two current, desired and Ready replicas. [Controller events](evidence/hpa-final-controller-events.txt) |
| Controlled HPA traffic on the final configuration | PASS | 5 requests/s for 60.1 seconds through loopback Traefik, GET catalog with limit 30, up to six workers. The 60% target started at 23% utilization, peaked at 211% of the 100m CPU request, and ended at 22%. 299 HTTP 200 responses, zero timeouts and 759.8 ms p95. Per-pod counters increased by 135, 134 and 32. All availability samples were HTTP 200. [Final trial](evidence/hpa-final-5rps.txt) |

The earlier 15 requests/s pilot ran for 47.0 seconds at a 45% HPA CPU target. It produced 440 HTTP 200 responses, four client timeouts and 1490.7 ms p95. The final 5 requests/s trial at the 60% target is the verified presentation profile. At a final-trial sample, node CPU was 30%, node memory 21%, available VM RAM about 5.6 GiB, and free disk 6.4 GiB. [Earlier pilot](evidence/hpa-pilot.txt) · [Final trial](evidence/hpa-final-5rps.txt) · [Resource sample](evidence/resources-during-hpa.txt)

## Jenkins and releases

`AdaptiveOps/CI-CD` is the original job that tracks GitHub main. `AdaptiveOps/CI-CD-Integration-Local` is the separate, now-disabled validation job. Build numbers are scoped to their job.

The successful validation application build used revision `5a53f0467ada`. The later product HPA and MongoDB readiness changes were verified on the existing cluster and recorded alongside documentation and evidence in `ad8fddbe`. The final repository revision has no end-to-end Jenkins build result.

| Capability | Status | Test and observation |
|---|---|---|
| Jenkins service and SCM integration | PASS | Service responded on localhost. Historical `AdaptiveOps/CI-CD` Build 9 was triggered automatically by the PR 6 commit on GitHub main and reached the Kubernetes authentication failure before renewal. |
| Jenkins ServiceAccount and least privilege | PASS | VM owner verified authentication after renewal. Namespace permission checks allowed named deployment patches and forwards, denied Secret access and unrelated deploy/forward actions. [RBAC evidence](evidence/local-bootstrap-rbac.txt) |
| Historical release checks in `AdaptiveOps/CI-CD` | PASS | Historical Build 4 deliberately failed after deployment and verified recovery. Historical Build 5 rejected an unhealthy candidate before deployment. Historical Build 8 passed seven smoke and thirteen functional checks plus six live HTTP checks. |
| Jenkinsfile validation and isolated Jenkins checkout | PASS | Jenkins validated the declarative file. `AdaptiveOps/CI-CD-Integration-Local` checked out revision `5a53f0467ada` from the loopback Git snapshot for the successful release. The original job retains GitHub main. |
| Image build, versioning and distribution | PASS | `AdaptiveOps/CI-CD-Integration-Local` Build 4 compiled and verified five images, assigned `build-4-5a53f0467ada`, loaded the images into kind and inspected the node image store. [Validation Build 4](evidence/jenkins-success.txt) |
| Isolated Compose smoke, seed and functional suites | PASS | The MongoDB protocol ping, seven smoke checks, catalog seed and thirteen functional checks passed. The CI project had two isolated networks and a temporary MongoDB volume. Jenkins removed these resources. [Build 4](evidence/jenkins-success.txt) and [MongoDB probe](evidence/ci-mongodb-probe.txt) |
| Pre-deploy rejection and cleanup | PASS | Validation Build 5 stopped only the isolated product container. Product checks returned 502, Jenkins skipped deployment, and Docker reported zero retained project containers, volumes or networks. The live image references were identical and the read-only suite still passed. [Rejection](evidence/jenkins-reject.txt) and [cleanup](evidence/compose-cleanup-and-live-release.txt) |
| Automated deployment, rolling update and archived evidence | PASS | Validation Build 4 passed three existing-release checks, rolled out all five Deployments and passed three post-deploy checks. Jenkins archived metrics, port-forward logs, previous images and release result. [Validation Build 4](evidence/jenkins-success.txt) |
| Deliberate post-deploy rollback and recovery | PASS | Validation Build 6 passed candidate and release metrics checks before the simulated failure. Jenkins restored and verified all five prior images, reran the live smoke checks, archived `recovery=passed`, and correctly reported FAILURE. [Validation Build 6](evidence/jenkins-rollback.txt) and [restored images](evidence/restored-image-references.txt) |

The Build 4, 5 and 6 evidence files linked above are from `AdaptiveOps/CI-CD-Integration-Local`. Jenkins `disableConcurrentBuilds()` applies within one job. The original and validation jobs can contend for fixed CI ports and the same Deployments if both run. Keep the temporary job disabled. [SCM and deployment checklist](13-GITHUB-INTEGRATION-CHECKLIST.md#before-changing-jenkins-or-merging-to-main)

## Monitoring and presentation

| Capability | Status | Test and observation |
|---|---|---|
| Prometheus readiness, configuration and rules | PASS | `promtool` verified config and two rules in the pod. Final Prometheus target health showed 12 healthy targets, including eight application endpoints. [Live targets](evidence/prometheus-final-targets.txt) |
| Traefik, Kubernetes and cAdvisor metrics | PASS | Live query results for ingress request counters, five Deployment replica series, node working set, filesystem and network. |
| Application scrape targets and traffic | PASS | The instrumented Build 4 exposes per-pod requests, status and duration metrics for four backend services. The release gate observed 14 requests across two product pods with zero 5xx responses. [Prometheus evidence](evidence/prometheus-after-deployment.txt) and [Jenkins artifact](evidence/jenkins-success.txt) |
| Grafana readiness, provisioning and data | PASS | Grafana remained Ready and datasource health was OK. All 16 panel queries executed successfully. Fifteen returned data series. The backend HTTP 5xx query returned no series in the observed window. [Panel queries](evidence/grafana-final-panels.txt) · [rollout](evidence/grafana-readiness.txt) |
| Monitoring-based deployment verification | PASS | Jenkins accessed the Prometheus endpoint with its restricted role and evaluated fresh release-scoped traffic. Build 3 demonstrated a real gate rejection and successful recovery. Tested staggered samples, missing data, counter resets, and request/error deltas. [Recovery evidence](evidence/jenkins-metrics-staggered-recovery.txt) and [successful gate](evidence/jenkins-success.txt) and [regression tests](evidence/repaired-gate-unit-tests.txt) |
| Local alert evaluation | PASS | Prometheus loaded two healthy alert rules. The backend availability alert fired against the uninstrumented release. [Alert evidence](evidence/prometheus-before-candidate.txt) |
| External Alertmanager notifications and separate Node Exporter | NOT IMPLEMENTED | Prometheus evaluates the alerts locally. Node and container observations use Kubernetes metrics sources, including kubelet and cAdvisor. |
| Startup, shutdown and troubleshooting | PASS | Amer restarted Ubuntu after upgrading resources. The existing node and claim returned. The presentation forwards passed stop/start and the store passed all three read-only checks. [Recovery evidence](evidence/presentation-recovery.txt) |
| Technical documentation and examiner questions | PASS | See [architecture](03-FINAL-ARCHITECTURE.md), [guide](06-PRESENTATION-GUIDE.md), [technical explanation](09-CODE-AND-TECHNICAL-EXPLANATION.md), [Q&A](10-GRADUATION-DISCUSSION-QA.md), [AWS guide](11-AWS-DEPLOYMENT-GUIDE.md). |
