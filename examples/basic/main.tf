terraform {
  required_version = ">= 1.3.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "tenant_id" {
  type = string
}

variable "runner_id" {
  type    = string
  default = ""
}

# Supply these out-of-band — never commit secret values.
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
  source = "../../"

  tenant_id  = var.tenant_id
  api_key_id = var.atum_api_key_id
  api_key    = var.atum_api_key
  runner_id  = var.runner_id

  vpc_id    = var.vpc_id
  subnet_id = var.subnet_id

  instance_type  = "t3.small"
  runner_runtime = "docker"
}

output "instance_id" {
  value = module.atum_runner.instance_id
}

output "secret_arn" {
  value = module.atum_runner.secret_arn
}

output "security_group_id" {
  value = module.atum_runner.security_group_id
}

output "runner_service_name" {
  value = module.atum_runner.runner_service_name
}
