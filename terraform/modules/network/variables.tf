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

  # /24 のサブネットを 3 層 × AZ 数 作るので、/20 より小さい（数字が大きい）CIDR では分割できない。
  validation {
    condition     = !can(cidrnetmask(var.vpc_cidr)) || tonumber(split("/", var.vpc_cidr)[1]) <= 20
    error_message = "vpc_cidr は /20 以上の大きさ（例: /16）にしてください。/24 のサブネットに分割できません。"
  }
}

variable "azs" {
  description = "使うアベイラビリティゾーン（2 つ以上）。サブネットは AZ ごとに作られ、出力の順序もこの順になる"
  type        = list(string)

  validation {
    condition     = length(var.azs) >= 2
    error_message = "azs は 2 つ以上指定してください（1AZ だと障害時にサービスが止まります）。"
  }

  # サブネットの番号帯は層ごとに 8 個ずつ確保している（public 0-7 / app 8-15 / db 16-23）。9 個以上だと重なる。
  validation {
    condition     = length(var.azs) <= 8
    error_message = "azs は 8 つ以下にしてください（サブネットの CIDR が層をまたいで重なります）。"
  }
}

variable "enable_nat_gateway" {
  description = "true にすると、プライベートサブネットから外向きインターネット通信できる NAT Gateway を作る（有料。実 AWS では ECR からのイメージ取得などに必要）"
  type        = bool
  default     = false
}
