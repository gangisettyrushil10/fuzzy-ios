# Fuzzy Mobile And Desktop Sync Backend Plan

Version: 0.2

Status: iOS Phase 0 implemented; network backend unbuilt

Last updated: 2026-07-15

Current implementation note: the iOS app now persists stable document IDs and
append-only local operations for documents, positions, highlights, reviews,
settings, and deletions. It also defines sync client/engine contracts. There is
no account system, network client, push/pull worker, conflict resolver, or blob
service in the current build.

## 1. Goal

Design a sync system that lets Fuzzy iOS and Fuzzy desktop share reading memory
without betraying the local-first product promise.

The sync system should support:

- Reading positions
- Highlights
- Notes
- Tags
- Favorites
- Review state
- Study packs
- Quiz attempts
- Atlas graph artifacts
- Settings
- Optional encrypted source document blobs

The default should remain local-only. Sync is a user choice.

## 2. Product Requirements

### Required

- Cross-device identity.
- Device registration.
- Offline-first writes.
- Eventual consistency.
- Clear sync status.
- Conflict handling that does not lose user notes.
- Explicit document-blob upload controls.
- Ability to turn sync off.
- Ability to delete cloud data.
- Desktop and iOS share the same sync protocol.

### Non-goals For V1

- Real-time collaboration.
- Shared public libraries.
- Social reading.
- Server-side access to plaintext documents.
- DRM import or store-backed purchases.

## 3. Recommended Architecture

### Recommendation

Use a custom Fuzzy Sync backend for cross-platform parity, with end-to-end
encryption for document blobs and user-generated reading data where feasible.

Why not CloudKit-only:

- CloudKit is attractive for iOS/iPadOS, but Fuzzy desktop is currently
  Electron/Node. CloudKit integration from Electron is awkward and would create
  a platform split.
- CloudKit also ties identity to Apple accounts, which is fine for iOS but less
  ideal if Fuzzy desktop later supports Windows/Linux.

Why custom backend:

- One protocol for desktop and mobile.
- Works for iOS, macOS desktop, and future web/admin surfaces.
- Easier to support account-level sync, device management, and optional hosted
  AI.
- Can keep document blobs encrypted client-side.

Fastest practical implementation:

- Supabase Auth for accounts.
- Postgres for sync metadata and append-only operation log.
- Object storage for encrypted document blobs.
- Edge Functions or a small Node/Fastify service for sync API.
- Row-level security for account isolation.

Alternative:

- Cloudflare Workers plus D1/Postgres plus R2 object storage.

## 4. Sync Modes

### Mode 0: Local Only

- Default.
- No account.
- No backend.
- User can export/import data manually.

### Mode 1: Metadata Sync

Syncs:

- Document metadata
- Reading position
- Highlights
- Notes
- Tags
- Review state
- Study pack metadata
- Atlas artifacts

Does not sync:

- Source document files
- Full extracted text unless user opts in

Use case:

- User reads the same local file on desktop and iOS, and Fuzzy can match by
  content hash or manual linking.

### Mode 2: Full Encrypted Library Sync

Syncs:

- Everything in Mode 1
- Encrypted source document blobs
- Encrypted extracted text/cache artifacts if user enables it

Use case:

- User imports a PDF on iPhone and can open it on desktop later.

### Mode 3: Hosted AI And Sync

Later subscription mode:

- Hosted model relay
- Server-side queueing
- Optional server-side indexing if the user explicitly allows plaintext or
  provides recoverable encrypted processing design

This should not be required for the core local reader.

## 5. Client Data Model

Each client keeps a local database. Desktop uses SQLite, and the iOS MVP now
uses a small actor-isolated wrapper around the native SQLite C API. A later
shared sync package should depend on the protocol contracts rather than either
client's database wrapper.

### Shared Tables

Suggested local tables:

```sql
documents(
  id TEXT PRIMARY KEY,
  stable_id TEXT NOT NULL,
  title TEXT NOT NULL,
  author TEXT,
  file_type TEXT NOT NULL,
  file_hash TEXT,
  blob_hash TEXT,
  page_count INTEGER,
  imported_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT,
  sync_state TEXT NOT NULL DEFAULT 'local'
);

reading_positions(
  id TEXT PRIMARY KEY,
  document_id TEXT NOT NULL,
  locator_json TEXT NOT NULL,
  progress REAL NOT NULL,
  updated_at TEXT NOT NULL
);

annotations(
  id TEXT PRIMARY KEY,
  document_id TEXT NOT NULL,
  selected_text TEXT NOT NULL,
  note TEXT NOT NULL DEFAULT '',
  tags_json TEXT NOT NULL DEFAULT '[]',
  color TEXT,
  locator_json TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT
);

review_events(
  id TEXT PRIMARY KEY,
  object_id TEXT NOT NULL,
  object_type TEXT NOT NULL,
  grade TEXT NOT NULL,
  reviewed_at TEXT NOT NULL,
  sync_id TEXT
);

sync_ops(
  id TEXT PRIMARY KEY,
  account_id TEXT,
  device_id TEXT NOT NULL,
  entity_type TEXT NOT NULL,
  entity_id TEXT NOT NULL,
  operation TEXT NOT NULL,
  payload_json TEXT NOT NULL,
  hlc TEXT NOT NULL,
  created_at TEXT NOT NULL,
  pushed_at TEXT,
  acked_at TEXT
);
```

### Stable IDs

Use stable object IDs that survive across devices:

- `doc_<uuid>` for document records
- `ann_<uuid>` for annotations
- `hl_<uuid>` for imported highlights
- `card_<uuid>` for flashcards
- `atlas_node_<uuid>` for Atlas nodes

Document matching:

- Primary: content hash
- Secondary: title + size + user confirmation
- Tertiary: manual link

## 6. Backend Data Model

### Accounts

```sql
accounts(
  id uuid primary key,
  email text,
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);
```

### Devices

```sql
devices(
  id uuid primary key,
  account_id uuid not null references accounts(id),
  name text not null,
  platform text not null,
  public_key text,
  last_seen_at timestamptz,
  created_at timestamptz not null default now(),
  revoked_at timestamptz
);
```

### Sync Operations

```sql
sync_ops(
  id uuid primary key,
  account_id uuid not null references accounts(id),
  device_id uuid not null references devices(id),
  entity_type text not null,
  entity_id text not null,
  operation text not null,
  payload_ciphertext bytea,
  payload_json jsonb,
  payload_hash text not null,
  hlc text not null,
  created_at timestamptz not null default now()
);

create index sync_ops_account_hlc on sync_ops(account_id, hlc);
create index sync_ops_entity on sync_ops(account_id, entity_type, entity_id);
```

### Entity Snapshots

Optional materialized latest state:

```sql
entity_snapshots(
  account_id uuid not null,
  entity_type text not null,
  entity_id text not null,
  state_ciphertext bytea,
  state_json jsonb,
  version_hlc text not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  primary key(account_id, entity_type, entity_id)
);
```

### Document Blobs

```sql
document_blobs(
  account_id uuid not null,
  blob_hash text not null,
  storage_path text not null,
  byte_size bigint not null,
  encrypted boolean not null default true,
  encryption_metadata_json jsonb not null default '{}',
  uploaded_by_device_id uuid references devices(id),
  created_at timestamptz not null default now(),
  primary key(account_id, blob_hash)
);
```

## 7. Operation Protocol

Every write becomes a local operation. Clients push pending operations and pull
new operations since their last cursor.

### Operation Envelope

```json
{
  "opId": "op_...",
  "accountId": "acct_...",
  "deviceId": "dev_...",
  "entityType": "annotation",
  "entityId": "ann_...",
  "operation": "upsert",
  "hlc": "2026-07-13T18:10:30.120Z-0004-dev123",
  "payload": {
    "documentStableId": "doc_...",
    "selectedText": "The passage...",
    "note": "My thought",
    "tags": ["exam"],
    "locator": { "kind": "pdf", "page": 12, "rects": [] },
    "updatedAt": "2026-07-13T18:10:30.120Z"
  },
  "payloadHash": "sha256..."
}
```

### Pull Request

```json
{
  "deviceId": "dev_...",
  "sinceCursor": "2026-07-13T18:00:00.000Z-0000-dev999",
  "limit": 500
}
```

### Pull Response

```json
{
  "ops": [],
  "nextCursor": "2026-07-13T18:10:30.120Z-0004-dev123",
  "hasMore": false
}
```

### Push Request

```json
{
  "deviceId": "dev_...",
  "ops": []
}
```

### Push Response

```json
{
  "accepted": ["op_1", "op_2"],
  "rejected": []
}
```

## 8. Conflict Rules

### Documents

- Same content hash means same document candidate.
- Different metadata updates merge by field.
- Delete creates tombstone.
- Blob deletion is delayed until no active document references it.

### Reading Position

Store both:

- latest_position
- furthest_progress

Resolution:

- Latest active device wins for current resume.
- Furthest progress is max progress unless user explicitly resets.

### Highlights

Resolution:

- Different highlights are append-only.
- Same highlight ID merges note/tags/color.
- If text differs, preserve both versions and mark conflict.

### Notes

Resolution:

- Last writer wins for note body.
- Preserve previous body in edit history if conflict is detected.

### Tags

Resolution:

- Tags are set-union unless a tag deletion event explicitly removes a tag.

### Review State

Resolution:

- Review events are append-only.
- Current scheduler state is recomputed from ordered review events.

### Atlas

Resolution:

- Atlas extraction outputs are versioned by source document hash and extraction
  model/config.
- New extraction does not overwrite a user's concept understanding state.

## 9. Encryption Plan

### Goals

- Backend should not need plaintext source documents.
- User notes and highlights should be encryptable.
- Devices should be revocable.
- Recovery should be understandable.

### V1 Practical Security

- TLS for all transport.
- Auth session tokens stored securely.
- AI keys stay client-side unless hosted AI is enabled.
- Document blobs encrypted client-side with per-account or per-document keys.
- Keys stored in Keychain/macOS Keychain.

### V2 End-To-End Encryption

- Account root key generated on first device.
- Root key protected by user passphrase or platform secure enclave where
  possible.
- Device public keys registered with backend.
- New devices join through QR/device approval.
- Per-document data keys wrap blobs and sensitive entity payloads.

## 10. API Surface

### Auth

- `POST /auth/sign-in`
- `POST /auth/sign-out`
- `POST /devices/register`
- `POST /devices/revoke`
- `GET /devices`

### Sync

- `POST /sync/push`
- `POST /sync/pull`
- `GET /sync/status`
- `POST /sync/reset-device-cursor`

### Blobs

- `POST /blobs/presign-upload`
- `POST /blobs/complete-upload`
- `GET /blobs/:hash/download-url`
- `DELETE /blobs/:hash`

### Account

- `GET /account/export`
- `DELETE /account/cloud-data`

## 11. Desktop Integration

Desktop Fuzzy should add a sync service in the Electron main process:

- Reads local SQLite changes.
- Writes to `sync_ops`.
- Pushes/pulls through HTTP API.
- Applies pulled ops through repository methods.
- Keeps renderer isolated from tokens and secrets.

Desktop should not rely on renderer code for sync. Tokens should live in OS
credential storage.

## 12. iOS Integration

iOS should add:

- `SyncEngine`
- `SyncQueue`
- `SyncClient`
- `ConflictResolver`
- `BlobUploadManager`
- `DeviceKeyManager`

Background behavior:

- Push small metadata changes opportunistically.
- Pull on launch, foreground, and background refresh.
- Defer blob uploads on cellular unless allowed.
- Pause heavy sync in low power mode.

## 13. Sync Status UX

Per app:

- Local only
- Sync off
- Syncing
- Synced
- Needs attention
- Offline

Per document:

- Local only
- Metadata synced
- Blob synced
- Blob pending
- Conflict
- Deleted elsewhere

User controls:

- Enable sync
- Disable sync
- Sync metadata only
- Sync this document
- Do not sync this document
- Remove cloud copy
- Delete everywhere

## 14. Backend Build Phases

### Phase 0: Local Schema Compatibility

- Align desktop and iOS stable IDs.
- Add sync metadata columns locally.
- Add operation queue table.

### Phase 1: Metadata Sync Prototype

- Account/device auth.
- Push/pull operations.
- Sync positions/highlights/notes/tags/review.
- Manual conflict logs.

### Phase 2: Desktop Adapter

- Add Electron main-process sync service.
- Map existing SQLite rows to sync ops.
- Validate with a shared fixture library.

### Phase 3: Encrypted Blob Sync

- Upload/download encrypted files.
- Hash-based dedupe.
- Per-document user controls.

### Phase 4: Atlas And Study Sync

- Sync study packs, cards, quiz attempts, graph nodes, graph edges.
- Version extraction artifacts.

### Phase 5: Production Hardening

- RLS audit.
- Load tests.
- Device revocation.
- Account deletion.
- Export.
- Monitoring.
- Recovery UX.

## 15. Acceptance Tests

### Metadata Sync

- Create highlight on iPhone. It appears on desktop.
- Edit note on desktop. It appears on iPhone.
- Review a card on iPhone. Due date updates on desktop.
- Read to 42 percent on desktop. Resume on iPhone shows correct location.

### Offline

- Create highlights offline.
- Reconnect.
- Operations push in order.
- No duplicate highlights.

### Conflict

- Edit same note on both devices offline.
- Reconnect.
- Latest note is selected and previous note is recoverable.

### Blob Sync

- Import PDF on iPhone.
- Enable blob sync.
- Desktop downloads encrypted blob and opens document.
- Remove cloud copy leaves local copy intact.

### Privacy

- In local-only mode, no network calls are made.
- In metadata mode, source blobs are not uploaded.
- Keychain deletion logs user out and prevents decrypting cloud blobs until
  recovery.

## 16. Key Product Decision

The strongest sync story is:

> Fuzzy syncs your reading memory first. Your actual books and PDFs only sync
> when you explicitly choose to upload encrypted copies.

This keeps the product trustworthy while still solving the mobile/desktop
workflow.
