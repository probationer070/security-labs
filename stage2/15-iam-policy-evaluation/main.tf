terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~>6.74"
    }
  }
}

provider "aws" {
  region = "ap-northeast-2"

  default_tags {
    tags = {
      Project   = "terraform-basics"
      Lab       = "Stage2"
      ManagedBy = "Terraform"
    }
  }
}

# #################################################
# 1. S3 Bucket 생성 + S3 Object 생성
# #################################################

resource "aws_s3_bucket" "lab" {
  bucket_prefix = "lab15-"
  force_destroy = true

  tags = {
    Name = "lab15"
    Lab  = "15-iam-policy-evaluation"
  }
}

resource "aws_s3_object" "report" {
  bucket  = aws_s3_bucket.lab.id
  key     = "reports/a.txt"
  content = "report ok"
}

resource "aws_s3_object" "secret" {
  bucket  = aws_s3_bucket.lab.id
  key     = "secret/b.txt"
  content = "secret - should never be readable"
}

output "bucket_name" {
  value = aws_s3_bucket.lab.bucket
}

output "bucket_arn" {
  value = aws_s3_bucket.lab.arn
}


# #################################################
# 2. 역할 + 정책 + 경계 생성
# #################################################

data "aws_caller_identity" "me" {}

# 신뢰 정책
data "aws_iam_policy_document" "lab15_trust" {
  statement {
    sid     = "AllowMyUser"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = [data.aws_caller_identity.me.arn]
    }
  }
}

# 자격 증명 기반 정책
data "aws_iam_policy_document" "lab15_identity" {
  # (가) S3 버킷 목록 조회 허용
  statement {
    sid       = "AllowBucketList"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.lab.arn]
  }

  # (나) S3 객체 읽기 및 쓰기 허용
  statement {
    sid    = "AllowObjectReadWrite"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject"
    ]
    resources = ["${aws_s3_bucket.lab.arn}/*"]
  }

  # (다) EC2 인스턴스 조회 허용
  statement {
    sid       = "AllowEC2Describe"
    effect    = "Allow"
    actions   = ["ec2:DescribeInstances"]
    resources = ["*"]
  }

  # (라) secret 경로 객체 읽기 명시적 거부
  statement {
    sid       = "DenySecretRead"
    effect    = "Deny"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.lab.arn}/secret/*"]
  }
}

# 권한 경계 정책
data "aws_iam_policy_document" "lab15_boundary" {

  # 버킷 목록 조회
  statement {
    sid       = "BoundaryAllowList"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.lab.arn]
  }

  # 객체 읽기
  statement {
    sid       = "BoundaryAllowRead"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.lab.arn}/*"]
  }

  # # 객체 읽기 거부
  # # Deny이 Allow보다 우선순위가 높아 전부 차단 됨
  # statement {
  #   sid       = "EmergencyBlockReports"
  #   effect    = "Deny"
  #   actions   = ["s3:GetObject"]
  #   resources = ["${aws_s3_bucket.lab.arn}/reports/*"]
  # }
}

# 관리형 경계 정책 생성
resource "aws_iam_policy" "lab15_boundary" {
  name   = "lab15-boundary"
  policy = data.aws_iam_policy_document.lab15_boundary.json
}

# IAM 역할 생성
resource "aws_iam_role" "lab15_dev" {
  name                 = "lab15-dev"
  assume_role_policy   = data.aws_iam_policy_document.lab15_trust.json
  permissions_boundary = aws_iam_policy.lab15_boundary.arn
}

# IAM 역할에 정책 연결
resource "aws_iam_role_policy" "lab15_identity" {
  name   = "lab15-identity"
  role   = aws_iam_role.lab15_dev.id
  policy = data.aws_iam_policy_document.lab15_identity.json
}


output "role_arn" {
  value = aws_iam_role.lab15_dev.arn
}

# #################################################
# 3. 게이트 
# #################################################

data "aws_iam_policy_document" "reports_reader" {
  statement {
    sid       = "ListOnlyReports"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.lab.arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["reports/", "reports/*"]
    }
  }

  statement {
    sid       = "ReadOnlyReports"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.lab.arn}/reports/*"]
  }
}

resource "aws_iam_role" "lab15-reports-reader" {
  name               = "lab15-reports-reader"
  assume_role_policy = data.aws_iam_policy_document.lab15_trust.json
}

# IAM 역할에 정책 연결
resource "aws_iam_role_policy" "lab15_reports_reader" {
  name   = "lab15-reports_reader"
  role   = aws_iam_role.lab15-reports-reader.id
  policy = data.aws_iam_policy_document.reports_reader.json
}


output "reader_role_arn" {
  value = aws_iam_role.lab15-reports-reader.arn
}
