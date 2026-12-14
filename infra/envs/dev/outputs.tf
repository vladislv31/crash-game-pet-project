output "game_url" {
  value = "http://${aws_instance.server.public_ip}"
}

output "instance_id" {
  value = aws_instance.server.id
}

output "deploy_role_arn" {
  description = "Goes into the AWS_DEPLOY_ROLE_ARN secret of the GitHub repository."
  value       = aws_iam_role.deploy.arn
}

output "grafana_url" {
  value = "http://${aws_instance.monitoring.public_ip}:3001"
}
