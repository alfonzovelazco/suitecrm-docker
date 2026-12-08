# SuiteCRM 8 (Apache + PHP 8.3) para desplegar en Easypanel como servicio "App".
# La base de datos (MariaDB) va en un servicio aparte del mismo proyecto.
#
# Para cambiar de versión de SuiteCRM: actualiza SUITECRM_VERSION y SUITECRM_SHA256
# (sha256 del zip oficial de https://github.com/SuiteCRM/SuiteCRM-Core/releases).
# Ojo: cambiar la versión aquí NO actualiza una instalación ya hecha (ver README).

FROM php:8.3-apache-bookworm

ARG SUITECRM_VERSION=8.10.2
ARG SUITECRM_SHA256=ac4693d10ea2d6cd20b3256098781d134599d88878fb24e8dc127038d624f5a8

ENV SUITECRM_VERSION=${SUITECRM_VERSION} \
    APACHE_DOCUMENT_ROOT=/var/www/html/public \
    TZ=Europe/Madrid

# Extensiones que pide la guía oficial (webserver setup guide):
#   curl, intl, json, gd, mbstring, mysqli, pdo_mysql, openssl, soap, xml, zip (+ opcional ldap).
# curl, json, mbstring, openssl y xml ya vienen compiladas en la imagen oficial de PHP.
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      libicu-dev libpng-dev libjpeg62-turbo-dev libfreetype6-dev libwebp-dev \
      libzip-dev libxml2-dev libldap2-dev \
      unzip curl ca-certificates supervisor mariadb-client tzdata \
 && docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp \
 && docker-php-ext-configure ldap --with-libdir="lib/$(dpkg-architecture -qDEB_HOST_MULTIARCH)" \
 && docker-php-ext-install -j"$(nproc)" intl gd mysqli pdo_mysql soap zip ldap opcache bcmath \
 && rm -rf /var/lib/apt/lists/*

# Apache: web root en /public (lo recomienda la documentación para no exponer el resto),
# mod_rewrite para las rutas de la API y cabeceras del proxy de Easypanel (HTTPS).
COPY docker/apache-suitecrm.conf /etc/apache2/conf-available/suitecrm.conf
RUN a2enmod rewrite headers remoteip \
 && a2enconf suitecrm \
 && sed -ri 's!/var/www/html!${APACHE_DOCUMENT_ROOT}!g' /etc/apache2/sites-available/000-default.conf

# php.ini de producción + ajustes de SuiteCRM (memoria, subidas, zona horaria…)
RUN cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"
COPY docker/php-suitecrm.ini "$PHP_INI_DIR/conf.d/zz-suitecrm.ini"

# Descarga del paquete oficial (zip "instalable", con el front ya compilado: no hace falta Node),
# comprobación del sha256 y permisos de la guía oficial (downloading-installing, apartado 2.4).
# Se deja en /usr/src/suitecrm; el arranque lo copia al volumen la primera vez.
RUN curl -fsSL -o /tmp/suitecrm.zip \
      "https://github.com/SuiteCRM/SuiteCRM-Core/releases/download/v${SUITECRM_VERSION}/SuiteCRM-${SUITECRM_VERSION}.zip" \
 && echo "${SUITECRM_SHA256}  /tmp/suitecrm.zip" | sha256sum -c - \
 && mkdir -p /usr/src/suitecrm \
 && unzip -q /tmp/suitecrm.zip -d /usr/src/suitecrm \
 && rm /tmp/suitecrm.zip \
 && test "$(cat /usr/src/suitecrm/VERSION)" = "${SUITECRM_VERSION}" \
 && cd /usr/src/suitecrm \
 && find . -type d -exec chmod 2755 {} + \
 && find . -type f -exec chmod 0644 {} + \
 && chown -R www-data:www-data . \
 && chmod +x bin/console

COPY docker/supervisord.conf /etc/supervisor/suitecrm.conf
COPY docker/entrypoint.sh /usr/local/bin/suitecrm-entrypoint
COPY docker/scheduler.sh /usr/local/bin/suitecrm-scheduler
COPY docker/messenger.sh /usr/local/bin/suitecrm-messenger
RUN chmod 0755 /usr/local/bin/suitecrm-entrypoint /usr/local/bin/suitecrm-scheduler /usr/local/bin/suitecrm-messenger

# Todo SuiteCRM vive aquí: móntalo como volumen persistente en Easypanel.
VOLUME ["/var/www/html"]
WORKDIR /var/www/html
EXPOSE 80

HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
  CMD curl -fsS -o /dev/null http://127.0.0.1/ || exit 1

ENTRYPOINT ["suitecrm-entrypoint"]
CMD ["/usr/bin/supervisord", "-n", "-c", "/etc/supervisor/suitecrm.conf"]
