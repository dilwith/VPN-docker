#!/bin/bash
# ==============================================================
#  test-vpn.sh — Validação do Laboratório VPN WireGuard (Simplificado)
# ==============================================================

BOLD='\033[1m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; RED='\033[0;31m'; NC='\033[0m'

PASS="${GREEN}[PASS]${NC}"; FAIL="${RED}[FAIL]${NC}"; INFO="${CYAN}[INFO]${NC}"

sep()  { echo -e "${BOLD}──────────────────────────────────────────────────${NC}"; }

run_test() {
  local desc="$1"; local cmd="$2"
  # Executa o comando suprimindo o texto de saída normal e de erro
  if eval "$cmd" > /dev/null 2>&1; then
    echo -e "$PASS $desc"
  else
    echo -e "$FAIL $desc"
  fi
}

echo ""
sep
echo -e "${BOLD}  Laboratorio VPN WireGuard — Testes Simplificados${NC}"
sep
echo ""

echo -e "${CYAN}--- Conectividade e Ping ---${NC}"
run_test "Ping gateway-a → gateway-b via Internet" "docker exec wg-site-a ping -c 1 -W 2 192.168.100.20"
run_test "Ping gateway-a → gateway-b via Túnel VPN" "docker exec wg-site-a ping -c 1 -W 2 10.200.200.2"
run_test "Ping gateway-b → gateway-a via Túnel VPN" "docker exec wg-site-b ping -c 1 -W 2 10.200.200.1"
run_test "Ping client-a (Site A) → web-b (Site B) via VPN" "docker exec client-a ping -c 1 -W 2 10.0.2.10"
run_test "Ping client-a (Site A) → web-a (Site A) local" "docker exec client-a ping -c 1 -W 2 10.0.1.10"

echo ""
echo -e "${CYAN}--- Serviços Web ---${NC}"
# Usamos -f no curl para falhar se não retornar HTTP 200
run_test "Acesso client-a → Servidor Web Site A (Local)" "docker exec client-a curl -s -f --max-time 2 http://10.0.1.10"
run_test "Acesso client-a → Servidor Web Site B (Via VPN)" "docker exec client-a curl -s -f --max-time 2 http://10.0.2.10"

echo ""
sep
echo -e "${INFO} Testes finalizados! Resumo simplificado acima."
echo -e " Se tudo estiver ${GREEN}[PASS]${NC}, o túnel WireGuard foi estabelecido com sucesso!"
sep
echo ""
