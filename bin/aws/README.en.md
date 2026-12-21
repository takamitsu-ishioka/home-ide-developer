# aws

Tools for operating AWS through CLI scripts rather than the web console.  
They hold no per-project values (domains, IPs, zone IDs, etc.); these are passed in as arguments.  

## Prerequisites

- Install AWS CLI v2 into `~/.local` (no sudo needed):  
  `curl -sSfLo awscliv2.zip https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip && unzip -q awscliv2.zip && ./aws/install -i ~/.local/aws-cli -b ~/.local/bin`  
- Keys go in `.env` (a human creates it from `.env.template`; `chmod 600`). The tools go through `aws_cli_run.sh` to pass the keys only to the aws process. `~/.aws` is not used  

## How to create the keys (done once by a human in the AWS console)

API keys cannot be created through the API, so this step alone is done in the console.  

1. Fill in `<END_DATE>` (e.g. 2027-01-31), `<REGION>` (e.g. ap-northeast-1), and `<HOSTED_ZONE_ID>` in `iam_policy_template.json`  
2. IAM → Create policy → paste into JSON  
3. IAM → Create user (without console access) → attach only the policy from step 1  
4. Create an access key for that user and write it into `.env`  
5. Verify with `aws_cli_run.sh sts get-caller-identity`  

Principles:  

- Grant only the permissions the work requires. Do not include IAM operations (so that the tools cannot expand their own permissions)  
- Put an expiry date (`aws:CurrentTime`) in the policy. Once the work is done, delete the keys and the user  
- Do not include destructive operations (deleting instances, deleting RDS, etc.). Add them when needed  

## Tools

| Tool | What it does | Side effects |
|---|---|---|
| aws_cli_run.sh | Runs a single aws command with the keys in `.env`. The foundation for the other tools | Depends on the command passed |
| aws_cost_monthly_get.sh | Actual costs by month and by service (Cost Explorer) | None (0.01 USD per call) |
| aws_ec2_ubuntu_ami_get.sh | Image ID of Canonical's latest Ubuntu | None |
| aws_ec2_key_import.sh | Registers an SSH public key as an EC2 key pair (idempotent) | Registers a key pair |
| aws_ec2_security_group_create.sh | Creates an empty security group (idempotent) | Creates a group |
| aws_ec2_ingress_allow.sh | Adds one TCP ingress rule to a security group (idempotent) | Adds a rule |
| aws_ec2_instance_create.sh | Creates one instance (idempotent by Name, IMDSv2, gp3). `--dry-run` is a trial run on the AWS side | Launches an instance (incurs costs) |
| aws_ec2_address_attach.sh | Gives an instance a fixed IPv4 (Elastic IP) (idempotent by Name) | Allocates an address (incurs costs until released, even after the instance is gone) |
| aws_route53_record_upsert.sh | Creates or replaces one Route 53 record (A, AAAA, CNAME, TXT; idempotent) | Changes DNS |
