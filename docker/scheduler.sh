#!/usr/bin/env bash
# Planificador de SuiteCRM: equivale al cron "* * * * * bin/console schedulers:run".
# Se ejecuta como www-data (lo pide la documentación) y espera a que SuiteCRM esté instalado.
cd /var/www/html
while true; do
  if [ -f public/legacy/config.php ]; then
    php bin/console schedulers:run > /dev/null 2>&1 || echo "[scheduler] schedulers:run terminó con error" >&2
  fi
  sleep 60
done
