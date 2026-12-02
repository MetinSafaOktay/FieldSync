# FieldSync

[![CI](https://github.com/MetinSafaOktay/FieldSync/actions/workflows/ci.yml/badge.svg)](https://github.com/MetinSafaOktay/FieldSync/actions/workflows/ci.yml)

Offline-first field service app for technicians, built with **Flutter** and **Supabase**,
with a live web panel for the office that plans and assigns the work.

Technicians receive work orders, fill in checklists, take photos and collect customer
signatures with no connection at all. Everything is written to a local database first
and synchronised with the server when connectivity returns, including conflict resolution
when the same work order was changed in the office in the meantime.

<p align="center">
  <img src="docs/demo.gif" alt="Signing in, starting a work order and ticking checklist items; changes sync in the background" width="300">
</p>

## Highlights

- **Offline-first**: the local SQLite database (Drift) is the single source of truth for the UI
- **Custom sync engine**: outbox-based push, cursor-based incremental pull, field-level conflict policy
- **Clean architecture**: feature-first layout, `data / domain / presentation` per feature
- **Bloc** for state management, `get_it` + `injectable` for DI, `go_router` for navigation
- **Localization**: English, Turkish and Arabic, with full right-to-left layout support
- **Supabase**: Postgres with row level security, Auth, Storage and Realtime; all schema changes as migrations
- **Dispatcher web panel**: the office creates, assigns and follows work orders live (Flutter Web)

## Architecture

```mermaid
flowchart LR
  subgraph device["Device"]
    direction TB
    ui["Presentation<br/>pages · Cubits / Blocs"]
    repo["Repositories<br/>(domain interfaces)"]
    subgraph drift["Drift (SQLite)"]
      direction LR
      tables[("work orders · checklist<br/>notes · attachments")]
      outbox[("outbox")]
    end
    files[("photo & signature files")]
    engine["SyncEngine<br/>upload → push → pull"]
    triggers["Triggers<br/>connectivity · app resume · debounce"]
    bg["Background worker<br/>WorkManager / BGTaskScheduler"]

    ui -- "watch()" --> repo
    repo -- "streams" --> tables
    repo -- "write + outbox entry<br/>(one transaction)" --> outbox
    repo --> files
    triggers --> engine
    bg --> engine
    engine --> outbox
    engine --> tables
  end

  subgraph supabase["Supabase"]
    direction TB
    rpc["push_changes RPC<br/>idempotent · optimistic version"]
    pg[("Postgres<br/>RLS + write guards")]
    storage[("Storage<br/>attachments bucket")]
    auth["Auth"]
    realtime["Realtime"]
    rpc --> pg
    pg -- "change feed" --> realtime
  end

  office["Dispatcher panel<br/>Flutter Web, always online"]

  engine -- "1 · upload files" --> storage
  engine -- "2 · push outbox" --> rpc
  engine -- "3 · pull updated_at > cursor" --> pg
  ui -. "sign in" .-> auth
  office -- "create_work_order · versioned updates" --> pg
  realtime -- "live board" --> office
```

The UI never talks to the network. Pages render streams from the local database, user
actions go through repositories that write the row and its outbox entry in one
transaction, and the sync engine moves data between the device and Supabase whenever one
of its triggers fires, also while the app is in the background.

## Dispatcher panel

**Live demo: <https://metinsafaoktay.github.io/FieldSync/>**, sign in as
`dispatch@fieldsync.test` / `fieldsync-dev`. It runs against a shared demo project, so
other visitors' changes show up live as well.

The office side is a separate Flutter Web entry point (`lib/main_dispatcher.dart`) in the
same codebase. It reuses the domain enums, theme, translations and sign-in screen, but none
of the offline machinery: an office is assumed to be online, so the panel reads and writes
Supabase directly and stays current through Realtime.

* **Live board**: every work order with status, technician, schedule and checklist progress,
  filterable by status group, technician and free text. Rows that change on the server (a
  technician starts a job, ticks an item) update within a second and are highlighted briefly.
* **Create and assign**: `create_work_order` inserts the work order and its checklist in one
  transaction and numbers it on the server (`WO-1005`, ...). Assignees must be technicians,
  enforced by a trigger for every write path.
* **Edit, reassign, cancel**: edits carry the `version` they were loaded at
  (`update ... where version = ?`). If a technician changed the row meanwhile, nothing is
  written and the office sees the current state first, the same optimistic concurrency the
  sync protocol uses.
* **Technicians**: add new hires, edit, reset passwords and deactivate accounts. Creating
  users needs the Auth admin API, so it runs in the `manage-technicians` edge function,
  which checks that the caller is a dispatcher before acting with the service role; the
  browser never sees that key. The office hands the first password over; deactivated
  technicians can't sign in or be assigned, and an account with open work can't be
  deactivated until it is reassigned.
* **Customers**: a searchable customer list to add and edit customers, also straight from
  the work order form without leaving it.
* **Details**: checklist (the office can add or remove items), notes, photos and the
  customer signature through short-lived signed URLs.
* Only accounts with the dispatcher role get in; row level security grants dispatchers
  everything and technicians only their own work, also on the Realtime feed.

Office edits to title, schedule or assignment reach the technician's device on its next
pull and merge silently with the technician's own changes (see conflict resolution above).

## Project structure

```
lib/
  app/            app widget, routes and auth redirects
  dispatcher/     office web panel: live board, work order form, details
  core/
    database/     Drift tables (local mirror of the server schema)
    sync/         sync engine: outbox, push, pull, conflict resolver, uploads
    files/        local file store and Supabase Storage
    background/   periodic background sync (WorkManager / BGTaskScheduler)
    di/ error/ l10n/ theme/ config/ utils/
  features/
    auth/         sign in / sign out
    work_orders/  list (filters, search), detail, photos and signatures
    sync/         sync status, triggers and the conflict review screen
    settings/     language, account
  l10n/arb/       translations (en, tr, ar)
supabase/
  functions/      manage-technicians edge function (technician accounts)
  migrations/     schema, row level security, write guards, push_changes, storage
  tests/          pgTAP database tests
  seed.sql        local development data
drift_schemas/    snapshots of every local schema version (migration tests)
```

## How sync works

The UI only ever reads the local Drift database and every action writes to it first,
so the app behaves the same with or without a connection. One sync round pushes local
changes, then pulls server changes.

### Write path: outbox and `push_changes`

1. **Local write + outbox in one transaction**: ticking a checklist item updates the row
   and records `{table, row_id, op, changed fields, base_version}` in the `outbox` table.
2. **Coalescing**: further edits of a row that was never sent are merged into its entry,
   so two status steps taken offline reach the server as one change.
3. **Idempotent RPC**: entries go to the `push_changes` Postgres function with a
   device-generated `change_id`. Applied changes are logged, so a batch resent after a lost
   response is answered from the log instead of being applied twice. Because of that, an
   entry that was ever sent is never edited again; later edits get a new entry.
4. **Optimistic concurrency**: the server applies a change only if the row is still at
   `base_version`, otherwise it answers `conflict` with the current row. Only one entry per
   row is sent per request; when it is applied, later entries for that row are rebased onto
   the new version.
5. **Results**: `applied` rows replace the local copy; `conflict` answers go through the
   field-level merge below; `rejected` entries are kept with the reason while the local row
   shows the server state again.
6. **Defence in depth**: row level security decides *which* rows a technician may write;
   trigger guards decide *what* may change (status transitions, ticking checklist items,
   own notes). They apply to every write path, not just the RPC.

### Conflict resolution

Every outbox entry also stores the values its columns had before the first edit, so a
`conflict` answer can be merged column by column (three-way: base / mine / server):

| Server value of a column I changed | Outcome |
|---|---|
| equals my value | nothing to send for it |
| equals the base value (the office changed *other* columns) | keep mine, resend on the new version |
| something else | real conflict, the technician decides |

Columns belong to one side: technicians only send status, checklist ticks and notes, so office
edits to title, schedule or assignment always merge silently. Timestamps such as `started_at`
follow their column instead of conflicting on their own.

Real conflicts appear on a review screen with both values side by side:

* **Use server version** drops the local change (the device already shows the server state).
* **Keep mine** re-applies the local values on top of the current server version. It is only
  offered when the server would accept it, e.g. a cancelled job cannot be reopened.

While a row has an unresolved conflict, later edits of that row wait instead of overtaking it.

### Read path: incremental pull

1. **Incremental pull**: for each table, rows with `updated_at >= cursor - 5s` are fetched page by page.
   The small overlap catches transactions that committed out of timestamp order.
2. **Version guard**: a row is written only if its `version` is not older than the local copy,
   and never while it has unsent local changes.
3. **Backfill**: when a work order is newly assigned to the technician, its customer and child rows
   may not have changed in ages and would sit behind the cursor; they are fetched explicitly.
4. **Prune**: a work order reassigned to someone else simply disappears behind row level security
   and never shows up as a change; local rows the server no longer exposes are removed.
5. **Tombstones**: deletions arrive as `deleted_at` and are filtered out by queries.

### When it runs

After sign-in, when the network comes back, two seconds after the last local edit, when the
app returns to the foreground, on pull-to-refresh and from the sync button. Without a network
interface it reports "offline" immediately; unreachable servers time out after 15 seconds.

While the app is closed, a periodic background task (WorkManager on Android,
BGTaskScheduler on iOS) runs the same sync round in its own isolate, so edits made just
before the app was put away still reach the office. The task needs a network connection,
runs at most every 15 minutes (iOS decides the exact time) and is cancelled on sign-out.
Both isolates open the same database file through Drift's shared isolate support.

## Getting started

Requirements: Flutter 3.41+, Docker (or OrbStack), Supabase CLI.

```bash
flutter pub get
dart run build_runner build -d
flutter test          # Dart unit, widget and Drift migration tests
supabase test db      # pgTAP tests for row level security and push_changes
```

Run the app against the local backend:

```bash
cp env/example.json env/dev.json   # then paste the publishable key from `supabase status`
flutter run --dart-define-from-file=env/dev.json
```

Run the dispatcher panel in Chrome:

```bash
flutter run -d chrome -t lib/main_dispatcher.dart --dart-define-from-file=env/dev.json
```

On an Android emulator, forward the port first so `127.0.0.1` reaches your machine:

```bash
adb reverse tcp:54321 tcp:54321
```

Local backend:

```bash
supabase start -x studio,postgres-meta,imgproxy,logflare,vector,supavisor,mailpit
```

Realtime and the edge runtime stay enabled; the dispatcher panel depends on both.

This applies the migrations and seeds three test accounts (password `fieldsync-dev`):

| Email | Role |
|---|---|
| `tech.ayse@fieldsync.test` | technician (3 work orders) |
| `tech.omar@fieldsync.test` | technician (1 work order) |
| `dispatch@fieldsync.test` | dispatcher |

### Hosted project

The same migrations deploy to a hosted Supabase project:

```bash
supabase link --project-ref <project-ref>
supabase db push --remote --include-seed   # seed only for a demo project
supabase functions deploy manage-technicians --remote --use-api
```

Put the project URL and its publishable key into `env/prod.json` (same shape as
`env/example.json`) and run with `--dart-define-from-file=env/prod.json`.

## Roadmap

- [x] Project skeleton, DI, routing, theming
- [x] Localization (en / tr / ar) and RTL
- [x] Database schema, row level security, seed data
- [x] Authentication
- [x] Local database and offline reads (incremental pull)
- [x] Offline writes with outbox and push
- [x] Conflict resolution (field-level merge, review screen)
- [x] Photos and signatures with upload queue
- [x] Background sync, CI, demo
- [x] Dispatcher web panel with live updates
