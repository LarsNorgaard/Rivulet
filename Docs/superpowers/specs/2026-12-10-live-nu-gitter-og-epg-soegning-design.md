# Live-tv: "Nu"-gitter og søgning i EPG — design

Dato: 2026-12-10. Repo: Rivulet-forken, branch `dv-tonemap`. tvOS.

## Hvorfor

Brugeren ser live-tv fra Tvheadend (27 danske kanaler) i Rivulet og savner den oversigt, Norlys Play-appen har: én side, hvor man med ét blik ser, hvad der kører på alle kanaler lige nu. Rivulet åbner i dag i en programguide (tidslinje), som er god til at planlægge, men langsom til "hvad kører der nu?". Derudover vil brugeren kunne søge i EPG'en efter et program og optage det via Tvheadend.

## Mål

1. **"Nu"-gitter** som det første, man ser, når man åbner Live-tv.
   - 3 felter pr. række (som Norlys), lodret rulning, fokus med remoten.
   - Hvert felt: kanalens logo stort på en mørk flade (ingen programbilleder endnu), under feltet tidsrummet (`14.45 – 15.20`), titlen på programmet der kører nu, en fremdriftsbjælke for programmet, og en linje `Næste: <titel>` (ingen pil).
   - Valg af et felt starter kanalen i fuld skærm (samme vej som guiden starter en kanal i dag).
   - Felterne opdaterer sig selv, når et program slutter (titel, tid, bjælke, næste), uden at fokus springer.
   - Samme kanalrækkefølge, numre og kanalfilter ("Alle kanaler", favoritter, kilder) som guiden.
   - Kanaler uden EPG: logo + kanalnavn, ingen tid/bjælke/næste.
2. **Faner øverst: Nu · TV-guide · Søg.** TV-guide er den eksisterende tidslinje (`GuideLayoutView`) uændret. Valget huskes ikke: Live-tv åbner altid på Nu.
3. **Søg i EPG.**
   - tvOS' normale søgefelt (taste/diktere).
   - Matcher programtitler (og afsnitstitel, hvis den findes) i hele den indlæste EPG, ikke-skelnen mellem store/små bogstaver og danske tegn (æ/ø/å skal virke).
   - Resultater som liste: kanallogo, dag og tid (`I dag 20.00`, `I morgen 21.30`, `Lør 13. dec. 19.00`), titel, evt. `S02E05`. Sorteret efter starttid, kun programmer der ikke er slut. Programmer der kører nu markeres (fx "Nu").
   - Valg af et resultat åbner den eksisterende programmenu (`LiveProgramMenu.present(program:channel:from:sourceFrame:onWatch:)`), som allerede kan "Se" (kører nu) og optage via Tvheadend (enkelt program, serie, kun nye afsnit).

## Ikke-mål

- Ingen ændring i afspilleren: knappen "Kanaler" under afspilning beholder den smalle liste i siden.
- Ingen programbilleder og ingen live-miniaturer fra kanalerne (det ville kræve tuning af hver kanal).
- Ingen ændring af guiden, optagelsesmenuen eller Tvheadend-DVR-koden.
- Ingen Norlys-logo, -navn eller -farver: kun opbygningen (gitter, linjer) er inspirationen.
- Kun tvOS. iOS- og Mac-appen ændres ikke (privat fork; repoets paritetsregel fraviges bevidst).

## Anti-mål (fejl selv hvis det "virker")

- Fokus der hopper eller nulstilles, når felterne opdateres hvert minut.
- At den eksisterende indstilling `liveTVLayout` (Guide / Hvad kører nu) bryder for andre kilder (Plex, Jellyfin, M3U); se nedenfor.
- Langsom åbning: gitteret må ikke vente på hele EPG'en; vis felterne med det, der er indlæst, og fyld ud.
- Søgning der fryser UI'en på store EPG'er (27 kanaler × 8 døgn er ~10.000 programmer; filtrér væk fra main actor eller i små bidder).

## Sådan passer det ind (det besluttede)

- **Data:** `LiveTVDataStore.shared` — `channels`, `epg[channel.id]`, `getCurrentProgram(for:)`, favoritter og kildefilter som guiden bruger. EPG'en indlæses 24 t frem ved start og fyldes op til `epgMaxHoursAhead` (192 t) i bidder; søgningen søger i det, der er indlæst, og viser en lille note ("Søger i programmer frem til <dato>") ud fra `epgLoadedThrough`.
- **Logoer:** de eksisterende kanallogo-hjælpere (`UIImage+ChannelLogo.swift`, `LiveCardCell`'s logo-indlæsning).
- **Sprog:** al ny tekst i `Localizable.xcstrings` med dansk oversættelse (appen er på dansk).
- **Indstillingen `liveTVLayout`** (i dag Guide / "What's On"; synkes via iCloud og læses også af iOS/Mac gennem `LiveLayout` i `RivuletCore/LiveTV/LiveClient.swift`) *(Claudes valg)*:
  - Ny værdi `now` = Nu-gitteret med fanerne; den bliver `fallback` på tvOS.
  - Engangs-migrering kun på denne enhed: ved første start efter opdateringen sættes den gemte værdi til `now`, styret af et device-lokalt flag (ikke i `SyncCatalog`), så den aldrig kører igen og brugeren frit kan vælge Guide bagefter.
  - iOS/Mac: `LiveLayout` skal tåle den ukendte værdi `now` (læses som deres nuværende standard) og må aldrig skrive den om. Opdatér `SyncCatalogTests`/`SettingsUsageTelemetryTests` hvis de rammes.
  - `now` tilføjes i både sidebarens lange-tryk-menu (`ShellSidebarViewController`, i dag `[.browse, .guide]`) og indstillingsrækken (`SettingsPageModels` cycle).
- **Alle kilder** *(Claudes valg)*: Nu-gitteret virker for alle live-kilder (Plex, Jellyfin, Emby, M3U, Xtream, Tvheadend), ikke kun Tvheadend. Et felt starter kanalen ad præcis samme vej som "What's On" (`LiveBrowseViewController.play(_:)` / `presentPlayer`), så Plex' tune-håndtryk, "Start fra begyndelsen"-spørgsmålet, mini-afspilleren og multiview virker uændret. Optage-muligheder i programmenuen er dem, kilden allerede tilbyder.
- **Kildefilter** *(Claudes valg)*: én UIKit-container med fanerne Nu · TV-guide · Søg, der tager `sourceIdFilter` som i dag (`.id(sourceIdFilter ?? "all")`); alle tre faner, også søgningen, respekterer filteret.

## Overladt til builderen

- Præcis klasseopdeling. Fast: UIKit (repoets regel for primære flader; ingen SwiftUI og ingen `UIHostingController` i celler), logik der ikke er UI (søgematchning, "nu/næste"-opslag, dag/tid-formatering) i `RivuletCore/LiveTV/` uden `#if os(...)`, al brugertekst via `String(localized:)` / xcstrings.
- Præcise mål, afstande og fokuseffekt (følg Rivulets eksisterende kort/fokus-stil og tvOS-konventioner).
- Hvordan fanerne tegnes (fx et segment øverst som Rivulets "Alle kanaler"-knap).
- Enhedstests for søgematchning (æ/ø/å, store/små bogstaver, afsnitstitel), "næste program"-opslag og formatering af dag/tid.

## Test på enheden (efter build)

Åbn Live-tv → Nu-gitteret med 27 kanaler, logoer, tider, bjælker, "Næste:". Vælg et felt → kanalen starter. Fanen TV-guide → den eksisterende guide. Søg "julemand" → resultater fra flere kanaler og dage; vælg et fremtidigt → programmenuen med optag; optag → posten dukker op i Tvheadend (`/api/dvr/entry/grid_upcoming`).
