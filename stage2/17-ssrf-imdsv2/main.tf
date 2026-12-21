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
      Lab       = "Stage2-17"
      ManagedBy = "Terraform"
    }
  }
}

data "aws_caller_identity" "me" {}

output "instance_id" {
  value = aws_instance.lab17.id
}


# #################################################
# 1. 네트워크 구성
# #################################################


# 1. VPC 생성
resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"

  tags = {
    Name = "lab-vpc"
  }
}

# 2. Subnet 생성
resource "aws_subnet" "public" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.1.0/24"
  availability_zone = "ap-northeast-2a"

  tags = {
    Name = "lab-public-subnet"
  }
}

# 3. Internet Gateway 생성
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "lab-igw"
  }
}

# 4. Route Table 생성
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "lab-public-route-table"
  }
}

# 5. Route Table Association 생성
resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}


# #################################################
# 2. 보안 그룹 구성
# #################################################

# 보안 그룹 생성
resource "aws_security_group" "lab17" {
  name        = "lab17-sg"
  description = "Lab 17 Security Group"
  vpc_id      = aws_vpc.main.id
  # ingress/egress 블록을 여기 넣지 않는다 → 규칙은 아래 별도 리소스로

  tags = {
    Name = "lab17-sg"
  }
}

# 인바운드 규칙 없음 (접속은 Session Manager)

# 아웃바운드 규칙
resource "aws_vpc_security_group_egress_rule" "https" {
  security_group_id = aws_security_group.lab17.id
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0" # 상대: IP 범위
}


# #################################################
# 3. IAM 구성
# #################################################



# 신뢰 정책 문서: "누가 이 역할을 맡을 수 있나"
data "aws_iam_policy_document" "ec2_assume_role" {
  statement {                    # 블록
    effect  = "Allow"            # 생략 시 기본 Allow
    actions = ["sts:AssumeRole"] # "역할을 맡는다"

    principals {                          # 블록: 누가
      type        = "Service"             # AWS 서비스가
      identifiers = ["ec2.amazonaws.com"] # 그중 EC2만
    }
  }
}

# 역할 본체 : IAM 역할 생성
resource "aws_iam_role" "ssm" {
  name               = "lab17-ssm-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json # 신뢰 정책 문서를 JSON 문자열로
}

# ssm 권한 정책 연결: "이 역할로 무엇을 할 수 있나"
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ssm.name # id가 아니라 name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Instance Profile 생성
resource "aws_iam_instance_profile" "ssm" {
  name = "lab17-ssm-profile"
  role = aws_iam_role.ssm.name
}


# #################################################
# 4. EC2 인스턴스 구성
# #################################################


# 최신 Amazon Linux 2023 AMI 조회
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

# EC2 인스턴스 생성
resource "aws_instance" "lab17" {
  ami           = data.aws_ssm_parameter.al2023.value
  instance_type = "t3.micro"

  # 기존 Subnet 참조
  subnet_id = aws_subnet.public.id

  # 기존 Security Group 참조
  vpc_security_group_ids = [
    aws_security_group.lab17.id
  ]

  # 기존 IAM Instance Profile 연결
  iam_instance_profile = aws_iam_instance_profile.ssm.name

  # Public IP 자동 할당
  associate_public_ip_address = true

  # IMDS 설정: 비교 실습을 위해 v1도 허용 (4단계에서 required로 바꾼다)
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  tags = {
    Name = "lab17-ec2"
  }
}
