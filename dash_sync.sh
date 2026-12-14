#!/usr/bin/env bash
#
# Centro Logístico de Simulação Meteorológica
# Copyright (c) 1995-2026, Instituto de Controle do Espaço Aéreo
#
# dash_sync.sh
# script cron-driven (a cada 1 min) do host de exibição: puxa do host de
# cálculo (GPU) os produtos prontos que os dashboards e o rsmGUI mostram.
#
# Divisão em dois hosts (2026.nov): o host de cálculo roda 21.mvol,
# 27.nowcast, 25.oflow, 25.u-net e o rsm_run.sh (tudo o que abre o
# catalog.db, que é SQLite e não pode ser compartilhado por rede); este host
# só exibe.  A interface é só de arquivos finais, num sentido só:
# - GIFs de saída do 25.oflow e do 25.u-net -> OFLOW_DATA/output, UNET_DATA/output
# - no_cast.* do 25.oflow -> OFLOW_DATA/assets (imagem de "indisponível")
# - JSON e PNG do monrad -> RSM_PATH/data/{temp,output}
# Raios (23.blitz, slm_*) e GOES (03.dat, goes1913.*) rodam NESTE host,
# junto com os dashboards: não têm par aqui de propósito.
#
# workflow:
# - lock de instância (flock); ocupado -> sai com 0
# - um rsync por par (origem remota -> destino local), com:
#   - -a: preserva o mtime, então a regra "sem atualização há > N h" dos
#     dashboards mede a idade da geração, não da cópia (exige NTP nos dois
#     hosts);
#   - --delay-updates: os arquivos do par só trocam de nome no fim, então o
#     dashboard nunca vê um GIF pela metade;
#   - --exclude='.*': ignora os temporários de grava_gif_atomico;
#   - só o padrão do par (o output também tem .jsonl, monitor.json, ...).
# - a falha de um par é [warn] e não impede os outros; o rc final é 1 se
#   algum par falhou.  Uma queda do host de cálculo não precisa de lógica
#   aqui: os GIFs envelhecem e os dashboards mostram "indisponível".
# - só um sucesso completo grava o heartbeat (DASH_SYNC_OK_FILE): um cron
#   removido, um host fora do ar ou um par que falha sempre aparecem no
#   dash_check.sh, sem depender de alguém ler o .err.
# - com CLS_ENV=test, recusa destino fora de CLS_TST_ROOT e host que não seja
#   localhost (cls_check_test_env).
#
# 2026.dez  mlabru  origens remotas renomeadas (cls.oflow, cls.u-net, cls.mrad)
# 2026.nov  mlabru  - configuração no dsh_cfg.sh (como vol_cfg.sh do mvol);
#                     lock em data/state (era data/run)
#                   - heartbeat (cls_heartbeat) no fim de um sucesso
#                     completo, lido pelo dash_check.sh
#                   - trava CLS_ENV=test (cls_check_test_env)
#
# 2026.nov  mlabru  CLS_LIB obrigatória (passo 2): sai o symlink cls_common.sh
#                   da raiz do repo; sem cls.env/CLS_LIB, erro explícito
#
# 2026.nov  mlabru  initial version (divisão host de cálculo × host de exibição)

# depends on: bash, rsync, ssh, flock, dsh_cfg.sh, dsh_common.sh, cls_common.sh

set -euo pipefail

# < configuração >---------------------------------------------------------------------

# diretório deste script
LS_SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

# REPO_ROOT, STATE_DIR, LOG_DIR, destinos (STSC_DATA, OFLOW_DATA, UNET_DATA,
# RSM_PATH), DASH_SYNC_* e cls_common.sh (CLS_LIB obrigatória)
source "${LS_SCRIPT_DIR}/dsh_cfg.sh"
# msg
source "${LS_SCRIPT_DIR}/dsh_common.sh"

# pares "origem remota (relativa à raiz)|destino local|padrão de arquivo"
DASH_SYNC_PAIRS=(
    "cls.oflow/data/output/|${OFLOW_DATA}/output/|*.gif"
    "cls.oflow/data/assets/|${OFLOW_DATA}/assets/|no_cast.*"
    "cls.u-net/data/output/|${UNET_DATA}/output/|*.gif"
    "cls.mrad/data/temp/|${RSM_PATH}/data/temp/|rsm_temp.json"
    "cls.mrad/data/output/|${RSM_PATH}/data/output/|rsm_out.png"
)

# lock de instância
DASH_SYNC_LOCK="${STATE_DIR}/.dash_sync.lock"

# log do shell; o stderr do rsync vai para o .err
DASH_SYNC_LOG_APP="${LOG_DIR}/dash_sync.log"
DASH_SYNC_LOG_ERR="${LOG_DIR}/dash_sync.err"

# -------------------------------------------------------------------------------------
# logger do script (cls_common.sh)
#
log()
{
    cls_log "${DASH_SYNC_LOG_APP}" "${DASH_SYNC_LOG_ERR}" "$@"

} # log

# -------------------------------------------------------------------------------------
# adquire o lock de instância (fd 205, mantido aberto até o fim do script).
# se outra instância já estiver rodando, sai com 0
#
acquire_instance_lock()
{
    exec 205>"${DASH_SYNC_LOCK}"

    if ! flock -n 205; then
        log "[info]: dash_sync já em execução; saindo."
        exit 0
    fi

} # acquire_instance_lock

# -------------------------------------------------------------------------------------
# comando ssh do rsync (-e): BatchMode para nunca pedir senha no cron
#
ssh_command()
{
    local ls_cmd="ssh -o BatchMode=yes"

    if [ -n "${DASH_SYNC_SSH_KEY}" ]; then
        ls_cmd="${ls_cmd} -i ${DASH_SYNC_SSH_KEY}"
    fi

    echo "${ls_cmd}"

} # ssh_command

# -------------------------------------------------------------------------------------
# sincroniza um par
#
# uso: sync_pair <origem relativa à raiz remota> <destino local> <padrão>
# retorno: o código de saída do rsync (0 = sucesso)
#
sync_pair()
{
    local ls_src="${DASH_SYNC_REMOTE_ROOT:+${DASH_SYNC_REMOTE_ROOT}/}$1"
    local ls_dst="$2" ls_pattern="$3"
    local li_rc=0

    mkdir -p "${ls_dst}"

    rsync -a --delay-updates --timeout="${DASH_SYNC_TIMEOUT_S}" \
          -e "$(ssh_command)" \
          --exclude='.*' --include="${ls_pattern}" --exclude='*' \
          "${DASH_SYNC_HOST}:${ls_src}" "${ls_dst}" \
          2>> "${DASH_SYNC_LOG_ERR}" || li_rc=$?

    return "${li_rc}"

} # sync_pair

# -------------------------------------------------------------------------------------
# trava do ambiente de teste (cls_check_test_env, de cls_common.sh): com
# CLS_ENV=test, os destinos precisam estar dentro de CLS_TST_ROOT e o host
# de cálculo precisa ser esta máquina.  O sync só lê do host remoto, mas
# grava por cima dos produtos locais: um teste não pode escrever nos
# diretórios que os dashboards de produção exibem
#
check_test_env()
{
    # "usuário@host" -> "host"
    if ! cls_check_test_env -r "${DASH_SYNC_HOST##*@}" \
            "${OFLOW_DATA}" "${UNET_DATA}" "${RSM_PATH}" 2>> "${DASH_SYNC_LOG_ERR}"; then
        log "[error]: CLS_ENV=test: destino fora de CLS_TST_ROOT ou host remoto; veja ${DASH_SYNC_LOG_ERR}"
        exit 1
    fi

} # check_test_env

# -------------------------------------------------------------------------------------
# fluxo principal:
#
main()
{
    local ls_pair ls_src ls_dst ls_pattern
    local li_rc li_failed=0

    mkdir -p "${STATE_DIR}" "${LOG_DIR}"

    # 1. host de cálculo configurado ?
    if [ -z "${DASH_SYNC_HOST}" ]; then
        log "[error]: DASH_SYNC_HOST não definido; nada a sincronizar."
        exit 1
    fi

    # 2. no ambiente de teste (CLS_ENV=test), só destinos dentro de
    #    CLS_TST_ROOT e só o host local como "host de cálculo"
    check_test_env

    # 3. uma instância por vez
    acquire_instance_lock

    # 4. um rsync por par; a falha de um não impede os outros
    for ls_pair in "${DASH_SYNC_PAIRS[@]}"; do
        IFS='|' read -r ls_src ls_dst ls_pattern <<< "${ls_pair}"

        li_rc=0
        sync_pair "${ls_src}" "${ls_dst}" "${ls_pattern}" || li_rc=$?

        if [ "${li_rc}" -ne 0 ]; then
            log "[warn]: rsync ${DASH_SYNC_HOST}:${ls_src} (${ls_pattern}) falhou (rc=${li_rc}); veja ${DASH_SYNC_LOG_ERR}"
            li_failed=1
        fi
    done

    # 5. rc: 1 se algum par falhou (o cron registra; o próximo ciclo
    #    retenta).  Sem heartbeat: o dash_check.sh acusa o atraso
    if [ "${li_failed}" -ne 0 ]; then
        exit 1
    fi

    # 6. sucesso completo: heartbeat para o dash_check.sh
    cls_heartbeat "${DASH_SYNC_OK_FILE}"

} # main

# < main >-----------------------------------------------------------------------------

# permite carregar a configuração e as funções sem executar o main (testes)
[ "${DASH_SYNC_NO_MAIN:-false}" = true ] && return 0

main

# < the end >--------------------------------------------------------------------------
