#!/usr/bin/env bash
#
# Centro Logístico de Simulação Meteorológica
# Copyright (c) 1995-2026, Instituto de Controle do Espaço Aéreo
#
# dash_web.sh
# sobe em background o dashboard web: backend Flask (apps/be, servido pelo
# gunicorn) + frontend estático (apps/fe, servido pelo apps/fe/fe_server.py:
# o http.server com "Cache-Control: no-cache", para o navegador pegar o
# app.js/style.css novos logo após um deploy, sem "?v=" no index.html).
# Componente já rodando não é tocado: no host de exibição o cron roda este
# script como vigia (sobe o que tiver caído).
#
# O backend roda no gunicorn, e não com "python3 app.py": o servidor de
# desenvolvimento do Flask, com FLASK_DEBUG=true e HOST=0.0.0.0, expõe na rede
# o debugger do Werkzeug (execução remota de código). O gunicorn ignora
# FLASK_DEBUG. Para depurar, rode "python3 app.py" à mão, em apps/be.
#
# uso: ./dash_web.sh
#
# variáveis de ambiente opcionais:
#   FRONTEND_PORT     porta do servidor estático do frontend (padrão 8080,
#                     precisa bater com CORS_ORIGINS em apps/be/.env)
#   BACKEND_WORKERS   processos do gunicorn (padrão 4)
#
# HOST e PORT do backend vêm de apps/be/.env (padrão 0.0.0.0:8000): o
# gunicorn precisa deles antes de importar o app, que é quem lê o .env.
#
# PIDs em data/state/{backend,frontend}.pid, logs em logs/; ./dash_off.sh
# web para parar (o gunicorn e seus workers estão no mesmo grupo de
# processos).
#
# 2026.dez  mlabru  check_cors: aviso de apps/be/.env ausente ou de
#                   CORS_ORIGINS sem a origem do frontend (tela preta)
#
# 2026.nov  mlabru  modelo dos scripts cls: cabeçalho ICEA, set -euo
#                   pipefail, dsh_cfg.sh/dsh_common.sh, main(), níveis de
#                   mensagem; PIDs em data/state (era data/run)
#
# 2026.nov  mlabru  frontend no fe_server.py (no-cache) em vez de
#                   "python3 -m http.server"
#
# 2026.nov  mlabru  backend no gunicorn em vez do servidor de desenvolvimento

# depends on: bash, gunicorn, python3, sed, dsh_cfg.sh, dsh_common.sh

set -euo pipefail

# < configuração >---------------------------------------------------------------------

# diretório deste script
LS_SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

# caminhos, cls.env e cls_common.sh
source "${LS_SCRIPT_DIR}/dsh_cfg.sh"
# msg, start_one
source "${LS_SCRIPT_DIR}/dsh_common.sh"

FRONTEND_PORT="${FRONTEND_PORT:-8080}"
BACKEND_WORKERS="${BACKEND_WORKERS:-4}"

# -------------------------------------------------------------------------------------
# valor de uma chave do apps/be/.env, lido como texto (sem executar o
# arquivo); o ambiente tem precedência, como no load_dotenv do app.py
#
# uso: env_value <chave> <padrão>
#
env_value() {

    local ls_key="$1" ls_default="$2" ls_value=""

    if [ -n "${!ls_key:-}" ]; then
        echo "${!ls_key}"
        return
    fi

    # .env ausente não é erro: vale o padrão
    if [ -r "${APPS_DIR}/be/.env" ]; then
        ls_value="$(sed -n "s/^[[:space:]]*${ls_key}[[:space:]]*=[[:space:]]*//p" \
                    "${APPS_DIR}/be/.env" | tail -n 1 | tr -d "\"'\r")"
    fi

    echo "${ls_value:-${ls_default}}"

} # env_value

# -------------------------------------------------------------------------------------
# avisa (sem impedir a subida) quando o CORS do backend não libera o
# frontend desta máquina: o navegador bloqueia o /api/config e a página fica
# em tela preta, sem erro em log nenhum (só no console do navegador).
# Mesmo padrão de CORS_ORIGINS do app.py
#
check_cors() {

    local ls_origin="http://localhost:${FRONTEND_PORT}" ls_origins

    if [ ! -r "${APPS_DIR}/be/.env" ]; then
        msg warn "[backend] apps/be/.env ausente: valem os padrões (copie de apps/be/.env.example)"
    fi

    # lista sem espaços, entre vírgulas, para casar item inteiro
    ls_origins="$(env_value CORS_ORIGINS http://localhost:8080)"
    ls_origins=",${ls_origins//[[:space:]]/},"

    if [[ "${ls_origins}" != *",${ls_origin},"* ]]; then
        msg warn "[backend] CORS_ORIGINS não inclui ${ls_origin}: o frontend em localhost fica em tela preta (ajuste apps/be/.env)"
    fi

} # check_cors

# -------------------------------------------------------------------------------------
# fluxo principal:
#   1. gunicorn instalado ?
#   2. sobe o backend e o frontend (cada um só se não estiver rodando).
#
main() {

    local ls_host ls_port
    local li_rc=0

    # 1. gunicorn instalado ?
    if ! command -v gunicorn > /dev/null 2>&1; then
        msg error "[backend] gunicorn não encontrado (pip install -r apps/be/requirements.txt)"
        exit 1
    fi

    ls_host="$(env_value HOST 0.0.0.0)"
    ls_port="$(env_value PORT 8000)"

    check_cors

    # 2. backend e frontend
    start_one backend  "${APPS_DIR}/be" gunicorn -w "${BACKEND_WORKERS}" \
                       -b "${ls_host}:${ls_port}" app:app || li_rc=1
    start_one frontend "${APPS_DIR}/fe" python3 fe_server.py "${FRONTEND_PORT}" || li_rc=1

    if [ "${li_rc}" -eq 0 ]; then
        msg info "dashboard web: http://localhost:${FRONTEND_PORT} (frontend), http://localhost:${ls_port}/api/config (backend)"
    fi
    msg info "logs em ${LOG_DIR#"${REPO_ROOT}"/}/; para parar: ./dash_off.sh web"

    exit "${li_rc}"

} # main

# < main >-----------------------------------------------------------------------------

# permite carregar a configuração e as funções sem executar o main (testes)
[ "${DASH_WEB_NO_MAIN:-false}" = true ] && return 0

main

# < the end >--------------------------------------------------------------------------
