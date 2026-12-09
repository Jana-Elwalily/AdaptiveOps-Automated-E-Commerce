# Graduation discussion Q&A

## Foundations

1. **What problem does AdaptiveOps solve?** It takes a tagged release of our store through container build, isolated checks, rollout and verification on a single kind cluster. A bad candidate can be rejected before the demo environment changes.
2. **What does Docker Compose do here?** Compose starts one isolated CI project with two application networks, temporary MongoDB storage and an Nginx gateway. Kubernetes runs the lasting demo.
3. **Which images does Jenkins build?** Frontend, user, product, cart and order. MongoDB is a separate upstream image. A tag such as `build-8-857725188154` names the build and checkout.
4. **Why can the same frontend reach local backends?** CI and Kubernetes build relative React API targets. The browser sends the request to the current origin. Nginx in CI or Traefik in Kubernetes sends it to the matching API Service.
5. **How does storage survive application rollout?** The MongoDB StatefulSet mounts its bound claim. A patch to one of the five application images does not modify that claim or the database files.
6. **What was the infrastructure bootstrap defect?** Ansible stopped after installing Docker, kubectl, kind and Helm and cloning the repo. Those commands did not create a cluster or launch the application. The fresh mode now does both and waits for readiness.
7. **What is Terraform's responsibility?** It models the future EC2 instance, SSH-only network attachment, public key and private artifact bucket. It generates an inventory that Ansible uses to configure the Ubuntu host inside EC2.

## Integration and diagnosis

8. **What was the most recent original pipeline failure?** Build 9 fetched the monitoring merge through Poll SCM but failed Kubernetes authentication before building or deploying. The VM owner renewed and verified the dedicated Jenkins ServiceAccount.
9. **What does the functional suite assert?** Registration avoids returning the password, duplicate registration fails, search works, login handles valid/invalid credentials, carts persist and remain customer-specific, and orders and simulated payments enforce the current API contract. Invalid payment intentionally expects the current HTTP 500.
10. **How do the eight original builds support the demo?** Builds 7 and 8 show real automatic SCM triggering. Build 8 shows both test suites and successful rollouts. Build 5 shows pre-deploy rejection and build 4 shows deliberate post-deploy failure and recovery. Use the report to distinguish new evidence.
11. **Who sends traffic to pods?** Traefik matches prefixes and its Kubernetes CRD provider resolves the ready backend endpoints. Per-pod request counters show which ready endpoints handled the traffic.
12. **Which metrics does HPA use?** The Metrics Server CPU metric, relative to each workload's CPU request. For the product Deployment, 60% of 100m means a target of approximately 60m per pod. Dashboard CPU from cAdvisor is separate.
13. **How do you reason about slow downscaling?** HPA remembers recent recommendations through the stabilization window. The product demo waits 60 seconds for downscale stabilization and needs another controller reconciliation and pod termination.
14. **What does Grafana query?** The in-cluster Prometheus Service using a fixed provisioned UID. Validate both target health and an actual query result if a panel is empty.

## Examiner questions

15. **Could a healthy cumulative counter hide a broken deployment?** Yes. The old gate summed historical requests and treated failed error queries as zero. The repaired gate matches the image tag, takes a baseline, sends known GETs and requires fresh scrapes after those GETs.
16. **What happens if a process restarts during verification?** Its process start timestamp changes and counters can reset. The gate rejects that observation window and restores previous image references if deployment had started.
17. **Why check Prometheus before deployment and again after it?** The preflight prevents an expected failure from exposing a new release. The post-deploy check measures the candidate specifically once Kubernetes reports-ready pods.
18. **Can a Kubernetes ServiceAccount with no Secret access still be dangerous?** Yes. Jenkins has Docker access, which is highly privileged, and can forward within the approved namespaces. These are separate execution boundaries.
19. **Why can rollback fail even with a correct algorithm?** The previous image might be unavailable, the API may be unreachable, or a data change may be incompatible. Recovery verifies image references, rollout and live HTTP. A real database restore is a separate procedure.
20. **Why keep the failed Jenkins result after recovery?** The candidate failed acceptance. A recovered existing release does not make the candidate healthy.
21. **How would you defend a t3.xlarge choice?** It leaves 16 GiB for the Jenkins JVM, builds, kind node, MongoDB, Prometheus and Grafana, and has four burstable vCPUs. A t3.micro has 1 GiB and is for infrastructure-only demonstrations. Monitor credits and real cost before approval.
22. **How can Terraform pass locally yet fail in AWS?** Terraform validation checks syntax and provider schemas. IAM, subnet routes, region AMIs, service quotas and account billing are verified only during the approved cloud lifecycle.
23. **Which data would disappear on restart?** Replacing the Grafana or Prometheus pod can lose its runtime state or history. Provisioned dashboard configuration is restored from the repo and the MongoDB claim continues to hold store data.
24. **What evidence shows you did not trade stability for a demo?** The original MongoDB claim and Jenkins history were preserved, the AWS path was statically validated, load is capped to localhost, and the verification report identifies actual outcomes and blockers.
25. **Why did isolated CI stop before the checks even though MongoDB had started?** Compose waits for a successful MongoDB protocol ping. Starting the `mongosh` client took 13 seconds during validation, beyond the original five-second limit. The CI override keeps the ping and gives it 20 seconds. The developer Compose settings and live database were preserved.
26. **What fixed Grafana's readiness after the VM restart?** Its HTTP listener waited for cold SQLite migrations and plugin registration. AdaptiveOps uses a bounded memory volume for Grafana's temporary database and loads only the plugins needed by its dashboard. The configuration comes from Git and the admin credential comes from a Kubernetes Secret.
