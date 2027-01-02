# AWS プロバイダーの設定。Terraform の中で「Floci か本物の AWS か」の違いを持つのはここだけ。
# 実 AWS で使うときは、`skip_*` / `s3_use_path_style` / `endpoints` ブロック / 固定の access_key を外す。
# 注意: リポジトリ直下の mise.toml の [env] も AWS_ENDPOINT_URL とダミー認証を設定している。
#       provider はこの環境変数も読むので、実 AWS に繋ぐときは [env] も外す（または mise の外で実行する）こと。
provider "aws" {
  region = "ap-northeast-1"

  # Floci はダミー認証でよい。
  access_key = "test"
  secret_key = "test"

  # 本物の AWS に問い合わせる検証（認証情報・アカウントID・EC2メタデータ）をスキップする。
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  s3_use_path_style           = true

  # 使うサービスごとに、API の宛先を Floci（localhost:4566）に向ける。
  # 使うサービスを足したら、ここにも足す必要がある。
  endpoints {
    ec2            = "http://localhost:4566"
    elbv2          = "http://localhost:4566"
    ecs            = "http://localhost:4566"
    ecr            = "http://localhost:4566"
    rds            = "http://localhost:4566"
    iam            = "http://localhost:4566"
    logs           = "http://localhost:4566"
    secretsmanager = "http://localhost:4566"
    sts            = "http://localhost:4566"
    route53        = "http://localhost:4566"
    acm            = "http://localhost:4566"
  }

  # 全リソースに自動でタグを付ける。どのリソースがこのプロジェクトのものか一目で分かる。
  default_tags {
    tags = var.common_tags
  }
}
