# iosbible

A Bible reader for iPhone and iPad, written in SwiftUI. It is an iOS port of the reading side of
[androidbible](https://github.com/arganaphang/androidbible) (Alkitab / Bible for Android): it reads
the same `.yes` Bible files and downloads versions from the same server.

The file reader is a separate Swift package, [`BibleKit`](Packages/BibleKit), so other apps can use it.

<p>
  <img src="docs/screenshots/reader.png" width="200" alt="Reading Kejadian 1 with highlights, a bookmark and a note">
  <img src="docs/screenshots/selection.png" width="200" alt="Two verses selected on the sepia theme, with the highlight and action bar">
  <img src="docs/screenshots/dark.png" width="200" alt="Yohanes 3 on the dark theme with words of Jesus in red">
</p>
<p>
  <img src="docs/screenshots/appearance.png" width="200" alt="Appearance settings with live preview and theme choices">
  <img src="docs/screenshots/versions.png" width="200" alt="Version list with installed and downloadable versions">
  <img src="docs/screenshots/marks.png" width="200" alt="My Marks list showing a bookmark">
</p>

## Features

- **Reading:** section headings, words of Jesus in red, italics, poetry indents, and footnotes and
  cross-references that open in a sheet. Cross-references show the target verse and jump to it.
- **Navigation:** book and chapter picker, previous/next buttons and swiping between chapters. The app
  reopens where you left off.
- **Versions:** browse and search the Alkitab version list, download with progress, update and delete.
  Terjemahan Baru downloads automatically on first launch. Everything reads offline once downloaded.
- **Bookmarks, highlights and notes:** tap verses to select them, then bookmark, highlight in one of five
  colours, add a note, copy or share. Marks are stored per verse, so they appear in every version.
  **My Marks** lists them all.
- **Appearance:** Automatic, Light, Sepia, Gray and Dark themes; eight fonts; text size (also by
  pinching the text); and line spacing.

## Requirements

- Xcode 26.5 or later
- iOS 26.5 for the app. The `BibleKit` package itself supports iOS 17 and macOS 14.

## Getting started

Open `iosbible.xcodeproj`, choose an iOS simulator or device, and run. Xcode resolves the local
`BibleKit` package automatically.

From the command line:

```sh
xcodebuild -project iosbible.xcodeproj -scheme iosbible \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build
```

## Project layout

The app uses MVI (Model–View–Intent). Each screen has a **State** struct, an **Intent** enum and a
**Feature** whose `reduce(&state, intent)` returns the next state plus an optional **Effect**
(I/O, observation, follow-up intents). A small `Store` holds the state for SwiftUI; views only read
`store.state` and call `store.send(_:)`. Reducers get their services as injected closures, so they
are unit-tested without the UI, network or disk.

```
iosbible/
  App/                      entry point; AppDependencies wires services into feature stores
  Core/
    MVI/                    Store, Feature, Effect, observation helper
    Persistence/            Marker (SwiftData), MarkerRepository, SettingsRepository
  DesignSystem/             themes, fonts, highlight colours, verse text styling
  Features/
    Reader/                 ReaderFeature (state/intents/reducer), ReaderScreen, Components/
    Versions/               VersionsFeature, VersionsScreen
    Marks/                  MarksFeature + NoteEditorFeature, their screens
    Appearance/             AppearanceFeature, AppearanceScreen
    Navigation/             BookChapterPicker (stateless)
  Debug/                    DEBUG-only launch options
iosbibleTests/              reducer, repository and Store tests (Swift Testing)
Packages/BibleKit/          reusable Swift package
  Sources/BibleKit/           .yes file reader (no networking)
  Sources/BibleKitCatalog/    version list, downloads, installed versions
```

Adding a screen: create `Features/<Name>/<Name>Feature.swift` (state, intents, reducer, a
`Dependencies` struct of closures), a `<Name>Screen.swift` that renders the state, a factory in
`AppDependencies`, and tests in `iosbibleTests/Features/`.

### App tests

```sh
xcodebuild test -project iosbible.xcodeproj -scheme iosbible \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

## BibleKit

`BibleKit` reads YES2 Bible files (`.yes`, or gzip-compressed `.yes.gz`), the format used by
androidbible. It has no dependencies and does no networking.

```swift
import BibleKit

let bible = try Bible(contentsOf: url)
print(bible.info.longName ?? "")                       // "King James Version"

let john3 = try bible.chapter(book: 42, chapter: 3)    // bookId is 0-based: Genesis = 0
let verse = john3.verses[15]                           // John 3:16, with @-markup
print(VerseFormatter.plainText(verse))                 // "For God so loved the world, …"

let formatted = VerseFormatter.format(verse)           // paragraphs and styled runs for your UI
let headings = bible.pericopes(book: 42, chapter: 3)
let footnote = bible.footnote(arif: Ari(book: 0, chapter: 1, verse: 1).field(1))
```

`BibleKitCatalog` adds the downloadable version list (from `api.alkitab.app`, with a bundled copy for
offline use) and `VersionLibrary`, an observable store that downloads, installs and removes versions.

Supported: YES2 sections `versionInfo`, `booksInfo`, `text`, `pericopes`, `xrefs` and `footnotes`,
including Snappy-compressed sections. Not supported: the legacy YES1 format and PDB files.

### Tests

```sh
cd Packages/BibleKit
swift test
```

The tests cover the binary encodings, Snappy and gzip, synthetic YES2 files, verse markup, reference
decoding and a full read of the public-domain KJV (`Tests/BibleKitTests/Fixtures/en-kjv.yes.gz`).

## Debug launch arguments

Debug builds accept these launch arguments (Scheme › Run › Arguments), which help when testing
without tapping through the app:

| Argument | Effect |
|---|---|
| `-debug.download en-web` | Download a version on launch |
| `-debug.select 5,6` | Select verses 5 and 6 of the current chapter |
| `-debug.seedMarks YES` | Add sample highlights, a bookmark and a note to Genesis 1 |
| `-debug.show appearance` | Open a screen: `appearance`, `marks` or `versions` |
| `-reader.ari 256` | Open a chapter (`book << 16 \| chapter << 8`; 256 is Genesis 1) |
| `-reader.theme sepia` | Theme: `system`, `light`, `sepia`, `gray`, `dark` |

Debug builds also show a **Developer** section in the version list for downloading a version by its
code.

## Bible texts and licensing

Bible texts are downloaded from the Alkitab server run by the androidbible project. Each version has
its own copyright. KJV and WEB are public domain; **Terjemahan Baru is © Lembaga Alkitab Indonesia**.
The Alkitab server leaves it out of its public version list, and this app downloads it by default.
Get permission from the copyright holder before distributing a build that includes or downloads it.

The YES2 format handling is ported from [yukuku/androidbible](https://github.com/yukuku/androidbible)
(Apache License 2.0).
