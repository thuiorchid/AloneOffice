# SPDX-FileCopyrightText: Euro-Office contributors
# SPDX-License-Identifier: AGPL-3.0-only
#
# AloneOffice — Multi-stage single-container Office Suite (Word + Spreadsheets + Presentations + PDF).
# Runs nginx + single-process Node.js (DocService + in-process FileConverter + x2t)
# with zero PostgreSQL, zero RabbitMQ, and zero Redis.
# Includes MS Core Fonts, 100 curated Google Fonts families, URW/TeX Gyre Office equivalents,
# pruned Latin-focused font menu, /custom-fonts auto-indexing, and /opencloud-init.sh bootstrap.

ARG BASE_IMAGE=ghcr.io/euro-office/documentserver:latest-dev
FROM ${BASE_IMAGE} AS builder

WORKDIR /develop

ENV PRODUCT_PROFILE=office-suite \
    PRODUCT_VERSION=9.4.0 \
    THEME=euro-office \
    APP_TITLE_TEXT=AloneOffice

# 1. Install MS Core Fonts (EULA pre-accepted) + URW Base35 & TeX Gyre (Century Gothic / Helvetica / Courier equivalents)
RUN echo "ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true" | debconf-set-selections && \
    apt-get update -qq && \
    apt-get install -y --no-install-recommends --reinstall \
      ttf-mscorefonts-installer \
      fonts-urw-base35 \
      fonts-texgyre && \
    rm -rf /var/lib/apt/lists/*

# 2. Build office-suite web-apps (cached independently of font/entrypoint scripts)
COPY web-apps /develop/web-apps
COPY sdkjs /develop/sdkjs
COPY document-formats /develop/document-formats
RUN cd /develop/web-apps/build && \
    npm ci && \
    BUILD_ROOT=/var/www/euro-office/documentserver node scripts/build-pipeline.js

# 3. Install production server dependencies & prune excluded apps
COPY server /develop/server
RUN cd /develop/server/Common && npm install --omit=dev && \
    cd /develop/server/FileConverter && npm install --omit=dev && \
    cd /develop/server/DocService && npm install --omit=dev && \
    rm -rf \
      /var/www/euro-office/documentserver/web-apps/apps/visioeditor \
      /var/www/euro-office/documentserver/web-apps/apps/documenteditor/forms \
      /var/www/euro-office/documentserver/sdkjs/visio \
      /var/www/euro-office/documentserver/server/AdminPanel \
      /var/www/euro-office/documentserver/server/Metrics \
      /var/www/euro-office/documentserver-example && \
    cp -a /develop/server /var/www/euro-office/documentserver/server-src && \
    cp -a /var/www/euro-office/documentserver/server/FileConverter/bin /var/www/euro-office/documentserver/server-src/FileConverter/bin && \
    cp -a /var/www/euro-office/documentserver/server/FileConverter/lib /var/www/euro-office/documentserver/server-src/FileConverter/lib 2>/dev/null || true && \
    cp -a /var/www/euro-office/documentserver/server/tools/. /var/www/euro-office/documentserver/server-src/tools/ && \
    rm -rf /var/www/euro-office/documentserver/server && \
    mv /var/www/euro-office/documentserver/server-src /var/www/euro-office/documentserver/server

# 4. Curate /custom-fonts (100 Google Fonts + Office metric equivalents) & prune ~110 non-Latin core-fonts
COPY scripts/fetch-curated-fonts.mjs /develop/scripts/fetch-curated-fonts.mjs
RUN mkdir -p /custom-fonts/google-fonts /custom-fonts/office-equivalents /var/www/euro-office/Data && \
    ln -sfn /custom-fonts /var/www/euro-office/Data/custom-fonts && \
    node /develop/scripts/fetch-curated-fonts.mjs /custom-fonts && \
    dpkg -L fonts-urw-base35 fonts-texgyre | grep -iE '\.(otf|ttf)$' | xargs -I{} cp -f {} /custom-fonts/office-equivalents/ && \
    rm -rf /usr/share/fonts/opentype/urw-base35 /usr/share/texmf/fonts/opentype/public/tex-gyre /usr/share/fonts/X11/Type1 && \
    for d in caladea crosextra gentium-basic; do \
      if [ -d "/var/www/euro-office/documentserver/core-fonts/$d" ]; then \
        mv "/var/www/euro-office/documentserver/core-fonts/$d" "/custom-fonts/office-equivalents/$d"; \
      fi; \
    done && \
    cd /var/www/euro-office/documentserver/core-fonts && \
    for item in *; do \
      case "$item" in \
        ASC.ttf|README.md|ancient-scripts|asana|openoffice|dejavu|freefont|liberation|noto) ;; \
        *) rm -rf "$item" ;; \
      esac; \
    done && \
    if [ -d /var/www/euro-office/documentserver/core-fonts/noto ]; then \
      cd /var/www/euro-office/documentserver/core-fonts/noto && \
      for n in *; do \
        case "$n" in \
          LICENSE.txt|NotoColorEmoji|NotoEmoji-Regular.ttf|NotoSans|NotoSerif) ;; \
          *) rm -rf "$n" ;; \
        esac; \
      done; \
    fi && \
    rm -rf /var/www/euro-office/documentserver/fonts/* && \
    fc-cache -f && \
    /usr/bin/documentserver-generate-allfonts.sh || true && \
    cp -f /var/www/euro-office/documentserver/sdkjs/common/AllFonts.js \
          /var/www/euro-office/documentserver/server/FileConverter/bin/AllFonts.js

# ==============================================================================
# Runtime Stage — Minimal Ubuntu 24.04 with nginx, Node.js, curated fonts & tools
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
      libatomic1 \
      util-linux && \
    rm -rf /var/lib/apt/lists/* && \
    groupadd -r ds && useradd -r -g ds -s /bin/bash ds

COPY --from=builder /usr/bin/node /usr/bin/node
COPY --from=builder /usr/bin/documentserver-generate-allfonts.sh /usr/bin/documentserver-generate-allfonts.sh
COPY --from=builder /usr/bin/documentserver-flush-cache.sh /usr/bin/documentserver-flush-cache.sh
COPY --from=builder /var/www/euro-office/documentserver /var/www/euro-office/documentserver
COPY --from=builder /etc/euro-office/documentserver /etc/euro-office/documentserver
COPY --from=builder /etc/nginx/includes /etc/nginx/includes
COPY --from=builder /etc/nginx/conf.d/ds.conf /etc/nginx/conf.d/ds.conf
COPY --from=builder /usr/share/fonts/truetype/msttcorefonts /usr/share/fonts/truetype/msttcorefonts
COPY --from=builder /custom-fonts /usr/share/aloneoffice/default-custom-fonts
COPY --from=builder /custom-fonts /custom-fonts
COPY develop/opencloud-init.sh /usr/share/aloneoffice/opencloud-init.sh
COPY develop/entrypoint-aloneoffice.sh /usr/local/bin/entrypoint-aloneoffice.sh

RUN rm -f /etc/nginx/sites-enabled/default \
          /etc/nginx/includes/ds-example.conf \
          /etc/nginx/includes/ds-adminpanel.conf && \
    printf 'location = /opencloud-init.sh {\n  default_type text/x-shellscript;\n  alias /usr/share/aloneoffice/opencloud-init.sh;\n}\n' \
      > /etc/nginx/includes/ds-aloneoffice.conf && \
    mkdir -p /var/log/euro-office/documentserver/docservice \
             /var/lib/euro-office/documentserver/App_Data/cache/files \
             /var/www/euro-office/Data && \
    ln -sfn /custom-fonts /var/www/euro-office/Data/custom-fonts && \
    touch /custom-fonts/.seeded && \
    find -L /custom-fonts -type f \( -iname '*.ttf' -o -iname '*.otf' -o -iname '*.ttc' \) -printf '%P:%s\n' \
      | sort | sha256sum | awk '{print $1}' > /var/www/euro-office/documentserver/fonts/.custom-fonts.sha256 && \
    chown -R ds:ds /var/www/euro-office/documentserver/web-apps \
                    /var/www/euro-office/documentserver/sdkjs \
                    /var/www/euro-office/documentserver/fonts \
                    /etc/euro-office/documentserver \
                    /var/log/euro-office \
                    /var/lib/euro-office \
                    /custom-fonts \
                    /var/www/euro-office/Data && \
    chmod +x /usr/local/bin/entrypoint-aloneoffice.sh \
             /usr/share/aloneoffice/opencloud-init.sh \
             /usr/bin/documentserver-generate-allfonts.sh \
             /usr/bin/documentserver-flush-cache.sh && \
    sed -i 's/^user www-data;/user ds;/' /etc/nginx/nginx.conf && \
    fc-cache -f && \
    nginx -t

EXPOSE 80
HEALTHCHECK --interval=10s --timeout=5s --start-period=90s --retries=6 CMD curl -sf http://localhost/healthcheck || exit 1
ENTRYPOINT ["/usr/local/bin/entrypoint-aloneoffice.sh"]
