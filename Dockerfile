# SPDX-FileCopyrightText: Euro-Office contributors
# SPDX-License-Identifier: AGPL-3.0-only
#
# AloneOffice — Multi-stage single-container Office Suite (Word + Spreadsheets + Presentations + PDF).
# Runs nginx + single-process Node.js (DocService + in-process FileConverter + x2t)
# with zero PostgreSQL, zero RabbitMQ, and zero Redis.

ARG BASE_IMAGE=ghcr.io/euro-office/documentserver:latest-dev
FROM ${BASE_IMAGE} AS builder

WORKDIR /develop
COPY . /develop

ENV PRODUCT_PROFILE=office-suite \
    PRODUCT_VERSION=9.4.0 \
    THEME=euro-office \
    APP_TITLE_TEXT=AloneOffice

# Install MS core fonts (EULA pre-accepted) before generating AllFonts.js
RUN echo "ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true" | debconf-set-selections && \
    apt-get update -qq && \
    apt-get install -y --reinstall ttf-mscorefonts-installer && \
    rm -rf /var/lib/apt/lists/* && \
    fc-cache -f

# Build office-suite web-apps and install production server dependencies
RUN cd /develop/web-apps/build && \
    npm ci && \
    BUILD_ROOT=/var/www/euro-office/documentserver node scripts/build-pipeline.js && \
    cd /develop/server/Common && npm install --omit=dev && \
    cd /develop/server/FileConverter && npm install --omit=dev && \
    cd /develop/server/DocService && npm install --omit=dev

# Prune excluded apps (visio, forms, AdminPanel, Metrics, Example) and replace server code
RUN rm -rf \
    /var/www/euro-office/documentserver/web-apps/apps/visioeditor \
    /var/www/euro-office/documentserver/web-apps/apps/documenteditor/forms \
    /var/www/euro-office/documentserver/sdkjs/visio \
    /var/www/euro-office/documentserver/server/AdminPanel \
    /var/www/euro-office/documentserver/server/Metrics \
    /var/www/euro-office/documentserver-example && \
    cp -a /develop/server /var/www/euro-office/documentserver/server-src && \
    cp -a /develop/web-apps /var/www/euro-office/documentserver/web-apps-src 2>/dev/null || true && \
    cp -a /var/www/euro-office/documentserver/server/FileConverter/bin /var/www/euro-office/documentserver/server-src/FileConverter/bin && \
    cp -a /var/www/euro-office/documentserver/server/FileConverter/lib /var/www/euro-office/documentserver/server-src/FileConverter/lib 2>/dev/null || true && \
    cp -a /var/www/euro-office/documentserver/server/tools/. /var/www/euro-office/documentserver/server-src/tools/ && \
    rm -rf /var/www/euro-office/documentserver/server /var/www/euro-office/documentserver/web-apps-src && \
    mv /var/www/euro-office/documentserver/server-src /var/www/euro-office/documentserver/server

# Generate AllFonts.js, font caches, and presentation themes, then sync to FileConverter/bin
RUN /usr/bin/documentserver-generate-allfonts.sh || true && \
    cp -f /var/www/euro-office/documentserver/sdkjs/common/AllFonts.js /var/www/euro-office/documentserver/server/FileConverter/bin/AllFonts.js

# ==============================================================================
# Runtime Stage — Minimal Ubuntu 24.04 with nginx, Node.js, fonts, and binaries
# ==============================================================================
FROM ubuntu:24.04 AS runtime

ENV DEBIAN_FRONTEND=noninteractive \
    PRODUCT_PROFILE=office-suite \
    PRODUCT_VERSION=9.4.0 \
    DB_TYPE=memory \
    QUEUE_TYPE=memory \
    WOPI_ENABLED=true \
    ALLOW_PRIVATE_IP_ADDRESS=true \
    JWT_ENABLED=true

RUN apt-get update -qq && \
    apt-get install -y --no-install-recommends \
      nginx \
      curl \
      ca-certificates \
      fontconfig \
      libatomic1 && \
    rm -rf /var/lib/apt/lists/* && \
    groupadd -r ds && useradd -r -g ds -s /bin/bash ds

COPY --from=builder /usr/bin/node /usr/bin/node
COPY --from=builder /var/www/euro-office/documentserver /var/www/euro-office/documentserver
COPY --from=builder /etc/euro-office/documentserver /etc/euro-office/documentserver
COPY --from=builder /etc/nginx/includes /etc/nginx/includes
COPY --from=builder /etc/nginx/conf.d/ds.conf /etc/nginx/conf.d/ds.conf
COPY --from=builder /usr/share/fonts /usr/share/fonts
COPY develop/entrypoint-aloneoffice.sh /usr/local/bin/entrypoint-aloneoffice.sh

RUN rm -f /etc/nginx/sites-enabled/default \
          /etc/nginx/includes/ds-example.conf \
          /etc/nginx/includes/ds-adminpanel.conf && \
    mkdir -p /var/log/euro-office/documentserver/docservice \
             /var/lib/euro-office/documentserver/App_Data/cache/files && \
    chown -R ds:ds /var/www/euro-office/documentserver/web-apps \
                    /var/www/euro-office/documentserver/sdkjs \
                    /etc/euro-office/documentserver \
                    /var/log/euro-office \
                    /var/lib/euro-office && \
    chmod +x /usr/local/bin/entrypoint-aloneoffice.sh && \
    fc-cache -f && \
    nginx -t

EXPOSE 80
HEALTHCHECK --interval=10s --timeout=5s --retries=6 CMD curl -sf http://localhost/healthcheck || exit 1
ENTRYPOINT ["/usr/local/bin/entrypoint-aloneoffice.sh"]
