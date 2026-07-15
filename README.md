# Fuzzy iOS

Fuzzy is a local-first reading workspace for iPhone and iPad. It is built for
PDFs, DRM-free EPUBs, Markdown, and text files that you control: read offline,
save durable highlights, review them with spaced repetition, ask questions with
visible source passages, and inspect source-backed concepts in Atlas.

This repository contains a working SwiftUI MVP, its Share extension, tests, the
mobile product requirements, and the proposed mobile/desktop sync protocol.

## What Works

- Import from Files, AirDrop-backed Files providers, and the iOS Share Sheet
- SHA-256 duplicate detection and private on-device file copies
- PDFKit reader with zoom, continuous pages, selection, page restoration, and
  persisted visual highlights
- Reflowable TXT, Markdown, and DRM-free EPUB reading with typography and theme
  controls
- Searchable highlights with notes, tags, favorites, colors, source jumps, and
  Markdown export
- Offline Daily Review with Again, Hard, Good, and Easy scheduling
- Offline mock Ask that retrieves local passages and always exposes citations
- Source-backed Atlas concepts with explicit complete/partial indexing state
- Adaptive iPhone tab bar, iPhone reader toolbar, iPad sidebar, and reader
  inspector
- SQLite persistence for documents, passages, positions, highlights, settings,
  AI responses, and a future-sync operation queue
- No analytics, secrets, backend calls, or document uploads

## Honest Boundaries

- EPUB support extracts the package spine into a clean reflowable text reader.
  It does not yet provide Readium CFI locators, a table of contents, publisher
  CSS, media overlays, or complex layout fidelity.
- Fuzzy does not bypass Kindle or Apple Books DRM. MOBI/AZW3 and locked store
  purchases are not readable.
- DOCX is recognized but not readable in this MVP.
- Ask is deterministic and offline. It is useful for retrieval demos, but it is
  not a hosted language model.
- Sync operations are queued locally; no sync account or backend is connected.
- Widgets, camera scan/OCR, PencilKit ink, notifications, Spotlight, and App
  Shortcuts remain post-MVP work.

See [Implementation Status](docs/IMPLEMENTATION_STATUS.md) for the acceptance
matrix and [PRD](docs/PRD.md) for the full product direction.

## Requirements

- macOS with Xcode 16 or newer
- iOS 17+ simulator runtime or device
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.42+

ZIPFoundation 0.9.20 is the only Swift package dependency. SQLite, PDFKit,
CryptoKit, NaturalLanguage, SwiftUI, and UIKit are native frameworks.

## Build

```bash
brew install xcodegen
xcodegen generate
open FuzzyIOS.xcodeproj
```

Select the `FuzzyIOS` scheme and an iPhone or iPad simulator. The generated
`.xcodeproj` is intentionally ignored; `project.yml` is the project source of
truth.

The app and Share extension use this App Group:

```text
group.com.rushilgangisetty.fuzzyios
```

Add that capability to both bundle identifiers in your Apple Developer account
before running on a signed physical device. Simulator builds do not require a
paid account.

## Test

```bash
xcodegen generate
DEVICE_ID=$(xcrun simctl list devices available | grep -E 'iPhone' | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
xcodebuild \
  -project FuzzyIOS.xcodeproj \
  -scheme FuzzyIOS \
  -destination "platform=iOS Simulator,id=$DEVICE_ID" \
  test
```

The test suite covers SQLite round trips, sync-op creation, reading positions,
review scheduling, file detection and hashing, TXT and EPUB indexing, rejected
Share imports, empty-text handling, grounded citations, Atlas provenance, and
privacy-aware Markdown export.

If Xcode has an SDK but no simulator runtime, install one from Xcode Settings >
Components or run:

```bash
xcodebuild -downloadPlatform iOS -architectureVariant arm64
```

For compiler-only verification when no runtime is registered:

```bash
xcodebuild -quiet \
  -project FuzzyIOS.xcodeproj \
  -target FuzzyIOSTests \
  -sdk iphonesimulator \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO \
  CONFIGURATION_BUILD_DIR=/tmp/fuzzy-ios-test-products \
  EXCLUDED_SOURCE_FILE_NAMES='*.xcassets' \
  ASSETCATALOG_COMPILER_APPICON_NAME='' \
  build
```

## Architecture

```text
FuzzyIOS/App                 app state and adaptive navigation
FuzzyIOS/Core/Models         sync-ready domain models
FuzzyIOS/Core/Persistence    SQLite store and app-container paths
FuzzyIOS/Core/Services       import, indexing, Ask, Atlas, review, export, sync contracts
FuzzyIOS/Features            Library, Reader, Highlights, Review, Atlas, Settings
FuzzyShareExtension          mobile Share Sheet capture
Shared                       app-group inbox shared by app and extension
FuzzyIOSTests                behavior and persistence tests
docs                         PRD, mobile features, and sync backend plan
```

The backend plan is intentionally decoupled from the MVP. The app writes
append-only local operations today, allowing a later Supabase/Postgres sync
service to move reading memory before users opt into encrypted document upload.

## Product Documents

- [Full PRD](docs/PRD.md)
- [Mobile-only features](docs/MOBILE_ONLY_FEATURES.md)
- [Implementation status](docs/IMPLEMENTATION_STATUS.md)
- [Mobile/desktop sync backend](docs/SYNC_BACKEND_PLAN.md)
- [Original one-shot implementation prompt](docs/ONE_SHOT_PROMPT_GPT_SOL_5_6.md)

## License

MIT. See [LICENSE](LICENSE).
