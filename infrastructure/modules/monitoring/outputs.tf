output "sns_topic_arn" {
  description = "ARN do SNS Topic de alertas"
  value       = aws_sns_topic.alerts.arn
}

output "sns_topic_name" {
  description = "Nome do SNS Topic de alertas"
  value       = aws_sns_topic.alerts.name
}

output "alarm_names" {
  description = "Lista de todos os alarmes criados"
  value = concat(
    [
      aws_cloudwatch_metric_alarm.ecs_cpu_high.alarm_name,
      aws_cloudwatch_metric_alarm.ecs_memory_high.alarm_name,
      aws_cloudwatch_metric_alarm.ecs_running_tasks_low.alarm_name,
    ],
    aws_cloudwatch_metric_alarm.alb_5xx_high[*].alarm_name,
    aws_cloudwatch_metric_alarm.alb_unhealthy_hosts[*].alarm_name,
    aws_cloudwatch_metric_alarm.alb_latency_high[*].alarm_name,
    [
      aws_cloudwatch_metric_alarm.rds_cpu_high.alarm_name,
      aws_cloudwatch_metric_alarm.rds_connections_high.alarm_name,
      aws_cloudwatch_metric_alarm.rds_storage_low.alarm_name,
    ],
  )
}