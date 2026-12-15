# P360 i scratch-org: scenario og opprydding

> Scenarioa og statusen nedanfor gjeld ei eldre `P360Test`-grein. Kontroller
> dei mot aktuell kjelde før bruk. Sjå [P360-oversikta](README.md).

Før du prøver scenarioa, følg [teststega](scratch-test-steg.md).

## 10. Scenario du kan prøve

Liksom-P360 har fire scenario i `P360ScratchSetting__c.Scenario__c`:

| Scenario           | Kva liksom-P360 gjer                            | Forventa jobbstatus etter kjelda                                                 |
| ------------------ | ----------------------------------------------- | -------------------------------------------------------------------------------- |
| `Success`          | Godtek og svarar med saks- eller dokumentnummer | `Succeeded`                                                                      |
| `RetryableFailure` | Feilar før han godtek                           | `Failed` med ny forsøkstid, `Manual Review` etter siste forsøk                   |
| `PermanentFailure` | Avviser (`Rejected`, `Successful = false`)      | `Manual Review`                                                                  |
| `UnknownOutcome`   | Godtek, men «mistar» svaret                     | `Manual Review`. Ny create med same identitet blir nekta til nokon har slått opp |

Liksom-P360 i alle fire scenario er dekt av `P360_ScratchRpcClientTest` i kjelda. Historiske testresultat frå `P360Test` verifiserer ikkje den utskilde versjonen på `main`. Jobbstatusen i høgre kolonne kjem frå `classifyFailure` i `P360_ArchiveJobWorker` og er ikkje køyrd ende-til-ende i scratch for andre scenario enn `Success`.

`smoke` og `e2e` krev `Success`. Set scenariet tilbake til `Success` etter manuelle forsøk.

> Ope: Workeren slår ikkje opp med `GetCases` eller `GetDocuments` etter
> `UnknownOutcome`. Liksom-P360 støttar oppslaga, og saksvisinga har separat
> oppslagskode, men det er ikkje automatisk recovery i workeren.

## 11. Opprydding

- Syntetiske postar, søknader, jobbar og kvitteringar kan bli liggjande i
  scratch. Identifiser dei eksakte testdataa og kontroller avhengnader før
  eventuell sletting; testdata skal ikkje innehalde persondata.
- Ikkje slett `P360ScratchSetting__c` om du ikkje vil at `verify` skal lage han på nytt med standardverdiar.
- Skriptet slettar sine eigne mellombelse filer sjølv.
- Når scratch-orga blir oppretta på nytt, forsvinn alt dette. Køyr då 7.1 og 7.2 på nytt.

## 12. Kva som er ferdig, og kva som manglar

| Område                                                       | Status                                                              |
| ------------------------------------------------------------ | ------------------------------------------------------------------- |
| Innsending ber om arkivjobb                                  | `P360Test`-kjelde; avgrensa historisk scratch-test                  |
| Worker byggjer tekstsamandrag og lenkja filer                | `P360Test`-kjelde; avgrensa historisk scratch-test                  |
| Liksom-P360 som tek imot og lagrar kvitteringar              | Kjelde; avgrensa historisk scratch-test                             |
| Konfigurerbare kodeverdiar og mottakar                       | Kjelde                                                              |
| Tilbakeskriving av saks- og dokumentnummer                   | Saksnummer blir lagra; dokumentnummer står att                      |
| Automatisk oppslag i worker etter tapt svar                  | Ope, ikkje laga i workeren                                          |
| Eigen identitet og heilt nytt dokumentsett ved ny innsending | Delvis jobbnøkkel; frose sett og komplett flyt står att             |
| Lagra vedleggsutval i utkastet                               | Ope, ikkje laga. I dag blir alle vedlegg sende                      |
| Innsending som community-brukar                              | Eit avgrensa historisk scratch-probe; breiare verifikasjon står att |
| HTTP-transport mot P360                                      | Klient finst i kjelda; aktivering og ekstern verifikasjon står att  |
| Felttilgang til saks- og dokumentnummer                      | Ope, sjå 6.4                                                        |

**Dagens kjelde:** Ved innsending kan `AAREG_SubmissionSnapshotService`
lagre brevet og versjonane av vedlegga som var aktuelle då. Ordinære
arkivjobbar for søknaden bruker dette snapshotet. Migreringsjobbar for
søknaden byggjer i staden dokumentet på nytt og tek med siste versjon av alle
tilknytte filer, også lagra brevkopiar. Dette er kjeldestatus, ikkje bevis for
at flyten er aktivert eller testa i eit org.

Sjå [#1015](https://github.com/navikt/crm-arbeidsforhold/issues/1015) og [#1018](https://github.com/navikt/crm-arbeidsforhold/issues/1018) for issue-status.

## 13. Les vidare

- [scratch-kontrakttest-og-interne-val.md](scratch-kontrakttest-og-interne-val.md): kva SIF-dokumentet seier, interne val og registrert evidens.
- [sif-api-kontrakter.md](sif-api-kontrakter.md): SIF-kontraktane.
- [kodegjennomgang.md](kodegjennomgang.md): gjennomgang av koden frå trigger til worker.
- [user-testing-guide.md](user-testing-guide.md): den eldre mock-testen.
