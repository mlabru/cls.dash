"""
Centro Logístico de Simulação Meteorológica
Copyright (c) 1995-2026, Instituto de Controle do Espaço Aéreo

test_fe_node
roda a suíte do frontend (apps/fe, "node --test" + jsdom) dentro do pytest.

O cls_ws.sh do cls.test ("cls_ws.sh test") roda só o pytest de cada
repositório; sem isto, os testes do app.js ficavam fora da verificação do
sistema.  Sem node ou sem apps/fe/node_modules (jsdom), o teste é pulado com
o motivo, em vez de falhar: a suíte Python continua rodando num host sem
Node.

2026.nov  mlabru  initial version
"""
# python library
import shutil
import subprocess
from pathlib import Path

# pytest
import pytest

CPTH_FE = Path(__file__).resolve().parent.parent / "apps" / "fe"

CS_NODE = shutil.which("node")


@pytest.mark.skipif(CS_NODE is None, reason="node indisponível")
@pytest.mark.skipif(not (CPTH_FE / "node_modules" / "jsdom").is_dir(),
                    reason="apps/fe/node_modules sem jsdom (npm install em apps/fe)")
def test_frontend_node_test():
    # timeout: o h07 registrou um "node --test" que não terminava
    l_res = subprocess.run([CS_NODE, "--test"], cwd=CPTH_FE,
                           capture_output=True, text=True, timeout=300)

    assert l_res.returncode == 0, l_res.stdout[-4000:] + l_res.stderr[-2000:]
    assert "# fail 0" in l_res.stdout
