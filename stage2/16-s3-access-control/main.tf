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
# 1. "기준 설정" 버킷
# #################################################


resource "aws_s3_bucket" "lab16" {
  bucket_prefix = "lab16-"
  force_destroy = true
}

# 1) Public Access Block
resource "aws_s3_bucket_public_access_block" "lab16" {
  bucket                  = aws_s3_bucket.lab16.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

# 2) Ownership Controls
resource "aws_s3_bucket_ownership_controls" "lab16" {
  bucket = aws_s3_bucket.lab16.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# 3) Versioning
resource "aws_s3_bucket_versioning" "lab16" {
  bucket = aws_s3_bucket.lab16.id

  versioning_configuration {
    status = "Enabled"
  }
}

# 4) Server-side Encryption
resource "aws_s3_bucket_server_side_encryption_configuration" "lab16" {
  bucket = aws_s3_bucket.lab16.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# 5) S3 Object
resource "aws_s3_object" "report" {
  bucket  = aws_s3_bucket.lab16.id
  key     = "reports/a.txt"
  content = "v1"

  depends_on = [aws_s3_bucket_versioning.lab16]
}

# Output
output "bucket_name" {
  description = "Lab16 S3 bucket name"
  value       = aws_s3_bucket.lab16.id
}

# #################################################
# 2. 버킷 정책 생성
# #################################################

# TLS가 아닌 요청 거부 정책 문서
data "aws_iam_policy_document" "lab16" {
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = ["s3:*"]

    resources = [
      aws_s3_bucket.lab16.arn,
      "${aws_s3_bucket.lab16.arn}/*"
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

# S3 Bucket Policy
resource "aws_s3_bucket_policy" "lab16" {
  bucket = aws_s3_bucket.lab16.id
  policy = data.aws_iam_policy_document.lab16.json

  depends_on = [
    aws_s3_bucket_public_access_block.lab16
  ]
}
