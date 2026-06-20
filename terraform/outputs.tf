output "error_generator_function_name" {
  description = "検証用 error-generator Lambda の関数名（手動 invoke 用）"
  value       = aws_lambda_function.error_generator.function_name
}

output "webhook_executor_function_name" {
  description = "webhook-executor Lambda の関数名"
  value       = aws_lambda_function.webhook_executor.function_name
}

output "alarm_name" {
  description = "CloudWatch アラーム名"
  value       = aws_cloudwatch_metric_alarm.lambda_error.alarm_name
}

output "secret_arn" {
  description = "WebHook 認証情報を保管する Secrets Manager のシークレット ARN"
  value       = aws_secretsmanager_secret.webhook.arn
}

output "invoke_error_generator_command" {
  description = "動作確認用：error-generator を invoke するコマンド"
  value       = "aws lambda invoke --function-name ${aws_lambda_function.error_generator.function_name} --region ${var.aws_region} /dev/stdout"
}
