output "namespace_id" {
  description = "ID do namespace privado"
  value       = aws_service_discovery_private_dns_namespace.main.id
}

output "namespace_arn" {
  description = "ARN do namespace privado"
  value       = aws_service_discovery_private_dns_namespace.main.arn
}

output "namespace_name" {
  description = "Nome do namespace privado"
  value       = aws_service_discovery_private_dns_namespace.main.name
}

output "service_id" {
  description = "ID do serviço no Cloud Map"
  value       = aws_service_discovery_service.main.id
}

output "service_arn" {
  description = "ARN do serviço no Cloud Map"
  value       = aws_service_discovery_service.main.arn
}

output "service_name" {
  description = "Nome do serviço no Cloud Map"
  value       = aws_service_discovery_service.main.name
}

output "service_discovery_arn" {
  description = "ARN completo para usar no ECS service registry"
  value       = aws_service_discovery_service.main.arn
}
