# =============================================================================
# PROJETO
# =============================================================================
variable "project_name" {
  description = "Nome do projeto — prefixo de todos os recursos"
  type        = string
  default     = "simple-api"
}

variable "region" {
  description = "Região AWS"
  type        = string
  default     = "us-east-1"
}

# =============================================================================
# REDE
# =============================================================================
variable "vpc_cidr_block" {
  description = "CIDR da VPC"
  type        = string
  default     = "10.100.0.0/16"
}

variable "availability_zones_public" {
  description = "AZs das subnets públicas"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "availability_zones_private" {
  description = "AZs das subnets privadas"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "subnet_cidr_blocks_public" {
  description = "CIDRs das subnets públicas"
  type        = list(string)
  default     = ["10.100.1.0/24", "10.100.2.0/24"]
}

variable "subnet_cidr_blocks_private" {
  description = "CIDRs das subnets privadas"
  type        = list(string)
  default     = ["10.100.11.0/24", "10.100.12.0/24"]
}

# =============================================================================
# BANCO DE DADOS
# =============================================================================
variable "db_name" {
  description = "Nome do banco PostgreSQL"
  type        = string
  default     = "simpleapi"
}

variable "db_username" {
  description = "Usuário master do PostgreSQL"
  type        = string
  default     = "simpleapi"
}

variable "db_password" {
  description = "Senha master do PostgreSQL — passe via TF_VAR_db_password, nunca hardcode"
  type        = string
  sensitive   = true
}

variable "rds_instance_class" {
  description = "Classe da instância RDS"
  type        = string
  default     = "db.t4g.micro"
}

variable "rds_engine_version" {
  description = "Versão do PostgreSQL"
  type        = string
  default     = "16.3"
}

variable "rds_allocated_storage" {
  description = "Armazenamento inicial em GB"
  type        = number
  default     = 20
}

variable "rds_backup_retention_period" {
  description = "Dias de retenção dos backups automáticos"
  type        = number
  default     = 7
}

# =============================================================================
# ECR
# =============================================================================
variable "ecr_scan_on_push" {
  description = "Scan de vulnerabilidades a cada push"
  type        = bool
  default     = true
}

# =============================================================================
# ECS
# =============================================================================
variable "ecs_task_cpu" {
  description = "CPU da task Fargate (256 = 0.25 vCPU)"
  type        = number
  default     = 256
}

variable "ecs_task_memory" {
  description = "Memória da task Fargate em MiB"
  type        = number
  default     = 512
}

variable "ecs_desired_count" {
  description = "Número inicial de tasks"
  type        = number
  default     = 1
}

variable "ecs_container_image" {
  description = "URI da imagem no ECR — preenchida automaticamente pela pipeline"
  type        = string
  default     = "placeholder:latest"
}

# =============================================================================
# AUTOSCALING
# =============================================================================
variable "autoscaling_min_capacity" {
  description = "Número mínimo de tasks"
  type        = number
  default     = 1
}

variable "autoscaling_max_capacity" {
  description = "Número máximo de tasks"
  type        = number
  default     = 3
}

variable "autoscaling_cpu_target" {
  description = "Meta de CPU (%) para o Target Tracking"
  type        = number
  default     = 60
}

variable "autoscaling_memory_target" {
  description = "Meta de memória (%) para o Target Tracking"
  type        = number
  default     = 70
}

# =============================================================================
# GITHUB ACTIONS OIDC
# =============================================================================
variable "github_org" {
  description = "Usuário ou organização GitHub (ex: meu-usuario)"
  type        = string
}

variable "github_repo" {
  description = "Nome do repositório GitHub"
  type        = string
  default     = "simple-api"
}

variable "github_org_id" {
  description = "ID numérico do dono do repositório (https://api.github.com/repos/<org>/<repo> -> owner.id). Obrigatório para repositórios com sub imutável."
  type        = string
  default     = null
}

variable "github_repo_id" {
  description = "ID numérico do repositório (https://api.github.com/repos/<org>/<repo> -> id). Obrigatório para repositórios com sub imutável."
  type        = string
  default     = null
}

variable "github_branch" {
  description = "Branch autorizada a assumir a role OIDC"
  type        = string
  default     = "main"
}

variable "tf_state_bucket" {
  description = "Nome do bucket S3 para o state Terraform"
  type        = string
}

variable "tf_lock_table" {
  description = "Nome da tabela DynamoDB para locking"
  type        = string
  default     = "simple-api-tfstate-lock"
}

# =============================================================================
# MONITORAMENTO
# =============================================================================
variable "alert_email" {
  description = "E-mail para alarmes CloudWatch (opcional)"
  type        = string
  default     = ""
}
