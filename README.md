# Nginx Proxy Manager con Dynamic DNS para Cloudflare

Este proyecto implementa un sistema completo para gestionar un proxy inverso con Nginx Proxy Manager, incluyendo un sistema de actualización automática de DNS (DDNS) para Cloudflare. El sistema está diseñado para ejecutarse en un entorno Docker y proporciona una solución robusta para gestionar dominios y certificados SSL.

## 📋 Descripción General

El proyecto consta de dos componentes principales:

1. **Nginx Proxy Manager**: Un panel de control web para gestionar fácilmente proxies inversos, redirecciones y certificados SSL.
2. **Cloudflare Dynamic DNS Updater**: Un script que actualiza automáticamente los registros DNS en Cloudflare cuando cambia la IP pública.

## 🎯 Características

- ✅ Panel de administración web para Nginx Proxy Manager
- ✅ Actualización automática de registros DNS en Cloudflare
- ✅ Soporte para múltiples registros DNS (wildcards, subdominios)
- ✅ Configuración basada en variables de entorno
- ✅ Ejecución programada mediante systemd timer
- ✅ Registro detallado de todas las operaciones
- ✅ Contenedores Docker para fácil despliegue

## 📁 Estructura del Proyecto

```
nginxproxy/
├── .env.example              # Plantilla de configuración
├── .gitignore               # Archivos excluidos de Git
├── cloudflare-ddns.service  # Servicio systemd para DDNS
├── cloudflare-ddns.timer    # Timer systemd para ejecución periódica
├── ddns-update.sh           # Script principal de actualización DDNS
├── docker-compose.yml       # Configuración de Docker
├── logs/                    # Directorios para logs
│   └── ddns.log             # Log de actualizaciones DDNS
├── setup-ddns-service.sh    # Script de configuración automática
├── LICENSE                  # Licencia MIT
└── README.md                # Este archivo
```

## 🚀 Requisitos Previos

- **Sistema Operativo**: Linux (Debian, Ubuntu o distribuciones compatibles)
- **Docker**: Docker y Docker Compose instalados
- Un dominio registrado en Cloudflare
- Credenciales de API de Cloudflare
- Conexión a Internet con IP pública

## 📦 Instalación y Configuración

### 1. Clonar el Repositorio

```bash
cd /usr/local
git clone https://github.com/tu-usuario/nginxproxy.git
cd nginxproxy
```

### 2. Configurar Variables de Entorno

Copiar el archivo de ejemplo y editarlo:

```bash
cp .env.example .env
nano .env
```

Configurar las siguientes variables en `.env`:

```env
# Dominio principal
DOMAIN=tudominio.com

# Credenciales de Cloudflare (elige solo una opción)
# Opción 1: API Token (RECOMENDADO)
CF_DNS_API_TOKEN=tu_token_de_api_de_cloudflare

# Opción 2: Global API Key (Legacy)
# CF_API_EMAIL=tu-email@example.com
# CF_API_KEY=tu_api_key_global

# Registros DNS a actualizar (separados por comas)
# @ = dominio raíz, * = wildcard
DDNS_RECORDS=@,*.app,*.api

# Configuración de la base de datos (opcional)
DB_POSTGRES_HOST=db
DB_POSTGRES_PORT=5432
DB_POSTGRES_USER=npm
DB_POSTGRES_PASSWORD=npmpass
DB_POSTGRES_NAME=npm

# Zona horaria (opcional)
TZ=America/Santiago
```

### 3. Configurar Permisos

```bash
chmod +x ddns-update.sh
chmod 600 .env   # contiene el token: sólo su dueño debe leerlo
mkdir -p logs
```

### 4. Configurar Servicios systemd (Método Manual)

Copiar los archivos de servicio a systemd:

```bash
sudo cp cloudflare-ddns.service /etc/systemd/system/
sudo cp cloudflare-ddns.timer /etc/systemd/system/
```

Recargar systemd y habilitar el timer:

```bash
sudo systemctl daemon-reload
sudo systemctl enable cloudflare-ddns.timer
sudo systemctl start cloudflare-ddns.timer
```

### 4. Configurar Servicios systemd (Método Automático - Recomendado)

Ejecutar el script de configuración automática:

```bash
sudo ./setup-ddns-service.sh
```

El script realizará automáticamente:
- Verificación de requisitos
- Configuración de permisos
- Copia de archivos de servicio
- Configuración de rutas
- Activación del timer
- Verificación del servicio

### 5. Iniciar Contenedores Docker

```bash
sudo docker-compose up -d
```

## 🔄 Sistema de Actualización DDNS

El script `ddns-update.sh` se encarga de:

1. **Obtener la IP pública actual** utilizando múltiples servicios para mayor confiabilidad
2. **Comparar con la IP almacenada** para detectar cambios
3. **Actualizar registros DNS en Cloudflare** cuando la IP cambia
4. **Crear registros DNS** si no existen
5. **Registrar todas las operaciones** en `logs/ddns.log`

### Funcionamiento

- Se ejecuta automáticamente cada 5 minutos mediante el timer de systemd
- Solo realiza actualizaciones cuando detecta un cambio en la IP pública
- Soporta múltiples registros DNS (ej: `@`, `*.app`, `*.api`)
- Utiliza la API de Cloudflare para actualizaciones rápidas

### Ejemplo de Log

```
[2025-12-22 02:40:00] Iniciando verificación de IP...
[2025-12-22 02:40:01] IP pública detectada: 203.0.113.45
[2025-12-22 02:40:02] IP cambió: 203.0.113.44 → 203.0.113.45
[2025-12-22 02:40:03] Zone ID obtenido: abc123...
[2025-12-22 02:40:04] Procesando registro: @
[2025-12-22 02:40:05] ✓ Actualizado tudominio.com → 203.0.113.45
[2025-12-22 02:40:06] Procesando registro: *.app
[2025-12-22 02:40:07] ✓ Actualizado *.app.tudominio.com → 203.0.113.45
[2025-12-22 02:40:08] Proceso completado
```

## 🖥️ Nginx Proxy Manager

### Acceso al Panel de Administración

Después de iniciar los contenedores Docker:

- **URL**: `http://tudominio.com:81` o `http://tu-ip:81`
- **Usuario por defecto**: `admin@example.com`
- **Contraseña por defecto**: `changeme`

### Características Principales

- **Proxy Hosts**: Configura dominios y subdominios con sus respectivos destinos
- **Redirecciones**: Crea redirecciones 301/302
- **Certificados SSL**: Genera y renueva certificados Let's Encrypt automáticamente
- **Acceso Controlado**: Configura listas de acceso por IP
- **Dashboard**: Visualiza el estado de todos tus servicios

### Configuración Recomendada

1. **Cambiar credenciales de administrador** inmediatamente después del primer inicio
2. **Configurar certificados SSL** para todos los dominios
3. **Crear hosts proxy** para cada servicio que desees exponer
4. **Configurar redirecciones** HTTP → HTTPS para mayor seguridad

## 🛡️ Seguridad

### Recomendaciones

1. **Protege el puerto 81**: Usa un firewall para restringir el acceso al panel de administración
2. **Cambia las credenciales por defecto**: Modifica el usuario y contraseña de Nginx Proxy Manager
3. **Usa API Token de Cloudflare**: Es más seguro que el Global API Key
4. **Restringe permisos**: El script DDNS debe ejecutarse como root, pero asegúrate de que solo usuarios autorizados puedan modificarlo
5. **Monitorea los logs**: Revisa periódicamente `logs/ddns.log` para detectar actividades sospechosas

## 🔧 Solución de Problemas

### Problemas Comunes

**1. El script DDNS no se ejecuta:**
- Verifica que el timer esté activo: `systemctl status cloudflare-ddns.timer`
- Revisa los logs: `journalctl -u cloudflare-ddns.service -f`
- Asegúrate de que el archivo `.env` tenga los permisos correctos (`600`, del usuario que corre el script)

**2. Errores de API de Cloudflare:**
- Verifica que las credenciales en `.env` sean correctas
- Asegúrate de que el dominio esté correctamente registrado en Cloudflare
- Revisa que el API Token tenga permisos para la zona DNS

**3. Contenedores Docker no inician:**
- Verifica los logs: `docker-compose logs`
- Asegúrate de que los puertos 80, 443 y 81 no estén en uso
- Verifica que Docker tenga permisos para crear los volúmenes

## 📊 Ejemplos de Configuración

### Configuración para Múltiples Subdominios

```env
DOMAIN=tudominio.com
DDNS_RECORDS=@,*.app,*.api,*.dev,www
```

Esto actualizará:
- `tudominio.com` (raíz)
- `*.app.tudominio.com` (todos los subdominios .app)
- `*.api.tudominio.com` (todos los subdominios .api)
- `*.dev.tudominio.com` (todos los subdominios .dev)
- `www.tudominio.com` (www)

### Configuración con API Token de Cloudflare

1. Ve a Cloudflare Dashboard → My Profile → API Tokens
2. Crea un nuevo token con permisos:
   - Zone → DNS → Edit
   - Zone → Zone → Read
3. Copia el token y configúralo en `.env`:

```env
CF_DNS_API_TOKEN=tu_token_de_api_de_cloudflare_aqui
```

## 📝 Notas Adicionales

- El script DDNS almacena la última IP conocida en `.current_ip` para evitar actualizaciones innecesarias
- Los certificados SSL se almacenan en el volumen `letsencrypt/`
- La base de datos PostgreSQL se almacena en el volumen `postgresql/`
- Los datos de configuración de Nginx Proxy Manager se almacenan en el volumen `data/`

## 🤝 Contribución

Si deseas contribuir a este proyecto:

1. Haz un fork del repositorio
2. Crea una rama para tu característica: `git checkout -b feature/nueva-caracteristica`
3. Realiza tus cambios y haz commit: `git commit -m "Añade nueva característica"`
4. Haz push a la rama: `git push origin feature/nueva-caracteristica`
5. Abre un Pull Request

## 📄 Licencia

Este proyecto está bajo la Licencia MIT. Consulta el archivo LICENSE para más detalles.

---

**Autor:** LeiderLatam
**Email:** hola@leider.io
**Web:** info@leider.io

💙 Hecho con ❤️ en Chile

**© 2025 LeiderLatam** - Sistema de Proxy Inverso con Dynamic DNS para Cloudflare