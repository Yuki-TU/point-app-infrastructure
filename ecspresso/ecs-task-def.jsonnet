// タスク定義: 「どのイメージを、どのくらいの CPU/メモリで、どんな設定で動かすか」。
local tfstate = std.native('tfstate');
local env = std.native('env');

// デプロイするイメージのタグ。ECR は IMMUTABLE（上書き不可）なので、版を変えるときはタグも変える。
// 例: IMAGE_TAG=1.27-alpine mise run ecs:deploy
local imageTag = env('IMAGE_TAG', '1.27-alpine');
local dbSecret = tfstate('output.db_secret_arn');

{
  family: 'point-app-local',
  requiresCompatibilities: ['FARGATE'],
  networkMode: 'awsvpc',  // Fargate は必須。タスクごとに専用の IP が付く
  cpu: '256',  // 0.25 vCPU
  memory: '512',  // MB。Fargate は CPU との組み合わせが決まっている
  executionRoleArn: tfstate('output.execution_role_arn'),

  containerDefinitions: [
    {
      name: 'nginx',
      image: '%s:%s' % [tfstate('output.ecr_repository_url'), imageTag],
      essential: true,
      // awsvpc では hostPort は containerPort と同じ値にする決まり。明示しておくと ecspresso の差分も出ない。
      portMappings: [{ containerPort: 80, hostPort: 80, protocol: 'tcp' }],

      environment: [
        { name: 'DB_NAME', value: 'point_app' },
      ],
      // Secrets Manager の値を、環境変数としてコンテナに渡す。形式は "<Secret の ARN>:<JSON のキー>::"。
      // nginx 自身は DB を使わないが、実アプリでの渡し方を学ぶための例（既存の taskdef.json と同じ形）。
      secrets: [
        { name: 'DB_HOST', valueFrom: dbSecret + ':host::' },
        { name: 'DB_PORT', valueFrom: dbSecret + ':port::' },
        { name: 'DB_USER', valueFrom: dbSecret + ':username::' },
        { name: 'DB_PASSWORD', valueFrom: dbSecret + ':password::' },
      ],

      // ログを CloudWatch Logs に送る。
      logConfiguration: {
        logDriver: 'awslogs',
        options: {
          'awslogs-group': tfstate('output.log_group_name'),
          'awslogs-region': 'ap-northeast-1',
          'awslogs-stream-prefix': 'nginx',
        },
      },
    },
  ],
}
