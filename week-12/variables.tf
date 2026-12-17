variable "region" {
  type    = string
  default = "us-east-1"
}

variable "alert_email" {
  description = "Email that gets the CloudWatch alarm notifications (set it in terraform.tfvars, which git ignores)"
  type        = string
}

variable "github_repo" {
  description = "owner/name of the repo allowed to deploy"
  type        = string
  default     = "CSUSC-CChen/idx-exchange-aws-cloud-internship"
}

variable "github_sub_with_ids" {
  description = "The newer OIDC subject format with numeric IDs, found in CloudTrail in Week 10"
  type        = string
  default     = "repo:CSUSC-CChen@173212024/idx-exchange-aws-cloud-internship@1377748763:ref:refs/heads/main"
}
