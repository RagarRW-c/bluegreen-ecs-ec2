resource "aws_ssm_parameter" "app_secret" {
  name  = "/${var.project_name}/APP_SECRET"
  type  = "SecureString"
  value = "dev-secret-change-me"
}

