# One-Shot Build Prompt For GPT Sol 5.6

> Historical build prompt: the 0.2 MVP has now been implemented. Keep this as a
> reusable audit/rebuild prompt; use `IMPLEMENTATION_STATUS.md` for current
> product truth.

Use this prompt from the root of the `fuzzy-ios` repo.

```text
You are GPT Sol 5.6 acting as a senior iOS engineer, product engineer, and local-first systems architect. Build the first real implementation of Fuzzy iOS in this repository.

Context:
- This repo is `/Users/rushilgangisetty/Desktop/Projects/fuzzy-ios`.
- Fuzzy iOS is the native iPhone/iPad version of Fuzzy, a local-first AI reading workspace.
- Read these files completely before coding:
  - README.md
  - docs/PRD.md
  - docs/MOBILE_ONLY_FEATURES.md
  - docs/SYNC_BACKEND_PLAN.md
  - project.yml
- The existing desktop Fuzzy product is an Electron/TypeScript/SQLite app with local-first document import, highlights, spaced repetition, study tools, grounded AI, and Atlas concept graph ambitions.
- Do not modify the desktop Fuzzy repo.
- Do not claim or implement DRM circumvention. Fuzzy supports user-owned and DRM-free files only.
- Do not put API keys or secrets in source code.
- Keep source documents local by default.

Mission:
Implement a production-quality iOS MVP that proves Fuzzy is a better mobile learning reader than Apple Books or Kindle for user-owned documents. The app should run on iPhone and iPad, import user files, read PDFs and at least one reflowable text format, save local reading state, create highlights/notes, review highlights, and expose a grounded Ask surface in mock mode.

Non-negotiable product principles:
1. Book first: the reader is the main surface.
2. Source grounded: AI answers must show cited source passages, even in mock mode.
3. Local first: no source document leaves the device unless user explicitly enables sync later.
4. Mobile native: use iOS idioms, not a desktop UI copy.
5. Review is core: highlights become memory objects.
6. Honest support: no locked Kindle or Apple Books purchase import claims.

Technical direction:
- SwiftUI app, iOS/iPadOS 17+.
- Use XcodeGen project.yml or replace it with a reliable native Xcode project if needed.
- Use native Apple frameworks first.
- Use PDFKit for PDF MVP.
- Use a clean reflowable reader for TXT/Markdown MVP.
- Add EPUB with Readium Swift Toolkit if feasible within the one-shot. If not feasible, create an explicit adapter protocol and placeholder with TODOs.
- Use SQLite through GRDB if package integration is stable; otherwise use SQLite.swift or a small direct SQLite wrapper.
- Use Keychain for future secrets.
- Use no backend in the MVP, but implement sync-ready local models and a protocol-shaped `SyncEngine`.
- Use mock AI provider only in the MVP unless BYOK setup can be done safely.
- Add tests for core persistence, review scheduling, file type detection, and sync op creation.

Required app surfaces:
1. Library
   - List imported documents.
   - Show title, author if available, file type, progress, last opened.
   - Import from Files through UIDocumentPicker or SwiftUI fileImporter.
   - Deduplicate by content hash.
   - Let user open a document.

2. Reader
   - PDF reader using PDFKit.
   - Text/Markdown reader with adjustable typography.
   - Restore reading position.
   - Highlight selected text where technically feasible.
   - For PDFKit selection, store selected text and page locator.
   - Reader toolbar: search, typography, Ask, highlight list.
   - iPhone: use bottom sheets for Ask and reader settings.
   - iPad: use NavigationSplitView or inspector layout.

3. Highlights
   - Save selected text, note, tags, favorite state, source locator.
   - Highlight library view.
   - Search/filter highlights.
   - Jump from highlight to document.
   - Export highlights to Markdown.

4. Daily Review
   - Due review queue.
   - SM-2-lite scheduler with Again, Hard, Good, Easy grades.
   - Review state persisted locally.
   - Review cards can be generated from highlights.

5. Ask
   - Mock provider required.
   - Ask current document.
   - Retrieve relevant local passages with keyword search at minimum.
   - Display answer plus cited passages.
   - Explain selected text.
   - No network calls in mock mode.

6. Settings
   - Local-only mode display.
   - AI mode: Mock and BYOK placeholder.
   - Sync: Off by default, coming soon, with explanation.
   - Privacy section.

7. Atlas Placeholder
   - Do not build a fake decorative graph.
   - Build a source-backed concept list placeholder from local extracted terms or mock fixtures.
   - Each concept must show source passages.
   - Mark Atlas as beta/not fully indexed when appropriate.

8. Sync Readiness
   - Implement local sync metadata fields and an operation queue.
   - Create protocols:
     - SyncEngine
     - SyncClient
     - ConflictResolver
     - BlobSyncPolicy
   - No real backend calls required.
   - Include local unit tests that show creating/updating highlight writes a sync op.

Required local data model:
- Document
- DocumentPage or Passage
- ReadingPosition
- Highlight
- ReviewCard or ReviewState
- AIResponse
- AtlasNode
- SyncOp
- AppSettings

Required file handling:
- Supported extensions for MVP: pdf, txt, md, markdown.
- Recognize future extensions: epub, docx, mobi, azw3.
- Store imported copies in app container.
- Store content hash.
- Use security-scoped access correctly when importing external files.
- Do not block UI during import/indexing.

Required quality:
- App must build.
- Tests must pass.
- No placeholder marketing landing page.
- No secrets.
- No hardcoded local machine paths except in docs.
- No undocumented network calls.
- No broad dependency sprawl.
- Keep UI polished, calm, and reader-first.
- Avoid a one-color purple/blue gradient-heavy design.
- Use native system icons where appropriate.
- Respect Dynamic Type and Reduced Motion.

Implementation steps:
1. Inspect the repo and docs.
2. Decide whether to keep XcodeGen or create a checked-in Xcode project.
3. Add package dependencies only when needed and stable.
4. Implement persistence first.
5. Implement file import and document hashing.
6. Implement PDF and text reader.
7. Implement highlights and review scheduling.
8. Implement mock Ask with local passage retrieval and cited output.
9. Implement sync-op queue and protocols.
10. Improve iPhone/iPad layout.
11. Add tests.
12. Run verification.
13. Update README with exact run/test commands and known limitations.

Expected verification commands:
- xcodegen generate
- xcodebuild -scheme FuzzyIOS -destination 'platform=iOS Simulator,name=iPhone 16' build
- xcodebuild -scheme FuzzyIOS -destination 'platform=iOS Simulator,name=iPhone 16' test

If the named simulator is unavailable:
- List simulators.
- Pick an available iPhone simulator.
- Report the exact simulator used.

Acceptance criteria:
- Fresh clone can generate/open/build the app.
- User can import a PDF or TXT/Markdown file.
- User can read it offline.
- User can resume reading position.
- User can create and view a highlight.
- User can review a highlight.
- User can ask a mock grounded question and see cited passages.
- User can export highlights as Markdown.
- Sync is off by default but local sync ops are created for future backend use.
- PRD claims and README status match what is actually implemented.

When finished:
- Give a concise summary of implemented features.
- List exact files changed.
- List commands run and results.
- List known gaps honestly.
- Do not overclaim EPUB, Kindle, Apple Books, AI, sync, or Atlas if they are partial.
```

## Notes For The Human Operator

Use the prompt above when you want a large implementation pass. After it runs,
review for these common failure modes:

- It may overclaim EPUB support without real Readium integration.
- It may fake citations instead of storing passages.
- It may build a pretty Atlas graph with no source provenance.
- It may forget iPad-specific layout.
- It may accidentally make sync seem enabled.
- It may implement a cloud call in mock mode.
- It may ignore security-scoped file access.
- It may fail to update the README with actual commands.

The strongest bounded first pass is:

1. PDF plus TXT/Markdown.
2. Local SQLite.
3. Highlights.
4. Review scheduler.
5. Mock Ask with citations.
6. Sync-op queue but no backend.
