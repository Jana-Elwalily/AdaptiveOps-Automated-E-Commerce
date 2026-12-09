# Handoff for the AdaptiveOps graduation presentation

The Ubuntu VM serves release `build-4-5a53f0467ada` on the original kind cluster. All five image references were restored and verified after the deliberate failure. The presentation retains the original MongoDB claim and its catalog. Grafana is Ready and the provisioned dashboard queries live metrics.

| Check | Evidence |
|---|---|
| Automated release | The local validation job’s Build 4 built and verified five tagged images, passed 7 smoke and 13 functional checks, rolled out the five workloads, and recorded 14 requests across two product pods, with zero HTTP 5xx responses. |
| Candidate rejection | Build 5 stopped the isolated product service, detected the failure, cleaned up and left the live release serving. |
| Rollback | Build 6 passed its release gate, deliberately failed, restored all five Build 4 images, and passed recovery checks. Its Jenkins result is FAILURE and its recovery artifact is PASS. |
| AWS preparation | Terraform formatting and offline provider validation passed. Local Ansible audit passed with zero changes. The fresh-host run, AWS plan and live cloud deployment await separate approval. |

The branch is `feature/final-project-integration` and was created from GitHub main at `e397ab4afd54bb446e55db90b3c2ebda46f295b0`. Build 4 used implementation revision `5a53f0467ada`. Subsequent commits tune the product HPA and MongoDB readiness. Inspect the local checkout with `git log --oneline origin/main..HEAD`. The temporary Jenkins job is disabled and retains its history. The established Jenkins main job retains its GitHub configuration.

## Remaining live verification

The running MongoDB pod intermittently fails its five-second shell probe. The store passed its read-only checks, but a new product replica could not connect reliably. The updated StatefulSet probe passed server-side dry-run and a private backup passed gzip validation. The single-pod rollout requires approval before the controlled HPA demonstration can be repeated. Earlier controller events and release metrics already show automatic scaling and traffic distributed across multiple ready product pods. [Incident evidence](evidence/mongodb-probe-incident.txt)

## Open the demo

Run `bash infra/bin/presentation.sh start` in the repository. Open the [store](http://127.0.0.1:8081), [Jenkins](http://127.0.0.1:8080), [Grafana](http://127.0.0.1:3000) and [Prometheus](http://127.0.0.1:9090). Start with the store and dashboard, then show the [local Jenkins validation builds](http://127.0.0.1:8080/job/AdaptiveOps/job/CI-CD-Integration-Local/) and the HPA evidence.

## Reference documents

1. [Status](00-STATUS.md), [audit](01-AUDIT.md), and [journal](02-IMPLEMENTATION-JOURNAL.md)
2. [Architecture](03-FINAL-ARCHITECTURE.md), [verification](04-VERIFICATION-REPORT.md), [team changes](05-TEAM-CHANGES.md), and [sanitized evidence](evidence/)
3. [Presentation startup and demo](06-PRESENTATION-GUIDE.md) and [limitations](07-KNOWN-LIMITATIONS.md)
4. [Implementation files and rationale](09-CODE-AND-TECHNICAL-EXPLANATION.md), [examiner questions](10-GRADUATION-DISCUSSION-QA.md), and [future AWS deployment](11-AWS-DEPLOYMENT-GUIDE.md)

A GitHub push or merge requires Amer’s explicit approval.
