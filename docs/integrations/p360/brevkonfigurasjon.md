# Brevkonfigurasjon

Denne sida forklarer korleis ein konfigurerer innhaldet i breva for Aa-registeret: søknad, vedtak, avtale og avslutning av avtale. Arkivdokumentet og kundekopien (PDF) brukar same konfigurasjonsmotor, men postar kan avgrensast til éin kanal.

Sjå også [Felles brevmal og dokumentkjelde](brevmal-og-dokumentkjelde.md) og [Aktivering, brytarar og migrering](aktivering-og-migrering.md).

## Kort fortalt

- Standardinnhaldet ligg i Apex. Utan overstyringar brukar breva standardoppsettet i kode.
- Kvar post i Custom Metadata Type `AAREG_Letter_Element__mdt` endrar eitt element. Ein post kan byte tekst eller etikett, skjule eller tvinge fram eit element, flytte ein seksjon eller leggje til nytt innhald.
- Ein post kan avgrensast til éin brevtype, éin kanal og bestemte variantar.
- Tekstar kan bruke felttokens, til dømes `{application.name}`.
- Ugyldig aktiv konfigurasjon blir stoppa før brevet kan brukast. Testen `AAREG_LetterLayoutTest.everyActiveLetterElementIsValid` validerer alle aktive postar, og `AAREG_LetterLayout.validateActiveConfiguration()` les heile `Text__c`-feltet med SOQL.

## Arkitektur og avveging

| Del                                                                                                   | Rolle                                                                                                            |
| ----------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| `AAREG_LetterLayout`                                                                                  | Motoren. Les aktive postar med full feltverdi, validerer dei og fyller inn tokens.                               |
| `AAREG_ApplicationArchiveDocument`, `AAREG_DecisionArchiveDocument`, `AAREG_AgreementArchiveDocument` | Definerer standardseksjonane, standardtekstane og verdiane til tokens.                                           |
| `AAREG_LetterDocuments.build(kind, id, options)`                                                      | Byggjer brevet for ein kanal (`P360` eller `CUSTOMER`) og legg til variantar.                                    |
| `AAREG_LetterPdfController`, `AAREG_CustomerLetterCopyService`                                        | Brukar kanalen `CUSTOMER`.                                                                                       |
| P360-mapparane                                                                                        | Brukar kanalen `P360`. Tittel på sak og dokument kjem frå `application.caseTitle` og `application.archiveTitle`. |

**Avveging:** Standardteksten ligg i kode, og CMDT-postane overstyrer berre. Det er to grunnar til det:

1. Ein pakkeoppgradering skriv over CMDT-postar som ligg i pakka. Viss alle tekstane låg i CMDT, kunne ein oppgradering endre eller fjerne tekst utan at nokon merka det.
2. Utan aktive postar brukar motoren standardoppsettet frå kode. Kontroller likevel resultatet og sideeffektane før deploy; det er ikkje i seg sjølv bevis for at dokumenta er byte-identiske med ei tidlegare utgåve.

Ulempa er at standardteksten berre kan endrast med kodeendring. CMDT kan overstyre konfigurerbare tekstar, men ikkje riktekst som blir henta direkte frå vedtaksposten.

> **Viktig:** Konfigurasjon som skal gjelde i produksjon, skal leggjast inn som CMDT-postar i repoet under `force-app/integration/p360/customMetadata/` og gå gjennom pull request. Postar som berre blir lagde manuelt i ein org, blir overskrivne eller går tapt ved neste pakkeoppgradering dersom ein post med same namn ligg i pakka.

## Felt på `AAREG_Letter_Element__mdt`

| Felt                   | Bruk                                                                                                                                                                  |
| ---------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Letter_Kind__c`       | `APPLICATION`, `DECISION`, `AGREEMENT` eller `AGREEMENT_TERMINATION`. Tomt felt betyr alle brevtypar.                                                                 |
| `Channel__c`           | `P360` eller `CUSTOMER`. Tomt felt betyr begge kanalane.                                                                                                              |
| `Action__c`            | `Override` endrar eit standardelement. `Heading`, `Subheading`, `Paragraph`, `Note`, `ArchiveNote` og `Fact` legg til eit nytt element.                               |
| `Element_Key__c`       | Nøkkelen til standardelementet. Påkravd for `Override`. For nye element er han berre ei skildring.                                                                    |
| `Text__c`              | Ny tekst eller etikett. Kan innehalde `{token}`. Tomt felt for `Override` held fram standardteksten.                                                                  |
| `Visibility__c`        | `Default` følgjer standardoppsettet. `Hidden` skjuler elementet. `Shown` tvingar fram eit element som standardoppsettet elles skjuler, til dømes vilkår i eit avslag. |
| `Sort_Order__c`        | Plassering. Standardseksjon nummer _n_ (frå 0) har plassering `(n + 1) × 10`. Nye element utan plassering kjem sist.                                                  |
| `Field_Token__c`       | Påkravd for `Fact`: token som gir verdien. `Text__c` blir etiketten.                                                                                                  |
| `Variants__c`          | Kommaseparerte variantar. **Alle** må gjelde for at posten skal brukast.                                                                                              |
| `Excluded_Variants__c` | Kommaseparerte variantar. Posten blir ikkje brukt når **nokon** av dei gjeld.                                                                                         |
| `Is_Active__c`         | Inaktive postar blir ignorerte, også i valideringa.                                                                                                                   |

## Kva post som vinn

Fleire postar kan treffe same element. Då vinn den mest spesifikke posten. Kvar av desse tel eitt poeng:

- brevtypen er sett;
- kanalen er sett;
- kvar variant i `Variants__c`.

Ved likt poeng vinn posten med lågast `DeveloperName` alfabetisk. Gi difor postane namn som gjer rekkjefølgja tydeleg.
Ekskluderte variantar påverkar om posten treff, men gir ikkje spesifisitetspoeng.

## Variantar

| Variant                                   | Brevtype           | Når                                                                                                                                                                                                                                                                               |
| ----------------------------------------- | ------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `NEW` / `CHANGE`                          | Søknad             | Ny søknad eller endringssøknad (`AA_changesInApplication__c`).                                                                                                                                                                                                                    |
| `FIRST_SUBMISSION` / `RESUBMISSION`       | Søknad             | Første innsending, eller ny innsending etter krav om meir informasjon. Varianten blir avgjord når innsendingssnapshotet blir laga: `RESUBMISSION` når søknaden har eit tidlegare snapshot eller ein tidlegare arkivjobb av typen `ApplicationDocument`, elles `FIRST_SUBMISSION`. |
| `APPROVED` / `PARTIAL` / `REJECTED`       | Vedtak             | `Status__c` er Innvilget, Delvis innvilget eller Avslått.                                                                                                                                                                                                                         |
| `ACTIVE` / `UNDER_REVIEW` / `DEACTIVATED` | Avtale, avslutning | Status på avtalen.                                                                                                                                                                                                                                                                |
| `ORIGINAL` / `REVISED`                    | Avtale             | Om avtalen har `lastRevisionDate__c`.                                                                                                                                                                                                                                             |
| `TERMINATED`                              | Avslutning         | Alltid sett på avslutningsbrevet.                                                                                                                                                                                                                                                 |
| `MIGRATION`                               | Alle               | Blir sett av migreringsjobben når gamle søknader blir arkiverte i ettertid.                                                                                                                                                                                                       |

Når eit søknadsbrev blir bygd direkte utan ein eksplisitt innsendingsvariant, bruker
brevbyggjaren i staden talet på `ApplicationDocument`-jobbar: meir enn éin gir
`RESUBMISSION`, elles `FIRST_SUBMISSION`. Dette er ikkje same kontroll som ved
oppretting av snapshot.

## Felttokens

Tokens kan brukast i `Text__c` som `{token}` og i `Field_Token__c`. Datoar blir viste som `dd.MM.yyyy`. Ein manglande verdi blir tom tekst.

| Brevtype   | Tokens                                                                                                                                                                                                                                                                                |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Alle       | `today`, `letter.date`, `caseNumber`                                                                                                                                                                                                                                                  |
| Søknad     | `application.name`, `application.submittedDate`, `application.access`, `applicant.name`, `applicant.organisationNumber`, `applicant.address`, `contact.name`, `contact.email`, `dataProcessor.name`, `dataProcessor.organisationNumber`, `purpose.number` (berre inne i formålslista) |
| Vedtak     | `application.name`, `application.submittedDate`, `applicant.name`, `applicant.organisationNumber`, `decision.name`, `decision.date`, `decision.status` (med små bokstavar), `casehandler.name`                                                                                        |
| Avtale     | `agreement.name`, `agreement.status`, `agreement.createdDate`, `agreement.lastRevisionDate`, `application.name`, `applicant.name`, `applicant.organisationNumber`, `dataProcessor.name`, `dataProcessor.organisationNumber`                                                           |
| Avslutning | `agreement.name`, `agreement.status`, `agreement.endDate`, `application.name`, `applicant.name`, `applicant.organisationNumber`                                                                                                                                                       |

Det finst med vilje ingen tokens for fødselsnummer. Namn og e-post kan vere personopplysningar, også for andre enn kontaktpersonen. Eit ukjent token blir avvist.

## Elementnøklar

Seksjonsnøklar er merkte med **(seksjon)**. Ein seksjon kan skjulast eller flyttast, og teksten blir overskrifta til seksjonen. Standardtekstane står i dokumentklassane.

### Felles for alle brevtypar

- `letter.missingValue`: teksten som blir vist når ein verdi manglar (standard «Ikke oppgitt»).
- Etikettar i brevhovudet: `letterhead.organisationNumber`, `letterhead.attention`, `letterhead.dataProcessor`, `letterhead.dataProcessorOrganisationNumber`, `letterhead.ourReference`, `letterhead.yourReference`, `letterhead.date`. Når ein av dei er skjult, blir linja fjerna frå brevhovudet.

### Kontaktpersonar (søknad og avtale)

- Kolonnar: `contacts.name`, `contacts.email`, `contacts.phone`, `contacts.role`, `contacts.notifications`. Ein skjult kolonne blir fjerna frå tabellen.
- Tekstar: `contacts.none`, `contacts.role.Submitter`, `contacts.role.NotificationContact`, `contacts.notifications.agreement`, `contacts.notifications.change`, `contacts.notifications.errorMessage`, `contacts.notifications.security`.

### Søknad (`APPLICATION`)

- Titlar: `application.title` (tittel i dokumentet), `application.fileTitle` (filnamn), `application.caseTitle` (tittel på ny P360-sak), `application.archiveTitle` (tittel på P360-dokumentet).
- `application.applicant` **(seksjon)**: `.name`, `.organisationNumber`, `.address`, `.sector`, `.industry`, `.structure`
- `application.contact` **(seksjon)**: `.name`, `.email`
- `application.changes` **(seksjon, berre endringssøknad)**: `.text`
- `application.access` **(seksjon)**: `.type`
- `application.purposes` **(seksjon)**: `.none`, `.subheading` (standard «Formål {purpose.number}»), `.purpose`, `.legalBasis`, `.processingBasis`, `.accessTypes`, `.accessTypes.api`, `.accessTypes.online`, `.accessTypes.extraction`
- `application.contacts` **(seksjon)**
- `application.dataProcessor` **(seksjon)**: `.name`, `.organisationNumber`
- `application.declarations` **(seksjon)**: `.accepted`, `.notAccepted`
- `application.archiveNote` **(seksjon)**

### Vedtak (`DECISION`)

- Titlar: `decision.title`, `decision.fileTitle`.
- `decision.summary` **(seksjon)**: `.received`, `.decision`, `.intro`
- `decision.reasoning` **(seksjon)**: `.description` (rikteksten frå vedtaket; kan berre skjulast)
- Formålsdetaljar: `decision.details.approvedHeading`, `.rejectedHeading`, `.approvedPurpose`, `.rejectedPurpose`, `.processingBasis`, `.legalBasis`, `.accessTypes`, `.accessTypes.api`, `.accessTypes.online`, `.accessTypes.extraction`, `.description`
- `decision.terms` **(seksjon, skjult ved avslag)**
- `decision.complaint` **(seksjon)**
- `decision.information` **(seksjon, skjult ved avslag)**
- `decision.webAccess` **(seksjon, berre ved innvilga webtilgang)**
- `decision.signature` **(seksjon)**: standard «Med vennlig hilsen\n{casehandler.name}…»
- `decision.electronicApproval` **(seksjon)**

Rikteksten i vilkår, klage, informasjon og webtilgang kjem frå vedtaksposten og blir ikkje konfigurert her.

### Avtale (`AGREEMENT`)

- Titlar: `agreement.title`, `agreement.fileTitle`.
- Statusetikettar: `agreement.status.active`, `agreement.status.deactivated`, `agreement.status.underReview`.
- `agreement.summary` **(seksjon)**: `.agreement`, `.status`, `.created`, `.revised`
- `agreement.party` **(seksjon)**: `.name`, `.organisationNumber`, `.dataProcessor`, `.dataProcessorOrganisationNumber`
- `agreement.access` **(seksjon)**: `.api`, `.online`, `.extraction`, `.none`
- `agreement.purposes` **(seksjon)**: `.none`, og kolonnane `.purpose`, `.legalBasis`, `.processingBasis`
- `agreement.decision` **(seksjon)**
- `agreement.contacts` **(seksjon)**
- `agreement.archiveNote` **(seksjon)**

### Avslutning av avtale (`AGREEMENT_TERMINATION`)

- Titlar: `termination.title`, `termination.fileTitle`.
- Statusetikettane frå avtalen.
- `termination.summary` **(seksjon)**: `.agreement`, `.status`, `.ended`
- `termination.party` **(seksjon)**: `.name`, `.organisationNumber`
- `termination.text` **(seksjon)**
- `termination.archiveNote` **(seksjon)**

## Døme

| Ønske                                             | Post                                                                                                                                    |
| ------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| Eigen overskrift for endringssøknader             | `Letter_Kind__c=APPLICATION`, `Element_Key__c=application.applicant`, `Text__c=Om virksomheten som søker endring`, `Variants__c=CHANGE` |
| Skjule e-posten til kontaktpersonen i kundekopien | `Letter_Kind__c=APPLICATION`, `Channel__c=CUSTOMER`, `Element_Key__c=application.contact.email`, `Visibility__c=Hidden`                 |
| Eiga klageoverskrift ved avslag                   | `Letter_Kind__c=DECISION`, `Element_Key__c=decision.complaint`, `Text__c=…`, `Variants__c=REJECTED`                                     |
| Vise vilkår også ved avslag                       | `Letter_Kind__c=DECISION`, `Element_Key__c=decision.terms`, `Visibility__c=Shown`, `Variants__c=REJECTED`                               |
| Flytte erklæringane fyrst                         | `Letter_Kind__c=APPLICATION`, `Element_Key__c=application.declarations`, `Sort_Order__c=5`                                              |
| Leggje til søknadsnummer som fakta                | `Letter_Kind__c=APPLICATION`, `Action__c=Fact`, `Text__c=Søknadsnummer`, `Field_Token__c=application.name`, `Sort_Order__c=8`           |
| Merke migrerte dokument                           | `Action__c=ArchiveNote`, `Variants__c=MIGRATION`, `Channel__c=P360`, `Text__c=Arkivert i ettertid {today}.`                             |
| Kalle referansen «Saksnummer»                     | `Element_Key__c=letterhead.ourReference`, `Text__c=Saksnummer`                                                                          |

## Endre konfigurasjonen

1. Lag eller endre ein post under `force-app/integration/p360/customMetadata/AAREG_Letter_Element.<Namn>.md-meta.xml`.
2. Deploy til scratch-org og køyr `AAREG_LetterLayoutTest`. Testen `everyActiveLetterElementIsValid` sjekkar alle aktive postar.
3. Opne brevet med `AAREG_LetterPDF` (kundekanal) eller test arkivdokumentet i ein isolert mock. Kontroller at inga ordinær kø eller live P360-tilkopling blir påverka; sjå [testrettleiinga](user-testing-guide.md).
4. Send endringa gjennom pull request. Konfigurasjonen følgjer pakka til SIT2 og produksjon.

Validering frå Apex, til dømes i Execute Anonymous i scratch-org. Metoden brukar SOQL, slik at teksten ikkje blir avkorta til 255 teikn:

```apex
System.debug(AAREG_LetterLayout.validateActiveConfiguration());
```

Ei tom liste betyr at alle aktive postar er gyldige.

## Feilsituasjonar

- **Ukjend nøkkel, token, variant eller kanal:** Valideringa rapporterer feilen. Når brevet blir laga, kastar motoren `ConfigurationException`, også når ein ugyldig nøkkel elles ville blitt ignorert av standardrenderaren. For søknadsbrev blir konfigurasjonen validert når innsendingssnapshotet blir laga, og ugyldig konfigurasjon stoppar innsendinga uavhengig av om P360-arkivering eller berre kundekopiar er på. Det blir ikkje laga ein kundekopi frå gjeldande data ved ugyldig konfigurasjon. Andre snapshotfeil med berre kundekopiar kan framleis loggast og falle tilbake til gjeldande data. For andre brev, og for migreringsjobbar utan snapshot, går arkivjobben til `Manual Review` utan nytt forsøk, sidan eit nytt forsøk ikkje rettar konfigurasjonen. `Last_Error_Code__c` blir `P360_ContractException`, og `Last_Error_Message__c` startar med `Letter configuration is invalid:` og namngir brevtypen og den ugyldige nøkkelen eller tokenet. Ingenting blir sendt til P360. Rett eller deaktiver posten (`Is_Active__c=false`) før jobben blir handsama på nytt.
- **Ein manglande verdi i ein token** gir tom tekst, ikkje ein feil.
- **Ein ny seksjon i kode** krev at nøkkelen også blir lagd inn i katalogen i `AAREG_LetterLayout`. Elles feilar brevet i test.
