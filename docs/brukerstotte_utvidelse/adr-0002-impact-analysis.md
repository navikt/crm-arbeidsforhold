# Historisk konsekvensanalyse av ADR-0002

**Avstemt:** 7. desember 2026.
Analysen fra 19./23. november er bevart i
[arkivet](archive/2026-12-07/adr-0002-impact-analysis.md).
Den statiske kryssrepoanalysen er **ikke kjørt på nytt** i dette arbeidet.

## Hva historikken fortsatt belyser

Delte Contact/Account-/PersonAccount-kontrakter, globale automatiseringer,
integrasjonspayloads, eierskap og pakkegrenser kan påvirkes av feil migrering.
Andre teams data og referansepakker må ikke endres uten eksplisitt
avhengighet, eiergodkjenning og regresjonsgrunnlag.

## Hva som er erstattet

Den godkjente kontaktmodellspesifikasjonen bruker egen domenekontakt,
forvaltet ACR, søknadsdeltakelse og separat kontaktpunkt.
Dette oppdraget endrer ikke User.ContactId, Person Account, KRR eller andre
repoers relasjons-/integrasjonskontrakter. ACR-Roles og PersonAccount-migrering
fra den gamle skissen er ikke ny implementeringsgate.

Se [godkjent kontaktgrunnlag](acr-email-handling.md),
[situasjonsanalyse](current-implementation.md) og
[beslutningsregister](open-questions.md).
Ny kryssrepo- eller migreringsendring må behandles som eget godkjent omfang.
