# ECS クラスタと、その周辺（実行ロール・ログ・セキュリティグループ）を作るモジュール。
# ※ ECS の「サービス」と「タスク定義」はここでは作らない。ecspresso が管理する（ecspresso/ ディレクトリ）。
#   理由: タスク定義はイメージのタグ更新などで頻繁に変わる。変更の速い部分をアプリのデプロイ側
#   （ecspresso）に、変更の遅い土台を Terraform に分けると、役割が混ざらず運用しやすい。

resource "aws_ecs_cluster" "this" {
  name = "${var.name_prefix}-cluster"

  # CloudWatch Container Insights（詳細メトリクス）は有料なので学習用ではオフ。
  setting {
    name  = "containerInsights"
    value = "disabled"
  }

  tags = { Name = "${var.name_prefix}-cluster" }
}

# 使える起動タイプを Fargate（サーバー管理不要）にする。
resource "aws_ecs_cluster_capacity_providers" "this" {
  cluster_name       = aws_ecs_cluster.this.name
  capacity_providers = ["FARGATE"]

  default_capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
  }
}

# ---- ログの出力先 ----
resource "aws_cloudwatch_log_group" "this" {
  name              = "/ecs/${var.name_prefix}"
  retention_in_days = 7 # ログを溜め続けると料金がかさむので、期限を決める
}

# ---- タスク実行ロール ----
# 「ECS 自身」がタスクを起動するときに使う権限（ECR からイメージを pull、ログ出力、Secret の読み取り）。
# アプリのコードが AWS を呼ぶための権限（タスクロール）とは別物。
data "aws_iam_policy_document" "ecs_tasks_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "execution" {
  name               = "${var.name_prefix}-ecs-execution-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume.json

  tags = { Name = "${var.name_prefix}-ecs-execution-role" }
}

# AWS 管理ポリシー: ECR の pull と CloudWatch Logs への書き込み。
resource "aws_iam_role_policy_attachment" "execution_managed" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# 指定された Secret だけを読めるようにする（最小権限）。Secret が無ければ作らない。
resource "aws_iam_role_policy" "read_secrets" {
  count = length(var.secret_arns) > 0 ? 1 : 0

  name = "read-secrets"
  role = aws_iam_role.execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = var.secret_arns
    }]
  })
}

# ---- タスク用セキュリティグループ ----
# 受信: ALB の SG からのコンテナポートだけ（インターネットから直接は届かない）。
# 送信: 全許可（DB への接続や、イメージ取得のため）。
resource "aws_security_group" "task" {
  name        = "${var.name_prefix}-task-sg"
  description = "Allow traffic from the ALB to ECS tasks"
  vpc_id      = var.vpc_id

  tags = { Name = "${var.name_prefix}-task-sg" }
}

resource "aws_vpc_security_group_ingress_rule" "from_alb" {
  security_group_id            = aws_security_group.task.id
  description                  = "App port from the ALB"
  ip_protocol                  = "tcp"
  from_port                    = var.container_port
  to_port                      = var.container_port
  referenced_security_group_id = var.alb_security_group_id

  # 【Floci の挙動差を吸収】Floci はこの値を "000000000000/sg-xxxx"（アカウントID付き）の形で
  # 読み返すため、毎回「差分あり」になってしまう。実 AWS では起きないので、実運用ではこの行は不要。
  lifecycle {
    ignore_changes = [referenced_security_group_id]
  }
}

resource "aws_vpc_security_group_egress_rule" "all_out" {
  security_group_id = aws_security_group.task.id
  description       = "Allow all outbound"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}
