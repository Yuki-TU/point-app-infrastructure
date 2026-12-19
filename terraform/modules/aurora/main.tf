# Aurora PostgreSQL クラスタ。ECS のアプリからだけ接続できる、閉じた DB を作る。
#
# Aurora の構造:  クラスタ（データを持つ共有ストレージ + 接続先 endpoint）
#                 └ インスタンス（計算を担当。ここでは 1 台。本番は別 AZ に 2 台以上が普通）

# ---- セキュリティグループ ----
# 「許可された SG（= ECS タスク）から 5432 だけ」。IP アドレスではなく SG で指定するのがポイントで、
# タスクの IP が変わっても、台数が増えても設定を変えなくてよい。
resource "aws_security_group" "db" {
  name        = "${var.name_prefix}-db-sg"
  description = "Allow PostgreSQL only from allowed security groups"
  vpc_id      = var.vpc_id

  tags = { Name = "${var.name_prefix}-db-sg" }
}

resource "aws_vpc_security_group_ingress_rule" "from_app" {
  count = length(var.allowed_security_group_ids)

  security_group_id            = aws_security_group.db.id
  description                  = "PostgreSQL from app"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = var.allowed_security_group_ids[count.index]

  # 【Floci の挙動差を吸収】Floci はこの値を "000000000000/sg-xxxx"（アカウントID付き）の形で
  # 読み返すため、毎回「差分あり」になってしまう。実 AWS では起きないので、実運用ではこの行は不要。
  lifecycle {
    ignore_changes = [referenced_security_group_id]
  }
}

# ---- サブネットグループ: 「DB をどのサブネットに置くか」 ----
resource "aws_db_subnet_group" "this" {
  name       = "${var.name_prefix}-db-subnets"
  subnet_ids = var.db_subnet_ids

  tags = { Name = "${var.name_prefix}-db-subnets" }
}

# ---- マスターパスワード ----
# コードに直書きせず、ランダム生成して Secrets Manager に保存する。
# special = false は、接続文字列で面倒になる記号を避けるため。
resource "random_password" "master" {
  length  = 24
  special = false
}

# ---- クラスタ本体 ----
resource "aws_rds_cluster" "this" {
  cluster_identifier = "${var.name_prefix}-aurora"
  engine             = "aurora-postgresql"
  engine_version     = var.engine_version
  database_name      = var.database_name
  master_username    = var.master_username
  master_password    = random_password.master.result

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.db.id]

  storage_encrypted = true # 保存時の暗号化

  # 学習用: 削除時にスナップショットを取らない（作り直しを繰り返すため）。本番では false にする。
  skip_final_snapshot = true

  tags = { Name = "${var.name_prefix}-aurora" }

  # 【Floci の挙動差を吸収】Floci は RDS クラスタのタグと SG 割り当てを読み返さない（SG は常に
  # "sg-00000000" と返る）ため、毎回「差分あり」になってしまう。実 AWS では起きないので、
  # 実運用ではこの設定は不要（むしろ SG の変更を見逃すので外すこと）。
  lifecycle {
    ignore_changes = [tags, tags_all, vpc_security_group_ids]
  }
}

resource "aws_rds_cluster_instance" "this" {
  identifier         = "${var.name_prefix}-aurora-1"
  cluster_identifier = aws_rds_cluster.this.id
  engine             = aws_rds_cluster.this.engine
  engine_version     = aws_rds_cluster.this.engine_version
  instance_class     = "db.t4g.medium"

  tags = { Name = "${var.name_prefix}-aurora-1" }
}

# ---- 接続情報を Secrets Manager に保存 ----
# ECS のタスク定義から「secrets」として参照すると、パスワードを環境変数に直書きせずに渡せる。
# キー名（host/port/username/password）は既存の Codepipeline/taskdef.json に合わせている。
resource "aws_secretsmanager_secret" "db" {
  name = "${var.name_prefix}/aurora"

  # 学習用: 削除を即時にして、destroy → apply の作り直しで「削除待ち」に引っかからないようにする。
  # 実 AWS の既定は 30 日の猶予（誤削除対策）。
  recovery_window_in_days = 0

  tags = { Name = "${var.name_prefix}-aurora-secret" }
}

resource "aws_secretsmanager_secret_version" "db" {
  secret_id = aws_secretsmanager_secret.db.id

  secret_string = jsonencode({
    host     = aws_rds_cluster.this.endpoint
    port     = aws_rds_cluster.this.port
    username = var.master_username
    password = random_password.master.result
    dbname   = var.database_name
  })
}
