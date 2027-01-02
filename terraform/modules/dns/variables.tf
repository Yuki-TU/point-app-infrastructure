variable "name_prefix" {
  description = "リソースの Name タグに付ける接頭辞"
  type        = string
}

variable "zone_name" {
  description = "ホストゾーンのドメイン名（例: example.com）"
  type        = string
}

variable "domain_name" {
  description = "証明書を発行するドメイン名。zone_name のサブドメインにする（例: app.example.com）"
  type        = string

  validation {
    condition     = endswith(var.domain_name, ".${var.zone_name}")
    error_message = "domain_name は zone_name のサブドメインにしてください。"
  }
}
