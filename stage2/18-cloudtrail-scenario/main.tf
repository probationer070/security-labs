
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.74"
    }
  }
}

provider "aws" {
  region = "ap-northeast-2"

  default_tags {
    tags = {
      Project   = "terraform-basics"
      Lab       = "Stage2-18"
      ManagedBy = "Terraform"
    }
  }
}

# #################################################
# 1. 계정 정보
# #################################################

data "aws_caller_identity" "me" {}

# #################################################
# 2. 가짜 고객 데이터 버킷
# #################################################

resource "aws_s3_bucket" "data" {
  bucket_prefix = "lab18-scenario-data-"
  force_destroy = true
}

# Public Access Block
resource "aws_s3_bucket_public_access_block" "data" {
  bucket                  = aws_s3_bucket.data.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

# 가짜 고객 데이터
resource "aws_s3_object" "customers" {
  bucket  = aws_s3_bucket.data.id
  key     = "secret/customers.txt"
  content = "fake: 홍길동,010-0000-0000"
}

# #################################################
# 3. 인턴 역할 Trust Policy
# #################################################

data "aws_iam_policy_document" "intern_assume" {
  statement {
    sid     = "AllowAdminAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = [data.aws_caller_identity.me.arn]
    }
  }
}

resource "aws_iam_role" "intern" {
  name               = "lab18-intern"
  assume_role_policy = data.aws_iam_policy_document.intern_assume.json
}

# #################################################
# 4. 인턴 역할 Inline Policy
# #################################################

data "aws_iam_policy_document" "intern_permissions" {

  # 모든 S3 버킷 목록 조회
  statement {
    sid    = "AllowListAllMyBuckets"
    effect = "Allow"

    actions = [
      "s3:ListAllMyBuckets"
    ]

    resources = ["*"]
  }

  # 지정한 데이터 버킷의 객체 읽기
  statement {
    sid    = "AllowReadDataObjects"
    effect = "Allow"

    actions = [
      "s3:GetObject"
    ]

    resources = [
      "${aws_s3_bucket.data.arn}/*"
    ]
  }
}

resource "aws_iam_role_policy" "intern" {
  name   = "lab18-intern-policy"
  role   = aws_iam_role.intern.id
  policy = data.aws_iam_policy_document.intern_permissions.json
}

# #################################################
# 5. Outputs
# #################################################

output "role_arn" {
  description = "Intern IAM role ARN"
  value       = aws_iam_role.intern.arn
}

output "data_bucket_name" {
  description = "Fake customer data bucket"
  value       = aws_s3_bucket.data.id
}
