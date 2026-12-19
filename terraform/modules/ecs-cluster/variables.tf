variable "name_prefix" {
  description = "リソース名の接頭辞"
  type        = string
}

variable "vpc_id" {
  description = "タスク用セキュリティグループを置く VPC の ID"
  type        = string
}

variable "alb_security_group_id" {
  description = "ALB のセキュリティグループ ID。タスクはこの SG からの通信だけを受け付ける"
  type        = string
}

variable "container_port" {
  description = "コンテナが待ち受けるポート"
  type        = number
  default     = 80
}

variable "secret_arns" {
  description = "タスク起動時に値を読み取る Secrets Manager の Secret ARN。実行ロールにこれらの読み取りだけを許可する"
  type        = list(string)
  default     = []
}
