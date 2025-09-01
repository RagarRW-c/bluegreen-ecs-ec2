resource "aws_security_group" "alb" {
  name   = "${var.project_name}-alb-sg"
  vpc_id = aws_vpc.bluegreen.id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    from_port   = 9000
    to_port     = 9000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_lb" "app" {
  name               = "${var.project_name}alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = [for s in aws_subnet.public : s.id]
}

#Two TG for Blue/Green
resource "aws_lb_target_group" "blue" {
  name        = "${var.project_name}-tg-blue"
  vpc_id      = aws_vpc.bluegreen.id
  port        = 80
  protocol    = "HTTP"
  target_type = "ip"
  health_check {
    path = "/"
  }
  deregistration_delay = 30 ##
}

resource "aws_lb_target_group" "green" {
  name        = "${var.project_name}-tg-green"
  vpc_id      = aws_vpc.bluegreen.id
  port        = 80
  protocol    = "HTTP"
  target_type = "ip"
  health_check {
    path = "/"
  }
  deregistration_delay = 30 ##
}
#Listener for production and test
resource "aws_lb_listener" "prod" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.blue.arn
  }
}

resource "aws_lb_listener" "test" {
  load_balancer_arn = aws_lb.app.arn
  port              = 9000
  protocol          = "HTTP"
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.green.arn
  }
}