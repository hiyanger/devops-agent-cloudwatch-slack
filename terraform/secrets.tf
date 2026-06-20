# DevOps Agent の WebHook 認証情報（webhookUrl + webhookSecret）を保管するシークレット。
# 箱だけ作成し、値は DevOps Agent コンソールで WebHook を発行したあとに投入する。
resource "aws_secretsmanager_secret" "webhook" {
  name        = var.secret_name
  description = "AWS DevOps Agent WebHook credentials (webhookUrl + webhookSecret)"

  # 学習用途のため、削除時に復元待機させず即削除できるようにする（本番では既定の30日を推奨）
  recovery_window_in_days = 0
}

# webhook_url / webhook_secret が両方与えられたときだけシークレット値を作成する。
# 既定（空）の場合はここで値を作らず、手動の put-secret-value で投入する想定。
resource "aws_secretsmanager_secret_version" "webhook" {
  count = var.webhook_url != "" && var.webhook_secret != "" ? 1 : 0

  secret_id = aws_secretsmanager_secret.webhook.id
  secret_string = jsonencode({
    webhookUrl    = var.webhook_url
    webhookSecret = var.webhook_secret
  })
}
