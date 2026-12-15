"""
Centro Logístico de Simulação Meteorológica
Copyright (c) 1995-2026, Instituto de Controle do Espaço Aéreo

test_dash_scripts_sh
testes dos scripts shell do host de exibição, fora o dash_sync.sh
(test_dash_sync_sh.py): o verificador dash_check.sh, os lançadores
(start_one/stop_one do dsh_common.sh, dash_off.sh, env_value do dash_web.sh)
e a exigência de CLS_LIB do dsh_cfg.sh.

os scripts rodam numa cópia em tmp_path, então data/state e logs/ ficam no
tmp; cls_common.sh vem de CLS_LIB (test/conftest.py).

2026.nov  mlabru  initial version
"""
# python library
import os
import shutil
import subprocess
import time
from pathlib import Path

# pytest
import pytest

# < constantes >-------------------------------------------------------------------------

CPTH_REPO = Path(__file__).resolve().parent.parent

CLST_SCRIPTS = ("dsh_cfg.sh", "dsh_common.sh", "dash_check.sh", "dash_off.sh", "dash_web.sh")

pytestmark = pytest.mark.skipif(shutil.which("setsid") is None, reason="setsid indisponível")


# < fixtures >---------------------------------------------------------------------------

@pytest.fixture
def repo(tmp_path):
    """cópia dos scripts e ambiente sem as variáveis do dash do shell de quem roda"""
    l_repo = tmp_path / "repo"
    (l_repo / "apps" / "be").mkdir(parents=True)

    for ls_name in CLST_SCRIPTS:
        shutil.copy(CPTH_REPO / ls_name, l_repo / ls_name)

    # CORS_ORIGINS: o app.py, importado pelos testes do backend, carrega o
    # apps/be/.env no os.environ do pytest
    ldct_env = {k: v for k, v in os.environ.items()
                if not k.startswith(("DASH_", "HOST", "PORT", "CORS_", "FRONTEND_"))}
    ldct_env["HOME"] = str(tmp_path)

    return {"dir": l_repo, "env": ldct_env}


def _run(fdct_repo: dict, fs_script: str, *flst_args, **fdct_env) -> subprocess.CompletedProcess:
    """roda um script da cópia"""
    return subprocess.run(["bash", str(fdct_repo["dir"] / fs_script), *flst_args],
                          env=dict(fdct_repo["env"], **fdct_env),
                          capture_output=True, text=True, timeout=60)


def _bash(fdct_repo: dict, fs_body: str, **fdct_env) -> subprocess.CompletedProcess:
    """carrega dsh_cfg.sh + dsh_common.sh e roda fs_body"""
    ls_script = (f'set -euo pipefail; source "{fdct_repo["dir"]}/dsh_cfg.sh"; '
                 f'source "{fdct_repo["dir"]}/dsh_common.sh"; {fs_body}')
    return subprocess.run(["bash", "-c", ls_script], env=dict(fdct_repo["env"], **fdct_env),
                          capture_output=True, text=True, timeout=60)


def _heartbeat(fdct_repo: dict, fi_age_s: int) -> None:
    """grava o heartbeat do dash_sync.sh com a idade pedida"""
    lpth = fdct_repo["dir"] / "data/state/dash_sync.ok"
    lpth.parent.mkdir(parents=True, exist_ok=True)
    lpth.write_text(f"{int(time.time()) - fi_age_s} 2026-11-25T00:00:00Z\n")


# < dash_check.sh >----------------------------------------------------------------------

def test_check_sem_heartbeat_e_unknown(repo):
    l_res = _run(repo, "dash_check.sh")

    assert l_res.returncode == 3
    assert l_res.stdout.startswith("UNKNOWN: dash_sync sem heartbeat")


def test_check_heartbeat_recente_e_ok(repo):
    _heartbeat(repo, 60)
    l_res = _run(repo, "dash_check.sh")

    assert l_res.returncode == 0
    assert l_res.stdout.startswith("OK: dash_sync ok há 1 min")


def test_check_heartbeat_velho_e_critical(repo):
    _heartbeat(repo, 11 * 60)
    l_res = _run(repo, "dash_check.sh")

    assert l_res.returncode == 2
    assert l_res.stdout.startswith("CRITICAL: dash_sync sem sucesso há 11 min (máx 10")


def test_check_idade_maxima_configuravel(repo):
    _heartbeat(repo, 11 * 60)
    assert _run(repo, "dash_check.sh", DASH_CHECK_MAX_AGE_MIN="30").returncode == 0


# < dsh_cfg.sh >-------------------------------------------------------------------------

def test_sem_cls_lib_e_erro_nomeando_a_variavel(repo):
    l_res = _run(repo, "dash_off.sh", CLS_LIB=str(repo["dir"] / "nada"))

    assert l_res.returncode == 1
    assert "CLS_LIB" in l_res.stderr


# < start_one / stop_one / dash_off.sh >-------------------------------------------------

def test_start_e_stop_matam_o_grupo_de_processos(repo):
    # o componente cria um filho: o stop_one precisa derrubar os dois
    l_res = _bash(repo, 'start_one teste "${REPO_ROOT}" bash -c "sleep 60 & sleep 60"; '
                        'cat "${STATE_DIR}/teste.pid"')
    assert l_res.returncode == 0, l_res.stderr
    assert "[info]: [teste] iniciado" in l_res.stdout

    li_pid = int(l_res.stdout.strip().splitlines()[-1])
    assert os.getpgid(li_pid) == li_pid

    l_res = _bash(repo, 'stop_one teste')
    assert l_res.returncode == 0, l_res.stderr
    assert "[info]: [teste] parado" in l_res.stdout
    assert not (repo["dir"] / "data/state/teste.pid").exists()

    time.sleep(0.3)
    l_ps = subprocess.run(["pgrep", "-g", str(li_pid)], capture_output=True)
    assert l_ps.returncode == 1, l_ps.stdout


def test_start_de_componente_rodando_nao_faz_nada(repo):
    l_res = _bash(repo, 'start_one teste "${REPO_ROOT}" sleep 60; '
                        'start_one teste "${REPO_ROOT}" sleep 60; stop_one teste')

    assert l_res.returncode == 0, l_res.stderr
    assert "[info]: [teste] já está rodando" in l_res.stdout


def test_start_de_processo_que_morre_logo_e_erro(repo):
    # ex.: porta ocupada; o pidfile chega a ser gravado antes do exec
    l_res = _bash(repo, 'start_one teste "${REPO_ROOT}" bash -c "sleep 0.3; exit 1"',
                  DSH_START_SETTLE_S="1")

    assert l_res.returncode != 0
    assert "[error]: [teste] morreu logo ao iniciar" in l_res.stderr
    assert "iniciado" not in l_res.stdout
    assert not (repo["dir"] / "data/state/teste.pid").exists()


def test_dash_off_sem_pidfiles(repo):
    l_res = _run(repo, "dash_off.sh")

    assert l_res.returncode == 0, l_res.stderr
    assert "[info]: [backend] não está rodando" in l_res.stdout
    assert "[info]: [ctrlpad] não está rodando" in l_res.stdout


def test_dash_off_pidfile_orfao_e_removido(repo):
    lpth = repo["dir"] / "data/state/desktop.pid"
    lpth.parent.mkdir(parents=True)
    lpth.write_text("999999999\n")

    l_res = _run(repo, "dash_off.sh", "desktop")

    assert l_res.returncode == 0, l_res.stderr
    assert "[warn]: [desktop] pidfile órfão" in l_res.stderr
    assert not lpth.exists()


def test_dash_off_grupo_desconhecido(repo):
    l_res = _run(repo, "dash_off.sh", "xyz")

    assert l_res.returncode == 1
    assert "[error]: grupo desconhecido" in l_res.stderr


# < dash_web.sh: env_value >-------------------------------------------------------------

def _env_value(fdct_repo: dict, fs_key: str, **fdct_env) -> subprocess.CompletedProcess:
    ls_script = (f'DASH_WEB_NO_MAIN=true; source "{fdct_repo["dir"]}/dash_web.sh"; '
                 f'env_value {fs_key} padrao')
    return subprocess.run(["bash", "-c", ls_script], env=dict(fdct_repo["env"], **fdct_env),
                          capture_output=True, text=True, timeout=60)


def test_env_value_sem_env_usa_o_padrao(repo):
    # sem apps/be/.env, o sed falharia e o set -e/pipefail abortaria o script
    l_res = _env_value(repo, "PORT")

    assert l_res.returncode == 0, l_res.stderr
    assert l_res.stdout.strip() == "padrao"


def test_env_value_le_o_env_e_o_ambiente_vence(repo):
    (repo["dir"] / "apps/be/.env").write_text('HOST=0.0.0.0\nPORT = "8001"\n')

    assert _env_value(repo, "PORT").stdout.strip() == "8001"
    assert _env_value(repo, "PORT", PORT="9000").stdout.strip() == "9000"


# < dash_web.sh: check_cors >------------------------------------------------------------

def _check_cors(fdct_repo: dict, **fdct_env) -> subprocess.CompletedProcess:
    ls_script = (f'DASH_WEB_NO_MAIN=true; source "{fdct_repo["dir"]}/dash_web.sh"; '
                 f'check_cors')
    return subprocess.run(["bash", "-c", ls_script], env=dict(fdct_repo["env"], **fdct_env),
                          capture_output=True, text=True, timeout=60)


def test_check_cors_sem_env_avisa_so_do_env(repo):
    # sem .env vale o padrão do app.py (http://localhost:8080), que casa com o
    # FRONTEND_PORT padrão: só o aviso do .env ausente
    l_res = _check_cors(repo)

    assert l_res.returncode == 0, l_res.stderr
    assert "apps/be/.env ausente" in l_res.stderr
    assert "CORS_ORIGINS não inclui" not in l_res.stderr


def test_check_cors_origem_na_lista_com_espacos_nao_avisa(repo):
    (repo["dir"] / "apps/be/.env").write_text(
        "CORS_ORIGINS=http://videowall:8080, http://localhost:8080\n")

    l_res = _check_cors(repo)

    assert l_res.returncode == 0, l_res.stderr
    assert l_res.stderr == ""


def test_check_cors_sem_a_porta_do_frontend_avisa(repo):
    # o caso da tela preta: origem sem a porta, ou outra porta no FRONTEND_PORT
    (repo["dir"] / "apps/be/.env").write_text("CORS_ORIGINS=http://localhost\n")

    assert "CORS_ORIGINS não inclui http://localhost:8080" in _check_cors(repo).stderr

    (repo["dir"] / "apps/be/.env").write_text("CORS_ORIGINS=http://localhost:8080\n")

    assert "CORS_ORIGINS não inclui http://localhost:9090" in \
        _check_cors(repo, FRONTEND_PORT="9090").stderr
