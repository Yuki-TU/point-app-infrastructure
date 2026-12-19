variable "name_prefix" {
  description = "リソース名の接頭辞（タグ用）"
  type        = string
}

variable "repository_name" {
  description = "ECR リポジトリ名（例: point-app/nginx）。スラッシュで階層化できる"
  type        = string
}
