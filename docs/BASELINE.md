<!--
SPDX-FileCopyrightText: Euro-Office contributors
SPDX-License-Identifier: AGPL-3.0-only
-->

# Upstream Baseline Measurements (`9.4.0` / `e0908bf3`)

Captured on CachyOS (`eo-baseline` via `develop/eo.sh up baseline`, `http://localhost:32768/`) before any source modifications.

## Container & Resource Footprint (Idle)

- **Image:** `ghcr.io/euro-office/documentserver:latest-dev` (`e1fd19d8500e`)
  - **Disk usage:** `9.28 GB` (`2.25 GB` content size)
- **Container memory (idle):** `2.539 GiB` / `7.495 GiB` (`33.88%`)
- **PIDs (idle):** `204`
- **Running services (`supervisorctl`):** `converter`, `docservice`, `example` (`adminpanel` and `metrics` stopped)
- **Top processes by RSS:**
  - `docservice` (`node-MainThread`): `~280 MiB`
  - `converter` master (`node-MainThread`): `~178 MiB` + **12 worker child processes** (`~216 MiB` each)
  - `beam.smp` (RabbitMQ): `~138 MiB`
  - `example` (`node-MainThread`): `~91 MiB`
  - `postgres` (multiple processes): `~77 MiB` total
  - `supervisord`: `~28 MiB`
  - `nginx` (master + worker): `~32 MiB`
  - `redis-server`: `~11.5 MiB`

## Functional & WOPI Baseline

- `GET /healthcheck` → `true`
- `GET /hosting/discovery` → 75+ file extensions exposed (`csv`, `djvu`, `doc`, `docx`, `xlsx`, `pptx`, `pdf`, `vsdx`, etc.)
- Browser test (`http://localhost:32768/example/editor?fileExt=docx`):
  - Redirected to `mode=edit&fileName=new.docx`, HTTP 200
  - Full Document Editor toolbar (`File`, `Home`, `Insert`, `Draw`, `Layout`, `References`, `Collaboration`, `Protection`, `View`), canvas, rulers, status bar rendered cleanly with 0 console errors and no error dialogs.
