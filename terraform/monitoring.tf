# ---------- 通知频道：告警先发到这里，再转发到你的邮箱 ----------
resource "aws_sns_topic" "alerts" {
  name = "wordchain-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email # 部署后要去邮箱点确认链接
}

# 给“报警时通知谁”起个短名字，下面 4 个告警都会用到
locals {
  alarm_actions = [aws_sns_topic.alerts.arn]
}

# ---------- 告警 1：Lambda 运行失败（崩溃、启动失败、超时） ----------
resource "aws_cloudwatch_metric_alarm" "lambda_errors" {
  alarm_name          = "wordchain-lambda-errors"
  alarm_description   = "Lambda 运行失败：崩溃、启动失败或超时"
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = aws_lambda_function.app.function_name }
  statistic           = "Sum"
  period              = 300 # 每 5 分钟统计一次
  evaluation_periods  = 1
  threshold           = 1 # 出现 1 次就报警
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"      # 没人玩、没有数据时，算正常
  alarm_actions       = local.alarm_actions # 报警时通知
  ok_actions          = local.alarm_actions # 恢复正常时也通知一声
}

# ---------- 告警 2：API 服务器错误（玩家看到 Something went wrong） ----------
resource "aws_cloudwatch_metric_alarm" "api_5xx" {
  alarm_name          = "wordchain-api-5xx"
  alarm_description   = "玩家收到了服务器错误（5xx）"
  namespace           = "AWS/ApiGateway"
  metric_name         = "5xx"
  dimensions          = { ApiId = aws_apigatewayv2_api.http.id }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 3 # 5 分钟内 3 次以上才报警，偶尔一次不打扰你
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

# ---------- 告警 3：响应太慢（Claude 变慢了，玩家可能会超时） ----------
resource "aws_cloudwatch_metric_alarm" "lambda_slow" {
  alarm_name          = "wordchain-lambda-slow"
  alarm_description   = "95% 的请求超过 10 秒"
  namespace           = "AWS/Lambda"
  metric_name         = "Duration"
  dimensions          = { FunctionName = aws_lambda_function.app.function_name }
  extended_statistic  = "p95" # 第 95 百分位，不是平均值
  period              = 300
  evaluation_periods  = 1
  threshold           = 10000 # 单位是毫秒，10000 毫秒 = 10 秒
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

# ---------- 告警 4：Lambda 被限流（同时玩的人太多，或者有人在刷） ----------
resource "aws_cloudwatch_metric_alarm" "lambda_throttles" {
  alarm_name          = "wordchain-lambda-throttles"
  alarm_description   = "同时运行的 Lambda 太多，有请求被拒绝了"
  namespace           = "AWS/Lambda"
  metric_name         = "Throttles"
  dimensions          = { FunctionName = aws_lambda_function.app.function_name }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1 # 被拒绝 1 次就报警
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

# ---------- 每月预算：花费快超了就发邮件 ----------
resource "aws_budgets_budget" "monthly" {
  name         = "wordchain-monthly"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_budget_usd) # 从 terraform.tfvars 读，你填的是 5
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  # 提醒 1：实际花费超过预算的 80%（5 美元的话就是 4 美元）
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.alert_email]
  }

  # 提醒 2：按目前的花钱速度，预计这个月会超过预算
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.alert_email]
  }
}