# ネットワーク（VPC とサブネット）を作るモジュール。
#
# 3 層構成（ベストプラクティス）:
#   public      : ALB を置く。インターネットと直接やり取りできる
#   private-app : ECS(Fargate) を置く。インターネットから直接は届かない
#   private-db  : Aurora を置く。外向き通信すらできない（最も閉じた層）
# それぞれを 2 つの AZ に分散して、片方の AZ が落ちてもサービスを続けられるようにする。

locals {
  az_count = length(var.azs)
  # VPC(/16) を /24 に分割する。同じ層は連番、層ごとに番号帯を離しておくと CIDR を見て層が分かる。
  #   public: 10.0.0.0/24, 10.0.1.0/24 / app: 10.0.8.0/24, ... / db: 10.0.16.0/24, ...
  public_cidrs      = [for i in range(local.az_count) : cidrsubnet(var.vpc_cidr, 8, i)]
  private_app_cidrs = [for i in range(local.az_count) : cidrsubnet(var.vpc_cidr, 8, 8 + i)]
  private_db_cidrs  = [for i in range(local.az_count) : cidrsubnet(var.vpc_cidr, 8, 16 + i)]
}

resource "aws_vpc" "this" {
  cidr_block = var.vpc_cidr
  # ALB や ECS が名前解決（DNS）を使うため、この 2 つは有効にしておく。
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.name_prefix}-vpc" }
}

# ---- サブネット ----
resource "aws_subnet" "public" {
  count                   = local.az_count
  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.public_cidrs[count.index]
  availability_zone       = var.azs[count.index]
  map_public_ip_on_launch = false # ALB はパブリック IP を自動で持つので、一括付与は不要

  tags = { Name = "${var.name_prefix}-public-${count.index}", Tier = "public" }
}

resource "aws_subnet" "private_app" {
  count             = local.az_count
  vpc_id            = aws_vpc.this.id
  cidr_block        = local.private_app_cidrs[count.index]
  availability_zone = var.azs[count.index]

  tags = { Name = "${var.name_prefix}-private-app-${count.index}", Tier = "private-app" }
}

resource "aws_subnet" "private_db" {
  count             = local.az_count
  vpc_id            = aws_vpc.this.id
  cidr_block        = local.private_db_cidrs[count.index]
  availability_zone = var.azs[count.index]

  tags = { Name = "${var.name_prefix}-private-db-${count.index}", Tier = "private-db" }
}

# ---- インターネットへの出入口 ----
# Internet Gateway: VPC とインターネットをつなぐ。public サブネットのルートだけがこれを向く。
resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name_prefix}-igw" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = { Name = "${var.name_prefix}-rt-public" }
}

resource "aws_route_table_association" "public" {
  count          = local.az_count
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# ---- NAT Gateway（任意）----
# private-app の ECS が外（ECR からのイメージ取得など）へ出るための仕組み。外から中へは入れない。
# 有料で Floci での動作も要確認のため、既定ではオフ。必要なら enable_nat_gateway = true。
resource "aws_eip" "nat" {
  count  = var.enable_nat_gateway ? 1 : 0
  domain = "vpc"
  tags   = { Name = "${var.name_prefix}-nat-eip" }
}

resource "aws_nat_gateway" "this" {
  count         = var.enable_nat_gateway ? 1 : 0
  allocation_id = aws_eip.nat[0].id
  subnet_id     = aws_subnet.public[0].id # NAT 自身は public サブネットに置く
  tags          = { Name = "${var.name_prefix}-nat" }

  depends_on = [aws_internet_gateway.this]
}

# private-app 用ルートテーブル。NAT を有効にしたときだけ 0.0.0.0/0 → NAT を足す。
resource "aws_route_table" "private_app" {
  vpc_id = aws_vpc.this.id

  dynamic "route" {
    for_each = var.enable_nat_gateway ? [1] : []
    content {
      cidr_block     = "0.0.0.0/0"
      nat_gateway_id = aws_nat_gateway.this[0].id
    }
  }

  tags = { Name = "${var.name_prefix}-rt-private-app" }
}

resource "aws_route_table_association" "private_app" {
  count          = local.az_count
  subnet_id      = aws_subnet.private_app[count.index].id
  route_table_id = aws_route_table.private_app.id
}

# private-db 用ルートテーブル。VPC 内通信のルート（暗黙）だけで、インターネットへのルートは持たない。
# DB は外に出る必要がないので、これが最も安全。
resource "aws_route_table" "private_db" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name_prefix}-rt-private-db" }
}

resource "aws_route_table_association" "private_db" {
  count          = local.az_count
  subnet_id      = aws_subnet.private_db[count.index].id
  route_table_id = aws_route_table.private_db.id
}
