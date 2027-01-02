# Route53 ドメイン設定と HTTPS 対応 設計書

日付: 2027-01-02 / ステータス: 実装済み

## 目的と背景（Why）
今の学習用環境は、ALB の DNS 名に HTTP でアクセスするだけ。本番と同じ形の「独自ドメイン + HTTPS」を、
Floci 上で Terraform を使って学ぶ。ドメインは `example.com`（Floci はドメインの所有を必要としない）。

## ゴール
- Route53 のホストゾーン `example.com` と、`app.example.com` を ALB に向けるエイリアスレコードを作る。
- ACM で `app.example.com` の証明書を発行する（DNS 検証）。
- ALB は 443 で HTTPS を受け、80 は 443 へ 301 リダイレクトする。
- `curl`（`--cacert` と `--resolve`）と `dig` で確認できる。

## 非ゴール
- ブラウザで鍵マークを確認すること（`/etc/hosts` の変更や認証局の信頼登録はしない）。
- 実 AWS へのデプロイ、ドメインの購入、ALB とタスクの間の HTTPS 化。

## アンチゴール
- `curl -k` のように証明書の確認を省いて「動いた」とすること。
- Floci 専用の書き方で、実 AWS では意味が変わるコードを書くこと。

## 制約と前提
- `floci/floci:2.8.0` に固定する。2.3.0 は ALB の 443 が平文の HTTP になり、Route53 のレコードに DNS で答えなかった。
- `FLOCI_TLS_ENABLED=true` と `FLOCI_TLS_HTTPS_PORT=0` の両方が必要（後者は ALB に 443 番を譲る）。
- Floci は DNS 検証レコードを確認せずに証明書を発行する。**レコードの誤りは Floci では検出できない。**
- 証明書は Floci 独自の認証局が署名する。認証局の証明書は `http://localhost:4566/_floci/ca.pem` から取る。

## アプローチ（検討した案）
- **A: `modules/dns`（ゾーン・証明書・検証）を新設し、`alb` に HTTPS とレコードを足す（採用）** —
  証明書は ALB より長生きするので分ける価値がある。既存の「部品 + テスト」の形に合う。
- B: すべて `alb` モジュールに入れる — ファイルは少ないが、ドメイン管理と負荷分散が混ざる。
- C: `envs/local/main.tf` に直接書く — 一番短いが、モジュール単位のテストができない。

採用案は私（Claude）の判断。レビューで変えてよい。

## 構成
```
client ──DNS──> Route53: app.example.com (A エイリアス) ──> ALB
client ──:80───> ALB ── 301 ──> https://app.example.com:443
client ──:443──> ALB（ACM 証明書で TLS 終端）── HTTP :80 ──> ECS (nginx)
```

| 場所 | 変更 |
|---|---|
| `modules/dns`（新規） | ホストゾーン、ACM 証明書、検証レコード、検証完了待ち |
| `modules/alb` | SG に 443、HTTPS リスナー、80 をリダイレクトに変更、エイリアスレコード |
| `envs/local` | `dns` の組み込み、provider に `route53` と `acm`、出力 `app_url` |
| `compose.yaml` | 版の固定、TLS の設定、`127.0.0.1:443:443`、`127.0.0.1:15353:53/udp` |
| `mise.toml` | 確認用タスク `https:check` |

ecspresso の定義は変えない（ターゲットグループはそのまま）。

## 確認方法
- `dig @127.0.0.1 -p 15353 app.example.com A` が A レコードを返す。返る IP は Floci コンテナのもので、`127.0.0.1` ではない。
- `curl --cacert floci-root-ca.pem --resolve app.example.com:443:127.0.0.1 https://app.example.com/` が 200。
- `http://app.example.com:8080/`（ホストの 8080 = ALB の 80）が 301 で HTTPS の URL を返す。

## 私の判断（確認してください）
- DNS の公開ポートは 15353（5353 は macOS の mDNS が使う）。
- 確認用の `mise run https:check` を追加する。
- TLS ポリシーは `ELBSecurityPolicy-TLS13-1-2-2021-06`。
- `floci-root-ca.pem` は Git に入れない。

## ビルダーに任せる部分
タグ、コメントの文章、README の構成。
