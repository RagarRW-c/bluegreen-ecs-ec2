data "aws_ssm_parameter" "ecs_al2" {
  name = "/aws/service/ecs/optimized-ami/amazon-linux-2/recommended"
}

locals {
  ecs_ami_id = jsondecode(data.aws_ssm_parameter.ecs_al2.value).image_id
}

resource "aws_security_group" "ecs_instances" {
  name   = "${var.project_name}-ecs-instances-sg"
  vpc_id = aws_vpc.bluegreen.id
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

locals {
  ecs_user_data = <<-EOF
  #!/bin/bash -xe
  echo "ECS_CLUSTER=${aws_ecs_cluster.main_cluster.name}" >> /etc/ecs/ecs/config
  echo "ECS_ENABLE_TASK_IAM_ROLE=true" >> /etc/ecs/ecs.config
  echo "ECS_ENABLE_TASK_ENI=true" >> /etc/ecs/ecs.config
  EOF
}

resource "aws_launch_template" "ecs" {
  name_prefix   = "${var.project_name}-lt-"
  image_id      = local.ecs_ami_id
  instance_type = var.instance_type
  key_name      = var.key_name
  user_data     = base64encode(local.ecs_user_data)
  iam_instance_profile {
    name = aws_iam_instance_profile.ecs.name
  }
}

resource "aws_autoscaling_group" "ecs" {
  name                = "${var.project_name}-asg"
  desired_capacity    = var.desired_capacity
  max_size            = var.max_size
  min_size            = var.min_size
  vpc_zone_identifier = [for s in aws_subnet.private : s.id]
  launch_template {
    id      = aws_launch_template.ecs.id
    version = aws_launch_template.ecs.latest_version
  }
  protect_from_scale_in = true
  tag {
    key                 = "Name"
    value               = "${var.project_name}-ecs-instance"
    propagate_at_launch = true
  }
}


resource "aws_ecs_cluster" "main_cluster" {
  name = "${var.project_name}-ecs"
  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

resource "aws_ecs_capacity_provider" "asg" {
  name = "${var.project_name}-cp"
  auto_scaling_group_provider {
    auto_scaling_group_arn         = aws_autoscaling_group.ecs.arn
    managed_termination_protection = "ENABLED"
    managed_scaling {

      status                    = "ENABLED"
      target_capacity           = 80
      minimum_scaling_step_size = 1
      maximum_scaling_step_size = 2
    }
  }
}


resource "aws_ecs_cluster_capacity_providers" "attach" {
  cluster_name       = aws_ecs_cluster.main_cluster.name
  capacity_providers = [aws_ecs_capacity_provider.asg.name]
  default_capacity_provider_strategy {
    capacity_provider = aws_ecs_capacity_provider.asg.name
    weight            = 1
  }
}
