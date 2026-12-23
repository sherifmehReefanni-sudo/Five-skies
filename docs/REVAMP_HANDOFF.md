# Five Skies: revamp handoff (written by Fable, Dec 23, 2026)

For the model Reef runs next (Opus). Read `HANDOFF.md` first: its rules at the top still bind, and its dated sections are the detailed record. This file is the map: where the app stands, what was never finished, and how to run the revamp with parallel teams.

Nothing has been committed since Dec 3, 2026 (commit `ed7a82a`). Build 24 is the latest TestFlight build. If Reef did work elsewhere after that date, it is not in this repo: ask him once.

## 1. The goal

Reef wants the app revamped into the best free app for people coming to Islam and for Muslims who want to read the Quran daily, pronounce it correctly, memorize it and learn to pray. In his words: visually beautiful, more interactive and graphical, intuitive and educational, responsive, feeling like a native iOS app built with the newest Apple technology, with every unfinished piece completed. It is his gift to the Muslim community: free, no ads, tips only.

Done means: every item in section 4 is closed or explicitly handed to Reef, every screen has been seen in both skins in CI screenshots and by Reef on his phone, and no religious text has shipped unreviewed.

## 2. The two phases so far

**Opus phase (Nov 27 to Dec 1).** Foundations: prayer times and alerts, sky themes, widgets, Qibla, tracker, Hijri calendar, Ramadan, Zakat, Tasbih, places; the Quran reader on the bundled Tanzil text with translations, transliteration, tafsir and word meanings through the Quran Foundation (QF) relay; Listen (recitation, follow-along highlight, play modes); Learn (Start here, memorize, review, common words, reading plan, duas from the Quran, prophets in the Quran); hadith (Bukhari, Muslim) and Hisn al-Muslim through the sunnah.com API; New to Islam mode; backup; tip jar.

**Fable phase (Dec 2 to Dec 3, about 40 agents).** Design system with two skins (Mihrab dark, Iznik light) in `FiveSkies/Design`; four tabs (Today, Quran, Learn, You); reader without ayah boxes; Stories section fed by the relay (75 draft items); hadith by surah from Bukhari's Book of Tafsir; on-device narration with the "Five Skies voice" (Supertonic 3 through FluidAudio), queues, lock screen controls; prayer engine corrections (Asr, late Isha, Umm al-Qura in Ramadan, date line, high latitudes); alerts planned many days ahead; saved place and city picker; adhan alarms through AlarmKit with one real recording; memorization, pronunciation practice, daily reading plans, step by step guides; intro, welcome question, Give page, new icon.

Almost all Fable phase code was written without a Mac and checked only by CI and screenshots. Reef confirmed on his phone: the full length alarm sound, and that the voice sounds great. Treat everything else as unverified on a device.

## 3. How to work

**Roles (Reef's agent policy).** The main session plans, decides and integrates; it does small jobs itself. Extra agents only for independence, for parallel work that does not overlap, or for jobs too big for one context. Roles: researcher, builder, verifier (its job is to reject), red team for high stakes decisions, walk-test tester. Never two agents on the same files. Never an agent approving its own work. A failed item goes back through the verifier after the fix.

**Parallel teams.** One round = several builders with strict file ownership, no git inside workers, one integrator pass for hooks, one commit, one push, CI, then look at `ci-screenshots` in both skins (`-FSSkin iznik|mihrab`). The shared brief used in the Fable phase is the pattern to copy: rules, locked files, design tokens, report format.

**What goes ahead without asking, and what stops (Reef's standing rule, Dec 9).** Work that passed an independent verifier and ran clean in CI goes ahead and is reported after, including TestFlight builds to Reef's own internal group. Always stop for his yes: sending any message to anyone; anything with money; App Store submission or outside testers; deleting data; downloading files from outside sources; overriding a verifier's rejection; anything hard to undo.

**His PC.** Helpers live in `C:\Users\sheri\ClaudeWork\FiveSkies`. Since Dec 13 he does not want to double-click them: run them for him on his PC when the session has that access, and read the log. Secrets stay on his PC and in relay settings: never in chat, the repo or logs.

**Checkpoints while running on Opus alone.** Checkpoint 1 (anything touching how Quran text is fetched, stored, split or drawn) and checkpoint 2 (licence terms): do not skip them. Do the work, have a separate verifier agent check the diff against the text rules, keep it on Reef's own TestFlight only, and list it in `HANDOFF.md` under "Needs Fable review before release".

**Apple APIs.** Before using any API newer than iOS 17, look it up (Context7 or Apple's documentation): do not write it from memory. Guard with availability checks so the app still runs on the minimum version.

## 4. What was never finished

**Must fix or verify first**
- Phone checks never reported: an ordinary prayer alert tap opening the app (the adhan router is now the only notification delegate); narration and meanings with the phone locked (Core ML may not run in the background); meaning-after-ayah advancing without skips; city picker; background alert refresh on day 4; intro skip on alert and widget launches.
- Memorization: read the `Learn/Memorize/Hifz*.swift` diff line by line to confirm hidden words never alter the stored Quran string.
- Fajr adhan: `19_Get_Adhan.bat` on his PC is corrected (file name has a double space) but was not rerun; convert the file as the regular one was and set `files.fajr`.
- Narration queue stops when leaving the screen: needs a mini player bar across the app, with "Up next".
- One audio coordinator so recitation, narration, word audio, adhan and recordings never overlap.
- Step by step guides: the how-to content is still several steps per section; reshape to one step per section with `figure` ids, then redeploy.
- Icon: dark and tinted variants not made.
- Audit leftovers (Dec 3 audit): VoiceOver reads Arabic with the English voice (tag `ar`); hadith and Hisn lists not lazy; touch targets under 44 pt; shadows and blurs in scrolling lists and the animated sky with no Low Power check; meaning search runs on every keystroke; tip transactions only heard on the tip screen; fake providers ship in Release; dead code.
- Glossary definitions and other ruling-like copy still typed in Swift (list in the audit, section F): move into the reviewed content file.

**Content (never in this repo; on his PC as `stories.json`, deployed with `18_Deploy_Stories.bat`)**
- 75 draft items, each batch checked by a separate verifier, none read by a scholar. `reviewed` stays false.
- Not written: Islamic history, more companions, Tasbih phrase meanings, a fuller seerah.
- Open for a scholar: debts after accepting Islam, which prayers are aloud, raising hands at ruku, the high latitude rule and its jump date, Umm al-Qura on the eve of Ramadan, verse-level hadith links, whether any fund may be called zakat-eligible.
- AMJA: a referral request went through their contact form on Dec 1; the 16 ruling questions were never sent. The tester gate stands: no outside testers until a scholar has answered.

**Waiting on people**
- Adhan reciter: the recording in the app carries only the uploader's public domain mark. A request to him and four other reciters is drafted in `ADHAN_BETTER_SOURCES_2026-12-03.md` on the PC. Nothing sent.
- Give page: seven charities listed; eight more held for Reef to read their notes; a lawyer should look before public release.
- Voice licence (OpenRAIL-M): accepted for testing; a lawyer's look before public release.
- His first name sits in old git history (`TrustTests.swift`): his call whether to scrub.

**Missing features, ranked by value**
1. Offline recitation downloads (QF terms allow it under five conditions recorded in `docs/PHASE_B_PLAN.md`).
2. Mushaf page view (page data exists; needs layout and a licensed font decision).
3. Search in Arabic and transliteration; notes and bookmark folders.
4. Tajweed colouring from a licensed source only.
5. Lock screen widgets, a Live Activity for the next prayer, App Intents and Siri.
6. iPad layout, Apple Watch, CarPlay audio.
7. Localisation: no string catalog exists yet (Arabic, Urdu, Indonesian, Turkish, French).

## 5. The revamp: teams and ownership

Run these in parallel. Each team is one builder (or a few on disjoint files) plus the shared verifier. Adjust folders to what you find.

| Team | Owns | Aim |
|---|---|---|
| A. Design and motion | `FiveSkies/Design`, shared components | Native feel: current system materials and glass on new iOS with a fallback, symbol animations, haptics, zoom and scroll transitions, one spacing and type scale, a component gallery screen for screenshots |
| B. Today and glanceable | `Today`, `FiveSkiesWidgets`, `WidgetSupport`, `Notifications` (not adhan) | Today as a living dashboard; interactive and lock screen widgets; Live Activity for the next prayer; polar and fallback states made clear |
| C. Quran | `Quran`, `Translations` | Mushaf page view, search, bookmarks and notes, offline audio; checkpoint 1 applies |
| D. Listen and voice | `Listen`, `Narration`, adhan files | Audio coordinator, app-wide mini player, queue across screens, Fajr adhan, voice warm-up, CarPlay if entitled |
| E. Learn | `Learn`, `Stories`, `Daily` | Interactive lessons: one step per screen with figures, progress map, gentle checks for understanding fed only by reviewed content, memorization and pronunciation polish |
| F. Library and content | `Hadith`, `Give`, relay, content files on the PC | Lazy lists, hadith reading comfort, content pipeline with writer then verifier, how-to reshape, history and companions drafts |
| G. Platform | `App`, `Settings`, `Trust`, `Location`, project files | App Intents, string catalog, iPad layout, accessibility pass, performance, privacy manifest and page |
| H. Verifier and tests | tests, UI tests, screenshot review | Rejects work; adds tests; walks every screen in both skins and at large text; never builds features |

Suggested order: round 0, the "must fix or verify first" list with the audit leftovers; round 1, teams A, B, D, G in parallel (they touch different folders); round 2, C, E, F on top of A's components; then polish rounds driven by Reef's phone feedback.

## 6. Decisions to ask Reef once, at the start

1. Minimum iOS version: stay on 17, or raise it so newer design and system features need fewer fallbacks. Recommendation: keep 17 or 18 as the floor and add the newest features behind availability checks; he tests on the latest iOS.
2. Which held charities go on the Give page.
3. Whether to send the drafted request to the adhan reciter, and the 16 questions to AMJA.
4. Any work he did after Dec 3 that is not in this repo.

## 7. Reporting

After each round add a dated section to `HANDOFF.md`: what was built, what the verifier rejected and how it was fixed, what is unverified, what Reef must test on his phone, open items as now, next, later. Bottom line first, plain words, short, no em dashes.
