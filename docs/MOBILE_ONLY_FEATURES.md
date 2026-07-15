# Mobile-Only Feature Spec

Version: 0.2
Status: MVP subset implemented; later features remain planned

## Purpose

Fuzzy iOS should not be a smaller desktop app. It should use what mobile does
best: fast capture, always-with-you review, iPad study workflows, camera input,
offline notifications, Share Sheet import, widgets, Shortcuts, haptics, and
touch/Pencil interaction.

## 1. Capture And Import

### 1.1 Share Sheet Import

User story:

When I find a PDF, EPUB, article, or attachment in another app, I want to share
it to Fuzzy and keep moving.

Requirements:

- Add a Share Extension target.
- Accept URLs, files, plain text, web pages, PDFs, EPUBs, Markdown, TXT, DOCX,
  and images.
- For files, copy into Fuzzy's app group container or create a security-scoped
  bookmark depending on user setting.
- For web pages, save URL plus extracted readable text where possible.
- Show a compact import confirmation UI with collection, tags, and "Read now".

Acceptance criteria:

- Sharing a PDF from Files creates a library item.
- Sharing a URL from Safari creates an article/import placeholder.
- Failed imports return a clear reason and never silently drop the item.

### 1.2 Camera Scan

User story:

When I have a handout or paper page, I want to scan it into Fuzzy as a PDF and
study it.

Requirements:

- Use VisionKit document scanning where available.
- Save scanned pages as PDF.
- Run OCR as a background task.
- Mark OCR confidence and expose "text may be incomplete" state.

P0/P1/P2:

- P1 for camera scan.
- P2 for OCR correction UI.

### 1.3 Clipboard Capture

User story:

When I copy a useful passage or article snippet, I want to add it to Fuzzy as a
highlight or note.

Requirements:

- App Shortcut: "Save Clipboard to Fuzzy".
- Let user choose source title and tags.
- Deduplicate by text hash.

## 2. iPhone Reader

### 2.1 One-Handed Reading

Requirements:

- Compact toolbar reachable at the bottom.
- Tap zones for page/scroll navigation.
- Long-press selection menu with Fuzzy actions.
- Bottom sheets for Ask, notes, typography, and document outline.
- Haptic feedback for save, favorite, review grade, and import success.

### 2.2 Quick Ask

Requirements:

- Ask button available from reader toolbar.
- Sheet opens with selected passage or current page context.
- Suggested prompts:
  - Explain this passage.
  - Summarize this page.
  - What claim is being made?
  - Quiz me on this section.
  - What should I read next?

### 2.3 Ambient Pocket Mode

Requirements:

- Optional subtle reading ambience derived from current document mood/topic.
- Must respect Reduce Motion.
- Must never reduce readability.
- On iPhone, use restrained background and haptics, not heavy animation.

## 3. iPad Study Desk

### 3.1 Split Reader

Requirements:

- NavigationSplitView with library/sidebar, reader, and inspector.
- Inspector tabs: Ask, Notes, Highlights, Atlas, Study.
- Persist inspector width and selected tab.
- Support portrait and landscape.

### 3.2 Multiwindow

Requirements:

- Open multiple documents in separate scenes.
- Open Atlas in a separate window where possible.
- Preserve per-window reading position.

### 3.3 Drag And Drop

Requirements:

- Drag files into Fuzzy library.
- Drag selected text/highlights out as Markdown.
- Drag highlighted passage into Notes, Mail, or another app.

### 3.4 Apple Pencil

Requirements:

- P1: Pencil-friendly highlight creation.
- P2: PencilKit ink annotations for PDFs.
- P2: Margin note layer.
- P2: Pencil hover previews on supported iPads.

## 4. Review On Mobile

### 4.1 Daily Review Widget

Widget states:

- Due count
- Continue reading
- Favorite quote
- Streak

Requirements:

- Small, medium, and lock-screen widgets.
- Tap opens Review tab or active document.
- No sensitive text in widget unless user opts in.

### 4.2 Review Notifications

Requirements:

- Local notifications only by default.
- User chooses review time.
- Notification body avoids sensitive passage text unless opted in.
- Respect Focus modes.

### 4.3 Swipe Review

Requirements:

- Swipeable card stack.
- Grades: Again, Hard, Good, Easy.
- Show source and jump to source.
- Support offline.

## 5. App Shortcuts And Siri

### Required App Shortcuts

- Import to Fuzzy
- Continue Reading
- Review Due Highlights
- Ask Current Document
- Save Clipboard to Fuzzy
- Search Fuzzy Library

### Requirements

- Use App Intents.
- Keep shortcut phrases short and natural.
- Shortcuts should fail gracefully when no document is active.

## 6. Spotlight And Search Integration

Requirements:

- Index document titles, authors, tags, collections, and non-sensitive highlight
  summaries.
- Let user opt out of highlight indexing.
- Spotlight result opens exact document or highlight detail.

## 7. Focus Sessions

### P1

- Timer inside reader.
- Track elapsed time, pages/locations read, and words read estimate.
- Streaks are local and not guilt-heavy.

### P2

- Live Activity for active focus session.
- Lock-screen controls.
- Optional Focus Filter integration.

## 8. Offline Behavior

Requirements:

- Library opens without network.
- Reader opens without network.
- Search keyword index works without network.
- Review queue works without network.
- AI features show clear offline/unconfigured states.
- Background indexing pauses on low power mode unless user overrides.

## 9. Accessibility

Mobile-specific requirements:

- Dynamic Type.
- VoiceOver reader controls.
- VoiceOver labels for graph nodes and review cards.
- Switch Control navigation.
- Reduced motion disables ambient motion.
- Haptics can be turned off.
- High contrast themes.
- Voice Control-compatible button labels.

## 10. Mobile Privacy Defaults

Requirements:

- Widgets hide sensitive text by default.
- Notifications hide passage text by default.
- Share Extension should show exactly what is being imported.
- AI calls require explicit provider setup or hosted account.
- Sync defaults to off.

## 11. Mobile Acceptance Matrix

| Feature | iPhone | iPad | Priority |
| --- | --- | --- | --- |
| Files import | Required | Required | P0 |
| Share Sheet import | Required | Required | P0 |
| PDF reading | Required | Required | P0 |
| EPUB reading | Required | Required | P0 |
| Highlighting | Required | Required | P0 |
| Bottom-sheet tutor | Required | Optional | P0 |
| Inspector sidebar | Not required | Required | P1 |
| Daily review notifications | Required | Required | P1 |
| Widgets | Required | Required | P1 |
| App Shortcuts | Required | Required | P1 |
| Spotlight | Required | Required | P1 |
| Camera scan | Required | Required | P1 |
| Pencil annotations | Not applicable | Required | P2 |
| Multiwindow | Not applicable | Required | P2 |
| Live Activity | Required | Required | P2 |
