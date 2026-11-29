# ---------- 让 GitHub Actions 用 OIDC 临时身份登录 AWS，不用存任何密钥 ----------

# GitHub 仓库的全名：用户名/仓库名
variable "github_repo" {
  description = "可以部署的 GitHub 仓库"
  type        = string
  default     = "limyooo/wordchain-game"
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

    # 只允许这个仓库的 main 分支，别的仓库、别的分支都不行
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_repo}:ref:refs/heads/main"]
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