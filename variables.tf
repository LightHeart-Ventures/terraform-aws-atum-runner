variable "tenant_id" {
  type        = string
  description = "Atum tenant ID (ATUM_TENANT, e.g. t_xxx)."

  validation {
    condition     = length(var.tenant_id) > 0
    error_message = "tenant_id must not be empty."
  }
}

variable "api_key_id" {
  type        = string
  description = "Atum API key ID (ATUM_API_KEY_ID)."
  sensitive   = true

  validation {
    condition     = length(var.api_key_id) > 0
    error_message = "api_key_id must not be empty."
  }
}

variable "api_key" {
  type        = string
  description = "Atum API key secret (ATUM_API_KEY)."
  sensitive   = true

  validation {
    condition     = length(var.api_key) > 0
    error_message = "api_key must not be empty."
  }
}

variable "runner_id" {
  type        = string
  description = "Atum runner ID this host registers as (ATUM_RUNNER_ID). Informational tag/label; the ATUM_* key triplet is what authenticates."
  default     = ""
}

variable "api_base_url" {
  type        = string
  description = "Atum API base URL (ATUM_API_BASE). Leave blank to use the CLI default (https://api.getatum.com)."
  default     = ""
}

variable "instance_type" {
  type        = string
  description = "EC2 instance type for the runner host."
  default     = "t3.small"
}

variable "vpc_id" {
  type        = string
  description = "Existing VPC to launch the runner into."
}

variable "subnet_id" {
  type        = string
  description = "Existing subnet (in vpc_id) with outbound internet access (IGW or NAT)."
}

variable "runner_runtime" {
  type        = string
  description = "Substrate for dispatched runs. 'docker' installs a real Docker daemon on the instance; 'host' runs directly on the host."
  default     = "docker"

  validation {
    condition     = contains(["host", "docker"], var.runner_runtime)
    error_message = "runner_runtime must be either 'host' or 'docker'."
  }
}

variable "key_name" {
  type        = string
  description = "Optional EC2 key pair for SSH debugging. Leave blank for no key pair (recommended)."
  default     = ""
}

variable "ami_id" {
  type        = string
  description = "AMI for the runner. Leave blank to resolve the latest Amazon Linux 2023 x86_64 AMI via the SSM public parameter."
  default     = ""
}

variable "name" {
  type        = string
  description = "Name prefix applied to created resources (Name tag, secret name)."
  default     = "atum-runner"
}

variable "tags" {
  type        = map(string)
  description = "Additional tags to apply to all created resources."
  default     = {}
}
