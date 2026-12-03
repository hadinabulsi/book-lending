# Book Lending: engineering reference

A book-lending system for a library owner and its readers. Arabic first (right-to-left), with an English mode.

```text
book_lending_system/
  backend/   Fastify + SQLite REST API (Node.js)
  mobile/    Flutter app (talks to the API over HTTP)
```

Setup, run commands and demo accounts are documented in the [README](../README.md). This document covers backend configuration, architecture, the API surface, mobile layer detail, data provenance, owner controls, quality checks and known gaps.

## Contents

1. [Configuration and environment](#1-configuration-and-environment)
2. [Architecture](#2-architecture)
3. [API surface](#3-api-surface)
4. [Mobile layer detail](#4-mobile-layer-detail)
5. [Quality checks](#5-quality-checks)
6. [Data provenance](#6-data-provenance)
7. [Owner controls](#7-owner-controls)
8. [Known gaps and limitations](#8-known-gaps-and-limitations)

## 1. Configuration and environment

The backend reads `backend/.env` (see `backend/.env.example`).

| Variable | Purpose |
|---|---|
| `NODE_ENV` | `development`, `test` or `production`; unset means development |
| `PORT` / `HOST` | HTTP listen address (defaults 3000 / 127.0.0.1) |
| `JWT_SECRET` / `JWT_EXPIRES_IN` | Token signing secret and lifetime (default 7d); a 32+ character secret is required in production |
| `CORS_ORIGIN` | Comma-separated allow-list; required in production |
| `TRUST_PROXY` | Set to `1` behind a reverse proxy so the rate limiter reads `X-Forwarded-For` |
| `DB_PATH` | SQLite file (default `backend/data/library.db`) |
| `SEED_DEMO` | Demo accounts and sample order; on by default outside production, never in production |
| `AUTH_RATE_MAX` / `AUTH_RATE_WINDOW_MS` | Login and register attempts per IP per window |
| `OPENLIBRARY_CONTACT` / `OPENLIBRARY_TTL_MS` | Open Library User-Agent contact and cache lifetime |
| `OWNER_INVITE_CODE` | Required for every owner sign-up; required in production |

`NODE_ENV` must be one of the three values above; an unset value means development, and any other value fails at startup.

In production (`NODE_ENV=production`) the server refuses to start without `JWT_SECRET` (32+ characters), `CORS_ORIGIN` and `OWNER_INVITE_CODE`. Production never seeds demo accounts or the sample order. A fresh database still imports the 26-book catalogue from the offline snapshot.

Demo data is on by default in development and test and is disabled with `SEED_DEMO=false`. `npm run seed:demo` also refuses to run in production.

## 2. Architecture

Three tiers: **Flutter app -> REST/JSON over HTTP -> Fastify server -> SQLite**.

### 2.1 Backend layers

Each request passes through layers; a layer only talks to the one below it.

| Layer | Location | Job |
|---|---|---|
| Routes | `routes/index.js` | URLs, HTTP status codes and role guards |
| Schemas | `schemas/index.js` | JSON Schema; invalid or unknown input is rejected with 400 before any handler runs |
| Services | `services/` | Business rules: order flow, stock, notices, reports, Open Library client |
| Repositories | `repositories/` | The only place with SQL (prepared statements, no string-built queries) |
| Database | `db/` | SQLite schema, WAL mode and transactions (`node:sqlite`, built into Node) |
| Config | `config.js` | Environment variables, validated at startup |

- **Auth:** mobile number and password (8+ characters, hashed with scrypt and a random salt). JWT via `@fastify/jwt`, valid for 7 days. Roles are `owner` and `borrower` (the API role id; the app presents `borrower` as "Reader" / "قارئ"). Guards are `authenticate` and `requireRole`. Registering as an owner always requires the invite code from `OWNER_INVITE_CODE` (an empty value in development means nobody can register as owner, and production refuses to start without it); readers register freely.
- **Security:** CORS allow-list, security headers (`@fastify/helmet`), 100 KB body limit, per-IP rate limit on login and register (`@fastify/rate-limit`), no secrets in code, passwords and tokens redacted from logs, and generic error messages with no stack traces.
- **Order rules:** `preparing -> sent -> received` is the base flow. The owner sets `sent`, and the reader confirms `received`. Stock decreases once, inside a database transaction, when the order becomes `sent`. Out-of-stock books cannot be ordered. The return date must be after today and within 120 days.
- **Notifications:** stored notices plus computed return reminders.
- **Open Library:** the owner searches `GET /catalog/search?q=` (a proxy to openlibrary.org, no API key). Results are cached in SQLite for 6 hours; if Open Library is down the stale cache or a clear 502 message is returned. Requests carry a User-Agent and are spaced out. Terms: <https://openlibrary.org/developers/api>.
- **Shutdown:** SIGINT and SIGTERM close the server and the database cleanly.

## 3. API surface

```text
GET    /health

POST   /auth/register
POST   /auth/login
GET    /auth/me

GET    /books
GET    /books/:id
POST   /books                  (owner)
PATCH  /books/:id              (owner)
DELETE /books/:id              (owner)
GET    /catalog/search?q=      (owner)

GET    /favorites
PUT    /favorites/:id
DELETE /favorites/:id

GET    /orders
GET    /orders/:id
POST   /orders                 (reader)
PATCH  /orders/:id/status
PATCH  /orders/:id/paid        (owner)

GET    /users                  (owner)
PATCH  /users/:id              (owner)
POST   /notices                (owner)

GET    /notifications
GET    /reports/summary?days=7|30|90
```

Errors are always `{ "error": "<code>", "message": "<text>" }`.

`GET /orders` accepts `?limit=` (1..200, default 100); without it the newest 100 orders are returned.

`PATCH /orders/:id/status` is available to both roles: the owner drives the full flow, and a reader may confirm receipt or cancel while the order is still preparing. It accepts `returned`, `cancelled` and `rejected` in addition to the standard flow. `DELETE /books/:id` deletes a book with no order history and archives one that has orders. `PATCH /books/:id` accepts `archived`. `GET /users` lists accounts with order counts, and `PATCH /users/:id` changes role, active state or password. `POST /notices` sends a custom notice to one reader or to all active readers.

## 4. Mobile layer detail

| Folder | Job |
|---|---|
| `core/` | Theme, shared widgets, helpers, charts, bidi helpers, local notifications, demo mode |
| `models/` | Data classes parsed from the API JSON |
| `data/` | `api_client.dart` (HTTP, token, errors) and `repositories.dart` (JSON to models) |
| `state/` | `store.dart`: what screens show and the actions they call |
| `features/` | One folder per feature: `auth`, `home`, `books`, `orders`, `notices`, `reports`, `admin` |

Only the session token (in `flutter_secure_storage`) and the language (in `shared_preferences`) are saved on the phone. Everything else comes from the server. The app polls the server every 30 seconds; there is no push server. Local notifications remind readers about return dates. Design rules are in [mobile/DESIGN.md](../mobile/DESIGN.md).

### 4.1 Feature detail

- **Reports charts.** Two small charts are drawn with `CustomPainter` in `mobile/lib/core/charts.dart`: a bar chart for categories (the top five plus "Other") and a donut for order status. Each chart has a legend with the value and share, and status colours match the status chips. No chart package is used.
- **Books list.** A sort and filter sheet offers title (A to Z), price low to high, price high to low and most available first, plus an "available only" switch. It sits next to the category chips and search; a dot on the button marks a non-default sort or filter.
- **Login screen.** A clean header with the app logo, title and subtitle on the cream page above a bordered card. The demo-accounts hint appears only in `DEMO=true` builds. There is no photo header.
- **Mixed Arabic and English.** Book titles, authors, categories and descriptions are laid out with the direction of their own text (`mobile/lib/core/bidi.dart`, `dataText`), so English punctuation and word order stay correct inside the Arabic screens while edges still line up with the UI. Local reminder notifications wrap the title in Unicode isolates. owner-authored notices are plain text and are not isolated.
- **Order items.** Each order item carries the book's author and real Open Library cover URL, so the orders list shows real covers; the category picture is used only for a book with no cover. Server-written notices wrap names and titles in Unicode isolates (`backend/src/lib/bidi.js`); on start the database migration wraps names in notices stored earlier.

### 4.2 App identity

- **Name:** "Book Lending"; Arabic "إعارة الكتب" through `values-ar/strings.xml`.
- **Application id:** `com.booklending.app`, with the namespace and Kotlin package matching. It is a neutral placeholder; the final id must be chosen before a store release because it cannot change afterwards.
- **Icon:** an open book with a bookmark on brown with cream pages, generated from flat shapes by a small Python script (no font, no third-party artwork). Files: `android/app/src/main/res/mipmap-*` (legacy), `drawable-*/ic_launcher_foreground.png` and `mipmap-anydpi-v26/ic_launcher.xml` (adaptive), `web/icons`.
- **Splash:** cream background with the icon tile in the centre, `drawable/launch_background.xml`; Android 12+ uses `values-v31/styles.xml`.
- The identity files are plain Android resources with no package.

## 5. Quality checks

- **Backend:** `npm run check` runs ESLint, a Prettier check and `npm test` (63 tests). The suite covers auth, session invalidation on password change, role guards, input validation, order flow and stock, favourites, reports, rate limiting, headers, configuration safety, and Open Library mapping, caching, failure and import. `npm run lint:fix` and `npm run format` fix issues.
- **Mobile:** `flutter analyze` (flutter_lints plus extra rules, strict raw types) and `flutter test` (35 tests). Code is formatted with `dart format`.
- **Mobile runtime:** the debug and release APKs compile, and the app runs on an API 36 x86_64 emulator against the live API, where reader login, catalogue, favourites, orders, notices and cover images work.
- **Android HTTP:** debug builds allow plain HTTP to the development API; release builds keep Android's HTTPS-only default, so a deployed API needs HTTPS. A release build also refuses any non-HTTPS base URL, while a debug build still allows local/LAN HTTP (`mobile/lib/data/api_client.dart`).

## 6. Data provenance

One book API only: Open Library (<https://openlibrary.org/developers/api>). Every displayed book field (title, author, category, description, cover) comes directly from its answer. Nothing is written by hand and there are no field overrides.

The catalogue is a fixed list of 26 English-language books, pinned by Open Library work id (`CATALOGUE` in `backend/src/services/catalogSeeder.js`). Each id is verified against the work itself and its cover image. `npm run seed` fetches the list through the backend's cached Open Library service and writes `backend/src/seed/catalog-snapshot.json`. On a fresh database the server imports that snapshot in every environment, including production, so the first start works offline. Stock (1 to 5) and price in SYP are generated deterministically per book because Open Library provides neither.

The app interface is Arabic first with an English toggle, but book data is shown exactly as Open Library supplies it, so titles, authors, categories and descriptions are in English.

### 6.1 Catalogue rules and limits

- Stock and price are generated; Open Library provides neither.
- Categories are derived by rules from each work's own Open Library subjects (`deriveCategory`): keyword rules score the subjects, and the category with the most matches wins, with "Fiction" as the fallback. The result is approximate because subject lists are noisy.
- Descriptions are English only and sometimes short.
- Covers are the cover Open Library holds for the work. They are real scans of some edition, so a few look old or plain, and a cover can belong to a different-language edition. Each cover is checked before a new id is added.
- Where a work's default cover was poor (1984, Pride and Prejudice, The Great Gatsby and the retried books), `CATALOGUE` pins an Open Library cover id from another edition of the same work (`cover:`). It remains an Open Library image, chosen after inspection.
- Books added with edition covers: A Brief History of Time, Moby Dick, Frankenstein, The Prince and The Lord of the Rings.
- Books not added: The Alchemist (Open Library's work is the Portuguese "O Alquimista"), The Diary of a Young Girl (the work title is malformed) and The Little Prince (only a plain title-page scan exists).
- Open Library asks clients to send a User-Agent with contact information and to keep request volume low. Requests are spaced out and cached for 6 hours, and the offline snapshot covers slow or failed calls.
- The owner can still search Open Library and add other books from the app.

## 7. Owner controls

- **Books:** the owner edits any field (title, author, category, price, stock, description) and deletes a book. A book with order history is archived instead: hidden from readers, still visible to the owner and restorable from the edit page.
- **Orders:** the owner sends, rejects (while preparing), cancels (stock returns if the order was already sent) and marks returned (stock +1 per book). A reader confirms receipt or cancels while the order is still preparing. Every owner action notifies the reader. Stock moves only on `sent` (-1) and on `returned` or `cancelled` after sending (+1), once each.
- **Users:** the owner sees all users with order counts and can disable or enable an account (login and existing tokens stop at once), change a role and reset a password. An owner cannot disable or demote themselves, and while two owners exist one owner may disable or demote the other.
- **Notices:** the owner sends a custom notice to one reader or to all active readers.
- **Owner sign-up:** always requires the invite code from `OWNER_INVITE_CODE` (an empty value in development means nobody can register as owner; production refuses to start without it). There is no free first owner; owners can also promote a user from the users screen.
- **Migrations:** old database files are upgraded automatically on start (new columns and order statuses).

## 8. Known gaps and limitations

- **Web.** The app runs in a Chrome web build at phone width, verified against the live API with `flutter run -d chrome`.
- **Android.** The debug and release APKs compile, and the app runs on an API 36 x86_64 emulator against the live API: reader login, catalogue, favourites, orders, notices and Open Library covers all work. Untested on a device: local notifications (no permission dialog has been observed, and `Notifications.init()` swallows errors), the launcher icon, the splash screen and the release APK at runtime.
- **iOS.** iOS cannot be built in this environment: there is no `ios/` scaffolding and no macOS or Xcode. Adding it needs `flutter create --platforms=ios .` on a Mac.
- **Notifications and deployment.** There are no push notifications; the app polls every 30 seconds and schedules local return reminders. There is no HTTPS setup or deployment, a release build refuses any non-HTTPS API base URL, and no release signing key is configured (release builds are signed with the debug key).
- **Data and identity.** Categories are derived approximately from Open Library subjects by keyword rules, and prices and stock are generated. The Android application id `com.booklending.app` is a placeholder.
- There is no dark mode.
- Add-book search has not been exercised in a browser (the API behind it is tested).
