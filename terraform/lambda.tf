# ---- Lambda ソースの zip 化 ----
data "archive_file" "error_generator" {
  type        = "zip"
  source_dir  = "${path.module}/../src/error-generator"
  output_path = "${path.module}/builds/error-generator.zip"
}

data "archive_file" "webhook_executor" {
  type        = "zip"
  source_dir  = "${path.module}/../src/webhook-executor"
  output_path = "${path.module}/builds/webhook-executor.zip"
}

# ---- error-generator Lambda（わざと失敗する検証用） ----
resource "aws_cloudwatch_log_group" "error_generator" {
  name              = "/aws/lambda/${local.error_generator_name}"
  retention_in_days = var.log_retention_days
}

resource "aws_lambda_function" "error_generator" {
  function_name = local.error_generator_name
  description   = "わざと例外を throw して CloudWatch Errors を発生させる検証用 Lambda"
  role          = aws_iam_role.error_generator.arn
  handler       = "index.handler"
  runtime       = var.lambda_runtime
  timeout       = 10
  memory_size   = 128

  filename         = data.archive_file.error_generator.output_path
  source_code_hash = data.archive_file.error_generator.output_base64sha256

  depends_on = [
    aws_iam_role_policy_attachment.error_generator_basic,
    aws_cloudwatch_log_group.error_generator,
  ]
}

# ---- webhook-executor Lambda（HMAC 署名して DevOps Agent へ POST） ----
resource "aws_cloudwatch_log_group" "webhook_executor" {
  name              = "/aws/lambda/${local.webhook_executor_name}"
  retention_in_days = var.log_retention_days
}

resource "aws_lambda_function" "webhook_executor" {
  function_name = local.webhook_executor_name
  description   = "CloudWatch アラームから直接 invoke され、HMAC 署名して DevOps Agent WebHook へ POST する"
  role          = aws_iam_role.webhook_executor.arn
  handler       = "index.handler"
  runtime       = var.lambda_runtime
  timeout       = 30
  memory_size   = 128

  filename         = data.archive_file.webhook_executor.output_path
  source_code_hash = data.archive_file.webhook_executor.output_base64sha256

  environment {
    variables = {
      SECRET_ARN = aws_secretsmanager_secret.webhook.arn
    }
  }

  depends_on = [
    aws_iam_role_policy_attachment.webhook_executor_basic,
    aws_cloudwatch_log_group.webhook_executor,
  ]
}

# CloudWatch アラームが webhook-executor を直接 invoke するための許可
resource "aws_lambda_permission" "alarm_invoke" {
  statement_id   = "AllowCloudWatchAlarmInvoke"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.webhook_executor.function_name
  principal      = "lambda.alarms.cloudwatch.amazonaws.com"
  source_account = data.aws_caller_identity.current.account_id
}
