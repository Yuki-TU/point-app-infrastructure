# dns モジュールのテスト（Floci に対して実行→自動破棄）。
provider "aws" {
  region                      = "ap-northeast-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true

  endpoints {
    route53 = "http://localhost:4566"
    acm     = "http://localhost:4566"
  }
}

run "creates_zone_and_validated_certificate" {
  command = apply

  variables {
    name_prefix = "tftest-dns"
    zone_name   = "tftest.example.com"
    domain_name = "app.tftest.example.com"
  }

  assert {
    condition     = output.zone_id != ""
    error_message = "ホストゾーンが作られていません"
  }
  assert {
    condition     = startswith(output.certificate_arn, "arn:aws:acm:")
    error_message = "証明書の ARN が不正です"
  }
  assert {
    condition     = length(aws_route53_record.validation) == 1
    error_message = "DNS 検証レコードが作られていません"
  }
  # Floci は検証レコードを確認しないので、ACM の指定どおりかをここで確かめる。
  assert {
    condition = alltrue([
      for o in aws_acm_certificate.this.domain_validation_options :
      aws_route53_record.validation[o.domain_name].name == trimsuffix(o.resource_record_name, ".") &&
      aws_route53_record.validation[o.domain_name].type == o.resource_record_type &&
      contains(aws_route53_record.validation[o.domain_name].records, o.resource_record_value)
    ])
    error_message = "検証レコードが ACM の指定と一致しません"
  }
  assert {
    condition     = length(output.name_servers) > 0
    error_message = "ネームサーバーが出力されていません"
  }
}

run "rejects_domain_outside_zone" {
  command = plan

  variables {
    name_prefix = "tftest-dns"
    zone_name   = "tftest.example.com"
    domain_name = "app.example.net"
  }

  expect_failures = [var.domain_name]
}
