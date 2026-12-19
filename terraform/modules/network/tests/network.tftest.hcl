# network モジュールのテスト。Floci（localhost:4566）に対して本当に作成し、終わると自動で破棄する。
# 実行: cd terraform/modules/network && terraform init && terraform test

# テスト用の provider。envs/local/provider.tf と同じ「Floci に向ける」設定。
provider "aws" {
  region                      = "ap-northeast-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true

  endpoints {
    ec2 = "http://localhost:4566"
  }
}

variables {
  name_prefix = "tftest-net"
  azs         = ["ap-northeast-1a", "ap-northeast-1c"]
}

run "creates_three_subnet_tiers_across_two_azs" {
  command = apply

  assert {
    condition     = output.vpc_id != ""
    error_message = "VPC が作られていません"
  }
  assert {
    condition     = length(output.public_subnet_ids) == 2
    error_message = "パブリックサブネットは AZ ごとに 1 つ（計 2）必要です"
  }
  assert {
    condition     = length(output.private_app_subnet_ids) == 2
    error_message = "アプリ用プライベートサブネットは計 2 必要です"
  }
  assert {
    condition     = length(output.private_db_subnet_ids) == 2
    error_message = "DB 用プライベートサブネットは計 2 必要です"
  }
}

run "rejects_invalid_vpc_cidr" {
  command = plan

  variables {
    vpc_cidr = "not-a-cidr"
  }

  expect_failures = [var.vpc_cidr]
}

run "rejects_single_az" {
  command = plan

  variables {
    azs = ["ap-northeast-1a"]
  }

  expect_failures = [var.azs]
}

# NAT Gateway を有効にしても Floci 上で作成・破棄できること（既定はオフ）。
run "nat_gateway_can_be_enabled" {
  command = apply

  variables {
    enable_nat_gateway = true
  }

  assert {
    condition     = output.vpc_id != ""
    error_message = "NAT 有効でも VPC が作られる必要があります"
  }
}

# /25 のように小さすぎる CIDR は、サブネット（/24）に分割できないので事前に拒否する。
run "rejects_vpc_cidr_too_small_to_split" {
  command = plan

  variables {
    vpc_cidr = "10.0.0.0/25"
  }

  expect_failures = [var.vpc_cidr]
}

# AZ が 9 個以上だと、層ごとのサブネット番号帯が重なるので拒否する。
run "rejects_more_than_eight_azs" {
  command = plan

  variables {
    azs = ["a", "b", "c", "d", "e", "f", "g", "h", "i"]
  }

  expect_failures = [var.azs]
}
