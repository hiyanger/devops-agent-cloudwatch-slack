# devops-agent-cloudwatch-slack

CloudWatch でエラーを検知し、**AWS DevOps Agent** が自動で1次分析して **Slack** に通知する最小構成（Terraform 版）。
自動修復はせず、原因分析と改善提案までを行う（読み取り専用）。

## アーキテクチャ

```
[Lambda: error-generator]      わざと失敗してエラーを起こす
        │ エラー発生
        ▼
[CloudWatch アラーム]          Errors を監視し、しきい値超えで直接 invoke
        │ AlarmActions（直接 invoke / EventBridge・SNS なし）
        ▼
[Lambda: webhook-executor]     Secrets Manager 取得 → HMAC 署名 → POST
        │                       ▲
        │                       └── [Secrets Manager]（webhookUrl + webhookSecret）
        ▼
[AWS DevOps Agent]             署名検証 → 自動で原因分析・改善提案
        │ ネイティブ連携
        ▼
[Slack]                        1スレッドに2通（調査開始 / 原因・提案）
```

CloudWatch から DevOps Agent への入口は **HMAC 署名付き WebHook のみ**。CloudWatch 自身は署名できないため、
署名する Lambda（webhook-executor）が中継として必須。一方 CloudWatch アラームは Lambda を直接 invoke できるため、
EventBridge や SNS の中継は不要。

ベースは公式サンプル [aws-samples/sample-aws-devops-agent-cloudwatch](https://github.com/aws-samples/sample-aws-devops-agent-cloudwatch)（SAM）。
本リポジトリは Terraform へ移植し、SNS/KMS を省いて error-generator を「直接 throw」に簡略化している。

## 各リソースの動作

- **Lambda（error-generator）**: 実行されるとわざと例外で失敗し、エラーメトリクスを発生させる。
- **CloudWatch アラーム**: error-generator の Errors を監視し、しきい値超えで webhook-executor を直接 invoke する。
- **Lambda（webhook-executor）**: アラーム情報を HMAC 署名して DevOps Agent の WebHook に POST する。
- **Secrets Manager**: DevOps Agent の WebHook URL と署名用 secret を保管し、webhook-executor に渡す。
- **DevOps Agent**: 署名を検証して受理し、ログ/メトリクスを自ら調査して原因と改善提案を生成する（修復はしない）。
- **Slack**: DevOps Agent から1スレッドに2通（調査開始 / 原因・提案）を受け取り表示する。

## DevOps Agent の作成方法（コンソール vs Terraform）

DevOps Agent 自体も一部は IaC 化できるが、**WebHook と Slack OAuth は手動が必須**。本リポジトリは **コンソールで作成（簡単な方）** を前提にしている。

| 要素 | Terraform 可否 | 手段 |
|---|---|---|
| Agent Space | ✅ | `awscc_devopsagent_agent_space` |
| AWSアカウント連携（監視対象） | ✅ | `awscc_devopsagent_association` |
| IAMロール（AgentSpace/WebappAdmin） | ✅ | 標準 `aws` プロバイダ |
| WebHook（URL/Secret 発行） | ❌ | コンソール/CLI で手動 → Secrets Manager 投入 |
| Slack OAuth 登録（Register） | ❌ | コンソールで手動（ブラウザ認証） |
| Slack チャンネル紐付け | △ | `awscc_devopsagent_association`（公式 TF サンプルは未カバー） |

- Terraform 化する場合は **`awscc ~> 1.0`** が必要（標準 `aws` プロバイダには未実装、対応 Issue オープン中）。公式サンプル: [`aws-samples/sample-aws-devops-agent-terraform`](https://github.com/aws-samples/sample-aws-devops-agent-terraform)。
- **どちらが簡単か**: WebHook/Slack がどのみち手動になるため、Agent Space もコンソールで作る方が手数が少なく簡単。フル IaC を見せたい場合のみ awscc を追加する。
- **提供リージョン（6）**: us-east-1 / us-west-2 / ap-southeast-2（シドニー）/ **ap-northeast-1（東京）** / eu-central-1（フランクフルト）/ eu-west-1（アイルランド）。本リポジトリは**東京**で実施。

## 前提

- AWS CLI / Terraform (>= 1.5) インストール済み・認証済み
- AWS DevOps Agent の Space を作成できる権限

## セットアップ手順

> **実施順序**: ① Terraform コード準備 → ② DevOps Agent コンソール（A/B/C）→ ③ `terraform apply` → ④ WebHook 認証情報を Secrets Manager へ投入 → ⑤ 動作確認。
> WebHook URL/Secret は**コンソールでしか発行できない**ため、②を先に済ませてから ③④ へ進む。
> 個人/会社など複数アカウントを使い分ける場合は、各コマンドに `AWS_PROFILE=<profile>` を付ける（例: `AWS_PROFILE=hiyanger terraform apply`）。これで意図しないアカウントへのデプロイを防げる。

### 1. DevOps Agent 側（コンソール・手動）

東京リージョンで実施。推奨値は Terraform 既定値と統一してある。

| 項目 | 推奨値 |
|---|---|
| Agent Space 名 | `devops-agent-demo` |
| IAM ロール | Auto-create（自動命名） |
| WebHook 名 | `cloudwatch-webhook`（認証方式 **HMAC Authentication (Generic)**） |
| Secret 名 | `devops-agent-webhook-credentials`（Terraform 既定と一致＝変更不要） |
| Slack チャンネル | 例 `#devops-agent-alerts`（**Channel ID** を使用） |

#### A. Agent Space 作成
1. DevOps Agent コンソール（東京リージョン）→ **Create Agent Space** → 名前 `devops-agent-demo`
2. AWS resource access → **Auto-create a new AWS DevOps Agent role**
3. （任意）**「エージェントの応答言語」を日本語**に設定 → 調査結果（原因・改善提案）が日本語で出力される

#### B. WebHook 発行（→ URL と Secret を取得）
1. `devops-agent-demo` → **View Details** → **Capabilities** → **Webhooks** → **Add**
2. 名前 `cloudwatch-webhook`、認証 **HMAC Authentication (Generic)**（Bearer ではない）
3. 生成された **WebHook URL** と **Secret** を控える（手順2の後に Secrets Manager へ投入）

#### C. Slack 連携
1. **Settings** → **Communications → Slack** → **Register** → Slack で「AWS AI DevOps」を承認 → ワークスペース選択 → **Allow**
2. **Capabilities** → **Communications → Slack** → **Add Slack** → **Channel ID** を入力 → **Create**
   - 対象チャンネルに **ボットを招待**しておく（プライベートチャンネルは必須）
   - Channel ID の取得: Slack のチャンネル名クリック → 最下部の `C` から始まる ID

### 2. インフラを作成（Terraform）

```bash
cd terraform
terraform init
terraform apply
```

`webhook_url` / `webhook_secret` を Terraform で渡したくない場合（推奨：secret を state に残さない）は、
上記でシークレットの「箱」だけ作られる。apply 後に値を手動投入する:

```bash
aws secretsmanager put-secret-value \
  --secret-id "$(terraform output -raw secret_arn)" \
  --secret-string '{"webhookUrl":"<WebHook URL>","webhookSecret":"<WebHook Secret>"}' \
  --region ap-northeast-1
```

> tfvars で渡す場合は `webhook_url` / `webhook_secret` を設定すれば、シークレット値も Terraform が作成する（state に含まれる点に注意）。
>
> コンソールで投入する場合: Secrets Manager → `devops-agent-webhook-credentials` → 値を編集 → **キー名 `webhookUrl` / `webhookSecret`（大文字小文字も完全一致）** で設定。キー名が違うと Lambda が読めず動かない。

### 3. 動作確認

error-generator を invoke してエラーを発生させる:

```bash
aws lambda invoke \
  --function-name "$(terraform output -raw error_generator_function_name)" \
  --region ap-northeast-1 /dev/stdout
```

→ CloudWatch アラーム発火 → webhook-executor → DevOps Agent → Slack に通知が届く。

> **検証済みの一連動作**: error-generator invoke（意図的に throw）→ Errors メトリクス=1 → アラーム ALARM → webhook-executor が Secrets Manager 取得 → DevOps Agent へ POST（**HTTP 200 `{"message":"Webhook received"}`**）→ Slack に「調査開始」→ スレッドに日本語の原因分析（該当行 `index.js:10:9` まで特定、スロットル/同時実行制限を除外）まで確認済み。
> アラームは error が止めば次の周期で自動的に OK に戻る（`treat_missing_data = notBreaching`）。

## Slack 通知の挙動と運用 Tips

- **通知は「インシデント（調査）ごとに1スレッド」**。チャンネル本体は親メッセージ1件で、分析の詳細（Symptom / Observation / 原因 / 提案）はスレッドに追記される（チャンネルがフラッディングしない）。
- 親メッセージの見出しは **`🔍 Investigation started: <アラーム名>`**。アラーム名は webhook-executor の payload `title`（= `alarmData.alarmName`）由来なので、**どのアラートかは見出しで識別できる**。
- 1通目の英文 "I've begun investigating an issue..." は **固定テンプレート**で、応答言語設定に関わらず英語。日本語化・抑制する設定は現状ドキュメントに見当たらない。**2通目以降の分析結果は応答言語に従い日本語**になる。
- 見やすくする打ち手: payload `title` に重要度・サービス名を足す（例 `[HIGH] error-generator Errors`）／アラーム・重要度ごとに別チャンネルへ association して分離する。

## コスト目安（東京リージョン・idle 放置時）

| リソース | 課金 |
|---|---|
| Secrets Manager（1個） | $0.40/月（新規は30日無料トライアル） |
| CloudWatch アラーム（1個） | $0.10/月（10個まで無料枠） |
| CloudWatch Logs / Lambda ×2 | idle ならほぼ $0（無料枠内） |
| DevOps Agent | 2ヶ月無料トライアル |

- トライアル中はほぼ **¥0/日**。トライアル後も実質 Secrets Manager の **$0.40/月（約 ¥2〜3/日）** 程度。
- 使い終わったら `terraform destroy` で $0 にできる（※公開料金からの概算）。

## 片付け

```bash
cd terraform
AWS_PROFILE=hiyanger terraform destroy
```

- DevOps Agent の Space は 2ヶ月無料トライアルだが、不要なら**コンソールで削除**する（Terraform 管理外）。

## メモ

- ランタイムは `nodejs22.x`（`fetch` / `crypto` / AWS SDK v3 はランタイム同梱のため `npm install` 不要）。`lambda_runtime` 変数で変更可。
- HMAC 署名仕様: 署名対象 `"${timestamp}:${payloadJson}"` を `webhookSecret` で SHA256・base64。ヘッダ `x-amzn-event-signature` / `x-amzn-event-timestamp`。
