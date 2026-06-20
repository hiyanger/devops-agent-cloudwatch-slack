# error-generator の Errors メトリクスを監視し、発火時に webhook-executor を直接 invoke する。
resource "aws_cloudwatch_metric_alarm" "lambda_error" {
  alarm_name          = "${local.error_generator_name}-errors"
  alarm_description   = "error-generator Lambda が失敗したら DevOps Agent へ WebHook で通知する"
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    FunctionName = aws_lambda_function.error_generator.function_name
  }

  # CloudWatch アラームのアクションとして webhook-executor Lambda を直接指定
  alarm_actions = [aws_lambda_function.webhook_executor.arn]

  depends_on = [aws_lambda_permission.alarm_invoke]
}
