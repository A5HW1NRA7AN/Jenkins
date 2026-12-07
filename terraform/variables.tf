variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "ap-northeast-1"
}

variable "instance_type" {
  description = "EC2 instance type for Jenkins"
  type        = string
  default     = "t3.large"
}

variable "key_name" {
  description = "Name of the SSH key pair to associate with Jenkins EC2"
  type        = string
  default     = "jenkins-key-pair"
}

# No default on purpose: SSH and the Jenkins UI are reachable only from networks listed
# explicitly in terraform.tfvars (git-ignored). The label becomes the rule description in AWS.
variable "allowed_ingress_cidrs" {
  description = "Networks allowed to reach SSH (22) and the Jenkins UI (8080), as label => CIDR, e.g. { \"office\" = \"203.0.113.10/32\" }"
  type        = map(string)

  validation {
    condition     = length(var.allowed_ingress_cidrs) > 0
    error_message = "List at least one network, or nobody can reach Jenkins."
  }

  validation {
    condition     = alltrue([for cidr in values(var.allowed_ingress_cidrs) : try(cidrnetmask(cidr), "0.0.0.0") != "0.0.0.0"])
    error_message = "Each value must be a valid IPv4 CIDR with a prefix length from 1 to 32."
  }

  validation {
    condition     = alltrue([for label in keys(var.allowed_ingress_cidrs) : can(regex("^[A-Za-z0-9 ._-]+$", label))])
    error_message = "Labels may contain only letters, digits, spaces, '.', '_' and '-'."
  }
}
