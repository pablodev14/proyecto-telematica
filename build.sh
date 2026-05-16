#!/usr/bin/env bash
# =============================================================================
# build.sh – Script de construcción y despliegue automático
#
# Automatiza todo el ciclo:
#   1. Construye la imagen Docker
#   2. Verifica la imagen con un healthcheck
#   3. Levanta los servicios con Docker Compose
#   4. (Opcional) Aplica infraestructura Terraform
#
# Uso:
#   ./build.sh              → Construye y despliega con Docker Compose
#   ./build.sh --infra      → También aplica Terraform (requiere AWS configurado)
#   ./build.sh --down       → Detiene todos los servicios
#   ./build.sh --logs       → Muestra logs en tiempo real
# =============================================================================

set -euo pipefail

# ── Colores para output ────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; RESET='\033[0m'; BOLD='\033[1m'

# ── Funciones de logging ───────────────────────────────────────────────────
log_step()  { echo -e "\n${BLUE}${BOLD}[PASO]${RESET} $1"; }
log_ok()    { echo -e "${GREEN}✅ $1${RESET}"; }
log_warn()  { echo -e "${YELLOW}⚠️  $1${RESET}"; }
log_error() { echo -e "${RED}❌ ERROR: $1${RESET}" >&2; exit 1; }
log_info()  { echo -e "${CYAN}ℹ  $1${RESET}"; }

# ── Verificar prerequisitos ────────────────────────────────────────────────
check_prerequisites() {
    log_step "Verificando prerequisitos..."
    local missing=()

    command -v docker   &>/dev/null || missing+=("docker")
    command -v git      &>/dev/null || missing+=("git")

    if ! docker compose version &>/dev/null; then
        missing+=("docker-compose-plugin")
    fi

    if [ ${#missing[@]} -gt 0 ]; then
        log_error "Falta instalar: ${missing[*]}"
    fi

    # Verificar que Docker esté corriendo
    docker info &>/dev/null || log_error "Docker no está ejecutándose. Inicia el daemon primero."

    log_ok "Todos los prerequisitos están disponibles"
}

# ── Construcción de imagen ─────────────────────────────────────────────────
build_image() {
    log_step "Construyendo imagen Docker..."

    local build_args=""
    [ -n "${BUILD_ARGS:-}" ] && build_args="$BUILD_ARGS"

    docker build \
        --tag telematic-service:latest \
        --tag "telematic-service:$(git rev-parse --short HEAD 2>/dev/null || echo 'dev')" \
        --file Dockerfile \
        --progress=plain \
        $build_args \
        . 2>&1 | tail -20

    log_ok "Imagen construida: telematic-service:latest"
}

# ── Verificación rápida de la imagen ──────────────────────────────────────
verify_image() {
    log_step "Verificando imagen con healthcheck..."

    local container_id
    container_id=$(docker run -d --rm -p 5999:5000 telematic-service:latest)

    local attempts=0
    local max_attempts=10

    while [ $attempts -lt $max_attempts ]; do
        sleep 2
        if curl -sf http://localhost:5999/health &>/dev/null; then
            log_ok "Healthcheck superado (/health responde correctamente)"
            docker stop "$container_id" &>/dev/null
            return 0
        fi
        ((attempts++))
        log_info "Esperando que la aplicación inicie... ($attempts/$max_attempts)"
    done

    docker stop "$container_id" &>/dev/null
    log_error "La imagen no supera el healthcheck después de $max_attempts intentos"
}

# ── Despliegue con Docker Compose ─────────────────────────────────────────
deploy_compose() {
    log_step "Desplegando servicios con Docker Compose..."

    # Detener contenedores previos si existen
    docker compose down --remove-orphans 2>/dev/null || true

    # Levantar todos los servicios
    docker compose up -d --build

    log_ok "Servicios levantados"

    # Mostrar estado
    echo ""
    log_info "Estado de los contenedores:"
    docker compose ps

    # Esperar y verificar
    sleep 5
    if curl -sf http://localhost/health &>/dev/null; then
        log_ok "Servicio accesible en http://localhost"
    else
        log_warn "El servicio aún no responde. Verifica con: docker compose logs"
    fi
}

# ── Infraestructura Terraform ──────────────────────────────────────────────
deploy_terraform() {
    log_step "Aplicando infraestructura con Terraform..."

    command -v terraform &>/dev/null || log_error "Terraform no está instalado"

    cd terraform/

    log_info "Inicializando Terraform..."
    terraform init -upgrade

    log_info "Planificando cambios..."
    terraform plan -out=tfplan

    echo -e "\n${YELLOW}¿Deseas aplicar estos cambios en AWS? (yes/no)${RESET}"
    read -r confirm
    if [ "$confirm" == "yes" ]; then
        terraform apply tfplan
        log_ok "Infraestructura desplegada en AWS"
        echo ""
        log_info "Outputs de Terraform:"
        terraform output
    else
        log_warn "Terraform apply cancelado por el usuario"
    fi

    cd ..
}

# ── Limpiar recursos ───────────────────────────────────────────────────────
bring_down() {
    log_step "Deteniendo servicios..."
    docker compose down --remove-orphans
    log_ok "Servicios detenidos"
}

# ── Mostrar logs ───────────────────────────────────────────────────────────
show_logs() {
    log_info "Mostrando logs en tiempo real (Ctrl+C para salir)..."
    docker compose logs -f
}

# ── Main ───────────────────────────────────────────────────────────────────
main() {
    echo -e "${BOLD}${CYAN}"
    echo "╔══════════════════════════════════════════╗"
    echo "║    Servicio Telemático – Build Script    ║"
    echo "╚══════════════════════════════════════════╝"
    echo -e "${RESET}"

    case "${1:-}" in
        --down)
            bring_down
            ;;
        --logs)
            show_logs
            ;;
        --infra)
            check_prerequisites
            build_image
            verify_image
            deploy_compose
            deploy_terraform
            ;;
        "")
            check_prerequisites
            build_image
            verify_image
            deploy_compose
            ;;
        *)
            echo "Uso: $0 [--down | --logs | --infra]"
            exit 1
            ;;
    esac

    echo -e "\n${GREEN}${BOLD}¡Proceso completado exitosamente!${RESET}"
}

main "$@"
