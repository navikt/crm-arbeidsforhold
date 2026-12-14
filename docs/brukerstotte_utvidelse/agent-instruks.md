# Agentinstruks for utvidelse av brukerstøtte

**Oppdatert:** 7. desember 2026.
Denne instruksen gjelder analyse og dokumentasjon i dette området.
Den er ikke godkjenning til å implementere forslagene.

## Generelle arbeidsregler

1. Følg [rotinstruksen](../../AGENTS.md), [begrepsgrunnlaget](../../CONTEXT.md),
   [agentarbeidsflyten](../../.github/instructions/agentic-development.instructions.md)
   og aktuelle lokale instrukser. Identifiser pakkeeier før arbeid.
2. Skriv svar og all ny eller oppdatert dokumentasjon på **bokmål**.
   Backend-API-navn og eksisterende metadata følger Nav/Salesforce-standarder.
3. Be om godkjenning før eksisterende beskrivelse eller tekst endres.
   Sikre originalinnholdet først. Historiske kopier skal ligge i arkiv, ikke
   konkurrere med hoveddokumentasjonen.
4. Skill **besluttet**, **observert i kode**, **verifisert i org**,
   **anbefalt** og **åpent/blokkert**. En gammel analyse eller grønn lokal test
   er ikke bevis for faktisk org-tilgang.
5. Gjenbruk eksisterende løsning og testseams. Sammenlign minste løsning med
   ett relevant alternativ; ikke bygg generelle rammeverk for hypotetiske roller.
6. Les og integrer eksisterende arbeid. Ikke endre referansepakker, CI/auth,
   avhengighetsversjoner eller deployoppsett uten særskilt godkjenning.
7. Hold dokumentasjonen offentlig egnet: ingen persondata, autentiseringsdetaljer,
   installasjonsnøkler, miljøspesifikke identifikatorer eller misbruksoppskrifter.

## Autoritativt grunnlag for dette oppdraget

- [Kontaktmodellspesifikasjonen](../../.github/specs/aareg-contact-model.md):
  godkjent retning for domenekontakt, ACR, deltakelse og kontaktpunkt.
- [Situasjonsanalysen](current-implementation.md): observert samlet kode etter merge.
- [Gap-analysen](gap-analysis.md): hva som er implementert, delvis eller mangler.
- [Teknisk spesifikasjon](proposed-changes.md): anbefalte operative kontrakter.
- [Beslutningsregisteret](open-questions.md): B1–B5 og åpne gates G1–G10.
- [Verifiseringsrapporten](verifisering.md): faktisk evidens og begrensninger.

Gamle reviewfiler og arkiv er historikk, ikke parallell teknisk fasit.
Formell status i ADR-0006/0007/0008 avstemmes av ADR-eier; ikke erklær dem
vedtatt eller foreslå en konkurrerende kontaktmodell automatisk.

## Oppgavespesifikt utgangspunkt

- Ikke endre eksisterende søknadsløsning som del av denne oppgaven.
  Funksjonelle endringer avgrenses til brukerstøtte og Experience Cloud i
  `crm-arbeidsforhold`; bevar søknadsatferd ved endringer i felles komponenter.
  Registrer søknadsfunn separat, og stopp for avklaring hvis en løsning krever
  endring i søknadsløsningen. Ikke arbeid i andre repoer.
- Gjenbruk `aaregEntryPortal`, `aaregRolePage`, de tre eksisterende rollesidene,
  RoleAccessService og eksisterende Feature_Flag-mekanisme.
- ACR er forvaltet organisasjonsrelasjon, ikke autorisasjonsbevis eller
  e-postlager. `AccountContactRelation.Roles` inngår ikke i den nye modellen.
- Privat/virksomhetse-post ligger i `AAREG_Contact_Point__c`; ingen fallback
  mellom kontekster. `RelatedContact__c.Role__c` er deltakelsesrolle.
- Ikke endre `User.ContactId`, `User.Email`, Person Account eller KRR.
- Private personcapabilities og personlig dialog er ikke ferdig fordi
  en rolleknapp, side eller GRANTED-avgjørelse allerede finnes.
- `LastUsedOrganization__c` brukes fortsatt i dagens organisasjonsflyt også
  etter arbeidsgiver-/partneravgjørelse. Den må aldri autorisere privat data.
- Eksisterende utkastvalidering er delvis koblet. Fullfør faktisk bruk av
  serverbinding; ikke beskriv løsningen som helt uten eller helt med vern.
- `crmMessagingCommunityThreadViewer` er pakkeeid. Detalj/svar/filer krever
  kontraktsevidens; lokal trådlistetest sertifiserer ikke viewer.
- Skjermet gammel flyt skal bevares. Personstøtte og rollback krever avklaring
  av allerede opprettede meldinger, ikke bare skjuling av et panel.

## Ingen kode før godkjent skive

Avklaringsarbeidet gjennomføres i dialog, ett beslutningspunkt om gangen.
Presenter kontekst, anbefaling, alternativer og konsekvenser; anbefaling er
ikke godkjenning. Dokumenter avtalt beslutning, begrunnelse, påvirkning og
gjenstående gates med historikk bevart før neste spørsmål.

Oppdragsgiver valgte 8. desember 2026 L1, arbeidsgiverens støtteutkast,
vedlegg og innsending, som første utviklingsleveranse. Dette er ikke
godkjenning til å implementere. Lukk L1s relevante gates først; ikke krev
ferdig partner-/personavklaring uten en konkret avhengighet.

Dokumentoppdraget omfatter ikke funksjonelle Apex-/LWC-/metadataendringer,
pakkeendringer, commit/push/PR eller oppretting av Jira-issues.

Før hver senere leveranse:

1. Vis forslag og nødvendighet, eksisterende atferd som bevares, filer/metadata,
   avhengigheter, flagg, deploy, tester, akseptanse, risiko og rollback.
2. Lukk bare skivens relevante gates. Tilgang/personvern/representasjon er rød
   sone og krever menneskelig forståelse og review.
3. Få eksplisitt godkjenning av akkurat denne skiven. Oppdaget tilleggsomfang
   krever ny godkjenning.
4. Bruk red–green–refactor gjennom offentlig atferd der miljøet støtter det.
   Apex uten godkjent orgkjøring merkes blokkert, aldri grønn.
5. Gjennomfør [to-akset review](../../.github/skills/code-review-two-axis/SKILL.md):
   standarder og oppdragskrav vurderes separat. Følg påkrevd security-review
   før commit/push/PR for endringer i tilgang, persondata eller andre røde soner.
6. Oppdater dokumentasjon og legg ved faktiske kommandoer/resultater.

Se [leveranseplanen](implementation-plan.md) for L0–L6 og
[Jira-forslaget](jira-forslag.md) for arbeidsnedbrytning. Jira/GitHub-relasjonen
avklares før oppgaver opprettes.

## Kontrakter som må bevares og testes

- `decide` returnerer `outcome`, `reason`, rolle, kontekst og capabilities;
  ikke erstatt dette med et skissefelt `status`.
- URL, klientlagring, rollevalg og ACR gir ikke operativ tilgang.
- Hver operativ servergrense håndhever aktuell identitet, rettighet,
  record-/filscope, sharing og CRUD/FLS.
- Skill avslag fra teknisk kildefeil; avgrenset retry skal ikke gi feil data.
  Ikke påstå at eksisterende brede catches gir full observability.
- Flagget styrer aktivering, ikke bare UI. Test på/av/mangler/permission/feil,
  direkte lenker, direkte serverkall, cache og rollback.
- Faseprofilene i `contact-model.cjs` aktiverer flere brukergrupper samlet.
  Bruk dem ikke ukritisk som selektiv partner-/personpilot.

## Org- og produksjonssikkerhet

Følg alltid [fullstendige org-regler](../../AGENTS.md).

- Arbeid i eksisterende, verifisert `crm-arbeidsforhold` scratch-org trenger
  ikke ny samtalegodkjenning for handlingene som rotinstruksen autoriserer.
  Alias alene er ikke bevis. Verifiser uavhengig forventet org-ID, lokal
  scratch-/ikke-Dev-Hub-binding og eksplisitt mål før remote kommandoer.
- Bruk godkjent VS Code-vertsterminal og respekter native approvals.
  Rotinstruksens macOS/CLI-krav må avklares ved annet vertsmiljø.
  Denne sesjonens avgrensede Windows-/versjonsunntak er ikke generell tillatelse.
- Før **hver** kommando mot en annen ikke-produksjonsorg: forklar teknisk grunn
  og få fersk bekreftelse av eksakt mål og handling.
- Agenter bruker aldri produksjon, heller ikke produksjonsbasert Dev Hub.
  Menneskelig produksjonsmetadataendring krever Team Platforce; teamet
  utfører produksjonsverifisering og sletting.
- Orgoppretting/-erstatting, pakkeoppretting/-promotering, CI/auth og live
  eksterne integrasjoner krever særskilt godkjenning.
- Metadatafjerning/navneendring krever runbook, alle berørte API-navn,
  backup, rollback og evidens. SIT2-verifisering trenger riktig approval;
  ingen steg erklæres utført uten resultat.

## Leveranseformat

Gi en kort bokmålsoppsummering av hva som er endret, hva main allerede leverer,
viktigste gaps, konkrete beslutninger, gjennomførte tester og blokkerte kontroller.
Vurder Trusted/Easy/Adaptable som repositoryets lokale språk og lenk til aktuell
Salesforce-veiledning uten å presentere det som dagens offisielle pilarinndeling.
