# ===========================================================================
# Dockerfile - ILIAS 11.x for Coolify (PHP 8.3 + Java 17)
# ===========================================================================

FROM php:8.3-fpm-alpine3.20

# Prevent interactive prompts during apt/apk install
ENV DEBIAN_FRONTEND=noninteractive
ENV APACHE_CONFDIR="/etc/apache2"

# Install system dependencies
RUN apk add --no-cache \
    # PHP extensions
    imagemagick-dev \
    libxml2-dev \
    libzip-dev \
    oniguruma-dev \
    freetype-dev \
    libjpeg-turbo-dev \
    libpng-dev \
    libwebp-dev \
    libxpm-dev \
    ttf-dejavu \
    \
    # Java 17 LTS for RPC server
    openjdk17-jre-headless \
    \
    # Build tools
    gcc \
    g++ \
    make \
    pkgconfig \
    \
    # Runtime tools
    curl \
    wget \
    unzip \
    git \
    openssh-client \
    su-exec \
    bash \
    netcat-openbsd \
    mysql-client \
    procps \
    gettext \
    \
    # wkhtmltopdf dependencies
    qt5-qtbase \
    qt5-qtgraphicaleffects \
    qt5-qtsvg \
    \
    # Misc
    tzdata \
    icu-data-full \
    cronie \
    && rm -rf /var/cache/apk/*

# Install wkhtmltopdf
RUN wget -q https://github.com/wkhtmltopdf/packaging/releases/download/0.12.6.1-3/wkhtmltox_0.12.6.1-3.jammy_amd64.deb \
    -O /tmp/wkhtmltox.deb \
    && apk add --no-cache /tmp/wkhtmltox.deb \
    && rm /tmp/wkhtmltox.deb \
    || apk add --no-cache wkhtmltopdf

# Install PHP extensions
RUN docker-php-ext-configure gd \
    --with-freetype --with-jpeg --with-webp --with-xpm \
    && docker-php-ext-install \
        gd \
        intl \
        mbstring \
        pdo \
        pdo_mysql \
        zip \
        exif \
        opcache \
        bcmath \
        sodium \
    && pecl install imagick redis \
    && docker-php-ext-enable imagick redis

# Install Composer
COPY --from=composer:latest /usr/bin/composer /usr/bin/composer
RUN composer --version

# Set timezone
ENV TZ=Africa/Algiers
RUN ln -snf /usr/share/zoneinfo/$TZ /etc/localtime && echo $TZ > /etc/timezone

# Create ILIAS directories
RUN mkdir -p \
    /var/www/ilias \
    /var/www/ilias-data/files \
    /var/www/ilias-data/images \
    /var/www/ilias-data/logs \
    /var/www/ilias-data/tmp \
    /var/www/ilias-data/index \
    /var/www/ilias-data/certificates \
    /var/www/ilias-data/exports \
    /var/www/ilias-data/imports \
    /var/www/ilias-data/webdav \
    /var/www/ilias-data/config \
    /var/www/ilias/Customizing \
    /var/www/ilias/Customizing/global/skin/ABS \
    /var/www/ilias/Customizing/plugins \
    && chmod -R 775 /var/www/ilias-data

# Create runtime user
RUN addgroup -g 1000 www-data && adduser -u 1000 -G www-data -s /bin/sh -D www-data 2>/dev/null || true

# Copy ILIAS application files (mounted via volume in docker-compose)
WORKDIR /var/www/ilias

# Copy entrypoint script
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

# Copy healthcheck script
COPY healthcheck.sh /healthcheck.sh
RUN chmod +x /healthcheck.sh

HEALTHCHECK --interval=30s --timeout=10s --retries=3 --start-period=60s \
    CMD-SHELL "/healthcheck.sh"

# Copy configuration templates
COPY ilias.ini.php /var/www/ilias-data/config/ilias.ini.php.template
COPY client.ini.php /var/www/ilias-data/config/client.ini.php.template
COPY ilServer.properties /var/www/ilias-data/config/ilServer.properties.template
COPY minimal-config.json /var/www/ilias-data/config/minimal-config.json.template
COPY ilias-rest-bridge-jwt.php /var/www/ilias/ilias-rest-bridge-jwt.php
COPY ABS-custom.variables.less /var/www/ilias/Customizing/global/skin/ABS/

# Configure PHP-FPM to listen on Unix socket for nginx
RUN sed -i 's|^listen = .*|listen = /run/php/php-fpm.sock|' /usr/local/etc/php-fpm.d/www.conf && \
    sed -i 's|^;listen.owner = .*|listen.owner = www-data|' /usr/local/etc/php-fpm.d/www.conf && \
    sed -i 's|^;listen.group = .*|listen.group = www-data|' /usr/local/etc/php-fpm.d/www.conf && \
    sed -i 's|^;listen.mode = .*|listen.mode = 0660|' /usr/local/etc/php-fpm.d/www.conf && \
    sed -i 's|^user = .*|user = www-data|' /usr/local/etc/php-fpm.d/www.conf && \
    sed -i 's|^group = .*|group = www-data|' /usr/local/etc/php-fpm.d/www.conf && \
    mkdir -p /run/php && chown www-data:www-data /run/php

# Health check (verify PHP-FPM process is running)
HEALTHCHECK --interval=30s --timeout=10s --start-period=40s --retries=3 \
    CMD pgrep -f php-fpm > /dev/null || exit 1

# Set entrypoint
ENTRYPOINT ["docker-entrypoint.sh"]
CMD ["php-fpm"]
