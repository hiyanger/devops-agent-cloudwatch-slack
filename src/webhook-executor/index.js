// WebHook Executor Lambda Function
// CloudWatch アラームから直接 invoke され、AWS DevOps Agent の WebHook へ
// HMAC-SHA256 署名付きの HTTP POST を送る中継役。
//
// ベース: aws-samples/sample-aws-devops-agent-cloudwatch (src/webhook-executor/index.js)
// 署名仕様・ペイロード仕様は公式サンプルに準拠している。

const crypto = require("crypto");
const {
  SecretsManagerClient,
  GetSecretValueCommand,
} = require("@aws-sdk/client-secrets-manager");

exports.handler = async (event) => {
  console.log("WebHook Executor Lambda invoked");
  console.log("CloudWatch Alarm event:", JSON.stringify(event, null, 2));

  // Secrets Manager から WebHook 認証情報を取得
  const secretArn = process.env.SECRET_ARN;
  if (!secretArn) {
    throw new Error("SECRET_ARN environment variable is not set");
  }

  const secretsClient = new SecretsManagerClient();
  const getSecretCommand = new GetSecretValueCommand({ SecretId: secretArn });

  let webhookUrl, webhookSecret;
  try {
    const secretResponse = await secretsClient.send(getSecretCommand);
    const secretData = JSON.parse(secretResponse.SecretString);
    webhookUrl = secretData.webhookUrl;
    webhookSecret = secretData.webhookSecret;

    if (!webhookUrl || !webhookSecret) {
      throw new Error("webhookUrl and webhookSecret must be present in the secret");
    }

    console.log("Successfully retrieved credentials from Secrets Manager");
  } catch (error) {
    console.error("Failed to retrieve secret from Secrets Manager:", error);
    throw error;
  }

  // CloudWatch アラームが直接 invoke した場合、アラーム情報は event.alarmData 配下に入る
  const alarmData = {
    alarmName: event.alarmData?.alarmName || "Unknown",
    state: event.alarmData?.state?.value || "ALARM",
    reason: event.alarmData?.state?.reason || "No reason provided",
    timestamp: event.time || new Date().toISOString(),
    region: event.region || process.env.AWS_REGION || "us-east-1",
    alarmArn: event.alarmArn || "Unknown",
  };

  // アラーム設定のメトリクスから namespace を取り出し、payload の service 名として使う
  let namespace = "AWS";
  if (
    event.alarmData?.configuration?.metrics &&
    event.alarmData.configuration.metrics.length > 0
  ) {
    const metric = event.alarmData.configuration.metrics[0];
    namespace = metric.metricStat?.metric?.namespace || "AWS";
  }

  const timestamp = new Date().toISOString();

  // DevOps Agent WebHook API 仕様に沿ったペイロード
  const payload = {
    eventType: "incident",
    incidentId: `alarm-${alarmData.alarmName}-${Math.floor(Date.now() / 1000)}`,
    action: "created",
    priority: alarmData.state === "ALARM" ? "HIGH" : "MEDIUM",
    title: alarmData.alarmName,
    description: `CloudWatch Alarm "${alarmData.alarmName}" has entered ${alarmData.state} state.\n\nReason: ${alarmData.reason}\nAlarm ARN: ${alarmData.alarmArn}\nRegion: ${alarmData.region}`,
    service: namespace,
    timestamp: timestamp,
    data: {
      metadata: {
        alarm_name: alarmData.alarmName,
        alarm_arn: alarmData.alarmArn,
        region: alarmData.region,
        state: alarmData.state,
        reason: alarmData.reason,
      },
    },
  };

  const payloadJson = JSON.stringify(payload);

  // HMAC-SHA256 署名を生成（署名対象は "timestamp:payload"）
  const signatureInput = `${timestamp}:${payloadJson}`;
  const hmac = crypto.createHmac("sha256", webhookSecret);
  hmac.update(signatureInput, "utf8");
  const signature = hmac.digest("base64");

  // HMAC 認証ヘッダ
  const headers = {
    "Content-Type": "application/json",
    "x-amzn-event-signature": signature,
    "x-amzn-event-timestamp": timestamp,
  };

  console.log("Sending webhook request:", {
    url: webhookUrl,
    headers: {
      "Content-Type": headers["Content-Type"],
      "x-amzn-event-timestamp": headers["x-amzn-event-timestamp"],
    },
    payloadSize: payloadJson.length,
  });

  try {
    // fetch は Node.js 18+ で利用可能
    const response = await fetch(webhookUrl, {
      method: "POST",
      headers: headers,
      body: payloadJson,
    });

    const responseBody = await response.text();

    console.log("WebHook response:", {
      statusCode: response.status,
      statusText: response.statusText,
      body: responseBody,
    });

    if (response.ok) {
      console.log("WebHook invoked successfully");
      return { statusCode: 200, body: "WebHook invoked successfully" };
    } else {
      console.error("WebHook request failed with non-2xx status:", response.status);
      return {
        statusCode: response.status,
        body: `WebHook request failed: ${response.statusText}`,
      };
    }
  } catch (error) {
    console.error("WebHook request failed:", error);
    throw error;
  }
};
