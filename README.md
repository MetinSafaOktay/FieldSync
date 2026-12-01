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
  app/            app widget and routes
  core/           DI, theme, localization helpers (sync engine and database later)
  features/
    work_orders/  work order list and detail
    settings/     language selection
  l10n/arb/       translations (en, tr, ar)
supabase/
  migrations/     schema and row level security
  seed.sql        local development data
```

## Getting started

Requirements: Flutter 3.41+, Docker (or OrbStack), Supabase CLI.

```bash
flutter pub get
dart run build_runner build -d
flutter test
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
- [ ] Authentication
- [ ] Local database and offline reads
- [ ] Offline writes with outbox and push
- [ ] Conflict resolution
- [ ] Photos and signatures with upload queue
- [ ] Background sync, CI, demo
