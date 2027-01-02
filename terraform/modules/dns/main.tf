# ドメイン（Route53）と HTTPS 用の証明書（ACM）を作るモジュール。
# 証明書は ALB より長生きするので、ALB モジュールとは分けている。

# ホストゾーン: このドメインの DNS レコードを置く入れ物。
# 実 AWS で既にゾーンがある場合は、作らずに data "aws_route53_zone" で参照する。
resource "aws_route53_zone" "this" {
  name = var.zone_name

  tags = { Name = "${var.name_prefix}-zone" }
}

# サーバー証明書の発行を ACM に依頼する。
resource "aws_acm_certificate" "this" {
  domain_name       = var.domain_name
  validation_method = "DNS" # 指定されたレコードを DNS に置けることで、ドメインの管理者だと証明する

  tags = { Name = "${var.name_prefix}-cert" }

  # 作り直すときは新しい証明書を先に作る（使用中の証明書は削除できないため）。
  lifecycle {
    create_before_destroy = true
  }
}

# ACM が指定した検証用のレコードをゾーンに置く。
# 注意: Floci はこのレコードを確認せずに発行するので、ここが間違っていても Floci では気付けない。
resource "aws_route53_record" "validation" {
  for_each = {
    for o in aws_acm_certificate.this.domain_validation_options : o.domain_name => o
  }

  zone_id = aws_route53_zone.this.zone_id
  name    = each.value.resource_record_name
  type    = each.value.resource_record_type
  records = [each.value.resource_record_value]
  ttl     = 60
}

# 検証が終わる（証明書が ISSUED になる）まで待つ。
resource "aws_acm_certificate_validation" "this" {
  certificate_arn         = aws_acm_certificate.this.arn
  validation_record_fqdns = [for r in aws_route53_record.validation : r.fqdn]
}
