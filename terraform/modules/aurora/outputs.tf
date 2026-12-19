output "cluster_endpoint" {
  description = "書き込み用エンドポイント（アプリが接続するホスト名）"
  value       = aws_rds_cluster.this.endpoint
}

output "port" {
  description = "DB のポート番号"
  value       = aws_rds_cluster.this.port
}

output "security_group_id" {
  description = "DB のセキュリティグループ ID"
  value       = aws_security_group.db.id
}

output "secret_arn" {
  description = "接続情報（パスワード含む）を保存した Secret の ARN。値そのものは出力せず、ARN だけを渡す"
  value       = aws_secretsmanager_secret.db.arn
}
