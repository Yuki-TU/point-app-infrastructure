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
  azs         = { "ap-northeast-1a" = 0, "ap-northeast-1c" = 1 }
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

# AZ を足しても既存サブネットが作り直されないこと。
# 追加する AZ は名前順で a と c の間に入るものを選ぶ（並び順で割り当てていると、ここで c がずれる）。
run "adding_an_az_keeps_existing_subnets" {
  command = plan

  variables {
    azs = { "ap-northeast-1a" = 0, "ap-northeast-1b" = 2, "ap-northeast-1c" = 1 }
  }

  assert {
    condition = (
      aws_subnet.public["ap-northeast-1c"].cidr_block == "10.0.1.0/24" &&
      aws_subnet.private_app["ap-northeast-1c"].cidr_block == "10.0.9.0/24" &&
      aws_subnet.private_db["ap-northeast-1c"].cidr_block == "10.0.17.0/24"
    )
    error_message = "既存 AZ の CIDR が変わっています"
  }
  assert {
    condition     = contains(output.public_subnet_ids, run.creates_three_subnet_tiers_across_two_azs.public_subnet_ids[1])
    error_message = "既存のサブネットが作り直されます"
  }
}

run "rejects_duplicate_cidr_numbers" {
  command = plan

  variables {
    azs = { "ap-northeast-1a" = 0, "ap-northeast-1c" = 0 }
  }

  expect_failures = [var.azs]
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
    azs = { "ap-northeast-1a" = 0 }
  }

  expect_failures = [var.azs]
}

# NAT Gateway を有効にしても Floci 上で作成・破棄できること（既定はオフ）。
run "nat_gateway_can_be_enabled" {
  command = apply

  variables {
    enable_nat_gateway = true
  }

  # NAT は CIDR 番号が最小の AZ に置く（後から AZ を足しても NAT が動かないように）。
  assert {
    condition     = aws_nat_gateway.this[0].subnet_id == aws_subnet.public["ap-northeast-1a"].id
    error_message = "NAT Gateway は番号 0 の AZ の public サブネットに置く必要があります"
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

# 番号は 0〜7。8 以上は層ごとの番号帯が重なるので拒否する。
run "rejects_cidr_number_out_of_range" {
  command = plan

  variables {
    azs = { "ap-northeast-1a" = 0, "ap-northeast-1c" = 8 }
  }

  expect_failures = [var.azs]
}
