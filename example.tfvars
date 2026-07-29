# Copy this file to terraform.tfvars and fill in your real values.
# terraform.tfvars is gitignored – never commit real credentials.

aws_region       = "us-east-1"
instance_type    = "t2.micro"
ami_id           = "ami-0e86e20dae9224db8"   # Ubuntu 22.04, us-east-1
key_name         = "k3s-key"                  # Name in AWS Console → Key Pairs
private_key_path = "~/.ssh/k3s-key.pem"       # Local path to .pem file
my_ip            = "YOUR.PUBLIC.IP.HERE/32"    # curl -s ifconfig.me
