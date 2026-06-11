# terraform-aws-atum-runner

Terraform module that provisions a single EC2 instance running the [Atum](https://getatum.com)
CLI runner (`atum runner`) as a systemd service. It is a 1:1 port of the
maintained CloudFormation template at
`https://update.getatum.com/cfn/atum-runner-v1.yaml` (FR-821 / FR-855).

The module creates exactly five resources:

1. A **Secrets Manager secret** holding the `ATUM_*` credential triplet as JSON.
2. An **IAM role** with `AmazonSSMManagedInstanceCore` plus a `GetSecretValue`
   policy scoped to that one secret.
3. An **IAM instance profile** for the role.
4. An **egress-only security group** (the runner long-polls outbound; no inbound
   ports are opened).
5. An **EC2 instance** (Amazon Linux 2023 x86_64, IMDSv2 required, 30 GiB
   encrypted gp3 root) whose user-data installs Node 24 + optional Docker,
   fetches the secret at boot, writes `/etc/atum-runner/runner.env`, and installs
   the `atum-runner.service` systemd unit.

The API key never lands in plaintext user-data or instance metadata — it is read
from Secrets Manager at boot via the instance-profile role.

## Authentication contract

The `atum` CLI runner authenticates with **three** credentials, all required:

| Credential        | Variable     | Env var on the host |
| ----------------- | ------------ | ------------------- |
| Tenant ID         | `tenant_id`  | `ATUM_TENANT`       |
| API key ID        | `api_key_id` | `ATUM_API_KEY_ID`   |
| API key (secret)  | `api_key`    | `ATUM_API_KEY`      |

`runner_id` is **not** an authentication credential — it is an informational
label exported as `ATUM_RUNNER_ID`. Supplying only `runner_id` will not let the
host authenticate.

## Usage

```hcl
provider "aws" {
  region = "us-east-1"
}

# Supply secret values out-of-band — never commit them.
#   export TF_VAR_atum_api_key_id=...
#   export TF_VAR_atum_api_key=...
variable "atum_api_key_id" {
  type      = string
  sensitive = true
}

variable "atum_api_key" {
  type      = string
  sensitive = true
}

module "atum_runner" {
  source  = "lightheart-ventures/atum-runner/aws"
  version = "~> 1.0"

  tenant_id  = "t_xxx"
  api_key_id = var.atum_api_key_id
  api_key    = var.atum_api_key
  runner_id  = "r_xxx"

  vpc_id    = "vpc-0123456789abcdef0"
  subnet_id = "subnet-0123456789abcdef0"

  instance_type  = "t3.small"
  runner_runtime = "docker"
}
```

A runnable example lives in [`examples/basic`](./examples/basic).

## Inputs

| Name             | Description                                                                                  | Type          | Default        | Required |
| ---------------- | -------------------------------------------------------------------------------------------- | ------------- | -------------- | :------: |
| `tenant_id`      | Atum tenant ID (`ATUM_TENANT`, e.g. `t_xxx`).                                                 | `string`      | n/a            |   yes    |
| `api_key_id`     | Atum API key ID (`ATUM_API_KEY_ID`). **Sensitive.**                                           | `string`      | n/a            |   yes    |
| `api_key`        | Atum API key secret (`ATUM_API_KEY`). **Sensitive.**                                          | `string`      | n/a            |   yes    |
| `vpc_id`         | Existing VPC to launch the runner into.                                                       | `string`      | n/a            |   yes    |
| `subnet_id`      | Existing subnet (in `vpc_id`) with outbound internet access.                                  | `string`      | n/a            |   yes    |
| `runner_id`      | Runner ID label, exported as `ATUM_RUNNER_ID`. Does not authenticate.                         | `string`      | `""`           |    no    |
| `api_base_url`   | Atum API base URL (`ATUM_API_BASE`). Blank uses the CLI default.                              | `string`      | `""`           |    no    |
| `instance_type`  | EC2 instance type for the runner host.                                                        | `string`      | `"t3.small"`   |    no    |
| `runner_runtime` | Dispatch substrate: `docker` (installs a Docker daemon) or `host`.                            | `string`      | `"docker"`     |    no    |
| `key_name`       | Optional EC2 key pair for SSH debugging. Blank = no key pair (recommended).                   | `string`      | `""`           |    no    |
| `ami_id`         | AMI for the runner. Blank resolves the latest AL2023 x86_64 AMI via the SSM public parameter. | `string`      | `""`           |    no    |
| `name`           | Name prefix applied to created resources.                                                     | `string`      | `"atum-runner"`|    no    |
| `tags`           | Additional tags applied to all created resources.                                             | `map(string)` | `{}`           |    no    |

The AWS region is inherited from the provider; there is no `region` input.

## Outputs

| Name                  | Description                                                       |
| --------------------- | ---------------------------------------------------------------- |
| `instance_id`         | EC2 instance ID of the atum runner host.                         |
| `runner_service_name` | systemd unit running the runner daemon (`atum-runner.service`).  |
| `secret_arn`          | ARN of the Secrets Manager secret holding the `ATUM_*` triplet.  |
| `security_group_id`   | ID of the egress-only security group attached to the runner.     |

## Requirements

| Name      | Version    |
| --------- | ---------- |
| terraform | `>= 1.3.0` |
| aws       | `~> 5.0`   |
