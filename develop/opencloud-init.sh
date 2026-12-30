#!/bin/sh
# SPDX-FileCopyrightText: AloneOffice contributors
# SPDX-License-Identifier: AGPL-3.0-only
#
# Served by AloneOffice at http://aloneoffice/opencloud-init.sh so OpenCloud's
# docker-compose.yml stays short and clean without 100+ lines of inline YAML.
set -eu

mkdir -p /etc/opencloud /var/lib/opencloud

RUN_OC=""
if [ "$(id -u)" = "0" ]; then
  chown -R 1000:1000 /etc/opencloud /var/lib/opencloud 2>/dev/null || true
  if command -v setpriv >/dev/null 2>&1; then
    RUN_OC="setpriv --reuid=1000 --regid=1000 --clear-groups"
  fi
fi

APP_ADDR="${COLLABORATION_APP_ADDR:-}"
APP_NAME="${COLLABORATION_APP_NAME:-AloneOffice}"
ADMIN_PW="${IDM_ADMIN_PASSWORD:-admin}"

cat > /etc/opencloud/csp.yaml <<EOF
directives:
  child-src:
    - "'self'"
  connect-src:
    - "'self'"
    - "blob:"
    - "https://raw.githubusercontent.com/opencloud-eu/awesome-apps/"
    - "https://update.opencloud.eu/"
    - "${APP_ADDR}"
  default-src:
    - "'none'"
  font-src:
    - "'self'"
  form-action:
    - "'self'"
    - "${APP_ADDR}"
  frame-ancestors:
    - "'self'"
  frame-src:
    - "'self'"
    - "blob:"
    - "https://embed.diagrams.net/"
    - "${APP_ADDR}"
  img-src:
    - "'self'"
    - "data:"
    - "blob:"
    - "https://raw.githubusercontent.com/opencloud-eu/awesome-apps/"
  manifest-src:
    - "'self'"
  media-src:
    - "'self'"
  object-src:
    - "'self'"
    - "blob:"
  script-src:
    - "'self'"
    - "'unsafe-inline'"
  style-src:
    - "'self'"
    - "'unsafe-inline'"
    - "blob:"
EOF

cat > /etc/opencloud/app-registry.yaml <<EOF
app_registry:
  mimetypes:
    - mime_type: application/vnd.openxmlformats-officedocument.wordprocessingml.document
      extension: docx
      name: Word Document
      description: Microsoft Word Document
      allow_creation: true
      default_app: ${APP_NAME}
    - mime_type: application/vnd.openxmlformats-officedocument.spreadsheetml.sheet
      extension: xlsx
      name: Excel Spreadsheet
      description: Microsoft Excel Spreadsheet
      allow_creation: true
      default_app: ${APP_NAME}
    - mime_type: application/vnd.openxmlformats-officedocument.presentationml.presentation
      extension: pptx
      name: PowerPoint Presentation
      description: Microsoft PowerPoint Presentation
      allow_creation: true
      default_app: ${APP_NAME}
    - mime_type: application/vnd.oasis.opendocument.text
      extension: odt
      name: OpenDocument Text
      description: OpenDocument Text Document
      allow_creation: true
      default_app: ${APP_NAME}
    - mime_type: application/vnd.oasis.opendocument.spreadsheet
      extension: ods
      name: OpenDocument Spreadsheet
      description: OpenDocument Spreadsheet
      allow_creation: true
      default_app: ${APP_NAME}
    - mime_type: application/vnd.oasis.opendocument.presentation
      extension: odp
      name: OpenDocument Presentation
      description: OpenDocument Presentation
      allow_creation: true
      default_app: ${APP_NAME}
EOF

if [ "$(id -u)" = "0" ]; then
  chown -R 1000:1000 /etc/opencloud /var/lib/opencloud 2>/dev/null || true
fi

if [ ! -f /etc/opencloud/opencloud.yaml ]; then
  $RUN_OC opencloud init --insecure yes --admin-password "${ADMIN_PW}"
fi

exec $RUN_OC opencloud server
