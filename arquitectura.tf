# ─────────────────────────────────────────────────────────────────────────────
# arquitectura.tf  –  Infraestructura como Código (IaC) en AWS
# Herramienta: Terraform  |  Proveedor: AWS
#
# Recursos desplegados:
#   • VPC con subred pública
#   • Security Group (puertos 22, 80, 443)
#   • Instancia EC2 (Amazon Linux 2023)
#   • Elastic IP estática
#   • User-data: instala Docker + Docker Compose y levanta el servicio
# ─────────────────────────────────────────────────────────────────────────────

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Backend remoto en S3 (descomenta y ajusta si deseas estado remoto)
  # backend "s3" {
  #   bucket = "mi-terraform-state-bucket"
  #   key    = "telematic-service/terraform.tfstate"
  #   region = var.aws_region
  # }
}

# ─── Proveedor AWS ────────────────────────────────────────────────────────────
provider "aws" {
  region = var.aws_region
}

# ─── Variables ────────────────────────────────────────────────────────────────
variable "aws_region" {
  description = "Región AWS donde se despliegan los recursos"
  type        = string
  default     = "us-east-1"
}

variable "instance_type" {
  description = "Tipo de instancia EC2"
  type        = string
  default     = "t3.micro"          # Free-tier eligible
}

variable "key_pair_name" {
  description = "Nombre del Key Pair EC2 para acceso SSH (debe existir en AWS)"
  type        = string
  default     = "telematic-keypair"
}

variable "github_repo" {
  description = "URL del repositorio GitHub con el código fuente"
  type        = string
  default     = "https://github.com/pablodev14/proyecto-telematica.git"
}

variable "project_name" {
  description = "Nombre del proyecto (usado en tags)"
  type        = string
  default     = "telematic-service"
}

# ─── Data Sources ─────────────────────────────────────────────────────────────
# Obtiene la AMI más reciente de Amazon Linux 2023
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# ─── VPC y Red ────────────────────────────────────────────────────────────────
resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name    = "${var.project_name}-vpc"
    Project = var.project_name
  }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "${var.aws_region}a"
  map_public_ip_on_launch = true

  tags = {
    Name    = "${var.project_name}-subnet-public"
    Project = var.project_name
  }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name    = "${var.project_name}-igw"
    Project = var.project_name
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name    = "${var.project_name}-rt-public"
    Project = var.project_name
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# ─── Security Group ───────────────────────────────────────────────────────────
resource "aws_security_group" "app_sg" {
  name        = "${var.project_name}-sg"
  description = "Security group para el servicio telematico"
  vpc_id      = aws_vpc.main.id

  # SSH (restringir a tu IP en producción real)
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "SSH access"
  }

  # HTTP
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "HTTP"
  }

  # HTTPS
  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "HTTPS"
  }

  # Todo el tráfico de salida permitido
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "${var.project_name}-sg"
    Project = var.project_name
  }
}

# ─── EC2 – Script de inicio (User Data) ──────────────────────────────────────
locals {
  user_data = <<-EOF
    #!/bin/bash
    set -euo pipefail
    exec > /var/log/user-data.log 2>&1

    echo "=== Actualizando sistema ==="
    dnf update -y

    echo "=== Instalando Docker ==="
    dnf install -y docker git
    systemctl enable docker
    systemctl start docker
    usermod -aG docker ec2-user

    echo "=== Instalando Docker Compose v2 ==="
    mkdir -p /usr/local/lib/docker/cli-plugins
    curl -SL "https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64" \
         -o /usr/local/lib/docker/cli-plugins/docker-compose
    chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

    echo "=== Clonando repositorio ==="
    cd /opt
    git clone ${var.github_repo} app
    cd /opt/app

    echo "=== Construyendo y levantando contenedores ==="
    docker compose up -d --build

    echo "=== Configurando reinicio automático al boot ==="
    cat > /etc/systemd/system/telematic-service.service << 'UNIT'
    [Unit]
    Description=Servicio Telematico Docker Compose
    After=docker.service
    Requires=docker.service

    [Service]
    Type=oneshot
    RemainAfterExit=yes
    WorkingDirectory=/opt/app
    ExecStart=/usr/local/lib/docker/cli-plugins/docker-compose up -d
    ExecStop=/usr/local/lib/docker/cli-plugins/docker-compose down
    TimeoutStartSec=300

    [Install]
    WantedBy=multi-user.target
    UNIT

    systemctl daemon-reload
    systemctl enable telematic-service

    echo "=== Despliegue completado ==="
  EOF
}

# ─── Instancia EC2 ───────────────────────────────────────────────────────────
resource "aws_instance" "app_server" {
  ami                    = data.aws_ami.amazon_linux_2023.id
  instance_type          = var.instance_type
  key_name               = var.key_pair_name
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.app_sg.id]
  user_data              = local.user_data

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20    # GB
    delete_on_termination = true
    encrypted             = true
  }

  tags = {
    Name        = "${var.project_name}-server"
    Project     = var.project_name
    Environment = "production"
    ManagedBy   = "terraform"
  }

  lifecycle {
    create_before_destroy = true
  }
}

# ─── Elastic IP ───────────────────────────────────────────────────────────────
resource "aws_eip" "app_eip" {
  instance = aws_instance.app_server.id
  domain   = "vpc"

  tags = {
    Name    = "${var.project_name}-eip"
    Project = var.project_name
  }

  depends_on = [aws_internet_gateway.igw]
}

# ─── Outputs ─────────────────────────────────────────────────────────────────
output "public_ip" {
  description = "IP pública estática del servidor"
  value       = aws_eip.app_eip.public_ip
}

output "public_dns" {
  description = "DNS público del servidor"
  value       = aws_instance.app_server.public_dns
}

output "service_url" {
  description = "URL del servicio desplegado"
  value       = "http://${aws_eip.app_eip.public_ip}"
}

output "ssh_command" {
  description = "Comando SSH para conectarse al servidor"
  value       = "ssh -i ${var.key_pair_name}.pem ec2-user@${aws_eip.app_eip.public_ip}"
}
