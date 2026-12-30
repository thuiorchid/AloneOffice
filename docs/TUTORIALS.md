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

## Tutorial 1: General Installation (Docker Compose)

The easiest way to deploy AloneOffice standalone on any Docker host is with the generic Compose file in [`compose-files/generic.yml`](../compose-files/generic.yml).

```bash
cp compose-files/generic.yml compose.yml
```

Configure the required environment variables in `compose.yml`:
- `WOPI_FRAME_ANCESTORS`: space-separated origins allowed to embed the editor iframe (domain relay URLs and/or IPv4 URLs, e.g. `https://cloud.example.com http://192.168.1.50:9200`).
- `ALLOW_PRIVATE_IP_ADDRESS`: keep `true` for LAN/home-server IPv4 access, or set `false` for strict public-only SSRF filtering.
- `JWT_ENABLED` / `JWT_SECRET`: leave `JWT_SECRET` empty to auto-generate a random secret on first boot, or set a shared secret for DocumentServer API / Nextcloud integrations.

Build and start the service (or pull the prebuilt `thuiorchid/aloneoffice:latest` image):

```bash
docker compose up -d --build
```

Check its health:

```bash
curl -sf http://localhost:8080/healthcheck
```

---

## Tutorial 2: ReCasaOS + OpenCloud (WOPI)

Ready-to-use Compose templates live in [`compose-files/opencloud/`](../compose-files/opencloud/):
- [`compose-files/opencloud/aloneoffice.yml`](../compose-files/opencloud/aloneoffice.yml)
- [`compose-files/opencloud/opencloud.yml`](../compose-files/opencloud/opencloud.yml)

Because ReCasaOS assigns one HTTPS relay subdomain per installed app, deploy **AloneOffice** first and **OpenCloud** second sharing `aloneoffice_network`. AloneOffice serves `http://aloneoffice/opencloud-init.sh` internally so OpenCloud configures its CSP, `app-registry.yaml` (enabling **+ New** document creation), and first-boot `opencloud init` in a single line.

### 1. Deploy `compose-files/opencloud/aloneoffice.yml` in ReCasaOS (and enable Web Sharing)

Edit the `# ====== EDIT HERE ======` block at the top of [`aloneoffice.yml`](../compose-files/opencloud/aloneoffice.yml) with your OpenCloud URL, import it as a Custom App in ReCasaOS, wait for `Em execução`, and enable **Web Share / Compartilhar na Internet** (`https://aloneoffice.YOUR_BOX.box.recasaos.org`).

### 2. Deploy `compose-files/opencloud/opencloud.yml` in ReCasaOS (and enable Web Sharing)

Edit the `# ====== EDIT HERE ======` block at the top of [`opencloud.yml`](../compose-files/opencloud/opencloud.yml) (`opencloud_url`, `aloneoffice_url`, `proxy_tls`, `admin_password`), import it in ReCasaOS, wait for startup, and enable **Web Share / Compartilhar na Internet** (`https://opencloud.YOUR_BOX.box.recasaos.org`).

> **Note:** For LAN-only access without ReCasaOS Relay, set `opencloud_url` to `http://YOUR_SERVER_IPV4:9200`, `aloneoffice_url` to `http://YOUR_SERVER_IPV4:9281`, `proxy_tls: "false"`, and change `x-casaos.scheme` to `http`.

---

## Tutorial 3: ReCasaOS + Nextcloud (`eurooffice-nextcloud`)

> **Note:** AloneOffice uses `DB_TYPE=memory` and `QUEUE_TYPE=memory` (single-user homeserver mode). All DocumentServer API endpoints (`/healthcheck`, `/coauthoring/CommandService.ashx`, `/ConvertService.ashx`, `/web-apps/apps/api/documents/api.js`, and `callbackUrl` save/forcesave) work with `eurooffice-nextcloud`. Because active edit deltas live in RAM until saved, enable Nextcloud's **Force Save** or close documents normally before restarting the container.

### Option A: All-in-one ReCasaOS / Docker Compose (`compose-files/nextcloud.yml`)

Use [`compose-files/nextcloud.yml`](../compose-files/nextcloud.yml), which bundles Nextcloud, PostgreSQL 18, Redis, an Apache `/eurooffice/` reverse proxy, automatic `occ` tuning, and `nextcloud-office` running `thuiorchid/aloneoffice:latest` behind a single public URL.

1. Edit the `# ====== EDIT HERE ======` block at the top of [`compose-files/nextcloud.yml`](../compose-files/nextcloud.yml):
   - `public_url`: your public URL (e.g. `https://nextcloud.YOUR_BOX.box.recasaos.org`)
   - `server_ip`: your server's LAN IPv4
   - `admin_user`, `admin_password`, `db_password`
   - `jwt_secret`: optional (leave `""` to auto-generate and sync a random 48-char secret automatically on first boot)
2. Import [`compose-files/nextcloud.yml`](../compose-files/nextcloud.yml) in ReCasaOS (or run `docker compose -f compose-files/nextcloud.yml up -d`) and enable Web Sharing on the Nextcloud app if accessing remotely.

### Option B: Connect AloneOffice to an Existing Nextcloud Instance

1. Deploy [`compose-files/generic.yml`](../compose-files/generic.yml) with `WOPI_ENABLED=false`, `JWT_ENABLED=true`, and a strong `JWT_SECRET`.
2. In Nextcloud, install and enable the **Euro-Office** connector app (`eurooffice-nextcloud`).
3. Go to **Administration settings → Euro-Office**:
   - **Document Editing Service address**: `https://aloneoffice.<box>.box.recasaos.org/` (or `http://<SERVER_LAN_IP>:8080/` for LAN-only IPv4).
   - **Secret key**: paste the exact same `JWT_SECRET` configured on AloneOffice.
   - *(Optional, if Nextcloud & AloneOffice are on different Docker networks or behind NAT)*: expand **Advanced server settings** and set internal service/storage URLs.
4. Click **Save** — Nextcloud will verify `/healthcheck`, JWT signing, and `ConvertService.ashx`.

---

## Tutorial 4: Bare-Metal Ubuntu / Debian 24.04+ (No Docker, No ReCasaOS)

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

---

## Custom Fonts (`/custom-fonts`)

AloneOffice ships with **158 curated Latin-ready font families** pre-indexed out of the box (MS Core Fonts, 100 Google Fonts families in static Regular/Bold/Italic/BoldItalic `.ttf`, and open metric-compatible Office equivalents such as `Carlito` ≈ Calibri, `Caladea` ≈ Cambria, `URW Gothic` / `TeX Gyre Adventor` ≈ Century Gothic, `Nimbus Sans` / `TeX Gyre Heros` ≈ Helvetica, `Nimbus Mono PS` / `TeX Gyre Cursor` / `Courier Prime` ≈ Courier).

To add your own `.ttf`, `.otf`, or `.ttc` fonts (such as proprietary `Calibri`, `Century Gothic`, `Helvetica`, or `Goldplay`):
1. Bind-mount a host directory to `/custom-fonts` (e.g. `/DATA/AppData/aloneoffice/fonts:/custom-fonts`).
2. On first boot, AloneOffice seeds that folder with its default curated font packs while preserving your host user permissions.
3. Drop new `.ttf` / `.otf` / `.ttc` files into that folder and restart `aloneoffice`. The entrypoint compares a SHA-256 fingerprint of `/custom-fonts`:
   - **No changes:** `0s` overhead on boot.
   - **Changes detected:** automatically runs upstream `documentserver-generate-allfonts.sh` to update `AllFonts.js` and `font_selection.bin` without modifying any engine or UI source code.
