# ecs-cluster モジュールのテスト。network と alb を先に作り、その上に ECS クラスタ周辺を作る。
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
    ecs   = "http://localhost:4566"
    iam   = "http://localhost:4566"
    logs  = "http://localhost:4566"
  }
}

run "setup_network" {
  command = apply

  module {
    source = "../network"
  }

  variables {
    name_prefix = "tftest-ecs"
    azs         = { "ap-northeast-1a" = 0, "ap-northeast-1c" = 1 }
  }
}

run "setup_alb" {
  command = apply

  module {
    source = "../alb"
  }

  variables {
    name_prefix       = "tftest-ecs"
    vpc_id            = run.setup_network.vpc_id
    public_subnet_ids = run.setup_network.public_subnet_ids
  }
}

run "creates_cluster_execution_role_and_task_sg" {
  command = apply

  variables {
    name_prefix           = "tftest-ecs"
    vpc_id                = run.setup_network.vpc_id
    alb_security_group_id = run.setup_alb.alb_security_group_id
    secret_arns           = ["arn:aws:secretsmanager:ap-northeast-1:000000000000:secret:dummy-AbCdEf"]
  }

  assert {
    condition     = startswith(output.cluster_name, "tftest-ecs")
    error_message = "クラスタ名は name_prefix で始まる必要があります: ${output.cluster_name}"
  }
  assert {
    condition     = startswith(output.execution_role_arn, "arn:aws:iam::")
    error_message = "実行ロールの ARN が不正です"
  }
  assert {
    condition     = output.task_security_group_id != ""
    error_message = "タスク用セキュリティグループが作られていません"
  }
  assert {
    condition     = output.log_group_name != ""
    error_message = "ロググループが作られていません"
  }
}
