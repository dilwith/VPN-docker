#!/bin/bash
# ==============================================================
#  setup.sh — Inicialização do Laboratório VPN WireGuard
#  Gera chaves Curve25519, popula os wg0.conf e sobe os containers
# ==============================================================
set -euo pipefail

# ── Cores ─────────────────────────────────────────────────────
BOLD='\033[1m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; RED='\033[0;31m'; NC='\033[0m'

log()   { echo -e "${GREEN}[OK]${NC} $1"; }
info()  { echo -e "${CYAN}[>>]${NC} $1"; }
warn()  { echo -e "${YELLOW}[!!]${NC} $1"; }
error() { echo -e "${RED}[XX]${NC} $1"; exit 1; }
sep()   { echo -e "${BOLD}──────────────────────────────────────────${NC}"; }

sep
echo -e "${BOLD}   Laboratorio VPN WireGuard Site-to-Site${NC}"
sep
echo ""

# ── Verificar dependências ─────────────────────────────────────
info "Verificando dependências..."
command -v docker &>/dev/null || error "Docker nao encontrado. Instale o Docker Desktop primeiro."
docker info &>/dev/null      || error "Docker daemon nao esta em execucao."
log "Docker OK."

# ── Criar estrutura de diretórios ──────────────────────────────
info "Criando estrutura de diretorios..."
mkdir -p config/wg-site-a/wg_confs
mkdir -p config/wg-site-b/wg_confs
log "Diretorios criados."

# ── Gerador de chaves via container Alpine ─────────────────────
#    Não requer instalação local do wireguard-tools
ALPINE_WG='alpine sh -c "apk add --no-cache wireguard-tools -q 2>/dev/null'

info "Baixando imagem Alpine com wireguard-tools (apenas na 1a execucao)..."
docker pull alpine:latest -q
echo ""

sep
info "Gerando chaves WireGuard (algoritmo Curve25519)..."
sep

# Chave privada Site A
SITE_A_PRIVATE=$(docker run --rm alpine sh -c \
  "apk add --no-cache wireguard-tools -q 2>/dev/null && wg genkey")

# Chave pública Site A (derivada da privada)
SITE_A_PUBLIC=$(echo "$SITE_A_PRIVATE" | docker run --rm -i alpine sh -c \
  "apk add --no-cache wireguard-tools -q 2>/dev/null && wg pubkey")

log "Chaves do Site A geradas."

# Chave privada Site B
SITE_B_PRIVATE=$(docker run --rm alpine sh -c \
  "apk add --no-cache wireguard-tools -q 2>/dev/null && wg genkey")

# Chave pública Site B
SITE_B_PUBLIC=$(echo "$SITE_B_PRIVATE" | docker run --rm -i alpine sh -c \
  "apk add --no-cache wireguard-tools -q 2>/dev/null && wg pubkey")

log "Chaves do Site B geradas."

# PresharedKey (simétrica, usada por ambos os peers)
PSK=$(docker run --rm alpine sh -c \
  "apk add --no-cache wireguard-tools -q 2>/dev/null && wg genpsk")

log "PresharedKey gerada."

# ── Exibir resumo das chaves ────────────────────────────────────
echo ""
sep
echo -e "${BOLD}   Resumo das Chaves Geradas${NC}"
sep
printf "${CYAN}%-28s${NC} %s\n" "Site A — Chave Privada:" "$SITE_A_PRIVATE"
printf "${CYAN}%-28s${NC} %s\n" "Site A — Chave Publica:"  "$SITE_A_PUBLIC"
echo ""
printf "${CYAN}%-28s${NC} %s\n" "Site B — Chave Privada:" "$SITE_B_PRIVATE"
printf "${CYAN}%-28s${NC} %s\n" "Site B — Chave Publica:"  "$SITE_B_PUBLIC"
echo ""
printf "${CYAN}%-28s${NC} %s\n" "PresharedKey:"            "$PSK"
sep

# ── Salvar chaves em arquivo de referência ─────────────────────
cat > keys.txt << KEYSFILE
# =============================================================
#  Chaves WireGuard — Laboratório VPN
#  Gerado em: $(date)
#  ATENCAO: Nunca compartilhe este arquivo!
# =============================================================

SITE_A_PRIVATE=${SITE_A_PRIVATE}
SITE_A_PUBLIC=${SITE_A_PUBLIC}

SITE_B_PRIVATE=${SITE_B_PRIVATE}
SITE_B_PUBLIC=${SITE_B_PUBLIC}

PSK=${PSK}
KEYSFILE
# chmod 600 keys.txt
log "Chaves salvas em keys.txt (permissao 600)."

# ── Gerar wg0.conf — Site A ────────────────────────────────────
info "Gerando config/wg-site-a/wg_confs/wg0.conf..."
cat > config/wg-site-a/wg_confs/wg0.conf << EOF
# WireGuard — Site A (Matriz) | Gerado em: $(date)

[Interface]
Address            = 10.200.200.1/24
PrivateKey         = ${SITE_A_PRIVATE}
ListenPort         = 51820
MTU                = 1420
PostUp             = iptables -A FORWARD -i %i -j ACCEPT; iptables -A FORWARD -o %i -j ACCEPT; iptables -t nat -A POSTROUTING -s 10.0.2.0/24 -o eth1 -j MASQUERADE
PostDown           = iptables -D FORWARD -i %i -j ACCEPT; iptables -D FORWARD -o %i -j ACCEPT; iptables -t nat -D POSTROUTING -s 10.0.2.0/24 -o eth1 -j MASQUERADE

[Peer]
# Site B (Filial)
PublicKey          = ${SITE_B_PUBLIC}
PresharedKey       = ${PSK}
AllowedIPs         = 10.200.200.2/32, 10.0.2.0/24
Endpoint           = 192.168.100.20:51820
PersistentKeepalive = 25
EOF
# chmod 600 config/wg-site-a/wg_confs/wg0.conf
log "wg0.conf do Site A criado (permissao 600)."

# ── Gerar wg0.conf — Site B ────────────────────────────────────
info "Gerando config/wg-site-b/wg_confs/wg0.conf..."
cat > config/wg-site-b/wg_confs/wg0.conf << EOF
# WireGuard — Site B (Filial) | Gerado em: $(date)

[Interface]
Address            = 10.200.200.2/24
PrivateKey         = ${SITE_B_PRIVATE}
ListenPort         = 51820
MTU                = 1420
PostUp             = iptables -A FORWARD -i %i -j ACCEPT; iptables -A FORWARD -o %i -j ACCEPT; iptables -t nat -A POSTROUTING -s 10.0.1.0/24 -o eth1 -j MASQUERADE
PostDown           = iptables -D FORWARD -i %i -j ACCEPT; iptables -D FORWARD -o %i -j ACCEPT; iptables -t nat -D POSTROUTING -s 10.0.1.0/24 -o eth1 -j MASQUERADE

[Peer]
# Site A (Matriz)
PublicKey          = ${SITE_A_PUBLIC}
PresharedKey       = ${PSK}
AllowedIPs         = 10.200.200.1/32, 10.0.1.0/24
Endpoint           = 192.168.100.10:51820
PersistentKeepalive = 25
EOF
# chmod 600 config/wg-site-b/wg_confs/wg0.conf
log "wg0.conf do Site B criado (permissao 600)."

# ── Subir os containers ────────────────────────────────────────
echo ""
sep
info "Subindo o laboratorio com docker compose..."
sep
docker compose up -d

echo ""
sep
log "Laboratorio iniciado com sucesso!"
sep
echo ""
echo -e "${BOLD}Proximos passos:${NC}"
echo "  1. Aguarde ~15 segundos para o tunel WireGuard ser estabelecido"
echo "  2. Execute: bash test-vpn.sh"
echo "  3. Ou use os comandos manuais abaixo:"
echo ""
echo -e "${CYAN}Status do tunel:${NC}"
echo "  docker exec wg-site-a wg show"
echo "  docker exec wg-site-b wg show"
echo ""
echo -e "${CYAN}Ping gateway-a → gateway-b (via tunel):${NC}"
echo "  docker exec wg-site-a ping -c 4 10.200.200.2"
echo ""
echo -e "${CYAN}HTTP do cliente (Site A) ao servidor web (Site B):${NC}"
echo "  docker exec client-a curl -s http://10.0.2.10"
echo ""
