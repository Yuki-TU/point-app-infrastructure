# Terraform + Floci + ecspresso 学習用インフラ 設計書

日付: 2026-12-19 / ステータス: 承認済みの方針（案B）に基づく

## 目的と背景（Why）
pointapp のインフラを題材に、「ALB + ECS Fargate + Aurora + ECR」という典型的な構成を、
**AWS に一切デプロイせず**、ローカルの AWS エミュレータ [Floci](https://github.com/floci-io/floci)
上で Terraform と ecspresso を使って構築・運用する流れを学ぶ。費用ゼロで何度でも壊して試せることが価値。

## ゴール
- Terraform で VPC（パブリック/プライベートサブネット、2AZ）、ALB、ECS クラスタ、ECR、Aurora を作る。
- ECS のサービス/タスク定義は ecspresso で管理し、Terraform の出力は ecspresso の `tfstate` プラグインで参照する。
- ツールは mise で固定する（terraform、ecspresso、awscli）。
- コード内コメントと README.md で「なぜそうするか」を説明する。
- ECS で動かすコンテナは当面 nginx（ALB 経由で応答が返ること）。

## 非ゴール
- 実 AWS へのデプロイ、`prod` 環境の実体、CI/CD（CodePipeline）化。
- pointapp 本体アプリの実行、Aurora への実接続（nginx は DB を使わない）。
- 既存の `CloudFormation/` と `Codepipeline/` の維持（実装中にユーザーの許可を得て削除。履歴は Git に残る）。

## アンチゴール
- Floci 専用のハックで書いたコードが、実 AWS では意味を変えてしまうこと。差分は provider の endpoint 設定と変数だけに閉じ込める。
- 学習者に中身が見えないブラックボックス化（コミュニティモジュールは使わない）。

## 制約
- Floci は `http://localhost:4566`、ダミー認証（`test`/`test`）、リージョンは既存に合わせ `ap-northeast-1`。
- Terraform の `hashicorp/aws` プロバイダーは `~> 6.0`、`required_version` を固定し `.terraform.lock.hcl` をコミットする。
- ECS/RDS は Floci 上で実 Docker コンテナとして動くため、Docker が必要。

## アプローチ（検討した案）
- A: フラット構成 — 単純だがモジュール化・環境分離を学べない。不採用。
- **B: 自作モジュール + `envs/` ディレクトリ（採用）** — 実務で一般的。生のリソースで書きコメントで解説できる。
- C: `terraform-aws-modules` — ブラックボックス化し、Floci 未対応 API を呼ぶ恐れ。不採用。

## 構成
```
mise.toml                 # ツール固定 + タスク（floci:up など）
compose.yaml              # Floci 起動
terraform/
  modules/{network,ecr,alb,ecs-cluster,aurora}/   # 各 main.tf variables.tf outputs.tf tests/*.tftest.hcl
  envs/local/             # provider（Floci endpoint）+ モジュール組み立て + outputs
ecspresso/                # ecspresso.yml, ecs-service-def.jsonnet, ecs-task-def.jsonnet
README.md                 # 全体の使い方と解説
```
依存の向き: network → (alb, ecs-cluster, aurora) 。セキュリティグループは「使う側」のモジュールが持つ
（alb: インターネット→ALB、ecs-cluster: ALB→タスク、aurora: タスク→DB の最小権限）。

### ネットワーク（network モジュール）
- VPC `10.0.0.0/16`、2AZ。サブネットは3層: public（ALB）、private-app（Fargate）、private-db（Aurora）。
- IGW はパブリックのみ。NAT Gateway は変数 `enable_nat_gateway`（既定 false。Floci での動作確認後に決める。
  false でもプライベートの ECS は ECR 取得のためエミュレータ側で完結する想定。実 AWS なら true か VPC エンドポイントが必要、とコメントで説明）。

### 役割分担: Terraform と ecspresso
- Terraform: ネットワーク、SG、ALB/TG/リスナー、ECS クラスタ、実行ロール、ロググループ、ECR、Aurora、DB 認証情報の Secret。
- ecspresso: タスク定義とサービス（`deploy` / `diff` / `status`）。ターゲットグループ ARN、サブネット、SG などは `tfstate` プラグインで参照。
- Terraform の state はローカルバックエンド（学習の単純さ優先。S3 バックエンドは README で紹介のみ）。

### Aurora
- `aws_rds_cluster`（engine `aurora-postgresql`）+ インスタンス1台。Floci が Aurora PostgreSQL クラスタに対応していることを確認済み。
  動作しなければ最初のタスク（Task 6）で判明するようにしてあり、その場合はユーザーに相談する。
- マスターパスワードは `random_password` で生成し Secrets Manager に保存（キーは既存 `taskdef.json` と同じ host/port/username/password）。

## ビルダーに任せる部分
CIDR の細かい割り当て、リソース名の接頭辞（`point-app-local`）、タグ設計、コメントの文章。
## 私の判断（確認してください）
- Aurora は PostgreSQL（既存は MySQL。Floci の Aurora 対応が確認できたのが PostgreSQL のため）。
- NAT Gateway は既定オフ。
- 検証は `terraform test`（Floci に対して apply する tftest）で行う。
