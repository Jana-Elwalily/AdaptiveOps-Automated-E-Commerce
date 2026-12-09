# AdaptiveOps infrastructure

- Existing private Ubuntu demo VM: from `infra/ansible`, run `ansible-playbook site.yml --check` for the read-only dependency and cluster audit. Use the [presentation guide](../docs/final-integration/06-PRESENTATION-GUIDE.md) for startup and the existing environment.
- Future Ubuntu 24.04 amd64 EC2: the [AWS deployment guide](../docs/final-integration/11-AWS-DEPLOYMENT-GUIDE.md) covers the explicit VPC/subnet, EC2/S3 configuration, Terraform-generated SSH inventory and fresh bootstrap.
- Existing [Terraform evidence](terraform/evidence/) and [Ansible evidence](ansible/evidence/) record the earlier contribution. Current integration results appear in the [verification report](../docs/final-integration/04-VERIFICATION-REPORT.md).

Run Terraform formatting and validation without an AWS backend. The live Terraform plan and all apply/destroy steps require the owner's explicit approval. The local default inventory does not modify services, credentials, workloads, or files.
