#!/usr/bin/env bash
# Worker de tareas en segundo plano (Symfony Messenger, SuiteCRM 8.10+).
# Espera a que SuiteCRM esté instalado; supervisord lo reinicia al terminar cada hora.
cd /var/www/html
until [ -f public/legacy/config.php ]; do sleep 30; done
exec php bin/console messenger:consume internal-async --time-limit=3600 --memory-limit=256M
