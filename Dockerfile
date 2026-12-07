# syntax=docker/dockerfile:1
# ===========================================================================
# ILIAS 11.4 application image - ABS University eCampus
# ---------------------------------------------------------------------------
# PHP 8.3 FPM on Alpine, ILIAS 11.4 fetched from the pinned upstream release
# tarball. The image contains the code tree only; all state lives on volumes:
#   /var/www/ilias-data                      uploaded files, logs, tmp
#   /var/www/ilias/public/data               client.ini.php, error logs
#   /var/www/ilias/public/Customizing        plugins and skins
# which is what makes a redeploy replace code without touching data or plugins.
#
# The tarball is the "prepacked" ILIAS release: it already carries vendor/ and
# the generated public/ tree, so no composer install or npm build runs here.
# Composer stays in the image because installing a plugin requires rebuilding
# the classmap (`composer du`) inside the running container.
# ===========================================================================
FROM php:8.3-fpm-alpine3.20

ARG ILIAS_VERSION=11.4
# sha256 of ILIAS-11.4.tar.gz, measured 2026-12-05. The build verifies the
# download against it, so "11.4" means one tree and not whatever the release
# asset is today. Changing ILIAS_VERSION requires updating this digest; the
# build fails loudly instead of silently accepting a different tree.
ARG ILIAS_SHA256=018caf69504e4c1568176a8fd0bc20fa0ed2b8b2e66c7b3944f3451d2a2e7589
ARG COMPOSER_VERSION=2.8

ENV TZ=Africa/Algiers \
    ILIAS_APP_DIR=/var/www/ilias \
    ILIAS_DATA_DIR=/var/www/ilias-data \
    ILIAS_TEMPLATE_DIR=/opt/ecampus/templates

# ---------------------------------------------------------------------------
# Runtime and build dependencies
#
# No wkhtmltopdf: Alpine 3.20 dropped the package, so an image that asked for it
# did not build at all ("unable to select packages: wkhtmltopdf"). PDF export
# therefore has no local engine here; ILIAS writes PDFs through an external
# service if the sheet asks for one, and ghostscript + imagick are present for
# the image and postscript paths.
# ---------------------------------------------------------------------------
RUN apk add --no-cache \
        bash curl git unzip zip tar su-exec \
        netcat-openbsd mysql-client procps gettext tzdata \
        icu-data-full icu-libs \
        imagemagick ghostscript \
        libxml2 libzip oniguruma libpng libjpeg-turbo freetype libwebp libxpm libxslt \
        libsodium \
        jq \
    && apk add --no-cache --virtual .build-deps \
        $PHPIZE_DEPS \
        libxml2-dev libzip-dev oniguruma-dev curl-dev \
        libpng-dev libjpeg-turbo-dev freetype-dev libwebp-dev libxpm-dev \
        libxslt-dev icu-dev imagemagick-dev libsodium-dev \
    && docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp --with-xpm \
    && docker-php-ext-install -j"$(nproc)" \
        bcmath exif gd intl mbstring opcache pdo pdo_mysql sodium xsl zip \
    && pecl install imagick redis \
    && docker-php-ext-enable imagick redis \
    && apk del .build-deps \
    && rm -rf /var/cache/apk/* /tmp/pear

COPY --from=composer:2.8 /usr/bin/composer /usr/bin/composer

# ---------------------------------------------------------------------------
# ILIAS code tree (pinned release)
# ---------------------------------------------------------------------------
RUN set -eux; \
    mkdir -p "${ILIAS_APP_DIR}"; \
    curl -fsSL --retry 3 -o /tmp/ilias.tar.gz \
        "https://github.com/ILIAS-eLearning/ILIAS/releases/download/v${ILIAS_VERSION}/ILIAS-${ILIAS_VERSION}.tar.gz"; \
    if [ -n "${ILIAS_SHA256}" ]; then \
        echo "${ILIAS_SHA256}  /tmp/ilias.tar.gz" | sha256sum -c -; \
    fi; \
    tar -xzf /tmp/ilias.tar.gz -C "${ILIAS_APP_DIR}" --strip-components=1 "ILIAS-${ILIAS_VERSION}"; \
    rm -f /tmp/ilias.tar.gz; \
    test -f "${ILIAS_APP_DIR}/cli/setup.php" \
        || { echo "ERROR: cli/setup.php missing - the downloaded tree is not an ILIAS 11 release" >&2; exit 1; }; \
    if [ ! -d "${ILIAS_APP_DIR}/public" ] || [ ! -d "${ILIAS_APP_DIR}/vendor" ]; then \
        echo "Prepacked tree incomplete; running composer install --no-dev"; \
        cd "${ILIAS_APP_DIR}" && composer install --no-dev --no-interaction --prefer-dist; \
    fi

# ---------------------------------------------------------------------------
# Writable state directories. Public/Customizing is the ILIAS 11 plugin and
# skin root ([ILIAS-11] public/Customizing/global/plugins/<Component>/...).
# ---------------------------------------------------------------------------
RUN set -eux; \
    mkdir -p \
        "${ILIAS_APP_DIR}/public/data" \
        "${ILIAS_APP_DIR}/public/Customizing/global/plugins" \
        "${ILIAS_APP_DIR}/public/Customizing/global/skin" \
        "${ILIAS_DATA_DIR}/files" \
        "${ILIAS_DATA_DIR}/tmp" \
        "${ILIAS_DATA_DIR}/logs" \
        "${ILIAS_DATA_DIR}/index" \
        "${ILIAS_DATA_DIR}/certificates" \
        "${ILIAS_DATA_DIR}/exports" \
        "${ILIAS_DATA_DIR}/imports" \
        "${ILIAS_DATA_DIR}/webdav" \
        "${ILIAS_DATA_DIR}/config" \
        /opt/ecampus/plugins; \
    chown -R www-data:www-data \
        "${ILIAS_APP_DIR}/public/data" \
        "${ILIAS_APP_DIR}/public/Customizing" \
        "${ILIAS_DATA_DIR}"; \
    chmod -R 2775 "${ILIAS_DATA_DIR}"; \
    chmod 2775 "${ILIAS_APP_DIR}/public/data" "${ILIAS_APP_DIR}/public/Customizing"

# ---------------------------------------------------------------------------
# PHP-FPM: TCP on 9000, so the nginx container reaches this one over the
# compose network. A unix socket cannot be shared between two containers
# without a volume, which is why the previous socket configuration could never
# have served a request from ilias-nginx.
# ---------------------------------------------------------------------------
RUN set -eux; \
    sed -i 's|^listen = .*|listen = 9000|' /usr/local/etc/php-fpm.d/www.conf; \
    sed -i 's|^user = .*|user = www-data|' /usr/local/etc/php-fpm.d/www.conf; \
    sed -i 's|^group = .*|group = www-data|' /usr/local/etc/php-fpm.d/www.conf

# ---------------------------------------------------------------------------
# Entrypoint, templates, health check
# ---------------------------------------------------------------------------
# client.ini.php is not a template any more: cli/setup.php install creates it
# (with the [system] ids) and the entrypoint only patches keys in the file it
# finds. A rendered stand-in would look installed and block a later install.
COPY ilias.ini.php minimal-config.json /opt/ecampus/templates/
COPY ilias-setup-roles.sql /opt/ecampus/sql/ilias-setup-roles.sql
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
COPY healthcheck.sh /healthcheck.sh
COPY sync-plugins.sh /opt/ecampus/sync-plugins.sh
COPY plugins/plugins.tsv /opt/ecampus/plugins/plugins.tsv
COPY plugins/README.md /opt/ecampus/plugins/README.md
COPY ABS-custom.variables.less /opt/ecampus/branding/ABS-custom.variables.less

RUN chmod 755 /usr/local/bin/docker-entrypoint.sh /healthcheck.sh /opt/ecampus/sync-plugins.sh

WORKDIR /var/www/ilias
EXPOSE 9000

# A first start runs the ILIAS setup, which can take minutes; the start period
# covers it so the container is not marked unhealthy while it is installing.
HEALTHCHECK --interval=30s --timeout=10s --start-period=300s --retries=5 \
    CMD ["/healthcheck.sh"]

ENTRYPOINT ["docker-entrypoint.sh"]
CMD ["php-fpm"]
