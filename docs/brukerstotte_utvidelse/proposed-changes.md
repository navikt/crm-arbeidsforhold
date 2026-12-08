# Teknisk løsningsspesifikasjon for gjenstående portalutvidelse

**Oppdatert:** 8. desember 2026. **Status:** Anbefalt, ikke godkjenning til implementering.
Kilder: [situasjonsanalyse](current-implementation.md), [gap-analyse](gap-analysis.md)
og [godkjent kontaktmodellretning](../architecture/kontaktmodell/README.md).

## 1. Minste løsning og alternativ

**Anbefalt:** Gjenbruk portal, rollesider, rollemetadata, tilgangstjeneste, profil,
støtteskjema og trådliste. Utvid bare den operative grensen som faktisk trenger
organisasjons- eller personscope. Bruk dagens eksplisitte konteksttypevalg i
`AAREG_RoleAccessService`.

**Alternativ:** Egen partner-/personportal med kopiert dialog- og tilgangslogikk.
Forkastes fordi rollevariasjon ikke i seg selv krever en ny app. Det gir flere
offentlige kontrakter, doble feilflyter og risiko for ulik autorisasjon.

Ingen ny factory, policyklasse eller generell kontekstramme er nødvendig hvis
partnerens godkjente kilde er dagens Altinn-kilde. Hvis en annen kilde blir besluttet,
avgrenses den til partneroppslaget; eksisterende Altinn-factory og pakkekontrakter
bevares. Dette er en implementeringsgate, ikke en ferdig valgt adapter.

## 2. Kontrakter som skal bevares

### Portalavgjørelse: eksisterende kontrakt

`AAREG_RoleAccessService.decide(roleKey, contextKey)` og
`AAREG_EntryPortalController.decide(roleKey, organizationNumber)` returnerer:

```text
outcome: GRANTED | DENIED | TECHNICAL_ERROR
reason: fast kode ved avvisning
roleKey: Employer | Partner | Private
contextType: Organization | Person
organizationNumber: validert organisasjonsnummer for organisasjonsrolle
capabilities: serverbestemt liste
```

Bevar `outcome` som feltnavn; ikke innfør det gamle skissefeltet `status`.
`require(roleKey, contextKey, capability)` returnerer godkjent beslutning eller
kaster `AccessDeniedException`. Ved teknisk feil inneholder unntaket
`TECHNICAL_ERROR`; controller må bevare dette skillet, ikke oversette alt til «ingen tilgang».

`getPortal` og portalens `decide` er ikke samme ansvar. Portalens `decide` har
sideeffekter på siste organisasjon og avtaledeling. Rene lesekall bør bruke
tilgangstjenesten, ikke skrive sist brukt organisasjon på nytt.

### Operativ støtte- og meldingsgrense: anbefalt kontrakt

| Operasjon                | Input som kan komme fra klient                                  | Serverens autoritative kontroll                                    | Resultat og sideeffekt                               |
| ------------------------ | --------------------------------------------------------------- | ------------------------------------------------------------------ | ---------------------------------------------------- |
| Start støtteutkast       | Ønsket rolle, organisasjon ved organisasjonsrolle               | Innlogget bruker, aktiv rolle, `SUPPORT`, godkjent kontekst        | Serverbundet utkast og opplastingsbinding            |
| Endre/ferdigstill utkast | Utkast-ID og tillatte skjemafelt                                | Uploader, utkaststatus, lagret kontekst, ny rettighetskontroll     | Ingen endring av eier/kontekst fra klientmetadata    |
| List tråder              | Ønsket rolle og konteksthint                                    | `MESSAGES`, godkjent person-/organisasjonsfilter, CRUD/FLS/sharing | Bare tillatte tråder; tom liste er ikke teknisk feil |
| Åpne/svar i tråd         | Tråd-ID og tillatt meldingsinnhold                              | Scope til lagret trådkontekst, svarrett og trådstatus              | Ingen data eller skriving utenfor scope              |
| Last opp/ned fil         | Fil- eller foreldre-ID, eventuelt eksisterende opplastingstoken | Filens binding til tillatt utkast/tråd og innlogget bruker         | Ingen filtilgang bare fordi en ID er kjent           |

Konkrete nye endpointnavn avtales i den enkelte leveransen. Eksisterende offentlige
signaturer bevares for gammel flyt til alle klientkall er kartlagt.

Personkontekst utledes på serveren. Klienten skal ikke sende Contact-ID, bruker-ID,
fødselsnummer eller e-post som identitetsbevis. Portalrollen kan være et
konteksthint, men hver operasjon kontrollerer faktisk capability og record-scope.

## 3. Organisasjonsroller

1. Gjenbruk `getOrganizations(roleKey)` og eksisterende søkbare velger.
2. Godkjenn partnerens kilde og rettigheter før dagens kopierte metadata tas i bruk.
3. Koble støtteklient til eksisterende `AAREG_MessageUploadService.beginDraft`
   gjennom en avgrenset, autorisert controllergrense. Ikke lag en ny
   opplastingsbatchtjeneste.
4. Bevar org-binding gjennom oppdatering, ferdigstilling og filhandlinger.
5. Revalider representasjon og rettighet ved hver operasjon, også ved direkte
   lenke til en tjenesteside.
6. Bevar søknad, avtale, snapshots, P360-arkivering og brevkopier. Rettigheter
   som bare gjelder meldinger må ikke implisitt åpne søknad eller avtaleendring.

`LastUsedOrganization__c` brukes fortsatt som kompatibilitetsfelt i dagens
undersider. Nye utkast/tråder trenger en bundet kontekst som ikke kan flyttes
ved at dette feltet endres. Eksisterende uploadservice avviser nå hvis brukerfeltet
er endret. Oppdragsgiver besluttet 8. desember 2026 at en allerede startet
innsending kan fullføres i sin opprinnelige organisasjonskontekst etter bytte
dersom serverens rettighets- og scopekontroller fortsatt godkjenner den.
Innsendingen flyttes aldri til ny organisasjon. Oppretteren kan også fortsette
å lese/redigere et nytt, serverbundet utkast i opprinnelig kontekst dersom
serverkontrollene fortsatt godkjenner det; utkastet blir ikke synlig i ny
kontekst. Disse brukerbeslutningene er ikke i seg selv en implementasjonsmekanisme:
den bundne opprinnelige konteksten må bevares og revalideres på serveren.
Eldre ubundne utkast kan bare brukes videre hvis serveren kan verifisere
oppretter, opprinnelig virksomhet, status og filscope; ellers må brukeren
starte et nytt utkast. Ingen automatisk massebinding eller migrering.
Kartlegging av hvilke eldre utkast som oppfyller vilkårene og den konkrete
overgangsmekanismen er fortsatt åpen.

### Søknadsrelatert støtte i L1

L1 omfatter også skjemaets «Søknad under behandling»-gren. Bevar koblingen
mellom tråd og valgt søknad, og bruk samme serverbundne opprinnelige
organisasjonskontekst. Serveren må verifisere at søknaden tilhører denne
virksomheten og at brukeren har eksisterende tilgang til den; `SUPPORT`
skal ikke i seg selv utvide søknadstilgang.

Gjeldende LWC går i denne grenen via `createThreadForApplication`, ikke
ferdigstilling av det opprettede Inquiry-utkastet, og sender ikke
`uploadedFiles`. Oppdragsgiver har besluttet at vedlegg skal knyttes til
Thread-posten. Serveren må først verifisere at filene tilhører dette
utkastet/opplasteren, og at de blir del av den innsendte tråden; filer skal
ikke bli liggende på et ubrukt utkast eller kobles direkte fra en klientlevert
ID uten scopekontroll. Pakkeeier-/integrasjonstest må bekrefte viewer- og
tilgangsstøtte for Thread-filer før implementering. Dette er en besluttet
målkontrakt med en fortsatt åpen verifiseringsgate.

## 4. Privatperson

Privatrollen skal ikke få `SUPPORT` eller `MESSAGES` i metadata før den tilhørende
serverflyten er klar. En ny metadatarecord med tom Altinn-ressurs gir personrollen
capability gjennom dagens service; metadata er derfor sikkerhetsrelevant.

Anbefalt modellbruk:

- Domenekontakten er personbindingen i ny flyt; privat kontaktpunkt er adressen.
- Inquiry og tilhørende tråd trenger serverlagret kontekst og personbinding.
  Om eksisterende felt er tilstrekkelige, avgjøres etter verifisering av
  avhengighetsviewer og eierskapsmatrise. Eventuelle nye felt er additive,
  Aa-registeret-eide metadata, ikke endring av Person Account.
- `AAREG_createSupportContact` får en avgrenset ny gren som ikke gjør
  e-postmatching for personbinding. Gammel og skjermet flyt bevares.
- Kontokobling/eierskap i de to trådflowene må ikke utlede en privat virksomhet
  fra sist brukt organisasjon.
- Privat skjema skal ikke hente organisasjonens søknader som koblingsvalg.
- Privat trådfilter bruker godkjent egen-scope; arbeidsgivers og partnerens
  organisasjonstråder blir ikke automatisk private tråder.
- Varsling og svar testes gjennom hele kjeden, inkludert e-postkøens mottaker.

Ikke velg «alle tråder på personkontoen» eller «alle tråder opprettet av brukeren»
som endelig filter uten godkjent eierskapsbeslutning. Begge kan omfatte feil
kontekster. Kravet er eksplisitt godkjent scope per operasjon.

## 5. Navigasjon og feil

Eksisterende rolle-ruter er `arbeidsgiver`, `samarbeidspartner` og `privatperson`.
Forsiden har støtte for `type=employer|agent|private-person` og `org`.
Gjenbruk faste interne sidenavn og statiske returmeldinger. Ingen frie retur-URL-er.

| Situasjon                                 | Eksisterende atferd / krav til videre arbeid                        |
| ----------------------------------------- | ------------------------------------------------------------------- |
| Gyldig rolle og organisasjon              | Ny serveravgjørelse før tjenester vises                             |
| Organisasjon mangler/er ugyldig           | Velger uten automatisk førstevalg                                   |
| Valgt organisasjon uten tilgang           | Bli i velger med fast melding                                       |
| Direkte rollelenke uten tilgang           | Til forsiden med `no-access`                                        |
| Deaktivert/ukjent rolle                   | Til forsiden; portal viser bare kjente meldingskoder                |
| Teknisk rettighetsfeil                    | Egen feilvisning med nytt forsøk, ingen capabilities                |
| Portalflagg av eller portaloppslag feiler | Gammel forside; ikke nye tjenester                                  |
| Direkte tjeneste- eller record-lenke      | Operativ kontroll må fungere uten tidligere portalbesøk             |
| Ikke innlogget                            | Login/retur bestemmes av nettstedet og må verifiseres i org         |
| Kontekstbytte eller sene asynkrone svar   | Fjern tidligere visningsdata; ikke la gamle svar flytte ny kontekst |

Nye tjenester må skille tomt resultat fra manglende tilgang og teknisk feil.
Logg gjennom repositoryets etablerte logger uten personidentitet, e-post, filinnhold
eller frie payloads. Dagens portal/gate har flere brede fail-closed-fallbacks;
bedre observerbarhet er en konkret oppfølging, ikke grunn til å åpne tilgang ved feil.

## 6. Feature toggles og reversibilitet

Gjenbruk `Feature_Flag__mdt`, `FeatureToggleBase` og `AAREG_ContactModelGate`.
Ingen ny mekanisme anbefales.

| Eksisterende flagg                     | Ansvar og avhengighet                                                                           |
| -------------------------------------- | ----------------------------------------------------------------------------------------------- |
| `AAREG_ContactModel_EntryPortal`       | Hovedinngang; nødvendig for nye roller. Av gir gammel forside                                   |
| `AAREG_ContactModel_RoleEmployer`      | Arbeidsgiverrolle; serveren sjekker rollen også ved operative kall                              |
| `AAREG_ContactModel_RolePartner`       | Partnerrolle; hold av til kilde og komplett tillatt funksjon er godkjent                        |
| `AAREG_ContactModel_RolePrivate`       | Privatrolleskall; personlig støtte/meldinger aktiveres først når hele nødvendige kjeden er klar |
| `AAREG_ContactModel_Profile`           | Person-/organisasjonsadresse i profil; egen servergate                                          |
| `AAREG_ContactModel_OrgSelector`       | Eksisterende profil-/søknadsvelger. Portalens egen org-liste har separat rollekontroll          |
| `AAREG_ContactModel_ShadowWrite`       | Søknadens tilleggsskriving; ikke et meldings- eller tilgangsflagg                               |
| `AAREG_ContactModel_ContextAddress`    | Eksisterende kontekstadressebruk; støttevarsling må kobles konkret, ikke antas dekket           |
| `AAREG_ContactModel_LegacyMatchingOff` | Kontaktmodellovergang; endres ikke som del av portalutvidelsen                                  |

**Konfigurasjon:** Metadatarecordens `Is_Enabled__c` og
`Required_Custom_Permission__c`. Pilot bruker `AAREG_ContactModelPilot`.
Alle ni er av i repoet; faktisk org-verdi er en separat kontroll.

**Av/mangler/feil:** Ingen ny rolle-/tjenestetilgang. Gammel arbeidsgiverflyt kan
fortsette under sine eksisterende kontroller. Gammel org-flyt er ikke en
privatpersonfallback. Rollen kan slås av uavhengig av hovedinngangen.

**Cache:** Portalmetodene er ikke `cacheable=true`; `aaregPortalFlag` deler bare
pågående forespørsel for samme side og fjerner den etter fullføring. Trådlisten er
cacheable. Ny autorisasjon må ikke stole på gammel wiredata. Definer refresh ved
rolle-/orgbytte, retry og flaggendring.

**Drift:** Eksisterende `phase pilot|broad|switch` aktiverer alle brukerflagg
samtidig. Ikke bruk det som automatisk partner-/personaktivering før gates er lukket.
Flaggrecords ligger i kildeområdet til pakken; oppgraderingers påvirkning på
miljøverdier må verifiseres og avtales før pilot.

**Tilbakerulling:** Slå av berørt rollebryter eller hovedportalbryter. Bevar nye
data og servergrenser; ikke eksponer personhenvendelser gjennom gammel
organisasjonsliste. Avklar hvordan allerede sendte personhenvendelser skal besvares
mens ny brukerflate er av. Datasletting er ikke vanlig rollback.

**Fjerning:** Egen godkjent oppryddingssak etter verifisert regresjon, målt
driftsperiode og sikret tilgang til historiske henvendelser. Skjermet gammel flyt
kan ikke fjernes uten egen beslutning og runbook.

## 7. Berørte filer og pakkegrenser

| Område         | Eksisterende filer/metadata                                                                                                                                                                              | Planlagt endring                                                    |
| -------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------- |
| Rolletilgang   | [RoleAccessService](../../force-app/contactModel/classes/AAREG_RoleAccessService.cls), `AAREG_PortalRole__mdt`, `AAREG_RoleCapability__mdt`                                                              | Partnerkilde ved behov, godkjente capabilities og operativ kontroll |
| Portal         | [aaregRolePage](../../force-app/contactModel/lwc/aaregRolePage/aaregRolePage.js), [EntryPortalController](../../force-app/contactModel/classes/AAREG_EntryPortalController.cls)                          | Små justeringer av kontekst/feil/profilpanel, ingen ny portal       |
| Skjema         | [aareg_contactSupportForm](../../force-app/main/default/lwc/aareg_contactSupportForm/aareg_contactSupportForm.js), [støttekontroller](../../force-app/dialog/classes/AAREG_contactSupportController.cls) | Serverbundet org-/personutkast, tillatte felter, kontekstvisning    |
| Utkast/filer   | [MessageUploadService](../../force-app/dialog/classes/AAREG_MessageUploadService.cls), `AAREG_MessageUploadBatch__c`                                                                                     | Gjenbruk org-binding, utvid bare for godkjent personscope           |
| Meldinger      | [trådlistekontroller](../../force-app/dialog/classes/AAREG_MyThreadsController.cls), [trådliste](../../force-app/main/default/lwc/aareg_myThreads/aareg_myThreads.js)                                    | Rolle-/scopefilter og refresh, bevar gamle offentlige kall          |
| Automatisering | `AAREG_createSupportContact`, `AAREG_SupportThreadUpdateAccountId`, `AAREG_afterInsertUpdateThreadOwnerId`, `AAREG_SupportSendNotificationToUser`                                                        | Personbinding, eierskap og mottaker uten organisasjonsfallback      |
| Tilgang        | `AAREG_CommunityPermission`, Inquiry-felt, Thread-/filmetadata og eventuell sharing                                                                                                                      | Minste godkjente eksterne rettigheter, ikke admin-tilgang           |
| Nettsted       | [Aa_registeret1](../../force-app/unpackagable-with-auto-deploy/experiences/Aa_registeret1)                                                                                                               | Gjenbruk eksisterende sider; endre bare nødvendige bindinger        |
| Regresjon      | ApplicationController, MyApplicationsController, MyAgreementsController                                                                                                                                  | Bare direkte avhengige tilgangsgrenser, bevar P360/brev/snapshot    |
| Tester         | `force-app/tests/classes/contactModel`, `force-app/tests/classes/dialog`, eksisterende LWC-tester og `e2e/contact-model`                                                                                 | Fokusert atferd, negative grenser, rollback                         |

Avhengighetsviewer, ID-porten, Person-modell, e-postkø og feature-toggle-pakken er
separat eid. Deres kildekode finnes ikke fullt i lokale referansemapper.
Ingen endring der gjøres uten eksplisitt godkjenning og avklaring med pakkeeier.

## 8. Kvalitetskrav og testseam

- Test gjennom samme offentlige controllergrense som LWC bruker, ikke bare
  `AAREG_RoleAccessService` isolert.
- `System.runAs` på Minimum Access for passende interne negative scenarioer;
  test i tillegg faktisk ekstern lisens/profil med minimale tillatte permissions.
  Minimum Access-profilen er ikke i seg selv en Experience Cloud-profil.
- Hver relevant operasjon testes med gitt tilgang, avslag, teknisk feil,
  manglende CRUD/FLS, uten deling og utenfor person-/orgscope.
- Organisasjons- og personbytte, to brukere i samme organisasjon, flere roller,
  tilbakekalling, lukket tråd og fil-ID utenfor scope må dekkes etter godkjent matrise.
- Kontroller callouts før DML. Ikke gjør nytt Altinn-callout etter utkastinsert i
  samme transaksjon; bruk separate UI-transaksjoner eller gjenbruk kontrollert beslutning.
- Bulkoperasjoner må ha samme grenser uten SOQL/DML i løkker. Mål antall
  rettighetskall før eventuell ny cache; cache må ikke bli tilgangsbevis.
- Test on/off/manglende flagg/permission/teknisk feil og direkte lenker.
- Lokal Jest er ikke Apex-/org-bevis. Org-validering må faktisk fullføres.

## 9. Standarder og avveininger

Grunnlag: [AGENTS](../../AGENTS.md), [hovedpakkens regler](../../force-app/main/default/AGENTS.md),
[utviklingsstandardene](../utviklingsstandarder.md),
[arkitekturinngangen](../architecture/README.md), kontaktmodellspesifikasjonen,
ADR-0006/0007/0008, ADR-0009 og ADR-0010, samt Apex/LWC/metadata/testinstruksjonene.
Gjeldende Platforce-[navngivingsregler](https://navikt.github.io/platforce-doc/reference/naming-conventions/)
er kontrollert: backend/metadata er engelsk, norsk brukerrettet tekst oversettes.
Dokumentasjonen i denne leveransen er bokmål.

- **Trusted:** Én kontaktmodell, isolerte adresser og kontroll av operasjon, record
  og fil. Kostnad: flere eksplisitte grensekontroller.
- **Easy:** Gjenbruk eksisterende portal og komponenter. Ikke et nytt generelt rammeverk.
- **Adaptable:** Additive felt og selektiv rolleaktivering. Kostnad: overgangens
  gamle og nye kontrakter må begge testes.

Repositoryets Trusted/Easy/Adaptable er lokalt vurderingsspråk.
Gjeldende [Salesforce Well-Architected Framework](https://architect.salesforce.com/docs/architect/well-architected/guide/framework.html)
har fem pilarer: Trust, Reliability, Operational Excellence, Resource and Cost
Optimization og Fairness. De er ikke samme inndeling. For dette forslaget er
tilgang/personvern, feil/retry, aktivering/rollback, begrensede callouts og
tilgjengelige brukerflyter de relevante vurderingene.
