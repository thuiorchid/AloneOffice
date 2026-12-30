#!/usr/bin/env bash
# SPDX-FileCopyrightText: Euro-Office contributors
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail

export PRODUCT_PROFILE="${PRODUCT_PROFILE:-office-suite}"
export PRODUCT_VERSION="${PRODUCT_VERSION:-9.4.0}"
export DB_TYPE="${DB_TYPE:-memory}"
export QUEUE_TYPE="${QUEUE_TYPE:-memory}"
export WOPI_ENABLED="${WOPI_ENABLED:-true}"
export ALLOW_PRIVATE_IP_ADDRESS="${ALLOW_PRIVATE_IP_ADDRESS:-true}"
export JWT_ENABLED="${JWT_ENABLED:-true}"
export NODE_ENV="${NODE_ENV:-production-linux}"
export NODE_CONFIG_DIR="${NODE_CONFIG_DIR:-/etc/euro-office/documentserver}"
export APPLICATION_NAME="${APPLICATION_NAME:-euro-office}"
export LD_LIBRARY_PATH="/var/www/euro-office/documentserver/server/FileConverter/bin:/var/www/euro-office/documentserver/server/FileConverter/lib:${LD_LIBRARY_PATH:-}"

mkdir -p /var/log/euro-office/documentserver/docservice \
         /var/lib/euro-office/documentserver/App_Data/cache/files \
         /custom-fonts \
         /var/www/euro-office/Data
ln -sfn /custom-fonts /var/www/euro-office/Data/custom-fonts

# Seed /custom-fonts with AloneOffice's curated Google Fonts & Office equivalents
# on first boot when a fresh host directory is bind-mounted at /custom-fonts.
HOST_FONTS_OWNER="$(stat -c '%u:%g' /custom-fonts 2>/dev/null || echo '0:0')"
if [[ -d /usr/share/aloneoffice/default-custom-fonts && ! -f /custom-fonts/.seeded ]]; then
  echo "Seeding /custom-fonts with curated default fonts..."
  cp -rn /usr/share/aloneoffice/default-custom-fonts/. /custom-fonts/ 2>/dev/null || true
  touch /custom-fonts/.seeded
fi

# Keep host ownership on /custom-fonts so users can manage fonts via ReCasaOS Files / SMB without sudo
chown -R "${HOST_FONTS_OWNER}" /custom-fonts 2>/dev/null || true
chmod -R a+rX /custom-fonts 2>/dev/null || true
chown -R ds:ds /var/log/euro-office /var/lib/euro-office /var/www/euro-office/Data || true

# Check if /custom-fonts changed compared to the last indexed font cache.
# Uses upstream /usr/bin/documentserver-generate-allfonts.sh without modifying engine or UI code.
HASH_FILE="/var/www/euro-office/documentserver/fonts/.custom-fonts.sha256"
CURRENT_HASH="$(find -L /custom-fonts -type f \( -iname '*.ttf' -o -iname '*.otf' -o -iname '*.ttc' \) -printf '%P:%s\n' 2>/dev/null | sort | sha256sum | awk '{print $1}')"
SAVED_HASH="$(cat "${HASH_FILE}" 2>/dev/null || true)"

if [[ "${CURRENT_HASH}" != "${SAVED_HASH}" ]]; then
  echo "Custom font changes detected in /custom-fonts (old=${SAVED_HASH:-none}, new=${CURRENT_HASH}). Regenerating AllFonts.js..."
  fc-cache -f || true
  /usr/bin/documentserver-generate-allfonts.sh true || true
  if [[ -f /var/www/euro-office/documentserver/sdkjs/common/AllFonts.js ]]; then
    cp -f /var/www/euro-office/documentserver/sdkjs/common/AllFonts.js \
          /var/www/euro-office/documentserver/server/FileConverter/bin/AllFonts.js || true
  fi
  echo "${CURRENT_HASH}" > "${HASH_FILE}"
  chown ds:ds "${HASH_FILE}" || true
fi

# Apply WOPI, RSA proof-keys, frame-ancestors, JWT, and private-IP flags from environment
node -e '
const fs = require("fs");
const crypto = require("crypto");
const p = "/etc/euro-office/documentserver/local.json";
if (fs.existsSync(p)) {
  const j = JSON.parse(fs.readFileSync(p, "utf8"));
  j.wopi = j.wopi || {};
  j.wopi.enable = process.env.WOPI_ENABLED !== "false";

  if (process.env.WOPI_HOST) {
    j.wopi.host = process.env.WOPI_HOST.trim().replace(/\/+$/, "");
  }
  if (process.env.WOPI_FRAME_ANCESTORS) {
    j.wopi.frameAncestors = process.env.WOPI_FRAME_ANCESTORS.trim();
  }
  if (!j.wopi.privateKey) {
    const { publicKey, privateKey } = crypto.generateKeyPairSync("rsa", {
      modulusLength: 2048,
      publicKeyEncoding: { type: "spki", format: "der" },
      privateKeyEncoding: { type: "pkcs8", format: "pem" }
    });
    const jwk = crypto.createPublicKey({ key: publicKey, format: "der", type: "spki" }).export({ format: "jwk" });
    const b64urlToB64 = s => Buffer.from(s, "base64url").toString("base64");
    j.wopi.publicKey = publicKey.toString("base64");
    j.wopi.modulus = b64urlToB64(jwk.n);
    j.wopi.exponent = 65537;
    j.wopi.privateKey = privateKey;
    j.wopi.publicKeyOld = j.wopi.publicKey;
    j.wopi.modulusOld = j.wopi.modulus;
    j.wopi.exponentOld = 65537;
    j.wopi.privateKeyOld = j.wopi.privateKey;
  }

  j.services = j.services || {};
  j.services.CoAuthoring = j.services.CoAuthoring || {};

  // Private IP / LAN IPv4 access (default true for self-hosted homeservers)
  const allowPrivate = process.env.ALLOW_PRIVATE_IP_ADDRESS !== "false";
  j.services.CoAuthoring["request-filtering-agent"] = {
    allowPrivateIPAddress: allowPrivate,
    allowMetaIPAddress: allowPrivate
  };

  // JWT configuration (used by Nextcloud eurooffice-nextcloud and DocumentServer API)
  const jwtEnabled = process.env.JWT_ENABLED !== "false";
  j.services.CoAuthoring.token = j.services.CoAuthoring.token || {};
  j.services.CoAuthoring.token.enable = {
    request: { inbox: jwtEnabled, outbox: jwtEnabled },
    browser: jwtEnabled
  };
  const secretVal = (process.env.JWT_SECRET || "").trim() ||
    (j.services.CoAuthoring.secret?.session?.string && j.services.CoAuthoring.secret.session.string !== "03QNyZHUBFW1iMmiTdiIQAWYLFVnOe0U"
      ? j.services.CoAuthoring.secret.session.string
      : crypto.randomBytes(24).toString("hex"));
  j.services.CoAuthoring.secret = {
    browser: { string: secretVal },
    inbox: { string: secretVal },
    outbox: { string: secretVal },
    session: { string: secretVal }
  };

  fs.writeFileSync(p, JSON.stringify(j, null, 2));
}
'

nginx
cd /var/www/euro-office/documentserver/server/DocService
exec su -s /bin/bash ds -c "exec node /var/www/euro-office/documentserver/server/DocService/sources/server.js"
