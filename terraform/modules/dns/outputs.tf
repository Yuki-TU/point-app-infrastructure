output "zone_id" {
  description = "ホストゾーンの ID。レコードを追加するときに使う"
  value       = aws_route53_zone.this.zone_id
}

output "certificate_arn" {
  description = "検証済みの証明書の ARN。検証完了を待ってから ALB が使えるよう、validation の値を出す"
  value       = aws_acm_certificate_validation.this.certificate_arn
}

output "name_servers" {
  description = "ゾーンのネームサーバー。実 AWS で新しくゾーンを作ったら、ドメインの登録先に設定する"
  value       = aws_route53_zone.this.name_servers
}
