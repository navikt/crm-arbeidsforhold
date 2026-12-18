# Utrulling og tilbakerulling av kontaktmodellen

**Avstemt:** 7. desember 2026. Kontaktmodellens opprinnelige runbook gjelder
[K10 #1235](https://github.com/navikt/crm-arbeidsforhold/issues/1235).
Krav: [spesifikasjonen](../../../.github/specs/aareg-contact-model.md)
og [skjerming](../../adr/0008-skjerming-i-kontaktmodellen.md).
Denne teksten avklarer faseprofiler, ikke utført aktivering.

## Ansvar og mål

| Miljø / handling                                             | Utføring og godkjenning                                                                            |
| ------------------------------------------------------------ | -------------------------------------------------------------------------------------------------- |
| Verifisert eksisterende scratch                              | Utvikler/agent innen rotinstruksens autorisasjon; ingen ny samtalegodkjenning                      |
| Annen ikke-produksjonsorg                                    | Fersk bekreftelse av eksakt mål og handling før hver agentkommando                                 |
| Produksjon / produksjonsbasert Dev Hub                       | Ingen agentaksess; Team Platforce godkjenner menneskelige metadataendringer og verifiserer/sletter |
| Org-/pakkeoppretting, promotering, CI/auth, live integrasjon | Særskilt godkjenning; ikke inkludert i scratch-unntaket                                            |

Verifiser uavhengig forventet org-ID og eksplisitt mål, ikke bare alias.
Bruk godkjent vertsterminal og native approvals. Ikke skriv ID eller credentials i runbook.

## Eksisterende faseprofiler

En tilbakeføring av faseprofilen gjenoppretter ikke i seg selv migrerte data.

Disse profilene finnes i [contact-model-scriptet](../../../scripts/contact-model.cjs).
«Brukerflagg» nedenfor betyr **OrgSelector, Profile, ContextAddress,
EntryPortal, RoleEmployer, RolePartner og RolePrivate**.

| Profil/fase       | ShadowWrite         | Alle sju brukerflagg | LegacyMatchingOff |
| ----------------- | ------------------- | -------------------- | ----------------- |
| `dark` / mørk     | Av                  | Av                   | Av                |
| `shadow` / skygge | Alle                | Av                   | Av                |
| Migrering         | Etter avtalt profil | Etter avtalt profil  | Av                |
| `pilot`           | Alle                | Pilot                | Av                |
| `broad` / bred    | Alle                | Alle                 | Av                |
| `switch` / skifte | Alle                | Alle                 | Alle              |
| Opprydding        | Egen senere sak     | Egen senere sak      | Egen senere sak   |

`npm run contact-model -- phase <profil>` og `flags <verdi>` gjør
konfigurasjonsendringer; de er ikke lesende statuskommandoer.
Scriptet krever uavhengig `AAREG_SCRATCH_ORG_ID` og stopper uten riktig scratch-binding.
Pilotpermission er `AAREG_ContactModelPilot`, via `AAREG_ContactModel_Pilot`.

**Faseprofilene er ikke en trygg selektiv partner-/personpilot.**
De aktiverer alle brukerflagg samtidig. Ikke slå dem på mens partnerkilde
eller personlig dialog mangler. Bruk en godkjent selektiv konfigurasjonsplan
med eksisterende flagg; ikke innfør en ny togglemekanisme.

## Kontroll før faseendring

- Registrer revisjon, miljøets faktiske førverdier og pilotpermissions.
- Kontroller effektiv tilgang og gammel flyt, ikke bare sourceverdier.
- Godkjenn aktuell skive og nødvendige gates; ha navngitt ansvar og stoppkriterier.
- Verifiser flaggenes effekt på UI **og** serverhandling, direkte lenker og ny sidelasting.
- Avklar pakkeoppgraderingens effekt på miljøkonfigurasjonen med faktisk evidens.
  Ikke anta at Setup-verdier bevares eller overskrives uten verifisering.
- Kontroller ventende Builder-endringer før eventuell publisering.

## Kontaktmodellskriver og migrering

Skyggefasen skal verifisere domenekontakt/ACR/deltakelse ved innsending og
at skjermede brukere følger gammel modell.
Migreringens `plan`, `apply`, `verify` og `rollback` brukes bare etter
godkjent migreringsomfang og kontroll av rapport/backup.
Avvik må være 0 før migreringen erklæres verifisert.
Dagens migrerings-`rollback` er ikke verifisert som trygg: resultater fra
delvise DML-operasjoner kontrolleres ikke, så like `rolledBack`- og
`linked`-tall beviser ikke at data er gjenopprettet. Avklar og rett
[det registrerte funnet](https://github.com/navikt/crm-arbeidsforhold/issues/1229#issuecomment-7732687009)
før `apply` eller `rollback` når gjenoppretting er nødvendig.

Portalutvidelsen endrer ikke `LegacyMatchingOff` eller starter ny migrering.
Gammel kontaktmodell bevares for skjermede brukere.
Støtteflowens gamle kontaktmatching er egen oppfølging, ikke automatisk løst av
søknadens recipient/skyggejobb.

## Selektiv portalutvidelse

Følg [L0–L5-planen](../../brukerstotte_utvidelse/implementation-plan.md):

- Arbeidsgiver: serverbundet støtte-/filkjede før aktivering.
- Partner: godkjent representasjonskilde og operasjonsmatrise i tillegg.
- Privatperson: personbundet innsending/adresse/varsling **og** liste,
  detalj, svar og filtilgang før ordinær pilot.

Hver rolle kan aktiveres separat når akkurat dens avhengigheter er ferdige.
En mørk deploy av uferdig personkjede er ikke brukeraktivering.
Alle ni flagg er av i repoet. Scratch-avstemmingen viste derimot alle ni på
uten pilotpermission, også RolePartner, RolePrivate og LegacyMatchingOff.
Denne konfigurasjonen ble ikke endret og er ikke godkjent som selektiv pilot.
Se [verifiseringsrapporten](../../brukerstotte_utvidelse/verifisering.md).

## Tilbakerulling

Slå av avtalt rolleflagging, eventuelt EntryPortal, og verifiser gammel
opplevelse ved ny sidelasting og direkte serverkall.
Ikke bruk en bred faseendring som også endrer urelaterte migreringsbrytere.

Kontaktmodellens skrevne data kan bli liggende ved UI-deaktivering; dette er
ikke bevis for at alle fremtidige personhenvendelser kan håndteres uendret.
Avtal sikker videre dialog, varslingsadresser og intern behandling uten
at persondata flyttes inn i gammel organisasjonsliste.

## Senere opprydding

Egen sak/runbook med alle API-navn, gamle/nye navn, godkjenning, backup,
skript, rollback og evidens. Scratch først, SIT2-verifisering etter fersk
approval, produksjon bare ved Team Platforce.
Ikke fjern gammel kontaktkobling som fortsatt trengs for skjermede brukere.

## Evidens

Tidligere runbook er bevart i [arkivet](arkiv/2026-12-07/utrulling.md).
Den er ikke bevis for at nye roller er ferdige eller aktivert.
Faktiske kontroller i dette arbeidet står i
[verifiseringsrapporten](../../brukerstotte_utvidelse/verifisering.md).
