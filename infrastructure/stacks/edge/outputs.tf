output "api_id" {
  description = "ID do API Gateway (dimensão ApiId do CloudWatch)"
  value       = module.api_gateway.api_id
}

output "api_endpoint" {
  description = "URL pública da API"
  value       = module.api_gateway.api_endpoint
}
