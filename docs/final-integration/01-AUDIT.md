# Initial audit

The checkout started clean on local `main` at `b576f47f11b2`. Fetch and an independent remote ref query agreed on `e397ab4afd54bb446e55db90b3c2ebda46f295b0` including PRs 5 and 6. Integration takes place on a separate local branch. Git history attributes infrastructure to PR 2, kind/Traefik to PR 1, Jenkins to PR 3 with functional tests in PRs 4–5, and observability to PR 6.

Ubuntu 26.04.1, 8 vCPUs, 8.2 GiB RAM, 2.3 GiB available at initial check, no swap, and 17 GiB disk free. Docker 29.7.2, Compose 5.5.0, kind 0.30.0, Kubernetes 1.34.0, Terraform 1.17.2, and Ansible core 2.20.1 were observed. The only running Docker project container was the existing kind node. Jenkins ran as `jenkins` on loopback port 8080. The confined kubectl launcher failed inside the Codex process, while the standalone kubectl binary reached the API. The existing nginx listener on host port 80 is outside the demo URL plan.

| Priority / component | Observed evidence and cause | Expected behavior, repair, dependency, verification |
|---|---|---|
| P0 Jenkins identity | Build 9 checked out PR 6 and failed at `kubectl auth whoami` with Unauthorized. Codex cannot elevate to the Jenkins Unix user. | Renew the restricted ServiceAccount TokenRequest using the VM owner's terminal. Validate with actual Jenkins `auth whoami` and a build. |
| P0 Monitoring gate | No monitoring namespace. PR 6 forwards Prometheus only after changing images. The repository has no monitoring RoleBinding and treats an unsuccessful 5xx query as zero. | Install monitoring, grant namespace-scoped forwarding and verify before changing images. Exercise baseline/delta metrics and failure modes. |
| P1 Host bootstrap | PR 2 roles stop at package and client installation. No kind cluster creation, readiness wait, application image loading, or add-ons. | Add explicit fresh-host flow, preserve the audit-only local flow, and validate invocation, startup and repeat execution where practical. |
| P1 HPA | No HPA objects or Metrics API on the existing cluster. CPU requests exist. | Install Metrics Server and HPAs, then observe automatic scaling with bounded local traffic and resource checks. |
| P1 Observability | Prometheus used Service addresses, mutable image tags, and cumulative cluster-wide counters. Grafana had default credentials and lacked datasource/dashboard provisioning. | Scrape pod targets, provision panels and credentials, query actual signals, and use release-window evidence. |
| P1 AWS preparation | Defaults assume a default VPC and 1 GiB RAM. Inventory hardcodes the private key path. The S3 bucket permits forced deletion. | Make network, sizing, inventory, and storage lifecycle explicit. Validate locally using pinned providers and no AWS backend or API. |
| P2 Stability | About 2.3 GiB available at intake, on a VM with no swap. | Run one build/test workload at a time, cap observability storage and autoscaling, and keep the existing kind node, images and data. |
| P3 Alert delivery | PR 6 has no Alertmanager integration. | Demonstrate local Prometheus alert evaluation. External delivery is outside this integration. |
