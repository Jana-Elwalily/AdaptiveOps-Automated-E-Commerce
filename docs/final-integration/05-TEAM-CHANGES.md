# Team contributions and integration changes

| Contribution / source | Preserved implementation | Integration repair |
|---|---|---|
| Containerization and application | React, four Express services, separate MongoDB, developer Compose and same-origin build behavior | Added a MongoDB connection check to backend readiness. Normalized route labels to Express route templates, so product IDs and other request paths do not create one metric series per value. |
| Traefik and Kubernetes, PR 1 and later CI fixes | IngressRoute, ClusterIP Services, five deployments and MongoDB PVC | Fresh Traefik values keep services internal. A startup probe gives the proxy time to bind its listeners on a busy VM. Added the pinned kind Metrics Server overlay and tuned only the product demo HPA. |
| Infrastructure, PR 2 | AWS provider, EC2, Ubuntu, restricted SSH, S3, existing evidence and Ansible roles | Added explicit subnet/VPC, configurable sizing, IMDSv2, encryption, retained upload protection, and machine-readable inventory. Ansible distinguishes existing-host audit from package, cluster, and platform provisioning. |
| Jenkins, PR 3 and PR 5 | Stages, build tags, image checks, temporary database, short-lived identity, existing image rollback | Extracted repeatable build/test scripts, added an isolated deliberate failure switch, enforced the expected identity, and moved Prometheus readiness ahead of image mutation. The repaired job declaration includes the existing Poll SCM interval. |
| Functional tests, PRs 4–5 | Both Python suites, all assertions, customer isolation and seed data | Reused both unchanged from the isolated runner. |
| Observability, PR 6 | Prometheus, backend metrics, Grafana dashboard and deployment check | Switched to per-pod discovery with release labels. Added scoped monitoring RBAC, Kubernetes and Traefik metrics, provisioned datasource/dashboard, local alert rules, and fresh release-window evidence. |

Before deploying the repaired Jenkinsfile in the established main job, synchronize the monitoring configuration and its RoleBinding and validate the Jenkins token. Review the [presentation guide](06-PRESENTATION-GUIDE.md) and [AWS guide](11-AWS-DEPLOYMENT-GUIDE.md) before using the new entry points. Direct source attribution comes from the fetched merge and commit history recorded in the audit.
