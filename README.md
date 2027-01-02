# point-app-infrastructure

インフラ構築で利用した IaC などを管理するリポジトリです。

| ディレクトリ | 内容 |
|---|---|
| [`terraform/`](terraform/README.md) | **学習用**: Terraform で Route53 + ACM + ALB(HTTPS) + ECS(Fargate) + Aurora + ECR をネットワークごと構築（Floci 上で動く） |
| [`ecspresso/`](ecspresso/README.md) | **学習用**: ECS のサービス/タスク定義を ecspresso で管理 |
| [`docs/superpowers/`](docs/superpowers) | この構成の設計書と実装計画 |

---

## このリポジトリの学習用環境でできること

**AWS には一切デプロイしません。** [Floci](https://github.com/floci-io/floci)（ローカルで動く AWS エミュレータ）の上に、
本番と同じ形の構成を作って、Terraform と ecspresso の使い方を学ぶための環境です。費用ゼロで、何度でも壊して作り直せます。

```
        インターネット（ここではあなたの PC: curl / ブラウザ）
                 │  https://app.example.com  （Route53 が ALB に向ける。http:// は HTTPS へ転送）
                 ▼
 ┌────────────────────────── VPC 10.0.0.0/16（2 AZ）──────────────────────────┐
 │  パブリックサブネット   ┌──────────────────────┐                           │
 │                         │ ALB（:443 / :80）     │  ← SG: 全世界から 80・443  │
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
   ACM: ALB の 443 に付ける app.example.com の証明書
```

役割分担は次のとおりです。

- **Terraform**: 変更が少ない「土台」（ネットワーク、ドメイン、証明書、ALB、クラスタ、ECR、Aurora、IAM、セキュリティグループ）
- **ecspresso**: 変更が多い「アプリのデプロイ」（タスク定義とサービス）。Terraform の出力は `tfstate` プラグインで自動参照

## 前提

- Docker（Docker Desktop など）が起動していること
- ホストの 443・8080・4566 番（TCP）と 15353 番（UDP）が空いていること（次の 2 つで何も表示されなければ空いています）
  - `lsof -nP -iTCP:443 -sTCP:LISTEN`
  - `lsof -nP -iUDP:15353`
- [mise](https://mise.jdx.dev/)（terraform / ecspresso / awscli のバージョンを固定して入れてくれます）

## クイックスタート

リポジトリのルートで実行します。

```bash
# 1. ツールを入れる（terraform, ecspresso, awscli。バージョンは mise.toml で固定）
mise install

# 2. Floci を起動する（AWS の代わり。http://localhost:4566）
mise run floci:up

# 3. Terraform で土台を作る（VPC・ドメイン・証明書・ALB・ECS クラスタ・ECR・Aurora ... 約 50 リソース、1 分ほど）
terraform -chdir=terraform/envs/local init
terraform -chdir=terraform/envs/local apply

# 4. nginx イメージを ECR に push する
mise run image:push

# 5. ecspresso で ECS サービスをデプロイする
mise run ecs:deploy

# 6. DNS と HTTPS を確認する（nginx の画面が返り、HTTP が 301 になれば成功）
mise run https:check
```

### HTTPS の確認で何をしているか

`https:check` は、次のことを順に確認します（以下は主なコマンド）。

```bash
# Floci の認証局（ルート CA）の証明書を取る。公開情報だけで、秘密鍵は含まれない
curl -sSf http://localhost:4566/_floci/ca.pem -o floci-root-ca.pem
# Route53 のレコードが引けることを確認する（Floci の DNS に直接聞く）
dig @127.0.0.1 -p 15353 app.example.com A
# 認証局と接続先を指定して HTTPS でアクセスする
curl -i --cacert floci-root-ca.pem --resolve app.example.com:443:127.0.0.1 https://app.example.com/
# HTTP は 301 で HTTPS へ転送されることを確認する（ホストの 8080 が ALB の 80）
curl -i --resolve app.example.com:8080:127.0.0.1 http://app.example.com:8080/
```

| 指定 | 意味 |
|---|---|
| `--cacert` | このコマンドに限り、Floci の認証局を信頼する。公開サイトでは、認証局が OS に登録済みなので不要 |
| `--resolve` | DNS に聞かず、指定した IP に接続する。**このため Route53 のレコードは `dig` で別に確認する** |

`-k`（証明書の確認を省略）は使いません。証明書が間違っていても成功してしまうためです。

- `dig` が返すのは Floci コンテナの IP で、`127.0.0.1` ではありません。
- ブラウザでは開けるようにしていません（`/etc/hosts` の変更と認証局の信頼登録が必要になるため）。

**仕組み**: サーバー証明書には「このドメイン名の公開鍵はこれ」と書かれていて、認証局が署名しています。curl は、信頼する認証局の署名か、
名前がアクセス先と同じか、期限内かを確かめます。ACM の DNS 検証は、指定されたレコードを置けることで「ドメインの管理者だ」と示す手続きです。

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

> **以前の環境が残っている場合**: Floci のイメージや設定が変わるとリソースは消えて、tfstate だけが残ります。
> この変更を取り込む前に `mise run floci:reset` を実行してください。取り込んだ後に気付いた場合は、`floci:reset` のあとに
> `docker ps -a` で古い `floci-aws-*` コンテナ（ECR のレジストリや PostgreSQL）が残っていないか確認してください。
> `apply` が `RepositoryAlreadyExistsException` で止まる場合は、`aws ecr delete-repository --repository-name point-app/nginx --force` を
> 実行してから、もう一度 `apply` します（残ったレジストリに古いリポジトリがあるためです）。

## 注意: Floci と実 AWS の違い

学習中にハマりやすい点です。

| 項目 | Floci での挙動 | 対応 |
|---|---|---|
| 後片付けの順序 | ECS サービスは ecspresso が作るので Terraform の管理外。残したまま `terraform destroy` すると終わらない | `floci:reset` が先に `ecs:delete` を実行する。手動なら `mise run ecs:delete` → destroy の順 |
| 状態の保存 | **メモリのみ**。Floci を再起動/再作成すると作ったリソースは全部消える | Floci を止めたら `mise run floci:reset` で terraform の state も消してからやり直す |
| ECR / Aurora | Floci の外に**別の Docker コンテナ**（ECR レジストリ、PostgreSQL）を起動し、Floci を止めても残る | `floci:reset` は先に `terraform destroy` してから止める。手で止めるなら先に destroy |
| ALB への到達 | リスナーのポートをホストに公開する必要がある | `compose.yaml` の `127.0.0.1:443:443` と `8080:80` |
| ドメイン | 所有していない `example.com` でもゾーンと証明書を作れる | 実 AWS では自分のドメインが必要 |
| 証明書の検証 | 検証レコードを**確認せずに**発行する | レコードが間違っていても成功するので、実 AWS で通る保証にはならない |
| 認証局 | Floci 独自の認証局が署名する。Floci を作り直すと認証局も変わる | `--cacert` で指定する（`https:check` は毎回取り直す） |
| TLS の設定 | 有効にしないと HTTPS にならず、有効にすると Floci 自身が 443 を使う | `FLOCI_TLS_ENABLED: "true"` と `FLOCI_TLS_HTTPS_PORT: "0"` |
| DNS | Floci の組み込み DNS が Route53 のレコードに答える | ホストの `127.0.0.1:15353`（5353 は macOS が使う） |
| バージョン | HTTPS の終端と Route53 の DNS 応答は新しい版だけの機能 | `floci/floci:2.8.0` に固定 |
| Aurora のポート | 5432 ではなく Floci が割り当てるプロキシポート（例: 7001）を返す | 接続先は Secrets Manager の Secret（`db_secret_arn`）の `host` / `port`。タスクでは環境変数 `DB_HOST` / `DB_PORT` |
| Terraform の差分 | Floci が一部の属性を読み返さず、毎回差分が出る | 該当 3 箇所に `ignore_changes`（理由コメント付き）。**実 AWS では外すこと** |

以前あった CloudFormation / CodePipeline 用のファイルは、この Terraform + ecspresso 構成に置き換えたため削除しました
（過去の内容は Git の履歴から参照できます）。

実 AWS に持っていくときの主な変更点は [`terraform/README.md`](terraform/README.md) にまとめています。

> **tfstate は機密情報です。** DB パスワードが平文で入るため、`terraform.tfstate` は Git にコミットせず（`.gitignore` 済み）、他人に渡さないでください。詳しくは [`terraform/README.md`](terraform/README.md)。

## 設計ドキュメント

- 設計書: [`docs/superpowers/specs/2026-12-19-terraform-floci-design.md`](docs/superpowers/specs/2026-12-19-terraform-floci-design.md)
- 実装計画: [`docs/superpowers/plans/2026-12-19-terraform-floci.md`](docs/superpowers/plans/2026-12-19-terraform-floci.md)
- HTTPS 対応の設計書: [`docs/superpowers/specs/2027-01-02-route53-https-design.md`](docs/superpowers/specs/2027-01-02-route53-https-design.md)
- HTTPS 対応の実装計画: [`docs/superpowers/plans/2027-01-02-route53-https.md`](docs/superpowers/plans/2027-01-02-route53-https.md)
