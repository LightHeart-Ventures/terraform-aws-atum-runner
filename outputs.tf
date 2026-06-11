output "instance_id" {
  description = "EC2 instance ID of the atum runner host."
  value       = aws_instance.runner.id
}

output "runner_service_name" {
  description = "systemd unit running the runner daemon on the host."
  value       = "atum-runner.service"
}

output "secret_arn" {
  description = "ARN of the Secrets Manager secret holding the ATUM_* triplet."
  value       = aws_secretsmanager_secret.runner.arn
}

output "security_group_id" {
  description = "ID of the egress-only security group attached to the runner."
  value       = aws_security_group.runner.id
}
