# ALB（Application Load Balancer）: インターネットからの HTTP を受けて ECS タスクへ振り分ける。
# 構成: インターネット → [ALB + リスナー(80)] → [ターゲットグループ] → ECS タスク

# ALB 用のセキュリティグループ（ファイアウォール）。
# インターネット全体から 80 番だけを受け付ける。ECS 側は「この SG からの通信だけ許可」にする（ecs-cluster モジュール）。
resource "aws_security_group" "alb" {
  name        = "${var.name_prefix}-alb-sg"
  description = "Allow HTTP from the internet to the ALB"
  vpc_id      = var.vpc_id

  tags = { Name = "${var.name_prefix}-alb-sg" }
}

resource "aws_vpc_security_group_ingress_rule" "http_from_internet" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTP from anywhere"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

# ALB からコンテナ（とヘルスチェック）への通信を出せるよう、送信は全許可にしておく。
resource "aws_vpc_security_group_egress_rule" "all_out" {
  security_group_id = aws_security_group.alb.id
  description       = "Allow all outbound"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_lb" "this" {
  name               = "${var.name_prefix}-alb"
  load_balancer_type = "application"
  internal           = false # インターネット向け
  security_groups    = [aws_security_group.alb.id]
  subnets            = var.public_subnet_ids # パブリックサブネットに置く

  tags = { Name = "${var.name_prefix}-alb" }
}

# ターゲットグループ: 「転送先の集まり」。ECS サービスが起動したタスクを自動でここに登録する。
resource "aws_lb_target_group" "this" {
  name     = "${var.name_prefix}-tg"
  vpc_id   = var.vpc_id
  port     = var.container_port
  protocol = "HTTP"

  # Fargate のタスクは awsvpc モード（タスクごとに専用 IP を持つ）なので、
  # 転送先は instance ではなく "ip" で指定する。ここを間違えるとタスクが登録されない。
  target_type = "ip"

  health_check {
    path                = var.health_check_path
    matcher             = "200-399"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  # 切り離し待ちを短くして、デプロイや destroy を速くする（既定は 300 秒）。
  deregistration_delay = 30

  tags = { Name = "${var.name_prefix}-tg" }
}

# リスナー: 80 番で待ち受け、ターゲットグループに転送する。
# HTTPS(443) にするには ACM 証明書が必要。学習用ではまず HTTP のみ（README で解説）。
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn
  }
}
