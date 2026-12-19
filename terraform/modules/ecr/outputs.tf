output "repository_url" {
  description = "docker push / ECS のタスク定義で使うリポジトリ URL"
  value       = aws_ecr_repository.this.repository_url
}

output "repository_arn" {
  description = "リポジトリの ARN（IAM ポリシーで権限を絞るときに使う）"
  value       = aws_ecr_repository.this.arn
}
