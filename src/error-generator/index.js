// Error Generator Lambda Function
// 検証用にわざと失敗する関数。例外を throw して CloudWatch の Errors メトリクスを
// インクリメントし、アラーム発火 → webhook-executor 起動 → DevOps Agent 調査、の流れを再現する。
exports.handler = async (event) => {
  console.log("Error Generator Lambda invoked");
  console.log("event:", JSON.stringify(event));

  // 本番障害を模した意図的な失敗。この例外でログにスタックトレースが残り、
  // Errors メトリクスが立つ。DevOps Agent はこのログ/メトリクスを調査対象にする。
  throw new Error(
    "Intentional failure: simulated production incident for AWS DevOps Agent demo"
  );
};
