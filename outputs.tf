output "alb_dns" {
  value = aws_lb.app.dns_name
}

output "cluster_name" {
  value = aws_ecs_cluster.main_cluster.name
}

output "service_name" {
  value = aws_ecs_service.web.name
}

output "cd_app" {
  value = aws_codedeploy_app.ecs.name
}

output "cd_group" {
  value = aws_codedeploy_deployment_group.ecs.deployment_group_name
}