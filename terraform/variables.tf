# Values we don't want to hard-code. Set them in terraform.tfvars.

variable "alert_email" {
  description = "Email address that receives alarm and budget notifications"
  type        = string
}

variable "monthly_budget_usd" {
  description = "Monthly AWS budget in USD"
  type        = number
  default     = 1
}