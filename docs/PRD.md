# Fuzzy iOS PRD

Version: 0.2

Owner: Rushil Gangisetty

Status: MVP implemented and validated

Last updated: 2026-07-15

## Current Implementation

The 0.2 MVP now implements the local reader, Files and Share Sheet import,
SQLite persistence, PDFKit reading, reflowable text/Markdown/DRM-free EPUB,
highlights and notes, Daily Review, offline cited Ask, source-backed Atlas, and a
local future-sync queue. `IMPLEMENTATION_STATUS.md` is the source of truth for
what is complete and what remains partial. In particular, EPUB is currently a
spine-to-reflow extraction path rather than a full Readium implementation, and
no remote AI or sync backend is enabled.

## 1. Executive Summary

Fuzzy iOS is a native iPhone and iPad reading workspace for user-owned
documents. It turns PDFs, EPUBs, articles, notes, papers, and personal books
into a living reading system: read, highlight, ask grounded questions, review
important ideas, build study materials, and map concepts back to exact sources.

The product should not compete with Apple Books or Kindle on store inventory,
DRM, or publisher ecosystems. It should compete on understanding, memory,
research workflow, privacy, and interoperability.

The simplest pitch:

> Fuzzy iOS is an AI-native, local-first reading app for files you control. It
> helps you understand hard reading, remember your highlights, and turn books
> and PDFs into cited knowledge.

## 2. Why This Should Exist

Apple Books is good for casual reading, PDFs, purchased books, sync, and a
simple library. Kindle is good for Amazon books, cross-device reading position,
and store-backed convenience. Neither is built around deep study of user-owned
documents.

Fuzzy can become better by solving a different job:

- "I have a dense PDF or book and need to understand it."
- "I highlight things but never review them."
- "I need cited answers from this document, not generic AI summaries."
- "I want my notes, highlights, study cards, and research evidence in one
  workspace."
- "I want my personal reading memory to be local-first and exportable."

Fuzzy's desktop product already points in this direction: local persistence,
document import, grounded AI, highlights, spaced repetition, study packs,
evidence search, and Atlas-style graph understanding. Fuzzy iOS should make
that power feel natural on mobile.

## 3. Product Thesis

Reading apps are usually passive surfaces. Fuzzy iOS should be an active
understanding layer:

1. The book remains central.
2. Every AI answer must cite a source passage.
3. Highlights become reviewable memory, not storage clutter.
4. The app should work offline for reading, search, highlights, and review.
5. Sync should be explicit, private, and resilient.
6. iPad should feel like a research desk.
7. iPhone should feel like a fast, focused companion.

## 4. Target Platforms

### Required

- iPhone running iOS 17 or newer
- iPad running iPadOS 17 or newer

### Later

- Apple Vision Pro reader mode
- Mac Catalyst only if it helps share Swift code with future native macOS work

### Non-goal

- Android in the first product generation
- Web reader as a primary reading surface

## 5. Audience

### Primary Users

Students:

- Read textbooks, papers, PDFs, EPUBs, lecture notes, and articles.
- Need summaries, quizzes, flashcards, and explanations.
- Care about citation, search, and comprehension.

Self-directed technical learners:

- Read docs, papers, books, blog exports, and long-form notes.
- Need prerequisite maps, glossaries, and concept graphing.

Researchers and builders:

- Compare sources.
- Extract evidence for essays, projects, and technical writing.
- Need exportable notes and source-backed claims.

Power readers:

- Want better highlight review, organization, and search than default reading
  apps provide.

### Secondary Users

Casual readers who want a prettier, calmer, more adaptive local reader for
personal files.

## 6. Positioning

### Category

AI-native local-first reading workspace.

### Alternatives

- Apple Books
- Kindle
- Readwise Reader
- LiquidText
- MarginNote
- GoodNotes and Notability for PDF markup
- Zotero and Obsidian for research storage

### Differentiation

Fuzzy iOS should be:

- More learning-oriented than Apple Books
- More file-open and exportable than Kindle
- More source-cited than generic AI chat
- More reader-native than Obsidian
- More memory-oriented than PDF annotators
- More private and local-first than cloud-first AI readers

## 7. Product Principles

### 7.1 Book First

The reader must never feel like a chatbot with a document bolted on. Reading is
the main act. AI, Atlas, review, and notes should orbit the text.

### 7.2 Source Grounding

AI output without citations is not a Fuzzy answer. Every answer should include
page, location, section, passage, or highlight references whenever the source
material supports it.

### 7.3 Local By Default

Imported documents stay on the device unless the user enables sync. Metadata,
highlights, and review state can sync independently from source files.

### 7.4 Mobile Native

Do not copy the desktop UI. Use iOS affordances: Share Sheet, document picker,
bottom sheets, haptics, PencilKit, widgets, App Shortcuts, Spotlight, background
tasks, and iPad split views.

### 7.5 Review Is Core

A highlight is a future memory object. The app should make it natural to tag,
review, favorite, search, export, and resurface highlights.

### 7.6 Honest Content Support

Support user-owned and DRM-free documents. Do not claim to import locked Kindle
or Apple Books purchases. Import Kindle clippings and exported highlights where
available.

## 8. Supported Content

### P0 Formats

- PDF
- EPUB
- Plain text
- Markdown

### P1 Formats

- DOCX
- MOBI and AZW3 if DRM-free and technically readable
- HTML or web article export
- Images through scan-to-PDF or OCR

### P2 Formats

- OPML reading lists
- Zotero exports
- Readwise exports
- Kindle clipping files
- Apple Books exported highlights where user-provided

### Unsupported

- DRM-locked Kindle purchases
- DRM-locked Apple Books purchases
- Circumvention of publisher or platform restrictions

## 9. Core Jobs To Be Done

### JTBD-1: Import

When I receive or download a PDF, EPUB, article, or book file on my phone, I want
to send it to Fuzzy instantly so I can read and study it later.

### JTBD-2: Read Comfortably

When I open a document, I want a clean, adjustable, distraction-light reading
view that remembers my position and works offline.

### JTBD-3: Ask With Evidence

When I am confused, I want to ask a question and get an answer grounded in the
current book, with cited passages.

### JTBD-4: Capture

When I select meaningful text, I want to highlight, annotate, tag, and save it
quickly without breaking reading flow.

### JTBD-5: Remember

When I return later, I want Fuzzy to remind me of important highlights through a
small daily review queue.

### JTBD-6: Study

When I need to prepare for an exam, meeting, interview, or writing task, I want
Fuzzy to generate summaries, flashcards, quizzes, concepts, and glossaries from
the source material.

### JTBD-7: Connect Ideas

When a topic is hard, I want to see concepts, prerequisites, claims, and
relationships as an Atlas graph that points back to exact source passages.

### JTBD-8: Move Between Devices

When I read on mobile and desktop, I want my position, highlights, review state,
and study artifacts to sync without giving up control over source documents.

## 10. MVP Scope

The MVP should prove that Fuzzy is a better mobile learning reader, not just a
nice shell.

### P0 MVP Requirements

- Native SwiftUI iOS app
- Universal iPhone and iPad target
- Import PDF, EPUB, Markdown, and TXT files from Files and Share Sheet
- Local library with metadata, progress, and recents
- PDF reader with text selection where possible
- EPUB/reflowable reader with adjustable typography
- Reading position restore
- Highlight and note creation
- Highlight library with search, tags, favorites, and source filter
- Daily Review queue using a simple SM-2 style scheduler
- Local SQLite database
- Settings for local-only mode and optional AI provider configuration
- Mock AI mode for demos and testing without an API key
- Grounded Ask panel for current document with citations
- Export highlights to Markdown
- iPhone bottom-sheet tutor
- iPad NavigationSplitView layout
- Basic privacy copy and explicit sync disabled state

### P1 Requirements

- Study pack generation
- Flashcards and quizzes
- Glossary and summary views
- Atlas v1 concept map for one document
- Spotlight indexing for document titles and highlights
- App Shortcuts for "Import to Fuzzy", "Review due highlights", and "Ask Fuzzy"
- Home screen widget for due reviews and continue reading
- Focus session timer with reading streaks
- Camera scan to PDF
- OCR for scanned PDFs/images
- iCloud or custom sync beta
- Desktop sync adapter plan implemented in protocol form

### P2 Requirements

- Multi-document projects
- Research workspace
- Essay/evidence export
- Advanced Atlas graph with prerequisite recommendations
- PencilKit margin annotations
- Apple Pencil hover affordances on iPad
- Live Activity for timed focus session
- Safari extension or share extension for clean article capture
- Readwise/Obsidian/Notion export targets
- Audio read-aloud and synchronized text tracking

## 11. Mobile Information Architecture

### Main Tabs

Library:

- Recents
- Collections
- Imports
- Continue Reading
- Search
- Source filters

Review:

- Due highlights
- Due flashcards
- Favorite passages
- Review history

Atlas:

- Active document graph
- Library-wide concepts
- Open questions
- Prerequisite map

Settings:

- AI provider
- Local-only mode
- Sync
- Appearance
- Export
- Privacy

### Reader Chrome

Required actions:

- Back to library
- Search in document
- Table of contents
- Font/theme controls
- Highlight tools
- Ask
- Atlas
- Study
- More menu

On iPhone, advanced tools should appear as bottom sheets or a compact command
menu. On iPad, tools can sit in sidebars and inspector panels.

## 12. iPhone UX

The iPhone experience should be fast and thumb-friendly.

### Reading

- Full-screen reading by default
- Tap center to show chrome
- Bottom toolbar with search, Ask, highlight, and settings
- Bottom-sheet tutor and notes
- One-handed page/scroll controls
- Haptic confirmation for highlight save and review grading
- Optional vertical scrolling for PDFs and reflowable content

### Capture

- Selection menu: Highlight, Note, Ask, Define, Add to Review
- Quick tag chips after highlight
- Voice note for a highlight as P2

### Review

- Swipeable cards
- Four grades: Again, Hard, Good, Easy
- Offline notifications for due review
- Small daily goal

### AI

- Ask panel as sheet
- Shows retrieved passages before or alongside answer
- Follow-up suggestions
- "Explain this page", "Quiz me", "Find the claim", "Summarize to 3 bullets"

## 13. iPad UX

The iPad experience should feel like a study desk.

### Layout

- NavigationSplitView
- Left sidebar: library, document outline, collections
- Center: reader
- Right inspector: Ask, notes, highlights, Atlas, study
- Drag handles and resizable panels where feasible
- Multiwindow support for two documents or one document plus Atlas

### Apple Pencil

- PDF margin notes
- Freeform ink layer for PDFs
- Tap highlight with Pencil
- Pencil hover previews on supported hardware

### Keyboard

- Command shortcuts
- External keyboard navigation
- Search and command palette

### Multitasking

- Split View and Stage Manager friendly
- Drag-and-drop files into library
- Drag highlights out as Markdown snippets

## 14. Import Requirements

### Sources

- Files app
- Share Sheet
- AirDrop
- Mail attachments
- Safari downloads
- iCloud Drive
- Dropbox/Google Drive/OneDrive through Files providers
- Camera scan
- Clipboard text

### Import Flow

1. User chooses or shares file.
2. Fuzzy detects file type.
3. Fuzzy copies or security-bookmarks the file depending on source and user
   setting.
4. Fuzzy computes a content hash.
5. Fuzzy dedupes existing library items.
6. Fuzzy extracts metadata.
7. Fuzzy creates library record immediately.
8. Fuzzy indexes text in background.
9. Fuzzy shows indexing state.

### Import States

- Queued
- Copying
- Extracting metadata
- Indexing text
- Building embeddings
- Building Atlas
- Ready
- Needs attention
- Failed

### Acceptance Criteria

- Importing a 400-page PDF should not freeze the UI.
- User can start reading before full indexing completes.
- Duplicate files should not create duplicate library entries unless the user
  chooses "Import as copy".
- Failed extraction should still preserve the original file in the library if
  the reader can open it.

## 15. Reader Requirements

### PDF

- Render with native PDFKit for MVP unless performance requires a commercial SDK.
- Support page navigation, zoom, search, selection, bookmarks, and highlight
  anchoring.
- Store page-level text extraction for retrieval and citation.
- Preserve page number citations.
- Support scanned PDFs through OCR later.

### EPUB/Reflowable

- Use Readium Swift Toolkit or equivalent mature EPUB engine.
- Support table of contents, location anchors, adjustable typography, themes,
  selection, highlights, and progress.
- Preserve canonical location references, not just visual page numbers.

### Typography

- Font family
- Font size
- Line height
- Margins
- Theme
- Bold text
- Dyslexia-friendly font option
- Scroll/page mode

### Accessibility

- Dynamic Type
- VoiceOver labels
- Reduced motion
- High contrast
- Voice Control
- Switch Control
- Speak Selection
- Reader themes with contrast checks

## 16. Highlight And Annotation Requirements

### Highlight Model

Fields:

- id
- document_id
- source_kind
- source_title
- selected_text
- note
- tags
- color
- is_favorite
- locator_json
- page_number or epub_locator
- created_at
- updated_at
- review_state

### Highlight Actions

- Create
- Edit note
- Tag
- Favorite
- Delete
- Search
- Filter
- Export
- Add to review
- Ask about this
- Create flashcard
- Jump to source

### Review Integration

Every highlight can enter a review queue. Default behavior:

- User-created highlights enter review unless disabled.
- Imported highlights enter review only when user opts in.
- Favorites are prioritized.
- Review grading updates due date and ease.

## 17. AI Requirements

### Modes

Mock:

- Deterministic demo behavior.
- No network.
- Required for tests and App Store screenshots.

Bring-your-own-key:

- User stores key in Keychain.
- Provider options can include OpenAI-compatible APIs.
- Requests include only relevant passages and user-selected text.

Optional hosted relay:

- Later option for subscription accounts.
- Must not be required for local reading.

### AI Features

P0:

- Ask current document
- Explain selected text
- Summarize page/section
- Generate cited answer with passages

P1:

- Generate study pack
- Build glossary
- Create quiz
- Generate flashcards
- Extract claims

P2:

- Atlas graph extraction
- Multi-document synthesis
- Essay outline from evidence
- Reading coach based on confusion signals

### AI Output Rules

- Cite sources.
- Show uncertainty.
- Do not claim support when retrieval is weak.
- Never fabricate page numbers.
- Let user inspect retrieved passages.
- Preserve privacy warnings for sensitive documents.

## 18. Atlas Requirements

Atlas is the concept graph mode. It should help users understand hard material.

### V1 Nodes

- concept
- claim
- method
- question
- person
- work
- dataset
- metric

### V1 Edges

- requires
- supports
- contradicts
- defines
- contrasts_with
- example_of
- part_of
- mentioned_in

### V1 Views

- Document concept list
- Concept detail panel
- Source passages for each node
- Prerequisites
- Open questions
- "Read this next" recommendation

### Acceptance Criteria

- Every node must have source passages.
- User can jump from concept to exact source location.
- Graph extraction state is visible.
- Partial indexing cannot be presented as full-book readiness.

## 19. Study Requirements

### Study Pack

Generated from document, selection, chapter, or collection.

Includes:

- Summary
- Key concepts
- Flashcards
- Quiz questions
- Important highlights
- Confusing areas
- Suggested review plan

### Quiz

- Multiple choice
- Short answer
- Reveal explanation
- Cite source
- Track attempts

### Flashcards

- Question
- Answer
- Source citation
- Review state
- User-editable

## 20. Search Requirements

### Scopes

- Current document
- Library
- Highlights
- Notes
- Atlas concepts
- Study cards

### Modes

- Keyword search
- Fuzzy search
- Semantic search after embeddings are built
- Filter by file type, tag, date, author, and collection

### Acceptance Criteria

- Search works offline.
- Search results show source title and location.
- Tapping a result jumps to the reader.

## 21. Mobile-Only Features

The full mobile-only feature spec lives in `MOBILE_ONLY_FEATURES.md`. Highest
priority mobile-only features:

- Share Sheet import
- App Shortcuts
- Home screen widgets
- Spotlight indexing
- Offline review notifications
- Camera scan
- iPad Pencil annotations
- iPad multiwindow
- Haptics
- Live Activity for focus sessions later

## 22. Privacy And Security Requirements

### Required

- Documents stay local by default.
- AI keys stored in Keychain.
- No source document upload unless user enables sync or hosted AI.
- Per-request disclosure of what text is being sent when AI is used.
- Clear sync controls.
- Ability to delete all local data.
- Ability to export user data.

### Sync Security

- Sync should support end-to-end encryption for document blobs and user notes.
- Metadata sync can be encrypted as well.
- Device keys should live in Keychain or macOS Keychain.
- Recovery key or passphrase required for account recovery if E2EE is enabled.

## 23. Sync Requirements

Detailed architecture lives in `SYNC_BACKEND_PLAN.md`.

### Syncable Objects

- Documents metadata
- Reading position
- Highlights
- Notes
- Tags
- Review state
- Study packs
- Quiz attempts
- Atlas graph records
- Settings
- Optional encrypted document blobs

### Sync Modes

Local only:

- Default.
- No backend.

Metadata sync:

- Sync reading memory and annotations.
- Do not upload source files.

Full sync:

- Upload encrypted document blobs for cross-device reading.
- User opt-in per library or per document.

### Conflict Rules

- Highlights are append-first.
- Notes use last-writer-wins with edit history.
- Reading position keeps max progress plus last active location.
- Review state uses latest review event.
- Deleted documents become tombstones before permanent purge.

## 24. Analytics And Metrics

No invasive tracking. Product metrics should be local-first or privacy-safe.

### User Value Metrics

- Imports completed
- Reading sessions completed
- Highlights created
- Review cards completed
- Questions answered with citations
- Study packs generated
- Return to source from answer
- Daily review retention

### Quality Metrics

- Import success rate
- Indexing completion rate
- AI citation coverage
- Search result click-through
- Crash-free sessions
- Time to first readable page
- Time to first cited answer

### Privacy Rule

Do not collect document contents, highlights, notes, or question text without
explicit opt-in and clear purpose.

## 25. Release Milestones

### Milestone 0: Repo And Product Contract

- SwiftUI scaffold
- PRD
- Sync plan
- One-shot implementation prompt

### Milestone 1: Local Reader MVP

- Project builds
- File import
- Local SQLite
- PDF reader
- EPUB reader
- Position restore
- Highlights
- Basic library

### Milestone 2: Learning MVP

- Review queue
- Highlight library
- Ask with citations
- Mock and BYOK AI
- Markdown export

### Milestone 3: iPad Study Desk

- iPad split layout
- Inspector panels
- Study packs
- Glossary
- Keyboard shortcuts

### Milestone 4: Atlas Beta

- Concept extraction
- Source-backed graph
- Concept detail
- Read-next recommendation

### Milestone 5: Sync Beta

- Account/device model
- Metadata sync
- Desktop adapter
- Optional encrypted blobs

### Milestone 6: App Store Beta

- Accessibility pass
- Privacy labels
- Crash handling
- TestFlight
- App Store screenshots
- Review-safe copy around AI and content support

## 26. Risks

### Technical Risks

- EPUB selection/highlight anchoring can be complex.
- PDFKit may struggle with very large or annotation-heavy PDFs.
- Background indexing can drain battery if not carefully scheduled.
- Semantic search and embeddings on mobile may be expensive.
- Cross-platform sync is much harder than single-device local state.

### Product Risks

- Too many features can bury the reader.
- AI can feel untrustworthy without excellent citations.
- Users may expect Kindle purchase import, which is not supportable.
- Sync privacy must be explained simply.

### Mitigations

- Start with local reader and highlights.
- Keep Atlas behind explicit build state.
- Make citations visible and inspectable.
- Use mock AI for deterministic development.
- Make sync opt-in and staged.

## 27. Open Questions

- Should the first real implementation target PDF first or EPUB first?
- Should Fuzzy iOS use CloudKit for Apple-only sync or a custom backend for
  desktop/mobile parity?
- Should document blobs sync by default after account creation, or remain
  per-document opt-in?
- Should Atlas extraction happen on device, desktop, or backend?
- Should the app monetize through hosted AI/sync while keeping local mode free?
- Which export integrations matter first: Obsidian, Readwise, Notion, or plain
  Markdown?

## 28. Definition Of Done For MVP

The MVP is done when:

- A user can import a PDF or EPUB from Files or Share Sheet.
- A user can read offline and resume position.
- A user can highlight text and attach a note.
- A user can find that highlight later.
- A user can review due highlights.
- A user can ask a question and receive a cited answer in mock mode.
- The app runs on iPhone and iPad.
- Local data persists across app restarts.
- No source document leaves the device unless the user explicitly enables a
  network feature.
