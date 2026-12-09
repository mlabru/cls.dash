#!/usr/bin/env bash
#
# Centro Logístico de Simulação Meteorológica
# Copyright (c) 1995-2026, Instituto de Controle do Espaço Aéreo
#
# dash_off.sh
# para os componentes iniciados por dash_web.sh, dash_dsk.sh ou dash_pad.sh,
# pelos PIDs gravados em data/state/<componente>.pid (stop_one, em
# dsh_common.sh: mata o grupo de processos inteiro).
#
# uso: ./dash_off.sh [all|web|desktop|ctrlpad]
#   all       backend + frontend + desktop + ctrlpad (padrão)
#   web       backend + frontend (dashboard web)
#   desktop   dashViewQt.py (videowall PyQt5)
#   ctrlpad   dashCtrlPad.py (control pad PyQt5)
#
# no host de exibição o cron usa dash_web.sh/dash_dsk.sh como vigia: comente
# a linha do componente no crontab ANTES de pará-lo, senão o cron o sobe de
# novo.
#
# 2026.nov  mlabru  modelo dos scripts cls: cabeçalho ICEA, set -euo
#                   pipefail, dsh_cfg.sh/dsh_common.sh, main(), níveis de
#                   mensagem; stop_one movido para o dsh_common.sh; PIDs em
#                   data/state (era data/run)
#
# 2026.ago  mlabru  initial version (Linux/Bash)

# depends on: bash, coreutils, dsh_cfg.sh, dsh_common.sh

set -euo pipefail

# < configuração >---------------------------------------------------------------------

# diretório deste script
LS_SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

# caminhos, cls.env e cls_common.sh
source "${LS_SCRIPT_DIR}/dsh_cfg.sh"
# msg, stop_one
source "${LS_SCRIPT_DIR}/dsh_common.sh"

# todos os componentes, na ordem de parada
readonly GS_ALL_COMPONENTS="backend frontend desktop ctrlpad"

# -------------------------------------------------------------------------------------
# componentes de um grupo
#
# uso: resolve_group <grupo>   (1 se o grupo não existe)
#
resolve_group() {

    case "$1" in
        all|"")   echo "${GS_ALL_COMPONENTS}" ;;
        web)      echo "backend frontend" ;;
        desktop)  echo "desktop" ;;
        ctrlpad)  echo "ctrlpad" ;;
        *)        msg error "grupo desconhecido: '$1' (use all, web, desktop ou ctrlpad)"
                  return 1 ;;
    esac

} # resolve_group

# -------------------------------------------------------------------------------------
# fluxo principal:
#   1. resolve o grupo pedido;
#   2. para cada componente dele.
#
main() {

    local ls_components ls_name

    ls_components="$(resolve_group "${1:-all}")" || exit 1

    for ls_name in ${ls_components}; do
        stop_one "${ls_name}"
    done

} # main

# < main >-----------------------------------------------------------------------------

# permite carregar a configuração e as funções sem executar o main (testes)
[ "${DASH_OFF_NO_MAIN:-false}" = true ] && return 0

main "$@"

# < the end >--------------------------------------------------------------------------
