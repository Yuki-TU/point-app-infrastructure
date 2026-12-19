variable "name_prefix" {
  description = "全リソース名の先頭に付ける接頭辞。環境ごとに変える（例: point-app-local）"
  type        = string
  default     = "point-app-local"
}

variable "common_tags" {
  description = "全リソースに付ける共通タグ。コスト管理や棚卸しのために一元管理する"
  type        = map(string)
  default = {
    Project   = "point-app"
    Env       = "local"
    ManagedBy = "terraform"
  }
}

variable "azs" {
  description = "使うアベイラビリティゾーン。可用性のため 2 つ以上必要"
  type        = list(string)
  default     = ["ap-northeast-1a", "ap-northeast-1c"]

  validation {
    condition     = length(var.azs) >= 2
    error_message = "azs は 2 つ以上指定してください（1AZ だと障害時にサービスが止まります）。"
  }
}
