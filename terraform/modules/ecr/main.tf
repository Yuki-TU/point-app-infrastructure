# コンテナイメージの置き場（ECR）。ECS はここからイメージを pull して起動する。
resource "aws_ecr_repository" "this" {
  name = var.repository_name

  # IMMUTABLE: 同じタグ（例: v1）を上書き push できなくする。
  # 「v1 のはずが中身が変わっていた」事故を防ぐ。デプロイのたびに新しいタグを使うのが前提。
  image_tag_mutability = "IMMUTABLE"

  # push のたびに脆弱性スキャンを走らせる。
  image_scanning_configuration {
    scan_on_push = true
  }

  # イメージが残っていても terraform destroy で消せるようにする（学習用：作り直しを繰り返すため）。
  # 本番では false にして、うっかり削除を防ぐのが普通。
  force_delete = true

  tags = { Name = "${var.name_prefix}-${var.repository_name}" }
}

# 古いイメージを自動削除してストレージ料金を抑える（直近 10 個だけ残す）。
resource "aws_ecr_lifecycle_policy" "this" {
  repository = aws_ecr_repository.this.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "keep last 10 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}
