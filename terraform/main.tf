provider "aws" {
  region = var.aws_region
}

data "aws_caller_identity" "current" {}

locals {
  error_generator_name  = "${var.name_prefix}-error-generator"
  webhook_executor_name = "${var.name_prefix}-webhook-executor"
}
