#!/bin/bash
# SIS2 setup script for ShopWave
# Creates groups, users, directories, permissions, sudoers rules, and SSH keys

set -e

echo "===> Creating groups"
sudo groupadd -f admin
sudo groupadd -f developer
sudo groupadd -f auditor
sudo groupadd -f automation
sudo groupadd -f postgres
sudo groupadd -f redis
sudo groupadd -f celery
sudo groupadd -f nginx
sudo groupadd -f django_app
sudo groupadd -f frontend

echo "===> Creating users"
id -u admin_user   &>/dev/null || sudo useradd -m -g admin admin_user
id -u dev_user     &>/dev/null || sudo useradd -m -g developer dev_user
id -u audit_user   &>/dev/null || sudo useradd -m -g auditor  audit_user
id -u auto_user    &>/dev/null || sudo useradd -m -g automation auto_user

id -u postgres     &>/dev/null || sudo useradd -r -g postgres postgres
id -u redis        &>/dev/null || sudo useradd -r -g redis    redis
id -u celery       &>/dev/null || sudo useradd -r -g celery   celery
id -u nginx        &>/dev/null || sudo useradd -r -g nginx    nginx
id -u django       &>/dev/null || sudo useradd -r -g django_app django
id -u frontend     &>/dev/null || sudo useradd -r -g frontend frontend

echo "===> Ensuring directories and basic permissions"
# Configs
sudo mkdir -p /opt/shopwave/config
sudo chown django:developer /opt/shopwave/config
sudo chmod 750 /opt/shopwave/config
sudo touch /opt/shopwave/config/.env
sudo chown django:developer /opt/shopwave/config/.env
sudo chmod 640 /opt/shopwave/config/.env

# Logs
sudo mkdir -p /var/log/shopwave
sudo chown admin_user:auditor /var/log/shopwave
sudo chmod 750 /var/log/shopwave

# Database (placeholder until PostgreSQL is installed)
sudo mkdir -p /var/lib/postgresql
sudo chown postgres:postgres /var/lib/postgresql
sudo chmod 700 /var/lib/postgresql

# Redis (placeholder until Redis is installed)
sudo mkdir -p /var/lib/redis
sudo chown redis:redis /var/lib/redis
sudo chmod 700 /var/lib/redis

# Nginx (dir exists after installation, but too ensure structure)
sudo mkdir -p /etc/nginx/sites-available
sudo chown -R nginx:nginx /etc/nginx
sudo chmod 755 /etc/nginx /etc/nginx/sites-available

echo "===> Add current user to developer group for config access"
if id Askar &>/dev/null; then
  sudo usermod -aG developer Askar || true
fi

echo "===> Writing sudoers rules"
SUDOERS_FILE="/etc/sudoers.d/shopwave"
sudo bash -c "cat > $SUDOERS_FILE" <<'EOF'
# ShopWave SIS2 sudoers
# admin_user: full sudo
# dev_user:   restart/status only for 'shopwave' service (no password)
# auto_user:  allowed to run deploy script (no password)
admin_user   ALL=(ALL) ALL
dev_user     ALL=(ALL) NOPASSWD:/bin/systemctl restart shopwave, /bin/systemctl status shopwave
auto_user    ALL=(ALL) NOPASSWD:/opt/shopwave/automation/deploy.sh
EOF
sudo chmod 440 "$SUDOERS_FILE"

# Create the automation script path so sudoers points to a real file (optional placeholder)
sudo mkdir -p /opt/shopwave/automation
sudo touch /opt/shopwave/automation/deploy.sh
sudo chown auto_user:automation /opt/shopwave/automation /opt/shopwave/automation/deploy.sh
sudo chmod 750 /opt/shopwave/automation
sudo chmod 750 /opt/shopwave/automation/deploy.sh

echo "===> SSH key setup for automation user (creates if missing)"
sudo -u auto_user mkdir -p ~auto_user/.ssh
sudo -u auto_user chmod 700 ~auto_user/.ssh
if [ ! -f ~auto_user/.ssh/id_rsa ]; then
  sudo -u auto_user ssh-keygen -t rsa -b 4096 -C "auto_user@shopwave" -f ~auto_user/.ssh/id_rsa -N ""
fi
sudo -u auto_user touch ~auto_user/.ssh/authorized_keys
sudo -u auto_user chmod 600 ~auto_user/.ssh/authorized_keys

echo "===> Quick verification (optional)"
echo "Users:"
id admin_user || true
id dev_user || true
id audit_user || true
id auto_user || true
id django || true
id postgres || true
id redis || true
id nginx || true
id frontend || true

echo "Directories:"
ls -ld /opt/shopwave/config /var/log/shopwave /var/lib/postgresql /var/lib/redis /etc/nginx/sites-available || true
ls -l  /opt/shopwave/config/.env || true

echo "Sudoers for dev_user:"
sudo -l -U dev_user || true

echo "SSH test (local, should print OK):"
sudo -u auto_user ssh -o StrictHostKeyChecking=no auto_user@localhost "echo OK" || true

echo "===> SIS2 setup complete."
