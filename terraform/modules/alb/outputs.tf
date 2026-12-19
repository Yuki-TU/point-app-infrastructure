output "alb_arn" {
  description = "ALB の ARN"
  value       = aws_lb.this.arn
}

output "alb_dns_name" {
  description = "ALB にアクセスするための DNS 名"
  value       = aws_lb.this.dns_name
}

output "alb_security_group_id" {
  description = "ALB のセキュリティグループ ID。ECS 側で「この SG からのみ許可」に使う"
  value       = aws_security_group.alb.id
}

output "target_group_arn" {
  description = "ターゲットグループの ARN。ecspresso のサービス定義で ECS サービスと結び付ける"
  value       = aws_lb_target_group.this.arn
}
