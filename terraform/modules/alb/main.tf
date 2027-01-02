# ALB（Application Load Balancer）: インターネットからの HTTPS を受けて ECS タスクへ振り分ける。
# 構成: インターネット → [ALB + リスナー(443)] → [ターゲットグループ] → ECS タスク
#       80 番に来たリクエストは 443 へリダイレクトする。

# ALB 用のセキュリティグループ（ファイアウォール）。
# インターネット全体から 80 番と 443 番だけを受け付ける。ECS 側は「この SG からの通信だけ許可」にする（ecs-cluster モジュール）。
resource "aws_security_group" "alb" {
  name = "${var.name_prefix}-alb-sg"
  # description は変更するとセキュリティグループが作り直しになるため、そのままにしている。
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

resource "aws_vpc_security_group_ingress_rule" "https_from_internet" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTPS from anywhere"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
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

# HTTPS リスナー: 443 番で TLS を終端し、ターゲットグループへは HTTP で転送する。
resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.this.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06" # TLS 1.2 以上だけを受け付ける
  certificate_arn   = var.certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn
  }
}

# HTTP リスナー: 80 番に来たら HTTPS へ恒久的にリダイレクトする（ホストやパスはそのまま）。
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"

    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

# 独自ドメインを ALB に向けるエイリアスレコード。
# CNAME ではなくエイリアスを使うのは、AWS では ALB の IP が変わっても追従し、問い合わせ料金もかからないため。
resource "aws_route53_record" "alias" {
  zone_id = var.zone_id
  name    = var.domain_name
  type    = "A"

  alias {
    name                   = aws_lb.this.dns_name
    zone_id                = aws_lb.this.zone_id
    evaluate_target_health = true
  }
}
