output "instance_public_ip" {
  description = "Public IP of the k3s EC2 instance"
  value       = aws_instance.k3s.public_ip
}

output "instance_id" {
  description = "EC2 Instance ID"
  value       = aws_instance.k3s.id
}

output "ssh_command" {
  description = "Ready-to-run SSH command"
  value       = "ssh -i ${var.private_key_path} ubuntu@${aws_instance.k3s.public_ip}"
}

output "kubeconfig_local_path" {
  description = "Where the kubeconfig was saved locally after apply"
  value       = "${path.module}/kubeconfig.yaml"
}

output "kubectl_test_command" {
  description = "Verify your cluster is reachable after apply"
  value       = "kubectl --kubeconfig=${path.module}/kubeconfig.yaml get nodes"
}
