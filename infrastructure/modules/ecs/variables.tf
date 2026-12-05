variable "cluster_name" {
  description = "Nome do cluster ECS"
  type        = string
}

variable "service_name" {
  description = "Nome do serviço ECS (também usado como family da task definition)"
  type        = string
}

variable "region" {
  description = "Região AWS usada para configuração de logs"
  type        = string
}

variable "container_name" {
  description = "Nome do container dentro da task definition"
  type        = string
}

variable "container_image" {
  description = "URI da imagem do container (ex: <account>.dkr.ecr.<region>.amazonaws.com/<repo>:<tag>)"
  type        = string
}

variable "container_port" {
  description = "Porta em que a aplicação escuta dentro do container"
  type        = number
  default     = 3000
}

variable "task_cpu" {
  description = "CPU alocada para a task em unidades Fargate (256 = 0.25 vCPU)"
  type        = number
  default     = 256
}

variable "task_memory" {
  description = "Memória alocada para a task em MiB"
  type        = number
  default     = 512
}

variable "desired_count" {
  description = "Número inicial de tasks em execução"
  type        = number
  default     = 1
}

variable "health_check_grace_period_seconds" {
  description = "Segundos que o ECS aguarda antes de verificar a saúde das tasks recém-iniciadas"
  type        = number
  default     = 60
}

variable "execution_role_arn" {
  description = "ARN da IAM Role de execução da task (pull de imagem, logs, secrets)"
  type        = string
}

variable "task_role_arn" {
  description = "ARN da IAM Role da aplicação em runtime (permissões de negócio)"
  type        = string
  default     = null
}

variable "subnet_ids" {
  description = "Subnets privadas onde as tasks serão executadas"
  type        = list(string)
}

variable "security_group_ids" {
  description = "Security groups associados às tasks"
  type        = list(string)
}

variable "assign_public_ip" {
  description = "Atribui IP público às tasks (use true apenas em subnets públicas sem NAT)"
  type        = bool
  default     = false
}

variable "target_group_arn" {
  description = "ARN do Target Group do ALB (null = sem load balancer)"
  type        = string
  default     = null
}

variable "service_registry_arn" {
  description = "ARN do Cloud Map service para service discovery (null = sem service discovery)"
  type        = string
  default     = null
}

variable "environment_variables" {
  description = "Variáveis de ambiente injetadas no container (valores não-sensíveis)"
  type = list(object({
    name  = string
    value = string
  }))
  default = []
}

variable "secrets" {
  description = "Secrets injetados no container a partir do Secrets Manager ou SSM Parameter Store"
  type = list(object({
    name      = string
    valueFrom = string
  }))
  default = []
}

variable "container_insights" {
  description = "Habilita Container Insights no cluster ECS"
  type        = bool
  default     = false
}

variable "log_retention_in_days" {
  description = "Retenção dos logs no CloudWatch Log Group"
  type        = number
  default     = 14
}

# -----------------------------------------------------------------------------
# Autoscaling
# -----------------------------------------------------------------------------
variable "autoscaling_enabled" {
  description = "Habilita Application Auto Scaling no serviço ECS"
  type        = bool
  default     = true
}

variable "autoscaling_min_capacity" {
  description = "Número mínimo de tasks (scale-in limit)"
  type        = number
  default     = 1
}

variable "autoscaling_max_capacity" {
  description = "Número máximo de tasks (scale-out limit)"
  type        = number
  default     = 3
}

variable "autoscaling_cpu_target" {
  description = "Percentual alvo de utilização de CPU para o Target Tracking"
  type        = number
  default     = 60
}

variable "autoscaling_memory_target" {
  description = "Percentual alvo de utilização de memória para o Target Tracking"
  type        = number
  default     = 70
}

variable "autoscaling_scale_in_cooldown" {
  description = "Tempo de cooldown em segundos após um evento de scale-in"
  type        = number
  default     = 300
}

variable "autoscaling_scale_out_cooldown" {
  description = "Tempo de cooldown em segundos após um evento de scale-out"
  type        = number
  default     = 60
}

variable "tags" {
  description = "Tags aplicadas aos recursos ECS"
  type        = map(string)
  default     = {}
}
