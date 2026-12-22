#!/bin/bash

#######################################################
# Cloudflare Dynamic DNS Updater
# Actualiza automáticamente los registros DNS en Cloudflare
# cuando la IP pública cambia
#######################################################

set -e

# Configuración
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${SCRIPT_DIR}/.env"
IP_CACHE_FILE="${SCRIPT_DIR}/.current_ip"
LOG_FILE="${SCRIPT_DIR}/logs/ddns.log"

# Colores
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Función de logging
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

log_error() {
    echo -e "${RED}[$(date '+%Y-%m-%d %H:%M:%S')] ERROR: $1${NC}" | tee -a "$LOG_FILE"
}

log_success() {
    echo -e "${GREEN}[$(date '+%Y-%m-%d %H:%M:%S')] ✓ $1${NC}" | tee -a "$LOG_FILE"
}

# Cargar variables de entorno
if [ ! -f "$CONFIG_FILE" ]; then
    log_error "Archivo .env no encontrado en $CONFIG_FILE"
    exit 1
fi

source "$CONFIG_FILE"

# Función para construir headers de autenticación
get_auth_header() {
    if [ -n "$CF_DNS_API_TOKEN" ]; then
        # Usar API Token (método recomendado)
        echo "Authorization: Bearer ${CF_DNS_API_TOKEN}"
    elif [ -n "$CF_API_EMAIL" ] && [ -n "$CF_API_KEY" ]; then
        # Usar Global API Key (método legacy)
        echo "X-Auth-Email: ${CF_API_EMAIL}|X-Auth-Key: ${CF_API_KEY}"
    else
        return 1
    fi
}

# Verificar variables requeridas
if [ -z "$DOMAIN" ]; then
    log_error "DOMAIN debe estar configurado en .env"
    exit 1
fi

if [ -z "$CF_DNS_API_TOKEN" ] && { [ -z "$CF_API_EMAIL" ] || [ -z "$CF_API_KEY" ]; }; then
    log_error "Debes configurar CF_DNS_API_TOKEN o (CF_API_EMAIL + CF_API_KEY) en .env"
    exit 1
fi

# Dominios a actualizar (separados por espacio)
# Ejemplo: DDNS_RECORDS="@,*.app" actualizará:
# - tudominio.com
# - *.app.tudominio.com
DDNS_RECORDS="${DDNS_RECORDS:-@}"

# Verifica que el valor sea una dirección IPv4
is_ipv4() {
    local octet='(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])'
    [[ "$1" =~ ^${octet}\.${octet}\.${octet}\.${octet}$ ]]
}

# Obtener IP pública actual
get_public_ip() {
    # Intentar múltiples servicios. Uno que falla puede responder una página
    # de error: sólo se acepta una IPv4, y si no lo es se prueba el siguiente.
    local url ip
    for url in https://api.ipify.org https://icanhazip.com https://1.1.1.1/cdn-cgi/trace; do
        ip=$(curl -sf -4 --max-time 10 "$url" 2>/dev/null) || continue
        if [[ "$url" == */trace ]]; then
            ip=$(sed -n 's/^ip=//p' <<< "$ip")
        fi
        if is_ipv4 "$ip"; then
            echo "$ip"
            return 0
        fi
    done
    
    return 1
}

# Obtener Zone ID de Cloudflare
get_zone_id() {
    local auth_header=$(get_auth_header)
    
    if [ -n "$CF_DNS_API_TOKEN" ]; then
        local zone_id=$(curl -s -X GET "https://api.cloudflare.com/client/v4/zones?name=${DOMAIN}" \
            -H "Authorization: Bearer ${CF_DNS_API_TOKEN}" \
            -H "Content-Type: application/json" | \
            grep -Po '(?<="id":")[^"]*' | head -1)
    else
        local zone_id=$(curl -s -X GET "https://api.cloudflare.com/client/v4/zones?name=${DOMAIN}" \
            -H "X-Auth-Email: ${CF_API_EMAIL}" \
            -H "X-Auth-Key: ${CF_API_KEY}" \
            -H "Content-Type: application/json" | \
            grep -Po '(?<="id":")[^"]*' | head -1)
    fi
    
    if [ -z "$zone_id" ]; then
        log_error "No se pudo obtener Zone ID para ${DOMAIN}"
        return 1
    fi
    
    echo "$zone_id"
}

# Obtener DNS Record ID
get_record_id() {
    local zone_id=$1
    local record_name=$2
    
    # Si es @, usar el dominio raíz
    if [ "$record_name" = "@" ]; then
        record_name="$DOMAIN"
    else
        record_name="${record_name}.${DOMAIN}"
    fi
    
    if [ -n "$CF_DNS_API_TOKEN" ]; then
        local record_id=$(curl -s -X GET "https://api.cloudflare.com/client/v4/zones/${zone_id}/dns_records?name=${record_name}&type=A" \
            -H "Authorization: Bearer ${CF_DNS_API_TOKEN}" \
            -H "Content-Type: application/json" | \
            grep -Po '(?<="id":")[^"]*' | head -1)
    else
        local record_id=$(curl -s -X GET "https://api.cloudflare.com/client/v4/zones/${zone_id}/dns_records?name=${record_name}&type=A" \
            -H "X-Auth-Email: ${CF_API_EMAIL}" \
            -H "X-Auth-Key: ${CF_API_KEY}" \
            -H "Content-Type: application/json" | \
            grep -Po '(?<="id":")[^"]*' | head -1)
    fi
    
    echo "$record_id"
}

# Crear registro DNS si no existe
create_dns_record() {
    local zone_id=$1
    local record_name=$2
    local ip=$3
    
    # Construir nombre completo
    if [ "$record_name" = "@" ]; then
        local full_name="$DOMAIN"
    else
        local full_name="${record_name}.${DOMAIN}"
    fi
    
    log "Creando nuevo registro DNS: ${full_name}"
    
    if [ -n "$CF_DNS_API_TOKEN" ]; then
        local response=$(curl -s -X POST "https://api.cloudflare.com/client/v4/zones/${zone_id}/dns_records" \
            -H "Authorization: Bearer ${CF_DNS_API_TOKEN}" \
            -H "Content-Type: application/json" \
            --data "{\"type\":\"A\",\"name\":\"${full_name}\",\"content\":\"${ip}\",\"ttl\":120,\"proxied\":false}")
    else
        local response=$(curl -s -X POST "https://api.cloudflare.com/client/v4/zones/${zone_id}/dns_records" \
            -H "X-Auth-Email: ${CF_API_EMAIL}" \
            -H "X-Auth-Key: ${CF_API_KEY}" \
            -H "Content-Type: application/json" \
            --data "{\"type\":\"A\",\"name\":\"${full_name}\",\"content\":\"${ip}\",\"ttl\":120,\"proxied\":false}")
    fi
    
    if echo "$response" | grep -q '"success":true'; then
        log_success "Creado ${full_name} → ${ip}"
        # Obtener el ID del registro recién creado
        local new_record_id=$(echo "$response" | grep -Po '(?<="id":")[^"]*' | head -1)
        echo "$new_record_id"
        return 0
    else
        log_error "Error creando ${full_name}: $response"
        return 1
    fi
}

# Actualizar registro DNS
update_dns_record() {
    local zone_id=$1
    local record_id=$2
    local record_name=$3
    local new_ip=$4
    
    # Construir nombre completo
    if [ "$record_name" = "@" ]; then
        local full_name="$DOMAIN"
    else
        local full_name="${record_name}.${DOMAIN}"
    fi
    
    if [ -n "$CF_DNS_API_TOKEN" ]; then
        local response=$(curl -s -X PUT "https://api.cloudflare.com/client/v4/zones/${zone_id}/dns_records/${record_id}" \
            -H "Authorization: Bearer ${CF_DNS_API_TOKEN}" \
            -H "Content-Type: application/json" \
            --data "{\"type\":\"A\",\"name\":\"${full_name}\",\"content\":\"${new_ip}\",\"ttl\":120,\"proxied\":false}")
    else
        local response=$(curl -s -X PUT "https://api.cloudflare.com/client/v4/zones/${zone_id}/dns_records/${record_id}" \
            -H "X-Auth-Email: ${CF_API_EMAIL}" \
            -H "X-Auth-Key: ${CF_API_KEY}" \
            -H "Content-Type: application/json" \
            --data "{\"type\":\"A\",\"name\":\"${full_name}\",\"content\":\"${new_ip}\",\"ttl\":120,\"proxied\":false}")
    fi
    
    if echo "$response" | grep -q '"success":true'; then
        log_success "Actualizado ${full_name} → ${new_ip}"
        return 0
    else
        log_error "Error actualizando ${full_name}: $response"
        return 1
    fi
}

# Main
main() {
    log "Iniciando verificación de IP..."
    
    # Obtener IP pública actual
    if ! CURRENT_IP=$(get_public_ip); then
        log_error "No se pudo obtener la IP pública"
        exit 1
    fi
    
    log "IP pública detectada: $CURRENT_IP"
    
    # Verificar si la IP cambió
    if [ -f "$IP_CACHE_FILE" ]; then
        CACHED_IP=$(cat "$IP_CACHE_FILE")
        if [ "$CURRENT_IP" = "$CACHED_IP" ]; then
            log "IP no ha cambiado ($CURRENT_IP). No se requiere actualización."
            exit 0
        fi
        log "IP cambió: $CACHED_IP → $CURRENT_IP"
    else
        log "Primera ejecución. IP actual: $CURRENT_IP"
    fi
    
    # Obtener Zone ID
    ZONE_ID=$(get_zone_id)
    if [ $? -ne 0 ] || [ -z "$ZONE_ID" ]; then
        log_error "No se pudo obtener Zone ID"
        exit 1
    fi
    
    log "Zone ID obtenido: $ZONE_ID"
    
    # Actualizar cada registro
    IFS=',' read -ra RECORDS <<< "$DDNS_RECORDS"
    for record in "${RECORDS[@]}"; do
        # Limpiar espacios
        record=$(echo "$record" | xargs)
        
        log "Procesando registro: $record"
        
        # Obtener Record ID
        RECORD_ID=$(get_record_id "$ZONE_ID" "$record")
        
        if [ -z "$RECORD_ID" ]; then
            log "Registro $record no existe. Creándolo..."
            # Crear el registro
            RECORD_ID=$(create_dns_record "$ZONE_ID" "$record" "$CURRENT_IP")
            
            if [ -z "$RECORD_ID" ]; then
                log_error "No se pudo crear el registro $record"
                continue
            fi
        else
            # Actualizar registro existente
            update_dns_record "$ZONE_ID" "$RECORD_ID" "$record" "$CURRENT_IP"
        fi
    done
    
    # Guardar IP actual en cache
    echo "$CURRENT_IP" > "$IP_CACHE_FILE"
    log_success "Proceso completado"
}

# Ejecutar
main
