resource "aws_sns_topic" "alerts" {
  name = "property-api-alerts"
}

# AWS emails a confirmation link after apply. Click it, or no alerts arrive.
resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Same alarm as Week 11, on the final names
resource "aws_cloudwatch_metric_alarm" "high_cpu" {
  alarm_name          = "high-cpu-property-api"
  namespace           = "AWS/ECS"
  metric_name         = "CPUUtilization"
  dimensions          = { ClusterName = aws_ecs_cluster.training.name, ServiceName = aws_ecs_service.property_api.name }
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# For the AZ drill: fires if fewer than 2 healthy targets serve traffic.
# Production moves between the blue and green target groups after every
# deployment, so the alarm adds both together.
resource "aws_cloudwatch_metric_alarm" "unhealthy_hosts" {
  alarm_name          = "property-api-healthy-hosts-low"
  evaluation_periods  = 1
  threshold           = 2
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]

  metric_query {
    id          = "total"
    expression  = "FILL(blue, 0) + FILL(green, 0)"
    label       = "Healthy targets, blue plus green"
    return_data = true
  }

  metric_query {
    id = "blue"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HealthyHostCount"
      dimensions  = { LoadBalancer = aws_lb.property_api.arn_suffix, TargetGroup = aws_lb_target_group.blue.arn_suffix }
      stat        = "Minimum"
      period      = 60
    }
  }

  metric_query {
    id = "green"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HealthyHostCount"
      dimensions  = { LoadBalancer = aws_lb.property_api.arn_suffix, TargetGroup = aws_lb_target_group.green.arn_suffix }
      stat        = "Minimum"
      period      = 60
    }
  }
}

resource "aws_cloudwatch_dashboard" "property_api" {
  dashboard_name = "property-api-capstone"
  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric", x = 0, y = 0, width = 12, height = 6
        properties = {
          title  = "ECS CPU Utilization"
          region = var.region
          stat   = "Average"
          period = 60
          metrics = [["AWS/ECS", "CPUUtilization", "ServiceName", aws_ecs_service.property_api.name, "ClusterName", aws_ecs_cluster.training.name]]
        }
      },
      {
        type = "metric", x = 12, y = 0, width = 12, height = 6
        properties = {
          title  = "ALB requests and 5xx"
          region = var.region
          stat   = "Sum"
          period = 60
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", aws_lb.property_api.arn_suffix],
            ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", aws_lb.property_api.arn_suffix],
          ]
        }
      },
      {
        type = "metric", x = 0, y = 6, width = 12, height = 6
        properties = {
          title  = "Healthy targets (blue and green)"
          region = var.region
          stat   = "Minimum"
          period = 60
          metrics = [
            ["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", aws_lb_target_group.blue.arn_suffix, "LoadBalancer", aws_lb.property_api.arn_suffix],
            ["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", aws_lb_target_group.green.arn_suffix, "LoadBalancer", aws_lb.property_api.arn_suffix],
          ]
        }
      },
      {
        type = "alarm", x = 12, y = 6, width = 12, height = 6
        properties = {
          title  = "Alarms"
          alarms = [aws_cloudwatch_metric_alarm.high_cpu.arn, aws_cloudwatch_metric_alarm.unhealthy_hosts.arn]
        }
      },
    ]
  })
}
