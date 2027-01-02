# ここの出力は、ecspresso（ecspresso/ecspresso.yml の tfstate プラグイン）がそのまま読む。
# 名前を変えると ecspresso 側の設定も壊れるので、変更するときは両方そろえること。

output "alb_dns_name" {
  description = "ALB の DNS 名。アクセスには app_url を使う（この名前は証明書の対象外）"
  value       = module.alb.alb_dns_name
}

output "ecr_repository_url" {
  description = "イメージを push する ECR リポジトリの URL"
  value       = module.ecr.repository_url
}

output "cluster_name" {
  description = "ECS クラスタ名"
  value       = module.ecs_cluster.cluster_name
}

output "target_group_arn" {
  description = "ECS サービスを結び付けるターゲットグループの ARN"
  value       = module.alb.target_group_arn
}

output "private_app_subnet_ids" {
  description = "ECS タスクを配置するプライベートサブネットの ID"
  value       = module.network.private_app_subnet_ids
}

output "task_security_group_id" {
  description = "ECS タスクのセキュリティグループ ID"
  value       = module.ecs_cluster.task_security_group_id
}

output "execution_role_arn" {
  description = "タスク実行ロールの ARN"
  value       = module.ecs_cluster.execution_role_arn
}

output "log_group_name" {
  description = "ログの出力先ロググループ名"
  value       = module.ecs_cluster.log_group_name
}

output "db_secret_arn" {
  description = "DB 接続情報（Secrets Manager）の ARN。値そのものではなく ARN のみ"
  value       = module.aurora.secret_arn
}

output "app_url" {
  description = "アプリの URL"
  value       = "https://${var.domain_name}/"
}

output "name_servers" {
  description = "ホストゾーンのネームサーバー（実 AWS ではドメインの登録先に設定する）"
  value       = module.dns.name_servers
}
