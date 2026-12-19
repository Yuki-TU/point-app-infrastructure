variable "name_prefix" {
  description = "リソース名の接頭辞（Name タグに使う）"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC 全体の CIDR。ここを /24 ずつに分割して各サブネットに割り当てる"
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrnetmask(var.vpc_cidr))
    error_message = "vpc_cidr は 10.0.0.0/16 のような CIDR 形式で指定してください。"
  }
}

variable "azs" {
  description = "使うアベイラビリティゾーン（2 つ以上）。サブネットは AZ ごとに作られ、出力の順序もこの順になる"
  type        = list(string)

  validation {
    condition     = length(var.azs) >= 2
    error_message = "azs は 2 つ以上指定してください（1AZ だと障害時にサービスが止まります）。"
  }
}

variable "enable_nat_gateway" {
  description = "true にすると、プライベートサブネットから外向きインターネット通信できる NAT Gateway を作る（有料。実 AWS では ECR からのイメージ取得などに必要）"
  type        = bool
  default     = false
}
