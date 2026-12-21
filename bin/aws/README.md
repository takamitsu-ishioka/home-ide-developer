# aws

AWS を画面ではなく CLI のスクリプトで操作する道具。  
案件ごとの値（ドメイン、IP、ゾーン ID など）は持たず、引数で受け取る。  

## 前提

- AWS CLI v2 を `~/.local` に入れる（sudo 不要）:  
  `curl -sSfLo awscliv2.zip https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip && unzip -q awscliv2.zip && ./aws/install -i ~/.local/aws-cli -b ~/.local/bin`  
- 鍵は `.env`（`.env.template` からヒトが作る。`chmod 600`）。道具は `aws_cli_run.sh` を通して鍵を aws の process にだけ渡す。`~/.aws` は使わない  

## 鍵の作り方（ヒトが AWS の画面で 1 回だけ）

API の鍵は API では作れないので、ここだけは画面で行う。  

1. `iam_policy_template.json` の `<END_DATE>`（例: 2027-01-31）、`<REGION>`（例: ap-northeast-1）、`<HOSTED_ZONE_ID>` を埋める  
2. IAM → ポリシーの作成 → JSON に貼る  
3. IAM → ユーザーの作成（コンソールへのアクセスは無し）→ 1 のポリシーだけを付ける  
4. そのユーザーのアクセスキーを作り、`.env` に書く  
5. `aws_cli_run.sh sts get-caller-identity` で確かめる  

方針:  

- 権限は仕事に要るものだけ。IAM の操作は入れない（道具が自分の権限を広げられないように）  
- ポリシーに期限（`aws:CurrentTime`）を入れる。仕事が済んだら鍵とユーザーを消す  
- 消す操作（インスタンスの削除、RDS の削除など）は入れない。要るときに足す  

## 道具

| 道具 | 何をするか | 副作用 |
|---|---|---|
| aws_cli_run.sh | `.env` の鍵で aws のコマンドを 1 つ実行する。ほかの道具の土台 | 渡したコマンド次第 |
| aws_cost_monthly_get.sh | 月ごと・サービスごとの実際の費用（Cost Explorer） | 無し（1 回 0.01 ドル） |
| aws_ec2_ubuntu_ami_get.sh | Canonical の最新の Ubuntu のイメージ ID | 無し |
| aws_ec2_key_import.sh | SSH の公開鍵を EC2 の鍵ペアとして登録（冪等） | 鍵ペアの登録 |
| aws_ec2_security_group_create.sh | 空のセキュリティグループを作る（冪等） | グループの作成 |
| aws_ec2_ingress_allow.sh | セキュリティグループに TCP の受け入れを 1 つ足す（冪等） | 規則の追加 |
| aws_ec2_instance_create.sh | インスタンスを 1 台作る（Name で冪等、IMDSv2、gp3）。`--dry-run` は AWS 側の試行 | 起動（費用が発生） |
| aws_ec2_address_attach.sh | インスタンスに固定の IPv4（Elastic IP）を付ける（Name で冪等） | 割り当て（費用が発生。インスタンスを消しても解放するまで続く） |
| aws_route53_record_upsert.sh | Route 53 のレコードを 1 つ作るか置き換える（A・AAAA・CNAME・TXT、冪等） | DNS の変更 |
