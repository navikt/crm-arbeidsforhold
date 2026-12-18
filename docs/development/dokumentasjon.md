# Bygg og test dokumentasjonen

Du treng Python 3.11, Git og nettilgang. Opne ein terminal i reporota,
der `mkdocs.yml` ligg.

## macOS og Linux

```shell
python3 -m venv .venv-docs
.venv-docs/bin/python -m pip install --require-hashes --only-binary=:all: -r requirements-docs.txt
.venv-docs/bin/python -m unittest discover -s docs-site/tests
.venv-docs/bin/python docs-site/build_docs.py
.venv-docs/bin/python docs-site/check_site.py site
```

## Windows med PowerShell

Med Python 3.11 og Python Launcher installerte:

```powershell
py -3.11 -m venv .venv-docs
.\.venv-docs\Scripts\python.exe -m pip install --require-hashes --only-binary=:all: -r requirements-docs.txt
.\.venv-docs\Scripts\python.exe -m unittest discover -s docs-site/tests
.\.venv-docs\Scripts\python.exe docs-site/build_docs.py
.\.venv-docs\Scripts\python.exe docs-site/check_site.py site
```

## Resultat og nettlesartest

Bygget ligg i `site/`. Mermaid blir lasta ned under bygging, kontrollert mot
ein fast hash og servert lokalt saman med lisensen. GitHub Pages blir først
oppdatert når deploy frå `main` er godkjend og fullført.

For nettlesartesten av diagram og startguide treng du dessutan
Node-avhengnadene frå `npm ci` og Chromium frå `npx playwright install chromium`.
Etter dokumentasjonsbygget køyrer du:

```shell
node --test docs-site/tests/diagram-zoom.test.cjs
```
