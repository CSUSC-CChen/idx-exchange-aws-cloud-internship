resource "aws_ecs_cluster" "training" {
  name = "training-cluster"
}

resource "aws_cloudwatch_log_group" "property_api" {
  name              = "/ecs/property-api"
  retention_in_days = 7
}

resource "aws_ecs_task_definition" "property_api" {
  family                   = "property-api"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  container_definitions = jsonencode([{
    name         = "property-api"
    image        = "${aws_ecr_repository.property_api.repository_url}:latest"
    essential    = true
    portMappings = [{ containerPort = 8080, protocol = "tcp" }]
    environment = [
      { name = "TABLE_NAME", value = aws_dynamodb_table.properties.name },
      { name = "AWS_REGION", value = var.region },
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.property_api.name
        "awslogs-region"        = var.region
        "awslogs-stream-prefix" = "property-api"
      }
    }
  }])
}

resource "aws_ecs_service" "property_api" {
  name                              = "property-api-service"
  cluster                           = aws_ecs_cluster.training.id
  task_definition                   = aws_ecs_task_definition.property_api.arn
  desired_count                     = 2
  launch_type                       = "FARGATE"
  health_check_grace_period_seconds = 30

  # Private subnets in both AZs, no public IPs. Only the ALB is public.
  network_configuration {
    subnets          = module.vpc.private_subnets
    security_groups  = [aws_security_group.tasks.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.blue.arn
    container_name   = "property-api"
    container_port   = 8080

    advanced_configuration {
      alternate_target_group_arn = aws_lb_target_group.green.arn
      production_listener_rule   = aws_lb_listener_rule.production.arn
      role_arn                   = aws_iam_role.ecs_infra_lb.arn
    }
  }

  # Depth item 1: ECS built-in blue/green. Green comes up next to blue,
  # traffic moves over once green is healthy, and blue stays up for the
  # bake time so a rollback is instant.
  deployment_configuration {
    strategy             = "BLUE_GREEN"
    bake_time_in_minutes = 5
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  # Auto scaling owns desired_count, and ECS swaps the blue and green target
  # groups after each deployment, so Terraform ignores both after creation.
  lifecycle {
    ignore_changes = [desired_count, load_balancer]
  }

  depends_on = [aws_lb_listener_rule.production, aws_iam_role_policy_attachment.ecs_infra_lb]
}

resource "aws_appautoscaling_target" "property_api" {
  service_namespace  = "ecs"
  resource_id        = "service/${aws_ecs_cluster.training.name}/${aws_ecs_service.property_api.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  min_capacity       = 2
  max_capacity       = 4
}

resource "aws_appautoscaling_policy" "cpu" {
  name               = "property-api-cpu-60"
  service_namespace  = aws_appautoscaling_target.property_api.service_namespace
  resource_id        = aws_appautoscaling_target.property_api.resource_id
  scalable_dimension = aws_appautoscaling_target.property_api.scalable_dimension
  policy_type        = "TargetTrackingScaling"

  target_tracking_scaling_policy_configuration {
    target_value = 60
    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }
    scale_in_cooldown  = 120
    scale_out_cooldown = 60
  }
}
