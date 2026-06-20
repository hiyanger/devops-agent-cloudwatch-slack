# Lambda 共通の AssumeRole ポリシー
data "aws_iam_policy_document" "lambda_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

# ---- error-generator 用ロール（CloudWatch Logs のみ。あえて他権限を持たせない） ----
resource "aws_iam_role" "error_generator" {
  name               = "${local.error_generator_name}-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

resource "aws_iam_role_policy_attachment" "error_generator_basic" {
  role       = aws_iam_role.error_generator.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# ---- webhook-executor 用ロール（CloudWatch Logs + Secrets Manager 読み取り） ----
resource "aws_iam_role" "webhook_executor" {
  name               = "${local.webhook_executor_name}-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

resource "aws_iam_role_policy_attachment" "webhook_executor_basic" {
  role       = aws_iam_role.webhook_executor.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

data "aws_iam_policy_document" "webhook_executor_secrets" {
  statement {
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.webhook.arn]
  }
}

resource "aws_iam_role_policy" "webhook_executor_secrets" {
  name   = "secrets-read"
  role   = aws_iam_role.webhook_executor.id
  policy = data.aws_iam_policy_document.webhook_executor_secrets.json
}
