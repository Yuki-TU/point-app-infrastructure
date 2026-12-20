# ecspresso

ECS の **サービス** と **タスク定義** を、コード（Jsonnet）で管理・デプロイするツール [ecspresso](https://github.com/kayac/ecspresso) の設定です。

## ファイル

| ファイル | 役割 |
|---|---|
| `ecspresso.yml` | 設定本体。リージョン、クラスタ、サービス名、定義ファイルの場所、プラグイン |
| `ecs-service-def.jsonnet` | サービス定義: 台数、配置先サブネット、ALB との接続、デプロイ設定 |
| `ecs-task-def.jsonnet` | タスク定義: イメージ、CPU/メモリ、ポート、ログ、Secrets Manager の値 |

## Terraform との連携（tfstate プラグイン）

ターゲットグループの ARN、サブネット ID、セキュリティグループ ID などは Terraform が作ります。
これらを手で写すとずれるので、ecspresso は Terraform の state ファイル（`terraform/envs/local/terraform.tfstate`）から
**出力値を直接読み取ります**。

```jsonnet
local tfstate = std.native('tfstate');
...
targetGroupArn: tfstate('output.target_group_arn'),
```

読めるのは `terraform/envs/local/outputs.tf` に書かれた出力です。**出力名を変えたら、ここも直す**必要があります。
つまり `terraform apply` を先に実行しておかないと、ecspresso は値を読めません。

> ecspresso v3 では `ecspresso.yml` の最上部の項目（`cluster` など）でも `tfstate` が使えるため、クラスタ名も
> Terraform の出力 `cluster_name` から読んでいます。値がテンプレートで始まるときは、YAML として正しくなるよう
> 全体をクォートします（`cluster: '{{ tfstate `output.cluster_name` }}'`）。v2 ではこの書き方ができず、クラスタ名を固定していました。

## よく使うコマンド

ルートで `mise run` を使います（内部では `ecspresso --config ecspresso/ecspresso.yml ...` を実行）。

| コマンド | 何をするか |
|---|---|
| `mise run ecs:diff` | 定義ファイルと、実際の ECS の差分を表示する（デプロイ前の確認用） |
| `mise run ecs:deploy` | タスク定義を登録し、サービスを作成/更新して、安定するまで待つ |
| `mise run ecs:delete` | サービスを削除する。`terraform destroy` の**前**に必ず実行する（Terraform の管理外のため） |
| `mise run ecs:status` | サービスの状態とイベントを表示する |

## デプロイの流れ（ふだんの更新）

1. 新しいイメージにタグを付けて ECR に push する: `IMAGE_TAG=1.26-alpine mise run image:push`
   （ECR は同じタグの上書きを禁止しているので、版を変えるときはタグも変える）
2. `IMAGE_TAG=1.26-alpine mise run ecs:diff` で差分（イメージのタグ）を確認する
3. `IMAGE_TAG=1.26-alpine mise run ecs:deploy` でデプロイする。ローリング更新され、失敗したら自動で前の版に戻る（サーキットブレーカー）

## つまずきやすい点

- **`tfstate` が読めない**: `terraform apply` が済んでいるか確認する。Floci を再起動した後は `mise run floci:reset` からやり直す。
- **`ecspresso verify` が失敗する**: Floci の ECR は HTTP のため、イメージの存在確認（HTTPS）に失敗する。`deploy` には影響しない。
- **`diff` に毎回差分が出る**: 未指定の項目が、実際の ECS に入る値と食い違うと出る。Floci/実 AWS が補う値（`hostPort`、
  `platformVersion`、`propagateTags`）は定義ファイルに明示して揃えている。
- **設定ファイルのコメントにも `{{ ... }}` は書けない**: `ecspresso.yml` はテンプレートとして丸ごと評価されるため、コメント内でも展開される。
