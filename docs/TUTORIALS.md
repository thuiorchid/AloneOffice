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

## Custom Fonts (`/custom-fonts`)

AloneOffice ships with **158 curated Latin-ready font families** pre-indexed out of the box (MS Core Fonts, 100 Google Fonts families in static Regular/Bold/Italic/BoldItalic `.ttf`, and open metric-compatible Office equivalents such as `Carlito` ≈ Calibri, `Caladea` ≈ Cambria, `URW Gothic` / `TeX Gyre Adventor` ≈ Century Gothic, `Nimbus Sans` / `TeX Gyre Heros` ≈ Helvetica, `Nimbus Mono PS` / `TeX Gyre Cursor` / `Courier Prime` ≈ Courier).

To add your own `.ttf`, `.otf`, or `.ttc` fonts (such as proprietary `Calibri`, `Century Gothic`, `Helvetica`, or `Goldplay`):
1. Bind-mount a host directory to `/custom-fonts` (e.g. `/DATA/AppData/aloneoffice/fonts:/custom-fonts`).
2. On first boot, AloneOffice seeds that folder with its default curated font packs while preserving your host user permissions.
3. Drop new `.ttf` / `.otf` / `.ttc` files into that folder and restart `aloneoffice`. The entrypoint compares a SHA-256 fingerprint of `/custom-fonts`:
   - **No changes:** `0s` overhead on boot.
   - **Changes detected:** automatically runs upstream `documentserver-generate-allfonts.sh` to update `AllFonts.js` and `font_selection.bin` without modifying any engine or UI source code.

---

## Tutorial 1: ReCasaOS + OpenCloud (WOPI)

Because ReCasaOS assigns one HTTPS relay subdomain per installed app, deploy **AloneOffice** first and **OpenCloud** second sharing `aloneoffice_network`. AloneOffice serves `http://aloneoffice/opencloud-init.sh` internally so OpenCloud configures its CSP, `app-registry.yaml` (enabling **+ New** document creation), and first-boot `opencloud init` in a single line.

### 1. Deploy `aloneoffice.yaml` in ReCasaOS (and enable Web Sharing)

```yaml
name: aloneoffice

# ====== EDIT HERE ======
x-settings:
  opencloud_url: &opencloud_url https://opencloud.YOUR_BOX.box.recasaos.org
  aloneoffice_port: &aloneoffice_port "9281"
# =======================

services:
  aloneoffice:
    cpu_shares: 90
    container_name: aloneoffice
    image: thuiorchid/aloneoffice:latest
    pull_policy: if_not_present
    restart: unless-stopped
    deploy:
      resources:
        limits:
          memory: 3293M
    environment:
      ALLOW_PRIVATE_IP_ADDRESS: "true"
      PRODUCT_PROFILE: office-suite
      WOPI_ENABLED: "true"
      WOPI_FRAME_ANCESTORS: *opencloud_url
    volumes:
      - type: bind
        source: /DATA/AppData/aloneoffice/fonts
        target: /custom-fonts
    healthcheck:
      test: ["CMD", "curl", "-sf", "http://localhost/healthcheck"]
      interval: 10s
      timeout: 5s
      start_period: 90s
      retries: 6
    logging:
      driver: json-file
      options:
        max-file: "2"
        max-size: 5m
    ports:
      - mode: ingress
        target: 80
        published: *aloneoffice_port
        protocol: tcp
    networks:
      - aloneoffice_network

networks:
  aloneoffice_network:
    name: aloneoffice_network
    driver: bridge

x-casaos:
  author: self
  category: self
  icon: https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/onlyoffice.png
  index: /
  is_uncontrolled: true
  main: aloneoffice
  port_map: *aloneoffice_port
  scheme: http
  store_app_id: aloneoffice
  title:
    custom: AloneOffice
```

### 2. Deploy `opencloud.yaml` in ReCasaOS (and enable Web Sharing)

```yaml
name: opencloud

# ====== EDIT HERE ======
x-settings:
  opencloud_url: &opencloud_url https://opencloud.YOUR_BOX.box.recasaos.org
  aloneoffice_url: &aloneoffice_url https://aloneoffice.YOUR_BOX.box.recasaos.org
  proxy_tls: &proxy_tls "true" # use "false" for plain HTTP LAN access
  web_port: &web_port "9200"
  wopi_port: &wopi_port "9300"
  admin_password: &admin_password CHANGE_ME_ADMIN_PASSWORD
# =======================

services:
  opencloud:
    cpu_shares: 90
    container_name: opencloud
    image: opencloudeu/opencloud-rolling:latest
    user: "0:0"
    restart: unless-stopped
    deploy:
      resources:
        limits:
          memory: 3293M
    entrypoint: ["/bin/sh", "-c"]
    command:
      - until wget -qO /tmp/init.sh http://aloneoffice/opencloud-init.sh; do sleep 1; done && exec sh /tmp/init.sh
    environment:
      COLLABORATION_APP_ADDR: *aloneoffice_url
      COLLABORATION_APP_NAME: AloneOffice
      COLLABORATION_APP_PRODUCT: OnlyOffice
      COLLABORATION_HTTP_ADDR: 0.0.0.0:9300
      COLLABORATION_WOPI_SRC: http://opencloud:9300
      IDM_ADMIN_PASSWORD: *admin_password
      OC_ADD_RUN_SERVICES: collaboration
      OC_INSECURE: "true"
      OC_URL: *opencloud_url
      PROXY_CSP_CONFIG_FILE_LOCATION: /etc/opencloud/csp.yaml
      PROXY_HTTP_ADDR: 0.0.0.0:9200
      PROXY_TLS: *proxy_tls
      STORAGE_USERS_REVISIONS_CLEANUP_STRATEGY: auto
    logging:
      driver: json-file
      options:
        max-file: "2"
        max-size: 5m
    ports:
      - mode: ingress
        target: 9200
        published: *web_port
        protocol: tcp
      - mode: ingress
        target: 9300
        published: *wopi_port
        protocol: tcp
    volumes:
      - type: bind
        source: /DATA/AppData/opencloud/config
        target: /etc/opencloud
      - type: bind
        source: /DATA/AppData/opencloud/data
        target: /var/lib/opencloud
    networks:
      - opencloud_network
      - aloneoffice_network

networks:
  opencloud_network:
    name: opencloud_network
    driver: bridge
  aloneoffice_network:
    name: aloneoffice_network
    external: true

x-casaos:
  author: self
  category: self
  icon: https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/opencloud.png
  index: /
  is_uncontrolled: true
  main: opencloud
  port_map: *web_port
  scheme: https
  store_app_id: opencloud
  title:
    custom: opencloud
```

---

## Tutorial 2: ReCasaOS + Nextcloud (`eurooffice-nextcloud`)

> **Note:** AloneOffice uses `DB_TYPE=memory` and `QUEUE_TYPE=memory` (single-user homeserver mode). All DocumentServer API endpoints (`/healthcheck`, `/coauthoring/CommandService.ashx`, `/ConvertService.ashx`, `/web-apps/apps/api/documents/api.js`, and `callbackUrl` save/forcesave) work with `eurooffice-nextcloud`. Because active edit deltas live in RAM until saved, enable Nextcloud's **Force Save** or close documents normally before restarting the container.

### 1. Deploy AloneOffice with a shared `JWT_SECRET`
```yaml
services:
  aloneoffice:
    image: thuiorchid/aloneoffice:latest
    container_name: aloneoffice
    restart: unless-stopped
    ports:
      - "9280:80"
    volumes:
      - /DATA/AppData/aloneoffice/fonts:/custom-fonts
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
git clone --recursive https://github.com/thuiorchid/AloneOffice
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
