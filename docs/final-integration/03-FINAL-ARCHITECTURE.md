# AdaptiveOps architecture

The official repository contains the React frontend, four independent Express API services, and MongoDB. The frontend image serves static assets through its own Nginx. Its Kubernetes/CI build uses relative API base URLs so the browser follows the same origin and route. Development Compose can still use the individual host ports.

```mermaid
flowchart LR
    Browser -->|8081, loopback| Traefik[Traefik web]
    Traefik -->|/| Frontend[Frontend Service]
    Traefik -->|/api/auth, /api/users| User[User Service]
    Traefik -->|/api/products, /api/categories| Product[Product Service]
    Traefik -->|/api/cart| Cart[Cart Service]
    Traefik -->|/api/orders, /api/payments| Order[Order Service]
    User & Product & Cart & Order --> Mongo[MongoDB StatefulSet]
    Mongo --> PVC[Existing bound PVC]
    Kubelet --> Metrics[Metrics Server]
    Metrics -->|CPU / requested CPU| HPA
    HPA -->|scale subresource| Product
    Prometheus -->|scrape each backend pod| User & Product & Cart & Order
    Prometheus -->|dedicated internal port| Traefik
    Prometheus -->|resource metrics| Kubelet
    Prometheus -->|object-state metrics| KSM[kube-state-metrics]
    Grafana -->|datasource| Prometheus
```

Traefik's CRD provider discovers ready endpoints and usually balances directly to pod endpoints for these routes. ClusterIP Services supply stable discovery and route backend connections inside the cluster. The product HPA allows two to three replicas at 60% CPU utilization of its 100m request, with a 15-second scale-up stabilization window and 60-second downscale window. The other HPAs retain their configured CPU targets and replica ranges. HPA reads Metrics Server. Prometheus collects separate observability data.

```mermaid
flowchart LR
    GitHub -->|Poll SCM on main| Jenkins
    Jenkins --> Docker[Build and tag five Docker images]
    Docker --> CI[Separate Compose project and temporary MongoDB]
    CI -->|Seven smoke checks, seed, 13 functional checks| Load[kind image load]
    Load -->|Snapshot image refs first| Deploy[Rolling image-only updates]
    Deploy --> Gate[HTTP checks then release-scoped Prometheus checks]
    Gate -->|healthy| Archive[Archive release evidence]
    Gate -->|failure after any image patch| Restore[Restore image references and verify recovery]
```

| Boundary | Endpoint / data |
|---|---|
| Jenkins controller | `127.0.0.1:8080`, job `AdaptiveOps / CI-CD`, GitHub `main` |
| Presentation access | `127.0.0.1:8081` Traefik, `127.0.0.1:9090` Prometheus, `127.0.0.1:3000` Grafana through temporary local forwards |
| CI gateway | `127.0.0.1:18082` Nginx, isolated Compose networks, a project-owned MongoDB volume |
| Deployment gate | `127.0.0.1:18081` Traefik and `127.0.0.1:19090` Prometheus, opened and stopped by the deployment script |
| Runtime storage | MongoDB in the default namespace, bound `mongodb-data-mongodb-0`. Separate logical databases for the four API services share this MongoDB. |
| Observability storage | Short capped Prometheus storage and a provisioned Grafana dashboard. Grafana uses a size-limited in-memory SQLite volume for faster cold startup. History and UI-only changes are ephemeral at pod replacement. |

Local Ansible audit checks the working VM and never provisions it. The fresh SSH inventory uses Terraform outputs, invokes the same repository's kind bootstrap and then prepares Jenkins. Terraform describes EC2 networking attachment and private S3 separately from Kubernetes. See the [verification report](04-VERIFICATION-REPORT.md) for runtime status.
