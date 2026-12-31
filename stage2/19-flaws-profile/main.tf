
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
      Lab       = "Stage2-19"
      ManagedBy = "Terraform"
    }
  }
}

# #################################################
# 1. 계정 정보
# #################################################

data "aws_caller_identity" "me" {}

# #################################################
# 2. 인턴 역할 Trust Policy
# #################################################

data "aws_iam_policy_document" "flaws-practice" {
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

resource "aws_iam_role" "flaws" {
  name                 = "lab19-flaws"
  assume_role_policy   = data.aws_iam_policy_document.flaws-practice.json
  max_session_duration = 3600
}

# #################################################
# 4. 인턴 역할 Inline Policy
# #################################################

data "aws_iam_policy_document" "intern_permissions" {

  # 모든 S3 버킷 목록 조회
  statement {
    sid       = "AllowListBuckets"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::*flaws.cloud"]
  }

  # 지정한 데이터 버킷의 객체 읽기
  statement {
    sid       = "AllowReadDataObjects"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["arn:aws:s3:::*flaws.cloud/*"]
  }
}

resource "aws_iam_role_policy" "intern" {
  name   = "lab19-intern-policy"
  role   = aws_iam_role.flaws.id
  policy = data.aws_iam_policy_document.intern_permissions.json
}

output "role_arn" {
  description = "flaws practice role ARN"
  value       = aws_iam_role.flaws.arn
}
