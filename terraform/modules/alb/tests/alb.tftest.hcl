# alb モジュールのテスト。先に network を作り、その上に ALB を作る（Floci に対して実行→自動破棄）。
provider "aws" {
  region                      = "ap-northeast-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true

  endpoints {
    ec2   = "http://localhost:4566"
    elbv2 = "http://localhost:4566"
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

run "creates_alb_listener_and_ip_target_group" {
  command = apply

  variables {
    name_prefix       = "tftest-alb"
    vpc_id            = run.setup_network.vpc_id
    public_subnet_ids = run.setup_network.public_subnet_ids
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
}
