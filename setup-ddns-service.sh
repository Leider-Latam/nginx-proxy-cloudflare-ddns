#!/bin/bash

#######################################################
# Script de Configuración Automática del Servicio DDNS
# Configura el servicio y timer de systemd para el DDNS
#######################################################

set -e

# Colores
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Función de logging
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

log_error() {
    echo -e "${RED}[$(date '+%Y-%m-%d %H:%M:%S')] ERROR: $1${NC}"
}

log_success() {
    echo -e "${GREEN}[$(date '+%Y-%m-%d %H:%M:%S')] ✓ $1${NC}"
}

# Verificar si se ejecuta como root
if [ "$EUID" -ne 0 ]; then
    log_error "Este script debe ejecutarse como root"
    exit 1
fi

# Obtener la ruta del script
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log "Iniciando configuración del servicio DDNS..."
log "Directorio del proyecto: $SCRIPT_DIR"

# Verificar que los archivos de servicio existan
if [ ! -f "$SCRIPT_DIR/cloudflare-ddns.service" ]; then
    log_error "Archivo cloudflare-ddns.service no encontrado en $SCRIPT_DIR"
    exit 1
fi

if [ ! -f "$SCRIPT_DIR/cloudflare-ddns.timer" ]; then
    log_error "Archivo cloudflare-ddns.timer no encontrado en $SCRIPT_DIR"
    exit 1
fi

# Verificar que el script DDNS exista y sea ejecutable
if [ ! -f "$SCRIPT_DIR/ddns-update.sh" ]; then
    log_error "Archivo ddns-update.sh no encontrado en $SCRIPT_DIR"
    exit 1
fi

if [ ! -x "$SCRIPT_DIR/ddns-update.sh" ]; then
    log "Haciendo ejecutable ddns-update.sh..."
    chmod +x "$SCRIPT_DIR/ddns-update.sh"
fi

# Verificar que el archivo .env exista
if [ ! -f "$SCRIPT_DIR/.env" ]; then
    log_error "Archivo .env no encontrado en $SCRIPT_DIR"
    log_error "Por favor, copia .env.example a .env y configúralo"
    exit 1
fi

# Crear directorio de logs si no existe
if [ ! -d "$SCRIPT_DIR/logs" ]; then
    log "Creando directorio de logs..."
    mkdir -p "$SCRIPT_DIR/logs"
fi

# Copiar archivos de servicio a systemd
log "Copiando archivos de servicio a systemd..."

cp "$SCRIPT_DIR/cloudflare-ddns.service" /etc/systemd/system/
cp "$SCRIPT_DIR/cloudflare-ddns.timer" /etc/systemd/system/

# Actualizar la ruta en el archivo de servicio
log "Configurando rutas en el servicio..."

# Leer el archivo de servicio y reemplazar la ruta
SERVICE_FILE="/etc/systemd/system/cloudflare-ddns.service"

# Reemplazar WorkingDirectory
sed -i "s|WorkingDirectory=.*|WorkingDirectory=$SCRIPT_DIR|" "$SERVICE_FILE"

# Reemplazar ExecStart
sed -i "s|ExecStart=.*|ExecStart=$SCRIPT_DIR/ddns-update.sh|" "$SERVICE_FILE"

# Recargar systemd
log "Recargando configuración de systemd..."
systemctl daemon-reload

# Habilitar el timer
log "Habilitando el timer de DDNS..."
systemctl enable cloudflare-ddns.timer

# Iniciar el timer
log "Iniciando el timer de DDNS..."
systemctl start cloudflare-ddns.timer

# Verificar el estado
log "Verificando estado del servicio..."

if systemctl is-active cloudflare-ddns.timer > /dev/null; then
    log_success "Timer de DDNS iniciado correctamente"
else
    log_error "Error al iniciar el timer de DDNS"
    exit 1
fi

# Mostrar información final
log_success "Configuración completada con éxito!"

echo -e "${YELLOW}
========================================
Configuración del Servicio DDNS
========================================
${NC}"

echo -e "${GREEN}✓${NC} Archivos de servicio copiados a systemd"
echo -e "${GREEN}✓${NC} Timer configurado para ejecutarse cada 5 minutos"
echo -e "${GREEN}✓${NC} Servicio iniciado y habilitado"

echo -e "${YELLOW}
Para verificar el estado:
${NC}  systemctl status cloudflare-ddns.timer"

echo -e "${YELLOW}
Para ver los logs:
${NC}  journalctl -u cloudflare-ddns.service -f"

echo -e "${YELLOW}
Para ejecutar manualmente:
${NC}  sudo $SCRIPT_DIR/ddns-update.sh"

echo -e "${YELLOW}
========================================${NC}"

log_success "Script de configuración finalizado"

exit 0