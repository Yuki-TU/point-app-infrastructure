# Terraform 本体とプロバイダーのバージョンを固定するファイル。
# 固定する理由: 「昨日は動いたのに今日は動かない」を防ぎ、誰が実行しても同じ結果にするため。
terraform {
  # mise.toml の terraform と同じ系列。これより古い terraform では実行できない。
  required_version = ">= 1.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0" # 6.x の範囲で更新を許可（7.0 には勝手に上がらない）
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6" # DB パスワード生成に使う
    }
  }

  # state（Terraform が「何を作ったか」を覚えておくファイル）はローカルに置く。
  # 学習用なのでこれで十分。チーム運用では S3 バックエンド + ロックを使う（README 参照）。
  # ecspresso の tfstate プラグインもこのファイルを読む。
  backend "local" {
    path = "terraform.tfstate"
  }
}
