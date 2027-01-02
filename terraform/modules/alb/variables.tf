variable "name_prefix" {
  description = "リソース名の接頭辞。ALB / ターゲットグループ名は 32 文字以内の制限があるので短めにする"
  type        = string
}

variable "vpc_id" {
  description = "ALB とターゲットグループを置く VPC の ID（network モジュールの出力）"
  type        = string
}

variable "public_subnet_ids" {
  description = "ALB を置くパブリックサブネットの ID（2 つ以上の AZ にまたがること）"
  type        = list(string)
}

variable "container_port" {
  description = "ECS コンテナが待ち受けるポート。ALB はこのポートへ転送する"
  type        = number
  default     = 80
}

variable "health_check_path" {
  description = "ALB がコンテナの生死を確認するパス。200 系が返ればヘルシーと判断される"
  type        = string
  default     = "/"
}

variable "certificate_arn" {
  description = "HTTPS リスナーに付ける ACM 証明書の ARN（dns モジュールの出力）"
  type        = string
}

variable "zone_id" {
  description = "エイリアスレコードを置くホストゾーンの ID（dns モジュールの出力）"
  type        = string
}

variable "domain_name" {
  description = "ALB に向けるドメイン名。証明書のドメイン名と同じにする"
  type        = string
}
