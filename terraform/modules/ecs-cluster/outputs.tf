output "cluster_name" {
  description = "ECS クラスタ名。ecspresso.yml の cluster に使う"
  value       = aws_ecs_cluster.this.name
}

output "cluster_arn" {
  description = "ECS クラスタの ARN"
  value       = aws_ecs_cluster.this.arn
}

output "task_security_group_id" {
  description = "ECS タスクのセキュリティグループ ID。サービス定義と、DB の許可元指定に使う"
  value       = aws_security_group.task.id
}

output "execution_role_arn" {
  description = "タスク実行ロールの ARN。タスク定義の executionRoleArn に使う"
  value       = aws_iam_role.execution.arn
}

output "log_group_name" {
  description = "CloudWatch Logs のロググループ名。タスク定義の awslogs-group に使う"
  value       = aws_cloudwatch_log_group.this.name
}
