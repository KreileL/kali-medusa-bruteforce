#!/usr/bin/env bash
# Funções compartilhadas pelos scripts do laboratório.
# Uso: source "$(dirname "$0")/_comum.sh"

set -euo pipefail

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC2034  # usada pelos scripts que fazem source
WL="$RAIZ/wordlists"
EVID="$RAIZ/evidencias"
mkdir -p "$EVID"

# Trava de segurança: só aceita IPs de redes privadas (RFC 1918).
# O laboratório usa o switch interno "LabMedusa" do Hyper-V (192.168.56.0/24).
validar_alvo() {
  local ip="${1:-}"
  if [[ -z "$ip" ]]; then
    echo "Uso: $0 <IP_DO_ALVO>   (ex.: 192.168.56.101)" >&2
    exit 1
  fi
  if [[ ! "$ip" =~ ^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.) ]]; then
    echo "[BLOQUEADO] $ip não é endereço privado. Este laboratório só roda contra VMs próprias e isoladas." >&2
    exit 2
  fi
}

# Executa um comando, mostra na tela e grava em evidencias/<nome>_<data>.txt
registrar() {
  local nome="$1"; shift
  local arq
  arq="$EVID/${nome}_$(date +%Y%m%d-%H%M%S).txt"
  {
    echo "# Data: $(date -Iseconds)"
    echo "# Comando: $*"
    echo
  } > "$arq"
  "$@" 2>&1 | tee -a "$arq"
  echo
  echo "[evidência gravada em] ${arq#"$RAIZ"/}"
}
