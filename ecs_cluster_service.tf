resource "aws_security_group" "tasks" {
  name = "${var.project_name}-tasks-sg"
  vpc_id = aws_vpc.bluegreen.id
  ingress {
    from_port = 80
    to_port = 80
    protocol = "tcp"
    security_groups = [aws_security_group.alb.id]
  }
  egress {
    from_port = 0
    to_port = 0
    protocol = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    }
}

resource "aws_iam_role" "ecs_task" {
  name = "${var.project_name}-ecs-task-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_task_assume.json
}

data "aws_iam_policy_document" "ecs_task_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution" {
  role       = aws_iam_role.ecs_task.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_cloudwatch_log_group" "ecs" {
  name = "/ecs/${var.project_name}"
  retention_in_days = 7
}

resource "aws_iam_role" "ecs_exec" {
  name = "${var.project_name}-ecs-exec"
  assume_role_policy = data.aws_iam_policy_document.ecs_task_assume.json
}



resource "aws_iam_role_policy_attachment" "ecs_exec_policy" {
  role = aws_iam_role.ecs_exec.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

#Task Definition with secret SSM
resource "aws_ecs_task_definition" "web" {
  family = "${var.project_name}-web"
  network_mode = "awsvpc"
  requires_compatibilities = ["EC2"]
  cpu = "256"
  memory = "512"
  task_role_arn      = aws_iam_role.ecs_task.arn
  execution_role_arn = aws_iam_role.ecs_exec.arn
  
  container_definitions = jsonencode([
    {
        name = "web"
        image = "nginxdemos/hello:latest"
        essential = true
        portMappings = [{
            containerPort = 80
            protocol = "tcp"
        }]
        logConfiguration = {
            logDriver = "awslogs"
            options = {
                awslogs-group = aws_cloudwatch_log_group.ecs.name
                awslogs-region = var.region
                awslogs-stream-prefix = "web"
            }
        }
        secrets = [
            {
                name = "APP_SECRET"
                valueFrom = aws_ssm_parameter.app_secret.arn
            }
        ]
    }
  ])
  }

  #Service managed from CodeDeploy
  resource "aws_ecs_service" "web" {
    name = "${var.project_name}-web"
    cluster = aws_ecs_cluster.main_cluster.id
    task_definition = aws_ecs_task_definition.web.arn
    desired_count = 2
    enable_execute_command = true
    
    
    deployment_controller {
      type = "CODE_DEPLOY"
    }

    capacity_provider_strategy {
      capacity_provider = aws_ecs_capacity_provider.asg.name
      weight = 1

    }
    network_configuration {
      subnets = [for s in aws_subnet.private : s.id]
      security_groups = [aws_security_group.tasks.id]
      assign_public_ip = false
    }
    #Warning: with CodeDeploy we're mapping service on "blue" TG - after that CodeDeploy will switched on green
    load_balancer {
      target_group_arn = aws_lb_target_group.blue.arn
      container_name = "web"
      container_port = 80
    }

    depends_on = [ aws_lb_listener.prod, aws_ecs_cluster_capacity_providers.attach]
  }

  