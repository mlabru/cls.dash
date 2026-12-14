# Centro Logístico de Simulação Meteorológica
# Copyright (c) 1995-2026, Instituto de Controle do Espaço Aéreo
#
# dsh_common.sh
# funções compartilhadas pelos scripts dash_*.sh (não é executável sozinho:
# é "sourced" depois do dsh_cfg.sh, que define os caminhos e carrega o
# cls_common.sh):
# - msg: mensagem de console com nível ([info]/[warn]/[error]);
# - is_running / start_one / stop_one: componentes em background, com o
#   PID gravado em STATE_DIR/<componente>.pid.
#
# 2026.dez  mlabru  start_one: processo que morre logo ao subir é erro
#                   (DSH_START_SETTLE_S), e não "iniciado"
#
# 2026.nov  mlabru  configuração movida para o dsh_cfg.sh; msg() com os
#                   níveis comuns do cls; stop_one (era do dash_off.sh);
#                   PIDs em data/state (era data/run)
#
# 2026.nov  mlabru  cls.env carregado antes dos padrões
#
# 2026.ago  mlabru  initial version (funções do antigo dash_on.sh; data
#                   aproximada, anterior ao git)

# depends on: bash, coreutils, setsid, dsh_cfg.sh
# shellcheck shell=bash

# < msg >------------------------------------------------------------------------------
#
# mensagem de console dos lançadores (vão para o terminal ou para o .last do
# cron); níveis como os do cls_log: [info] em stdout, [warn]/[error] em
# stderr
#
# uso: msg info|warn|error "<texto>"
#
msg() {

    local ls_level="$1"
    shift

    if [ "${ls_level}" = info ]; then
        echo "[${ls_level}]: $*"
    else
        echo "[${ls_level}]: $*" >&2
    fi

} # msg

# < is_running >-----------------------------------------------------------------------
#
# uso: is_running <pidfile>   (0 se o processo do pidfile existe)
#
is_running() {

    local ls_pidfile="$1"

    [ -s "${ls_pidfile}" ] && kill -0 "$(cat "${ls_pidfile}")" 2> /dev/null

} # is_running

# < start_one >------------------------------------------------------------------------
#
# lança o comando com setsid, em sua própria sessão/grupo de processos, e
# grava o PID real (de dentro do próprio processo, antes do exec) no
# pidfile.  Evita o descompasso entre o PID que o bash vê com "$!" e o PID
# do comando final quando o setsid precisa fazer um fork interno; o PID
# gravado também é o PGID, que o stop_one usa para matar o grupo inteiro.
# Componente já rodando: não faz nada (os scripts servem de vigia no cron).
# Só reporta "iniciado" se o processo ainda estiver vivo depois de
# DSH_START_SETTLE_S segundos (padrão 2); senão é erro e o pidfile é removido.
#
# uso: start_one <nome> <diretório de trabalho> <comando...>
#
start_one() {

    local ls_name="$1" ls_workdir="$2"
    shift 2

    local ls_pidfile="${STATE_DIR}/${ls_name}.pid"
    local ls_logfile="${LOG_DIR}/${ls_name}.log"

    mkdir -p "${STATE_DIR}" "${LOG_DIR}"

    if is_running "${ls_pidfile}"; then
        msg info "[${ls_name}] já está rodando (PID $(cat "${ls_pidfile}"))"
        return 0
    fi

    rm -f "${ls_pidfile}"

    ( cd "${ls_workdir}" && setsid bash -c 'echo $$ > "$0"; exec "$@"' "${ls_pidfile}" "$@" ) \
        > "${ls_logfile}" 2>&1 &
    disown 2> /dev/null || true

    # espera o pidfile ser escrito pelo processo real (até ~2 s)
    for _ in $(seq 1 20); do
        [ -s "${ls_pidfile}" ] && break
        sleep 0.1
    done

    if [ ! -s "${ls_pidfile}" ]; then
        msg error "[${ls_name}] falhou ao iniciar; veja ${ls_logfile#"${REPO_ROOT}"/}"
        return 1
    fi

    # o pidfile é gravado antes do exec: um comando que morre logo ao subir
    # (porta ocupada, import quebrado) ainda o deixaria escrito.  Confirma que
    # o processo continua vivo por DSH_START_SETTLE_S segundos
    local ls_pid
    ls_pid="$(cat "${ls_pidfile}")"

    for _ in $(seq 1 "$(( ${DSH_START_SETTLE_S:-2} * 10 ))"); do
        kill -0 "${ls_pid}" 2> /dev/null || break
        sleep 0.1
    done

    if ! kill -0 "${ls_pid}" 2> /dev/null; then
        rm -f "${ls_pidfile}"
        msg error "[${ls_name}] morreu logo ao iniciar (PID ${ls_pid}); veja ${ls_logfile#"${REPO_ROOT}"/}"
        return 1
    fi

    msg info "[${ls_name}] iniciado (PID $(cat "${ls_pidfile}")); log em ${ls_logfile#"${REPO_ROOT}"/}"

} # start_one

# < stop_one >-------------------------------------------------------------------------
#
# para um componente iniciado por start_one: SIGTERM no grupo de processos
# (-PID = PGID, ver start_one), SIGKILL se não sair em 5 s.  Matar o grupo
# derruba também os filhos (workers do gunicorn, reloader do Werkzeug), que
# senão ficariam segurando a porta.
#
# uso: stop_one <nome>
#
stop_one() {

    local ls_name="$1"
    local ls_pidfile="${STATE_DIR}/${ls_name}.pid"
    local ls_pid

    if [ ! -s "${ls_pidfile}" ]; then
        msg info "[${ls_name}] não está rodando (sem pidfile)"
        return 0
    fi

    ls_pid="$(cat "${ls_pidfile}")"

    if ! kill -0 "${ls_pid}" 2> /dev/null; then
        msg warn "[${ls_name}] pidfile órfão (processo ${ls_pid} não existe mais); removendo"
        rm -f "${ls_pidfile}"
        return 0
    fi

    msg info "[${ls_name}] parando (PID ${ls_pid})..."

    # se o grupo já não existir por algum motivo, cai para matar só o PID
    kill -TERM -- "-${ls_pid}" 2> /dev/null || kill -TERM "${ls_pid}" 2> /dev/null || true

    for _ in $(seq 1 25); do
        kill -0 "${ls_pid}" 2> /dev/null || break
        sleep 0.2
    done

    if kill -0 "${ls_pid}" 2> /dev/null; then
        msg warn "[${ls_name}] não respondeu a SIGTERM em 5 s; forçando com SIGKILL"
        kill -KILL -- "-${ls_pid}" 2> /dev/null || kill -KILL "${ls_pid}" 2> /dev/null || true
        sleep 0.3
    fi

    rm -f "${ls_pidfile}"
    msg info "[${ls_name}] parado"

} # stop_one

# < the end >--------------------------------------------------------------------------
