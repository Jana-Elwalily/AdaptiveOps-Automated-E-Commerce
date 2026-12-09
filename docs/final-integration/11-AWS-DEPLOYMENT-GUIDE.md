# Future AWS deployment

This is the prepared single-host path. Obtain approval before authenticating for a live Terraform plan, applying a plan, stopping EC2, or destroying resources. The integration verified formatting, init with the backend disabled, and provider schema validation locally. The original T10 logs are historical. [Historical infrastructure evidence](../../infra/terraform/evidence/)

## Design and prerequisites

- Select an existing IPv4 VPC and a **public subnet** in the same AWS region. Its route table must have a route to an Internet Gateway. Confirm network ACLs and DNS. Terraform creates the instance, its security group and key pair, without creating a VPC or changing the route table.
- The security group admits SSH from one operator IPv4 address. EC2 has IMDSv2 and an encrypted gp3 root volume. The S3 artifact bucket blocks public access, uses bucket-owner ownership and SSE-S3, and requires explicit handling of stored objects before it can be removed. The bucket is separate from Terraform state.
- Start with `t3.xlarge` (4 vCPUs, 16 GiB) and 80 GiB gp3 for Jenkins, Docker image caches, rollback history, MongoDB, single-node kind, Traefik, Prometheus and Grafana. `t3.large` (2 vCPUs, 8 GiB) is a tighter sequential lab. `t3.micro` with 20 GiB is suitable for an infrastructure-only exercise using Ansible `dependencies` mode. Burstable CPU credits, EC2 runtime, EBS, public IPv4, S3 usage and egress can cost money. Use the target region and approved budget. [AWS T3 specifications](https://aws.amazon.com/ec2/instance-types/t3/)
- Use an organization-approved AWS CLI profile and temporary credentials. The provisioning role needs EC2 reads for AMIs/subnets and instance lifecycle, key pair and security group management, EC2 tagging, and the S3 bucket/public-access/encryption/ownership operations for this project. Use policy boundaries and tag restrictions where supported. The EC2 host itself does not need AWS account credentials to run the app. The artifact bucket is not wired into Jenkins by default.
- Keep the SSH private key in your SSH agent or under mode 0600. Make sure the matching public key is available to Terraform. The required address is the current operator IPv4, including `/32`. Keep state, state backups, tfvars and saved plans private.

## Validate locally

From the repository root:

```bash
terraform -chdir=infra/terraform fmt -check -recursive
terraform -chdir=infra/terraform init -backend=false -lockfile=readonly
terraform -chdir=infra/terraform validate
(cd infra/ansible && ansible-playbook site.yml --syntax-check)
```

## Plan and provision after approval

Use a persistent, private state directory on the approved workstation. Keep the original state and its lineage if resuming an existing stack. Do not start a second state for that stack. To set up a new stack:

```bash
umask 077
cd infra/terraform
cp terraform.tfvars.example terraform.tfvars
${EDITOR:-vi} terraform.tfvars
export AWS_PROFILE=adaptiveops-approved
terraform init -lockfile=readonly
terraform plan -out=adaptiveops.tfplan
terraform show adaptiveops.tfplan
terraform apply adaptiveops.tfplan
terraform output -raw ansible_inventory > ../ansible/inventory/aws.yml
terraform output -raw public_ip
```

The plan reads AWS and needs approval. **Apply creates billable resources.** Review the selected canonical Ubuntu 24.04 amd64 AMI and pin its region-specific ID in tfvars if repeatable future runs require the exact image. Enter the real VPC/subnet and size settings before plan. Avoid leaving old plan files behind. The default backend is local. Store the tfstate outside shared folders or use an approved dedicated encrypted backend and migrate explicitly. Locking applies within the configured backend.

## Verify SSH and configure the host

Verify the EC2 SSH host fingerprint through an approved trusted channel before accepting it. For example compare against the trusted EC2 console output for this exact instance. Ansible leaves host-key checking enabled. The exact permitted source address must match the security group. A reboot or stop/start can change the public IPv4 address, so refresh the generated inventory when it changes.

From `infra/ansible`, with the operator key and the published, reviewed integration Git revision:

```bash
ansible-inventory -i inventory/aws.yml --graph
ansible k8s_hosts -i inventory/aws.yml --private-key ~/.ssh/adaptiveops -m ping
test -n "$REVIEWED_INTEGRATION_SHA"
ansible-playbook -i inventory/aws.yml --private-key ~/.ssh/adaptiveops site.yml \
  -e "adaptiveops_repo_ref=$REVIEWED_INTEGRATION_SHA"
```

Use `-e adaptiveops_mode=dependencies -e adaptiveops_install_jenkins=false` for a small instance. Use `-e adaptiveops_mode=cluster` to initialize kind alone. Bootstrap installs required Ubuntu packages, uses checksum-checked tools, finds or creates kind, builds and loads initial images for missing deployments, prepares MongoDB/PVC, Traefik, HPA, monitoring and scoped RBAC, then waits for the application and dashboards. Checkout sync is deliberately separate from Ansible reruns. After approval, update the server checkout explicitly when using another reviewed revision. Subsequent applications are rolled out through Jenkins.

## Access and complete configuration

On the EC2 host as its regular `ubuntu` user:

```bash
cd ~/AdaptiveOps-Automated-E-Commerce
bash infra/bin/presentation.sh start
bash ci/renew-jenkins-kubeconfig.sh
```

From your workstation, tunnel to the EC2 host. Use alternate local ports if your laptop already uses these ports.

```bash
ssh -N -i ~/.ssh/adaptiveops \
  -L 8088:127.0.0.1:8080 -L 8089:127.0.0.1:8081 \
  -L 3008:127.0.0.1:3000 -L 9098:127.0.0.1:9090 "ubuntu@$ADAPTIVEOPS_EC2_IP"
```

Open Jenkins at [8088](http://127.0.0.1:8088), the store at [8089](http://127.0.0.1:8089), Grafana at [3008](http://127.0.0.1:3008), and Prometheus at [9098](http://127.0.0.1:9098). Complete the Jenkins first-run wizard from the tunnel. Use the Pipeline and Git plugins, the official GitHub repo and Jenkinsfile in the Pipeline-from-SCM definition, a separately created least-privilege SCM credential if needed, and `*/main` after approval. Keep the Jenkins credential store and the TokenRequest separate.

Fresh MongoDB starts with no catalog. After checking that both `/api/products` and `/api/categories` have zero records, seed once from the host with `ADAPTIVEOPS_SEED_URL=http://127.0.0.1:8081/api bash seed.sh`. If an initial seed fails partway, inspect the data and recover the missing records before retrying. Do not run the state-changing functional tests through the tunnel against this database.

## End-to-end checks and troubleshooting

Verify SSH, DNS/Internet egress, Docker and Jenkins, the node and PVC, ingress reads, Metrics Server and all five HPAs, Prometheus scrape targets and Grafana panel data. Run the Jenkins success, deliberate CI rejection, deliberate rollback, and bounded autoscaling checks in the [presentation guide](06-PRESENTATION-GUIDE.md). Keep logs and state outside the checkout if they expose account details. Wrong VPC/subnet pairs fail planning. A private subnet prevents direct SSH access. Image pulls and package downloads require outbound DNS and TLS. Renew the Jenkins credential if it has expired. Confirm the account's actual quota, permissions and pricing during the approved run.

## Stop or destroy after approval

Close the presentation forwards using `bash infra/bin/presentation.sh stop` on the host. Finish Jenkins work and make approved backups of store data and Jenkins before shutting down the instance. Stopping EC2 can suspend compute billing. EBS and other retained resources may still incur charges. After a stop/start, check the new public IPv4 and verify SSH host identity before updating inventory.

**Destroy is irreversible.** Review data backups, S3 contents and a saved destruction plan. From `infra/terraform`, run `terraform plan -destroy -out=adaptiveops-destroy.tfplan`, inspect via `terraform show adaptiveops-destroy.tfplan`, and use `terraform apply adaptiveops-destroy.tfplan` only with approval. A nonempty bucket blocks its own removal. Resolve retention with the owner before retrying. The pre-existing VPC and subnet remain outside this state. Confirm resource removal and review billing afterward.
