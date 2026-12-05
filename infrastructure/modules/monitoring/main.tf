# =============================================================================
# CloudWatch Alarms — ECS, API Gateway e RDS
#
# Os alarmes abaixo cobrem as métricas mais relevantes para detectar
# degradação antes que o usuário perceba. Nenhum alarme cria recursos
# de remediação automática — isso é feito pelo autoscaling configurado
# no módulo ECS (target tracking CPU + memória).
# =============================================================================

# -----------------------------------------------------------------------------
# SNS Topic — destino dos alarmes (e-mail ou integração com PagerDuty/Slack)
# -----------------------------------------------------------------------------
resource "aws_sns_topic" "alerts" {
  name = "${var.prefix}-alerts"
  tags = var.tags
}

resource "aws_sns_topic_subscription" "email" {
  count = var.alert_email != "" ? 1 : 0

  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# -----------------------------------------------------------------------------
# ECS — CPU alta (complementa o autoscaling; alerta quando o scale-out não
# for suficiente para absorver a carga)
# -----------------------------------------------------------------------------
resource "aws_cloudwatch_metric_alarm" "ecs_cpu_high" {
  alarm_name          = "${var.prefix}-ecs-cpu-high"
  alarm_description   = "CPU do ECS acima de ${var.ecs_cpu_alarm_threshold}% por ${var.alarm_evaluation_periods} períodos"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = var.alarm_evaluation_periods
  metric_name         = "CPUUtilization"
  namespace           = "AWS/ECS"
  period              = var.alarm_period_seconds
  statistic           = "Average"
  threshold           = var.ecs_cpu_alarm_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    ClusterName = var.ecs_cluster_name
    ServiceName = var.ecs_service_name
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
  tags          = var.tags
}

# ECS — memória alta
resource "aws_cloudwatch_metric_alarm" "ecs_memory_high" {
  alarm_name          = "${var.prefix}-ecs-memory-high"
  alarm_description   = "Memória do ECS acima de ${var.ecs_memory_alarm_threshold}%"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = var.alarm_evaluation_periods
  metric_name         = "MemoryUtilization"
  namespace           = "AWS/ECS"
  period              = var.alarm_period_seconds
  statistic           = "Average"
  threshold           = var.ecs_memory_alarm_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    ClusterName = var.ecs_cluster_name
    ServiceName = var.ecs_service_name
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
  tags          = var.tags
}

# ECS — tasks em execução abaixo do mínimo esperado.
# A métrica RunningTaskCount só existe com o Container Insights ligado (cobrado
# por métrica). Por isso o alarme é opcional: sem Container Insights ele ficaria
# eternamente em ALARM por ausência de dados. A detecção de "nenhuma task
# saudável" no dia a dia é feita pelo alarme de 5xx do API Gateway (abaixo).
resource "aws_cloudwatch_metric_alarm" "ecs_running_tasks_low" {
  count = var.container_insights_enabled ? 1 : 0

  alarm_name          = "${var.prefix}-ecs-running-tasks-low"
  alarm_description   = "Número de tasks ECS em execução abaixo de ${var.ecs_min_tasks}"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 2
  metric_name         = "RunningTaskCount"
  namespace           = "ECS/ContainerInsights"
  period              = 60
  statistic           = "Average"
  threshold           = var.ecs_min_tasks
  treat_missing_data  = "breaching"

  dimensions = {
    ClusterName = var.ecs_cluster_name
    ServiceName = var.ecs_service_name
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  tags          = var.tags
}

# -----------------------------------------------------------------------------
# API Gateway — erros 5xx
# Sem task saudável registrada no Cloud Map, o API Gateway responde 503: este
# alarme é o sinal de "a API caiu" (task, banco ou rede). As métricas padrão do
# HTTP API não têm custo. Sem tráfego não há dado, e isso não é falha.
# -----------------------------------------------------------------------------
resource "aws_cloudwatch_metric_alarm" "apigw_5xx_high" {
  count = var.api_gateway_id != null ? 1 : 0

  alarm_name          = "${var.prefix}-apigw-5xx-high"
  alarm_description   = "Mais de ${var.apigw_5xx_threshold} respostas 5xx por minuto no API Gateway, por ${var.apigw_5xx_evaluation_periods} minutos seguidos"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = var.apigw_5xx_evaluation_periods
  metric_name         = "5xx"
  namespace           = "AWS/ApiGateway"
  period              = 60
  statistic           = "Sum"
  threshold           = var.apigw_5xx_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    ApiId = var.api_gateway_id
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
  tags          = var.tags
}

# -----------------------------------------------------------------------------
# RDS — CPU alta
# A dimensão DBInstanceIdentifier é o IDENTIFICADOR da instância (por exemplo
# "simple-api-postgres"), e não o ID de recurso ("db-XXXX") que o atributo
# `id` devolve em alguns providers. Com o valor errado a métrica não recebe
# nenhum ponto de dado e o alarme nunca dispara.
# -----------------------------------------------------------------------------
resource "aws_cloudwatch_metric_alarm" "rds_cpu_high" {
  alarm_name          = "${var.prefix}-rds-cpu-high"
  alarm_description   = "CPU do RDS acima de ${var.rds_cpu_alarm_threshold}%"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = var.alarm_evaluation_periods
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = var.alarm_period_seconds
  statistic           = "Average"
  threshold           = var.rds_cpu_alarm_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = var.rds_instance_identifier
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
  tags          = var.tags
}

# RDS — conexões próximas do limite
# db.t4g.micro suporta ~87 conexões. Alarme em 70% = 60 conexões.
resource "aws_cloudwatch_metric_alarm" "rds_connections_high" {
  alarm_name          = "${var.prefix}-rds-connections-high"
  alarm_description   = "Conexões RDS acima de ${var.rds_connections_threshold}"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = var.alarm_evaluation_periods
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = var.alarm_period_seconds
  statistic           = "Average"
  threshold           = var.rds_connections_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = var.rds_instance_identifier
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
  tags          = var.tags
}

# RDS — espaço em disco baixo (menos de 2 GB livres).
# Ausência de dados é tratada como violação de propósito: se a instância
# parar de publicar métricas, ela provavelmente está fora do ar.
resource "aws_cloudwatch_metric_alarm" "rds_storage_low" {
  alarm_name          = "${var.prefix}-rds-storage-low"
  alarm_description   = "Espaço livre no RDS abaixo de ${var.rds_free_storage_threshold_bytes} bytes"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  metric_name         = "FreeStorageSpace"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = var.rds_free_storage_threshold_bytes
  treat_missing_data  = "breaching"

  dimensions = {
    DBInstanceIdentifier = var.rds_instance_identifier
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
  tags          = var.tags
}
