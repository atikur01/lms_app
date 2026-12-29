# LearnFlow LMS — Solution Approach & Technical Decisions

This document summarizes the problems identified from the business context and API specification, the architectural decisions made in Flutter, and how each choice improves daily student reliability and satisfaction.

## 1. Problem Analysis (Student Perspective)

Students in low-connectivity environments face four compounding failures:

1. **Disrupted learning:** Streaming fails on slow or dropping networks, causing students to abandon lessons.
2. **Lost progress & notes:** App backgrounding, expired tokens, or network drops wipe playback positions, quiz selections, or study notes.
3. **Confusing navigation:** Students struggle to find purchased courses, continue the next lesson, or see what is available offline.
4. **Silent or cryptic failures:** Expired sessions, revision conflicts, or online-only requests produce confusing errors instead of actionable recovery.

## 2. Core Technical Decisions

### Feature-First Architecture + Riverpod 3
- Code is grouped by business feature (`auth`, `home`, `courses`, `player`, `notes`, `assessments`, `chat`, `notifications`, `payments`, `certificates`, `profile`) with shared infrastructure in `core/`.
- Riverpod 3 provides clean, predictable state without code-generation fragility, making modules maintainable, decoupled, and easy to review.

### Offline-First SQLite Engine (`sqflite`)
- Rather than reading directly from network calls, screens read from local SQLite tables (`courses`, `lessons`, `enrollments`, `progress`, `notes`, `bookmarks`, `chat_messages`, `notifications`, `downloads`).
- Enrollment status, bookmarks, lesson counts, and completion percentages are derived locally from the relational tables rather than stale snapshot fields.
- Sync cursor persistence lives inside SQLite (`sync_meta`) so every `GET /sync/pull` batch commits data changes and cursor advancement atomically in a single transaction.

### Outbox Mutation Queue & Conflict Handling
- All student edits (lesson progress, notes, enrollment toggles, bookmarks) write locally first and enqueue an idempotent mutation with a UUID `mutationId` in `sync_queue`.
- On push (`POST /sync/push`), each mutation outcome is handled individually:
  - `applied`: remove from queue and store the authoritative server record.
  - `conflict`: preserve the server version, record a conflict entry for notes, and allow the student to explicitly choose **Keep Server** or **Keep My Draft** (re-queued using the server's latest `rev` as `baseRev`).
  - `rejected`: remove from queue and surface the backend message to the student.
- Pending local notes and progress are never overwritten by an incoming `sync/pull` before their queued mutation finishes pushing.
- On `INVALID_CURSOR`, the local cursor is cleared and a full re-sync runs automatically.

### Single-Flight Token Refresh & Session Security
- The backend rotates refresh tokens on single use and revokes sessions if an old token is reused.
- `TokenRefreshManager` wraps `/auth/refresh` in a shared `Completer` so concurrent 401 `TOKEN_EXPIRED` responses trigger exactly one refresh request, then replay queued calls with the new access token.
- Unrecoverable auth errors (`TOKEN_INVALID`, `SESSION_REVOKED`, `REFRESH_TOKEN_REUSED`) and WebSocket close code `4403` cleanly wipe local tokens, preferences, SQLite tables, and offline downloads so no data leaks between accounts.

### Resilient Media Playback & Offline Downloads
- Online playback prefers adaptive HLS (`hlsUrl`) for fluctuating bandwidth and falls back to the direct stream URL (`url`).
- If a signed URL expires mid-session (`MEDIA_URL_EXPIRED`), playback requests a fresh URL and resumes seamlessly.
- Downloaded lessons (video, audio, PDF) play directly from device storage without internet, with a **Wi-Fi only downloads** toggle and storage usage tracker.
- Playback progress auto-saves locally every 10 seconds, on pause, on app backgrounding, and on exit.

### Real-Time WebSocket + Gap Recovery
- WebSocket handles live course chat, typing indicators, `sync.changed` pull triggers, and notification updates.
- Auth tokens refresh over the socket after rotation; close code `4401` triggers token refresh + reconnect; unexpected disconnects back off exponentially and catch up missed chat messages using `?after=lastSeq`.

### Trusting Server State for Payments & Assessments
- Checkout opens `paymentUrl` in a WebView, intercepts `/payments/result`, and verifies payment status strictly via `GET /orders/{id}` rather than trusting query parameters.
- Quizzes resume running attempts, derive countdown time from `serverTime`, and debounce auto-save calls to `PUT /attempts/{id}/answers`.
- Online-only modules (quizzes, assignments, checkout, reviews) display clear offline messaging instead of failed network spinners.

## 3. UI/UX Priorities

- **Zero-friction resume:** Home opens with a **Continue Learning** hero card directly targeting the next unfinished lesson.
- **Persistent status awareness:** Non-blocking connectivity banner and header sync chip communicate Online/Synced, Offline, Syncing, Queued count, and Conflict count.
- **Enterprise-grade polish:** Material 3 design system with light, dark, and system themes, consistent spacing tokens, clear hierarchy, and empty/error/offline states across every screen.
