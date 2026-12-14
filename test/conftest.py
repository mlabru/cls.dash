import os
import pathlib
import sys

# põe apps/ no sys.path: permite "import widgets.xxx" e "import dash.xxx"
# independente do diretório de onde o pytest for chamado. Insere na posição 0
# para apps/dash ganhar do Plotly Dash, se ele estiver instalado (ver
# apps/dash/__init__.py)
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "apps")))

# roda o Qt sem precisar de um display real (headless / CI)
os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")

import pytest
from PyQt5 import QtWidgets

@pytest.fixture(scope="session")
def qapp():
    """uma única QApplication para todo o processo de testes (exigência do Qt)"""
    app = QtWidgets.QApplication.instance() or QtWidgets.QApplication(sys.argv)
    yield app


@pytest.fixture(autouse=True)
def hidden_radars_state_in_process(monkeypatch):
    """sem arquivo de estado dos radares ocultos (como no desktop): importar
    apps/be/app.py na mesma sessão do pytest o aponta para data/state"""
    from dshcore import dsc_nowcast
    monkeypatch.setattr(dsc_nowcast, "G_HIDDEN_STATE_FILE", None)
    monkeypatch.setattr(dsc_nowcast, "G_HIDDEN_RADARS", set())
    monkeypatch.setattr(dsc_nowcast, "G_HIDDEN_STATE_TOKEN", None)

# a suíte não depende do cls.env de quem a roda (~/.config/cls/cls.env): os
# scripts shell testados herdam este ambiente e não carregam nada de lá
os.environ["CLS_ENV_FILE"] = os.devnull

# cls_common.sh: CLS_LIB do ambiente ou o repo cls.common mais próximo,
# procurado nos dois layouts conhecidos:
# - instalação: irmão do projeto (<raiz>/cls.common, projeto em <raiz>/cls.<proj>)
# - desenvolvimento: <raiz>/cls.common, projeto em <raiz>/<nn>.<proj>/cls.<proj>
# nenhum encontrado: fica o do layout de instalação, e o dsh_cfg.sh falha
# nomeando a CLS_LIB
def _cls_lib_default() -> str:
    llst_candidates = [p / "cls.common" / "bash"
                       for p in pathlib.Path(__file__).resolve().parents[2:4]]

    for l_dir in llst_candidates:
        if (l_dir / "cls_common.sh").is_file():
            return str(l_dir)

    return str(llst_candidates[0])


os.environ.setdefault("CLS_LIB", _cls_lib_default())

