# Centro Logístico de Simulação Meteorológica
# Copyright (c) 1995-2026, Instituto de Controle do Espaço Aéreo
#
# dsh_cfg.sh
# configuração compartilhada pelos scripts dash_*.sh (não é executável
# sozinho: é "sourced" no bloco < configuração > de cada um, antes do
# dsh_common.sh):
# - carrega o cls.env da instalação (CLS_ENV_FILE) antes dos padrões;
# - caminhos do repositório (REPO_ROOT, APPS_DIR, LOG_DIR, STATE_DIR);
# - destinos dos produtos (os mesmos padrões dos dashboards, dsc_env.py);
# - variáveis do dash_sync.sh e do dash_check.sh;
# - cls_common.sh, de CLS_LIB (obrigatória).
#
# precedência: ambiente do processo > cls.env > padrões deste arquivo (ver
# cls.common/etc/cls.env.example).
#
# 2026.dez  mlabru  destinos dos produtos renomeados (cls.oflow, cls.u-net, cls.mrad)
# 2026.nov  mlabru  initial version: configuração separada das funções do
#                   dsh_common.sh (como vol_cfg.sh/vol_common.sh do 21.mvol);
#                   data/run -> data/state; heartbeat do dash_sync.sh

# depends on: bash, cls_common.sh
# shellcheck shell=bash

# < cls.env >--------------------------------------------------------------------------

# ambiente da instalação (CLS_LIB e sobreposições), carregado antes dos
# padrões abaixo; "set -a" exporta para os programas Python
CLS_ENV_FILE="${CLS_ENV_FILE:-${HOME:-}/.config/cls/cls.env}"
# shellcheck source=/dev/null
if [ -r "${CLS_ENV_FILE}" ]; then set -a; source "${CLS_ENV_FILE}"; set +a; fi

# < repositório >----------------------------------------------------------------------

# os dashboards rodam do próprio checkout (apps/), então os caminhos de
# trabalho ficam nele
REPO_ROOT="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
APPS_DIR="${REPO_ROOT}/apps"
LOG_DIR="${REPO_ROOT}/logs"

# estado: PIDs dos componentes, locks, heartbeats e o estado dos radares
# ocultos do backend (apps/be/app.py); mesmo nome do data/state do mvol
STATE_DIR="${REPO_ROOT}/data/state"

# < produtos >-------------------------------------------------------------------------

# destinos locais dos produtos: os mesmos padrões dos dashboards
# (apps/dshcore/dsc_env.py) e do rsm_cfg.sh do 21.mrad
STSC_DATA="${STSC_DATA:-/home/${USER:-$(id -un)}/Public}"
OFLOW_DATA="${OFLOW_DATA:-${STSC_DATA}/cls.oflow/data}"
UNET_DATA="${UNET_DATA:-${STSC_DATA}/cls.u-net/data}"
RSM_PATH="${RSM_PATH:-/home/${USER:-$(id -un)}/Public/cls.mrad}"

# < dash_sync.sh >---------------------------------------------------------------------

# host de cálculo ([usuário@]host); obrigatório para o dash_sync.sh
DASH_SYNC_HOST="${DASH_SYNC_HOST:-}"

# chave ssh (opcional; vazio = a padrão do ssh).  No host de cálculo, a
# entrada dela no authorized_keys deve ser restrita com rrsync -ro
DASH_SYNC_SSH_KEY="${DASH_SYNC_SSH_KEY:-}"

# raiz remota dos produtos: relativa ao home remoto (padrão Public, onde
# ficam cls.oflow/, cls.u-net/ e cls.mrad/) ou absoluta.  Com rrsync -ro restrito a essa
# raiz, defina como vazio (por isso "-" e não ":-")
DASH_SYNC_REMOTE_ROOT="${DASH_SYNC_REMOTE_ROOT-Public}"

# limite de inatividade de cada rsync (s), para um host travado não segurar
# o lock além do próximo ciclo
DASH_SYNC_TIMEOUT_S="${DASH_SYNC_TIMEOUT_S:-50}"

# heartbeat: último sucesso completo do dash_sync.sh (cls_heartbeat), lido
# pelo dash_check.sh
DASH_SYNC_OK_FILE="${DASH_SYNC_OK_FILE:-${STATE_DIR}/dash_sync.ok}"

# < dash_check.sh >--------------------------------------------------------------------

# idade máxima do heartbeat (min): o sync roda a cada minuto, então 10 =
# dez ciclos seguidos sem sucesso
DASH_CHECK_MAX_AGE_MIN="${DASH_CHECK_MAX_AGE_MIN:-10}"

# < cls_common.sh >--------------------------------------------------------------------

# CLS_LIB (cls.env) é obrigatória: sem ela não há cls_common.sh -- falha
# aqui, com a causa, em vez de num "command not found" mais adiante
if [ ! -r "${CLS_LIB:-}/cls_common.sh" ]; then
    echo "[error]: CLS_LIB='${CLS_LIB:-}' sem cls_common.sh; defina-a no cls.env (${CLS_ENV_FILE})" >&2
    exit 1
fi

# check_log_size, cls_log, cls_check_test_env, cls_heartbeat,
# cls_check_heartbeat (comum aos projetos cls)
source "${CLS_LIB}/cls_common.sh"

# < the end >--------------------------------------------------------------------------
