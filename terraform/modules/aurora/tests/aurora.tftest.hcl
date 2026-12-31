# aurora モジュールのテスト。network の上に Aurora クラスタを作る（Floci に対して実行→自動破棄）。
# Aurora は実際に PostgreSQL の Docker コンテナを起動するため、数十秒〜かかることがある。
provider "aws" {
  region                      = "ap-northeast-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true

  endpoints {
    ec2            = "http://localhost:4566"
    rds            = "http://localhost:4566"
    secretsmanager = "http://localhost:4566"
  }
}

run "setup_network" {
  command = apply

  module {
    source = "../network"
  }

  variables {
    name_prefix = "tftest-db"
    azs         = { "ap-northeast-1a" = 0, "ap-northeast-1c" = 1 }
  }
}

run "creates_aurora_postgresql_cluster_and_secret" {
  command = apply

  variables {
    name_prefix                = "tftest-db"
    vpc_id                     = run.setup_network.vpc_id
    db_subnet_ids              = run.setup_network.private_db_subnet_ids
    allowed_security_group_ids = []
  }

  assert {
    condition     = output.cluster_endpoint != ""
    error_message = "クラスタのエンドポイントが空です"
  }
  assert {
    # 実 AWS なら 5432 だが、Floci は DB コンテナの手前に別のプロキシポート（例: 7001）を割り当てて返す。
    condition     = output.port > 0
    error_message = "DB のポートが取得できていません"
  }
  assert {
    condition     = startswith(output.secret_arn, "arn:aws:secretsmanager:")
    error_message = "DB 認証情報の Secret の ARN が不正です"
  }
}
