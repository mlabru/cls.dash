#!/usr/bin/env bash
#
# Centro Logístico de Simulação Meteorológica
# Copyright (c) 1995-2026, Instituto de Controle do Espaço Aéreo
#
# dash_pad.sh
# sobe em background o control pad PyQt5 (dashCtrlPad.py).  Se ele já
# estiver rodando, não faz nada.  O alerta prioritário do pad é um arquivo
# ($STSC_DATA/ALERTA_ATIVO.txt): só funciona se o pad e os dashboards
# enxergarem o mesmo filesystem.
#
# uso: ./dash_pad.sh
#
# PID em data/state/ctrlpad.pid, log em logs/ctrlpad.log; ./dash_off.sh
# ctrlpad para parar.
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

# -------------------------------------------------------------------------------------
# fluxo principal: sobe o dashCtrlPad.py (a partir de apps/, a raiz dos
# imports dash.*)
#
main() {

    local li_rc=0

    start_one ctrlpad "${APPS_DIR}" python3 dashCtrlPad.py || li_rc=$?

    msg info "logs em ${LOG_DIR#"${REPO_ROOT}"/}/; para parar: ./dash_off.sh ctrlpad"

    exit "${li_rc}"

} # main

# < main >-----------------------------------------------------------------------------

# permite carregar a configuração e as funções sem executar o main (testes)
[ "${DASH_PAD_NO_MAIN:-false}" = true ] && return 0

main

# < the end >--------------------------------------------------------------------------
