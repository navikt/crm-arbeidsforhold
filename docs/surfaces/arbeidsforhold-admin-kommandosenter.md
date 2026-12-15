# Arbeidsforhold Admin som kommandosenter: plan

Status: forslag til godkjenning (3.12.2026). Bygg vidare på [Admin-app: plan](aareg-admin-app.md) og den godkjende spesifikasjonen [aareg-admin-app](../../.github/specs/aareg-admin-app.md).

Dette er eit planutkast frå 3. desember, ikkje ein statusrapport for dagens
implementasjon. Den seinare [ADR-0011](../adr/0011-redigerbar-konfigurasjon-med-overstyringspostar.md)
foreslår overstyringspostar i staden for Metadata API frå Apex; ADR-en er
framleis merkt som foreslått. Kontroller gjeldande spesifikasjonar og kode
før planen blir brukt.

## 1. Kva er problemet?

Arbeidsforhold Admin viser i dag drift, saksreise, integrasjonsmonitor, konfigurasjon, løyve og opprydding. Appen er berre lesbar, og den manglar fleire ting:

- P360-arbeidet (brytarar, migrering, arkivjobbar, kodeverk, brevmalar og dokument) har ingen samla flate. Konfigurasjon skjer i Setup eller med skript.
- Ingen kan rette noko frå appen. Å prøve ein P360-jobb på nytt, frigje eit vedtak eller endre ein brevtekst krev utviklar eller Setup.
- Saksreisa tek utgangspunkt i søknaden. Ho viser ikkje utkastet, seinare søknader på same tilgangsførespurnad, avtalen sitt livsløp eller revisjonar.
- Tilgang er løyvesett for løyvesett. Det finst ingen løyvesettgrupper (PSG) per rolle, og fire eksisterande løyvesett brukar `View All`.
- Saka i P360, dokumenta under saka og filene under dokumenta er ikkje synlege i Salesforce.
- Access Request er ikkje fane i appen «Aa-registeret – Søknad», og postsida viser lite om søknad, vedtak og avtale.

## 2. Mål

1. Arbeidsforhold Admin er éin stad for alt som gjeld Aa-registeret i Salesforce: drift, P360, brev, innstillingar, tilgang og historikk.
2. Det som kan endrast trygt, kan endrast frå appen av den som har rett løyve. Alle endringar blir sporte.
3. Fem løyvesettgrupper gir tilgang per rolle. Ingen av dei inneheld `View All` eller `Modify All`.
4. Access Request gir full oversikt frå søknadsutkast til avslutta avtale, inkludert saka i P360.
5. Revisjon av avtale er sporbar, har eit strukturert resultat og blir arkivert i P360.

## 3. Avgjerder (3.12.2026)

| Tema                                | Avgjerd                                                                                                                                                                                                                                  |
| ----------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Redigering av brev og innstillingar | Skriv direkte til Custom Metadata via Metadata API frå Apex. Ein spike verifiserer krav til org-innstilling og løyve først. Viser spiken at det krev for breie rettar, går vi over til redigerbare overstyringspostar i eit eige objekt. |
| Brevtekst                           | Superbrukar kan foreslå endring. Ein annan person må godkjenne før endringa blir deploya (firaugeprinsipp).                                                                                                                              |
| Eksisterande `View All`             | Nye PSG-ar blir bygde berre av nye, dedikerte løyvesett. Utfasing av `View All` i Support, Saksbehandling, NADA og ContactModel_Admin er ei eiga sak.                                                                                    |
| Synlegheit på postar                | Public groups og sharing rules ([ADR-0010](../adr/0010-synlegheit-i-admin-med-public-groups-og-sharing-rules.md)). Rollehierarkiet blir ikkje brukt.                                                                                     |
| Team Platforce                      | Eiga PSG med same innhald som full admin, for sporing.                                                                                                                                                                                   |
| P360-visning                        | Live oppslag (`GetCases`, `GetDocuments`) når brukaren opnar eller trykkjer «Oppdater». Lagra P360-ID-ar og jobbstatus blir viste når P360 ikkje svarar.                                                                                 |
| P360-filer                          | Metadata og nedlasting eller vising for dei som har løyve.                                                                                                                                                                               |
| Nav intern brukarstøtte             | Ser det same som superbrukar, inkludert filnedlasting, men utan handlingar. Kan sjå kven som har Aa-registeret-tilgang og kva tilgang dei har. Kan tildele og fjerne tilgang til søknadsappen og brukarstøtteappen for vanlege brukarar. |
| Revisjon av avtale                  | Behald flyten. Legg til historikksporing, strukturert resultat, vising i full oversikt og arkivering av revisjonsnotat i P360.                                                                                                           |

## 4. Tilgangsmodell

Kvar PSG er sett saman av små løyvesett med eitt ansvar kvar. Handlingar blir styrte med custom permissions som Apex sjekkar før kvar skriving.

| Evne                                                            | Brukarstøtte | Superbrukar | Admin | Full admin | Platforce |
| --------------------------------------------------------------- | :----------: | :---------: | :---: | :--------: | :-------: |
| Sjå alle admin-sider, full oversikt og P360-sak                 |      ✓       |      ✓      |   ✓   |     ✓      |     ✓     |
| Laste ned P360-filer                                            |      ✓       |      ✓      |   ✓   |     ✓      |     ✓     |
| Sjå integrasjonslogg utan payload                               |      ✓       |      ✓      |   ✓   |     ✓      |     ✓     |
| Sjå brukarar med Aa-registeret-tilgang                          |      ✓       |      ✓      |   ✓   |     ✓      |     ✓     |
| Tildele og fjerne tilgang til søknadsappen og brukarstøtteappen |      ✓       |      ✓      |   ✓   |     ✓      |     ✓     |
| Prøve P360-jobb på nytt eller hoppe over                        |              |      ✓      |   ✓   |     ✓      |     ✓     |
| Frigje vedtak til P360                                          |              |      ✓      |   ✓   |     ✓      |     ✓     |
| Byte saksbehandlar                                              |              |      ✓      |   ✓   |     ✓      |     ✓     |
| Starte og avslutte revisjon av avtale                           |              |      ✓      |   ✓   |     ✓      |     ✓     |
| Foreslå og godkjenne endring av brevtekst                       |              |      ✓      |   ✓   |     ✓      |     ✓     |
| Endre innstillingar og brytarar                                 |              |             |   ✓   |     ✓      |     ✓     |
| Tildele Brukarstøtte, Superbrukar og Admin                      |              |             |       |     ✓      |     ✓     |
| Migrering, diagnostikk og Metadata API-oppsett                  |              |             |       |     ✓      |     ✓     |

Full admin og Platforce blir berre tildelte i Setup. Appen kan aldri tildele dei.

**Synlegheit utan `View All`.** Application, Agreement og Inquiry har `Private` OWD, og repoet har ingen sharing rules. Utan `View All` ser ein admin-brukar berre det sharing gir. Avgjerda står i [ADR-0010](../adr/0010-synlegheit-i-admin-med-public-groups-og-sharing-rules.md):

- To public groups gir synlegheit:
    - `AAREG_Admin_Read` gir lesetilgang for alle fem PSG-ane.
    - `AAREG_Admin_Edit` gir skrivetilgang for Superbrukar og oppover.
- Kriteriebaserte sharing rules deler Application, Agreement og Inquiry til gruppene.
- Rollehierarkiet blir ikkje brukt.
- Gruppemedlemskapet følgjer PSG-tildelinga gjennom AK2-tenesta.
- Ein avstemmingskontroll i appen viser avvik.

Detaljane står i [aareg-admin-access-model](../../.github/specs/aareg-admin-access-model.md).

## 5. Modular

| ID   | Modul                                                           | Spesifikasjon                                                                                   |
| ---- | --------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| AK0  | Spike: Metadata API frå Apex                                    | [aareg-admin-editable-configuration](../../.github/specs/aareg-admin-editable-configuration.md) |
| AK1  | Tilgangsmodell: løyvesett og fem PSG-ar                         | [aareg-admin-access-model](../../.github/specs/aareg-admin-access-model.md)                     |
| AK2  | Tilgangsstyring frå appen                                       | [aareg-admin-access-model](../../.github/specs/aareg-admin-access-model.md)                     |
| AK3  | Utfasing av `View All` i eksisterande løyvesett                 | [aareg-admin-access-model](../../.github/specs/aareg-admin-access-model.md)                     |
| AK4  | P360-senter: brytarar, migrering, jobbar og kodeverk            | [aareg-admin-editable-configuration](../../.github/specs/aareg-admin-editable-configuration.md) |
| AK5  | Brevmalar og dokument med førehandsvising og firaugegodkjenning | [aareg-admin-editable-configuration](../../.github/specs/aareg-admin-editable-configuration.md) |
| AK6  | Redigerbare innstillingar med endringslogg                      | [aareg-admin-editable-configuration](../../.github/specs/aareg-admin-editable-configuration.md) |
| AK7  | Operative handlingar med revisjonsspor                          | [aareg-admin-editable-configuration](../../.github/specs/aareg-admin-editable-configuration.md) |
| AK8  | Full livsløpshistorikk på Access Request                        | [aareg-access-request-overview](../../.github/specs/aareg-access-request-overview.md)           |
| AK9  | P360-saksvising: sak, dokument og filer                         | [aareg-p360-case-view](../../.github/specs/aareg-p360-case-view.md)                             |
| AK10 | Access Request-fane og betre postside                           | [aareg-access-request-overview](../../.github/specs/aareg-access-request-overview.md)           |
| AK11 | Revisjon av avtale                                              | [aareg-agreement-revision](../../.github/specs/aareg-agreement-revision.md)                     |

## 6. Rekkjefølgje

P360-senteret ligg under **Konfigurasjon** og er av som standard (`AAREG_Admin_P360_Center`). Når senteret er på,
viser det brytarar, migreringsframdrift, feilkodar for stoppa kjeder, arkivjobbar og kodeverk. Jobblista viser dei
100 nyaste jobbane for vald status. Ved meir enn 2 000 uferdige migreringsjobbar markerer sida at oversikta over
kjedehovud er avgrensa.

Full admin og Team Platforce kan teste den faktiske tilkoplinga med `AAREG_P360_Ping` og eksisterande tilgang til
External Credential-prinsipalen. Testen brukar ikkje arkivtransportens mock-modus. Loggen inneheld berre resultat
og eventuell HTTP-status; korkje credentials, svarinnhald eller fritekstfeil blir viste.

Berre Full admin kan leggje migreringa i kø frå senteret. Handlinga krev `AAREG_Migration_Run`, ei aktiv tildeling
av Full admin-gruppa og stadfesting av den faste migreringsgrensa. Ho brukar den eksisterande køyringa på tvers
av deling utan å gi direkte opprettingsrett til arkivjobbar. Sjå [migreringsprosedyren](../integrations/p360/migrering.md).
Retry, skip og frigjeving må koplast til dei endelege, auditerte handlingane frå AK7.

```mermaid
flowchart LR
    AK1[AK1 Tilgangsmodell] --> AK2[AK2 Tilgangsstyring]
    AK1 --> AK7[AK7 Handlingar]
    AK0[AK0 Spike Metadata API] --> AK5[AK5 Brevmalar]
    AK0 --> AK6[AK6 Innstillingar]
    AK1 --> AK4[AK4 P360-senter]
    AK7 --> AK4
    AK8[AK8 Livsløp] --> AK10[AK10 Access Request-side]
    AK9[AK9 P360-sak] --> AK10
    AK11[AK11 Revisjon] --> AK8
    AK1 --> AK3[AK3 Fase ut View All]
```

AK8, AK9 og AK11 kan byggjast parallelt med AK0 og AK1.

AK7 er levert bak brytaren `AAREG_Admin_Operative_Actions`, som er av som standard: prøv P360-jobb på nytt, frigje vedtak, byte saksbehandlar og avslutt avtalerevisjon. Status og oppfølging står i [aareg-admin-editable-configuration](../../.github/specs/aareg-admin-editable-configuration.md#ak7-delivery-status).

## 7. Forslag: det ultimate senteret

Desse forslaga er ikkje vedtekne. Dei er samla i ei eiga sak for prioritering.

1. **Globalt søk.** Søk på org.nr., søknadsnummer, namnet på tilgangsførespurnaden, P360-saksnummer eller korrelasjons-ID. Eitt treff opnar full oversikt.
2. **Helsepanel med terskelvarsel.** Saker over svarfrist, P360-jobbar i Manual Review, Altinn-feil, credentials som går ut og migreringsframdrift. Kvart varsel lenkjer til ein runbook.
3. **Runbook i konteksten.** Kvar feilkode i monitoren har ein «Kva gjer eg?»-tekst frå Custom Metadata.
4. **Endringslogg med diff og tilbakerulling** for all konfigurasjon som blir endra frå appen.
5. **Brevførehandsvising med testdata** for alle kombinasjonar av brevslag, variant og kanal, før og etter ei endring.
6. **Masseoperasjonar med prøvekøyring**, til dømes å prøve alle feila P360-jobbar av éin type på nytt etter ein P360-feil.
7. **Periodisk tilgangsattestering.** Kvart kvartal stadfestar leiar at kvar brukar framleis skal ha tilgangen.
8. **Statistikk.** Handsamingstid, volum per månad, del avslag og tid frå vedtak til arkivert.
9. **Datakvalitet.** Tilgangsførespurnader utan konto, avtalar utan søknad, doble kontaktar og saker utan saksbehandlar.
10. **Planlagd aktivering av brytarar**, til dømes P360-arkivering på ein bestemt dato etter migrering.
11. **Kva er installert.** Pakkeversjon, siste deploy og kva for brytarar som er på, per miljø.
12. **Innsyn og sletting.** Oversikt over kva som skal slettast etter oppbevaringstida, og kva som er sletta.
13. **Kontrollert tilkoplingstest.** «Test P360-tilkopling» (Ping) for full admin, med resultat i loggen.

## 8. Risiko

| Risiko                                                       | Tiltak                                                                                                                                                                                                                                          |
| ------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Metadata API frå Apex krev org-innstilling eller breie løyve | Spike AK0 før AK5 og AK6. Reserveløysing med overstyringspostar. Produksjon krev godkjenning frå Team Platforce.                                                                                                                                |
| Tilgangsstyring frå appen kan gi for mykje tilgang           | Fast tillatsliste over PSG-ar som kan tildelast. Sjølvtildeling er ikkje tillate. Alt blir logga. Security review før PR.                                                                                                                       |
| Live P360-oppslag gir mange kall                             | Kall berre ved opning eller «Oppdater», med tidsgrense og feilvising. Ingen kall i lister.                                                                                                                                                      |
| Filnedlasting frå P360 viser persondata                      | Krev custom permission. Kvar nedlasting blir logga utan innhald. Ingen mellomlagring i Salesforce.                                                                                                                                              |
| Synlegheit utan `View All`                                   | Public groups og sharing rules ([ADR-0010](../adr/0010-synlegheit-i-admin-med-public-groups-og-sharing-rules.md)). Avstemmingskontroll fangar opp manuell PSG-tildeling utan gruppe. Rekalkulering ved deploy blir planlagd med Team Platforce. |

## 9. GitHub-issues

| Modul   | Issue                                                                                                     |
| ------- | --------------------------------------------------------------------------------------------------------- |
| Epic    | [#1359](https://github.com/navikt/crm-arbeidsforhold/issues/1359) Arbeidsforhold Admin som kommandosenter |
| AK0     | [#1346](https://github.com/navikt/crm-arbeidsforhold/issues/1346) Spike: Metadata API frå Apex            |
| AK1     | [#1347](https://github.com/navikt/crm-arbeidsforhold/issues/1347) Tilgangsmodell og PSG-ar                |
| AK2     | [#1348](https://github.com/navikt/crm-arbeidsforhold/issues/1348) Tilgangsstyring frå appen               |
| AK3     | [#1349](https://github.com/navikt/crm-arbeidsforhold/issues/1349) Fase ut View All                        |
| AK4     | [#1350](https://github.com/navikt/crm-arbeidsforhold/issues/1350) P360-senter                             |
| AK5     | [#1351](https://github.com/navikt/crm-arbeidsforhold/issues/1351) Brevmalar og dokument                   |
| AK6     | [#1352](https://github.com/navikt/crm-arbeidsforhold/issues/1352) Innstillingar                           |
| AK7     | [#1353](https://github.com/navikt/crm-arbeidsforhold/issues/1353) Operative handlingar                    |
| AK8     | [#1354](https://github.com/navikt/crm-arbeidsforhold/issues/1354) Livsløpshistorikk                       |
| AK9     | [#1355](https://github.com/navikt/crm-arbeidsforhold/issues/1355) P360-saksvising                         |
| AK10    | [#1356](https://github.com/navikt/crm-arbeidsforhold/issues/1356) Access Request-fane og postside         |
| AK11    | [#1357](https://github.com/navikt/crm-arbeidsforhold/issues/1357) Revisjon av avtale                      |
| Forslag | [#1358](https://github.com/navikt/crm-arbeidsforhold/issues/1358) Det ultimate senteret                   |

### AK10: Tilgangsførespurnad i søknadsappen

Access Request ligg rett etter Søknad i «Aa-registeret – Søknad» for brukarar med
`AAREG_Arbeidsforhold_Saksbehandling`. Postsida er delt med støtteappen, men rekkjefølgja i støtteappen er uendra.
Relatert er standardfana og beheld dei eksisterande listene, filene og oppgåvene.

`AAREG_Admin_Access_Request_Overview` er avslått i kjeldekoden. Når flagget blir slått på, viser Oversikt
samandrag for dei nyaste lesbare postane til saksbehandlarar. Skjerminga byggjer på deling, objekt- og felttilgang.
P360 krev i tillegg den eksisterande P360-tilgangen. Frigitt for arkivering er ikkje det same som ferdig arkivert.
Historikk er framleis styrt av AK8-flagget `AAREG_Admin_Access_Request_Journey` og AK8-tilgangane.
Å slå av AK10-flagget stengjer samandragsdata og P360 frå denne sida utan å stengje Relatert eller Historikk.
