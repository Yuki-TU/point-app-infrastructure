variable "name_prefix" {
  description = "リソース名の接頭辞"
  type        = string
}

variable "vpc_id" {
  description = "DB を置く VPC の ID（network モジュールの出力）"
  type        = string
}

variable "db_subnet_ids" {
  description = "DB 用プライベートサブネットの ID（2 つ以上の AZ）。Aurora はここにだけ配置される"
  type        = list(string)
}

variable "allowed_security_group_ids" {
  description = "DB（5432）への接続を許可するセキュリティグループ。通常は ECS タスクの SG だけを渡す（最小権限）"
  type        = list(string)
}

variable "database_name" {
  description = "最初に作成するデータベース名"
  type        = string
  default     = "point_app"
}

variable "master_username" {
  description = "マスターユーザー名"
  type        = string
  default     = "pointapp"
}

variable "engine_version" {
  description = "Aurora PostgreSQL のバージョン"
  type        = string
  default     = "16.4"
}
