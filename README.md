# 🌐 Servicio Telemático

Servicio web de nivel productivo desplegado con contenedores Docker sobre AWS, con infraestructura como código (Terraform) y pipeline de CI/CD con GitHub Actions.

---

## 📋 Tabla de Contenidos

- [Descripción](#descripción)
- [Arquitectura](#arquitectura)
- [Requisitos Previos](#requisitos-previos)
- [Despliegue Local (Desarrollo)](#despliegue-local-desarrollo)
- [Despliegue en Producción (AWS)](#despliegue-en-producción-aws)
- [CI/CD con GitHub Actions](#cicd-con-github-actions)
- [API Endpoints](#api-endpoints)
- [Estructura del Proyecto](#estructura-del-proyecto)
- [Comentarios del Código](#comentarios-del-código)

---

## Descripción

Aplicación web REST construida en **Python/Flask** que expone una API para gestión de tareas telemáticas. El servicio se despliega automáticamente mediante contenedores Docker, con Nginx como reverse proxy y balanceador de carga.

**Stack tecnológico:**
- **Backend:** Python 3.12 + Flask + Gunicorn
- **Proxy:** Nginx 1.27
- **Contenedores:** Docker + Docker Compose
- **Nube:** AWS EC2 + VPC + Elastic IP
- **IaC:** Terraform
- **CI/CD:** GitHub Actions

---

## Arquitectura

```
Internet
    │
    ▼ :80
┌─────────────────────┐
│   AWS EC2 Instance  │
│   ┌─────────────┐   │
│   │    Nginx    │   │  ← Reverse Proxy / Load Balancer
│   │  :80 → :5000│   │
│   └──────┬──────┘   │
│          │           │
│   ┌──────▼──────┐   │
│   │ Flask/Gunicorn│  │  ← Servidor WSGI de producción
│   │    :5000    │   │
│   └─────────────┘   │
│   [Docker Network]  │
└─────────────────────┘
         ↕ Terraform
    AWS VPC + Subnet + SG + EIP
```

**Flujo CI/CD:**
```
Push a GitHub (main)
       ↓
GitHub Actions CI/CD
  ├── Build imagen Docker
  ├── Test healthcheck
  └── Deploy vía SSH → EC2
            ↓
      git pull + docker compose up --build
```

---

## Requisitos Previos

### Local
- **Docker** ≥ 24.0 — [Instalar Docker](https://docs.docker.com/get-docker/)
- **Docker Compose Plugin** v2 (incluido en Docker Desktop)
- **Git**

### Para despliegue en AWS
- **AWS CLI** configurado (`aws configure`)
- **Terraform** ≥ 1.6 — [Instalar Terraform](https://developer.hashicorp.com/terraform/install)
- Cuenta AWS con permisos: EC2, VPC, IAM

---

## Despliegue Local (Desarrollo)

### Opción A – Script automático (recomendado)

```bash
# Clonar el repositorio
git clone https://github.com/tu-usuario/telematic-service.git
cd telematic-service

# Dar permisos y ejecutar
chmod +x build.sh
./build.sh
```

El script:
1. Verifica que Docker esté disponible
2. Construye la imagen Docker
3. Ejecuta un healthcheck de verificación
4. Levanta todos los servicios con Docker Compose

### Opción B – Docker Compose manual

```bash
# Construir y levantar todos los servicios
docker compose up -d --build

# Ver estado de los contenedores
docker compose ps

# Ver logs en tiempo real
docker compose logs -f

# Detener servicios
docker compose down
```

### Opción C – Solo Docker (sin Nginx)

```bash
docker build -t telematic-service:latest .
docker run -d -p 5000:5000 --name telematic-app telematic-service:latest
```

Accede al servicio en: **http://localhost** (con Compose) o **http://localhost:5000** (Docker solo)

---

## Despliegue en Producción (AWS)

### 1. Configurar credenciales AWS

```bash
aws configure
# AWS Access Key ID: <tu-key>
# AWS Secret Access Key: <tu-secret>
# Default region: us-east-1
```

### 2. Crear Key Pair en AWS

```bash
aws ec2 create-key-pair \
    --key-name telematic-keypair \
    --query 'KeyMaterial' \
    --output text > telematic-keypair.pem

chmod 400 telematic-keypair.pem
```

### 3. Actualizar variable del repositorio

En `terraform/arquitectura.tf`, cambia el valor de `github_repo`:
```hcl
variable "github_repo" {
  default = "https://github.com/TU-USUARIO/telematic-service.git"
}
```

### 4. Aplicar infraestructura

```bash
cd terraform/
terraform init
terraform plan
terraform apply
```

Al finalizar, Terraform mostrará la IP pública y URL del servicio:
```
service_url = "http://3.84.xxx.xxx"
ssh_command = "ssh -i telematic-keypair.pem ec2-user@3.84.xxx.xxx"
```

### 5. Verificar despliegue

```bash
# Health check
curl http://<IP-PUBLICA>/health

# API
curl http://<IP-PUBLICA>/api/tasks
```

### Destruir infraestructura (cuando ya no se necesite)

```bash
cd terraform/
terraform destroy
```

---

## CI/CD con GitHub Actions

El pipeline se activa automáticamente con cada `push` a la rama `main`.

### Configurar Secrets en GitHub

Ve a **Settings → Secrets and variables → Actions** y agrega:

| Secret | Descripción |
|--------|-------------|
| `AWS_ACCESS_KEY_ID` | Access Key de tu usuario IAM |
| `AWS_SECRET_ACCESS_KEY` | Secret Key de tu usuario IAM |
| `EC2_HOST` | IP pública de tu instancia EC2 |
| `EC2_SSH_KEY` | Contenido completo de tu archivo `.pem` |

### Flujo del pipeline

```
Push a main
    │
    ├── Job 1: build-and-test
    │       ├── Checkout código
    │       ├── Instalar dependencias Python
    │       ├── Construir imagen Docker
    │       └── Verificar healthcheck
    │
    └── Job 2: deploy (solo si build-and-test pasó)
            ├── Configurar credenciales AWS
            ├── SSH al servidor EC2
            ├── git pull (últimos cambios)
            ├── docker compose up --build
            └── Verificar health check
```

---

## API Endpoints

| Método | Endpoint | Descripción |
|--------|----------|-------------|
| `GET` | `/` | Interfaz web |
| `GET` | `/health` | Estado del servicio (para load balancer) |
| `GET` | `/api/info` | Información del sistema |
| `GET` | `/api/tasks` | Listar todas las tareas |
| `POST` | `/api/tasks` | Crear nueva tarea |
| `PUT` | `/api/tasks/<id>` | Actualizar tarea |
| `DELETE` | `/api/tasks/<id>` | Eliminar tarea |

### Ejemplos

```bash
# Listar tareas
curl http://localhost/api/tasks

# Crear tarea
curl -X POST http://localhost/api/tasks \
     -H "Content-Type: application/json" \
     -d '{"title": "Mi nueva tarea", "status": "pendiente"}'

# Actualizar tarea
curl -X PUT http://localhost/api/tasks/1 \
     -H "Content-Type: application/json" \
     -d '{"status": "completado"}'

# Eliminar tarea
curl -X DELETE http://localhost/api/tasks/1

# Health check
curl http://localhost/health
```

---

## Estructura del Proyecto

```
telematic-service/
├── app/
│   ├── app.py              # Aplicación Flask principal
│   └── requirements.txt    # Dependencias Python
├── nginx/
│   └── nginx.conf          # Configuración del reverse proxy
├── terraform/
│   └── arquitectura.tf     # Infraestructura como código (AWS)
├── .github/
│   └── workflows/
│       └── deploy.yml      # Pipeline CI/CD
├── Dockerfile              # Imagen Docker multi-etapa
├── docker-compose.yml      # Orquestación de servicios
├── build.sh                # Script de construcción automática
└── README.md               # Este archivo
```

---

## Comandos Útiles

```bash
# Verificar imágenes construidas
docker images | grep telematic

# Entrar al contenedor de la app
docker compose exec app bash

# Ver logs de un servicio específico
docker compose logs -f app
docker compose logs -f nginx

# Reiniciar un servicio sin reconstruir
docker compose restart app

# Actualizar sin tiempo de inactividad
docker compose up -d --no-deps --build app

# Limpiar todo (imágenes, contenedores, redes)
docker compose down --volumes --rmi all

# Comandos del script build.sh
./build.sh           # Construir y desplegar
./build.sh --down    # Detener servicios
./build.sh --logs    # Ver logs en tiempo real
./build.sh --infra   # Desplegar + aplicar Terraform
```

---

## Variables de Entorno

| Variable | Valor por defecto | Descripción |
|----------|-------------------|-------------|
| `PORT` | `5000` | Puerto de la aplicación Flask |
| `ENVIRONMENT` | `production` | Entorno de ejecución |
| `DEBUG` | `false` | Modo debug (nunca `true` en producción) |

---

*Proyecto académico – Servicios Telemáticos*
