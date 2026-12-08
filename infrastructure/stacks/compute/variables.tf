variable "name" {
  description = "Prefixo dos nomes dos recursos (project_name)"
  type        = string
}

variable "tags" {
  description = "Tags comuns aplicadas aos recursos"
  type        = map(string)
}

variable "region" {
  description = "Região AWS (configuração de logs do container)"
  type        = string
}

variable "vpc_id" {
  description = "ID da VPC (namespace privado do Cloud Map)"
  type        = string
}

variable "subnet_ids" {
  description = "Subnets privadas onde as tasks rodam"
  type        = list(string)
}

variable "security_group_id" {
  description = "Security Group das tasks ECS"
  type        = string
}

variable "execution_role_arn" {
  description = "ARN da execution role do ECS"
  type        = string
}

variable "task_role_arn" {
  description = "ARN da task role da aplicação"
  type        = string
}

variable "ecr_scan_on_push" {
  description = "Scan de vulnerabilidades a cada push no ECR"
  type        = bool
}

# Aplicação
variable "container_image" {
  description = "Imagem inicial do container. A pipeline troca por uma imagem do ECR a cada deploy"
  type        = string
}

variable "task_cpu" {
  description = "CPU da task Fargate (256 = 0,25 vCPU)"
  type        = number
}

variable "task_memory" {
  description = "Memória da task Fargate em MiB"
  type        = number
}

variable "desired_count" {
  description = "Número inicial de tasks"
  type        = number
}

# Conexão com o banco (injetada como variáveis de ambiente e segredo)
variable "db_host" {
  description = "Hostname do RDS (DB_HOST)"
  type        = string
}

variable "db_name" {
  description = "Nome do banco (DB_DATABASE)"
  type        = string
}

variable "db_username" {
  description = "Usuário do banco (DB_USER)"
  type        = string
}

variable "db_secret_arn" {
  description = "ARN do segredo; o campo password vira DB_PASSWORD"
  type        = string
}

# Autoscaling
variable "autoscaling_min_capacity" {
  description = "Número mínimo de tasks"
  type        = number
}

variable "autoscaling_max_capacity" {
  description = "Número máximo de tasks"
  type        = number
}

variable "autoscaling_cpu_target" {
  description = "Meta de CPU (%) do Target Tracking"
  type        = number
}

variable "autoscaling_memory_target" {
  description = "Meta de memória (%) do Target Tracking"
  type        = number
}
