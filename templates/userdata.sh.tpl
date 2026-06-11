#!/usr/bin/env bash
set -euxo pipefail

# Rendered by Terraform templatefile(). Shell-runtime vars use the escaped
# dollar-brace form; Terraform-injected values use the bare dollar-brace form.
# Kept in sync with the CloudFormation copy at
# https://update.getatum.com/cfn/atum-runner-v1.yaml — edit both.

SECRET_ARN="${secret_arn}"
AWS_REGION="${aws_region}"
RUNNER_RUNTIME="${runner_runtime}"
RUNNER_ID="${runner_id}"
API_BASE_URL="${api_base_url}"

ATUM_USER="atum"
ATUM_HOME="/home/$${ATUM_USER}"
ENV_DIR="/etc/atum-runner"
ENV_FILE="$${ENV_DIR}/runner.env"
INSTALL_URL="https://update.getatum.com/cli/install.sh"

log() { echo "atum-userdata: $*"; }

log "installing base packages"
dnf -y update || true
dnf -y install tar gzip jq awscli || dnf -y install tar gzip jq

curl -fsSL https://rpm.nodesource.com/setup_24.x | bash -
dnf -y install nodejs
node --version

if [ "$${RUNNER_RUNTIME}" = "docker" ]; then
  log "installing docker (runner_runtime=docker)"
  dnf -y install docker
  systemctl enable --now docker
  usermod -aG docker "$${ATUM_USER}" 2>/dev/null || true
fi

if ! id "$${ATUM_USER}" >/dev/null 2>&1; then
  log "creating system user $${ATUM_USER}"
  useradd --create-home --shell /bin/bash "$${ATUM_USER}"
fi

log "fetching credentials from Secrets Manager: $${SECRET_ARN}"
SECRET_JSON="$(aws secretsmanager get-secret-value \
  --secret-id "$${SECRET_ARN}" \
  --region "$${AWS_REGION}" \
  --query SecretString --output text)"

ATUM_TENANT="$(echo "$${SECRET_JSON}" | jq -r '.ATUM_TENANT')"
ATUM_API_KEY_ID="$(echo "$${SECRET_JSON}" | jq -r '.ATUM_API_KEY_ID')"
ATUM_API_KEY="$(echo "$${SECRET_JSON}" | jq -r '.ATUM_API_KEY')"

if [ -z "$${ATUM_TENANT}" ] || [ "$${ATUM_TENANT}" = "null" ] \
  || [ -z "$${ATUM_API_KEY_ID}" ] || [ "$${ATUM_API_KEY_ID}" = "null" ] \
  || [ -z "$${ATUM_API_KEY}" ] || [ "$${ATUM_API_KEY}" = "null" ]; then
  log "FATAL: secret missing one of ATUM_TENANT / ATUM_API_KEY_ID / ATUM_API_KEY"
  exit 1
fi

log "writing $${ENV_FILE}"
mkdir -p "$${ENV_DIR}"
umask 077
cat > "$${ENV_FILE}" <<ENVEOF
ATUM_TENANT=$${ATUM_TENANT}
ATUM_API_KEY_ID=$${ATUM_API_KEY_ID}
ATUM_API_KEY=$${ATUM_API_KEY}
ATUM_RUNNER_RUNTIME=$${RUNNER_RUNTIME}
ENVEOF
if [ -n "$${RUNNER_ID}" ]; then
  echo "ATUM_RUNNER_ID=$${RUNNER_ID}" >> "$${ENV_FILE}"
fi
if [ -n "$${API_BASE_URL}" ]; then
  echo "ATUM_API_BASE=$${API_BASE_URL}" >> "$${ENV_FILE}"
fi
chown root:"$${ATUM_USER}" "$${ENV_FILE}"
chmod 0640 "$${ENV_FILE}"

log "running official installer as $${ATUM_USER}"
sudo -u "$${ATUM_USER}" \
  ATUM_TENANT="$${ATUM_TENANT}" \
  ATUM_API_KEY_ID="$${ATUM_API_KEY_ID}" \
  ATUM_API_KEY="$${ATUM_API_KEY}" \
  HOME="$${ATUM_HOME}" \
  bash -c "curl -fsSL '$${INSTALL_URL}' | bash"

ATUM_BIN="$${ATUM_HOME}/.local/bin/atum"
if [ ! -x "$${ATUM_BIN}" ] && [ -x /usr/local/bin/atum ]; then
  ATUM_BIN="/usr/local/bin/atum"
fi
log "atum launcher: $${ATUM_BIN}"

log "installing atum-runner.service"
SUPP_GROUPS_LINE=""
if [ "$${RUNNER_RUNTIME}" = "docker" ]; then
  SUPP_GROUPS_LINE="SupplementaryGroups=docker"
fi
cat > /etc/systemd/system/atum-runner.service <<UNITEOF
[Unit]
Description=Atum CLI runner daemon (atum runner)
Documentation=https://raw.githubusercontent.com/LightHeart-Ventures/atum_cli/main/README.md
After=network-online.target docker.service
Wants=network-online.target

[Service]
Type=simple
User=$${ATUM_USER}
Group=$${ATUM_USER}
$${SUPP_GROUPS_LINE}
EnvironmentFile=$${ENV_FILE}
Environment=HOME=$${ATUM_HOME}
WorkingDirectory=$${ATUM_HOME}
ExecStart=$${ATUM_BIN} runner --runtime $${RUNNER_RUNTIME}
Restart=always
RestartSec=10
TimeoutStopSec=120
KillSignal=SIGTERM

[Install]
WantedBy=multi-user.target
UNITEOF

systemctl daemon-reload
systemctl enable atum-runner.service
systemctl start atum-runner.service
log "atum-runner.service started"
