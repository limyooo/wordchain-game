terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # 账本（状态文件）存在 S3 上，你的电脑和 GitHub 用的是同一本
  backend "s3" {
    bucket       = "wordchain-tfstate-019419900829"
    key          = "wordchain/terraform.tfstate" # 账本在桶里的路径
    region       = "us-east-2"
    encrypt      = true # 加密存储
    use_lockfile = true # 在 S3 上加锁，防止两边同时修改
  }
}

provider "aws" {
  region = "us-east-2"

  # 给所有资源自动加上标签，方便在控制台里找到、统计费用
  default_tags {
    tags = {
      Project = "wordchain"
    }
  }
}