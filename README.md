# LearnFlow LMS — Offline-First Student Learning App

LearnFlow is a production-grade Flutter mobile application designed for students studying in low-connectivity or unstable internet environments. It uses a **feature-first clean architecture**, **Riverpod 3**, **GoRouter**, **Dio** with single-flight token refresh, **SQLite (sqflite)** local persistence, an **outbox-based offline sync engine**, and **real-time WebSocket** integration.

**Repository:** [https://github.com/atikur01/lms_app](https://github.com/atikur01/lms_app)

## Screenshots

| Home Dashboard | Explore Courses | My Learning | Profile & Settings |
| :---: | :---: | :---: | :---: |
| ![Home Dashboard](screenshorts/Screenshot%202026-12-28%20172741.png) | ![Explore Courses](screenshorts/Screenshot%202026-12-28%20172828.png) | ![My Learning](screenshorts/Screenshot%202026-12-28%20172850.png) | ![Profile & Settings](screenshorts/Screenshot%202026-12-28%20172903.png) |

## Key Business Challenges Addressed

1. **Unstable internet connections**
   - Local-first SQLite database mirrors courses, lessons, enrollments, progress, bookmarks, notes, chat history, and notifications.
   - Atomic cursor-based `GET /sync/pull` stores changes and cursor inside a single SQLite transaction.
   - Offline mutation outbox (`POST /sync/push`) queues progress, notes, enrollments, and bookmarks with device-generated UUID `mutationId`s and retries automatically on reconnect, app resume, and WebSocket `sync.changed` events.
   - Adaptive HLS streaming (`hlsUrl`) with offline downloads for video, audio, and PDF lessons.
   - Wi-Fi-only download preference to protect mobile data.

2. **Unexpected interruptions & lost progress**
   - Single-flight JWT refresh interceptor prevents parallel `TOKEN_EXPIRED` failures from logging students out mid-session.
   - Playback position is persisted locally every 10 seconds, on pause, on app backgrounding, and on screen exit, then synced automatically.
   - Automatic recovery on `MEDIA_URL_EXPIRED` by requesting a fresh playback URL seamlessly.
   - Quiz attempts resume in-progress sessions, synchronize countdown timers to `serverTime`, and auto-save selected answers continuously.

3. **Navigation clarity & quick access to learning materials**
   - Five persistent navigation tabs: **Home**, **Explore**, **Learning**, **Notes**, and **Profile**.
   - **Continue Learning** hero card launches directly into the student's next unfinished lesson.
   - Live connectivity & sync status banner and header chip always communicate offline/syncing/queued/conflict states without intrusive modal errors.
   - Dedicated **Offline Library**, **Sync Center**, **Saved Wishlist**, **Certificates**, and **Purchase History** screens.

4. **Reliable error recovery & transparency**
   - Typed `AppException` mapping built around backend error codes (`INVALID_CURSOR` full re-sync, `TOKEN_EXPIRED` single-flight refresh, `SESSION_REVOKED` forced logout + local DB wipe, `RATE_LIMITED` retry guidance, `REVISION_CONFLICT` note resolution UI).
   - Server-verified checkout flow via WebView that trusts `GET /orders/{id}` rather than redirect URLs.
   - Online-only modules (quizzes, assignments, checkout, reviews) display clear, empathetic offline guidance instead of cryptic errors.

## Architecture

```text
lib/
├── core/
│   ├── config/          # Environment URLs, timeouts, sync settings
│   ├── database/        # SQLite schema & atomic transactions
│   ├── di/              # Riverpod dependency providers
│   ├── errors/          # Error codes, AppException, Result
│   ├── network/         # Dio client, single-flight refresh, WebSocket, connectivity
│   ├── router/          # GoRouter with auth guards & persistent shell
│   ├── storage/         # Secure token storage, preferences, offline file downloads
│   ├── sync/            # Outbox push + atomic cursor pull engine
│   ├── theme/           # Material 3 light/dark design system
│   ├── utils/           # Formatters, validators, debouncer
│   └── widgets/         # Reusable UI primitives & state views
└── features/
    ├── auth/            # Login, register, reset password, active device sessions
    ├── home/            # Continue Learning dashboard & quick stats
    ├── courses/         # Catalog, filters, enrollment, wishlist, detail, reviews
    ├── player/          # HLS/local video & audio player, PDF viewer, downloads
    ├── notes/           # Offline-first timestamped notes & conflict resolution
    ├── assessments/     # Quizzes (auto-save + resume) & assignments (multipart upload)
    ├── chat/            # Real-time WebSocket course chat + cursor catch-up
    ├── notifications/   # Cached + real-time notifications & unread badge
    ├── payments/        # Checkout WebView + verified order history
    ├── certificates/    # Issued certificates, PDF link, verification & sharing
    └── profile/         # Settings, theme, Wi-Fi-only toggle, Sync Center
```

## Prerequisites

- Flutter SDK `>= 3.47.5` (Dart `>= 3.13.4`)
- Android SDK (API 28+ / Android 9.0+)
- Internet connection for initial login and syncing

## How to Run

1. Clone the repository and open the project root:
   ```bash
   git clone https://github.com/atikur01/lms_app.git
   cd lms_app
   ```
2. Install packages:
   ```bash
   flutter pub get
   ```
3. Run static analysis:
   ```bash
   flutter analyze
   ```
4. Launch on an Android emulator or device:
   ```bash
   flutter run
   ```
5. Build a release APK when ready for submission:
   ```bash
   flutter build apk --release
   ```

## Demo Credentials

- **Student:** `student@lms.test` / `password123` (a one-tap **Use Demo Student Account** button is included on the login screen).

## Backend Endpoints Used

- **REST Base URL:** `https://jobs-task-api.bornocode.com/api/v1`
- **WebSocket URL:** `wss://jobs-task-api.bornocode.com/ws`
