# AdaptiveOps — Automated E-Commerce Deployment Platform

AdaptiveOps builds, tests, deploys, monitors and rolls back a containerized e-commerce application. The graduation demonstration runs on an existing Ubuntu VM with a single-node kind cluster. It uses a React storefront, four Express APIs and a persistent MongoDB database.

## Architecture and tools

| Layer | Implementation |
|---|---|
| Application | React frontend, Express user, product, cart and order services, and MongoDB. Docker builds five application images. |
| CI/CD | Jenkins Pipeline as Code polls GitHub, tags images by build and commit, verifies candidates in disposable Docker Compose, and loads them into kind. The pipeline rolls out image updates and verifies recovery after a rejected release. |
| Kubernetes | Traefik routes storefront and API requests to Kubernetes Services. The application runs in Deployments and MongoDB runs in a StatefulSet with a persistent volume claim. Metrics Server supplies CPU data to the HPAs. |
| Observability | Prometheus scrapes application pods, Traefik, kube-state-metrics and kubelet/cAdvisor. Grafana provisions the AdaptiveOps dashboard. Jenkins checks fresh, release-scoped request and error metrics. |
| Infrastructure automation | Ansible supports local audit and host bootstrap. Terraform defines the prepared AWS EC2 and S3 path. |

[Detailed architecture](docs/final-integration/03-FINAL-ARCHITECTURE.md) · [Original application guide and API reference](docs/APPLICATION.md)

## Verified on the Ubuntu VM

- **Build, test and deploy.** **AdaptiveOps/CI-CD-Integration-Local Build 4** built revision `5a53f0467ada` and deployed release `build-4-5a53f0467ada`. It passed seven smoke and thirteen functional checks in disposable Compose. Builds 5 and 6 verified pre-deploy rejection and post-deploy rollback. The original **AdaptiveOps/CI-CD** job has separate history, including historical Build 8 (success) and Build 9 (Kubernetes authentication failure).
- **Persistence and autoscaling.** The controlled MongoDB readiness repair retained the original volume and all 43 application documents. The final 5 requests/s trial returned 299 HTTP 200 responses and showed traffic on three distinct product replicas during automatic scaling from two to three and back to two. An earlier 15 requests/s pilot had four client timeouts.
- **Metrics.** Prometheus showed 12 healthy scrape targets. All 16 provisioned Grafana panel queries executed successfully. Fifteen returned data series. The backend HTTP 5xx query returned an empty result during the observation.

The later product HPA and MongoDB readiness settings were verified directly on the existing cluster and recorded in `ad8fddbe` alongside the evidence. The final repository revision, including these documentation corrections, has no end-to-end Jenkins build result. [Verification report and evidence](docs/final-integration/04-VERIFICATION-REPORT.md)

## Start the graduation demonstration

On the existing Ubuntu VM, from the repository root:

```bash
bash infra/bin/presentation.sh start
bash infra/bin/presentation.sh check
```

The script uses the existing cluster and opens loopback forwards. Use the [store](http://127.0.0.1:8081), [Jenkins](http://127.0.0.1:8080), [Grafana](http://127.0.0.1:3000) and [Prometheus](http://127.0.0.1:9090). The [presentation guide](docs/final-integration/06-PRESENTATION-GUIDE.md) covers startup, archived evidence and troubleshooting.

**Do not reapply the legacy application Deployment manifests over the versioned Jenkins release.** Their image references can replace the verified release and lack its metrics. Use the presentation script for access to the existing demo.

## Known limitations and future AWS deployment

- The demo uses one kind node and one MongoDB replica. Jenkins rollback restores application images. Recovery of data or schema changes requires a separate procedure.
- The inherited JWT fallback and authorization gaps, development Compose port exposure and critical npm findings restrict the store to private demonstration use. See the [security assessment and migration plan](docs/final-integration/12-SECURITY-ASSESSMENT.md).
- Prometheus evaluates alerts locally. External Alertmanager notification delivery and a separate Node Exporter deployment are pending. Grafana UI changes and monitoring history have limited persistence.
- Terraform formatting and offline provider validation passed, as did the local Ansible audit. The repaired AWS configuration has no live plan or fresh EC2 execution result. AWS authentication, planning and provisioning require separate approval. [AWS deployment guide](docs/final-integration/11-AWS-DEPLOYMENT-GUIDE.md)

[Known limitations](docs/final-integration/07-KNOWN-LIMITATIONS.md) · [Technical walkthrough](docs/final-integration/09-CODE-AND-TECHNICAL-EXPLANATION.md) · [Graduation Q&A](docs/final-integration/10-GRADUATION-DISCUSSION-QA.md) · [GitHub integration checklist](docs/final-integration/13-GITHUB-INTEGRATION-CHECKLIST.md)
