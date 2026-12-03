output "role_arn" {
  description = "ARN da IAM Role — valor a configurar como AWS_ROLE_ARN no GitHub Secrets"
  value       = aws_iam_role.github_actions.arn
}

output "role_name" {
  description = "Nome da IAM Role"
  value       = aws_iam_role.github_actions.name
}
