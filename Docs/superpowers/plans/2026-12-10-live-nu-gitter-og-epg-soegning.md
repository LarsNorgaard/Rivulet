# Live TV "Now" grid and guide search — implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Live TV opens on a Norlys-style "Now" grid (3 channels per row) with tabs Now · TV guide · Search, where Search finds programmes in the loaded EPG and opens the existing programme menu (watch / record).

**Architecture:** Pure logic (now/next lookup, search matching, labels, channel groups) in `RivuletCore/LiveTV/`, unit-tested. A UIKit container `LiveNowContainerViewController` holds a tab row and three children: `LiveNowViewController` (grid), the existing SwiftUI `GuideLayoutView` hosted as a whole-page child, and `LiveGuideSearchViewController`. `LiveTVLayout` gains `.now`, the new default, with a one-time device-local migration.

**Tech Stack:** Swift 6, UIKit (tvOS 26), XCTest, String Catalog (`Rivulet/Localizable.xcstrings`).

**Spec:** `Docs/superpowers/specs/2026-12-10-live-nu-gitter-og-epg-soegning-design.md` (Danish). Read it first.

## Global Constraints

- tvOS only. Do not change `RivuletiOS/` or `RivuletMac/` except where Task 5 says so.
- Read the repo's `CLAUDE.md` before starting. UIKit for the new surfaces; no `UIHostingController` inside a cell; no `#if os(...)` under `RivuletCore/`.
- Every user-visible string: `String(localized: "<English>")` (or a `LocalizationValue` funnel) plus a Danish (`da`) translation added to `Rivulet/Localizable.xcstrings` (keep the JSON valid; same shape as neighbouring entries).
- Danish copy (verbatim): tab titles `Nu`, `TV-guide`, `Søg` (English keys `Now`, `TV Guide`, `Search`); next line `Næste: %@` (key `Next: %@`); `I dag` / `I morgen` (keys `Today` / `Tomorrow`); search note `Søger i programmer frem til %@` (key `Searching programmes through %@`); layout name `Nu` (key `live.layout.now`, defaultValue `Now`); now marker `Nu` (reuse the `Now` key).
- No arrow glyph before the next programme: the line reads `Næste: <title>`.
- Channel logos only, no programme artwork in the grid tiles.
- No local Swift toolchain on this host: nothing compiles or runs here. Re-read every change against the APIs it calls (grep the real signatures). Tests are written but run later; CI builds the app only.
- Commit after each task on branch `dv-tonemap`; do not push. Trailer exactly `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Short plain commit messages (public-repo style).

## Review Focus

1. A channel with no EPG at all → tile shows logo + channel name, no time/bar/next; never a crash or an empty tile. (Task 1 test `test_entry_withoutPrograms_hasNoCurrentOrNext`.)
2. A gap between programmes (now falls between two airings) → no current programme, `next` is the next one. (Task 1 test `test_entry_inGap_hasNextOnly`.)
3. The minute refresh must not move focus or rebuild cells: reconfigure items in place. (Task 3 step, checked in review.)
4. Search with Danish letters and mixed case (`JULEMAND`, `Ø`) matches; an ended programme never appears. (Task 1 tests.)
5. Back from the player returns to the grid with focus on the channel that was playing. (Task 3 step, checked on device.)

---

### Task 1: Pure now/next and search logic (RivuletCore)

**Files:**
- Create: `RivuletCore/LiveTV/LiveNowGuide.swift`
- Test: `RivuletTests/Unit/LiveTV/LiveNowGuideTests.swift`

**Interfaces — Produces:**
```swift
struct LiveNowEntry: Equatable {
    let channel: UnifiedChannel
    let current: UnifiedProgram?
    let next: UnifiedProgram?
    /// 0...1 through `current`, nil without one.
    let progress: Double?
}
enum LiveNowGuide {
    /// `programs` in any order; ignores `isEmptySlot` programmes.
    static func entry(for channel: UnifiedChannel, programs: [UnifiedProgram], now: Date) -> LiveNowEntry
}
struct LiveGuideSearchHit: Equatable {
    let channel: UnifiedChannel
    let program: UnifiedProgram
    let isOnNow: Bool
}
enum LiveGuideSearch {
    /// Case-insensitive substring match on `displayTitle` and `subtitle`; query trimmed,
    /// fewer than 2 characters → []. Only programmes with endTime > now. Sorted by startTime,
    /// then channel order in `channels`. At most `limit` hits.
    static func hits(for query: String, channels: [UnifiedChannel], epg: [String: [UnifiedProgram]],
                     now: Date, limit: Int = 200) -> [LiveGuideSearchHit]
    /// "Today" / "Tomorrow" (localized) or a short weekday + day + month in `locale`.
    static func dayLabel(for date: Date, now: Date, calendar: Calendar, locale: Locale) -> String
}
```
(Check `UnifiedChannel`/`UnifiedProgram` initialisers and `Equatable` conformance in `RivuletCore/LiveTV/LiveTVProvider.swift`; if they are not `Equatable`, compare by `id` in a hand-written `==`.)

- [ ] **Step 1: Write the tests** (`LiveNowGuideTests`, XCTest, fixed `now` and a UTC `Calendar`), named and asserting:
  - `test_entry_picksCurrentAndNext`: programmes 14:30–15:00, 15:00–15:50, now 14:45 → current is the first, next the second, progress 0.5.
  - `test_entry_inGap_hasNextOnly`: 14:00–14:30, 15:00–16:00, now 14:45 → current nil, next 15:00, progress nil.
  - `test_entry_withoutPrograms_hasNoCurrentOrNext` → current nil, next nil, progress nil.
  - `test_entry_ignoresEmptySlots`: an empty-slot programme covering now is skipped.
  - `test_search_isCaseInsensitive_andMatchesDanishLetters`: "JULEMAND" finds "Ludvig & Julemanden"; "ø" finds "Grønne hjerter".
  - `test_search_skipsEndedProgrammes_andSortsByStart`.
  - `test_search_matchesSubtitle` and `test_search_shortQuery_returnsNothing` ("j").
  - `test_search_marksOnNow`.
  - `test_dayLabel_todayTomorrowAndLater` (da_DK locale: later date contains the day number).
- [ ] **Step 2: Implement** `LiveNowGuide.swift` to the interfaces. `range(of:options: [.caseInsensitive])` for matching; `DateFormatter` with `setLocalizedDateFormatFromTemplate("EEEdMMM")` for later days.
- [ ] **Step 3: Re-read** against the real `UnifiedProgram` fields; add `Today`, `Tomorrow` with Danish to the catalog.
- [ ] **Step 4: Commit** `Add Live TV now/next and guide search logic`.

### Task 2: Shared channel groups for the guide and the Now grid

**Files:**
- Create: `RivuletCore/LiveTV/LiveChannelLineup.swift`
- Modify: `Rivulet/Views/LiveTV/GuideLayoutView.swift` (lines ~28–100: `sourceChannels`, `sourceTabs`, `groupTitles`, `tabTitles`, `channels`)
- Test: `RivuletTests/Unit/LiveTV/LiveChannelLineupTests.swift`; keep `GuideCategoryTabsTests` passing unchanged.

**Interfaces — Produces:**
```swift
/// The guide's channel list and category tabs, without SwiftUI state.
struct LiveChannelLineup {
    static let favouritesTab: String            // String(localized: "Favorites"), same key as today
    init(channels: [UnifiedChannel], sources: [LiveTVSourceInfo], sourceIdFilter: String?,
         favorites: ([UnifiedChannel]) -> [UnifiedChannel])
    var sourceChannels: [UnifiedChannel] { get }
    var groupTitles: [String] { get }           // exactly what GuideLayoutView.groupTitles returns today
    func channels(in group: String?) -> [UnifiedChannel]   // exactly GuideLayoutView.channels today; nil = all
    static func tabTitles(groups: [String], sourceNames: [String], hasFavorites: Bool) -> [String]
}
```
- [ ] **Step 1: Write tests**: `test_channels_nilGroup_isSourceChannels`, `test_channels_favourites_keepsUserOrder`, `test_channels_unknownGroup_fallsBackToAll`, `test_sourceFilter_limitsChannels`.
- [ ] **Step 2: Move the logic** out of `GuideLayoutView` into `LiveChannelLineup` verbatim (same rules, comments kept); `GuideLayoutView` builds one from `dataStore` and reads from it; `GuideLayoutView.tabTitles` and `GuideLayoutView.favouritesTab` stay as forwarding statics so existing callers/tests compile.
- [ ] **Step 3: Re-read** that the guide's behaviour is unchanged (no other edits to the file).
- [ ] **Step 4: Commit** `Share the guide's channel lineup`.

### Task 3: The Now grid (UIKit)

**Files:**
- Create: `Rivulet/Views/LiveTV/UIKit/LiveNowViewController.swift`, `Rivulet/Views/LiveTV/UIKit/LiveNowCell.swift`

**Interfaces — Consumes:** `LiveNowGuide.entry(for:programs:now:)`, `LiveChannelLineup`, `LiveTVDataStore.shared` (`channels`, `epg`, `sources`, `favorites(in:)`, `$channels`/`$epg` publishers), the channel-logo loading used by `LiveCardCell` / `UIImage+ChannelLogo.swift`.
**Produces:** `final class LiveNowViewController: UIViewController { init(sourceIdFilter: String?) }`.

- [ ] **Step 1: Cell.** `LiveNowCell`: rounded dark tile (16:9) with the channel logo centred (fallback: channel name in large text), focus = the repo's existing card focus treatment (look at `LiveCardCell`), below the tile: time range (`DateFormatter` `.short` time style, current locale, "14.45 – 15.20"), title (1 line), a 4 pt progress bar (green, `progress`), and `Næste: <title>` (secondary colour). No time/bar/next without `current`/`next`. `configure(with: LiveNowEntry)` must update labels in place (no new subviews).
- [ ] **Step 2: Grid.** Compositional layout, 3 columns, `MediaRowMetrics.rowLeading` margins and `tileGap` gaps (see CLAUDE.md "Content margin and tile grid"), vertical scroll, diffable data source keyed by channel id. A category button at the top-left (`UIButton` with `menu`, `showsMenuAsPrimaryAction = true`; titles from `LiveChannelLineup.groupTitles`, first item "All Channels" which already has a Danish translation) filters with `channels(in:)`.
- [ ] **Step 3: Live updates.** Rebuild entries when the store publishes and on a timer aligned to the next minute; apply with `reconfigureItems` (never `reloadData`/new snapshot of different ids when the channel set is unchanged), so focus never moves.
- [ ] **Step 4: Play.** Select → play the channel exactly as `LiveBrowseViewController` does (`play(_:)`, `presentPlayer`, corner mini player via `LiveMiniPlayerView` + `LiveTVSessionHandoff`, multiview, `onDismiss` refocusing the tile of the channel last on screen). Long press → `LiveProgramMenu.present(program: entry.current, channel:, from:, sourceFrame:, onWatch:, onMultiview:)` with the same long-press recognizer pattern as `LiveBrowseViewController` (UIKit context menus are dead on tvOS 26; see CLAUDE.md). Mirror Browse's Menu-press handling (`handleMenuBack`) if the container needs it.
- [ ] **Step 5: Re-read** focus code against CLAUDE.md "Focus Management" and "Remote Input" (focusable cells, so both transports work for free).
- [ ] **Step 6: Commit** `Add the Live TV Now grid`.

### Task 4: Guide search (UIKit)

**Files:**
- Create: `Rivulet/Views/LiveTV/UIKit/LiveGuideSearchViewController.swift`

**Interfaces — Consumes:** `LiveGuideSearch.hits(for:channels:epg:now:)`, `LiveGuideSearch.dayLabel(...)`, `LiveChannelLineup(…).sourceChannels`, `LiveProgramMenu.present(...)`, `LiveTVDataStore.shared.epgLoadedThrough`.
**Produces:** `final class LiveGuideSearchViewController: UIViewController { init(sourceIdFilter: String?, onWatch: @escaping (UnifiedChannel) -> Void) }`.

- [ ] **Step 1:** tvOS system search: `UISearchController(searchResultsController: results)` inside `UISearchContainerViewController`, embedded as a child; `searchResultsUpdater` debounced 250 ms; matching off the main actor (`Task.detached` with copies of channels/epg), cancel the previous task.
- [ ] **Step 2: Results** list (UICollectionView list layout): channel logo, `"<dayLabel> <HH.mm>"`, title, `S02E05`-style `episodeNumber` if present, a `Nu` marker when `isOnNow`. Footer note `Søger i programmer frem til <date>` from `epgLoadedThrough`.
- [ ] **Step 3:** Select → `LiveProgramMenu.present(program: hit.program, channel: hit.channel, from: self, sourceFrame: cellFrame, onWatch: onWatch)` (its existing sections give Watch for on-now and the source's record options).
- [ ] **Step 4:** Add strings (`Searching programmes through %@`) with Danish.
- [ ] **Step 5: Commit** `Add guide search to Live TV`.

### Task 5: Container, layout option and migration

**Files:**
- Create: `Rivulet/Views/LiveTV/UIKit/LiveNowContainerViewController.swift`
- Modify: `Rivulet/Views/LiveTV/LiveTVContainerView.swift` (enum `LiveTVLayout`, `body` switch, a bridge like `LiveBrowseBridge`), `Rivulet/Views/TVNavigation/UIKit/ShellSidebarViewController.swift:1303-1307` (layout menu), `Rivulet/Views/Settings/UIKit/SettingsPageModels.swift` (~556 and `cycleLiveTVLayout` ~853), app launch site where other one-time migrations run (find with `grep -rn "migrat" Rivulet/App* Rivulet/RivuletApp.swift`).
- Test: `RivuletTests/Unit/LiveTV/LiveTVLayoutMigrationTests.swift`

**Interfaces — Produces:**
```swift
enum LiveTVLayout { case guide = "Guide", browse = "Browse", now = "Now"; static let fallback: LiveTVLayout = .now }
enum LiveTVLayoutMigration {
    static let doneKey = "liveTVLayoutNowMigrated"   // device-local: NOT added to SyncCatalog
    /// Sets liveTVLayout to "Now" once per device; returns whether it changed anything.
    @discardableResult static func run(defaults: UserDefaults) -> Bool
}
```
- [ ] **Step 1: Tests**: `test_migration_setsNowOnce` (Guide → Now, flag set; second run with "Guide" set again leaves "Guide"), `test_migration_freshInstall_setsFlag`, `test_unknownRawValue_fallsBackToNow`.
- [ ] **Step 2: Container.** `LiveNowContainerViewController(sourceIdFilter:)`: a top tab row of three focusable buttons `Nu` · `TV-guide` · `Søg` (selected state visually marked; style like the guide's "All Channels" pill), below it the active child: `LiveNowViewController`, `UIHostingController(rootView: GuideLayoutView(sourceIdFilter:))` (a whole-page child, allowed), or `LiveGuideSearchViewController` whose `onWatch` plays like the grid. Always opens on Nu. Focus: Up from the top of a child reaches the tab row (add a `UIFocusGuide` if needed); selecting a tab moves focus into the child.
- [ ] **Step 3: Wire** `.now` in `LiveTVContainerView` (bridge with `.id(sourceIdFilter ?? "all")` like Browse), add `.now` with description `String(localized: "live.layout.now", defaultValue: "Now")` to the sidebar menu list and the Settings cycle.
- [ ] **Step 4: Migration** called once at launch (before the Live TV tab builds). iOS/Mac: `LiveLayout(rawValue:) ?? .browse` already tolerates "Now" and never writes it back; confirm by grep and leave them unchanged.
- [ ] **Step 5: Strings** (`Now`, `TV Guide`, `Search`, `live.layout.now`) with Danish; check `Search` does not already exist with another meaning (if it does, use key `live.tab.search`).
- [ ] **Step 6: Commit** `Open Live TV on the Now grid`.

### After the tasks (controller)

Pin nothing new (app-only change); bump `CURRENT_PROJECT_VERSION` to the next build, dispatch `build-your-own.yml`, fix compile errors, repack the IPA, install test on the Apple TV per the spec's "Test på enheden".
