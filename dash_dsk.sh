#!/usr/bin/env bash
#
# Centro Logístico de Simulação Meteorológica
# Copyright (c) 1995-2026, Instituto de Controle do Espaço Aéreo
#
# dash_dsk.sh
# sobe em background o dashboard desktop PyQt5 (videowall): dashViewQt.py.
# Se ele já estiver rodando, não faz nada: no host de exibição o cron roda
# este script como vigia (sobe o que tiver caído).
#
# uso: ./dash_dsk.sh
#
# variáveis de ambiente opcionais:
#   DASHBOARD_SCREEN  índice da tela para dashViewQt.py (0=monitor, 1=TV)
#
# PID em data/state/desktop.pid, log em logs/desktop.log; ./dash_off.sh
# desktop para parar.
#
# 2026.nov  mlabru  modelo dos scripts cls: cabeçalho ICEA, set -euo
#                   pipefail, dsh_cfg.sh/dsh_common.sh, main(), níveis de
#                   mensagem; PID em data/state (era data/run)
#
# 2026.nov  mlabru  initial version no git; antes disso, parte do antigo
#                   dash_on.sh (dividido por componente)

# depends on: bash, python3 (PyQt5), dsh_cfg.sh, dsh_common.sh

set -euo pipefail

# < configuração >---------------------------------------------------------------------

# diretório deste script
LS_SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

# caminhos, cls.env e cls_common.sh
source "${LS_SCRIPT_DIR}/dsh_cfg.sh"
# msg, start_one
source "${LS_SCRIPT_DIR}/dsh_common.sh"

# tela do videowall (vazio = a padrão do dashViewQt.py)
DASHBOARD_SCREEN="${DASHBOARD_SCREEN:-}"

# -------------------------------------------------------------------------------------
# fluxo principal: sobe o dashViewQt.py (a partir de apps/, a raiz dos
# imports dash.* e widgets.*)
#
main() {

    local li_rc=0

    if [ -n "${DASHBOARD_SCREEN}" ]; then
        start_one desktop "${APPS_DIR}" python3 dashViewQt.py "${DASHBOARD_SCREEN}" || li_rc=$?
    else
        start_one desktop "${APPS_DIR}" python3 dashViewQt.py || li_rc=$?
    fi

    msg info "logs em ${LOG_DIR#"${REPO_ROOT}"/}/; para parar: ./dash_off.sh desktop"

    exit "${li_rc}"

} # main

# < main >-----------------------------------------------------------------------------

# permite carregar a configuração e as funções sem executar o main (testes)
[ "${DASH_DSK_NO_MAIN:-false}" = true ] && return 0

main

# < the end >--------------------------------------------------------------------------
