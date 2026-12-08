output "vpc_id" {
  description = "ID da VPC"
  value       = module.vpc.vpc_id
}

output "private_subnet_ids" {
  description = "IDs das subnets privadas (ECS, RDS e VPC Link)"
  value       = values(module.private_subnets.subnet_id)
}

output "sg_vpc_link_id" {
  description = "ID do Security Group do VPC Link"
  value       = module.sg_vpc_link.security_group_id
}

output "sg_ecs_id" {
  description = "ID do Security Group das tasks ECS"
  value       = module.sg_ecs.security_group_id
}

output "sg_rds_id" {
  description = "ID do Security Group do RDS"
  value       = module.sg_rds.security_group_id
}
