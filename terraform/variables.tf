variable "aws_region" {
  description = "リソースを作成する AWS リージョン"
  type        = string
  default     = "ap-northeast-1"
}

variable "name_prefix" {
  description = "各リソース名の接頭辞"
  type        = string
  default     = "devops-agent-demo"
}

variable "lambda_runtime" {
  description = "Lambda ランタイム（fetch / crypto / AWS SDK v3 を含む Node.js 18 以降）"
  type        = string
  default     = "nodejs22.x"
}

variable "log_retention_days" {
  description = "CloudWatch Logs の保持日数"
  type        = number
  default     = 14
}

variable "secret_name" {
  description = "DevOps Agent WebHook 認証情報を保管する Secrets Manager のシークレット名"
  type        = string
  default     = "devops-agent-webhook-credentials"
}

variable "webhook_url" {
  description = "DevOps Agent の WebHook URL（空の場合はシークレット値を Terraform で作らず、手動投入する）"
  type        = string
  default     = ""
  sensitive   = true
}

variable "webhook_secret" {
  description = "DevOps Agent の WebHook 署名用シークレット（空の場合は手動投入する）"
  type        = string
  default     = ""
  sensitive   = true
}
