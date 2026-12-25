# Five Skies: handoff and working rules

Read this file first in any new session, whichever model you are. Then read `docs/TESTFLIGHT.md` and `relay/README.md` if the task touches them.

## Which model does what

The owner (Reef) switches models himself in the Claude app. Your job is to tell him when to switch.

**Opus does the build work.** Writing Swift, tests, workflows, fixing build and TestFlight failures, screens, wiring, mechanical checks.

**Fable does planning and review.** If you are Opus and the task reaches one of the checkpoints below, STOP, say plainly "This is a Fable checkpoint, please switch to Fable for this step", and say what Fable needs to decide. Do not push through it.

Fable checkpoints:
1. Any change to how Quran text is fetched, stored, parsed, split or displayed (files under `FiveSkies/Quran/`, `FiveSkies/Resources/Quran/`, `tools/fetch_quran_content.py`), and any new religious content source.
2. Reading or deciding on license terms (Quran Foundation, Tanzil, sunnah.com, Darussalam, adhan audio, anything new).
3. Planning a new phase or a large feature (Listen tab and audio, Hadith, duas, stories): Fable writes the plan and file ownership, Opus builds it.
4. Review before the first TestFlight build that goes to anyone other than Reef.
5. Review before App Store submission.
6. Anything hard to undo: ownership or entity questions, the name, registering domains or trademarks, making the repo public or private, spending money.
7. A build problem Opus has failed to fix twice.

If you are Fable and the remaining work is plain building, say "This is build work, switch to Opus" once the plan is written down here.

## Rules that must never be broken

- No Arabic literals and no typed scripture anywhere in code or tests. Quran text comes only from the files CI fetched from tanzil.net, stored verbatim. Never edit files in `FiveSkies/Resources/Quran/`.
- No religious text is typed from memory or generated. Every text has a named, licensed source and is shown exactly as published, with credit.
- Quran Foundation content never goes in this repository and is never bundled at build time. Offline copies only through Content Sync, refreshed at least every 7 days.
- Reef handles every key, password and secret himself. Never ask him to paste one into chat. For steps that need one, give him a double-click helper in `C:\Users\sheri\ClaudeWork\FiveSkies` that asks only for that one thing.
- Ask and wait for a clear yes before sending a message, posting, submitting a form, buying, deleting, or changing account settings. One yes covers one action.
- Anything free at launch stays free. Tips only, no ads.
- Writing style for anything Reef reads: bottom line first, plain words, short, no em dashes.

## How the build loop works (no Mac)

- Native SwiftUI, iOS 17+, XcodeGen (`project.yml`), bundle id `app.fiveskies.ios`, widget `app.fiveskies.ios.widgets`, App Group `group.app.fiveskies.ios`.
- Push to `main` runs `.github/workflows/ios.yml` on a cloud Mac: build, unit tests, UI tests. Screenshots are force-pushed to the `ci-screenshots` branch. Fetch that branch and look at the images before reporting anything as done.
- Add `[skip ci]` to commits that change no code.
- Parallel workers: strict file ownership per worker, workers do not run git, one commit and one push per round.
- The ten files shared with the widget target (listed in `project.yml`) must not gain UIKit or app-only references.
- TestFlight: manual workflow `.github/workflows/testflight.yml`, uses Xcode 26, needs four repository secrets that Reef adds.

## State on Nov 26, 2026

Done and passing on CI: Today (five skies), prayer times (adhan-swift), Qibla, alerts, Quran reader (Tanzil text, Amiri Quran font), search, bookmarks, tracker, Tasbih, Zakat, Hijri calendar, Ramadan, themes and wallpapers, share cards, mosques and halal (Apple Maps), memorize, widgets, tip jar, translations feature (built against the relay, tested only with fake data), relay (Cloudflare Worker, not deployed), TestFlight setup (never run), app icon.

Waiting on Reef:
- App contact email is fiveskiesapp@gmail.com (set Nov 27, 2026).
- Apple steps in `docs/TESTFLIGHT.md`, then run the TestFlight workflow.
- Sign up at dev-console.quran.foundation and community.islamic.network.
- Run `2_Deploy_Relay.bat` once Quran Foundation credentials exist.

Waiting on others: Darussalam reply (duas and prophet stories license, emailed Nov 26); sunnah.com API request posted Nov 27 as issue #4540 on sunnah-com/api. Not yet posted: Islamic Network adhan permission post (needs Reef to sign up on the forum). Apple: App Group, both App IDs and the App Store Connect record "Five Skies" exist (team M9443JJCHM); APPLE_TEAM_ID secret is set; the other three secrets wait on Reef creating the API key.

Next build work (Opus): add `FSRelayBaseURL` and `FSRelayAppKey` to the app's Info.plist via `project.yml` once the relay is up; fix the first TestFlight failures; Listen tab once credentials exist.

Not verified: Arabic rendering by a qualified reader (gate before launch); everything on a real device; translations against the live API; the name "Five Skies" (trademark, domain, App Store).

Blocked content with no acceptable source yet: prophet stories, Makkah and Madinah adhan recordings.

## Update Nov 27, 2026 (morning)

- Relay is live at https://five-skies-relay.sherif-d13.workers.dev (Cloudflare account of Steady Path, prelive Quran Foundation credentials). Real calls work. New QF apps use granular scopes (content.quran.read and so on), not "content"; the relay handles this.
- Prelive offers only 14 translations; the only English one is M.A.S. Abdel Haleem (id 85). The Clear Quran (131) and Saheeh International (20) are not in prelive. Production access needs Quran Foundation review. Choosing the default translation is a Fable checkpoint.
- Content Sync shape confirmed live: RESOURCE_CREATE mutation with snapshot_url `/api/v4/resources/snapshots/translations/<id>`.
- The app reads the relay address and key from build settings FS_RELAY_BASE_URL and FS_RELAY_APP_KEY (TestFlight workflow passes them; secret FS_RELAY_APP_KEY).
- All GitHub secrets are set. First TestFlight run (45987281910) failed at archive: "Your team has no devices". Fix in progress: register Reef's iPhone under Devices, then rerun. Compile under Xcode 26 is still unproven.
- Posted: sunnah.com issue #4540; Islamic Network adhan request https://community.islamic.network/d/365 (account fiveskies). Darussalam email sent Nov 26. All three await replies.
- QF scopes include content.hadith.read, so QF may be a second hadith source. Not checked.
- Nov 27, 06:15 ET: TestFlight run 45988541262 SUCCEEDED after registering Reef's iPhone as a device. Build 0.1.0 (2) uploaded with Xcode 26.3; archive and export both passed. Internal group "Owner" created with automatic distribution; Reef (sherif@steadypathcareers.com) invited. Next: Reef installs via the TestFlight app and reports what he sees on a real phone. To ship another build: Actions > TestFlight > Run workflow.

## Start here in a new chat (added Nov 27, 2026, 07:15 ET)

You are picking this up in a fresh chat with no memory of the earlier one. Read this file fully, then ROADMAP.md. Reef wants Opus to build and Fable to plan and review; the checkpoints near the top of this file say when to tell him to switch.

Working facts you will need:
- Repo: `sherifmehReefanni-sudo/Five-skies` (GitHub redirects the old lowercase name). Clone it, work on `main`, push with `git -c push.negotiate=true push origin main`. The repo is still PUBLIC; Reef wants it private later and must flip that himself (settings writes are blocked for us).
- Simulator build and tests run on every push (about 10 minutes, sometimes a queue). Watch with `gh run watch`, then `git fetch origin ci-screenshots` and LOOK at the screenshots before saying anything is done. Add `[skip ci]` for doc-only commits.
- TestFlight: `gh workflow run testflight.yml -R sherifmehReefanni-sudo/Five-skies --ref main`. It takes about 12 minutes, uploads the build, and Reef gets it automatically through the internal group "Owner". Build numbers come from the run number. The last good run was 45988541262 (build 0.1.0 (2)).
- You cannot read or set GitHub secrets or repo settings through the API here. All needed secrets already exist: APPLE_TEAM_ID, ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8_BASE64, FS_RELAY_APP_KEY.
- Relay: https://five-skies-relay.sherif-d13.workers.dev (health at /health). Source in `relay/`. To redeploy, Reef double-clicks `2_Deploy_Relay.bat` in `C:\Users\sheri\ClaudeWork\FiveSkies` on his PC and answers N to the credentials question. Keep the copy of `relay/src` in that folder in step with the repo before asking him to run it.
- Parallel workers: give each one strict file ownership, tell them not to run git, have each `touch /tmp/<name>.done` as its last action, then do one commit and one push yourself.
- Reef reads on his phone. Keep replies short, bottom line first, plain words, no em dashes. He handles keys and passwords himself. Ask before sending, posting, buying, deleting or changing account settings.

Reef's feedback after installing build 0.1.0 (2) on his iPhone (Nov 27):
- "Looks really well" and "operates really well". He likes every idea in ROADMAP.md.
- He wants creative screen transitions, for example a star crossing the sky when moving between screens.
- He wants the look and graphics sharpened further so it feels elite.

Checked by Reef on his iPhone (Nov 27, 07:15 ET):
- CONFIRMED: prayer times match his mosque and Pillars.
- CONFIRMED: Qibla points the same way as Pillars.
- CONFIRMED: a text downloaded through the relay and showed under the verses. He called it the transliteration, so it may have been the "Transliteration" entry and not Abdel Haleem. Either way the relay and Content Sync work from inside the app.
- UNVERIFIED: alerts. He said "I believe" one fired. Ask him to set one a few minutes ahead and confirm.

First tasks for Opus, in order:
1. Phase A0 in ROADMAP.md (transitions and visual polish).
2. Phase A rounds as listed there, one TestFlight build after each round.

Repo visibility (decided by Reef, Nov 27): stay PUBLIC for now because builds are free. Flip to private before outside testers or any public mention of the app; he does that himself in Settings. Until then, keep anything he would not want read out of the repo: no secrets, no personal details, no device IDs.

## Phase A0 status (Nov 27, 2026, Opus)

Done and passing CI (runs 45999376982 and 46001723719, commits 3f143f7 and f4eb5c5):
- Signature shooting star on Today (`FiveSkies/App/SignatureStar.swift`): plays on app open (and on return after 15+ minutes away), on prayer period change, and when a prayer is marked done. 8 second cooldown, never on tab changes, off with Reduce Motion and in fixed-phase screenshots. `-FSStarFrame <0..1>` freezes it for screenshots. It draws between the sky and the text.
- Tab arrival (`FiveSkies/App/TabArrival.swift`): 0.3 s fade and settle when a tab returns. No blur on purpose (cost on long lists).
- Sky: star dust, tinted stars with bloom and glints, faint galaxy band on deep night skies, bloom behind sun and moon, faint moon surface. `SkyLegibilityScrim` darkens the top of the Dhuhr and Asr skies on Today and Qibla only (white small text now about 6:1 or better), not wallpapers or share images.
- Glass: lit top edges on Today tiles and every `moreGlass` card, card shadow on the background only, star dust on More skies. Haptics: success on marking a prayer, light tap on the settings button.
- Rough spots fixed: Qibla "Finding your location" state (4 s, same as Today; `-FSQiblaLocating`), Listen preview screen (no scripture or reciter names), `widgets-large` screenshot, tracker legend says "Not marked".
- Nothing under `FiveSkies/Quran/` was touched (Fable checkpoint 1).

Not verified: the live star timing on a real phone (CI cannot time it; the frozen frames show the look). The star's middle passes behind the small "Now:" line; judge on device, the arc is `SignatureStarDrawing.point`.
TestFlight: Reef said yes at 08:13 ET; run 46005215756 succeeded, build 0.1.0 (3) uploaded with Phase A0. Next: Reef checks the star, tab fades and Qibla on his phone; then Phase A round 1 (A1, A2, A3).

## Phase A round 1 status (Nov 27, 2026, afternoon, Opus)

Passing CI (run 46035693325, commit c51d08b; CI now also compiles with Xcode 26 in job compile-xcode-26, so AlarmKit code is checked on every push).
- A1 Day view: `FiveSkies/DayView/`, opened by tapping the date on Today (`openDayView`). Extra times come from `DaySchedule` in `FiveSkies/Prayer/DayDefinitions.swift` (all school offsets live there). Settings `ishaEnd` and `hijriAdjustment` are on the day view itself.
- A2 Tracker 2: `FiveSkies/Tracker/` plus the rewritten `TrackerView.swift`. Pauses in UserDefaults "tracker.pauses". Choices made: a fully marked day inside a pause still counts; days before the first tracked day can be filled in from the week strip. `TrackerChipsView` sits above the Today tiles.
- A3 Alerts: window-end reminder, 64-notification cap, night alarm (`NightAlarmPlan`, `NightAlarmKit`; AlarmKit on iOS 26, time-sensitive notification otherwise, no entitlement added). `NSAlarmKitUsageDescription` added in project.yml. No Isha end control in Settings (it is on the day view).

Waiting on Reef:
- City name on the day view: `PlaceNameProvider.lookupsEnabled` is false because Apple's geocoder would receive the coordinate, and docs/privacy.html plus the location prompt say the location is never sent anywhere. If he wants city names, reword both, then flip the flag.
- A yes to run the TestFlight build for this round.
FABLE CHECKPOINT (A1) still open: the discouraged windows, Duha start and Isha end definitions need a scholar's sign-off before any tester other than Reef.
Not verified on a real phone: the night alarm on iOS 26, window-end reminders firing.
Next build work: Phase A round 2 (A4 to A8).

Note (Nov 27): App Store Connect warned on build 4 (ITMS-90725, not a failure): from April 2027 uploads need the iOS 27 SDK (Xcode 27). The TestFlight and compile-xcode-26 jobs now pick the newest Xcode 26 or later on the runner, so they move to Xcode 27 by themselves once GitHub installs it. Check before April 2027 that a run says Xcode 27.

## Phase A round 2 status (Nov 27, 2026, afternoon, Opus with six parallel builders)

Passing CI (run 46039149151, commit 0b67598; day card layout fix in 5910b2f).
- A4 Goals: `FiveSkies/Goals/` (GoalsView, GoalCreatorSheet, GoalProgress, GoalStore, DhikrLogStore). Tasbih shows a daily total, optional goal and a 7-day chart. "Fajr this month" counts days Fajr is marked (no on-time flag exists).
- A5 Day cards: `FiveSkies/DayCards/`, on Today above the tracker chips. FABLE CHECK: the builder hides fasting notes during Ramadan, on 1 Shawwal and on 10 to 13 Dhul Hijjah; Fable should confirm the rule and the wording ("Some choose to fast today").
- A6 Settings and backup: `FiveSkies/Trust/` (More tile "Settings and backup"). Greeting line on Today (name stays on device), backup to iCloud key-value storage under "fiveSkies.backup", feedback mail, mission page, what's new sheet at the app root. Restore asks the user to reopen the app.
  iCloud sync: DONE Nov 27, 13:25 ET with Reef's OK. Workflow `enable-icloud.yml` (tools/asc_enable_icloud.py) turned on ICLOUD for app.fiveskies.ios through the App Store Connect API (capabilities now APP_GROUPS, ICLOUD, IN_APP_PURCHASE), and the key-value entitlement is in FiveSkies/WidgetSupport/FiveSkies.entitlements. A signed Release archive in that run carried `com.apple.developer.ubiquity-kvstore-identifier`. Sync itself is not yet tested on a phone.
- A6 Timetable: `FiveSkies/Timetable/` (More tile "Timetable"), month or year, PDF export through the share sheet.
- A7 First run: `FiveSkies/Onboarding/`, gated by "onboarding.completed"; Today waits for it before asking for location. `-FSShowOnboarding` for screenshots.
- A8 Widgets: start and until times, live countdown, new "Today's times" Lock Screen widget. Rows now run Fajr to Fajr (after Isha they show the same day with Isha current).
Next: TestFlight for round 2 needs Reef's yes. Then Phase B planning is a Fable checkpoint (production access, default translation, audio terms).

## For Fable next (Reef is switching models, Nov 27 afternoon)

Phase A is built. TestFlight build 5 (round 2 plus iCloud) is not uploaded: Reef wants Fable to decide after its review whether to ship it.
Fable decisions, in order:
1. Review the school definitions in `FiveSkies/Prayer/DayDefinitions.swift` (after sunrise 15 min, before Dhuhr 5 min, before Maghrib 15 min, Duha between them, Isha ends at middle of night by default, `IshaEndRule`). Decide wording and defaults, and what a scholar must sign off before outside testers.
2. Review the day card rules in `FiveSkies/DayCards/DayCardRules.swift`: fasting notes hidden in Ramadan, 1 Shawwal and 10 to 13 Dhul Hijjah; wording "Some choose to fast today", "Some fast on days 13, 14 and 15"; Arafah and Eid by Umm al-Qura date with the user's adjustment.
3. City name on the day view (`PlaceNameProvider.lookupsEnabled` is false): needs a privacy wording decision with Reef.
4. Plan Phase B (ROADMAP): Quran Foundation production access, default translation, audio terms, Listen tab file ownership for Opus.
Open replies: Darussalam (no reply as of Nov 27 12:30), sunnah.com issue #4540 and Islamic Network d/365 (not checked this session; GitHub blocks that repo here and the forum fetch needs approval).

## Fable review (Nov 27, 2026, 14:00 ET)

Decisions on the "For Fable next" list:
1. School definitions: numbers left as they are (15, 5, 15, middle of night). Fable has no cited source for better numbers, so they stay UNVERIFIED. Added two notes on the day view (`DayDefinitions.discouragedNote`, `ishaEndNote`). The sign-off sheet is `docs/SCHOLAR_REVIEW.md`: 15 questions Reef takes to a scholar. Gate unchanged: no tester other than Reef until it is answered.
2. Day cards: two fixes made. (a) Fasting notes are now also hidden on 2 Shawwal and on 9 and 14 Dhul Hijjah, because the calculated date can be a day off and a fasting note must never land on a local Eid. (b) The white day card no longer says "days 13, 14 and 15" (13 Dhul Hijjah is a no-fasting day); it says "Some choose to fast today". Eid and Arafah cards now say "Calculated date. Your community may differ."
3. City name: waiting on Reef. Finding: the privacy page and the location prompt are already inaccurate, because "Mosques nearby" sends the location to Apple Maps and translations load through the relay. The wording must change before any outside tester whatever he picks. Options put to him: offline city list (Fable's pick), Apple's geocoder, or leave it off.
4. Phase B plan: `docs/PHASE_B_PLAN.md`. Key point: QF terms cap saved audio files at 1 week, so "download for offline" is a 7-day save unless QF grants more. Terms were seen through search excerpts only; reading the full page is still open.
Build 5: fine to ship to Reef only, once CI passes on this commit and he says yes.
Not done: sunnah.com #4540 and Islamic Network d/365 were not checked (page fetches need Reef's approval and timed out). Darussalam not checked.
Next: this is build work, switch to Opus for round B1 in `docs/PHASE_B_PLAN.md` and P1 once Reef answers the city name question.

## City name decision (Reef, Nov 27, 2026, 14:14 ET)

Reef chose the offline city list. Build work for Opus:
- Bundle a small city list (name, country code, latitude, longitude) and show the nearest city on the day view. No network call. Remove the CLGeocoder path from `FiveSkies/Location/PlaceNameProvider.swift` and the `lookupsEnabled` flag (replace, do not layer).
- Source: GeoNames "cities15000" (about 33,000 places). Fable's recollection is that GeoNames data is CC BY 4.0, which needs a credit line. UNVERIFIED: read the license on geonames.org before bundling, then add the credit to the "Sources and credits" page (P2 in docs/PHASE_B_PLAN.md). Fetch the file in CI with a script under `tools/`, like the Quran text; keep only the four fields.
- If the nearest city is far away (say over 50 km), show "Your location" instead of a wrong name.
- The location prompt and onboarding line can then stay true for prayer times. The privacy page still needs the P1 rewrite (Apple Maps for Mosques and halal, the relay, iCloud backup).
Reef also said yes to TestFlight build 5 (round 2, iCloud, Fable review fixes).

## Opus session, Nov 27 afternoon: city list, privacy page, round B1

Done and passing CI (run 46058474074, commit ef6023b; bar backing fix 04ba96b):
- Offline city names: `tools/fetch_cities.py` + `.github/workflows/fetch-cities.yml` fetched GeoNames cities15000 (CONFIRMED CC BY 4.0 on geonames.org/about.html) into `FiveSkies/Resources/Cities/` (34,247 rows, Latin names only, SOURCE.txt with license and changes). `CityIndex` finds the nearest city within 50 km, else "Your location". Geocoder and `lookupsEnabled` removed. GeoNames credit added to SourcesView.
- P1 privacy page rewritten and live (`docs/privacy.html`): Quran Foundation APIs named, relay on Cloudflare (no request logging, per-IP rate counting for one minute), recitations stream from QF audio servers, Apple Maps only for mosque and halal search, optional iCloud backup, feedback by mail, tips through Apple. Location prompt (project.yml) and `OnboardingGate.locationReason` now say "never sent to us. Apple Maps sees it only when you search for mosques or halal food."
- Round B1 (`FiveSkies/Listen/`): Audio (ListenPlayer, AVPlayerEngine, SimulatedEngine, lock screen, interruptions), Catalog (RelayListenCatalog with 1 hour memory cache, FakeListenCatalog), UI (ListenTabView, reciter picker, now playing bar, player sheet, credit line). Shared contracts in `FiveSkies/Listen/ListenModels.swift`. Background audio mode on. `-FSFakeListen` for tests.
- Relay: `resources/chapter_reciters` allowed, reciter and chapter_recitations answers cached 1 hour, Retry-After passed through on 429, relay's own 429 sends Retry-After 60. 23 relay tests pass. NOT DEPLOYED yet: the new `relay/src/index.js` was copied to `C:\Users\sheri\ClaudeWork\FiveSkies\relay\src` (the other relay files there already matched); Reef runs `2_Deploy_Relay.bat` and answers N. The Listen tab cannot load reciters from the live relay until then.
UNVERIFIED: audio host for relative URLs (assumed download.quranicaudio.com); real playback, lock screen controls and interruptions on a device; which reciters prelive lists.
Next: relay deploy, then a TestFlight build for B1 (needs Reef's yes). Then round B2 per docs/PHASE_B_PLAN.md (timings, 7 day save; the reader highlight hook is a Fable checkpoint).
TestFlight run 46064728004 (Reef's yes, 15:35 ET) succeeded: build 0.1.0 (6) with B1, city names and the new location wording.

## Reef's Listen and learning request (Nov 27, 15:51 ET), for Fable to plan

Reef confirmed recitation plays in the Listen tab on build 6. He wants:
1. Listen shows the Quran text while it plays, with the translation and the transliteration under each ayah, and a highlight that moves word by word (follow along).
2. Play modes instead of stopping at the end of each surah: stop at end of surah, continuous play into the next surah, and other options (Fable may suggest more creative ones).
3. Rethink the tabs: the Quran tab (text with meaning underneath) becomes the Memorize and learning section, an education piece with a guided "instructor" walk-through, audio for enunciation, and help learning faster, for example the most frequent words of the Quran (Reef recalls about 400 words; UNVERIFIED). Listen keeps the text for following along.
Fable checkpoints this touches: 1 (Quran text display and word splitting, highlight hook), 2 (source and license for word-by-word translation, transliteration and any frequent-word list or teaching content), 3 (plan and file ownership for a large feature, tab restructure).
Reef's choice (15:53 ET): fold item 2 (play modes) into Fable's plan too, then hand the plan back to Opus to build. Opus's suggested modes: stop at end of surah, continue to next surah, repeat a surah 1, 3, 7 times or always, play a range of surahs. The player already has `loopsSurah`, `loopRange` and `sleepsAtEndOfSurah` in `FiveSkies/Listen/Audio/ListenPlayer.swift`.

## Fable plan for Listen, Learn and new Muslims (Nov 27, 2026, 16:30 ET)

Plan: `docs/LEARN_LISTEN_PLAN.md`. Read it before building. Short version:
- Tabs become Today, Quran (reader plus player), Learn, Qibla, More. Listen folds into Quran.
- Follow along rules W1 to W8 are Fable checkpoint 1 rules: text never altered, word splitting by character class, and any ayah whose word count differs from the timings falls back to ayah-level highlight. Fable reviews the highlight hook and the fallback count before TestFlight.
- Play modes decided (section 3), including "Pause for prayer".
- New goal from Reef: friendly for converts and reverts. Section 5 (N1 to N7 can be built now; how-to-pray guides wait on a text source and a scholar).
- Dua handoff from Reef's study session (files `FIVE_SKIES_HANDOFF_Duas_Adhan_2026-11-27.md` and `five_skies_duas_2026-11-27.json` in his `ClaudeWork\FiveSkies` folder): reviewed in section 6. Do NOT commit or load the JSON. Only the five Quran duas ship now, by verse key. Hadith duas wait for sunnah.com. The two model-composed duas are dropped.
Next: this is build work, switch to Opus for round C1. Round B2 in docs/PHASE_B_PLAN.md is replaced by C1 (timings) and the 7 day save moves to after C1.

## Round C1 status (Nov 27, evening, Opus)

Passing CI (run for commit 9d7d171). Built: Listen folded into the Quran tab (reciter row, play buttons `quranPlay-N`, play bar in list and reader, player sheet with play modes), ListenPlayer play modes (PlayModes saved under "listen.playModes", queue resolver, ayah repeat, recite after me, loop ayahs, pause for prayer, resume spots under "listen.resume", timing aware currentAyah and currentWord), `PrayerArrivalMonitor` wired at the app root. Tabs: Today, Quran, Qibla, More.
Choices made by the builder, for Fable to confirm: "Repeat this surah 1 time" means play it twice; recite after me waits for the ayah's length at normal speed.
Not built yet: Timing builder (W2 splitter, W3 count check, W4 report) and the lead's highlight hook in SurahReaderView. They wait on `5_Probe_Prelive.bat` (in Reef's ClaudeWork\FiveSkies folder) to show which timings, word meanings and transliteration prelive offers. Without timings, the timing options are greyed out with a note.
No TestFlight for C1 yet: Fable reviews the highlight hook and the W4 fallback number first.

## Round C1 follow along: ready for FABLE review (Nov 27, 18:05 ET)

Passing CI (commit e03a174). Built: `FiveSkies/Listen/Timing/` (RelayTimingProvider, memory only, last 10 surahs; AyahWordSplitter W2; TimingAlignment W3; FollowAlongDebugReport W4) and the lead's hook in `FiveSkies/Quran/SurahReaderView.swift` (`FollowAlongAyahText`, `FollowAlongTimingsWatcher`). Diff to review: `git show e03a174 -- FiveSkies/Quran/SurahReaderView.swift`.
How the hook draws: the stored string (`SurahFollowAlong.text(forAyah:)`, equal to `Ayah.displayText`) becomes an AttributedString; the playing word's range gets a gold foreground colour; an ayah that lines up only at ayah level gets a faint gold card behind it. No string is built or joined, no animation, nothing announced to VoiceOver.
Deviation from the plan, for Fable to accept or reject: timings are fetched from `chapter_recitations/{id}/{chapter}?segments=true` when a surah plays and kept in memory only, not through Content Sync. Content Sync `chapter_recitations:{id}` does answer (RESOURCE_CREATE), so it can be used for the 7 day save later.

Prelive facts (probe through the relay, Nov 27 17:31 ET, CONFIRMED by counts): 4 reciters (ids 6, 7, 12, 173); every reciter has ayah and word timings, but only for surahs 1 and 2 (the other 112 answer 404 in prelive). Translations: 14, English only Abdel Haleem (85); Transliteration is translation id 57. Word by word through `verses/by_chapter` gives meaning for all words, transliteration and word audio for the 29 non-marker words of surah 1. Content Sync group `transliterations` does not exist (422); `word_by_word_translations:1` answers with nothing.

W4 number (computed: QF timed word positions per ayah from the relay, numbers only, vs our W2 split of the bundled Tanzil text in Python, same rules as the Swift splitter; both give 77,433 words for the whole text):
- reciter 6: 3 of 293 ayahs fall back (1.0%)
- reciter 7: 6 of 293 (2.0%)
- reciter 12: 2 of 293 (0.7%)
- reciter 173: 1 of 293 (0.3%)
Every fallback is in surah 2 (2:145, 2:181, 2:200, 2:212, 2:213, 2:214, 2:245, 2:249, 2:282); in each the timings name fewer words than our text has. Only surahs 1 and 2 could be checked in prelive, so the whole-Quran number waits for production access.
TestFlight for C1 waits on Fable's review of the hook and this number, per the plan.

## Fable review of round C1 follow along (Nov 27, 2026, 18:25 ET)

Verdict: the hook and the timing code are ACCEPTED. Reviewed `AyahWordSplitter`, `TimingAlignment` and the `SurahReaderView` diff in e03a174.
What passed: the stored string is never rebuilt (AttributedString from the same string, plain init, no markdown); colour runs begin and end at spaces, so no letter joins are cut; sign-only tokens ride with the word before; word level only when their word numbers are exactly 1 to our count; no typed Arabic in code or tests; no animation.
Deviation (timings from the regular endpoint, memory only): ACCEPTED. A memory-only copy is not an offline copy. Condition 2 below.
W4 number (0.3% to 2.0%, surahs 1 and 2 only): ACCEPTED for builds that go to Reef. Every fallback is "timings name fewer words", which is missing data on their side, and the fallback handles it.

Conditions, in order:
1. Before the C1 TestFlight build (Opus, one CI round): a UI test screenshot of the reader with one word highlighted, frozen (fake timings are numbers only; text is the bundled surah 1), plus the same ayah not highlighted. No screenshot shows the highlight today (`quran-playing.png` is the surah list), so how the gold word renders is UNVERIFIED. Compare the two: glyph shapes and positions must be the same, only the colour may differ. If shapes move, stop and come back to Fable.
2. Timing cache: drop an entry after 24 hours and never write timings to disk from this path. Saved-for-offline surahs get their timings through Content Sync (see the correction in docs/PHASE_B_PLAN.md).
3. Before any outside tester: (a) the W4 number for all 114 surahs per reciter, from production; (b) a stronger probe than counts: for each ayah compare, word by word, the letter count of Quran Foundation's word with ours (numbers only, nothing stored). Equal counts can hide two differences that cancel out; this catches it. Any ayah that fails goes on a fixed ayah-level list.
Optional: `FollowAlongAyahText` rebuilds every visible ayah on each player update; if scrolling stutters on a phone, observe only `currentAyah` and `currentWord`.

Good news from reading the Quran Foundation terms page: offline audio downloads with no time limit ARE allowed under five conditions. docs/PHASE_B_PLAN.md is corrected (new D1, D2 dropped).
Next: build work, switch to Opus: condition 1, then TestFlight (needs Reef's yes), then round C2 (Learn tab).

## Fable C1 conditions 1 and 2: done (Nov 27, 19:00 ET, Opus)

Commit fd7c80f, CI passing.
- Condition 1: new UI test `FollowAlongHighlightUITests` takes `reader-plain` and `reader-highlight` (surah 1, ayah 2, word 2 frozen with `-FSHighlightWord 1:2:2`, same drawing path as playback). Pixel comparison of the ayah card: glyph ink 2,826 vs 2,758 pixels at the same threshold, XOR 68 pixels, all at anti-aliased edges; the best alignment of the gold word against the plain one is a shift of 0 pixels. Only the colour changes (plus the faint gold card tint behind the current ayah, which changes the background the edges blend into). Shapes and positions are the same: CONFIRMED by measurement.
- Condition 2: `RelayTimingProvider` drops an entry after 24 hours (`maxAge`), memory only; unit test added.
Condition 3 (production W4 for all 114 surahs and the letter-count probe) stays open until production access.
Next: TestFlight for C1 needs Reef's yes.

TestFlight run 46086121329 (Reef yes, 19:06 ET) succeeded: build 0.1.0 (7) with round C1 (Quran and Listen merged, play modes, pause for prayer, follow along on surahs 1 and 2). Next: Reef checks it on his phone, then round C2 (Learn tab) per docs/LEARN_LISTEN_PLAN.md.

## Reef's ask (Nov 27, 19:49 ET): what else, and make it more intuitive. Opus's list for Fable to plan

Reef feels the reader is less intuitive than other Quran apps and wants more options and more reciters. Opus's view, from the build and from App Store listings of Quran.com, Tarteel, Quran Habit, Quranify, Al Quran (Greentech), Al-Islam (Nov 27):
Ease of use, no new content needed (Opus can build once planned):
U1. Ayah toolbar on tap (play from here, bookmark, copy, share, word by word, tafsir later) instead of the confirmation dialog.
U2. Tap a word: meaning, transliteration, and hear it (QF word audio; terms check L2).
U3. Player presets instead of many toggles: Listen, Memorize (repeat each ayah, hide text), Understand (meaning read after each ayah, transliteration on).
U4. Tapping the now playing bar jumps the reader to the playing ayah.
U5. One "Reading" settings sheet: Arabic size, translation, transliteration, word by word, background (sky or plain dark or sepia for long reading).
U6. Search Quran text and jump by reference ("2:255", page, juz), not only surah names.
U7. Continue reading and continue listening cards on Today.
U8. Memorize: hide text and peek, mark known (free; Tarteel charges for hidden verses mode).
Needs a source or license decision (Fable checkpoint 2):
C1. Mushaf page view (604 page Madani layout): page images or a QPC font set; license.
C2. Tafsir (QF offers tafsirs; which one, and terms).
C3. Tajweed colour-coded text (QF has a tajweed script; display change, checkpoint 1).
C4. More reciters: production access (prelive has 4). Competitors list about 40, 11 with word highlighting.
C5. Reading plans and khatm tracker (ours, no religious text) and translation "read like a book" mode.
Later or not now: voice search and recitation mistake detection (needs speech recognition we cannot vouch for; plan L6).

## Reef's reader requests (Nov 27, 19:47 ET): built (Opus)

Passing CI (commit 25c2642). Per plan rules W6, D6 and section 6 "Read aloud".
- Reader follows the recitation (`ReaderListenWatcher`, observes only currentAyah), Follow pill after a drag; "Play from this ayah" in the ayah dialog (`ayahPlayFrom`).
- Transliteration: own synced resource found by name in the translation catalog (prelive id 57), own folder and switch ("transliterationOn", off by default), excluded from the translation picker, shown above the translation with `TransliterationAttributionFooter`.
- Read the meaning after each ayah (`PlayModes.readsMeaning`): AVSpeechSynthesizer, English voice only, any Arabic scalar blocks speech, credit line stays on the bar. Meaning comes from the chosen translation through `TranslationMeaningProvider` (FiveSkies/Listen/ListenMeaningBridge.swift).
FABLE, for the next review: the drawing in FollowAlongAyahText is unchanged; the reader file changed around it (auto-scroll, dialog, transliteration line).
UNVERIFIED on a phone: speech with the screen locked; transliteration text from QF free of HTML tags.
Next: TestFlight build 8 needs Reef's yes. Then Fable plans the ease-of-use list above.

TestFlight run 46097792093 (Reef yes, 21:22 ET) succeeded: build 0.1.0 (8).

## Round E1 status (Nov 27, 2026, 22:40 ET, Opus)

Built per docs/READER_EASE_PLAN.md, four parallel builders plus lead wiring. CI green (commit 0e891a5 pending, e554ed7 passed).
- E1.1 Ayah toolbar replaces the dialog (`FiveSkies/Quran/Toolbar/`): Play from here, Bookmark, Share, More (Copy, Share as image, Mark as last read).
- E1.2 Find your way: Play on the surah header, playing bar opens the playing ayah (then the player), Previous and Next surah at the end, Go to on the Quran tab (2:255, names, page, juz; `FiveSkies/Quran/GoTo/`). `QuranNavigator` lets any screen open the reader.
- E1.3 One Reading sheet (`FiveSkies/Quran/ReadingSettings/`): Arabic size, show meaning, which translation, transliteration, Sky or Plain dark. `TranslationSettingsRow` and `ReaderTextSizeSheet` removed.
- E1.4 Continue card on Today (`FiveSkies/Today/ContinueStore.swift`, `ContinueCard.swift`) for the last reading or listening.
- E1.5 Meaning shows by default once a translation is downloaded.
Screenshots looked at: ayah-toolbar, goto-sheet, goto-reader, quran-text-size, reader-play-from, continue-card (new in 0e891a5).
Fixes on the way: Go to opens the reader after its sheet closes, and the reader scrolls a second time so far ayahs land on screen.
FollowAlongAyahText drawing unchanged.
UNVERIFIED on a phone: far Go to jumps in long surahs (2:255 passes on the simulator).
Next: TestFlight build 9 needs Reef's yes. Then round E2 (presets, Words sheet, search in the meaning).
TestFlight run 46106567589 (Reef yes, 23:06 ET) succeeded: build 0.1.0 (9), commit fb8e51a.

## Round E2 status and FABLE review request (Nov 28, 2026, 01:30 ET, Opus)

Built per docs/READER_EASE_PLAN.md round E2: three parallel builders plus lead. CI green (5051614; layout follow up e0667d7).
- E2.1 Quick start presets in the player (`FiveSkies/Listen/Presets/ListenPreset.swift`, top of `ListenPlayModesSection`): Listen, Understand (meaning read after each ayah, turns on meaning and transliteration in the reader), Memorize (each ayah 3 times, recite after me, `PlayModes.hidesAyahWhileWaiting`). Custom shows only when no preset matches; detailed controls unchanged below.
- E2.2 Words sheet (`FiveSkies/Quran/Words/`) from the toolbar's Words button. `verses/by_key/{s}:{a}?words=true&language=en&word_fields=location`; only position, char_type_name, audio_url, translation.text, transliteration.text are decoded, never an Arabic field. Our Arabic per word is `String(storedText.unicodeScalars[range])` with the W2 range on `ayah.displayText`, shown only when the W3 count matches; otherwise meanings only and "Word view is not available for this ayah". Word audio streams from https://audio.qurancdn.com/ (CONFIRMED in QF docs), nothing stored.
- E2.3 Search in the meaning from the Quran tab field ("Search surahs or meaning"), `FiveSkies/Translations/TranslationSearch.swift`, index folded once per translation.

FABLE, the one diff to review (lead, Memorize hide and peek): `FiveSkies/Quran/Memorize/MemorizeTurn.swift` (new) and the ayah row in `FiveSkies/Quran/SurahReaderView.swift` (`git diff f3b0599 e0667d7 -- FiveSkies/Quran/SurahReaderView.swift`).
- Hiding is `.opacity(0)` on `FollowAlongAyahText` and the transliteration line, plus an overlay card (Your turn, Peek, I know this) placed outside the ayah button. The stored string, `attributedText`, and the drawing path are untouched.
- The hidden ayah comes from a watcher: playing this surah, `hidesAyahWhileWaiting`, `isWaitingForListener`, `currentAyah`. Peek resets when the turn moves.
- While hidden, the card has a 180 pt minimum height and the ayah button is disabled and hidden from VoiceOver (its value carries the Arabic).
- "I know this" saves `sura:aya` keys in UserDefaults (`memorize.knownAyahs`), local only; a seal shows on known ayahs.
Screenshots looked at: memorize-turn, words-sheet, listen-player, listen-modes.
UNVERIFIED on a phone: word audio (prelive has it for surah 1 only), the live W3 match rate for words (prelive word lists are surah 1 complete only).
Next: Fable review of the diff above, then TestFlight build 10 needs Reef's yes, then round E3.

## Fable review of the round E2 Memorize diff (Nov 28, 2026, 01:10 ET)

Verdict: PASSES checkpoint 1. Reviewed `FiveSkies/Quran/Memorize/MemorizeTurn.swift`, `git diff f3b0599 e0667d7 -- FiveSkies/Quran/SurahReaderView.swift`, and the `memorize-turn` and `words-sheet` screenshots.
- Hiding is opacity plus a cover outside the button. The stored string, `attributedText` and `FollowAlongAyahText` are not touched. The cover hides the Arabic fully in the screenshot.
- VoiceOver: the ayah (whose value holds the Arabic) is hidden while covered; the cover is not. Correct.
- Words sheet: each word is a slice of the stored string by its W2 range; the three words shown match the ayah above them. Accepted.
Build 10 is fine to go to Reef. It still needs his yes.

Two fixes for round E3 (not blockers for build 10):
1. "I know this" cannot be undone. `KnownAyahsStore.forget` is never called. Add "Remove known mark" to the ayah toolbar's More menu, or make the Known button toggle.
2. There are now two stores for the same thing: `MemorizeProgressStore` (the old Memorize screen in More, in the backup list) and `KnownAyahsStore` ("memorize.knownAyahs", not in the backup list). When Memorize moves to Learn in E3, keep one store, carry the old marks over, and put it in the iCloud backup. Replace, do not layer.
To check on a phone: the card grows to 180 pt when hidden, so short ayahs may make the list jump when a turn starts.
TestFlight run 10 failed: Apple's limit on development certificates (each CI Mac made one). With Reef's yes (02:18 ET), `tools/asc_clean_dev_certs.py` now runs before each archive and revokes only development certificates named "Created via API" (first run revoked 10 of 10). TestFlight run 46120660373 succeeded: build 0.1.0 (11), commit 43f8beb, same app code as e0667d7. There is no build 10.

## Round E3 status (Nov 28, 2026, 04:10 ET, Opus)

Built per docs/READER_EASE_PLAN.md round E3: three parallel builders plus lead. CI green (af28c44), first compile.
- Learn tab: Today | Quran | Learn | Qibla | More (`FiveSkies/Learn/LearnTabView.swift`). Cards: Review, Start here, Memorize (moved from More, More tile removed), Common words, Reading plan.
- Fable fix 2 done: one store, `MemorizeProgressStore` (`FiveSkies/Learn/Memorize/`, key "memorizeProgress", in the iCloud backup). The E2 reader's "memorize.knownAyahs" marks migrate in once and the key is removed. `KnownAyahsStore` deleted.
- Fable fix 1 done: the Your turn cover's Known button toggles, and the toolbar's More menu shows "Remove known mark" on known ayahs.
- L3 Review (`FiveSkies/Learn/Review/`): marking known brings the ayah back the next day, then 3, 7, 14, 30, 30 days on each "I remembered it"; "Needs practice" goes back to tomorrow. No failure counts.
- L5 Start here (`FiveSkies/Learn/Path/`): surahs 1, 112, 113, 114, then 111 down to 103. The order after the first four is Opus's pick, UNVERIFIED. Learn opens the reader in the Memorize preset.
- L4 Common words (`FiveSkies/Learn/Words/`): counted on the device from the bundled text with the W2 splitter. Python mirror on the bundled files: 77,433 words, 20,718 written forms, top 100 = 29%.
- C5 Reading plan (`FiveSkies/Learn/ReadingPlan/`): 30, 60, 365 days or pages per day; portion = pages left / days left, so skipped days re-spread; keys "readingPlan." added to the backup prefixes.
Screenshots looked at: learn-tab, start-here, reading-plan, learn-review, review-card, common-words, common-word-detail, memorize.

Not built this round, and why:
- Duas from the Quran: needs the verse keys of handoff items 1, 3, 5, 8 and 14. Reading the dua JSON was blocked (the file must not be loaded), so FABLE or Reef should list the keys in this file; then it is a manifest of keys only.
- Tafsir: needs the English list from `resources/tafsirs` on prelive, which takes a probe on Reef's PC. Default tafsir stays a FABLE decision.

FABLE, decisions to look at in the next review (none blocks the build):
1. Common words count a word with an attached pause sign as its own form (2,730 such forms, per W2). Letters only would give 18,993 forms and 30% for the top 100.
2. Start here order after Al-Faatiha and the last three surahs.
3. Review schedule starts at 1 day on marking known, then 3, 7, 14, 30.
Next: TestFlight build 12 needs Reef's yes. Then round E4 (New to Islam).
TestFlight run 46123971921 (Reef yes, 03:02 ET) succeeded: build 0.1.0 (12), commit 55aa0cb, app code as af28c44. The certificate cleanup revoked 1 of 1.

## Fable decisions and inbox sweep (Nov 28, 2026, 10:00 ET)

Inbox sweep (Reef's main Gmail; the app inbox now forwards there):
- NOT an approval: an email from support@sunnahsource.org says the sunnah.com request (issue #4540) is approved and gives a login for sunnahsource.org. It is a different organisation from sunnah.com: a paid Islamic API reseller and app-building shop ("Hafiz Developers"), no terms, no privacy policy, no named sources for its hadith text, and Reef never signed up. Issue #4540 itself shows no reply. DECISION: do not use sunnahsource.org as a source for anything, do not log in to that account. Hadith content stays blocked until sunnah.com answers on the issue.
- Darussalam: no reply. Islamic Network d/365: no reply (page checked). Quran Foundation: nothing; the production request is still unsent.

Decisions on the round E3 questions:
1. Common words: count a word and the same word with a pause sign attached as ONE form. The counting key is the word token as stored, with its vowel marks, without any attached sign-only token. Do not strip vowel marks (that would merge different words). Show the percentage from that count. The example shown stays a slice of the stored text.
2. Start here order: 1, then 112, 113, 114, then shortest first by ayah count, ties by word count from the bundled text (expected: 108, 103, 110, 106, 111, 105, 109, 107, 104; Opus computes it, does not type it). Under the list: "A common place to start. Your teacher may use another order."
3. Review schedule (1, 3, 7, 14, 30 days): accepted.

Duas from the Quran, verse keys for the manifest (keys only; Arabic from the bundled text, meaning from the chosen translation, always the whole ayah): 28:24, 3:173, 2:201, 25:74, 17:24. Plain English titles for the rows: "For provision", "Relying on Allah", "Good in this life and the next", "For spouse and children", "For parents". On the scholar sheet before outside testers.

Quran Foundation production request, scope names for Reef (from relay/src/token.js): content.quran.read, content.translations.read, content.tafsirs.read, content.audio.read, content.metadata.read, content.sync.read. Draft text is in docs/READER_EASE_PLAN.md. Opus: confirm the privacy page address loads before Reef sends it.
Next: build work, switch to Opus: decisions 1 and 2, the duas manifest, then round E4 (New to Islam).

## Fable decisions done (Nov 28, 2026, 11:00 ET, Opus)

CI green (0c42e86). Screenshots looked at: quran-duas, start-here, common-words.
1. Common words count the word token as stored, without an attached sign-only token. Now 77,433 words in 18,993 forms; top 100 = 30% (on screen, matches the Python mirror).
2. Start here is computed: 1, 112, 113, 114, then 108, 103, 110, 106, 111, 105, 109, 107, 104. Fable's order, CONFIRMED by a unit test on the bundled text. 105 and 111 tie on ayahs (5) and words (23), so the last rule is "later surah first" (the path walks back from the end); that rule is Opus's. Teacher note added under the list.
3. Duas from the Quran in Learn (`FiveSkies/Learn/QuranDuas/`): the five keys and titles only; whole ayahs from the bundled text; meaning from the chosen translation with its credit. Added to docs/SCHOLAR_REVIEW.md section C (items 16 to 20).
4. Privacy page: "Site not found" is because GitHub Pages is OFF for the repo (`has_pages: false` from the GitHub API). The address in the draft is right once Pages serves `/docs` from `main`. Reef turns it on in the repo settings (his account setting); Opus then checks the page loads. The draft no longer claims offline downloads, and the privacy page now names word audio.
5. sunnahsource.org: not used anywhere.
Next: TestFlight build 13 needs Reef's yes. Round E4 started.
TestFlight run 46160178432 (Reef yes, 10:24 ET) succeeded: build 0.1.0 (13) from branch `release-13` at ee06e57, the version he approved (Fable decisions, no E4). The branch is a pointer only; delete it once a later build supersedes it.

## Round E4 status: New to Islam (Nov 28, 2026, 12:00 ET, Opus)

Built N1 to N7 from docs/LEARN_LISTEN_PLAN.md section 5, three parallel builders plus lead. CI green on 1c7396d (one rerun: `TodayUITests.testTappingATileMarksItAsPrayed` timed out once, then passed; it touches nothing E4 changed, so treat it as flaky).
- N1: one switch on the welcome page and in Settings ("Adhan and alerts", reached from Today's gear): `settings.newToIslam`.
- N2: with it on, plain labels ("Fajr, the dawn prayer") on Today and the alert rows, transliteration turned on, Start here first in Learn, "One prayer a day" as the default first goal (new `GoalKind.onePrayerDays`, counts days with any prayer marked).
- N3: `FiveSkies/Glossary/`, 40 plain meanings, glossary tile "Words used in the app" in More, popovers on Today's prayer name (only when New to Islam is on) and on every day view row.
- N4: obligatory rakah counts on the day view rows (`FiveSkies/DayView/RakahCount.swift`).
- N5: "If you are not sure, keep this and ask your mosque." on method and Asr; Match your mosque lists Fajr and Isha for every method at the user's place and selects on tap.
- N6: `settings.privateReminders`; alerts say "Reminder" / "You set this reminder.", night alarm "Alarm".
- N7: no "missed" anywhere in UI strings (grep).
- Every explanatory line of ours is on docs/SCHOLAR_REVIEW.md, sections D to F (items 21 to 65). Nothing goes to outside testers before those have answers.
- N8 and N9 stay blocked (no prayer steps, no wudu steps, no shahada text, no hadith).
Screenshots looked at: onboarding-1, settings-new-to-islam, match-mosque, glossary, day-view.
Next: TestFlight build 14 needs Reef's yes. Reef: turn on GitHub Pages, then Opus checks the privacy page before the Quran Foundation request.
TestFlight run 46165213466 (Reef yes, 11:26 ET) succeeded: build 0.1.0 (14), commit a60ff02, app code as 1c7396d (round E4).

## Done for Reef (Nov 28, 2026, 13:05 ET, Opus, with his go: "take care of all the things")

- GitHub Pages turned on in his browser (Settings > Pages: main, /docs). The privacy page is live and CONFIRMED loading: https://sherifmehreefanni-sudo.github.io/Five-skies/privacy.html
- Branch `release-13` deleted (build 14 replaced it).
- Quran Foundation production: NO request needed. The Developer Console (signed in as fiveskiesapp@gmail.com) shows the Five Skies server app with a production Client ID and, under Permissions > Production, GRANTED for content.quran.read, translations, tafsirs, audio, metadata, sync, and also content.hadith.read, content.answers.read and content.reflections.read. Requests tab: none sent. CONFIRMED by reading the console pages; the Credentials page was not opened, so no secret was seen.
- Next step is switching the relay to production. Helper written: `C:\Users\sheri\ClaudeWork\FiveSkies\7_Relay_Production.bat` (sets the production Client ID, asks Reef only for the production Client Secret straight into Cloudflare's prompt, flips `QF_ENV` to production with a backup of wrangler.toml, deploys, runs the relay test). After it passes, Opus changes `relay/wrangler.toml` in the repo to production and reruns the W4 count on all 114 surahs (Fable condition 3).
- FABLE, new fact for a decision: production grants `content.hadith.read` from Quran Foundation. That may be a hadith route that does not wait on sunnah.com. Check the terms and which collections and gradings it carries before any use.

## Reef's feedback on build 14 (Nov 28, 2026, 13:06 ET)

Reef (verbatim list): "Duas need a translation and transliteration. We need more duas. For the most common words when you click on it it should pronounce the word. When you click learn then start here it doesn't show the translation or transliteration. I would also like to include stories of the prophets." He has not been through everything yet.

Opus, built (CI pending):
- `TranslationStore.turnOnReadingAids()`: turns on show meaning and transliteration and, when no translation is chosen, downloads an English one (Saheeh International 20, then The Clear Quran 131, then Abdel Haleem 85, then any English). Used by Duas from the Quran (on open) and by Start here (Learn and Read).
- Duas rows show transliteration, then the meaning, with both credits.
- Common word sheet says the word on open (Quran Foundation word audio of its first example, only when that ayah lines up under W3) and has a "Hear it" button.

FABLE, two content decisions:
1. More duas. Pick further verse keys and plain English titles for "Duas from the Quran" (keys only, whole ayahs). Also decide whether Quran Foundation's `content.hadith.read` (granted in production) can carry hadith duas with their gradings, or whether that still waits on sunnah.com.
2. Stories of the prophets. Reef wants it. No typed text and no model-written narrative may ship, so it needs a source decision: for example a manifest of verse ranges per prophet (Quran text plus the chosen translation, keys only), a licensed book, or tafsir from Quran Foundation. Plan it like the other Learn items, with a scholar step if any of our own words are added.

## Relay on production (Nov 28, 2026, 13:35 ET)

First try failed with 401 at the token endpoint (wrong secret pasted). Reef rotated the production Client Secret in the Developer Console himself (Opus opened the page and stopped before the secret was shown) and reran `7_Relay_Production.bat`. Relay test: every check HTTP 200, 21 reciters listed (ids include 1 to 7, 19, 158 to 161), surah 1 audio from download.quranicaudio.com. CONFIRMED by the log. Repo `relay/wrangler.toml` now says production to match. The relay now reports the token endpoint status on auth failures (no secrets).
Builds already on phones use the relay, so build 14 gets production content without a new build.
CI green on 9801ccf (Reef's build 14 notes). Next: TestFlight build 15 needs Reef's yes; W4 counts on production for all 114 surahs and every reciter (Fable condition 3) by rerunning `6_Count_Timings.bat` (no input, about 25 minutes).
TestFlight run 46177164128 (Reef yes, 13:40 ET) succeeded: build 0.1.0 (15), commit 9ba0d5a, app code as 9801ccf (Reef's build 14 notes).

## For Fable next (Nov 28, 2026, 14:20 ET, Opus). Reef is switching models.

Read from "Fable decisions done" down. State: rounds E1 to E4 built; TestFlight build 15 (with Reef's build 14 notes) uploaded; the relay is on Quran Foundation production (21 reciters); the privacy page is live; no production request was needed. Builds 13 to 15 each had Reef's yes.

Decisions waiting for Fable, most useful first:
1. W4 on production (your condition 3): table in docs/W4_PRODUCTION.md. All 21 reciters have timings for all 114 surahs except reciter 168 (51 ayahs missing). 16 of 21 fall back on 1% or fewer ayahs; above 3%: reciter 1 AbdulBaset (Mujawwad) 10.2%, 161 Khalifah Taniji 5.9%, 4 al-Shatri 3.6%. Fallback is per ayah and already safe (ayah-level highlight). Decide: ship as is, hide word highlighting for those three, or look at why (Mujawwad repeats words). The letter-count probe from condition 3 was NOT done.
2. More duas (Reef asked): further verse keys and titles for "Duas from the Quran".
3. Hadith: production grants `content.hadith.read` from Quran Foundation. Decide whether it can carry hadith duas and the hadith screens (terms, collections, gradings), or whether hadith still waits on sunnah.com. sunnahsource.org stays unused.
4. Stories of the prophets (Reef asked): pick a source that needs no typed or model-written narrative (for example verse ranges per prophet, tafsir from Quran Foundation, or a licensed book), and plan it as a Learn item.
5. Scholar sheet: docs/SCHOLAR_REVIEW.md now has 65 items (sections A to F). Still no scholar named; nothing goes to outside testers before answers.
6. Tafsir (plan round E3): production grants tafsirs; pick the default English tafsir once Opus lists what `resources/tafsirs` returns.

Not decisions, just facts: CI flake `TodayUITests.testTappingATileMarksItAsPrayed` timed out once and passed on rerun. Reef has not been through every screen of build 14 yet and may send more notes.

## Fable decisions on "For Fable next" (Nov 28, 2026, 15:45 ET)

1. W4 on production: ACCEPTED, with one change. A highlight that drops from word to whole ayah one time in ten looks broken. Reciters above 3% fallback (ids 1, 161, 4 in docs/W4_PRODUCTION.md) use the ayah-level highlight for every ayah. Keep the ids in one small list with a comment pointing at the table. All other reciters stay word by word with the per-ayah fallback. In the reciter picker, mark the word-by-word reciters ("Word by word") so the difference is not a surprise. Still open before any outside tester: the letter-count probe (condition 3b), and a look at why reciter 1 mismatches.

2. More duas from the Quran. 22 more keys, each CHECKED by Fable against the bundled text (every one opens on the expected supplication). Keys and plain titles only; ranges show every ayah in the range, whole. Group them under these headings:
- Forgiveness: 7:23 "Asking forgiveness"; 23:118 "For forgiveness and mercy"; 3:16 "Forgive our sins"; 3:147 "Forgiveness and firm footing"; 2:286 "For ease and pardon"; 59:10 "For those who came before us"
- Guidance: 3:8 "Keep our hearts firm"; 18:10 "For mercy and right guidance"; 17:80 "A good way in and a good way out"
- Knowledge and ease: 20:114 "For more knowledge"; 20:25-28 "For an open heart and easy speech"; 26:83-85 "For wisdom and good company"
- Hardship: 21:83 "In illness"; 21:87 "In distress"; 2:250 "For patience"; plus the existing 3:173
- Family: 14:40 "To keep up the prayer, me and my children"; 14:41 "For me, my parents and the believers"; 21:89 "Not to be left alone"; plus the existing 25:74 and 17:24
- Gratitude and acceptance: 27:19 "To be grateful"; 2:127 "Accept this from us"; plus the existing 2:201 and 28:24
- Protection: 23:97-98 "From the whispers of devils"; 25:65 "From the Fire"
The manifest needs range support. Titles are Fable's words: add them to docs/SCHOLAR_REVIEW.md.

3. Hadith from Quran Foundation (`content.hadith.read`): NOT a route for hadith duas or hadith screens. From their docs (search excerpts; the page fetch was not approved, so UNVERIFIED in detail) the API returns hadiths LINKED TO AN AYAH, not a hadith by collection and number. So it cannot fetch "Bukhari 6369". Possible later use: a "Related hadith" row under an ayah, after Fable sees a real answer (which collections, which gradings, what credit) and reads the terms. Hadith duas and the Tahajjud flow still wait on sunnah.com. Do not call the endpoint from the app yet. Opus may run one probe on Reef's PC and paste the field names and collection names (no texts) here.

4. Stories of the prophets. Decision: build "Prophets in the Quran" in Learn now; a narrated book waits on Darussalam (no reply yet). No narrative of ours.
- Each prophet opens a list of passages; a passage opens the reader at that range with listening, meaning and (later) tafsir. The only words we add are the name and the reference.
- Name the screen "Prophets in the Quran", not "Stories of the Prophets": it is the Quran's own telling, and the title must not promise a storybook.
- Starter manifest (Fable's list; each range checked by finding the prophet's name inside it in the bundled text, except where the passage does not name him). Show names as "Musa (Moses)".
  Adam: 2:30-39, 7:11-25, 20:115-123
  Nuh (Noah): 11:25-49, 71:1-28
  Hud: 11:50-60
  Salih: 11:61-68
  Ibrahim (Abraham): 6:74-83, 21:51-70, 37:83-113, 14:35-41, 2:124-132
  Lut (Lot): 11:77-83
  Yusuf (Joseph): 12:1-111
  Shuayb: 11:84-95
  Ayyub (Job): 21:83-84, 38:41-44
  Yunus (Jonah): 21:87-88, 37:139-148
  Musa (Moses): 28:3-43, 20:9-98, 18:60-82
  Dawud (David): 38:17-26, 21:78-80
  Sulayman (Solomon): 27:15-44, 38:30-40
  Zakariyya and Yahya (Zechariah and John): 19:2-15, 3:37-41
  Maryam and Isa (Mary and Jesus): 19:16-36, 3:42-59
- Where a range starts or ends is a judgement. The whole list goes on the scholar sheet; under the list show "Passages chosen by the app. The Quran tells these stories in more places."
- Files: `FiveSkies/Learn/Prophets/` (manifest and views). One builder.

5. Scholar: see Fable's note to Reef. No change to the gate.

6. Tafsir default (English): pick from the live `resources/tafsirs` list by name, in this order: Ibn Kathir (abridged), then Ma'arif al-Qur'an, then the first English one listed. Fable's recollection is that Quran Foundation lists those two in English: UNVERIFIED, so match by name and never hard-code an id that the list does not return. Load one ayah's commentary on demand, show the tafsir's name and author as the API gives them, plain text only, nothing stored. Opus: paste the English names the list returns here.

Next: build work, switch to Opus: items 1, 2, 4, then 6. One TestFlight build after, with Reef's yes.

## Fable decisions built (Nov 28, 2026, 16:40 ET, Opus)

1. Reciters 1, 161 and 4 highlight by ayah throughout (`FiveSkies/Listen/Timing/ReciterHighlight.swift`, points at docs/W4_PRODUCTION.md). The picker shows "Word by word" on the 18 measured reciters.
   Why reciter 1 mismatches (from w4_counts.csv): in every one of its 634 mismatched ayahs Quran Foundation times FEWER words than the ayah has (400 by one word, 127 by two, the rest by more). So its timings skip words; it is not repetition. Same direction for 161 and 4.
2. Duas from the Quran: 27 entries under Fable's seven headings, ranges via `AyahRange` (`FiveSkies/Learn/AyahRange.swift`). Scholar sheet section G (items 66 to 87).
3. Hadith probe: NOT run. The relay only forwards listed paths and the hadith path is not on the list; adding it would let the app call it too. It needs either a temporary relay change or Reef's production secret on his PC. Left for Fable to choose.
4. Prophets in the Quran in Learn (`FiveSkies/Learn/Prophets/`), Fable's 15 entries and 30 passages, all in range of the bundled text. Scholar sheet section H (items 88 to 102).
6. Tafsir. English tafsirs listed by production `resources/tafsirs?language=en` (24 tafsirs in all languages), CONFIRMED by the probe on Reef's PC:
   - id 169: Ibn Kathir (Abridged), author Hafiz Ibn Kathir
   - id 168: Ma'arif al-Qur'an, author Mufti Muhammad Shafi
   - id 817: Tazkirul Quran (Maulana Wahiduddin Khan), author Maulana Wahid Uddin Khan
   The default picks Ibn Kathir (Abridged) by name, as ordered. Tafsir opens from the ayah toolbar's More menu; plain text, name and author as the API gives them, nothing stored (`FiveSkies/Quran/Tafsir/`).

Condition 3b, letter-count probe: DONE. All 6,236 ayahs compared word by word (letters per word, numbers only). 4 differ, all by word count (ours one more than theirs): 2:181, 8:6, 13:37, 37:130. No ayah has equal word counts with different letters. The four are on a fixed ayah-level list for every reciter (`ReciterHighlight.ayahLevelAyahs`); they already fail the W3 count check.
TestFlight run 46194318188 (Reef yes, 16:59 ET) succeeded: build 0.1.0 (16), commit 4407d02 (Fable decisions built, letter-count list).

## Reef's requests (Nov 28, 2026, 21:25 ET) and Fable's decisions (21:50 ET)

Reef asked for: English narration that is not robotic (a real voice or a real-sounding AI voice); translation and transliteration wherever Arabic shows (he does not see them under the verses in Learn); Sahih al-Bukhari and Sahih Muslim; stories of the prophets; Islamic lessons and history; stories of the sahaba; wudu and prayer how-tos. More changes are coming.

BUILD NOW (Opus):
R1. Meaning and transliteration everywhere. Rule: every place the app shows a Quran ayah in Arabic shows the transliteration and the meaning under it, with their credits. One shared view for "an ayah with its aids", used by the reader, Start here, Memorize (except while the text is hidden for recall), Duas from the Quran, Common words examples, Prophets in the Quran. Reef reports the Learn screens still show Arabic alone on build 16: find out why (not downloaded yet, or a screen that skips the aids) and fix the cause. Download the default English translation and the transliteration on first run, after the welcome, so the aids are there without the user finding a switch. The Reading sheet switches still turn them off.
R2. Voice, step 1 (no new source): when the app speaks English, pick the best English voice installed on the phone (premium, then enhanced, then default), not the default compact voice. If only the compact voice is installed, show one line in the Reading sheet telling the user they can download a better voice in iPhone Settings, with the path Apple documents (check Apple's docs through Context7; do not guess the path). Label the feature "Device voice".
R3. Voice, step 2, a REAL human voice (check, then build): Quran Foundation's audio host quranicaudio.com carries recitations where each ayah in Arabic is followed by the Saheeh International meaning read by a person (Ibrahim Walk), for example with AbdulBaset and with Abdullah Basfar (seen in search results: quranicaudio.com/quran/57 and /66). UNVERIFIED: whether the production API lists them (`resources/chapter_reciters`, `resources/recitations`), their audio addresses, and whether they have timings. Opus: probe and paste names and ids here. If they are available, add them as their own choice, "Arabic with English, read aloud", credited to the reciter, the reader and Saheeh International, streamed from the QF host like any other recitation (terms: stream, credit, no rehosting). They follow by surah only if there are no timings. This replaces the device voice for people who want the meaning spoken.
R4. Hadith probe: not needed now. Leave the relay list as it is.

NOT NOW, and why:
- An AI-generated voice reading the translation. The translations are copyrighted works; turning one into audio and hosting it needs the translator's permission, and hosting audio is a running cost. Revisit only with written permission and a budget (checkpoints 2 and 6).
- The complete Sahih al-Bukhari and Sahih Muslim. sunnah.com's About page (read by Fable through a fetched summary, Nov 28) forbids scraping and mass reproduction of whole books; whole collections come only through their API, and issue #4540 has no reply. Reef may post a follow-up (Fable drafts, Reef approves).
- The same page PERMITS reproducing individual hadith or selections for a teaching purpose. That may open a small, chosen set (the words said in prayer, the hadith duas, the Tahajjud steps), each copied from its sunnah.com page by reference, shown as published with the reference and grading. Open risk Fable cannot settle: the English translations have their own translators and the page does not name them or their terms. FABLE decides the set and the fetch method after Reef answers the question below. Nothing is fetched yet.

WAITING ON REEF (one decision): today's rule says no religious text written by us ships. Wudu and prayer how-tos, stories of the prophets as a narrative, lessons, history and stories of the sahaba all need text. The routes are (1) a licensed book (Darussalam: no reply yet), (2) text written for the app, every sentence tied to a verse or a hadith reference, and read by the imam before it ships, (3) links out to named free courses. Fable's recommendation: route 2 for wudu and prayer first, route 1 follow-up for the prophets, route 3 for the sahaba, lessons and history until a source exists. Route 2 changes the rule to "no religious text ships unreviewed", which is Reef's call.
Order Fable recommends: R1, R2, R3, then wudu and prayer, then selected hadith, then the prophets narrative, then sahaba, lessons and history. The review queue (over 100 items, no answers yet) is the limit, not the building.

## R1 to R4 done (Nov 28, 2026, 22:10 ET, Opus)

CI green on 79444d7.
R1. Why Learn showed Arabic alone on build 16 (CONFIRMED by reading the code and by the probe): Memorize practice, the Review card and the Prophets passage previews drew the Arabic with no aids at all. The data side is fine on production: the probe on Reef's PC (`10_Probe_Voices.bat`) shows `resources/translations` with 146 entries, English including Saheeh International (20), Abdel Haleem (85), Usmani (84), Pickthall (19), Yusuf Ali (22), Maududi (95), Hilali and Khan (203), and Transliteration (57); Content Sync starts with HTTP 200 for 20, 85 and 57. The Clear Quran (131) is not in the English list.
Fix: one shared view, `FiveSkies/Translations/AyahAidsView.swift` (`AyahAidsView`, `QuranAyahWithAids`, `AyahAidsCredits`), used by the reader, Duas from the Quran, Prophets previews, Memorize practice (hidden with the text), the Review card and the common word example. `turnOnReadingAids` now loads device copies first, then picks or downloads a translation (Saheeh International first), and waits for the transliteration. After the welcome it runs once (`readingAids.setupDone`), retried on later launches until it has run online; never in test launches. Reading sheet switches still turn the aids off.
R2. Device voice: the meaning is read with the best English voice installed (premium, then enhanced, then default; novelty and Personal Voice voices left out; the listener's English dialect breaks ties). If only the compact voice is installed, the Reading sheet shows "Device voice" with: "For a more natural voice, download an Enhanced or Premium English voice in Settings > Accessibility > Spoken Content > Voices." Path from Apple's support article "Adjust voice and speed for VoiceOver and Speak Screen" (Context7 had the Apple support library but not this page; found through web search on support.apple.com).
R3. NOT AVAILABLE through the API. Production `resources/recitations` lists 12 recitations (ids 1 to 12: AbdulBaset Mujawwad and Murattal, Sudais, Shatri, Rifai, Husary, Husary Muallim, Afasy, Minshawi Mujawwad and Murattal, Shuraym, Tablawi) and `resources/chapter_reciters` lists 21 (ids 1 to 7, 9, 10, 12, 13, 19, 158 to 161, 168, 173 to 176). None is an English read-aloud (no Ibrahim Walk, no Saheeh International audio). Nothing built. FABLE: the quranicaudio.com pages exist but are not offered through the API we are licensed to use; whether linking to those files directly is allowed is a terms question.
R4. Relay list unchanged. No hadith probe.
Next: TestFlight build 17 needs Reef's yes.
TestFlight run 46227482443 (Reef yes, 00:03 ET Nov 29) succeeded: build 0.1.0 (17), commit feeaca1, app code as 79444d7 (R1 aids everywhere, R2 device voice).

## One outside tester (Nov 29, 2026, 01:15 ET, Opus)
- Reef made an exception to the tester gate (no outside testers before scholar answers) for one person he trusts. Name and email stay out of this repo.
- TestFlight external group "Family testers": 1 tester, build 17 (0.1.0) submitted for Beta App Review with Reef's yes. Status: Waiting for Review. She gets the invite by email once Apple approves.
- Test Information is filled in (description, feedback email, privacy URL, contact). Sign-in required is off: the app has no login.
- The gate still holds for everyone else. Adding a later build to this group may go back through Apple review; ask Reef first each time.

## sunnah.com API access granted (Nov 30, 2026, 22:15 ET, Opus)
- CONFIRMED from the GitHub notification: on issue #4540 (sunnah-com/api), Ibrahim Khan of sunnah.com commented "Generated an API key and sent it to your email!" and closed the issue as completed (Nov 30, 21:45 ET). This is the real sunnah.com, unlike the sunnahsource.org email earlier.
- The key email itself was not in the inbox Opus can read; it likely went to the address on the request. Reef keeps the key. It never goes in this repo or in chat. If approved, it goes into the relay as a secret through a double-click helper.
- Nothing built, nothing called. Hadith stays under WAITING ON REEF and Fable's hold.
- FABLE, for a decision: sunnah.com access removes the "issue #4540 has no reply" blocker in lines on full collections and selected hadith. Still open: sunnah.com API terms (attribution, caching, offline copies, rate limits), which collections and gradings the key covers, and English translator credits. Suggest Opus reads the terms and runs one probe on Reef's PC (field names and collection list only, no texts) before any build.

## Fable plan for hadith through sunnah.com (Nov 30, 2026, 22:40 ET)

Checked by Fable: a GitHub notification for the sunnah-com/api thread is in Reef's inbox (sender notifications@github.com), which matches Opus's report. The key email itself is NOT in the inbox Fable can read. Before anything else Reef finds it and checks the sender is sunnah.com, not sunnahsource.org.

What we promised in issue #4540 (read back from the issue; these are now our terms until sunnah.com says otherwise):
- hadith shown exactly as sunnah.com provides them; the grade and a link back to sunnah.com on every hadith; credit to sunnah.com in the app
- responses cached on the device to keep calls low
- at most 2 requests a second and 5,000 a day
No separate API terms page was found. If the key email states conditions, they override this section: Reef reads them out (not the key) and Fable adjusts.

Decisions:
H1. The key lives only in the relay as a secret (`SUNNAH_API_KEY`), set by Reef through a double-click helper that asks for that one value. Never in the app, the repo or chat.
H2. The relay gets a second, separate route for sunnah.com with its own allow list: the collection list, one collection, its books, a book's chapters, a book's hadiths (paged), and one hadith by collection and number. GET only. Nothing else.
H3. The 5,000 a day limit is for ALL users together. The relay must protect it: cache answers at the edge (start at 7 days; hadith text does not change often), count calls to sunnah.com per day, and above 4,000 answer from cache only and tell the app "try again later". The app also keeps what a user opened on the device. No prefetching of whole books, no bulk download, no hadith text in the repo.
H4. First scope: Sahih al-Bukhari and Sahih Muslim only (Reef's ask). Browse book, then chapter, then hadith; open one by reference. No search until Fable sees whether the API offers one.
H5. Every hadith shows, unchanged: the Arabic, the English as given, the reference, the grade when the API gives one (with the grader's name if given), "From sunnah.com", and a link to its sunnah.com page. Nothing is trimmed, merged or reworded. If a field is missing we show nothing in its place.
H6. Meaning and transliteration rule (R1) does NOT extend to hadith: sunnah.com gives no transliteration, and we do not make one.
H7. Hadith duas (the seven references in the dua handoff) and the Tahajjud steps come AFTER the browser works, each fetched by reference. Their titles go on the scholar sheet.
H8. Home for it: a "Hadith" card in Learn. Not a sixth tab.
H9. sunnahsource.org stays unused.

Order for Opus:
1. Probe on Reef's PC once the key is in the relay: the collection list, the field names of one hadith answer, whether a translator or grader field exists, and any rate-limit headers. Paste names only here, no hadith text. Check the live API reference (sunnah.stoplight.io) for the exact paths; do not guess them.
2. Fable looks at the probe result, then confirms H4 and H5 or changes them.
3. Build: relay route and tests, then `FiveSkies/Hadith/` (client, models, browser views, device cache). Fake data in tests, no hadith text typed.
4. Privacy page: add sunnah.com as a second content source reached through the relay. Sources and credits page: add sunnah.com.

Also decided, on R3 (the read-aloud English recitations): the Quran Foundation terms treat recordings on quranicaudio.com as their content whether or not they come through the API, with the same rules (stream, credit the reciter and Quran Foundation, no rehosting, nothing kept past a week unless the user downloads). So streaming those files directly is allowed in principle. Opus may add "Arabic with English, read aloud" only if the file addresses come from the site's own published listing, not from a guessed pattern. Lower priority than hadith.

## Hadith probe result (Nov 30, 2026, 22:40 ET, Opus). FABLE CHECKPOINT: confirm H4 and H5 before any build.
Done: H1 and order item 1. Not built: relay route, Hadith screens, hadith duas. sunnahsource.org not used.

Key (H1)
- `SUNNAH_API_KEY` saved to the relay through `11_Sunnah_Key.bat` (Cloudflare's own hidden prompt). Relay secret names now: QF_CLIENT_ID, QF_CLIENT_SECRET, APP_KEY, SUNNAH_API_KEY. Relay code unchanged.
- Caution: the first probe run was refused (HTTP 403, Forbidden). The second, with a right-click paste, worked (40 characters, letters and digits). The relay copy was pasted the first way, so it may be bad. It cannot be read back. Reef reruns `11_Sunnah_Key.bat` with a right-click paste before the relay route is tested.

Paths: CONFIRMED from sunnah.com's own `spec.v1.yml` in github.com/sunnah-com/api (commit 8fdbe7a, Oct 19, 2026) and by the probe. sunnah.stoplight.io did not load for Opus (script page). Base `https://api.sunnah.com/v1`, header `X-API-Key`, paging `limit` (max 100, default 50) and `page`.
- `/collections`, `/collections/{name}`, `/collections/{name}/books`, `/collections/{name}/books/{bookNumber}`, `/collections/{name}/books/{bookNumber}/chapters`, `/collections/{name}/books/{bookNumber}/chapters/{chapterId}`, `/collections/{name}/books/{bookNumber}/hadiths`, `/collections/{name}/hadiths/{hadithNumber}`
- Also: `/hadiths`, `/hadiths/{urn}`, `/hadiths/urns`, `/hadiths/refs` (several `collection:number` refs in one call: useful for H7), `/hadiths/random`.
- NO search endpoint.

Collections: 27. Bukhari (`bukhari`): 7291 total, 7277 available, 97 books. Muslim (`muslim`): 7470 total, 7459 available, 57 books. 9 collections show 0 available (darimi, ibnkhuzayma, ibnhibban, hakim, abdurrazzaq, ibnabishayba, daraqutni, bayhaqi, nasaikubra). `hasBooks` and `hasChapters` are the strings "yes" or "no". `hisn` (Hisn al-Muslim, 268) and `nawawi40` (42) exist, no books.

Field names (no values)
- Collection: name, hasBooks, hasChapters, totalHadith, totalAvailableHadith, collection[] {lang, title, shortIntro}
- Book: bookNumber (string), book[] {lang, name}, hadithStartNumber, hadithEndNumber, numberOfHadith
- Chapter: bookNumber, chapterId, chapter[] {lang, chapterNumber, chapterTitle, intro (text or null), ending (null so far)}
- Hadith: collection, bookNumber, chapterId, hadithNumber (string), hadith[] {lang, chapterNumber, chapterTitle, urn (int), body, grades[] {grade, graded_by}}
- Lists: data[], total, limit, previous, next.
- Languages per hadith: `en` and `ar`, each with its own body, chapter title, urn and grades.

Translator and grader (for H5)
- NO translator field and no credit or source field anywhere. The English carries no translator name.
- Grades: Bukhari 1 and Muslim 1: English grade "Sahih" with `graded_by` null; Arabic grade present with `graded_by` empty. Abu Dawud 1: English grade "Hasan Sahih" with `graded_by` "Al-Albani", Arabic grade and grader name also present. So the grader is given for the Sunan, not for Bukhari and Muslim.
- `body` is HTML, not plain text: sunnah.com's own `text_transform.py` builds it with `<p>` and similar tags and puts a symbol in place of "PBUH". UNVERIFIED on live data: the probe logged lengths only.

Rate limits: NO rate-limit headers and no cache headers. The API runs on Amazon API Gateway, and only request IDs come back. Our promise in issue #4540 (2 a second, 5,000 a day) stays the limit, and H3 stands.

For Fable to decide
1. H5 with no translator field: show "From sunnah.com" and the link only, or ask sunnah.com for the English translator credit first?
2. H5 grade line: Bukhari and Muslim give "Sahih" with no grader. Show "Grade: Sahih" with no name, or the Arabic grade too?
3. Body is HTML: render the tags as styling (bold, paragraphs) with nothing removed, or strip the tags? Either way, the words stay unchanged.
4. Chapter `intro` text: show it as published, or leave it out?
5. No search: H4 as written (browse, open by reference) needs no change.

## Fable decisions on the hadith probe (Nov 30, 2026, 23:00 ET). H4 and H5 confirmed with the changes below; build may start.

Answers to the five questions:
1. English credit. Show "From sunnah.com" and the link, plus the line "English as published by sunnah.com". Do NOT name a translator: the API gives none, and a name from memory is exactly what our rules forbid. Not a blocker. Fable will draft a short thank-you on issue #4540 that asks who to credit for the English; Reef approves before it is posted.
2. Grade line. Show what the API gives and nothing more. With a grader: "Grade: Hasan Sahih (Al-Albani)". Without one (Bukhari and Muslim): "Grade: Sahih". Never add a grader's name ourselves. The Arabic grade, when the API gives one, goes as a small line under the Arabic text, as given. If there is no grade at all, show no grade line.
3. HTML body. Render it, do not strip it blindly, and never use a web view. Write a small parser with a fixed allow list: paragraph and line break become paragraph breaks; bold and italic become styling; every other tag is dropped but its text is KEPT, in order; links keep their words and lose the address; entities are decoded. No script, style or image is ever interpreted. The words, their order and the honorific symbol stay exactly as sent. First step before coding the list: run the probe once more over about 200 hadith from Bukhari and Muslim and log the TAG NAMES and class names only (no text), and paste them here, so the allow list is made from real data. If a tag appears that carries meaning the list would lose (a table, a footnote), stop and ask Fable.
4. Chapter intro. Show it as published, under the chapter title, with the same parser. It is part of the collection, not ours.
5. No search. H4 stands: browse by book and chapter, and "Go to number" inside a collection. Where a number is missing (totalAvailableHadith is lower than the total), say "This hadith is not available from sunnah.com", never a blank screen.

Further rules for the build:
H10. Lists use the book route with limit 100, one relay call per page, cached 7 days at the relay (H3). The app never walks a whole collection on its own; it fetches only the page the user opens.
H11. Device copy: keep what the user opened for 30 days, cap the store at a modest size (Opus picks, about 20 MB), oldest out first. A bookmark keeps a hadith until the user removes it.
H12. Display order per hadith: reference and chapter title, Arabic body, Arabic grade line if any, English body, grade line, "English as published by sunnah.com", "From sunnah.com" with the link. Arabic uses a plain Arabic text font, not the Quran font, so nobody mistakes hadith for Quran.
H13. The relay key may be bad (first paste was refused). Reef reruns `11_Sunnah_Key.bat` with a right-click paste BEFORE the relay route is tested.
H14. Scope after Bukhari and Muslim work: add the collections `hisn` (Hisn al-Muslim, 268 entries) and `nawawi40` (42) through the same browser. `hisn` is the duas and adhkar source we were waiting on Darussalam for; it now comes through the API we are approved to use, shown as published. That unblocks a Duas and adhkar card in Learn and, later, the words said in prayer for the how-to guide. Titles and grouping of ours still go on the scholar sheet. The other Sunan collections can follow once these four are solid.
H15. Hadith duas (H7): use `/hadiths/refs` to fetch the seven references in one call.

Order for Opus: H13 with Reef, the tag probe (item 3), relay route and tests, `FiveSkies/Hadith/` for Bukhari and Muslim, privacy and credits pages, TestFlight with Reef's yes, then H14.
Fable checkpoint in this round: only if the tag probe finds a tag that carries meaning (item 3).

## Note posted to sunnah.com (Nov 30, 2026, 23:20 ET, Fable, with Reef's yes)
- Posted as a comment on sunnah-com/api issue #4540 from Reef's GitHub account, through his browser: thanks, a restatement of what we promised (shown as returned, grade, credit, link back, key on our server, cached), and one question: which translator credit to show for the English of Bukhari, Muslim, Hisn al-Muslim and Nawawi's 40, or whether "English as published by sunnah.com" is right. Also asked for any other app terms. The issue stays closed. CONFIRMED on screen after posting.
- Until they answer, decision 1 stands: no translator named.
- Reef decided: no letter to the ISMC imam. AMJA is the only review contact; its only written route is the contact form on amjaonline.org, so the first message is a short opener asking where to send the 16 questions. Not sent yet.
## Hadith round built (Nov 30, 2026, Opus)
H13: done. Reef reran `11_Sunnah_Key.bat` with a right-click paste (23:19). Secret names: QF_CLIENT_ID, QF_CLIENT_SECRET, APP_KEY, SUNNAH_API_KEY.

Tag probe (item 3), names only, 434 hadith (Bukhari books 1, 2, 3, 60; Muslim books 1, 5) and their chapters:
- Bukhari and Muslim bodies, English: `p`, `br`, `a` (with `href`, 1 each), `i` (Muslim, 3). Arabic: `p`, `a` (1). Chapter intros: `p` only. Arabic chapter titles: `a` (4). No entities, no comments, no tables, no footnotes. Nothing that carries meaning the allow list would lose, so no Fable stop.
- Allow list as built: `p`, `br` paragraph breaks; `b`, `strong` bold; `i`, `em` italic; `a` words kept, address dropped; `script`, `style` dropped whole; any other tag dropped with its words kept. Chapter titles go through the same parser, because of the `a` tags.
- FABLE, for H14 (not needed now): Hisn al-Muslim's intro uses `sup` (25 times), which looks like footnote numbers, so it does carry meaning. The parser keeps the numbers in order as plain text. Decide before H14 whether to show them raised and where the notes are. Also: `hisn` lists 2 books, and the first ("introduction") has 0 hadith. `nawawi40` lists 0 books, and `/collections/nawawi40/hadiths/1` answers 404. Both need their own route check before H14.

Relay route (H2, H3, H10, H15): `relay/src/sunnah.js`, wired in `relay/src/index.js`, tests in `relay/test/sunnah.test.mjs` (37 relay tests pass).
- `/sunnah/v1/` with an allow list: collection, books, a book's chapters, a book's hadiths (paged, limit 1 to 100, page 1 to 1000), one hadith by number, and `hadiths/refs` (up to 10 refs). GET and HEAD only. Collections: bukhari, muslim, hisn, nawawi40. Unknown query keys are refused, and the query is rebuilt in a fixed order, so the cache key never holds a key.
- Edge cache 7 days for 200 answers, 1 day for "not found". Only the body and content type come from sunnah.com.
- Budget: a Durable Object `SunnahBudget` (SQLite-backed, Free plan) counts calls to sunnah.com for everyone. At most 2 a second (the relay waits once, then answers 429). From 4,000 in a UTC day it answers from cache only, with 503 `daily_limit` and Retry-After set to UTC midnight. If the key or the budget is missing, it answers 503 and calls nobody.
- Deploy: `14_Deploy_Hadith_Route.bat` on Reef's PC. Result below.

App: `FiveSkies/Hadith/` (models, markup parser, device store, provider, home, books, book, detail views), `HadithTests`, `HadithUITests`. Learn card "Hadith" (`learnOpenHadith`). `RelayClient.url` accepts `/sunnah/v1/` paths as given. Sources page and privacy page updated (Hadith section; the relay keeps copies of answers for up to 7 days and a daily count, with nothing about the user).
- Device store (H11): 30 days, 20 MB cap, oldest out first; saved hadith kept until removed, and they open offline.
- Two choices for Fable to veto: (1) `br` starts a new line inside the paragraph rather than a new paragraph, which is closer to the source than answer 3's wording. (2) When the Arabic side names a grader, it shows in brackets after the Arabic grade, as given.
- UNVERIFIED: the hadith page link format `https://sunnah.com/{collection}:{number}`. It is built in one place (`HadithLinks.pageURL`). Check one link on the phone.
- Relay deployed by Reef (`14_Deploy_Hadith_Route.bat`, Dec 1, 00:07 ET): upload OK, health 200. Bukhari collection, Muslim books (total 57), Bukhari hadith 1: all 200 with a 7-day cache. Abu Dawud refused with 404 (allow list). The key in the relay works.
TestFlight run 46580801406 (Reef yes, 00:08 ET Dec 1) succeeded: build 0.1.0 (18), commit a5f7440 (Hadith for Bukhari and Muslim). Next in order: H14 (hisn, nawawi40), after the Fable notes above on `sup` and the two route checks.

## Fable review of the hadith round (Dec 1, 2026, 00:50 ET)

Verdict: ACCEPTED. Read `FiveSkies/Hadith/HadithMarkup.swift` in full and looked at the six hadith screenshots (fake data, order matches H12).
- The parser never interprets a page: script and style are dropped whole, links lose their address, nothing is fetched. Words and their order are kept. Good.
- Opus's two choices: (1) `br` as a new line inside the paragraph: accepted. (2) Arabic grader shown in brackets after the Arabic grade, as given: accepted.
- Link format `https://sunnah.com/{collection}:{number}`: consistent with the links in Reef's own dua notes (bukhari:6307, muslim:2552a). Still check one on the phone.

Three fixes before H14 (small, Opus):
F1. Lettered numbers. `isValidSegment` allows letters and digits only. Sahih Muslim has numbers with a letter (2552a on the site). Log the FORMAT of about 50 Muslim `hadithNumber` values (for example "digits", "digits+letter", "digits space letter"), no text. If any carry a space or other character, "Go to number", the detail route and the page link must handle it; today such a hadith would fail to open. Whatever the API sends is what we send back, percent-encoded.
F2. Block tags. An unknown tag is dropped and its words kept, which is right for inline tags, but two blocks side by side (`div`, `li`, `h1` to `h6`, `blockquote`, `tr`, `td`, `ul`, `ol`, `table`) would run two words together. Add those as paragraph breaks. Bukhari and Muslim do not use them today; Hisn al-Muslim may.
F3. A one-line preview under each hadith row in a book (the first words of the English as sent, cut by the layout, never by us), so the list is not just numbers. The list call already returns the bodies. Optional but cheap.

Decisions for H14:
- `sup` in Hisn al-Muslim: show it raised and small, the same characters in the same place. No linking, no reordering. Opus first reports where the note texts are (end of the same intro, a separate field, or absent). If the notes are absent, the raised numbers still show, as published.
- `hisn`: book 1 "introduction" has no hadith: show its intro text as the collection's introduction and list book 2 as the content. Check the chapter structure with a names-only probe before building the Duas and adhkar card.
- `nawawi40`: 0 books and 404 by number. Probe `/hadiths?collection=nawawi40` (it is in the spec) for how its items are addressed. If it cannot be fetched by a clean route, leave nawawi40 out; do not work around it.
- Groupings or titles of ours for Duas and adhkar go on the scholar sheet. Chapter titles from sunnah.com are theirs and need no review.
Next: F1 to F3, then H14, one TestFlight build after, with Reef's yes.

## F1 to F3 done, H14 stopped at a Fable checkpoint (Dec 1, 2026, 01:40 ET, Opus)
Probes `15_Probe_Sunnah_H14.bat` and `16_Probe_Sunnah_Spans.bat` on Reef's PC (formats, names, counts, page addresses only).

F1, numbers. 400 Muslim numbers seen: "digits space letters" 328 (for example "8 a"), digits 68, "digits space letters, comma, space letters" 3, digits+letters 1. Longest 9 characters. Bukhari: digits only.
- `/collections/muslim/hadiths/8%20a`: 200, and the answer's own number equals "8 a". `.../2552a` and `.../2552`: 404.
- Site pages (status only): `sunnah.com/bukhari:1` 200, `sunnah.com/muslim:8a` 200, `sunnah.com/muslim:8%20a` 404, `sunnah.com/hisn:1` 200, `sunnah.com/muslim/1` 200. So the page link is CONFIRMED as `{collection}:{number without spaces}`. A number with a comma has no confirmed page form, so it links to its book page.
- Built: numbers with spaces and commas are sent back exactly, percent-encoded (app `HadithPaths.isValidNumber` and `encodedNumber`, relay `HADITH_NUMBER`, decoded once and encoded again in one canonical form). In "Go to number", "2552a" typed as on the website is tried as typed, then once as "2552 a" (the API's spelling). A plain number is never retried. Relay tests: 37 pass.
F2: `div`, `li`, `ul`, `ol`, `blockquote`, `table`, `tr`, `td`, `th`, `h1` to `h6` are paragraph breaks. F3: two-line preview of the English under each row, cut by the layout.
`sup` is now raised and small, the same characters in the same place.

H14 findings
- Hisn notes: in book "introduction" (0 hadith, one chapter `0.00`), the intro carries 25 `sup`: one in each of paragraphs 2 to 13, then 13 in the last paragraph, which starts with a `sup`. So the notes are at the END OF THE SAME INTRO, already in order. Shown as published, nothing linked.
- Hisn book "1": 268 entries, 132 chapters (two pages of 100), chapterId like "1.00", no grades.
- STOP, a tag that carries meaning (Fable's rule): every Hisn English body is made of `span` blocks with the classes `transliteration` (258), `translation` (269), `reference_label` (267) and `hisn_english_reference` (268), usually in that order. The Arabic has `span.hisn_arabic_instructions` (13). Today's parser drops the spans and keeps the words, so the transliteration, the translation and the reference would run together into one paragraph. That loses which part is which. Also, H6 said sunnah.com gives no transliteration; for Hisn it does.
  Options for Fable: (a) each of these spans becomes its own paragraph, unlabelled, in the order sent; (b) the same, with small labels of ours ("Transliteration", "Meaning", "Reference"), which go on the scholar sheet; (c) leave Hisn out until sunnah.com answers on #4540. Opus suggests (a) now and (b) after review. One body nests a transliteration and translation inside a translation span, and five bodies have loose text between spans. Both are kept in order whichever option is chosen.
- nawawi40: `/collections/nawawi40` answers (42 available, hasBooks "no"), but its books list is empty, `/collections/nawawi40/books/1/hadiths` gives 0, and `/hadiths?collection=nawawi40` answers 403 for our key. sunnah.com's own code stores it as book 1 of the collection `forty`, but that is a workaround, so per Fable nawawi40 is LEFT OUT. The relay still allows the name; nothing in the app asks for it.
Not built: the Duas and adhkar card and hisn in the browser (waiting on the span decision).
- Relay with F1 deployed by Reef (Dec 1, 01:38 ET): all checks 200, including Muslim "8 a" through `8%20a`; Abu Dawud still 404. CI on 3ce1ee1: build, tests and the Xcode 26 compile all pass.
- Reef (Dec 1, 10:02 ET): no build 19 yet. Build 19 waits until Hisn al-Muslim is in, so it carries F1 to F3 and Hisn together.

For Fable next (Opus, Dec 1, 10:05 ET): decide the Hisn al-Muslim spans (options a, b, c above), and whether H6 changes now that Hisn carries a transliteration. Then Opus builds hisn in the browser and the Duas and adhkar card, and asks Reef for a yes on build 19.

## Fable decision on the Hisn al-Muslim spans (Dec 1, 2026, 10:20 ET). Build may go on.

F1 to F3: accepted as built. nawawi40 left out: agreed.

The spans: option (b), with one change that removes the scholar-sheet step.
- The four class names are sunnah.com's own names for the parts. A label that only repeats their name is not religious wording of ours. So: each `span` with one of these classes becomes its own block, in the order sent, and the labels are exactly "Transliteration" and "Translation" (their words; not "Meaning"). No scholar review needed for those two labels.
- `reference_label` and `hisn_english_reference`: keep them together on one line, the label text as sent followed by the reference as sent. Do not add a label of ours; theirs is already in the text.
- `hisn_arabic_instructions` (Arabic side): its own block, smaller than the dua text, as sent. No label.
- Style only: transliteration in italics; translation in the normal text style; reference small and dim. Words unchanged.
- The nested case and the five bodies with loose text between spans: keep everything in the order sent; loose text is its own unlabelled block. Never drop or move it.
- How to build it: in `HadithMarkup`, a `span` whose class is in a small table gets a block role; a `span` with any other class or none stays inline as today. Keep the table in one place with a comment pointing at this section. If a later probe shows a new class in `hisn`, stop and ask.

H6 is amended: the app still never MAKES a transliteration. Where sunnah.com sends one (Hisn al-Muslim), it is shown as sent, in their order.

Display order for one Hisn entry: chapter title (theirs), Arabic body, Arabic instructions if any, then the English blocks in the order sent (transliteration, translation, reference), then "As published by sunnah.com" with the page link (`sunnah.com/hisn:{number}`, CONFIRMED by the probe). No grade line: the API gives none.

Duas and adhkar card in Learn:
- Title "Duas and adhkar", subtitle with the collection's title exactly as the API gives it. Do not type the author's name; show the API's `shortIntro` if it has one.
- The list is sunnah.com's 132 chapters with their own titles, in their order. No groups, shortcuts or titles of ours in this round, so nothing new goes on the scholar sheet. A filter box over the chapter titles already loaded is fine (it searches titles on the device, not the API).
- The introduction (book "introduction", with its raised note numbers and the notes at its end) opens from an "Introduction" row at the top.
- Saving works as for hadith. No audio and no computer voice for the Arabic.
- Budget: chapter list is two calls, entries load by chapter; all cached by the relay for 7 days (H3 stands).
- Existing "Duas from the Quran" stays its own card; do not merge them.
Later, not now: shortcuts such as "Morning and evening" and "After the prayer" that point at chapters. Those are our groupings and need the scholar sheet.
Next: build hisn in the browser and the card, then ask Reef for a yes on build 19 (F1 to F3 plus Hisn).

## AMJA contacted (Dec 1, 2026, 10:15 ET, Fable, with Reef's yes)
- Sent through AMJA's own contact form (their Wufoo page, linked from amjaonline.org/contact-us), from Reef's browser, name Sherif Mehanni, reply address fiveskiesapp@gmail.com: a short message asking whether AMJA reviews plain-English app wording for new Muslims (dua titles, about 40 term meanings) or can refer a paid reviewer. Confirmation page shown: "Thanks for contacting us." CONFIRMED on screen.
- The 16 ruling questions were NOT sent there. The form says it is for administrative inquiries only. Its confirmation page names the place for religious questions: the online Fatwa system at amjaonline.org/fatwa-corner/send. That is the route for docs' sections A, B and E. Not sent yet; Reef decides how (it may need an account, and one question per submission is likely).
- No letter to the ISMC imam (Reef's decision).

## Hisn al-Muslim built (Dec 1, 2026, 12:00 ET, Opus)
As decided in "Fable decision on the Hisn al-Muslim spans". CI on 3a88927: build, tests and the Xcode 26 compile pass. The first run never got a Mac runner and was cancelled; the rerun passed.
- `HadithMarkup.spanRoles` (one table): transliteration, translation, reference_label plus hisn_english_reference (one line), hisn_arabic_instructions. Other span classes stay inline. No new class appeared: the probe read all 268 entries.
- Captions "Transliteration" and "Translation", shown once where the role changes. Transliteration in italics; reference small and dim; Arabic instructions smaller. Credit line for hisn: "As published by sunnah.com". No grade line.
- Learn card "Duas and adhkar" (`learnOpenAdhkar`), subtitle the API's collection title (falls back to "From sunnah.com"). Screen: header with title and shortIntro as given, an "Introduction" row (raised note numbers, with the notes at its end), a filter over chapter titles on the device, sunnah.com's 132 chapters in their order (two calls), and saved entries.
- A chapter loads book 1 pages of 100 until its entries end (at most 3 pages, cached). Each entry is shown in full with its own save button. The chapter title shows once at the top of the chapter.
- "Duas from the Quran" stays its own card. Nawawi's 40 is left out.
Waiting: Reef's yes on build 19 (F1 to F3 plus Hisn).

## sunnah.com answered on #4540 (Nov 30, 23:38 ET; read by Opus Dec 1, 11:35 ET)
- CONFIRMED from the GitHub notification: Ibrahim Khan (sunnah.com) replied that there is no need to credit a translator, and to use the API as needed.
- Effect: decision 1 stands as built. No translator is named, and "English as published by sunnah.com" (or "As published by sunnah.com" for Hisn) stays. No app change. He gave no other app terms, so the promises in #4540 (2 a second, 5,000 a day, grade, link back, credit to sunnah.com) remain our terms.
TestFlight run 46692755969 (Reef yes, 11:34 ET Dec 1) succeeded: build 0.1.0 (19), commit 7d53864, app code as 3a88927 (F1 to F3, Hisn al-Muslim).
- Reef (Dec 1, 13:29 ET): the outside tester's group stays on build 17 for now; he will say when to add a newer build.

## Redesign, adhan and stories (Dec 2, 2026, 17:15 ET, Fable). Reef is running planning and building through Fable today.

Redesign: Reef asked for a complete redesign (streamlined, less cluttered, Islamic art and graphics, with motion). Two directions are mocked up on a Design canvas in his account ("Five Skies redesign: two directions"), three screens each (Today, Quran reader, Learn), a first pass and an enhanced pass with animation: A "Mihrab" (night ink, gold line, sky inside an arch, serif names) and B "Iznik" (daylight white, cobalt and turquoise tilework). Both propose four tabs (Today, Quran, Learn, You) with Qibla as a button on Today, the five prayers as one line or list, no box around each ayah, and Learn grouped into Start here, Quran tools and Library. NOT chosen yet and NOT built. Do not restyle the app until Reef picks a direction and Fable writes the build plan.

Stories and history: Reef said YES (Dec 2) to route 2. The rule "no religious text of ours ships" becomes "no religious text ships unreviewed": text may be written for the app when every sentence is tied to a verse or hadith reference and a qualified reviewer has read it before it ships. No reviewer exists yet (AMJA was asked for a referral on Dec 1; no reply), so written stories can be drafted but not shipped.

Adhan (research by an agent, Dec 2; sources in Fable's reply to Reef):
- Today: prayer alerts use the default notification sound; no adhan audio is bundled; the night alarm uses AlarmKit on iOS 26.
- CONFIRMED (Apple docs): a custom notification sound must be under 30 seconds; longer files fall back to the default sound.
- CONFIRMED (Apple docs): AlarmKit (iOS 26) lets an app schedule an alarm with a custom bundled sound, it sounds through silent mode and Focus, and it needs the alarm permission the app already asks for. It shows as an alarm with a Stop button.
- UNVERIFIED and load-bearing: whether AlarmKit plays a 2 to 4 minute sound file in full. Not documented. Must be tested on a real iPhone on iOS 26 before any design is settled.
- Rights: aladhan.com's terms say the audio keeps its own copyright; forum replies are contradictory; our post d/365 was not answered. Do NOT ship aladhan.com files. Wikimedia Commons has adhan recordings with stated licences (one CC0, several CC BY-SA 4.0), none by a famous muezzin and all on the uploader's word. Safest: a recording made for the app with rights in writing.
- Proposed design, pending the test: per-prayer choice of Silent, Tone, Adhan opening (under 30 seconds, notification) or Full adhan (AlarmKit, iOS 26, opt in); tapping any alert opens the app and plays the full adhan.

## Round D1 built (Dec 2, 2026, 19:55 ET, Fable with agents). CI green on 958d65f (run 46994262752).

Reef's decisions today: Mihrab is the dark skin and Iznik the light skin (one layout, two skins); stories go into the app now but stay hidden and out of this public repo until a scholar has reviewed them; hadith by surah only from a published link; he likes commissioning the app's own adhan (no one contacted yet).

Built:
- Design system `FiveSkies/Design/` (FSSkin tokens, FSAppearance auto/light/dark, ornament shapes, fonts Cormorant Garamond and El Messiri in `Resources/Fonts`). Only Today and its tab bar are skin-aware. Every other screen stays dark in both skins because 346 hard-coded `.white` uses would vanish on a light ground; the window stays `.preferredColorScheme(.dark)` until `FSSkinEnvironment.windowFollowsSkin` is flipped. CI simulators are in light mode, so screenshots show Iznik; pass `-FSSkin mihrab` for the dark skin.
- Today: sky hero with arch row and tile strip, prayers as one list (`tile-<prayer>` ids kept), now scrolls.
- Stories: `FiveSkies/Stories/`, relay route `/app-content/v1/stories.json` (`relay/src/appcontent.js`; the text is a module that exists only at deploy time, stub in the repo). Hidden unless Settings > "Draft content" is on or the content says reviewed. Draft banner on every screen. Any other relay deploy resets the route to 404 until `18_Deploy_Stories.bat` runs again.
- Stories text batch one (NOT in the repo; on Reef's PC as `stories.json` with `STORIES_REVIEW_NOTES.md`): 10 prophets and 2 how-tos, 301 Quran refs, 28 hadith refs. UNVERIFIED: Quran refs were mostly written from memory by the agent; hadith numbers were checked only through page summaries. Not read by Fable yet. Needs a verifier pass and then the scholar.
- Hadith library: counts, continue, go to number, share link, open book. Saved hadith still keep a device copy (H11 unchanged).
- Adhan sound test: Settings > "Adhan sound test" (`AdhanLabView`), 180 s and 29 s synthetic test sounds in `Resources/Sounds`.
- Reading aids: "Get them" notice, basmala header aids (source 1:1, Fable approved), transliteration no longer switched back on, share card uses `displayText`.
- Declutter: More in three groups with dead tiles removed, player "Play options" page with presets and a Custom row, scaled big numbers, radii 14/20/28 in `MoreMetrics.swift`.

On Reef's PC (new): `17_Probe_Sunnah_Tafsir.bat` (does Bukhari book 65 and Muslim book 56 label chapters by surah; build "Hadith about this surah" only if at least 95% map cleanly), `18_Deploy_Stories.bat`. Relay `src` there was refreshed (index.js, appcontent.js, stories.content.js).

Open:
- TestFlight build with this round needs Reef's yes. Not yet viewed on a phone.
- Fable checkpoint 2: may a translation's text go on a shared image? Read the QF terms before building the share card meaning line.
- Round D2: four tabs (Today, Quran, Learn, You; Qibla as a Today button), Learn in three groups, one settings screen, convert the `.white` uses to FSSkin tokens screen by screen, then flip `windowFollowsSkin`. Tasbih meanings go into the draft content, not the screen.
- Seen in screenshots: the day card sits on top of the skyline on Today.

## Round D2 built (Dec 2, 2026, 21:20 ET, Fable with agents). CI green on c5513a9. Build 20 (round D1) is on TestFlight; D2 is not yet.

- Four tabs: Today, Quran, Learn, You (`MoreTabView`, titled "You"). Qibla opens from `todayQiblaButton` on Today as a full screen cover (`qiblaDone`). `-FSOpenTab <qibla|more|...>` for tests.
- One settings home (`Settings/SettingsHomeView.swift`): rows `settingsHomePrayer` (SettingsView, now `isPushed`) and `settingsHomeApp` (AppPreferencesView). Opened by Today's gear and the You tile. Known gap: opened from You, "Match your mosque" uses the Makkah fallback place.
- Learn in three groups (`learnGroup-start`, `-quranTools`, `-library`).
- Today: day cards moved to `Today/TodayDayCards.swift`, on the ground above the prayer list. `DayCards/DayCardsView.swift` is now unused and can be deleted.
- Light skin on every screen: `FiveSkies/Design/FSColor.swift` holds colours that follow the window scheme; `MorePalette`, `MoreSky`, `moreGlass`, `QuranPalette`, `TrackerPalette` now point at them; `windowFollowsSkin` is true. Kept on a sky with light text: Qibla, onboarding, the day view sheet, share images, wallpapers. `MorePalette.ink` now means text on an accent fill.
- UI tests pass `-FSSkin iznik` on every launch; `today-mihrab` is the one dark screenshot, so the dark skin is UNSEEN on every screen but Today since the conversion. Add Mihrab screenshots for the main screens next.
- Stories are deployed on the relay (Reef ran `18_Deploy_Stories.bat`, Dec 2, 19:40 ET): 12 items, reviewed false.

Open: TestFlight build with D2 needs Reef's yes. Reader still boxes each ayah (the mockups drop the box; Fable checkpoint 1 before changing). Verifier pass on the stories text. Results of the adhan sound test and `17_Probe_Sunnah_Tafsir.bat`. Share card meaning licence question. Adhan commissioning: candidates listed to Reef, no one contacted.

Build 21 (rounds D1 and D2) uploaded to TestFlight with Reef's yes (Dec 2, 2026, 20:55 ET, run 47014450645). The outside tester group stays on build 17.

## Hadith about this surah built (Dec 2, 2026, 22:15 ET, Fable with an agent). CI green.

Probe (`log_probe_sunnah_tafsir.txt` on Reef's PC): Bukhari book 65 chapter ids are `<surah>.<nn>`; the integer part matched the surah named in the title in 481 of 481 marked chapters, covers 1 to 114, never goes down. Title markers alone were 94.5%, under the 95% rule set beforehand; Fable went ahead on the chapter id because it is complete and conflict free, and told Reef so. Muslim book 56: 1 of 8 chapters marked, nothing built. Built: `Hadith/HadithTafsirIndex.swift`, `HadithTafsirView.swift`, reader entry `readerSurahHadith` in the surah header card, Hadith home row `hadithTafsirBySurah`. Surah level only; verse level waits for a scholar. No relay change. Not yet on TestFlight (needs a yes). UNVERIFIED: the credit link form `sunnah.com/bukhari/65`.

Build 22 (adds hadith about this surah) uploaded to TestFlight with Reef's yes (Dec 2, 2026, 22:00 ET).

## Round D3 (Dec 3, 2026, 00:50 ET, Fable with agents). CI green on 6acf990; the share card commit after it is still in CI.

Reef's decisions: English narration everywhere in a natural voice, but he will not pay. So narration is on-device with Apple voices; no cloud voice, no stored audio.

Built and green:
- Reader without ayah boxes (`Quran/ReaderOrnament.swift`: `ReaderSurahTitlePanel`, `ReaderAyahBand`, marker ornament). Fable checked the diff: the displayed string (`FollowAlongAyahText`), Arabic font, split and highlight code and basmala rules are untouched. `AyahNumberMarker` is 34 pt everywhere.
- Quran tab as a contents list; floating `QuranPlayBar` and `NowPlayingBar` with `QuranLevelMeter`.
- Narration: `FiveSkies/Narration/` (voice ranking, player, voice help card, voice picker). Listen buttons on stories, hadith detail (English translation span only) and Hisn entries. The speech string drops Arabic-script glyphs and footnote numbers; displayed text is untouched. `LiveMeaningSpeaker` now prefers the picked voice.
- `MihrabSkinUITests`: 16 dark screenshots (`mihrab-*`). Fable has now seen the dark skin on the main screens: readable.
- Settings: "Draft content" row on the settings home; "Match your mosque" place fix (`SettingsPlace.resolve`); You tab Tools group two per row. `DayCards/DayCardsView.swift` deleted.
- Share card meaning toggle (`shareIncludeMeaning`, `ShareCardMeaningFit.swift`), allowed by QF terms section 2.2 per `LICENCE_NOTES.md` (kept outside the repo). In CI now.

Stories text (outside the repo, on Reef's PC as `stories.json`, not yet redeployed): 42 items, 614 paragraphs: 22 prophets, 2 how-tos, 8 seerah chapters, 10 companions. Each batch was checked by a separate verifier agent that did not see the writer's notes (reports in `STORIES_VERIFY_REPORTS.md` on the PC): batch one 17 of 268 paragraphs failed and were fixed (three Muslim numbers needed letter suffixes); batch two 8 failures; batch three 7 of 151. Still a draft: no scholar has read it. `reviewed` stays false. Reef must run `18_Deploy_Stories.bat` again to load it.

Licence notes (agent research through page extracts, treat as UNVERIFIED until read in full): on-device text to speech is not restricted by QF or sunnah.com terms; stored AI audio of a translation needs the publisher's permission; no Apple API can download or select an uninstalled voice; iOS 26 menu name "Read & Speak" is unconfirmed.

Open: adhan sound test result from Reef; TestFlight build with D3 needs his yes; light reader screenshot shows no Play or hadith row under the header while the dark one does (check why); verse-level hadith links wait for a scholar; adhan commissioning (no one contacted).

## Adhan sound test result (Reef's iPhone, iOS 26, Dec 3, 2026, 03:40 ET). CONFIRMED on one device.

AlarmKit alarm set one minute ahead with the 180 second test sound: Reef heard all six beep groups and the sound stopped on its own after the sixth (no loop). Notification with the 29 second sound: both groups heard. So a full length adhan can play from an AlarmKit alarm on his phone and ends by itself. He confirmed the phone was locked and on silent. One device only: keep the fallback to the short opening.

## Round D4 and handoff to Opus (Dec 3, 2026, 04:15 ET, written by Fable). READ THIS FIRST if you are picking up.

State: commit "Round D4" plus one test fix are on `main`. The app target COMPILES on Xcode 26 (including the FluidAudio package). The full test run for that commit is in CI now and has NOT been seen green. Build 22 is the last TestFlight build (rounds D1 to D3 plus hadith by surah). Nothing from D4 is on TestFlight. Every TestFlight upload needs its own yes from Reef.

First job: get CI green on `main`. Run `gh run list -L 3`, read failures with `gh run view <id> --log-failed | grep -E "error:|Test Case.*failed"`, fix, push, repeat. Then fetch `ci-screenshots`, LOOK at the screenshots in both skins (launch arguments `-FSSkin iznik|mihrab`), and only then ask Reef for a yes. Likely trouble: UI tests after the Today, onboarding, Learn and Settings changes; `WidgetSnapshotTests`, `TimetableTests`, `ReliabilityFixTests` were never run; `CoreAuditHijriTests.testOtherMonthStartsFor1446To1448` rests on an UNVERIFIED reference and may fail for a real reason (do not just delete it: report).

What D4 added (all written by agents without a Mac; treat as unverified on a phone):
- Narration: `FiveSkies/Narration/`. On-device only, Reef will not pay for a voice service. Listen buttons on stories, hadith, Hisn, tafsir, glossary, Start here, day notes, mission. Queues ("play all") in `NarrationQueue*.swift`. Background play and lock screen controls in `NarrationBackground*.swift`. Studio voice: Supertonic 3 through FluidAudio 0.15.2, optional download of about 200 MB from Hugging Face, files `StudioVoice*.swift`, everything behind `#if canImport(FluidAudio)`. Licence: weights are BigScience OpenRAIL-M; Reef accepted it for testing; a lawyer must look before public release (Fable checkpoint 2). If the package ever breaks CI, delete its two entries in `project.yml`.
  Open: leaving the screen stops a queue (Reef wants it to continue with a mini bar); the Quran meaning reader (`Listen/Audio/MeaningSpeaker.swift`) still uses the Apple voice; whether Apple voices keep speaking at lock is UNVERIFIED.
- Prayer engine (`FiveSkies/Prayer/`, compiled and tested on Linux, 141 tests): Asr recomputed (library took declination at 00:00 UTC), Isha after midnight kept in its prayer day, Umm al-Qura 120 minutes in Ramadan, date line fix, `HighLatitudeSetting` and `PolarFallback` settings, adhan-swift pinned `exactVersion: 1.5.0`. For the scholar: Automatic high latitude jumps at the switch date; eve of 1 Ramadan for Umm al-Qura unverified. Audit report on Reef's PC: `PRAYER_TIMES_AUDIT_2026-12-03.md`. Tests `FiveSkiesTests/CoreAudit*.swift`.
- Reliability: alerts planned as many days ahead as the 64 limit allows (`NotificationScheduler.planLimit()`), saved last place, manual city picker with the city's own time zone (cities list regenerated with zones), `OwnerMode` (DEBUG and TestFlight only) hides "Draft content" and "Adhan sound test", privacy manifest entries, backup version 3, `docs/privacy.html` updated, background refresh declared.
- Adhan: `Notifications/AdhanAlarm*.swift`, `AdhanUI/`. Per prayer Off, Silent, Tone, Adhan opening, Full adhan (AlarmKit, up to 10 ahead). Only a "Chime" sound ships. Reef's test: full 180 s alarm sound played and stopped by itself, locked and silent. `AdhanAlarmRouter` is now the only UNUserNotificationCenter delegate: check ordinary prayer alert taps on a phone. Recordings: Reef chose to start with freely licensed recordings; research is in `/home/claude/fs-content/ADHAN_RECORDINGS.md` if the agent finished (it may be stuck waiting for a web permission). Downloading any recording needs Reef's yes per file. The ISCJ message was drafted and NOT sent; shelved.
- Learn: memorization upgrade (`Learn/Memorize/Hifz*.swift`; hidden words use clear ink on ranges of the stored string, text never altered: Fable has NOT yet read that diff line by line, do it before release), pronunciation practice (`Learn/Pronounce/`, word audio, slow mode, record and compare), daily reading plans (`FiveSkies/Daily/`), step by step guide view (`Stories/Guide/`, optional `figure` on sections).
- Look: intro (`App/Intro/`, 1.6 s, at most every 4 hours, switch "Opening"), welcome question, Today ornament and motion, tools and Qibla polish, reader without boxes, Quran list.
- Design canvas (private artifact, slug a361a01f-1313-40fa-83ed-3737fe7599fd): page "App icon options" has six icons; Reef and his partner have not chosen. Do not change the app icon until he picks.

Content (never in this repo; on Reef's PC as `stories.json`, deployed with `18_Deploy_Stories.bat`, which he must run again for the newest file): 75 items, 1,091 paragraphs: 22 prophets, 19 how-tos, 8 seerah, 10 companions, 16 Foundations lessons. Every batch was checked by a separate verifier agent; reports are on his PC. Still DRAFT, `reviewed` false, no scholar has read it. Open for the scholar: debts remain after accepting Islam (sentence needed), which prayers are aloud, raising hands at ruku, high latitude rule. The how-tos are not yet one step per section, so step mode shows several steps per card.

Giving: research on Reef's PC (`GIVING_RESEARCH_2026-12-03.md`). Apple allows only links that open in Safari. Reef has NOT yet said to build the Give page; seven of sixteen charities carry a note he must read. Needs a lawyer's look; never tie the tip jar to charity.

Waiting on Reef: yes for the next TestFlight build; Give page decision; icon choice; whether to scrub his first name from old git history (it was in `TrustTests.swift`, now replaced); listening to adhan candidates.
Next round ideas from the audit: one audio coordinator, VoiceOver language tag for Arabic, lazy hadith lists, 44 pt touch targets, move glossary and other ruling-like copy out of Swift into reviewed content, mushaf page view, offline audio, localisation.
Rules that still bind: everything under "Rules that must never be broken" at the top; religious text written for the app never goes in this public repo and never ships unreviewed; no Arabic literals; ask Reef before sending, publishing, buying, deleting or downloading.

## Build 23 on TestFlight (Dec 3, 2026, 06:25 ET, Fable). CI green on 3735dc0, uploaded with Reef's yes.

Build 23 holds all of round D4 plus: the Give page (`FiveSkies/Give/`, list in `Resources/Give/give-list.json`, seven charities, links open in Safari; Zakat Foundation of America and the seven noted charities are held back for Reef to decide; Life for Relief and Development left out over a URL with a query string), the new app icon (option 4, crescent over five horizon lines; previous icon is in git history; dark and tinted variants not made), and the first real adhan voice "Fouad Adan" (`Resources/Sounds/fouad-adan-full.caf`, 125 s, and a 23.6 s opening; from archive.org/details/AdanAlfajrFouadAdan, Public Domain Mark by the uploader, identity of uploader unconfirmed: ask him before public release; a draft request exists in `ADHAN_BETTER_SOURCES_2026-12-03.md` on Reef's PC, nothing sent). The Fajr recording was not fetched (file name has a double space; helper `19_Get_Adhan.bat` on his PC is corrected): when he reruns it, convert `fouad-adan-fajr.mp3` the same way (mono 22.05 kHz PCM caf, silence trimmed) and set `files.fajr` in `adhan-voices.json`.
Reading pace constant corrected to 129 words a page. Fable looked at the screenshots for this commit (Today both skins, Learn, Give, You, Qibla, reader, dark Tasbih and tracker): readable. Not seen on a phone.
Still owed by Fable or Opus: read the memorization diff line by line for the Quran text rule; reshape how-tos to one step per section with `figure` ids; mini bar so narration queues continue across screens.

## Build 24 on TestFlight (Dec 3, 2026, 21:45 ET, Fable). CI green on 92e3af6, uploaded with Reef's yes.

Reef heard the Studio voice on his phone: "sounds great", and asked for it to be the only voice. Build 24 adds:
- Quran meaning reader uses the studio voice when chosen and ready (`Listen/Audio/MeaningSpeaker.swift`: `StudioMeaningSpeaker`, `AppleMeaningSpeaker`, completion guarded by a generation token; first ayah may be read by the iPhone voice while the model loads; a studio failure or stall falls back).
- One voice: the Apple voice picker, samples and the "more natural voice" help are removed. `NarrationVoiceScreen` ("Five Skies voice"), a one-time `NarrationVoiceOfferSheet`, a fallback status line, Settings > Listening > `voiceSettingsRow`. The iPhone voice stays only as an invisible fallback. The OpenRAIL-M notice and link are unchanged and also shown on the offer sheet.
Fable did not look at screenshots for this build (the change is small and UI tests passed). Not seen on a phone. To test: meaning-after-ayah advancing with no skip or stall, the same with the screen locked (Core ML may refuse to run in the background: UNVERIFIED), the offer shown once.
Still open: Fajr adhan file (Reef reruns `19_Get_Adhan.bat`), memorization diff read for the Quran text rule, how-tos one step per section, queue mini bar, scholar, lawyer's look at the voice licence and Give page, reciter confirmation.

## Revamp handoff written (Dec 23, 2026, 07:50 ET, Fable)

Reef asked for one handoff covering the Opus phase and the Fable phase, to run a full revamp on Opus with parallel teams. It is `docs/REVAMP_HANDOFF.md`: goal, state, everything never finished, team ownership, what goes ahead and what stops, decisions to ask him once. Nothing else changed. No commits were made between Dec 3 and today; build 24 is still the latest. Start there.

## Revamp round 0 (Dec 23, 2026, Opus). Fixes and leftovers. START HERE.

Bottom line: the "must fix or verify first" list in `docs/REVAMP_HANDOFF.md` section 4 is closed in code, except the items under Open. CI green on 87078d6 with Xcode 26.3 and iOS 26.2: 1,654 unit tests, 51 UI tests. One small commit followed it. Every area was built by one agent and rejected or passed by another. Nothing of this round has been confirmed on Reef's phone yet.

Reef's answers (do not ask again): minimum iOS 18. Give page gets Doctors Without Borders USA, IRC, PCRF and Zakat Foundation of America. No work was done elsewhere after Dec 3. AMJA is parked: he wants to keep building; the gate on outside testers stands. Adhan: he rejected Fouad Adan, then three free recordings by one amateur (Dec 23). Free recordings are exhausted and an AI adhan is advised against (`adhan-options.md` on his PC). He is open to paying a professional; a freelance reciter was suggested to him and he does the contacting, ordering and paying.

What was built
- Audio: one coordinator (`FiveSkies/Audio`) owns every sound, the session and the lock screen. Mini player above the tab bar on every tab: the system's bottom accessory on iOS 26.1 and later, an inset inside each stack before that. Story and hadith queues go on across screens, with "Up next".
- Alerts: one writer. No more Makkah times when the first location is slow or fails. After a flight nothing moves until a real location is known; Today says so. A refused alarm no longer rings twice or leaves a prayer or night without anything. The Fouad Adan recording and the adhan sound test are gone; only the chime ships, and the screens say so.
- Backup: restore reloads every running store, so memorization progress is no longer lost. Version 4, compressed, with a size limit.
- Quran and Learn: VoiceOver reads Arabic as Arabic, meaning search waits and cancels, lists are lazy, one-word ayahs are hidden in memorization, the reader can never draw another surah's follow-along text.
- Library: lazy hadith and dua lists with unique rows, tips heard from launch, guides say "5 of 14".
- Motion: one policy (Reduce Motion, Low Power Mode, off screen, inactive), cheaper shadows, large text layouts, contrast fixes, nothing on Today overlaps in either skin.
- Fakes are out of Release builds. Icon has dark and tinted versions.
- CI: tests run on the newest Xcode and iOS, the look people really see, plus a Release build. GitHub was short of Mac machines on Dec 23: jobs were cancelled after 15 minutes without starting. Just run them again.

What the checkers rejected, all fixed and checked again: repeated row ids that could mix up hadith rows; a lost tip thank you; the daily reminder not coming back after a restore; seven alert faults (above); five audio faults, among them sound with no stop button; five motion and contrast faults; 18 faults in the reshaped guides.

Needs Fable review before release (checkpoint 1). A separate verifier ran the real drawing code over all 6,236 ayahs with no character changed. Files: `Quran/SurahReaderView.swift` (`ReaderAyahText`), `Translations/ArabicSpeech.swift`, `Learn/Memorize/Hifz*.swift`.

Known gaps
- After landing, if the app is opened before the iPhone changes its own clock and then closed, alerts are hours off until it is opened again.
- Chime alarms are fixed moments: after a flight they ring at the old city's times until the app is opened (AlarmKit has no dated wall clock alarm).
- iOS 18 to 26.0 is not seen in CI. PCRF opened as its donation page; Zakat Foundation and USA for UNHCR links were not confirmed.
- Light skin, Today: the clock and battery at the top are dark on a dark sky at night. Goes into round 1.

Open
- Now: Reef's phone checks (list in the round 0 report to him). Guides `stories_2026-12-23b.json` (passed by a checker) can be deployed with the first build that has the new card label.
- Next: round 1 (teams A, B, D, G). The design direction is in `ROUND1.md` with the other notes on his PC, `ClaudeWork\FiveSkies\revamp-2026-12-23\`.
- Later: glossary text out of Swift into the reviewed content file (round 2); two frozen-text wording points in the guides (S5 and C6 in `check-guides.md`).

## Where it stopped (Dec 23, 2026, 16:10 ET)
- Round 0 is merged to main (70876cc). Its full CI run 51426305917 has been cancelled five times because GitHub had no Mac machine free. Rerun it; when green, start TestFlight. The guides are deployed after that build is up.
- Round 1, team A (design) is on branch `revamp-r1`: components, native bars, the new You tab, one done colour, a readable clock over night skies in the light skin. Checked twice by a separate verifier; the last colour fixes were made by the lead afterwards and not rechecked. NOT built yet: it has never been through CI. The clock uses a clear window above the app: `testGalleryIznik` decides whether it stays (see `r1-design.md`).
- Next in round 1: teams B (Today, widgets, Live Activity), D (listening and voice) and G (App Intents, languages, iPad), using the components on `revamp-r1`.

## Build 25 is up, and the look comes first now (Dec 23, 2026, 18:35 ET)
- CI run 51426305917 on main is green: 1,654 unit tests, 51 UI tests, plus the Release build. TestFlight build 25 (d9a1089) is uploaded: round 0 only, fixes and no new look.
- Guides deployed from Reef's PC at 18:24 ET, `reviewed` still false. The version before is kept there as `stories_2026-12-03_75items.json`.
- Reef on build 25: he sees no visual change, and a complete change of look was meant to be a major part of the revamp. Round 1 as planned in `ROUND1.md` tidies the old look, so it is not enough.
- New look drawn for him before more Swift: https://claude.ai/artifact/RTDXdbPqJY2YhHTkcjaVKi (private to him). A "Five skies" (recommended: Today, Quran, Reader, Learn, You), B "Tilework", C "Lantern". WAITING for his pick. Do not build teams B, D or G before it.
- `revamp-r1`: Release build green on 925513a, its tests were still waiting for a Mac (run 51453438773). Its components can carry any of the three; its You tab would be replaced.
- He asked about the cost of a private repo: about $0.062 a Mac minute; going private on the Free plan also takes the privacy page offline. Staying public for now.

### The mix (Dec 23, 2026, 18:50 ET)
- Reef asked for "an ultimate mix" of the three looks with the best graphics, animation and transitions, learning that is fun and hands on, attractive to everyone. Built as a playable web preview (private to him): https://claude.ai/artifact/6fR9HfaVW1m111Z44hmQRG. Source copy on his PC: `ClaudeWork\FiveSkies\revamp-2026-12-23\playable\`.
- The rule that joins the looks: sky = where you are in the day, tile = what you have done, lantern = what you have learned.
- One shader draws every screen; screens only move its numbers (six horizons, sun, lantern), so every change of screen is one camera move. In the app this is a Metal shader behind SwiftUI.
- Four hands-on lessons: wudu, ba/ta/tha, the moves of prayer, finish the ayah. Wudu and prayer wording is shortened from the checked guides (still draft). The letter sound hints are new and unreviewed.
- Rule found while building: never draw stars or sparks behind Quran text, they can be read as the dots of letters.
- WAITING for his yes before building it in Swift. `revamp-r1` tests never got a Mac; do not rerun until the look is settled.

### Prayer and wudu with filmed people (Dec 24, 2026)
- Reef asked for much more detail in Learn: a man/woman choice, a lifelike person, what to say at each step, with translation AND transliteration. His answers: MakeHuman download approved, "Real, full faces".
- Done in the playable preview (same link): 16 prayer steps, 11 wudu steps, each with a filmed movement, a sharp still, a close-up, instructions, words (Arabic, transliteration, translation, each switchable, tap to count), "scholars differ" notes and sources, then two short games.
- The people are our own renders: MakeHuman CC0 body, clothes made and simulated in Blender (`bpy` 5.3.1). No person was photographed. Studio scripts and all finished media are on his PC in `ClaudeWork\FiveSkies\revamp-2026-12-23\` (`five-skies-studio-2026-12-24.zip`, `five-skies-playable-2026-12-24.zip`). Order: `film.py <male|female>`, `film_w.py <male|female> <rest|feet|start>`, `encode.py`. One film at a time: two at once ran out of memory.
- Wording: a separate checker read it against the sources three times and rejected it twice; all fixes are in (`words.js` in the playable zip). It is still DRAFT: no scholar has read it.
- Found on sunnah.com, for the scholar and for our Hisn text: hisn:52 has a missing alif and a missing space; hisn:13 a missing space; hisn:53 a wrong vowel; Bukhari 789 has a vowel slip in "liman". Abu Dawud 142's English says "beard" where the Arabic says "between the fingers". Clean pages used instead: Bukhari 831, 3370 and 735, Muslim 234a and 588a.
- Quran text: ayah 1 of every surah after al-Fatihah is stored with the basmalah joined on. Any transliteration or translation shown beside it must cover the basmalah too, or the lines do not match.
- For Swift: the clips are short H.264 files, bundle them; hold on the last frame, then swap to the still.

## The new look is in the app (Dec 24, 2026, Opus with five builders and two separate checkers)
Reef said yes to building the preview into the app. Branch `revamp-look`.

How it works (`FiveSkies/World/`)
- `SkyWorld.metal` draws every background from the 92 numbers in `WorldNumbers`. `WorldCamera` is shared by all tabs and moves the numbers on springs that are worked out from the time, so a change of tab or page is one camera move. A page frames the picture with `.worldPage(...)` and lets it scroll with `.worldScroll(...)`. Pages are clear.
- The rule that joins the three looks: sky = where you are in the day, tile = what you have done, lantern = what you have learned.
- Day page (Iznik) from Dhuhr to Maghrib, night page (Mihrab) for the rest; Light and Dark in Themes hold one of them. Auto no longer follows the iPhone's own light or dark setting. Reef confirmed this on Dec 24, 2026.
- A paused `TimelineView` only draws again when what its closure holds has changed. That left old pictures on the screen in the first cloud run, so the resting numbers are handed in (`camera.rest`).

What is where
- Today: five horizons, the present prayer open (the prayer whose time it is, not the sky's period, which turns 45 minutes before Maghrib). Between midnight and Fajr marks go to the day before (`PrayerDay.trackedDate`); You's wall keeps calendar days.
- Quran: the sun holds the reading place, 30 marks for the juz. The surah name flies into the reader's sun. The ayahs stand on a still ground and wait until it covers the sky.
- Learn: a path of lanterns: wudu, ba/ta/tha, prayer, finish the ayah (Al-Faatiha). The old Learn screens are the round buttons and rows below it.
- Filmed lessons: pictures and clips in `Resources/Lessons` (7.8 MB, made in Blender, no real people). The words come from the relay with the stories, key `lessons`, never from the repo. Source and script: `ClaudeWork\FiveSkies\revamp-2026-12-23\`. DRAFT, no scholar has read them; with drafts off the two filmed lamps are hidden.
- You: the month as a wall of tiles, then shelves of tools. Removed: Cormorant Garamond, the old ornament files, the shooting star.

Needs Fable review before release (checkpoint 1). A separate checker ran all 6,236 ayahs: no character changed, every slice joins back byte for byte, a hidden word is always a whole word. Files: `Quran/SurahReaderView.swift`, `Quran/ReaderOrnament.swift`, `Quran/SurahNameFlight.swift`, `Lessons/Ayah/*`, `Lessons/Filmed/LessonStepPane.swift`, `Translations/AyahAidsView.swift`, `Learn/Pronounce/PronouncePracticeView.swift`.

Status (Dec 24, 16:30 ET)
- Cloud run 51651594097 on 61bb066 is green: 1,728 unit tests, all UI tests, the Release build. Both checkers passed after several rejections (five rounds on the screens, two on Quran text).
- The words of the filmed lessons are on the relay (deployed 13:13 ET, `reviewed` false). The version before is `stories_2026-12-23b.json`.
- Merged to main; TestFlight build 26 uploaded from main.

Open
- Mini player on You by day: seen in a picture and fixed in the second round (its light words have a night ground of their own).
- iOS 18 to 25 has not been seen on any screen. A cancelled back swipe, VoiceOver and battery need a phone.
- One UI test lost its first tap on Learn right after a cold start; not explained.
- sunnah.com's own typing mistakes in three dua pages (hisn 13, 52, 53) are copied as printed; decide on a source before release.
- Battery: while a surah plays with the sun in view the background draws every frame. Measure on a phone.

## Second round of the look (Dec 24, 2026, evening): the last old screens
Branch `revamp-look-2`. The welcome, the adhan player, Qibla, the day page, the widgets, the wallpapers and the share cards moved to the living sky.
- A cover or sheet over a tab has a camera of its own; the tab behind keeps the picture.
- Widgets cannot run the shader: `WidgetSupport/WidgetLook.swift` (numbers) and `WidgetSky.swift` (shapes) draw the same skies. `WorldSky.swift` and `WorldNumbers.swift` are compiled into the widget too, so no UIKit or app-only types in them. The font El Messiri is bundled with the widget as well.
- Saved images use `World/WorldStill.swift`. Share cards never have a sun or stars behind the ayah.
- Deleted: `SkyView`, `SkyStyle`, `SkylineShapes`, `SkyTheme` and the choice of a drawn sky (Midnight, Emerald, Desert), because no screen draws that sky any more. The old key `appearance.skyTheme` is simply ignored.
- Widgets: with no times (polar, no fallback chosen) they say so instead of showing made-up times, and Makkah's times are labelled when no place is set (the lock screen circle has no room for it and only says it to VoiceOver).
- You: the fade under the bars is measured from the bars, so it also clears the last line on phones with a Home button.
- Qibla: the light marks the Qibla, not the real sun, and one line on the screen says so.
- Next step for marking a prayer from a widget is in the report of builder G: the marks must move to the App Group first.


Bar buttons over a sky use `SkyBarLabel` + `skyBarItem` (`Quran/QuranSky.swift`): a dark or light capsule of our own, because the system's glass can turn light and swallow white words. The mini player has a night ground wherever its words are light.

Status (Dec 24, 22:06 ET)
- Cloud run 51704858078 on 3b644ca is green (all tests, Release build). The separate checker passed it after three rounds; its reports are outside the repo.
- Merged to main; TestFlight build 27 uploaded from main.

Open
- On a 375 point wide phone the day page's bar date only just fits; not seen in a picture.
- Night skin with very large text on Today: the chosen tab is gold on amber glass while Asr is behind the bar.
- App Store Connect warns at upload that builds from April 2027 need a newer iOS SDK than 26.2.
- Not seen on any phone yet: the welcome, Qibla in the hand, widgets on a real Home and Lock Screen, the adhan screen from an alert.
