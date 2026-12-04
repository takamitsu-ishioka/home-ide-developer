# aws

A tool for operating AWS through CLI scripts instead of the web console.  
It holds no per-project values (domain, IP, zone ID, etc.); it receives them as arguments.  

## Prerequisites

- Install AWS CLI v2 into `~/.local` (no sudo required):  
  `curl -sSfLo awscliv2.zip https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip && unzip -q awscliv2.zip && ./aws/install -i ~/.local/aws-cli -b ~/.local/bin`  
- The keys go in `.env` (a human creates it from `.env.template`. `chmod 600`). The tools pass the keys only to the aws process, via `aws_cli_run.sh`. `~/.aws` is not used  

## How to create the keys (a human does this only once, in the AWS console)

API keys cannot be created through the API, so this step alone is done in the console.  

1. Fill in `<END_DATE>` (e.g., 2027-01-31), `<REGION>` (e.g., ap-northeast-1), and `<HOSTED_ZONE_ID>` in `iam_policy_template.json`  
2. IAM → Create policy → paste it into JSON  
3. IAM → Create user (no console access) → attach only the policy from step 1  
4. Create an access key for that user and write it in `.env`  
5. Verify with `aws_cli_run.sh sts get-caller-identity`  

Principles:  

- Grant only the permissions the job needs. Do not include IAM operations (so that the tools cannot expand their own permissions)  
- Put an expiry date (`aws:CurrentTime`) in the policy. Delete the key and the user once the job is done  
- Do not include destructive operations (deleting instances, deleting RDS, etc.). Add them when needed  

## Tools

| Tool | What it does | Side effects |
|---|---|---|
| aws_cli_run.sh | Runs a single aws command with the keys in `.env`. The foundation for the other tools | Depends on the command passed |
| aws_cost_monthly_get.sh | Actual costs by month and by service (Cost Explorer) | None (0.01 dollars per call) |
