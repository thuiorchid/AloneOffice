<!--
SPDX-FileCopyrightText: Euro-Office contributors
SPDX-License-Identifier: AGPL-3.0-only
-->

# Minimal WOPI DOCX Editor Deployment

## Architecture

When `PRODUCT_PROFILE=word-only`, `DB_TYPE=memory`, and `QUEUE_TYPE=memory` are set:

- **Single Node.js process**: `DocService` runs `FileConverter` in-process and spawns `x2t` on demand.
- **Zero external infrastructure**: No PostgreSQL (`memoryConnector.js`), no RabbitMQ (`taskqueueMemory.js` + `pubsubMemory.js`), and no Redis (`editorDataMemory.js`).
- **DOCX-only WOPI discovery**: `GET /hosting/discovery` advertises only `Word` with `.docx` actions.
- **Single-user UI**: `chat`, `review`, and `comment` permissions are disabled in `editor-wopi.ejs`, with `forcesave` enabled for immediate `PutFile` on `Ctrl+S`.

## Running with Docker Compose

```bash
cd develop
docker compose -f docker-compose.word-only.yml up -d --build
curl -sf http://localhost:8080/healthcheck
curl -sf http://localhost:8080/hosting/discovery
```

## Connecting Nextcloud (WOPI)

Point Nextcloud's WOPI integration to your editor's discovery URL:

```text
http://<editor-host>:8080/hosting/discovery
```

For production deployments behind a reverse proxy, set `ALLOW_PRIVATE_IP_ADDRESS=false` (default in `docker-compose.word-only.yml`) and add your Nextcloud host to `services.CoAuthoring.ipfilter.rules` (or rely on `wopiEgress` first-host pinning).

## Local Verification with Mock WOPI Host

```bash
python3 scripts/mock_wopi_host.py --host 0.0.0.0 --port 18080 --token test-wopi-token
```

Open `http://localhost:18080/launch?editor=http://localhost:8080&wopi_host=http://host.docker.internal:18080` in a browser to test `CheckFileInfo`, `Lock`, `GetFile`, editing, and `PutFile`.
