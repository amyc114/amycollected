# Amy, Collected

@AGENTS.md

The product spec is [SPEC.md](SPEC.md). Read it before starting work; it is the
source of truth for scope, data model, access rules and build order.

## How we work

- Build one step from "Build order" in SPEC.md per session, and check it
  before starting the next.
- Don't build anything listed under "Out" or "Later" in SPEC.md.
- Database changes go in `supabase/migrations/` as new files. Never edit a
  migration that has already been applied.
- Supabase CLI v3 targets a local stack by default. Use `--remote` for the
  linked project (e.g. `supabase db push --remote`), and `--read-only` for
  inspection queries (`supabase db query --remote --read-only "..."`).

## Build status

| Step | What | Status |
| --- | --- | --- |
| 1 | Setup: Next.js + Tailwind + shadcn/ui, Supabase migration, RLS, image bucket | Done 2026-12-02. Migrations applied to the linked project; owner row not inserted yet (needs Amy's auth user) |
| 2 | Add items by hand | Not started |
| 3 | Link extraction | Not started |
| 4 | Accounts and sharing | Not started |
| 5 | Collections and restricted access | Not started |
| 6 | Deploy | Not started |

## Project layout

- `src/app/` — Next.js App Router pages and routes
- `src/components/ui/` — shadcn/ui components (add more with `npx shadcn add <name>`)
- `supabase/migrations/` — schema, RLS policies and the `images` storage bucket
- `.env.local.example` — environment variables to copy into `.env.local`

## Access rules (enforced in RLS, see migrations)

- Anyone can read every table and every image, except `editors.email`,
  which no one can read through the API. The owner gets emails from the
  `editors_with_email()` function. Queries on `editors` must name columns
  (`select('user_id, display_name, role')`, never `select('*')`).
- Editors (rows in `editors`) can add items, create tags and tag any item.
- Editors can edit or delete only items they added, untag only their own
  items, and replace or delete only images they uploaded.
- The owner (`role = 'owner'`, only one allowed) can do anything.
- Renaming, merging and deleting tags is owner-only (tags have no `added_by`).
- Coming in step 5: restricted collections (see "Restricted collections" in
  SPEC.md). That step replaces the public-read policies and makes the
  `images` bucket private. Until then, don't assume anything is public
  forever: get image URLs through one helper, so switching to signed URLs
  later is a one-file change.
- The `editors` list is managed only by the owner. The first owner row has to
  be inserted by hand in the SQL editor (see the end of the first migration).
