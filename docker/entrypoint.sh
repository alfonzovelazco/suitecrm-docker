#!/usr/bin/env bash
# Arranque del contenedor: la primera vez copia SuiteCRM al volumen persistente.
set -euo pipefail

APP_DIR=/var/www/html
SRC_DIR=/usr/src/suitecrm

if [ ! -f "$APP_DIR/VERSION" ]; then
  if [ -n "$(ls -A "$APP_DIR" 2>/dev/null | grep -v '^lost+found$' || true)" ]; then
    echo "[suitecrm] ERROR: $APP_DIR no está vacío y no contiene SuiteCRM. No se toca nada." >&2
    exit 1
  fi
  echo "[suitecrm] Primera ejecución: copiando SuiteCRM $SUITECRM_VERSION al volumen…"
  cp -a "$SRC_DIR/." "$APP_DIR/"
  chown -R www-data:www-data "$APP_DIR"
  echo "[suitecrm] Copia terminada. Abre el dominio en el navegador para instalar."
else
  INSTALLED="$(cat "$APP_DIR/VERSION")"
  if [ "$INSTALLED" != "$SUITECRM_VERSION" ]; then
    echo "[suitecrm] Aviso: el volumen tiene SuiteCRM $INSTALLED y la imagen trae $SUITECRM_VERSION."
    echo "[suitecrm] El volumen manda. Para actualizar, sigue el procedimiento de actualización del README."
  fi
fi

# Carpetas que SuiteCRM necesita escribir (por si el volumen viene de una copia con otro dueño)
for d in cache logs uploads public/media-upload public/legacy/cache public/legacy/upload public/legacy/custom; do
  mkdir -p "$APP_DIR/$d"
  chown -R www-data:www-data "$APP_DIR/$d"
done

exec "$@"
