variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "us-east-1"
}

variable "instance_type" {
  description = "EC2 instance type – t2.micro is free-tier eligible"
  type        = string
  default     = "t2.micro"
}

variable "ami_id" {
  description = <<-EOT
    Ubuntu 22.04 LTS AMI ID.
    AMI IDs are region-specific. Find yours:
      AWS Console → EC2 → AMIs → search "ubuntu 22.04"
      or run: aws ec2 describe-images \
                --owners 099720109477 \
                --filters "Name=name,Values=ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*" \
                --query 'sort_by(Images,&CreationDate)[-1].ImageId' \
                --output text
    Default below is us-east-1. Change it if you use a different region.
  EOT
  type    = string
  default = "ami-0e86e20dae9224db8" # Ubuntu 22.04 LTS, us-east-1, Aug 2024
}

variable "key_name" {
  description = <<-EOT
    Name of an existing EC2 Key Pair for SSH access.
    Create one in the AWS Console → EC2 → Key Pairs → Create key pair.
    Download the .pem file and point private_key_path at it.
  EOT
  type = string
}

variable "private_key_path" {
  description = "Local path to the .pem private key file for the EC2 key pair"
  type        = string
  default     = "~/.ssh/k3s-key.pem"
}

variable "my_ip" {
  description = <<-EOT
    Your public IP in CIDR notation for SSH access (e.g. "1.2.3.4/32").
    Find it with: curl -s ifconfig.me
    Then set: export TF_VAR_my_ip=$(curl -s ifconfig.me)/32
  EOT
  type = string
}
