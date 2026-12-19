# ecr モジュールのテスト（Floci に対して作成→破棄）。実行: terraform init && terraform test
provider "aws" {
  region                      = "ap-northeast-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true

  endpoints {
    ecr = "http://localhost:4566"
  }
}

variables {
  name_prefix     = "tftest"
  repository_name = "tftest/nginx"
}

run "creates_repository_with_url_containing_name" {
  command = apply

  assert {
    condition     = strcontains(output.repository_url, "tftest/nginx")
    error_message = "repository_url にリポジトリ名が含まれていません: ${output.repository_url}"
  }
  assert {
    condition     = startswith(output.repository_arn, "arn:aws:ecr:")
    error_message = "repository_arn が ECR の ARN 形式ではありません"
  }
}
