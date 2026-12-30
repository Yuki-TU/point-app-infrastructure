output "vpc_id" {
  description = "VPC の ID"
  value       = aws_vpc.this.id
}

output "public_subnet_ids" {
  description = "パブリックサブネットの ID（AZ 名の順）。ALB を置く"
  value       = [for s in aws_subnet.public : s.id]
}

output "private_app_subnet_ids" {
  description = "アプリ用プライベートサブネットの ID（AZ 名の順）。ECS を置く"
  value       = [for s in aws_subnet.private_app : s.id]
}

output "private_db_subnet_ids" {
  description = "DB 用プライベートサブネットの ID（AZ 名の順）。Aurora を置く"
  value       = [for s in aws_subnet.private_db : s.id]
}
