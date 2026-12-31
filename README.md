# point-app-infrastructure

インフラ構築で利用した IaC などを管理するリポジトリです。

| ディレクトリ | 内容 |
|---|---|
| [`terraform/`](terraform/README.md) | **学習用**: Terraform で ALB + ECS(Fargate) + Aurora + ECR をネットワークごと構築（Floci 上で動く） |
| [`ecspresso/`](ecspresso/README.md) | **学習用**: ECS のサービス/タスク定義を ecspresso で管理 |
| [`docs/superpowers/`](docs/superpowers) | この構成の設計書と実装計画 |

---

## このリポジトリの学習用環境でできること

**AWS には一切デプロイしません。** [Floci](https://github.com/floci-io/floci)（ローカルで動く AWS エミュレータ）の上に、
本番と同じ形の構成を作って、Terraform と ecspresso の使い方を学ぶための環境です。費用ゼロで、何度でも壊して作り直せます。

```
        インターネット（ここではあなたの PC: curl / ブラウザ）
                 │  http://<ALB の DNS 名>:8080
                 ▼
 ┌────────────────────────── VPC 10.0.0.0/16（2 AZ）──────────────────────────┐
 │  パブリックサブネット   ┌──────────────────────┐                           │
 │                         │ ALB（リスナー :80）   │  ← SG: 全世界から 80 のみ  │
 │                         └──────────┬───────────┘                           │
 │  プライベートサブネット             ▼ ターゲットグループ(ip)                 │
 │  (app)                  ┌──────────────────────┐                           │
 │                         │ ECS Fargate タスク    │  ← SG: ALB の SG からのみ  │
 │                         │ （nginx）             │                           │
 │                         └──────────┬───────────┘                           │
 │  プライベートサブネット             ▼ 5432                                   │
 │  (db)                   ┌──────────────────────┐                           │
 │                         │ Aurora PostgreSQL     │  ← SG: タスクの SG からのみ │
 │                         └──────────────────────┘                           │
 └─────────────────────────────────────────────────────────────────────────────┘
   ECR: コンテナイメージの置き場（ECS がここから pull する）
```

役割分担は次のとおりです。

- **Terraform**: 変更が少ない「土台」（ネットワーク、ALB、クラスタ、ECR、Aurora、IAM、セキュリティグループ）
- **ecspresso**: 変更が多い「アプリのデプロイ」（タスク定義とサービス）。Terraform の出力は `tfstate` プラグインで自動参照

## 前提

- Docker（Docker Desktop など）が起動していること
- [mise](https://mise.jdx.dev/)（terraform / ecspresso / awscli のバージョンを固定して入れてくれます）

## クイックスタート

リポジトリのルートで実行します。

```bash
# 1. ツールを入れる（terraform, ecspresso, awscli。バージョンは mise.toml で固定）
mise install

# 2. Floci を起動する（AWS の代わり。http://localhost:4566）
mise run floci:up

# 3. Terraform で土台を作る（VPC・ALB・ECS クラスタ・ECR・Aurora ... 約 40 リソース、1 分ほど）
terraform -chdir=terraform/envs/local init
terraform -chdir=terraform/envs/local apply

# 4. nginx イメージを ECR に push する
mise run image:push

# 5. ecspresso で ECS サービスをデプロイする
mise run ecs:deploy

# 6. ALB 経由でアクセスする（nginx の画面が返れば成功）
curl -i "http://$(terraform -chdir=terraform/envs/local output -raw alb_dns_name):8080/"
```

> ALB のポートについて: ALB のリスナーは 80 番ですが、Floci の中で待ち受けているため、`compose.yaml` で
> ホストの 8080 番に公開しています。DNS 名（`*.localhost.floci.io`）は自動的に 127.0.0.1 に解決されます。

### 試してみること

```bash
mise run ecs:status          # サービスの状態
mise run ecs:diff            # 定義ファイルと実際の ECS の差分（cpu を書き換えてみると差分が出る）
IMAGE_TAG=1.26-alpine mise run image:push && IMAGE_TAG=1.26-alpine mise run ecs:deploy   # 別バージョンにデプロイ
terraform -chdir=terraform/envs/local plan        # 「No changes」になるはず（冪等性）
```

各モジュールのテスト（Floci に作って確認し、自動で破棄します）:

```bash
cd terraform/modules/network && terraform init && terraform test
```

### 後片付け

```bash
mise run floci:reset   # ecspresso でサービス削除 → terraform destroy → Floci 停止 → state 削除。真っさらに戻ります
```

## 注意: Floci と実 AWS の違い

学習中にハマりやすい点です。

| 項目 | Floci での挙動 | 対応 |
|---|---|---|
| 後片付けの順序 | ECS サービスは ecspresso が作るので Terraform の管理外。残したまま `terraform destroy` すると終わらない | `floci:reset` が先に `ecs:delete` を実行する。手動なら `mise run ecs:delete` → destroy の順 |
| 状態の保存 | **メモリのみ**。Floci を再起動/再作成すると作ったリソースは全部消える | Floci を止めたら `mise run floci:reset` で terraform の state も消してからやり直す |
| ECR / Aurora | Floci の外に**別の Docker コンテナ**（ECR レジストリ、PostgreSQL）を起動し、Floci を止めても残る | `floci:reset` は先に `terraform destroy` してから止める。手で止めるなら先に destroy |
| ALB への到達 | リスナーのポートをホストに公開する必要がある | `compose.yaml` の `8080:80` |
| Aurora のポート | 5432 ではなく Floci が割り当てるプロキシポート（例: 7001）を返す | 接続先は Secrets Manager の Secret（`db_secret_arn`）の `host` / `port`。タスクでは環境変数 `DB_HOST` / `DB_PORT` |
| Terraform の差分 | Floci が一部の属性を読み返さず、毎回差分が出る | 該当 3 箇所に `ignore_changes`（理由コメント付き）。**実 AWS では外すこと** |

以前あった CloudFormation / CodePipeline 用のファイルは、この Terraform + ecspresso 構成に置き換えたため削除しました
（過去の内容は Git の履歴から参照できます）。

実 AWS に持っていくときの主な変更点は [`terraform/README.md`](terraform/README.md) にまとめています。

> **tfstate は機密情報です。** DB パスワードが平文で入るため、`terraform.tfstate` は Git にコミットせず（`.gitignore` 済み）、他人に渡さないでください。詳しくは [`terraform/README.md`](terraform/README.md)。

## 構成図

`terraform/` を変更する PR を出すと、GitHub Actions（[`.github/workflows/diagram.yml`](.github/workflows/diagram.yml)）が
Terraform のコードから構成図を作ります。実行結果の画面の成果物 `architecture` からダウンロードしてください。

## 設計ドキュメント

- 設計書: [`docs/superpowers/specs/2026-12-19-terraform-floci-design.md`](docs/superpowers/specs/2026-12-19-terraform-floci-design.md)
- 実装計画: [`docs/superpowers/plans/2026-12-19-terraform-floci.md`](docs/superpowers/plans/2026-12-19-terraform-floci.md)
