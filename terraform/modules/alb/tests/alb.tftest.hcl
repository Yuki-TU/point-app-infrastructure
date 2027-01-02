# alb モジュールのテスト。先に network を作り、その上に ALB を作る（Floci に対して実行→自動破棄）。
provider "aws" {
  region                      = "ap-northeast-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true

  endpoints {
    ec2     = "http://localhost:4566"
    elbv2   = "http://localhost:4566"
    route53 = "http://localhost:4566"
    acm     = "http://localhost:4566"
  }
}

# 前提となるネットワーク。
run "setup_network" {
  command = apply

  module {
    source = "../network"
  }

  variables {
    name_prefix = "tftest-alb"
    azs         = { "ap-northeast-1a" = 0, "ap-northeast-1c" = 1 }
  }
}

# 前提となるホストゾーンと証明書。
run "setup_dns" {
  command = apply

  module {
    source = "../dns"
  }

  variables {
    name_prefix = "tftest-alb"
    zone_name   = "tftest.example.com"
    domain_name = "app.tftest.example.com"
  }
}

run "creates_alb_listener_and_ip_target_group" {
  command = apply

  variables {
    name_prefix       = "tftest-alb"
    vpc_id            = run.setup_network.vpc_id
    public_subnet_ids = run.setup_network.public_subnet_ids
    certificate_arn   = run.setup_dns.certificate_arn
    zone_id           = run.setup_dns.zone_id
    domain_name       = "app.tftest.example.com"
  }

  assert {
    condition     = output.alb_dns_name != ""
    error_message = "ALB の DNS 名が空です"
  }
  assert {
    condition     = startswith(output.target_group_arn, "arn:aws:elasticloadbalancing:")
    error_message = "ターゲットグループの ARN が不正です"
  }
  assert {
    condition     = output.alb_security_group_id != ""
    error_message = "ALB 用セキュリティグループが作られていません"
  }
  assert {
    condition     = aws_lb_listener.https.port == 443 && aws_lb_listener.https.protocol == "HTTPS"
    error_message = "443 の HTTPS リスナーがありません"
  }
  assert {
    condition     = aws_lb_listener.http.default_action[0].type == "redirect"
    error_message = "80 番がリダイレクトになっていません"
  }
  assert {
    condition     = aws_route53_record.alias.type == "A"
    error_message = "エイリアスレコードがありません"
  }
  assert {
    condition     = aws_lb_listener.https.certificate_arn == run.setup_dns.certificate_arn && aws_lb_listener.https.default_action[0].target_group_arn == aws_lb_target_group.this.arn
    error_message = "HTTPS リスナーの証明書か転送先が違います"
  }
  assert {
    condition     = aws_lb_listener.http.default_action[0].redirect[0].port == "443" && aws_lb_listener.http.default_action[0].redirect[0].protocol == "HTTPS" && aws_lb_listener.http.default_action[0].redirect[0].status_code == "HTTP_301"
    error_message = "リダイレクトの内容が違います"
  }
  assert {
    condition     = aws_route53_record.alias.name == "app.tftest.example.com" && one(aws_route53_record.alias.alias).name == aws_lb.this.dns_name
    error_message = "エイリアスレコードの向き先が違います"
  }
}
