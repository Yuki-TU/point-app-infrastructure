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
  description = "使う AZ と、そのサブネットの CIDR 番号（0〜7）。可用性のため 2 つ以上必要。番号は一度決めたら変えない"
  type        = map(number)
  default = {
    "ap-northeast-1a" = 0
    "ap-northeast-1c" = 1
  }
}

variable "zone_name" {
  description = "Route53 のホストゾーンのドメイン名。Floci では所有していないドメインも使える"
  type        = string
  default     = "example.com"
}

variable "domain_name" {
  description = "アプリを公開するドメイン名。zone_name のサブドメインにする"
  type        = string
  default     = "app.example.com"
}
