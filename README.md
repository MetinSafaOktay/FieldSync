# FieldSync

Offline-first field service app for technicians, built with **Flutter** and **Supabase**.

Technicians receive work orders, fill in checklists, take photos and collect customer
signatures with no connection at all. Everything is written to a local database first
and synchronised with the server when connectivity returns, including conflict resolution
when the same work order was changed in the office in the meantime.

> Status: work in progress. See the roadmap below.

## Highlights

- **Offline-first**: the local SQLite database (Drift) is the single source of truth for the UI
- **Custom sync engine**: outbox-based push, cursor-based incremental pull, field-level conflict policy
- **Clean architecture**: feature-first layout, `data / domain / presentation` per feature
- **Bloc** for state management, `get_it` + `injectable` for DI, `go_router` for navigation
- **Localization**: English, Turkish and Arabic, with full right-to-left layout support
- **Supabase**: Postgres with row level security, Auth and Storage; all schema changes as migrations

## Project structure

```
lib/
  app/            app widget, routes and auth redirects
  core/
    database/     Drift tables (local mirror of the server schema)
    sync/         pull engine and the Supabase change source
    di/ error/ l10n/ theme/ config/ utils/
  features/
    auth/         sign in / sign out
    work_orders/  list (filters, search) and detail
    sync/         sync status and triggers
    settings/     language, account
  l10n/arb/       translations (en, tr, ar)
supabase/
  migrations/     schema and row level security
  seed.sql        local development data
```

## How sync works (so far)

The UI only ever reads the local Drift database. `PullService` keeps it up to date:

1. **Incremental pull**: for each table, rows with `updated_at >= cursor - 5s` are fetched page by page.
   The small overlap catches transactions that committed out of timestamp order.
2. **Version guard**: a row is written only if its `version` is not older than the local copy,
   so replays and out-of-order pages are harmless.
3. **Backfill**: when a work order is newly assigned to the technician, its customer and child rows
   may not have changed in ages and would sit behind the cursor; they are fetched explicitly.
4. **Prune**: a work order reassigned to someone else simply disappears behind row level security
   and never shows up as a change; local rows the server no longer exposes are removed.
5. **Tombstones**: deletions arrive as `deleted_at` and are filtered out by queries.

Sync runs after sign-in, when the app returns to the foreground, on pull-to-refresh and from the
sync button. Signing out wipes the local database.

## Getting started

Requirements: Flutter 3.41+, Docker (or OrbStack), Supabase CLI.

```bash
flutter pub get
dart run build_runner build -d
flutter test
```

Run the app against the local backend:

```bash
cp env/example.json env/dev.json   # then paste the publishable key from `supabase status`
flutter run --dart-define-from-file=env/dev.json
```

On an Android emulator, forward the port first so `127.0.0.1` reaches your machine:

```bash
adb reverse tcp:54321 tcp:54321
```

Local backend:

```bash
supabase start -x studio,postgres-meta,imgproxy,edge-runtime,logflare,vector,supavisor,mailpit
```

This applies the migrations and seeds three test accounts (password `fieldsync-dev`):

| Email | Role |
|---|---|
| `tech.ayse@fieldsync.test` | technician (3 work orders) |
| `tech.omar@fieldsync.test` | technician (1 work order) |
| `dispatch@fieldsync.test` | dispatcher |

## Roadmap

- [x] Project skeleton, DI, routing, theming
- [x] Localization (en / tr / ar) and RTL
- [x] Database schema, row level security, seed data
- [x] Authentication
- [x] Local database and offline reads (incremental pull)
- [ ] Offline writes with outbox and push
- [ ] Conflict resolution
- [ ] Photos and signatures with upload queue
- [ ] Background sync, CI, demo
