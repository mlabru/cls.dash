# cls.dash

**Dashboard do videowall**: apresentação rotativa dos produtos meteorológicos do cls (painel de recepção radar, raios, GOES e nowcast radar) para a sala de operações.

O dashboard só **exibe**: não calcula nada, só lê os arquivos que os outros pipelines gravam. O modelo é o mesmo nas duas interfaces: uma lista de páginas, cada uma com uma duração e até 3 quadros (imagem, GIF ou MP4), que se alternam num temporizador.

Há **duas interfaces**, lado a lado, que leem o **mesmo `apps/be/config.json`** pelo pacote comum `apps/dshcore`:

1. **Web** (`apps/be` + `apps/fe`): API JSON em Flask (gunicorn) e um frontend estático em JavaScript puro, para abrir num navegador;
2. **Desktop** (`apps/dashViewQt.py`): aplicativo PyQt5 em tela cheia para o PC do videowall, comandado pelo **control pad** (`apps/dashCtrlPad.py`, tela de toque) por UDP.

A cada troca de página:

1. o `config.json` é relido só se mudou (caminho + mtime); um arquivo quebrado é logado e a última versão válida continua valendo;

2. a entrada `"type": "nowcast"` é expandida em **uma página por radar**, com duas linhas: o mosaico do 25.oflow (pySTEPS, rainymotion, OpenCV) em cima e o do 25.u-net (pytorch, rainnet, smaat) embaixo, só os de 400 km. Um mosaico ausente ou com mais de `NOWCAST_MAX_AGE_HOURS` (2 h) vira a imagem "indisponível"; um radar com os dois assim é ocultado e listado no aviso do cabeçalho ("Sem atualização há mais de N h: ...");

3. cada quadro mostra o arquivo com o rodapé "Última atualização em ..." (hora **local**, para o público); um arquivo ausente ou que não decodifica vira a imagem "indisponível".

**Alerta prioritário**: enquanto existir `$STSC_DATA/ALERTA_ATIVO.txt`, as duas interfaces ficam presas na primeira página, com o cabeçalho vermelho, e ignoram a navegação. O botão de alerta do control pad só cria/apaga esse arquivo, então ele só funciona se o pad e o dashboard virem o mesmo sistema de arquivos.

## Arquivos

- `dash_web.sh` - sobe o backend (gunicorn) e o frontend web, se ainda não estiverem rodando
- `dash_dsk.sh` - sobe o dashboard desktop (`dashViewQt.py`)
- `dash_pad.sh` - sobe o control pad (`dashCtrlPad.py`)
- `dash_off.sh` - para os componentes (`all`, `web`, `desktop` ou `ctrlpad`; padrão `all`), pelo grupo de processos inteiro
- `dash_sync.sh` - (cron) puxa os produtos do host de cálculo por rsync
- `dash_check.sh` - verificação externa (códigos Nagios) do heartbeat do `dash_sync.sh`
- `dsh_common.sh` - só funções: `msg`, `is_running`, `start_one`, `stop_one`
- `dsh_cfg.sh` - só ambiente: `cls.env`, caminhos do repo, destinos dos produtos e as variáveis `DASH_SYNC_*`/`DASH_CHECK_*`
- `apps/dshcore/` - regras comuns às duas interfaces (só biblioteca padrão):
  - `dsc_env.py`: variáveis de ambiente e padrões
  - `dsc_config.py`: leitura, validação e cache do `config.json`
  - `dsc_nowcast.py`: a regra das páginas de nowcast
- `apps/be/` - backend web:
  - `app.py`: `GET /api/config`, `/api/state` (alerta), `/media/...` e `/health`
  - `config.json`: as páginas, comuns às duas interfaces
  - `.env.example`: modelo do `.env` (`HOST`, `PORT`, `FLASK_DEBUG`, `CORS_ORIGINS`, `CONFIG_FILE`)
- `apps/fe/` - frontend web: `index.html`, `app.js`, `style.css` e o `fe_server.py` (servidor estático com `Cache-Control: no-cache`)
- `apps/dash/` - o dashboard desktop e o control pad (`dsh_dashbrd`, `dsh_ctrlpad`, `dsh_rmtsrv` (servidor UDP), `dsh_nowcast`, `dsh_config`)
- `apps/widgets/` - os quadros do desktop (`wid_tile`, `wid_image`)
- `test/`, `apps/be/test/`, `apps/fe/test/` - testes (pytest e `node --test`)

Prefixos: `dsh`/`dash` = desktop e scripts, `dsc` = comum (`dshcore`).

`cls_common.sh` (log, heartbeat, guarda de ambiente de teste) vem do repo `cls.common`, pelo `CLS_LIB` do `cls.env` da instalação.

O guia de manutenção (`.doc/guia_manutencao.md`), as decisões (`.doc/DECISOES.md`) e o `CLAUDE.md` descrevem as regras, o mapa do código e as armadilhas.

## Configuração das páginas

`apps/be/config.json`:

```json
{
  "refresh_seconds": 10,
  "roots": {
    "blitz": "${BLITZ_DATA:-$STSC_DATA/cls.blitz/data}/output"
  },
  "pages": [
    {
      "name": "Monitoramento de Raios",
      "duration": 15,
      "tiles": [
        { "type": "image", "root": "blitz", "file": "slm_now.png", "title": "Situação Atual" },
        { "type": "video", "root": "blitz", "file": "slm_out.mp4", "title": "Nowcast (30 minutos)" }
      ]
    },
    {
      "type": "nowcast",
      "name": "Nowcast Radar 400 km",
      "duration": 20,
      "radars": [["CGU", "Canguçu"], ["SRO", "São Roque"]]
    }
  ]
}
```

- `roots`: diretórios nomeados, com `$VAR`, `${VAR}` e `${VAR:-padrão}` (relativos ao diretório do `config.json`); `nowcast` e `_unavailable` são nomes reservados. Um root ainda inexistente não invalida o arquivo: o `/health` aponta o que falta;
- quadro: `type` (`image`, `gif` ou `video`; o desktop decide pela extensão), `root`, `file` (relativo, sem `..`) e `title` opcional;
- página: `duration` > 0 sempre, e `name` nas páginas comuns. Na web, até 3 quadros por página.

O arquivo pode ser editado com o dashboard rodando: vale na próxima troca de página.

## Dependências

`bash`, coreutils, `flock`, `setsid` e `rsync` (+ `ssh`) para o `dash_sync.sh`.

Python 3 com:
- web: flask, flask-cors, gunicorn, python-dotenv (`apps/be/requirements.txt`);
- desktop: PyQt5 (`apps/requirements-desktop.txt`); os tiles MP4 precisam ainda dos plugins do GStreamer do sistema (Debian: `gstreamer1.0-plugins-good`, `gstreamer1.0-libav`).

Para os testes: `requirements-dev.txt` (as duas listas + pytest), o checkout de `cls.common` e, para o frontend, `node` (20+) com o `jsdom` de `apps/fe/node_modules`.

## Instalação

1. Clone o repo e o `cls.common`. Copie `cls.common/etc/cls.env.example` para `~/.config/cls/cls.env` (ou aponte `CLS_ENV_FILE`) e defina `CLS_LIB`. Sem ela, os scripts param com erro.

2. Web: copie `apps/be/.env.example` para `apps/be/.env` e ajuste `CORS_ORIGINS` para a origem do frontend (ex.: `http://videowall:8080`). **Nunca** `FLASK_DEBUG=true` com `HOST=0.0.0.0`: o debugger do Werkzeug fica exposto na rede.

3. Desktop: a porta UDP é 5005. Defina `DASH_ALLOWED_IPS` (IPs do control pad, separados por vírgula): vazio aceita qualquer origem, e o protocolo não tem autenticação.

4. Ajuste os caminhos dos produtos se preciso. Os padrões seguem o layout em `~/Public`: `STSC_DATA` (padrão `/home/<usuário>/Public`, onde fica também o arquivo de alerta), `OFLOW_DATA`, `UNET_DATA`, `RSM_PATH`, `BLITZ_DATA`, `GOES_DATA`. O ambiente e o `cls.env` têm precedência.

5. Crontab (os scripts de partida não fazem nada se o componente já estiver rodando, então servem de watchdog):

   ```
   * * * * *    bash <repo>/dash_web.sh > /dev/null 2>&1
   * * * * *    DASH_SYNC_HOST=<usuário>@<host-gpu> bash <repo>/dash_sync.sh > /dev/null 2>&1
   */10 * * * * bash <repo>/dash_check.sh > /dev/null || <notificar>
   ```

   O desktop e o pad precisam de uma sessão gráfica: `bash dash_dsk.sh` e `bash dash_pad.sh`. O `<notificar>` é o canal da casa (e-mail, Nagios, …); o projeto não tem um.

### Dois hosts

mvol, nowcast, oflow, u-net e mrad rodam num host de cálculo (GPU) separado, porque todos abrem o `catalog.db` do SQLite, que não pode ser compartilhado pela rede. Este host exibe e roda localmente raios (23.blitz) e GOES (03.dat), que por isso não têm par de sincronização.

O `dash_sync.sh` (cron, a cada minuto) **puxa** só os produtos finais, com `rsync -a --delay-updates`:

| Origem (relativa a `DASH_SYNC_REMOTE_ROOT`) | Destino | Arquivos |
|---|---|---|
| `cls.oflow/data/output/` | `$OFLOW_DATA/output/` | `*.gif` |
| `cls.oflow/data/assets/` | `$OFLOW_DATA/assets/` | `no_cast.*` |
| `cls.u-net/data/output/` | `$UNET_DATA/output/` | `*.gif` |
| `cls.mrad/data/temp/` | `$RSM_PATH/data/temp/` | `rsm_temp.json` |
| `cls.mrad/data/output/` | `$RSM_PATH/data/output/` | `rsm_out.png` |

O `-a` mantém o mtime, então "sem atualização há mais de N h" mede a idade de geração (NTP nos dois hosts). Variáveis: `DASH_SYNC_HOST` (obrigatória), `DASH_SYNC_SSH_KEY` (opcional; restrinja a chave no host de cálculo com `rrsync -ro`), `DASH_SYNC_REMOTE_ROOT` (padrão `Public`; vazio com `rrsync`). Um par que falha é um aviso e não impede os outros; só uma execução completa grava o heartbeat. O passo a passo está em `27.nowcast/cls.nowcast/.doc/deploy_2hosts.md`.

## Uso

```bash
bash dash_web.sh              # backend :8000 (gunicorn, 4 workers) + frontend :8080
bash dash_dsk.sh              # dashboard desktop
bash dash_pad.sh              # control pad
bash dash_off.sh [all|web|desktop|ctrlpad]
```

Manualmente (o desktop precisa rodar de dentro de `apps/`):

```bash
cd apps/be && gunicorn -w 4 -b 0.0.0.0:8000 app:app
python3 apps/fe/fe_server.py 8080
cd apps && python3 dashViewQt.py [tela]     # 0 = monitor, 1 = TV
cd apps && python3 dashCtrlPad.py
```

O control pad envia comandos UDP em texto: `GOTO n`, `NEXT`, `PREV`, `START`, `STOP`.

O frontend encontra o backend no mesmo host, porta 8000; para outro endereço, defina `window.DASH_API_BASE` no `index.html`.

## Saídas

- `data/state/<componente>.pid`: PIDs (`backend`, `frontend`, `desktop`, `ctrlpad`);
- `data/state/dash_sync.ok`: heartbeat do último sucesso do `dash_sync.sh`, lido pelo `dash_check.sh`;
- `data/state/nowcast_hidden.state`: radares ocultos, para os workers do gunicorn logarem cada mudança uma vez só.

Os logs ficam em `logs/` (`<componente>.log`, `dash_sync.log`), em UTC.

## Saúde e alarme

```bash
curl -s http://localhost:8000/health     # sempre HTTP 200; "status": "ok" | "degraded"
bash dash_check.sh                       # heartbeat do dash_sync.sh
```

O `/health` lista os arquivos ausentes (`media.missing`), os com mais de `MEDIA_MAX_AGE_HOURS` (padrão 2 h, `media.stale`), os radares ocultos (`nowcast_hidden`), as linhas de nowcast indisponíveis (`nowcast_unavailable`) e um `config.json` quebrado (`config_error`).

O `dash_check.sh` sai com 0 OK, 2 CRITICAL (heartbeat com mais de `DASH_CHECK_MAX_AGE_MIN`, padrão 10 min) ou 3 UNKNOWN (sem heartbeat).

## Testes

```bash
~/.venv/bin/python3 -m pytest              # backend, desktop (Qt offscreen), scripts e frontend
cd apps/fe && node --test                  # só o frontend
bash -n dash_*.sh dsh_cfg.sh dsh_common.sh
shellcheck -x -S warning dash_*.sh
```

O `pytest` da raiz roda também a suíte do frontend (pulada, com o motivo, sem `node` ou `jsdom`). O ambiente de integração do cls é o repo `cls.test`; o dashboard não tem etapa nele, porque só lê produtos (`.doc/test_env.md`).
