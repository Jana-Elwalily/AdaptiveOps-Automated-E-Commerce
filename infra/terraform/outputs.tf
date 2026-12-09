output "instance_id" {
  value = aws_instance.adaptiveops.id
}

output "public_ip" {
  value = aws_instance.adaptiveops.public_ip
}

output "s3_bucket" {
  value = aws_s3_bucket.artifacts.bucket
}

output "ansible_inventory" {
  description = "YAML inventory. Supply the SSH private key separately with --private-key or ssh-agent."
  value = yamlencode({
    all = {
      children = {
        k8s_hosts = {
          hosts = {
            adaptiveops_ec2 = {
              ansible_host                = aws_instance.adaptiveops.public_ip
              ansible_user                = "ubuntu"
              adaptiveops_mode            = "bootstrap"
              adaptiveops_install_jenkins = true
            }
          }
        }
      }
    }
  })
}
