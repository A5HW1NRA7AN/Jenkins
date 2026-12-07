provider "aws" {
  region = var.aws_region
}

# Declare default VPC and subnets
resource "aws_default_vpc" "default" {}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [aws_default_vpc.default.id]
  }
}

# Find latest Ubuntu 24.04 AMI
data "aws_ami" "ubuntu_24" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# Auto-generate SSH Key Pair
resource "tls_private_key" "jenkins_key" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "jenkins_key_pair" {
  key_name   = var.key_name
  public_key = tls_private_key.jenkins_key.public_key_openssh
}

resource "local_sensitive_file" "private_key" {
  content         = tls_private_key.jenkins_key.private_key_pem
  filename        = "${path.module}/jenkins-key.pem"
  file_permission = "0400"
}

# Security Group for Jenkins Server
resource "aws_security_group" "jenkins_sg" {
  name        = "jenkins-server-sg"
  description = "Security Group for Jenkins Server"
  vpc_id      = aws_default_vpc.default.id

  # SSH and Jenkins UI: allowlisted networks only (see var.allowed_ingress_cidrs)
  dynamic "ingress" {
    for_each = var.allowed_ingress_cidrs
    content {
      description = "SSH - ${ingress.key}"
      from_port   = 22
      to_port     = 22
      protocol    = "tcp"
      cidr_blocks = [ingress.value]
    }
  }

  dynamic "ingress" {
    for_each = var.allowed_ingress_cidrs
    content {
      description = "Jenkins UI - ${ingress.key}"
      from_port   = 8080
      to_port     = 8080
      protocol    = "tcp"
      cidr_blocks = [ingress.value]
    }
  }

  # Outbound Internet Access
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "jenkins-server-sg"
  }
}

# Jenkins EC2 Instance
resource "aws_instance" "jenkins" {
  ami                         = data.aws_ami.ubuntu_24.id
  instance_type               = var.instance_type
  key_name                    = aws_key_pair.jenkins_key_pair.key_name
  vpc_security_group_ids      = [aws_security_group.jenkins_sg.id]
  subnet_id                   = tolist(data.aws_subnets.default.ids)[0]
  associate_public_ip_address = true

  root_block_device {
    volume_size           = 40
    volume_type           = "gp3"
    delete_on_termination = true
  }

  user_data = file("${path.module}/templates/userdata_jenkins.sh.tpl")

  tags = {
    Name = "Jenkins"
  }

  # The AMI data source always resolves the newest Ubuntu release. Without this, a routine
  # apply replaces the instance whenever Canonical publishes an image — and the root volume
  # (all build history) is deleted with it. Rebuild deliberately with
  # `terraform apply -replace=aws_instance.jenkins`.
  lifecycle {
    ignore_changes = [ami, user_data]
  }
}


