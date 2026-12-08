# SuiteCRM 8 en Easypanel

Imagen Docker de **SuiteCRM 8.10.2** (la estable más reciente) con Apache y PHP 8.3, pensada para desplegarse en **Easypanel** como servicio de tipo **App** desde GitHub. La base de datos **MariaDB** va en un servicio aparte del mismo proyecto.

- **Base:** `php:8.3-apache-bookworm`.
- **SuiteCRM:** el zip oficial de [SuiteCRM-Core releases](https://github.com/SuiteCRM/SuiteCRM-Core/releases), con su sha256 comprobado al construir la imagen.
- **Apache:** el web root apunta a `public/`, como recomienda la documentación oficial, y `mod_rewrite` está activo.
- **PHP:** `memory_limit 512M`, `upload_max_filesize 50M`, zona horaria `Europe/Madrid` (en `docker/php-suitecrm.ini`).
- **Procesos dentro del contenedor:** los gestiona `supervisord`.
  - Apache.
  - El planificador, que equivale al cron `bin/console schedulers:run` cada minuto.
  - El worker de tareas en segundo plano, `messenger:consume internal-async`, obligatorio desde la 8.10.

En el repositorio no hay ninguna contraseña. Todas se introducen en Easypanel o en el instalador de SuiteCRM.

---

## 1. Datos que vas a necesitar

Apúntalos en tu gestor de contraseñas. **No los subas al repositorio.**

| Dato | Ejemplo | Dónde se usa |
|---|---|---|
| Nombre de la base de datos | `suitecrm` | Servicio MariaDB e instalador |
| Usuario de MariaDB | `suitecrm` | Servicio MariaDB e instalador |
| Contraseña de MariaDB | (la que genere Easypanel) | Servicio MariaDB e instalador |
| Contraseña de root de MariaDB | (la que genere Easypanel) | Solo para administración |
| Host interno de MariaDB | lo muestra Easypanel; suele ser `proyecto_servicio`, p. ej. `crm_mariadb` | Instalador |
| Puerto de MariaDB | `3306` | Instalador |
| Dominio del CRM | `crm.tudominio.es` | Easypanel y DNS |
| URL del sitio | `https://crm.tudominio.es` | Instalador |
| Usuario y contraseña del administrador de SuiteCRM | elige uno que no sea `admin` | Instalador |

---

## 2. Pasos en Easypanel

### 2.1 Preparación
1. Sube este repositorio a GitHub como **privado** (comando al final).
2. En Easypanel, ve a **Settings** → **GitHub** y conecta tu cuenta con un token, para que pueda leer repositorios privados.
3. En tu DNS, crea un registro **A** para `crm.tudominio.es` que apunte a la IP del VPS.

### 2.2 Crear el proyecto
**+ Create project** → nombre `crm`, o el que prefieras.

### 2.3 Servicio MariaDB
1. Dentro del proyecto: **+ Service** → **MariaDB**.
2. Rellena el formulario:
   - **Service name:** `mariadb`
   - **Image:** `mariadb:11.4` (es una versión LTS y figura en la matriz de compatibilidad de SuiteCRM 8.10)
   - **Database name:** `suitecrm`
   - **User:** `suitecrm`
   - **Password** y **Root password:** deja las que genera Easypanel o pon unas largas
3. **Create**. Después, en la pestaña de credenciales del servicio, copia el **host interno** y el **puerto** (`3306`).
4. **No expongas el puerto de MariaDB a Internet.** SuiteCRM se conecta por la red interna del proyecto.

### 2.4 Servicio App (SuiteCRM)
1. **+ Service** → **App** → nombre `suitecrm`.
2. Pestaña **Source**:
   - **GitHub**
   - **Owner:** `alfonzovelazco`
   - **Repository:** `suitecrm-docker`
   - **Branch:** `main`
   - **Build path:** `/`
3. Pestaña **Build**: **Dockerfile**, con el archivo `Dockerfile`.
4. Pestaña **Mounts** → **Add volume**:
   - **Name:** `suitecrm-data`
   - **Mount path:** `/var/www/html`

   Hazlo **antes del primer despliegue**: si no, la instalación se pierde en cada redespliegue (ver apartado 3).
5. Pestaña **Domains** → **Add domain**:
   - **Host:** `crm.tudominio.es`
   - **HTTPS:** activado
   - **Port:** `80`
6. Opcional, en **Resources**: un límite de memoria de 1,5–2 GB es más que suficiente.
7. **Deploy**. En los logs debe aparecer `Primera ejecución: copiando SuiteCRM 8.10.2 al volumen…` y, poco después, `Copia terminada`.

### 2.5 Instalar SuiteCRM
1. Abre `https://crm.tudominio.es`. Se abre el instalador web.
2. Rellena:
   - **Base de datos:** el host interno, el puerto `3306`, el nombre `suitecrm`, el usuario `suitecrm` y su contraseña.
   - **URL:** `https://crm.tudominio.es`, con `https`.
   - **Administrador:** el usuario y la contraseña que elegiste.
3. Termina la instalación y entra con el administrador.

**Instalación por consola (alternativa).** Desde la pestaña **Console** del servicio App. Ten en cuenta que la contraseña queda en el historial de la consola:
```bash
su -s /bin/bash www-data -c './bin/console suitecrm:app:install \
  -u "TU_ADMIN" -p "TU_PASSWORD_ADMIN" \
  -U "suitecrm" -P "PASSWORD_MARIADB" -H "HOST_INTERNO" -N "suitecrm" \
  -S "https://crm.tudominio.es" -d "no"'
```

### 2.6 Después de instalar
Todo desde la pestaña **Console** del servicio App:

- **Procesos:** comprueba que el planificador y el worker están en marcha.
  ```bash
  supervisorctl -c /etc/supervisor/suitecrm.conf status
  ```
  Los tres procesos deben aparecer como `RUNNING`.
- **Tabla de tareas en segundo plano:** si el worker da error porque falta la tabla `messenger_messages`, créala así:
  ```bash
  su -s /bin/bash www-data -c 'php bin/console messenger:setup-transports'
  ```
  También puedes hacerlo desde **Admin** → **Repair** → **Quick Repair & Rebuild**.
- **URL del sitio:** comprueba que `site_url` empieza por `https://` en `public/legacy/config.php`.
- **Planificador:** en **Admin** → **Schedulers**, las tareas deben ir marcando su última ejecución.

---

## 3. Datos persistentes: qué montar

**Monta un único volumen en `/var/www/html`.**

SuiteCRM escribe en muchas rutas repartidas por su propio código. Además se actualiza **in situ**, sustituyendo sus archivos con su paquete de actualización. Montar solo algunas carpetas sueltas haría que se perdieran cambios o que fallaran las actualizaciones. Por eso todo SuiteCRM vive en el volumen.

La imagen solo aporta el entorno (Apache, PHP y extensiones) y el paquete original, que se copia al volumen **la primera vez**, cuando el volumen está vacío.

Dentro del volumen, lo importante está en:

| Qué | Ruta en el contenedor |
|---|---|
| Configuración de Symfony (conexión a la BD, claves) | `/var/www/html/.env.local` |
| Configuración de SuiteCRM | `/var/www/html/public/legacy/config.php` y `config_override.php` |
| Archivos subidos (8.x) | `/var/www/html/uploads/` y `/var/www/html/public/media-upload/` |
| Archivos subidos (módulos clásicos) | `/var/www/html/public/legacy/upload/` |
| Personalizaciones (Studio, Module Builder) | `/var/www/html/public/legacy/custom/` y `/var/www/html/extensions/` |
| Caché | `/var/www/html/cache/` y `/var/www/html/public/legacy/cache/` |
| Logs | `/var/www/html/logs/` |

---

## 4. Copias de seguridad

Haz **las dos** copias: la base de datos y el volumen de archivos. Los comandos se ejecutan por SSH en el VPS.

Para localizar los nombres de los contenedores:
```bash
docker ps --format '{{.Names}}' | grep -E 'mariadb|suitecrm'
```

### 4.1 Base de datos
```bash
DB_CONT=$(docker ps --format '{{.Names}}' | grep mariadb | head -1)
read -rsp "Contraseña de MariaDB (usuario suitecrm): " DBPASS; echo
docker exec -e MYSQL_PWD="$DBPASS" "$DB_CONT" \
  mariadb-dump --single-transaction --routines --triggers -u suitecrm suitecrm \
  | gzip > "suitecrm-db-$(date +%F).sql.gz"
unset DBPASS
```
`read -s` evita que la contraseña quede en el historial o se vea en pantalla.

**Restaurar** (sobrescribe la base de datos actual):
```bash
gunzip -c suitecrm-db-AAAA-MM-DD.sql.gz | docker exec -i -e MYSQL_PWD="$DBPASS" "$DB_CONT" mariadb -u suitecrm suitecrm
```

### 4.2 Archivos (volumen)
```bash
APP_CONT=$(docker ps --format '{{.Names}}' | grep suitecrm | grep -v mariadb | head -1)
docker run --rm --volumes-from "$APP_CONT" -v "$PWD":/backup debian:bookworm-slim \
  tar czf "/backup/suitecrm-files-$(date +%F).tar.gz" -C /var/www/html .
```

### 4.3 Fuera del servidor
Copia ambos archivos a otro sitio, por ejemplo con `scp` a tu ordenador o subiéndolos a un almacenamiento externo. Una copia que solo está en el mismo VPS no sirve si el VPS falla.

---

## 5. Actualizar SuiteCRM

Cambiar `SUITECRM_VERSION` en el `Dockerfile` **no actualiza** una instalación existente, porque el volumen manda. Para actualizar:

1. Haz las copias del apartado 4.
2. Sigue la guía oficial de actualización de SuiteCRM 8, con el paquete de actualización y `bin/console suitecrm:app:upgrade`.
3. Opcionalmente, actualiza también `SUITECRM_VERSION` y `SUITECRM_SHA256` en el `Dockerfile`, para que las instalaciones nuevas partan de la misma versión. El sha256 es el del zip oficial.

Los cambios de PHP o de Apache (`docker/`) sí se aplican al redesplegar.

---

## 6. Archivos del repositorio

| Archivo | Para qué |
|---|---|
| `Dockerfile` | Imagen: PHP 8.3 + Apache, extensiones y descarga de SuiteCRM |
| `docker/apache-suitecrm.conf` | Web root en `public/`, `AllowOverride All` y HTTPS detrás del proxy de Easypanel |
| `docker/php-suitecrm.ini` | Memoria, subidas, zona horaria y OPcache |
| `docker/entrypoint.sh` | Copia SuiteCRM al volumen la primera vez y ajusta permisos |
| `docker/supervisord.conf` | Arranca Apache, el planificador y el worker |
| `docker/scheduler.sh` | `schedulers:run` cada minuto, como `www-data` |
| `docker/messenger.sh` | Worker de tareas en segundo plano, como `www-data` |
