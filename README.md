<!--
SPDX-FileCopyrightText: Euro-Office contributors
SPDX-License-Identifier: AGPL-3.0-only
-->

# AloneOffice

**AloneOffice** is a lightweight, single-user, single-process fork of [Euro-Office / ONLYOFFICE DocumentServer](https://github.com/Euro-Office/DocumentServer) (`9.4.0`), engineered specifically for low-end home servers (2–4 GB RAM).

It delivers **Word (`.docx`, `.odt`, `.doc`)**, **Spreadsheets (`.xlsx`, `.ods`, `.xls`, `.csv`)**, **Presentations (`.pptx`, `.odp`, `.ppt`)**, and **PDF** editing/viewing with **zero PostgreSQL, zero RabbitMQ, and zero Redis**, consuming **~140–165 MiB RAM** idle (down from `~2.54 GiB` upstream) and **3.77 GB** on disk via a multi-stage Ubuntu 24.04 Docker image (down from `9.28–12.7 GB`).

## Architecture Overview

```mermaid
flowchart LR
    Client["Browser / Nextcloud / OpenCloud"] -->|HTTP / WebSocket| Nginx["nginx (:80)"]
    Nginx -->|/hosting/wopi/*, /coauthoring/*, /web-apps/*| DocService["Node.js DocService (Single Process)"]
    DocService <-->|In-Memory Maps| MemDB["memoryConnector.js (task_result, doc_changes)"]
    DocService <-->|In-Process EventEmitter| MemQ["taskqueueMemory.js + pubsubMemory.js"]
    MemQ --> Converter["FileConverter (In-Process)"]
    Converter -->|Spawn on demand| X2T["x2t (C++ Document Engine)"]
```

## Key Features

- **Zero external infrastructure:** Replaces PostgreSQL, RabbitMQ, and Redis with in-memory adapters (`DB_TYPE=memory`, `QUEUE_TYPE=memory`, `IN_PROCESS_CONVERTER=true`).
- **Plug-and-play fonts & WOPI keys:** Pre-installs Microsoft Core Fonts (`ttf-mscorefonts-installer`), builds `AllFonts.js` + `FileConverter/bin/AllFonts.js`, and auto-generates 2048-bit RSA WOPI `<proof-key>` pairs on first boot.
- **Dual protocol support:** Works with **WOPI** (OpenCloud, etc.) and **DocumentServer API + JWT** (Nextcloud `eurooffice-nextcloud`).
- **Configurable URLs & IPv4:** No hardcoded domains or relays—supports any domain relay or LAN IPv4 via `WOPI_HOST`, `WOPI_FRAME_ANCESTORS`, and `ALLOW_PRIVATE_IP_ADDRESS`.
- **Two build/runtime profiles:** `office-suite` (Word, Excel, PowerPoint, PDF — default) and `word-only` (DOCX only).

## Quick Start (Docker Compose)

```bash
cp docker-compose.yml compose.yml
# Edit WOPI_FRAME_ANCESTORS / JWT_SECRET if needed, then:
docker compose up -d --build
curl -sf http://localhost:8080/healthcheck
```

## Documentation

- [Setup Tutorials (ReCasaOS + OpenCloud, ReCasaOS + Nextcloud, Bare-Metal Ubuntu/Debian)](docs/TUTORIALS.md)
- [Maintainer & AI Agent Rebase Guide](docs/REBASE_GUIDE.md)
- [Upstream Baseline vs AloneOffice Benchmarks](docs/BASELINE.md)
- [License & Attribution](LICENSE) (AGPL-3.0-only)
