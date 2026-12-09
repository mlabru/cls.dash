#!/usr/bin/env bash
#
# Centro Logístico de Simulação Meteorológica
# Copyright (c) 1995-2026, Instituto de Controle do Espaço Aéreo
#
# dash_check.sh
# verificação EXTERNA do 19.dash para monitoramento: confere a idade do
# heartbeat que o dash_sync.sh grava ao fim de cada execução completa
# (cls_heartbeat).  Existe porque o cron só registra as falhas no próprio
# .err, e os dashboards só mostram "indisponível": se o sync parar (cron
# removido, host de cálculo fora do ar, chave ssh revogada, lock preso) ou
# passar a falhar sempre num par, ninguém fica sabendo até alguém olhar a
# tela com atenção.  Não depende do sync estar rodando.
#
# - heartbeat ausente ou ilegível (o sync nunca terminou bem)  -> UNKNOWN  (3)
# - mais velho que DASH_CHECK_MAX_AGE_MIN minutos (padrão 10)  -> CRITICAL (2)
# - senão                                                      -> OK       (0)
# saída de uma linha no formato dos plugins do Nagios (como o vol_check.sh
# do 21.mvol e o g19_check.sh do 23.goes).
#
# uso: dash_check.sh
#   ex.: */10 * * * * bash <DASH_ROOT>/dash_check.sh > /dev/null || <notificar>
#
# 2026.nov  mlabru  initial version (Linux/Bash)

# depends on: bash, coreutils, dsh_cfg.sh (cls_common.sh: cls_check_heartbeat)

set -euo pipefail

# < configuração >---------------------------------------------------------------------

# diretório deste script
LS_SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

# DASH_SYNC_OK_FILE, DASH_CHECK_MAX_AGE_MIN e cls_common.sh
source "${LS_SCRIPT_DIR}/dsh_cfg.sh"

# códigos de saída (plugins do Nagios)
readonly GI_EXIT_OK=0
readonly GI_EXIT_CRITICAL=2

# -------------------------------------------------------------------------------------
# rótulo de um código de saída
#
# uso: state_label <rc>
#
state_label() {

    case "$1" in
        "${GI_EXIT_OK}")       echo "OK" ;;
        "${GI_EXIT_CRITICAL}") echo "CRITICAL" ;;
        *)                     echo "UNKNOWN" ;;
    esac

} # state_label

# -------------------------------------------------------------------------------------
# fluxo principal:
#   1. confere o heartbeat do dash_sync.sh (cls_check_heartbeat);
#   2. escreve "<ESTADO>: frase" e sai com o código dele.
#
main() {

    local li_rc=0
    local ls_msg

    ls_msg="$(cls_check_heartbeat dash_sync "${DASH_SYNC_OK_FILE}" "${DASH_CHECK_MAX_AGE_MIN}")" || li_rc=$?

    echo "$(state_label "${li_rc}"): ${ls_msg}"

    exit "${li_rc}"

} # main

# < main >-----------------------------------------------------------------------------

# permite carregar as funções acima sem executar o main (testes)
[ "${DASH_CHECK_NO_MAIN:-false}" = true ] && return 0

main

# < the end >--------------------------------------------------------------------------
