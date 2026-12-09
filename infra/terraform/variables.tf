variable "aws_region" {
  description = "Region containing the existing VPC and subnet"
  type        = string
  default     = "us-east-1"
}

variable "vpc_id" {
  description = "Existing VPC in the selected AWS region"
  type        = string

  validation {
    condition     = can(regex("^vpc-[0-9a-f]+$", var.vpc_id))
    error_message = "Set vpc_id to an existing VPC ID."
  }
}

variable "subnet_id" {
  description = "Existing public IPv4 subnet with a route to an Internet Gateway"
  type        = string

  validation {
    condition     = can(regex("^subnet-[0-9a-f]+$", var.subnet_id))
    error_message = "Set subnet_id to an existing subnet ID."
  }
}

variable "instance_type" {
  description = "x86_64 EC2 instance type. Use t3.xlarge for the full lab or t3.micro for infrastructure only."
  type        = string
  default     = "t3.xlarge"
}

variable "root_volume_gib" {
  description = "Encrypted gp3 disk size, including space for build and rollback images"
  type        = number
  default     = 80

  validation {
    condition     = var.root_volume_gib >= 20 && var.root_volume_gib <= 16384 && floor(var.root_volume_gib) == var.root_volume_gib
    error_message = "Set root_volume_gib to a whole number between 20 and 16384."
  }
}

variable "ami_id" {
  description = "Optional pinned Ubuntu 24.04 LTS amd64 AMI ID for reproducible runs in the selected region"
  type        = string
  default     = null

  validation {
    condition     = var.ami_id == null || can(regex("^ami-[0-9a-f]+$", var.ami_id))
    error_message = "ami_id must be null or a valid AMI ID."
  }
}

variable "my_ip_cidr" {
  description = "Operator public IPv4 in CIDR form (a single /32 for SSH)"
  type        = string

  validation {
    condition     = can(cidrnetmask(var.my_ip_cidr)) && endswith(var.my_ip_cidr, "/32") && var.my_ip_cidr != "0.0.0.0/32"
    error_message = "Use one trusted workstation IPv4 address with a /32 prefix."
  }
}

variable "public_key_path" {
  description = "Path to the existing operator SSH public key"
  type        = string
  default     = "~/.ssh/adaptiveops.pub"
}
