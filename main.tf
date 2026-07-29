terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
  # Credentials come from env vars:
  # AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY
}

# ── Security Group ─────────────────────────────────────────────────────────────
resource "aws_security_group" "k3s" {
  name        = "k3s-sg"
  description = "k3s cluster security group"

  # SSH – your IP only (set var.my_ip to $(curl -s ifconfig.me)/32)
  ingress {
    description = "SSH from my IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip]
  }

  # k3s API server – GitHub Actions runner needs this to deploy
  ingress {
    description = "k3s API server"
    from_port   = 6443
    to_port     = 6443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # NodePort range – for accessing services from outside
  ingress {
    description = "NodePort services"
    from_port   = 30000
    to_port     = 32767
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # HTTP – for ingress controller traffic
  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # All outbound allowed – needed for apt, k3s install, Docker Hub pulls
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "k3s-sg"
    Project = "flask-k8s"
  }
}

# ── EC2 Instance ───────────────────────────────────────────────────────────────
resource "aws_instance" "k3s" {
  ami                    = var.ami_id
  instance_type          = var.instance_type
  key_name               = var.key_name
  vpc_security_group_ids = [aws_security_group.k3s.id]

  root_block_device {
    volume_type           = "gp2"
    volume_size           = 30       # free-tier max
    delete_on_termination = true
  }

  # cloud-init user_data – runs once on first boot as root
  user_data = <<-EOF
    #!/bin/bash
    set -euo pipefail
    exec > /var/log/user-data.log 2>&1

    # 1. Wait for cloud-init to finish so apt is not locked
    cloud-init status --wait

    # 2. Install k3s (single-node, no HA needed for this project)
    curl -sfL https://get.k3s.io | sh -

    # 3. Wait until k3s is actually ready (API server can take ~30s)
    until k3s kubectl get nodes 2>/dev/null | grep -q "Ready"; do
      echo "Waiting for k3s node to be Ready..."
      sleep 5
    done

    # 4. Copy kubeconfig so ubuntu user can use kubectl without sudo
    mkdir -p /home/ubuntu/.kube
    cp /etc/rancher/k3s/k3s.yaml /home/ubuntu/.kube/config
    sed -i "s|127.0.0.1|$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4)|g" \
      /home/ubuntu/.kube/config
    chown -R ubuntu:ubuntu /home/ubuntu/.kube
    chmod 600 /home/ubuntu/.kube/config

    # 5. Also write to /home/ubuntu/k3s.yaml for Terraform to read
    cp /home/ubuntu/.kube/config /home/ubuntu/k3s.yaml

    echo "k3s bootstrap complete"
  EOF

  tags = {
    Name    = "k3s-node"
    Project = "flask-k8s"
  }
}

# ── Read kubeconfig after instance is up ──────────────────────────────────────
# Wait for SSH to be available, then pull the kubeconfig file
resource "null_resource" "fetch_kubeconfig" {
  depends_on = [aws_instance.k3s]

  # Re-run this block if the instance is replaced
  triggers = {
    instance_id = aws_instance.k3s.id
  }

  provisioner "remote-exec" {
    # Block until k3s bootstrap script has finished writing the kubeconfig
    inline = [
      "until [ -f /home/ubuntu/k3s.yaml ]; do echo 'Waiting for k3s.yaml...'; sleep 10; done",
      "echo 'kubeconfig ready'"
    ]

    connection {
      type        = "ssh"
      host        = aws_instance.k3s.public_ip
      user        = "ubuntu"
      private_key = file(var.private_key_path)
      timeout     = "5m"
    }
  }

  # Pull the kubeconfig down to your local machine
  provisioner "local-exec" {
    command = <<-CMD
      scp -o StrictHostKeyChecking=no \
          -o UserKnownHostsFile=/dev/null \
          -i ${var.private_key_path} \
          ubuntu@${aws_instance.k3s.public_ip}:/home/ubuntu/k3s.yaml \
          ${path.module}/kubeconfig.yaml
      echo "kubeconfig saved to terraform/kubeconfig.yaml"
    CMD
  }
}
