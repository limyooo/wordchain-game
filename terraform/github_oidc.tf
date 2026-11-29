# ---------- 让 GitHub Actions 用 OIDC 临时身份登录 AWS，不用存任何密钥 ----------

variable "github_owner" {
  description = "GitHub 用户名"
  type        = string
  default     = "limyooo"
}

variable "github_repo_name" {
  description = "GitHub 仓库名"
  type        = string
  default     = "wordchain-game"
}

# GitHub 2026 年 7 月起的新格式要用到数字 ID（名字可能被别人重新注册，数字 ID 不会）
variable "github_owner_id" {
  description = "GitHub 用户的数字 ID"
  type        = string
  default     = "230423770"
}

variable "github_repo_id" {
  description = "GitHub 仓库的数字 ID"
  type        = string
  default     = "1460448427"
}

locals {
  # 新格式：repo:用户名@用户ID/仓库名@仓库ID:ref:refs/heads/main
  github_sub = "repo:${var.github_owner}@${var.github_owner_id}/${var.github_repo_name}@${var.github_repo_id}:ref:refs/heads/main"
}

# 告诉 AWS：信任 GitHub 签发的身份证明
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

# 谁能扮演这个角色：只有这个仓库的 main 分支
data "aws_iam_policy_document" "github_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    # 身份证明是发给 AWS 的
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # 只允许这个仓库（按数字 ID 认定）的 main 分支
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [local.github_sub]
    }
  }
}

resource "aws_iam_role" "github_deploy" {
  name                 = "wordchain-github-deploy"
  assume_role_policy   = data.aws_iam_policy_document.github_assume.json
  max_session_duration = 3600 # 临时通行证最多 1 小时
}

# 部署要用 Terraform 管理所有资源，所以先给管理员权限。
# 安全靠上面的“只有这个仓库的 main 分支能用”来保证；以后可以换成更小的自定义权限。
resource "aws_iam_role_policy_attachment" "github_deploy_admin" {
  role       = aws_iam_role.github_deploy.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

output "github_deploy_role_arn" {
  description = "填到 GitHub 的 Secrets 里，部署时用"
  value       = aws_iam_role.github_deploy.arn
}