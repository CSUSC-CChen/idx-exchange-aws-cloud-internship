output "alb_url" {
  value = "http://${aws_lb.property_api.dns_name}"
}

output "ecr_repository_url" {
  value = aws_ecr_repository.property_api.repository_url
}

output "dashboard_name" {
  value = aws_cloudwatch_dashboard.property_api.dashboard_name
}
