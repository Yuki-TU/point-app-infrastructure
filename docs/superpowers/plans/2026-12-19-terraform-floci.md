# Terraform + Floci + ecspresso Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Floci 上で、VPC・ALB・ECS Fargate・Aurora・ECR を Terraform で構築し、ECS サービスを ecspresso で運用できる学習用リポジトリにする。

**Architecture:** `terraform/modules/*` の自作モジュールを `terraform/envs/local` が組み立てる。provider だけが Floci の endpoint を向く。ECS のタスク定義とサービスは `ecspresso/` が管理し、Terraform の state を `tfstate` プラグインで読む。ツールは mise で固定する。

**Tech Stack:** Terraform（hashicorp/aws ~> 6.0, hashicorp/random）、Floci（Docker）、ecspresso 2.4.x、mise、awscli、nginx。

**Spec:** `docs/superpowers/specs/2026-12-19-terraform-floci-design.md`

## Global Constraints

- 作業ブランチ: `feature/terraform-floci`。既存の `CloudFormation/` `Codepipeline/` はユーザーの許可を得て削除済み（実装中に変更）。
- Floci endpoint は `http://localhost:4566`、認証は `test`/`test`、リージョン `ap-northeast-1`。
- AWS provider は `~> 6.0`、`required_version` を固定、`.terraform.lock.hcl` をコミットする。
- 名前の接頭辞は `point-app-local`、全リソースに共通タグ（`Project=point-app`, `Env=local`, `ManagedBy=terraform`）。
- Aurora は `aurora-postgresql`、NAT Gateway は変数 `enable_nat_gateway`（既定 `false`）。
- コミュニティモジュールは使わない。各 `.tf` には学習者向けに「なぜそうするか」のコメントを日本語で書く。
- 各モジュールは `variables.tf` の全変数に `description` を付ける。検証は各モジュールの `tests/*.tftest.hcl`（Floci に対する `terraform test`）。

## Review Focus

- Floci が止まっている状態で `terraform apply` した場合: 分かりやすいエラーになり、README に起動手順（`mise run floci:up`）がある。
- `terraform apply` を2回続けて実行した場合: 2回目は差分なし（`No changes`）。
- `terraform destroy` 後に再度 `apply` できる場合: 残骸（ECR、シークレットの削除待ち）で失敗しない（`recovery_window_in_days = 0`、`force_delete = true`）。
- AZ が1つしかない/CIDR が重複する変数を渡した場合: `validation` で拒否される。
- DB の認証情報が `terraform output` や ecspresso の出力にパスワードとして平文で出ない（`sensitive = true`）。

---

### Task 1: mise と Floci の土台

**Files:**
- Create: `mise.toml`, `compose.yaml`, `.gitignore`

**Interfaces:**
- Produces: mise タスク `floci:up`（Floci 起動し疎通待ち）、`floci:down`、`floci:reset`（`down` + データ削除）。環境変数 `AWS_ENDPOINT_URL=http://localhost:4566`、`AWS_ACCESS_KEY_ID=test`、`AWS_SECRET_ACCESS_KEY=test`、`AWS_DEFAULT_REGION=ap-northeast-1` を `[env]` で提供する。

- [ ] **Step 1: `mise.toml`** — `[tools]` に terraform（1.9 以上の現行安定版）、ecspresso（2.4 系）、awscli を固定し、`[env]` と上記3タスクを定義。`floci:up` は `docker compose up -d` の後、`aws sts get-caller-identity` が成功するまで最大60秒リトライ。
- [ ] **Step 2: `compose.yaml`** — サービス `floci`、イメージ `floci/floci:latest`、`4566:4566`、ECS/RDS 等が使うため `/var/run/docker.sock` をマウント、データは `./.floci-data:/app/data`。
- [ ] **Step 3: `.gitignore`** — `.terraform/`、`*.tfstate*`、`.floci-data/`、`ecspresso/*.log`（`.terraform.lock.hcl` は無視しない）。
- [ ] **Step 4: 検証** — `mise install && mise run floci:up && aws ec2 describe-vpcs`
  期待: デフォルト VPC を含む JSON が返る。
- [ ] **Step 5: Commit** — `git add mise.toml compose.yaml .gitignore && git commit -m "mise と Floci の起動環境を追加"`

### Task 2: Terraform の骨組み（envs/local）

**Files:**
- Create: `terraform/envs/local/{versions.tf,provider.tf,variables.tf,main.tf,outputs.tf}`

**Interfaces:**
- Produces: 変数 `name_prefix`（既定 `point-app-local`）、`common_tags`（map）、`azs`（既定 `["ap-northeast-1a","ap-northeast-1c"]`）。provider は ec2、elbv2、ecs、ecr、rds、iam、logs、secretsmanager、sts の endpoint を Floci に向け、`default_tags` に `common_tags` を設定。

- [ ] **Step 1: `versions.tf`** — `required_version`、aws `~> 6.0`、random `~> 3.6`。バックエンドはローカル。
- [ ] **Step 2: `provider.tf`** — Floci ガイドの設定（`skip_credentials_validation`、`skip_metadata_api_check`、`skip_requesting_account_id`、`s3_use_path_style`）+ 上記 endpoint。「実 AWS ではこの `endpoints` ブロックと skip 系を外すだけ」とコメント。
- [ ] **Step 3: `variables.tf`** — 上記3変数。`azs` に `length >= 2` の validation。
- [ ] **Step 4: 検証** — `cd terraform/envs/local && terraform init && terraform validate`
  期待: `Success! The configuration is valid.`
- [ ] **Step 5: Commit** — `.terraform.lock.hcl` を含めてコミット。

### Task 3: network モジュール

**Files:**
- Create: `terraform/modules/network/{main.tf,variables.tf,outputs.tf,tests/network.tftest.hcl}`

**Interfaces:**
- Consumes: Task 2 の provider。
- Produces: 変数 `name_prefix: string`、`vpc_cidr: string`（既定 `10.0.0.0/16`）、`azs: list(string)`、`enable_nat_gateway: bool`（既定 false）。出力 `vpc_id`、`public_subnet_ids`、`private_app_subnet_ids`、`private_db_subnet_ids`（すべて `list(string)`、`azs` と同じ順）。

- [ ] **Step 1: テストを書く** — `network.tftest.hcl`（`command = apply`）の assert: `length(output.public_subnet_ids) == 2`、`length(output.private_app_subnet_ids) == 2`、`length(output.private_db_subnet_ids) == 2`、`output.vpc_id != ""`。`azs` が1つの run は `expect_failures = [var.azs]`。
- [ ] **Step 2: 失敗確認** — `cd terraform/modules/network && terraform init && terraform test` → 期待: FAIL（リソース未定義）。
- [ ] **Step 3: 実装** — `cidrsubnet` で3層×AZ のサブネットを `for_each`/`count` で作成、VPC（DNS 有効）、IGW、public ルートテーブル（0.0.0.0/0→IGW）、private ルートテーブル（NAT は `enable_nat_gateway` のときだけ EIP+NAT+ルート）。各リソースにコメント。
- [ ] **Step 4: 通過確認** — `terraform test` → 期待: PASS。
- [ ] **Step 5: Commit**

### Task 4: ecr モジュール

**Files:**
- Create: `terraform/modules/ecr/{main.tf,variables.tf,outputs.tf,tests/ecr.tftest.hcl}`

**Interfaces:**
- Produces: 変数 `name_prefix`、`repository_name: string`。出力 `repository_url`、`repository_arn`。

- [ ] **Step 1: テスト** — apply 後、`output.repository_url` が `repository_name` を含む。
- [ ] **Step 2: 失敗確認** — `terraform test` → FAIL。
- [ ] **Step 3: 実装** — `aws_ecr_repository`（`image_tag_mutability = "IMMUTABLE"`、`scan_on_push = true`、`force_delete = true` とその理由のコメント）+ 古いイメージを10世代で消す `aws_ecr_lifecycle_policy`。
- [ ] **Step 4: 通過確認** — PASS。
- [ ] **Step 5: Commit**

### Task 5: alb モジュール

**Files:**
- Create: `terraform/modules/alb/{main.tf,variables.tf,outputs.tf,tests/alb.tftest.hcl}`

**Interfaces:**
- Consumes: network の `vpc_id`、`public_subnet_ids`。
- Produces: 変数 `name_prefix`、`vpc_id`、`public_subnet_ids`、`container_port: number`（既定 80）、`health_check_path: string`（既定 `/`）。出力 `alb_arn`、`alb_dns_name`、`alb_security_group_id`、`target_group_arn`。

- [ ] **Step 1: テスト** — `setup` run で network を apply し、assert: `output.target_group_arn != ""`、`output.alb_dns_name != ""`。
- [ ] **Step 2: 失敗確認** — FAIL。
- [ ] **Step 3: 実装** — ALB SG（80 を 0.0.0.0/0 から受信）、`aws_lb`（internet-facing）、`aws_lb_target_group`（`target_type = "ip"` — Fargate は awsvpc のため。理由をコメント）、HTTP:80 リスナー。HTTPS は README で解説のみ。
- [ ] **Step 4: 通過確認** — PASS。
- [ ] **Step 5: Commit**

### Task 6: aurora モジュール（Floci 対応の最初の関門）

**Files:**
- Create: `terraform/modules/aurora/{main.tf,variables.tf,outputs.tf,tests/aurora.tftest.hcl}`

**Interfaces:**
- Consumes: network の `vpc_id`、`private_db_subnet_ids`。
- Produces: 変数 `name_prefix`、`vpc_id`、`db_subnet_ids`、`allowed_security_group_ids: list(string)`、`database_name`（既定 `point_app`）、`master_username`（既定 `pointapp`）。出力 `cluster_endpoint`、`port`、`security_group_id`、`secret_arn`（`sensitive` ではない ARN のみ）。

- [ ] **Step 1: テスト** — apply 後、`output.cluster_endpoint != ""`、`output.port == 5432`、`output.secret_arn != ""`。
- [ ] **Step 2: 失敗確認** — FAIL。
- [ ] **Step 3: 実装** — DB SG（`allowed_security_group_ids` から 5432 のみ）、`aws_db_subnet_group`、`random_password`（`special = false`）、`aws_rds_cluster`（`aurora-postgresql`、`skip_final_snapshot = true`、`storage_encrypted = true`）、`aws_rds_cluster_instance` 1台、`aws_secretsmanager_secret`（`recovery_window_in_days = 0`）と version（JSON キー host/port/username/password/dbname）。
- [ ] **Step 4: 通過確認** — PASS。**もし Floci が Aurora クラスタを作れず失敗する場合は、実装を進めずにエラー内容をユーザーに報告して方針（RDS インスタンスへの切り替え等）を相談する。**
- [ ] **Step 5: Commit**

### Task 7: ecs-cluster モジュール

**Files:**
- Create: `terraform/modules/ecs-cluster/{main.tf,variables.tf,outputs.tf,tests/ecs.tftest.hcl}`

**Interfaces:**
- Consumes: network の `vpc_id`；alb の `alb_security_group_id`。
- Produces: 変数 `name_prefix`、`vpc_id`、`alb_security_group_id`、`container_port`、`secret_arns: list(string)`（実行ロールに読み取りを許可）。出力 `cluster_name`、`cluster_arn`、`task_security_group_id`、`execution_role_arn`、`log_group_name`。

- [ ] **Step 1: テスト** — apply 後 `output.cluster_name` が `name_prefix` で始まり、`output.execution_role_arn != ""`。
- [ ] **Step 2: 失敗確認** — FAIL。
- [ ] **Step 3: 実装** — `aws_ecs_cluster`、Fargate キャパシティプロバイダー、タスク SG（ALB の SG からだけ `container_port` を受信、送信は全許可）、実行ロール（AmazonECSTaskExecutionRolePolicy + `secret_arns` への `secretsmanager:GetSecretValue`）、CloudWatch ロググループ（保持7日）。
- [ ] **Step 4: 通過確認** — PASS。
- [ ] **Step 5: Commit**

### Task 8: envs/local の組み立てと出力

**Files:**
- Modify: `terraform/envs/local/main.tf`、`terraform/envs/local/outputs.tf`

**Interfaces:**
- Consumes: Task 3〜7 の全出力。
- Produces: ecspresso が参照するルート出力 `ecr_repository_url`、`cluster_name`、`target_group_arn`、`private_app_subnet_ids`、`task_security_group_id`、`execution_role_arn`、`log_group_name`、`db_secret_arn`、`alb_dns_name`。

- [ ] **Step 1: `main.tf`** — 5モジュールを呼ぶ。aurora の `allowed_security_group_ids` に ecs-cluster の `task_security_group_id` を渡す一方、ecs-cluster の `secret_arns` に aurora の `secret_arn` を渡す（循環にならないよう、どちらも SG / ARN だけを受け渡す）。
- [ ] **Step 2: 実行** — `terraform apply -auto-approve`。期待: エラーなく完了。
- [ ] **Step 3: 冪等性** — もう一度 `terraform plan` → 期待: `No changes.`
- [ ] **Step 4: 破棄と再作成** — `terraform destroy -auto-approve && terraform apply -auto-approve` → 期待: 両方成功。
- [ ] **Step 5: Commit**

### Task 9: ecspresso でサービスをデプロイ

**Files:**
- Create: `ecspresso/ecspresso.yml`、`ecspresso/ecs-service-def.jsonnet`、`ecspresso/ecs-task-def.jsonnet`
- Modify: `mise.toml`（タスク `image:push`、`ecs:deploy`、`ecs:diff`、`ecs:status`）

**Interfaces:**
- Consumes: Task 8 のルート出力（`tfstate` プラグインの `{{ tfstate "output.xxx" }}` 形式。state は `../terraform/envs/local/terraform.tfstate`）。
- Produces: ECS サービス `point-app-local`（Fargate、desired 1、プライベートサブネット、`assignPublicIp: DISABLED`、ALB のターゲットグループに接続）。`image:push` は nginx をプルして ECR にタグ付け・push。

- [ ] **Step 1: 失敗の確認** — `ecspresso --config ecspresso/ecspresso.yml verify` → 期待: 設定不足でエラー。
- [ ] **Step 2: 設定** — `ecspresso.yml`（region、cluster、service、`plugins: [{name: tfstate, config: {path: ...}}]`）。タスク定義は nginx、CPU 256/メモリ 512、awslogs で `log_group_name`、`secrets` に `db_secret_arn`（DB_HOST 等。nginx は使わないが既存 taskdef に倣う学習用であることをコメント）。
- [ ] **Step 3: push とデプロイ** — `mise run image:push && mise run ecs:deploy`。期待: サービスが `ACTIVE` で `running count 1`。
- [ ] **Step 4: 疎通確認** — `curl -i http://$(terraform -chdir=terraform/envs/local output -raw alb_dns_name)`（Floci が ALB に割り当てる到達可能なアドレスを使う。名前解決できない場合は README に別のアクセス方法を記載）。期待: `HTTP/1.1 200` と nginx のページ。
- [ ] **Step 5: 差分管理の確認** — `ecspresso diff` → 期待: 差分なし。タスク定義の CPU を変えて `diff` に出ることも確認し戻す。
- [ ] **Step 6: Commit**

### Task 10: README とドキュメント

**Files:**
- Modify: `README.md`
- Create: `terraform/README.md`、`ecspresso/README.md`

- [ ] **Step 1: `README.md`** — 目的、全体構成図（テキスト）、前提（Docker、mise）、クイックスタート（`mise install` → `floci:up` → `terraform apply` → `image:push` → `ecs:deploy` → `curl`）、後片付け、既存 `CloudFormation/` `Codepipeline/` との関係、実 AWS との違い（NAT、HTTPS、S3 バックエンド、Floci の制約）。
- [ ] **Step 2: `terraform/README.md`** — モジュールごとの責務と入出力、設計上のベストプラクティス（モジュール分割、SG の最小権限、3層サブネット、タグ、バージョン固定）の解説。
- [ ] **Step 3: `ecspresso/README.md`** — Terraform と ecspresso の役割分担、`tfstate` プラグインの仕組み、`diff` / `deploy` / `status` の使い方。
- [ ] **Step 4: 検証** — README の手順を `mise run floci:reset` した状態から上から順に実行し、最後に nginx が 200 を返すこと。
- [ ] **Step 5: Commit**
