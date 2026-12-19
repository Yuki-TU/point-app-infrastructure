output "vpc_id" {
  description = "VPC の ID"
  value       = aws_vpc.this.id
}

output "public_subnet_ids" {
  description = "パブリックサブネットの ID（azs と同じ順）。ALB を置く"
  value       = aws_subnet.public[*].id
}

output "private_app_subnet_ids" {
  description = "アプリ用プライベートサブネットの ID（azs と同じ順）。ECS を置く"
  value       = aws_subnet.private_app[*].id
}

output "private_db_subnet_ids" {
  description = "DB 用プライベートサブネットの ID（azs と同じ順）。Aurora を置く"
  value       = aws_subnet.private_db[*].id
}
