<!--
SPDX-FileCopyrightText: Euro-Office contributors
SPDX-License-Identifier: AGPL-3.0-only
-->

# AloneOffice Setup Tutorials

AloneOffice supports two integration protocols out of the box:
1. **WOPI** (OpenCloud, OwnCloud Infinite Scale, etc.) via `/hosting/discovery` and `/hosting/wopi/...`
2. **DocumentServer API + JWT** (Nextcloud via `eurooffice-nextcloud`) via `/coauthoring/CommandService.ashx`, `/ConvertService.ashx`, and `/web-apps/apps/api/documents/api.js`

All URLs, relay domains, and IPv4 addresses are configured via environment variables—nothing is hardcoded.

---

## Tutorial 1: ReCasaOS + OpenCloud (WOPI)

### 1. Build or pull the AloneOffice image
```bash
git clone --recursive https://github.com/thuiorchid/AloneOffice
cd AloneOffice
docker build -t aloneoffice:latest .
```

### 2. Deploy AloneOffice in ReCasaOS (Custom App / Docker Compose)
In ReCasaOS, create a Custom App (or import Compose) using:

```yaml
services:
  aloneoffice:
    image: thuiorchid/aloneoffice:latest
    container_name: aloneoffice
    restart: unless-stopped
    ports:
      - "9280:80"
    environment:
      PRODUCT_PROFILE: office-suite
      WOPI_ENABLED: "true"
      ALLOW_PRIVATE_IP_ADDRESS: "true"
      # Add EVERY origin where users open OpenCloud (relay domain AND/OR LAN IPv4):
      WOPI_FRAME_ANCESTORS: "https://opencloud.example.box.recasaos.org http://192.168.1.50:9200"
      # Optional: set WOPI_HOST only if behind a proxy that strips Host/X-Forwarded-* headers
      # WOPI_HOST: "https://aloneoffice.example.box.recasaos.org"
```

### 3. Connect OpenCloud to AloneOffice
In your OpenCloud ReCasaOS Compose (`opencloud` service):
1. Point OpenCloud's collaboration/WOPI app to AloneOffice:
   - `COLLABORATION_WOPI_SRC` (or `WEB_OPTION_COLLABORATION_WOPI_SRC`): `http://<SERVER_LAN_IP>:9280/hosting/discovery` (or your public AloneOffice relay URL `https://aloneoffice.<box>.box.recasaos.org/hosting/discovery`).
   - `COLLABORATION_APP_ADDR`: `aloneoffice` / `http://<SERVER_LAN_IP>:9280`
   - Ensure `PROXY_CSP_CONFIG_FILE_LOCATION` or OpenCloud CSP allows `frame-src` to your AloneOffice URL.
2. Enable ReCasaOS Web Sharing on both `opencloud` and `aloneoffice` if accessing remotely via relay.
3. Optional: Install the OpenCloud `office-home` web extension in `$OC_DATA_DIR/web/assets/apps/` to enable "New Document / Spreadsheet / Presentation" creation buttons.

---

## Tutorial 2: ReCasaOS + Nextcloud (`eurooffice-nextcloud`)

> **Note:** AloneOffice uses `DB_TYPE=memory` and `QUEUE_TYPE=memory` (single-user homeserver mode). All DocumentServer API endpoints (`/healthcheck`, `/coauthoring/CommandService.ashx`, `/ConvertService.ashx`, `/web-apps/apps/api/documents/api.js`, and `callbackUrl` save/forcesave) work with `eurooffice-nextcloud`. Because active edit deltas live in RAM until saved, enable Nextcloud's **Force Save** or close documents normally before restarting the container.

### 1. Deploy AloneOffice with a shared `JWT_SECRET`
```yaml
services:
  aloneoffice:
    image: aloneoffice:latest
    container_name: aloneoffice
    restart: unless-stopped
    ports:
      - "9280:80"
    environment:
      PRODUCT_PROFILE: office-suite
      WOPI_ENABLED: "false"
      ALLOW_PRIVATE_IP_ADDRESS: "true"
      JWT_ENABLED: "true"
      JWT_SECRET: "replace-with-a-strong-random-secret"
```

### 2. Configure Nextcloud (`eurooffice-nextcloud`)
1. In Nextcloud, install and enable the **Euro-Office** connector app (`eurooffice-nextcloud`).
2. Go to **Administration settings → Euro-Office**:
   - **Document Editing Service address**: `https://aloneoffice.<box>.box.recasaos.org/` (or `http://<SERVER_LAN_IP>:9280/` for LAN-only IPv4).
   - **Secret key**: paste the exact same `JWT_SECRET` set in Compose.
   - *(Optional, if Nextcloud & AloneOffice are on different Docker networks or behind NAT)*: expand **Advanced server settings** and set:
     - **Document Editing Service address for internal requests from the server**: `http://<SERVER_LAN_IP>:9280/`
     - **Server address for internal requests from the Document Editing Service**: `http://<NEXTCLOUD_LAN_IP>:<NEXTCLOUD_PORT>/`
3. Click **Save** — Nextcloud will verify `/healthcheck`, JWT signing, and `ConvertService.ashx`.

---

## Tutorial 3: Bare-Metal Ubuntu / Debian 24.04+ (No Docker, No ReCasaOS)

Use [`scripts/install-aloneoffice.sh`](../scripts/install-aloneoffice.sh) to build and run AloneOffice directly on Ubuntu 24.04+ with `nginx` and `systemd`.

### 1. Prerequisites
- Ubuntu 24.04+ or Debian 12+ (`x86_64`)
- Node.js 22+ (recommended: Node 26)
- Pre-compiled `x2t` / `FileConverter/bin` and `sdkjs` runtime assets in `/var/www/euro-office/documentserver` (extracted from a release tarball or `ghcr.io/euro-office/documentserver:latest-dev`).

### 2. Clone & Run the Installer
```bash
git clone --recursive <your-aloneoffice-repo-url> AloneOffice
cd AloneOffice

# Configure for your domain or server IPv4:
sudo WOPI_FRAME_ANCESTORS="http://192.168.1.50:9200 https://cloud.example.com" \
     ALLOW_PRIVATE_IP_ADDRESS=true \
     JWT_ENABLED=true \
     JWT_SECRET="your-secret-here" \
     bash scripts/install-aloneoffice.sh
```

### 3. Manage the Service
```bash
sudo systemctl status aloneoffice
sudo journalctl -u aloneoffice -f
curl -sf http://127.0.0.1:8000/healthcheck
```
Configure `nginx` (using `config/nginx/ds.conf`) to proxy port `80`/`443` to `127.0.0.1:8000` if exposing externally.
