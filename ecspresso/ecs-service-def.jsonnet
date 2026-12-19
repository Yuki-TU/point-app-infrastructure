// ECS サービスの定義: 「タスクを何個、どこで、どう動かし続けるか」。
local tfstate = std.native('tfstate');

{
  desiredCount: 1,  // 起動しておくタスク数。増やすと ALB が振り分ける
  launchType: 'FARGATE',
  // Fargate のプラットフォーム版。LATEST だと実際の版（1.4.0）と表記が食い違い、diff に出続けるため明示する。
  platformVersion: '1.4.0',
  propagateTags: 'NONE',
  schedulingStrategy: 'REPLICA',

  // ALB のターゲットグループと結び付ける。containerName / containerPort はタスク定義と一致させる。
  loadBalancers: [
    {
      containerName: 'nginx',
      containerPort: 80,
      targetGroupArn: tfstate('output.target_group_arn'),
    },
  ],
  // 起動直後のヘルスチェック失敗でタスクを落とさないための猶予（秒）。
  healthCheckGracePeriodSeconds: 30,

  networkConfiguration: {
    awsvpcConfiguration: {
      // プライベートサブネットに置き、パブリック IP は付けない（外から直接届かない）。
      subnets: tfstate('output.private_app_subnet_ids'),
      securityGroups: [tfstate('output.task_security_group_id')],
      assignPublicIp: 'DISABLED',
    },
  },

  // デプロイが失敗したら自動で前の版に戻す（サーキットブレーカー）。
  deploymentConfiguration: {
    deploymentCircuitBreaker: { enable: true, rollback: true },
    maximumPercent: 200,
    minimumHealthyPercent: 100,
  },
}
