# Fuzzy iOS Implementation Status

Version: 0.2.0
Updated: 2026-07-15

## MVP Result

The current build is a functioning local-first reader MVP, not a planning
shell. A user can import a supported file, read it offline, restore position,
capture selected text, add notes/tags/favorites, review that memory, ask an
offline grounded question, inspect citations, export highlights, and see local
Atlas concepts with their source passages.

## Acceptance Matrix

| Requirement | Status | Implementation note |
| --- | --- | --- |
| Universal iPhone/iPad app | Implemented | Compact tabs; regular-width sidebar and reader inspector |
| Files import | Implemented | Multiple files, security-scoped access, private local copies |
| Share Sheet import | Implemented | Share extension writes to an App Group inbox |
| Duplicate detection | Implemented | Streaming SHA-256 content hash |
| PDF reading | Implemented | PDFKit continuous reader, zoom, page position, selection |
| TXT/Markdown reading | Implemented | Reflowable selectable text with typography controls |
| DRM-free EPUB reading | Partial | Spine extraction and reflow; no Readium CFI/TOC/CSS fidelity |
| Reading-position restore | Implemented | Debounced local SQLite writes and sync operations |
| Highlights and notes | Implemented | Text, locator, note, tags, color, favorite, review state |
| PDF highlight restoration | Implemented | Normalized selection rectangles rendered as PDF annotations |
| Highlight search/export | Implemented | Offline filtering and Markdown activity-sheet export |
| Daily Review | Implemented | SM-2-lite Again/Hard/Good/Easy grading |
| Grounded Ask | Implemented in mock mode | Local keyword retrieval, extractive answer, visible citations |
| Atlas | Implemented as source-backed beta | Recurring terms only; every node has cited passages |
| SQLite persistence | Implemented | Documents, passages, positions, highlights, responses, settings, sync ops |
| Sync readiness | Implemented locally | Protocols and append-only operation queue; no backend calls |
| Local-only privacy | Implemented | No analytics, remote AI, sync, or source upload |

## Verification Snapshot

- The app and Share extension build against the iOS simulator SDK.
- All 13 unit and integration tests pass on an iPhone 17 Pro simulator running
  iOS 26.4.1.
- Launch and layout were visually checked on iPhone 17 Pro and iPad Pro 11-inch
  simulators with no overlapping or truncated controls in the library views.
- The real local `Sapiens.pdf` corpus completed an end-to-end App Group import
  on both phone and tablet. PDFKit reported 439 pages; all 439 were processed,
  435 contained extractable text, and 142,010 words were indexed.
- The imported private copy matched the source file's SHA-256 hash
  (`ae172ae1677d720e03c99295e77dfe8bed27bf61ec3d30af8c2c4c6d54819ab4`),
  and the Share extension inbox was empty after the successful import.

## Known Gaps

- Replace plain-text EPUB extraction with Readium Swift Toolkit before claiming
  publication-grade EPUB support.
- Add OCR for scanned PDFs; current PDF retrieval depends on embedded text.
- Add a document outline and native in-document PDF search UI.
- Add edit history before remote note conflict resolution ships.
- Add hosted/BYOK AI only with Keychain storage and per-request disclosure.
- Implement the backend described in `SYNC_BACKEND_PLAN.md` and keep source blob
  upload opt-in.
- Add widgets, notifications, App Intents, Spotlight, VisionKit scanning, and
  PencilKit after the reader MVP is stable.
