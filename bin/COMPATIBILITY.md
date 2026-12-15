# Plattform og verifisering

Alle støtta plattformer brukar same TypeScript-implementasjon. Forskjellen er
berre korleis startaren blir kalla.

| Plattform            | Startar         | Kva testen dekkjer                      |
| -------------------- | --------------- | --------------------------------------- |
| macOS/Linux          | Bash eller Node | Argumentgrenser, exitkode og CLI-hjelp  |
| Windows PowerShell 7 | PowerShell      | Argumentvidaresending og feilkodar      |
| Windows CMD          | Batch → Node    | Start av same CLI                       |
| Alle                 | `sf-project`    | TypeScript-testar, typekontroll og bygg |

Startarskripta krev Node.js 22 eller nyare og anten ein bygd CLI eller den
lokalt installerte `tsx`-utviklingskøyraren. Den tilrådde oppstarten er å
installere avhengnadene og byggje CLI-en:

```bash
npm --prefix tools/salesforce-project-cli install
npm --prefix tools/salesforce-project-cli run build:core
```

## Lokal validering

```bash
node --test bin/tests/create-scratch-org-launcher.test.js
bash bin/tests/create-scratch-org.test.sh
pwsh -NoProfile -File bin/tests/create-scratch-org.Tests.ps1
npm --prefix tools/salesforce-project-cli run test:core
npm --prefix tools/salesforce-project-cli exec -- tsc -p tools/salesforce-project-cli/tsconfig.json --noEmit
```

Desse testane brukar ikkje Salesforce-org. Dei viser at startarane køyrer
TypeScript-CLI-en og at lokale kontraktar held. Dei beviser ikkje autentisering,
pakkeinstallasjon, deploy eller plattformtilgang i ein ekte org.

## Tryggleik ved operasjonar

- Hjelp og konfigurasjonsvising er lokale operasjonar.
- `dependencies refresh` hentar referansekjelder frå valt org, men endrar ikkje
  org-livssyklus eller installerer pakkar.
- Oppsett, pakkeinstallasjon, deploy og coverage kan lese eller endre Salesforce.
- `--dry-run` kan lese Salesforce; han er ikkje synonymt med offline.
- Test aldri mot produksjon. Bruk godkjent scratch-org etter repo-reglane.
