<!--
SPDX-FileCopyrightText: Euro-Office contributors
SPDX-License-Identifier: AGPL-3.0-only
-->

# AloneOffice Architecture

AloneOffice is a single-user, single-process fork of [Euro-Office DocumentServer 9.4.0](https://github.com/Euro-Office/DocumentServer). It preserves the upstream client-side Canvas editors (`sdkjs` + `web-apps`) and C++ format conversion engine (`x2t`) while replacing multi-node collaborative infrastructure (PostgreSQL, RabbitMQ, Redis, and worker pools) with lightweight in-memory adapters inside a single Node.js process.

---

## 1. High-Level Runtime Topology

```mermaid
flowchart LR
    Browser["Browser<br/>(AloneOffice Canvas UI)"] <-->|"HTTP / WebSocket"| Nginx["nginx (:80)"]
    Host["File Server<br/>(OpenCloud / Nextcloud)"] <-->|"WOPI or DocumentServer API"| Nginx

    Nginx -->|"/hosting/wopi/*, /coauthoring/*,<br/>/ConvertService.ashx, /web-apps/*"| DocService["Node.js DocService (:8000)<br/>(Single Process)"]
    Nginx -->|"/opencloud-init.sh"| Bootstrap["OpenCloud Init Script<br/>(Static Bootstrap)"]

    DocService <-->|"DB_TYPE=memory"| MemDB["memoryConnector.js<br/>(task_result, doc_changes Maps)"]
    DocService <-->|"QUEUE_TYPE=memory"| MemBus["taskqueueMemory.js +<br/>pubsubMemory.js"]
    MemBus -->|"In-process calls"| Converter["FileConverter<br/>(converter.js)"]
    Converter -->|"Spawn on demand"| X2T["x2t<br/>(C++ OOXML/ODF/PDF Engine)"]
```

### Process Consolidation vs. Upstream

| Component | Upstream Euro-Office | AloneOffice |
|---|---|---|
| **Web / Reverse Proxy** | `nginx` | `nginx` (serves static assets, proxies DocService, serves `/opencloud-init.sh`) |
| **Main Application Server** | `docservice` (Node.js) | `docservice` (single Node.js process on `:8000`) |
| **Document Converter** | Separate `converter` master + 12 worker child processes | `FileConverter/sources/converter.js` loaded **in-process** by `server.js` (`IN_PROCESS_CONVERTER !== 'false'`) |
| **Database** | External PostgreSQL (`postgreConnector.js`) | In-memory Maps (`memoryConnector.js` via `DB_TYPE=memory`) |
| **Message Broker / PubSub** | External RabbitMQ (`taskqueueRabbitMQ.js` + `pubsubRabbitMQ.js`) | In-process queue & EventEmitter (`taskqueueMemory.js` + `pubsubMemory.js` via `QUEUE_TYPE=memory`) |
| **Session Cache / Locks** | External Redis | In-memory store (`editorDataMemory.js`) |
| **Excluded Enterprise Modules** | `AdminPanel`, `Metrics`, `documentserver-example`, `visioeditor`, `forms` | Pruned from image and build pipeline |

---

## 2. Document Editing Lifecycle

### A. WOPI Flow (OpenCloud, etc.)

```mermaid
sequenceDiagram
    participant Host as File Server (OpenCloud)
    participant AO as AloneOffice (DocService + x2t)
    participant UI as Browser (Editor Iframe)

    Host->>AO: GET /hosting/discovery
    AO-->>Host: XML (Word, Excel, PowerPoint, Pdf + RSA proof-key)
    Host->>UI: Render iframe POST /hosting/wopi/<type>/edit (WOPISrc + access_token)
    AO->>Host: CheckFileInfo + Lock + GetFile (signed with X-WOPI-Proof)
    AO->>AO: x2t converts DOCX/XLSX/PPTX -> internal binary
    UI-->>AO: Interactive editing via WebSocket
    Note over UI,AO: Single-user mode enables forcesave (Ctrl+S)
    UI->>AO: Save / Ctrl+S
    AO->>AO: x2t converts edits back to target format
    AO->>Host: PutFile (writes directly to storage)
    UI->>AO: Close tab / session expires (access_token_ttl)
    AO->>Host: Unlock
```

Key WOPI behaviors implemented in `server` and `web-apps`:
- **Single-user UI (`editor-wopi.ejs` + `wopiClient.js`):** Sets `params.singleUser = true` for `word-only` and `office-suite`, disabling collaborative `review`, `comment`, and `chat` permissions while enabling `"forcesave": true` for immediate `PutFile` writes.
- **Security & CSP:**
  - `wopiClient.js` builds `Content-Security-Policy: frame-ancestors` dynamically from `PostMessageOrigin` / `wopiSrc` origin plus `WOPI_FRAME_ANCESTORS` (`wopi.frameAncestors`).
  - `postMessageOrigin` falls back to `new URL(userAuth.wopiSrc).origin` instead of `"*"`.
  - `wopiUtils.js` redacts `access_token`, `Authorization`, and `X-WOPI-Proof*` headers from debug logs.
  - `DocsCoServer.js` enforces token expiry (`nowMs > conn.access_token_ttl`) and logs `REFRESH_LOCK` failures.
  - `wopiEgress.js` pins the first WOPI host automatically when no `ipfilter.rules` list is configured; `ALLOW_PRIVATE_IP_ADDRESS=true` permits LAN/Docker-bridge IPv4 communication.

### B. DocumentServer API + JWT Flow (Nextcloud `eurooffice-nextcloud`)

When `JWT_ENABLED=true`, AloneOffice exposes the standard DocumentServer integration endpoints:
- `GET /healthcheck`
- `GET /web-apps/apps/api/documents/api.js`
- `POST /coauthoring/CommandService.ashx` (forcesave, info, drop)
- `POST /ConvertService.ashx` / `POST /converter`
- Signed `callbackUrl` save (`status: 2`) and forcesave (`status: 6`) requests back to Nextcloud using `JWT_SECRET` (auto-generated on boot if left empty, or shared explicitly in Compose).

---

## 3. Product Profiles & Multi-Stage Image

Controlled by `PRODUCT_PROFILE`:

| Profile | Apps & Extensions Exposed | Use Case |
|---|---|---|
| `office-suite` *(default)* | `Word` (`docx`, `odt`, `doc`), `Excel` (`xlsx`, `ods`, `xls`, `csv`), `PowerPoint` (`pptx`, `odp`, `ppt`), `Pdf` (`pdf`) | General-purpose single-user office suite |
| `word-only` | `Word` (`.docx` only) | Minimal DOCX-only editing |
| `full` | All upstream apps (when built with full pipeline) | Upstream parity |

The root [Dockerfile](../Dockerfile) uses a two-stage build:
1. **`builder` (`ghcr.io/euro-office/documentserver:latest-dev`):** Installs `ttf-mscorefonts-installer`, `fonts-urw-base35`, `fonts-texgyre`; compiles `web-apps` with `PRODUCT_PROFILE=office-suite` and `APP_TITLE_TEXT=AloneOffice`; installs `--omit=dev` Node.js dependencies; downloads 100 curated Google Fonts families; prunes ~110 non-Latin `core-fonts`; and runs `documentserver-generate-allfonts.sh`.
2. **`runtime` (`ubuntu:24.04`):** Copies only Node.js, `nginx` configs, compiled `web-apps`/`sdkjs`/`server`/`x2t` binaries, font assets, and scripts into a clean Ubuntu 24.04 image (`3.77 GB`).

---

## 4. Font Pipeline & OpenCloud Bootstrap

- **Zero-patch custom fonts (`/custom-fonts`):** `entrypoint-aloneoffice.sh` symlinks `/custom-fonts` to `/var/www/euro-office/Data/custom-fonts` (read natively by upstream `allfontsgen`), seeds it on first boot if bind-mounted empty while preserving host ownership, and hashes font files with SHA-256. Unchanged mounts add **0s** startup overhead; adding new `.ttf`/`.otf`/`.ttc` files automatically triggers `documentserver-generate-allfonts.sh` and updates `AllFonts.js` + `FileConverter/bin/AllFonts.js`.
- **OpenCloud bootstrap (`/opencloud-init.sh`):** `nginx` serves [develop/opencloud-init.sh](../develop/opencloud-init.sh) at `http://aloneoffice/opencloud-init.sh` so OpenCloud containers on the shared bridge network can generate `/etc/opencloud/csp.yaml`, `/etc/opencloud/app-registry.yaml`, and initial `opencloud init` configuration from environment variables in a single startup command.

---

## 5. Persistence & Trade-offs

- **Ephemeral in-memory edit state:** Active session state and unsaved change deltas reside in RAM (`memoryConnector.js`, `taskqueueMemory.js`) until flushed via `PutFile` (WOPI) or `callbackUrl` (DocumentServer API). Single-user `forcesave` (`Ctrl+S`) minimizes the window of unsaved edits; restarting the container during an unsaved session discards uncommitted in-memory deltas.
- **Measured footprint:** Idle RAM drops from `~2.54 GiB` (`204` PIDs, upstream baseline in [docs/BASELINE.md](BASELINE.md)) to **~140–165 MiB** (`~25` PIDs), and image disk size drops from `9.28–12.7 GB` to **3.77 GB**.
