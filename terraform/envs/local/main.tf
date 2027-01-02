# 各モジュールを組み立てるファイル。ここが「全体の設計図」になる。
#
#   network ─┬─> alb ──────────────┐
#            ├─> ecs-cluster <─────┤ (ALB の SG からだけ受け付ける)
#            └─> aurora <──────────┘ (ECS タスクの SG からだけ受け付ける)
#   dns ──> alb（ホストゾーンと証明書を渡す）
#   ecr: 独立（イメージの置き場）
#
# 依存関係は「モジュールの出力を別モジュールの入力に渡す」ことで自然に決まり、Terraform が作成順を解決する。

locals {
  container_port = 80 # nginx の待ち受けポート
}

module "network" {
  source      = "../../modules/network"
  name_prefix = var.name_prefix
  azs         = var.azs
}

module "ecr" {
  source          = "../../modules/ecr"
  name_prefix     = var.name_prefix
  repository_name = "point-app/nginx"
}

module "dns" {
  source      = "../../modules/dns"
  name_prefix = var.name_prefix
  zone_name   = var.zone_name
  domain_name = var.domain_name
}

module "alb" {
  source            = "../../modules/alb"
  name_prefix       = var.name_prefix
  vpc_id            = module.network.vpc_id
  public_subnet_ids = module.network.public_subnet_ids
  container_port    = local.container_port
  certificate_arn   = module.dns.certificate_arn
  zone_id           = module.dns.zone_id
  domain_name       = var.domain_name
}

module "aurora" {
  source        = "../../modules/aurora"
  name_prefix   = var.name_prefix
  vpc_id        = module.network.vpc_id
  db_subnet_ids = module.network.private_db_subnet_ids

  # DB に入れるのは ECS タスクだけ。
  allowed_security_group_ids = [module.ecs_cluster.task_security_group_id]
}

module "ecs_cluster" {
  source                = "../../modules/ecs-cluster"
  name_prefix           = var.name_prefix
  vpc_id                = module.network.vpc_id
  alb_security_group_id = module.alb.alb_security_group_id
  container_port        = local.container_port

  # タスク実行ロールに、DB 接続情報の Secret だけ読ませる。
  secret_arns = [module.aurora.secret_arn]
}
