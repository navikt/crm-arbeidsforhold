# Tilgangsgrenser: avstemming av tidligere funn

**Avstemt:** 7. desember 2026. Statisk dokumentavstemming, ikke en ny
fullstendig sikkerhetsrevisjon eller orgverifisering.
[Originalfunnene](archive/2026-12-07/sikkerheitsfunn-tilgangskontroll.md)
fra 13. november er historikk. Detaljer håndteres internt.

## Endringer som allerede finnes

- HomeController har innlogget-bruker-kontroll i flere relevante metoder.
- `CommunityUtils.getUserRights` validerer innsendt bruker mot innlogget bruker.
- HomeControllerens avtaledelemetode er ikke lenger `@AuraEnabled`.
- Rolle-/capabilitytjeneste og flere utkast-/filvalideringskall finnes.
- Søknadsinnsending har status-/FLS-kontroller og nye prosesser,
  uten at dette i seg selv beviser full rolle-/Altinn-autorisasjon.

De gamle generelle funnene skal derfor ikke merkes uendret åpne.
Dette er heller ikke bevis for at alle metode-, data- eller filgrenser er lukket.

## Gjenstående verifisering og plan

| Tema                  | Nødvendig avgrenset kontroll                                        |
| --------------------- | ------------------------------------------------------------------- |
| Operativ autorisasjon | Hver aktuell serverhandling mot godkjent matrise, ikke bare paneler |
| Utkast og filer       | Faktisk produktkobling til serverbinding og hele livssyklusen       |
| Privat scope          | Inquiry, tråd, svar og filer uten gammel organisasjonsarv           |
| Effektiv tilgang      | Lisens/profil, CRUD/FLS, sharing og eksplisitte systemmodusgrenser  |
| Avhengighetsviewer    | Pakkeevidens for detalj/svar/nedlasting, ikke bare lokal liste      |
| Feil og logging       | Avslag kontra teknisk feil; ingen persondata eller suksessfallback  |

Se [gap-analysen](gap-analysis.md), [teststrategien](risks-and-testing.md)
og [verifiseringsrapporten](verifisering.md).
Nye tilgangs-/personvernendringer krever menneskelig review og godkjent skive.
Ingen misbruksdetaljer, persondata eller produksjonskontroller inngår her.
