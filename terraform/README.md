# terraform

Floci 上に Route53 + ACM + ALB + ECS(Fargate) + Aurora + ECR をネットワークごと作る Terraform です。
全体像と実行手順は [ルートの README](../README.md) を見てください。ここでは **構成の読み方と、設計の理由** を説明します。

## ディレクトリ構成

```
terraform/
├── modules/                 # 再利用できる部品（リソースの集まり）
│   ├── network/             # VPC・3 層サブネット・IGW・（任意で）NAT
│   ├── ecr/                 # コンテナイメージの置き場
│   ├── dns/                 # ホストゾーン・ACM 証明書・DNS 検証
│   ├── alb/                 # ALB・ターゲットグループ・リスナー(443/80)・エイリアスレコード・ALB 用 SG
│   ├── ecs-cluster/         # ECS クラスタ・実行ロール・ロググループ・タスク用 SG
│   └── aurora/              # Aurora PostgreSQL・DB 用 SG・接続情報の Secret
└── envs/
    └── local/               # 「環境」。モジュールを組み立てて、Floci に接続する
        ├── versions.tf      #   Terraform/プロバイダーのバージョン固定、state の置き場
        ├── provider.tf      #   AWS プロバイダー（ここだけが Floci 向け設定）
        ├── variables.tf     #   環境ごとに変える値
        ├── main.tf          #   モジュールの組み立て（全体の設計図）
        └── outputs.tf       #   ecspresso が読む出力
```

各モジュールは `main.tf`（リソース）、`variables.tf`（入力）、`outputs.tf`（出力）、`tests/`（テスト）の 4 点セットです。
**読む順番のおすすめ**: `envs/local/main.tf` → `modules/network` → `dns` → `alb` → `ecs-cluster` → `aurora` → `ecr`。

## 取り入れているベストプラクティス

| 項目 | どうしているか | なぜ |
|---|---|---|
| モジュール分割 + 環境ディレクトリ | `modules/` に部品、`envs/` で組み立て | 部品を再利用でき、`envs/prod` を足せば本番にも流用できる |
| バージョン固定 | `required_version`、プロバイダー `~> 6.0`、`.terraform.lock.hcl` をコミット | 誰が実行しても同じ結果になる |
| 3 層サブネット × 2 AZ | public(ALB) / private-app(ECS) / private-db(Aurora) | 外から直接届く範囲を最小にし、AZ 障害に耐える |
| DB は外向き通信もしない | private-db のルートテーブルにインターネット向けルートなし | DB が外に出る必要はない。最も閉じた層 |
| セキュリティグループは「SG → SG」で最小権限 | ALB→タスク→DB の順に、直前の SG からのみ許可 | IP が変わってもタスクが増えても設定不要 |
| 秘密情報をコードに書かない | `random_password` で生成し Secrets Manager へ。ECS はタスク定義の `secrets` で受け取る | パスワードがコードやタスク定義（Git）に残らない（※下の「tfstate は機密」を参照） |
| 実行ロールは最小権限 | AWS 管理ポリシー + 指定した Secret の読み取りだけ | 侵害時の被害を限定する |
| 共通タグ | `provider` の `default_tags` に一元管理 | コスト配分や棚卸しがしやすい |
| 入力の検証 | `variables.tf` に `validation`（AZ は 2 つ以上、CIDR の形式、`domain_name` は `zone_name` のサブドメイン） | 間違いを `plan` の段階で止める |
| ECR のタグ不変 | `image_tag_mutability = "IMMUTABLE"` | 「同じタグなのに中身が違う」事故を防ぐ |
| テスト | 各モジュールに `terraform test`（Floci に実際に作って確認） | モジュール単体で動作を保証できる |
- **サブネットは `for_each` + 固定の CIDR 番号**: `azs` は `{ "AZ 名" = 番号 }` で指定する。並び順で作ると、AZ の
  並べ替えや追加で既存サブネットが作り直されるため。番号（0〜7）は一度決めたら変えず、AZ を足すときは未使用の番号を使う。

## tfstate は機密情報として扱う

`random_password` で生成した DB パスワードと、Secrets Manager に保存する JSON は、**`terraform.tfstate` に平文で入ります**
（Terraform の仕様）。ecspresso の `tfstate` プラグインもこのファイルを読みます。コンテナの中では `DB_PASSWORD` という環境変数にもなります。

- このリポジトリでは `*.tfstate*` を `.gitignore` で除外している。**コミットしない・他人に渡さない**。
- チームで使うときは、暗号化した S3 バックエンド（+ ロック）に置き、アクセス権限を絞る。
- 本番では、パスワードを Terraform に持たせず、RDS/Aurora の `manage_master_user_password = true`（Secrets Manager による自動管理）を検討する。

## ECS のサービスを Terraform で作らない理由

タスク定義とサービスは [`ecspresso/`](../ecspresso/README.md) で管理します。イメージのタグを変えるたびに変わる部分を Terraform に
置くと、アプリのデプロイのたびに `terraform apply` が必要になり、インフラの変更とアプリの変更が混ざってしまいます。
**変更が遅い土台は Terraform、変更が速いアプリは ecspresso** と分けるのが、ECS では定番の分け方です。

## 実 AWS に持っていくときの変更点

1. `provider.tf` の `endpoints { ... }`、`skip_*`、固定の `access_key/secret_key` を削除する（認証は通常の AWS 認証に）。
   **ルートの `mise.toml` の `[env]`（`AWS_ENDPOINT_URL` とダミー認証）も外す。** Terraform の provider はこの環境変数も読むので、
   残っていると `endpoints` を消しても Floci に接続し続ける。タスク定義の `awslogs-region` などの固定値も実環境に合わせる。
2. `modules/aurora` と `modules/ecs-cluster` の `lifecycle { ignore_changes ... }`（Floci 用の回避策）を削除する。
   これらは再利用するモジュールの中にあるため、`local` と `prod` でモジュールをそのまま共有はできない（削除してから共有する）。
3. state をローカルではなく S3 バックエンド（+ ロック）に置く。
4. 次の「学習用の割り切り」を本番向けに戻す:
   - `modules/ecr`: `force_delete = true` → `false`
   - `modules/aurora`: `skip_final_snapshot = true` → `false`、`recovery_window_in_days = 0` → 既定（30 日）、インスタンスを複数 AZ に 2 台以上
   - `zone_name` / `domain_name`: 自分のドメインにする（`example.com` のままだと証明書の検証が終わらない）。
     ゾーンが既にある場合は、`modules/dns` で作らずに `data "aws_route53_zone"` で参照する
   - **新しくゾーンを作る場合は、NS の設定が先**: `terraform apply -target=module.dns.aws_route53_zone.this` でゾーンだけ作り、
     そのネームサーバー（`aws route53 get-hosted-zone` で確認。apply 完了後は出力 `name_servers`）をドメインの登録先に設定してから
     残りを apply する。設定しないと ACM が検証レコードを読めず、`aws_acm_certificate_validation` がタイムアウトするまで待ち続ける
   - `modules/network`: `enable_nat_gateway = true`（または VPC エンドポイント）。private-app の ECS が ECR からイメージを取るために必要
5. `envs/prod/` を作り、`envs/local/` を元に値だけ変える。

## テストの実行

```bash
mise run floci:up
cd terraform/modules/network && terraform init && terraform test
```

テストは Floci に本当にリソースを作り、終わると自動で破棄します。`aurora` は PostgreSQL のコンテナを起動するため少し時間がかかります。
