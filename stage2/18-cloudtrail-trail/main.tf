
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

locals {
  acct = data.aws_caller_identity.me.account_id

  # CloudTrail ARN을 문자열로 직접 생성
  trail_arn = "arn:aws:cloudtrail:ap-northeast-2:${local.acct}:trail/lab18-trail"
}

# #################################################
# 2. CloudTrail 로그 저장용 S3 버킷
# #################################################

resource "aws_s3_bucket" "lab18" {
  bucket_prefix = "lab18-trail-"
  force_destroy = true
}

# 1) Public Access Block
resource "aws_s3_bucket_public_access_block" "lab18" {
  bucket                  = aws_s3_bucket.lab18.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

# 2) Ownership Controls
resource "aws_s3_bucket_ownership_controls" "lab18" {
  bucket = aws_s3_bucket.lab18.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# 3) Server-side Encryption
resource "aws_s3_bucket_server_side_encryption_configuration" "lab18" {
  bucket = aws_s3_bucket.lab18.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# #################################################
# 3. CloudTrail 서비스용 S3 버킷 정책
# #################################################

data "aws_iam_policy_document" "lab18" {

  # ① CloudTrail이 버킷 ACL 확인
  statement {
    sid    = "AWSCloudTrailAclCheck"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    actions = [
      "s3:GetBucketAcl"
    ]

    resources = [
      aws_s3_bucket.lab18.arn
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  # ② CloudTrail 로그 파일 쓰기
  statement {
    sid    = "AWSCloudTrailWrite"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    actions = [
      "s3:PutObject"
    ]

    resources = [
      "${aws_s3_bucket.lab18.arn}/AWSLogs/${local.acct}/*"
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }
  }

  # ③ TLS가 아닌 요청 거부
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = [
      "s3:*"
    ]

    resources = [
      aws_s3_bucket.lab18.arn,
      "${aws_s3_bucket.lab18.arn}/*"
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

# #################################################
# 4. S3 Bucket Policy
# #################################################

resource "aws_s3_bucket_policy" "lab18" {
  bucket = aws_s3_bucket.lab18.id
  policy = data.aws_iam_policy_document.lab18.json

  depends_on = [
    aws_s3_bucket_public_access_block.lab18
  ]
}

# #################################################
# 5. CloudTrail 생성
# #################################################

resource "aws_cloudtrail" "lab18" {
  name           = "lab18-trail"
  s3_bucket_name = aws_s3_bucket.lab18.id

  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true

  depends_on = [
    aws_s3_bucket_policy.lab18
  ]
}

# #################################################
# 6. Outputs
# #################################################

output "bucket_name" {
  description = "CloudTrail log bucket name"
  value       = aws_s3_bucket.lab18.id
}

output "trail_arn" {
  description = "CloudTrail trail ARN"
  value       = aws_cloudtrail.lab18.arn
}
