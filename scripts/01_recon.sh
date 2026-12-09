#!/usr/bin/env bash
# Etapa 1 - Reconhecimento: confirma que o alvo responde e quais serviços estão abertos.
source "$(dirname "$0")/_comum.sh"
ALVO="${1:-}"; validar_alvo "$ALVO"

registrar ping   ping -c 3 "$ALVO"
# -sV: versão do serviço | -p: só as portas do desafio (FTP, HTTP, SMB)
registrar nmap   nmap -sV -p 21,22,80,139,445 "$ALVO"
