#!/usr/bin/env bash
# SPDX-FileCopyrightText: Euro-Office contributors
# SPDX-License-Identifier: AGPL-3.0-only
#
# Bare-metal Ubuntu/Debian (24.04+) installer for AloneOffice (no Docker, no ReCasaOS).
# Prerequisites: git clone with submodules, plus Euro-Office x2t/sdkjs binaries or an extracted
# /var/www/euro-office/documentserver runtime tree.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALL_ROOT="${ALONEOFFICE_ROOT:-/var/www/euro-office/documentserver}"
CONFIG_DIR="${ALONEOFFICE_CONFIG_DIR:-/etc/euro-office/documentserver}"
LOG_DIR="/var/log/euro-office/documentserver"
DATA_DIR="/var/lib/euro-office/documentserver"
PORT="${ALONEOFFICE_PORT:-8080}"
WOPI_FRAME_ANCESTORS="${WOPI_FRAME_ANCESTORS:-}"
WOPI_HOST="${WOPI_HOST:-}"
JWT_ENABLED="${JWT_ENABLED:-true}"
JWT_SECRET="${JWT_SECRET:-}"
ALLOW_PRIVATE_IP_ADDRESS="${ALLOW_PRIVATE_IP_ADDRESS:-true}"
PRODUCT_PROFILE="${PRODUCT_PROFILE:-office-suite}"

if [[ "${EUID}" -ne 0 ]]; then
  echo "Please run as root (e.g. sudo $0)" >&2
  exit 1
fi

echo "[1/6] Installing system packages (nginx, curl, fontconfig, MS Core Fonts)..."
echo "ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true" | debconf-set-selections
apt-get update -qq
apt-get install -y --no-install-recommends \
  nginx curl ca-certificates fontconfig libatomic1 openssl ttf-mscorefonts-installer

if ! command -v node >/dev/null 2>&1; then
  echo "Node.js is not installed. Please install Node.js 22+ (recommended: Node 26) and re-run." >&2
  exit 1
fi

if ! id -u ds >/dev/null 2>&1; then
  groupadd -r ds || true
  useradd -r -g ds -s /bin/bash ds
fi

echo "[2/6] Preparing directories..."
mkdir -p "${INSTALL_ROOT}" "${CONFIG_DIR}" "${LOG_DIR}/docservice" "${DATA_DIR}/App_Data/cache/files"

echo "[3/6] Building web-apps (${PRODUCT_PROFILE}) and installing server production dependencies..."
cd "${REPO_DIR}/web-apps/build"
npm ci
PRODUCT_PROFILE="${PRODUCT_PROFILE}" APP_TITLE_TEXT="AloneOffice" BUILD_ROOT="${INSTALL_ROOT}" node scripts/build-pipeline.js

for pkg in Common FileConverter DocService; do
  cd "${REPO_DIR}/server/${pkg}"
  npm install --omit=dev
done

echo "[4/6] Syncing server sources..."
mkdir -p "${INSTALL_ROOT}/server"
cp -a "${REPO_DIR}/server/." "${INSTALL_ROOT}/server/"
rm -rf "${INSTALL_ROOT}/server/AdminPanel" "${INSTALL_ROOT}/server/Metrics" \
       "${INSTALL_ROOT}/web-apps/apps/visioeditor" "${INSTALL_ROOT}/web-apps/apps/documenteditor/forms"

if [[ -x /usr/bin/documentserver-generate-allfonts.sh ]]; then
  /usr/bin/documentserver-generate-allfonts.sh || true
  if [[ -f "${INSTALL_ROOT}/sdkjs/common/AllFonts.js" && -d "${INSTALL_ROOT}/server/FileConverter/bin" ]]; then
    cp -f "${INSTALL_ROOT}/sdkjs/common/AllFonts.js" "${INSTALL_ROOT}/server/FileConverter/bin/AllFonts.js"
  fi
fi

echo "[5/6] Configuring systemd service (/etc/systemd/system/aloneoffice.service)..."
cat > /etc/systemd/system/aloneoffice.service <<EOF
[Unit]
Description=AloneOffice Single-Process Document Server
After=network.target

[Service]
Type=simple
User=ds
Group=ds
WorkingDirectory=${INSTALL_ROOT}/server/DocService
Environment=PRODUCT_PROFILE=${PRODUCT_PROFILE}
Environment=PRODUCT_VERSION=9.4.0
Environment=DB_TYPE=memory
Environment=QUEUE_TYPE=memory
Environment=WOPI_ENABLED=true
Environment=ALLOW_PRIVATE_IP_ADDRESS=${ALLOW_PRIVATE_IP_ADDRESS}
Environment=JWT_ENABLED=${JWT_ENABLED}
Environment=JWT_SECRET=${JWT_SECRET}
Environment=WOPI_HOST=${WOPI_HOST}
Environment=WOPI_FRAME_ANCESTORS=${WOPI_FRAME_ANCESTORS}
Environment=NODE_ENV=production-linux
Environment=NODE_CONFIG_DIR=${CONFIG_DIR}
Environment=APPLICATION_NAME=euro-office
Environment=LD_LIBRARY_PATH=${INSTALL_ROOT}/server/FileConverter/bin:${INSTALL_ROOT}/server/FileConverter/lib
ExecStart=/usr/bin/node ${INSTALL_ROOT}/server/DocService/sources/server.js
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

chown -R ds:ds "${INSTALL_ROOT}/web-apps" "${CONFIG_DIR}" "${LOG_DIR}" "${DATA_DIR}" 2>/dev/null || true
fc-cache -f
systemctl daemon-reload
systemctl enable --now aloneoffice

echo "[6/6] Done! Verify with: curl -sf http://127.0.0.1:8000/healthcheck (or via nginx on port ${PORT})"
