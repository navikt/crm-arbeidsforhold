# Ny kontaktmodell: relasjonar, roller og flyt

Samla oversikt over modellen i gjeldande spesifikasjon og kjeldekode. Diagramma viser korleis løysinga
fungerer **når dei relevante brytarane er på**, ikkje kva som er aktivert i ein bestemt org.
Dette er dokumentasjon av eksisterande retning, ikkje ei ny arkitekturavgjerd.

## 1. Heilskapen

```mermaid
flowchart TB
    U["Innlogga portalbrukar<br/>User.Id er identiteten"] --> G{"Inngangsportal på?<br/>Personen er ikkje skjerma?"}
    G -- Nei --> OLD["Gammal portal<br/>Andre brytarar blir vurderte separat"]
    G -- Ja --> R{"Vel aktiv portalrolle"}
    R --> E["Arbeidsgivar<br/>Employer"]
    R --> P["Samarbeidspartnar / fullmektig<br/>Partner"]
    R --> V["Privatperson / arbeidstakar<br/>Private"]
    E --> O["Vel verksemd frå Altinn<br/>Ikkje frå lagra ACR"]
    P --> O
    O --> A{"Rollesida ber serveren kontrollere<br/>rolle, verksemd og Altinn-rettar"}
    A -- Ingen rett --> DENY["Ingen tenester for denne konteksten"]
    A -- Teknisk feil --> ERR["Feilmelding og prøv igjen<br/>Ingen tilgang blir gitt"]
    A -- Tilgang --> CAP["Rollesida viser tildelte tenester<br/>Søknad, avtaler, brukarstøtte, meldingar"]
    V --> PV{"Gyldig personkontekst?<br/>Ingen verksemd"}
    PV -- Ja --> PROF["Min profil: Meg sjølv<br/>Ingen private søknader eller meldingar enno"]
    PV -- Nei --> DENY
    U -. "User.Id = AAREG_Identity_Key__c" .-> C["Éin varig domenekontakt<br/>Contact"]
    C --> ACR["ACR per verksemd<br/>Organisasjonstilknyting, ikkje tilgangsbevis"]
    C --> CP["Kontaktpunkt per kontekst<br/>Privat eller éi bestemt verksemd"]
    PROF --> CP
    CAP --> APP["Innsending av søknad<br/>Bunden til verksemda på søknaden"]
    APP --> WRITE["Kontaktmodellservice<br/>Opprettar eller gjenbrukar"]
    WRITE --> C
    WRITE --> ACR
    WRITE --> CP
    WRITE --> RC["RelatedContact__c<br/>Kontakt + søknad + Submitter"]
    C --> RC
    CP -. "Kjelde for adressa" .-> RC
    CP --> MAIL["Stadfesting i same kontekst<br/>Aldri privat eller anna verksemd som reserve"]
    APP --> MAIL
```

**Tre ulike typar rolle må ikkje blandast:**

| Omgrep                   | Kva det betyr                                                                     | Kvar det finst                                                           |
| ------------------------ | --------------------------------------------------------------------------------- | ------------------------------------------------------------------------ |
| Portalrolle              | Kva brukaren ønskjer å gjere: arbeidsgivar, samarbeidspartnar eller privatperson. | `AAREG_PortalRole__mdt`; hugsa i nettlesarøkta, ikkje lagra på søknaden. |
| Altinn-rett / capability | Kva brukaren faktisk får gjere for vald verksemd.                                 | Serveravgjerd frå Altinn og `AAREG_RoleCapability__mdt`.                 |
| Deltakingsrolle          | Kva funksjon kontakten har på ein søknad eller avtale.                            | `RelatedContact__c.Role__c`: `Submitter` eller `NotificationContact`.    |

Ingen av desse er Salesforce sin rollehierarki-modell. `AccountContactRelation.Roles` blir ikkje brukt.

## 2. ER-diagram: objekt og relasjonar

```mermaid
erDiagram
    PORTAL_USER ||..o| DOMAIN_CONTACT : "User.Id som unik tekstnokkel"
    PORTAL_USER }o--o| LOGIN_CONTACT : "eksisterande User.ContactId"
    PRIMARY_ACCOUNT ||--o{ DOMAIN_CONTACT : "Contact.AccountId"
    DOMAIN_CONTACT ||--o{ ACCOUNT_CONTACT_RELATION : "ContactId"
    ORGANIZATION_ACCOUNT ||--o{ ACCOUNT_CONTACT_RELATION : "AccountId"
    DOMAIN_CONTACT ||--o{ CONTACT_POINT : "Contact__c, obligatorisk Lookup"
    ORGANIZATION_ACCOUNT |o--o{ CONTACT_POINT : "Organization__c, tom ved Private"
    ORGANIZATION_ACCOUNT |o--o{ APPLICATION : "Account__c"
    APPLICATION |o--o{ AGREEMENT : "Application__c"
    DOMAIN_CONTACT |o--o{ PARTICIPATION : "Contact__c"
    CONTACT_POINT |o--o{ PARTICIPATION : "Contact_Point__c"
    APPLICATION |o--o{ PARTICIPATION : "Application__c"
    AGREEMENT |o--o{ PARTICIPATION : "Agreement__c"
    MIGRATION_RUN ||--o{ MIGRATION_ITEM : "Run__c, master-detail"
    APPLICATION |o--o{ MIGRATION_ITEM : "Application__c"

    PORTAL_USER {
        Id Id PK
        Id ContactId FK "eksisterande innloggingskontakt"
        string LastUsedOrganization__c "overgang for eldre portalsider"
    }
    LOGIN_CONTACT {
        Id Id PK "ikkje domenekontakten"
    }
    PRIMARY_ACCOUNT {
        Id Id PK "teknisk primaerkonto, ikkje verksemd"
    }
    DOMAIN_CONTACT {
        Id Id PK
        Id AccountId FK "teknisk primaerkonto"
        string AAREG_Identity_Key__c UK "User.Id, Text, ikkje Lookup"
    }
    ORGANIZATION_ACCOUNT {
        Id Id PK "verksemd"
    }
    ACCOUNT_CONTACT_RELATION {
        Id Id PK
        Id ContactId FK
        Id AccountId FK
        boolean IsActive
        boolean AAREG_Managed__c
        datetime AAREG_Altinn_Verified_At__c
    }
    CONTACT_POINT {
        Id Id PK "AAREG_Contact_Point__c"
        Id Contact__c FK
        Id Organization__c FK
        string Context__c "Private eller Organization"
        string Context_Key__c UK "kontakt:PRIVATE eller kontakt:verksemd"
        string Email__c
        string Phone__c
    }
    APPLICATION {
        Id Id PK "Application__c"
        Id Account__c FK
        Id CreatedById FK "portalbrukar ved sikker migrering"
        string Email__c "adresse oppgitt ved innsending"
    }
    AGREEMENT {
        Id Id PK "Agreement__c"
        Id Application__c FK
    }
    PARTICIPATION {
        Id Id PK "RelatedContact__c"
        Id Contact__c FK
        Id Contact_Point__c FK
        Id Application__c FK
        Id Agreement__c FK
        string Role__c "Submitter eller NotificationContact"
        string Participation_Key__c UK "soknad-eller-avtale:kontakt:rolle"
        string Email__c "innsendt adresse, ikkje levande profilfelt"
    }
    MIGRATION_RUN {
        Id Id PK "AAREG_Contact_Migration_Run__c"
    }
    MIGRATION_ITEM {
        Id Id PK "AAREG_Contact_Migration_Item__c"
        Id Run__c FK
        Id Application__c FK
        string Class__c "A til E"
        string Backup__c "JSON for tilbakerulling"
        string Created_Records__c "oppretta postar"
    }
```

### Slik skal relasjonane lesast

- `||` betyr nøyaktig éin, `o|` / `|o` null eller éin, og `o{` / `}o` null eller mange.
  Heil strek viser fysisk objektrelasjon; stipla strek viser identitetskopling via tekstnøkkel.
- `PRIMARY_ACCOUNT` og `ORGANIZATION_ACCOUNT` er begge `Account`, men har ulike funksjonar.
  `LOGIN_CONTACT` og `DOMAIN_CONTACT` er begge `Contact`, men er ikkje same kontakt.
- Den nye modellen endrar ikkje `User.ContactId`, `User.Email`, Person Account eller KRR.
  Innlogginga brukar framleis den eksisterande kontakten.
- Primærkontoen blir konfigurert gjennom `AAREG_Default_Settings__c.Contact_Model_Account_Id__c`.
  Salesforce sin automatiske direkte ACR til primærkontoen er utelaten frå diagrammet.
- ACR gir mange-til-mange-tilknyting mellom kontakt og verksemder, men gir **ikkje** i seg sjølv Altinn-tilgang.
  Eksisterande ACR som Aa-registeret ikkje forvaltar, blir ikkje endra av innsendinga.
- Kontaktpunkt har obligatorisk Lookup til kontakt, **ikkje** master-detail. Objektet har Private deling
  internt og eksternt og arvar ikkje kontakten si deling.
- Same kontakt kan ha eitt privat kontaktpunkt og eitt per verksemd. Arbeidsgivar og samarbeidspartnar
  for **same verksemd** brukar same kontaktpunkt; portalrolla er ikkje del av nøkkelen.
- Dei nye Lookup-felta på deltaking er valfrie i metadata fordi gamle rader framleis finst.
  Modellen legg opp til søknad **eller** avtale per deltaking; gamle dobbeltkoplingar krev særskild handtering.
- Automatisk ny skriving i kontaktmodellservicen gjeld `Submitter` på søknad.
  Avtalerelasjonen og `NotificationContact` er viste fordi modellen støttar dei, ikkje fordi alle gamle
  avtale- og varslingskontaktar automatisk blir kopla til domenekontakt.
- Endring i profil oppdaterer ikkje tidlegare innsendt `RelatedContact__c.Email__c`.
  Ny innsending kan oppdatere den same deltakinga med den nyinnsendte adressa.

## 3. Kva kvar portalrolle får gjere

```mermaid
flowchart LR
    ROLE["AAREG_PortalRole__mdt<br/>Employer / Partner / Private"] --> POLICY["AAREG_RoleAccessService.decide<br/>Innlogga identitet + rolle + kontekst"]
    FLAGS["Feature_Flag__mdt<br/>Aktiv rolle, brytarar og eventuell pilotpermission"] --> POLICY
    MAP["AAREG_RoleCapability__mdt<br/>Rolle + capability + Altinn-ressurs"] --> POLICY
    ALTINN["Altinn<br/>Access + Permit for vald verksemd"] --> POLICY
    POLICY --> RESULT{"Utfall"}
    RESULT -- GRANTED --> PANELS["Rollesida viser berre tildelte panel"]
    RESULT -- DENIED --> NONE["Ingen tenestepanel<br/>Vel annan kontekst eller gå til forsida"]
    RESULT -- TECHNICAL_ERROR --> RETRY["Vis feil og prøv igjen"]
    POLICY -. Kallfeil fanga av rollesida .-> RETRY
    APPLY["Altinn: sok-tilgang"] --> APPL["Ny soknad og Mine soknader<br/>APPLICATION og MY_APPLICATIONS"]
    APPLY --> COMMON["Mine avtaler, Brukarstotte, Mine meldingar<br/>AGREEMENTS, SUPPORT, MESSAGES"]
    SUPPORT["Altinn: brukerstotte"] --> COMMON
    PRIVATE["Private: gyldig personkontekst<br/>Ingen organisasjon, ingen Altinn-verksemdsrett"] --> ME["Berre Min profil enno"]
```

| Portalrolle                                | Kontekst og tilgangskjelde                                                                                                              | Tenester i dagens kode                                                                                                | Adresse                                                     |
| ------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------- |
| Arbeidsgivar (`Employer`)                  | Vald verksemd, kontrollert i Altinn.                                                                                                    | Søknad og mine søknader med `sok-tilgang`; avtaler, brukarstøtte og meldingar med `sok-tilgang` eller `brukerstotte`. | Kontaktpunkt for personen og vald verksemd.                 |
| Samarbeidspartnar / fullmektig (`Partner`) | Vald verksemd; førebels same Altinn-ressursar som arbeidsgivar. Dette er ei dokumentert antaking, ikkje ei ferdig eiga fullmaktspolicy. | Same capability-oppsett som arbeidsgivar.                                                                             | Same verksemdskontekst, ikkje eiga adresse per portalrolle. |
| Privatperson / arbeidstakar (`Private`)    | Innlogga person, utan verksemd.                                                                                                         | Berre «Min profil». Private søknader, avtaler og meldingar er ikkje opna.                                             | Privat kontaktpunkt, oppgitt av personen sjølv.             |

Ressursane sine fulle namn er `nav_arbeidsforhold_aa-registeret-sok-tilgang` og
`nav_arbeidsforhold_aa-registeret-brukerstotte`.
`MY_APPLICATIONS` finst i metadata, men rollepanelet «Mine søknader» blir i dagens LWC vist gjennom `APPLICATION`.

**Tilgangsgrenser som er viktige å forstå:**

- Rolleval og organisasjonsnummer i URL eller nettlesarøkt er ikkje tilgangsbevis. Serveren kontrollerer konteksten.
- Inngangsrolla blir hugsa i nettlesarøkta, men blir ikkje lagra på søknaden eller ACR.
- Rollesida lagrar godkjend verksemd i `User.LastUsedOrganization__c` for eldre portalsider.
  Dette er eit eksisterande overgangsfelt, ikkje ein ny identitetsmodell.
- `require(role, context, capability)` finst, men er ikkje kopla inn i alle søknads- og
  brukarstøttekontrollarane. Rollesidekontrollen må ikkje framstillast som ferdig ende-til-ende-policy.
- Profilkontrollaren har eigen Altinn-kontroll mot `sok-tilgang`, ikkje heile capability-policyen.
  Ein rett som berre gir brukarstøtte, er difor ikkje automatisk rett til organisasjonsadressa i profilen.

## 4. Innsending, adresse og organisasjonsbyte

```mermaid
sequenceDiagram
    actor Person as Portalbrukar
    participant Portal as Portal og soknad
    participant App as Application__c
    participant Job as Skuggejobb
    participant Service as Kontaktmodellservice
    participant Model as Kontakt, ACR, kontaktpunkt og deltaking
    participant Mail as Stadfestingsflyt
    Person->>Portal: Vel rolle og verksemd, oppgi adresse
    Portal->>Portal: Rollesida sjekkar konteksten pa serveren
    Note over Portal: Capability-policyen er ikkje kopla til alle underliggjande endepunkt.
    Portal->>App: Send inn soknad for bunden verksemd
    opt ShadowWrite er pa
        Portal->>Job: Ko Queueable med serverutleidde Id-ar
        Job->>Service: recordSubmissions
        Service->>Model: Gjenbruk User.Id-kontakt, ACR og kontaktpunkt
        Service->>Model: Upsert Submitter for soknad + kontakt + rolle
        Note over Job,Model: Skjerma blir hoppa over. Feil blir logga og stoppar ikkje innsendinga.
    end
    App->>Mail: Stadfest innsending
    opt ContextAddress eller LegacyMatchingOff er pa
        Mail->>Service: Sikre modellen synkront for sikker portalinnsendar
        Service->>Model: Same idempotente skriving
        Mail->>Model: Hent adresse for soknaden si verksemd
        Note over Model,Mail: Same soknad si Email__c kan brukast om kontaktpunkt manglar.
    end
    Mail-->>Person: Stadfesting etter gjeldande brytarar
    Person->>Portal: Byt til ei anna verksemd
    Portal->>Portal: Ny tilgangskontroll og ny kontekst
    Note over Portal,Model: Byte flyttar ikkje den tidlegare soknaden eller kontaktpunktet til ny verksemd.
```

- Adressa frå innsendinga blir adressa for **same** verksemd. Privatadressa og andre verksemder blir ikkje endra.
- Privatadressa blir berre oppretta når personen lagrar henne sjølv, aldri utleidd frå søknad eller KRR.
- Mottakarresolveren er kopla til **søknadsstadfestinga**, ikkje dokumentert som ny resolver for alle varsel.
- Ved manglande kontaktpunkt kan resolveren bruke `Application__c.Email__c`, som høyrer til den same søknaden
  og verksemda. Han brukar aldri privatadressa eller ei anna verksemd si adresse som reserve.
- Ved feil i mottakarresolveren blir feilen logga og den gamle stadfestingsflyten brukt.
  Dette er ein overgangsmekanisme, ikkje fallback mellom dei nye kontaktkontekstane.
- `LegacyMatchingOff` erstattar den gamle kontaktkoplinga på e-post med domenekontakt for relevante innsendarar.
  Skjerma personar blir verande i gammal flyt.
- Brukarstøtte si gamle kontaktkopling er framleis eit ope oppfølgingspunkt.

## 5. Interne roller, migrering og utrulling

```mermaid
flowchart TB
    EXT["Portalbrukar"] --> API["Avgrensa serverendepunkt<br/>Eigen identitet og kontrollert kontekst"]
    API --> DATA["Kontaktmodelldata<br/>Ingen direkte objekttilgang for portalbrukar"]
    CASE["Saksbehandlar med relevante loyve"] --> PANEL["Panel pa soknad, verksemd og kontakt<br/>Tilgang etter deling, feltloyve og panelkontroll"]
    PANEL --> DATA
    ADMIN["Kontaktmodelladmin<br/>AAREG_ContactModel_Admin<br/>inkluderer AAREG_ContactModelMigrate"] --> PLAN["PLAN: klassifiser A til E<br/>Ingen endring av kjeldepostane"]
    PLAN --> REVIEW{"Sikker klasse A?"}
    REVIEW -- Nei --> MANUAL["B, C, D, E: inga automatisk kopling"]
    REVIEW -- Ja --> APPLY["APPLY<br/>Backup for endring, deretter kopling"]
    APPLY --> RUN["Migreringskoyring og rader<br/>Private objekt med JSON-backup"]
    APPLY --> DATA
    RUN --> VERIFY["VERIFY<br/>Rapporter avvik"]
    RUN --> ROLLBACK["ROLLBACK<br/>Prover a setje tilbake felt og fjerne oppretta postar"]
    RUN --> REPORT["Rapportar og dashboard"]
    DATA --> REPORT
    SHIELD["Skjerming oppdagast"] --> LEGACY["Ingen nye modelldata for skjerma<br/>Gammal portal og flyt"]
    SHIELD --> MASK["Allereie oppretta data blir maskerte i panelet<br/>Dette er ikkje automatisk sletting"]
```

Adminpermissionen er eit tilgangsløyve, ikkje ei portalrolle. Deling og feltløyve gjeld framleis.
Kontaktpunkt og migreringsbackup inneheld personopplysningar; backup krev avtalt lagringstid og sletting.
Panelmaskering må ikkje forvekslast med at data er sletta eller at alle andre tilgangsflater er maskerte.

**Utrulling:** Mørk → skugge → migrering → pilot → brei → skifte → separat opprydding.
Manglande eller avslått brytar sperrar den aktuelle nye funksjonen. Kjeldeoppsettet har no elleve flagg:
felles masterport, ni opphavlege kontaktmodellflagg og `ApplicationBasis`. Alle er av i kjelda; aktiv org-status
må kontrollerast separat. Sjå [utrullingsrunbooken](utrulling.md) for profilane. Gammal modell blir skriven vidare
fram til oppryddingsfasen. Det gjer funksjonell tilbakerulling mogleg ved å slå av brytarar; migreringsendringar har
i tillegg eigen `ROLLBACK`. Denne er ikkje verifisert som trygg: delvise
DML-feil kan bli oversette. Sjå
[det registrerte funnet](https://github.com/navikt/crm-arbeidsforhold/issues/1229#issuecomment-7732687009)
før APPLY eller tilbakerulling.

## Kjeldegrunnlag

- [Gjeldande spesifikasjon](../../../.github/specs/aareg-contact-model.md).
- [Kontaktpunkt og deling, ADR-0007](../../adr/0007-kontaktpunkt-i-eige-objekt.md).
- [Skjerming, ADR-0008](../../adr/0008-skjerming-i-kontaktmodellen.md).
- [Inngangsportal og kjende overgangar](inngangsportal.md).
- [Utrulling og opne punkt](utrulling.md).
- [Rolleavgjerd i Apex](../../../force-app/contactModel/classes/AAREG_RoleAccessService.cls).
- [Rolleside og capability-panel](../../../force-app/contactModel/lwc/aaregRolePage/aaregRolePage.js).
- [Kontaktmodellservice](../../../force-app/contactModel/classes/AAREG_ContactModelService.cls).
- [Profil og organisasjonskontroll](../../../force-app/contactModel/classes/AAREG_ContactModelPortalController.cls).
- [Mottakar for søknadsstadfesting](../../../force-app/contactModel/classes/AAREG_ContactModelRecipient.cls).
- [Objekt og felt](../../../force-app/contactModel/objects).

Dokumentet er kontrollert mot lokale kjeldefiler. Det er ikkje evidens for deployment, aktivering eller test i org.
