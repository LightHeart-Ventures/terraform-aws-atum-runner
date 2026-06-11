###############################################################################
# terraform-aws-atum-runner
#
# Single EC2 instance running `atum runner` via systemd. 1:1 HCL port of the
# CloudFormation template at https://update.getatum.com/cfn/atum-runner-v1.yaml
# (FR-821 / FR-855). The ATUM_* triplet (tenant + api_key_id + api_key) is
# stored in Secrets Manager and fetched at boot via an instance-profile role
# scoped to that one secret, so the API key never lands in plaintext user-data
# or instance metadata. Egress-only security group (the runner long-polls
# outbound; no inbound ports).
###############################################################################

data "aws_region" "current" {}

# Resolve the latest Amazon Linux 2023 x86_64 AMI from the SSM public parameter
# unless an explicit ami_id is supplied.
data "aws_ssm_parameter" "al2023" {
  count = var.ami_id == "" ? 1 : 0
  name  = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

locals {
  ami_id = var.ami_id != "" ? var.ami_id : data.aws_ssm_parameter.al2023[0].value

  base_tags = merge(
    {
      "atum:component" = "runner"
      Name             = var.name
    },
    var.tags,
  )

  secret_payload = jsonencode({
    ATUM_TENANT     = var.tenant_id
    ATUM_API_KEY_ID = var.api_key_id
    ATUM_API_KEY    = var.api_key
  })

  user_data = templatefile("${path.module}/templates/userdata.sh.tpl", {
    secret_arn     = aws_secretsmanager_secret.runner.arn
    aws_region     = data.aws_region.current.name
    runner_runtime = var.runner_runtime
    runner_id      = var.runner_id
    api_base_url   = var.api_base_url
  })
}

###############################################################################
# Secrets Manager — ATUM_* triplet
###############################################################################

resource "aws_secretsmanager_secret" "runner" {
  name_prefix = "${var.name}-"
  description = "Atum runner credentials (ATUM_*) for ${var.name}"
  tags        = local.base_tags
}

resource "aws_secretsmanager_secret_version" "runner" {
  secret_id     = aws_secretsmanager_secret.runner.id
  secret_string = local.secret_payload
}

###############################################################################
# IAM role + instance profile (SSM core + scoped GetSecretValue)
###############################################################################

data "aws_iam_policy_document" "assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "runner" {
  name_prefix        = "${var.name}-"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json
  tags               = local.base_tags
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.runner.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "read_secret" {
  statement {
    sid       = "ReadRunnerSecret"
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.runner.arn]
  }
}

resource "aws_iam_role_policy" "read_secret" {
  name_prefix = "read-runner-secret-"
  role        = aws_iam_role.runner.id
  policy      = data.aws_iam_policy_document.read_secret.json
}

resource "aws_iam_instance_profile" "runner" {
  name_prefix = "${var.name}-"
  role        = aws_iam_role.runner.name
  tags        = local.base_tags
}

###############################################################################
# Egress-only security group (long-poll outbound; no inbound ports)
###############################################################################

resource "aws_security_group" "runner" {
  name_prefix = "${var.name}-"
  description = "atum runner - egress only (long-poll outbound; no inbound ports)"
  vpc_id      = var.vpc_id

  egress {
    description = "All outbound (HTTPS to Atum platform, package mirrors, GitHub raw)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = local.base_tags

  lifecycle {
    create_before_destroy = true
  }
}

###############################################################################
# EC2 instance
###############################################################################

resource "aws_instance" "runner" {
  ami                    = local.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [aws_security_group.runner.id]
  iam_instance_profile   = aws_iam_instance_profile.runner.name
  key_name               = var.key_name != "" ? var.key_name : null

  user_data = local.user_data

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_size           = 30
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  tags = local.base_tags

  depends_on = [aws_secretsmanager_secret_version.runner]
}
