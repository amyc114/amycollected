-- Amy, Collected — initial schema (SPEC.md › Data model, Sharing and access)
--
-- Access rules:
--   * Reading is public: anyone (signed in or not) can select every table.
--   * Editors (anyone in public.editors) can insert items, tags and item_tags.
--   * Editors can update or delete only the items they added.
--   * The owner (role = 'owner') can do anything on every table.

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.editors (
  user_id      uuid primary key references auth.users (id) on delete cascade,
  email        text not null unique,
  display_name text not null,
  role         text not null default 'editor' check (role in ('owner', 'editor'))
);

-- Only one owner (Amy).
create unique index editors_single_owner on public.editors (role) where role = 'owner';

create table public.items (
  id                 uuid primary key default gen_random_uuid(),
  source_url         text,
  title              text not null,
  brand              text,
  retailer           text,
  description        text,
  image_path         text not null,
  original_image_url text,
  price              numeric,
  currency           text,
  note               text,
  status             text not null default 'want'
                       check (status in ('want', 'bought', 'passed', 'made')),
  added_by           uuid not null default auth.uid() references public.editors (user_id),
  created_at         timestamptz not null default now()
);

create index items_created_at_idx on public.items (created_at desc);
create index items_added_by_idx on public.items (added_by);

create table public.tags (
  id   uuid primary key default gen_random_uuid(),
  name text not null unique check (name = lower(btrim(name)) and name <> '')
);

create table public.item_tags (
  item_id uuid not null references public.items (id) on delete cascade,
  tag_id  uuid not null references public.tags (id) on delete cascade,
  primary key (item_id, tag_id)
);

create index item_tags_tag_id_idx on public.item_tags (tag_id);

-- ---------------------------------------------------------------------------
-- Role helpers
-- security definer so they can read editors regardless of the caller's RLS;
-- kept in a non-exposed schema so they aren't callable over the REST API.
-- ---------------------------------------------------------------------------

create schema if not exists private;

create function private.is_editor()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.editors where user_id = (select auth.uid())
  );
$$;

create function private.is_owner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.editors
    where user_id = (select auth.uid()) and role = 'owner'
  );
$$;

grant usage on schema private to anon, authenticated;
grant execute on function private.is_editor(), private.is_owner() to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Grants (RLS below decides which rows; these decide which commands)
-- ---------------------------------------------------------------------------

grant select on public.items, public.tags, public.item_tags
  to anon, authenticated;
grant insert, update, delete on public.editors, public.items, public.tags, public.item_tags
  to authenticated;

-- editors.email is never readable through the API, so friends' addresses
-- aren't exposed to the public or to each other. Everything else on editors
-- (name and role, for attribution on cards) is public. Supabase grants
-- table-wide select by default, so revoke it first, then grant per column.
-- The owner reads emails through public.editors_with_email() below.
-- Note: because of this, queries on editors must name their columns
-- (no select *, and no filtering on email).
revoke select on public.editors from anon, authenticated;
grant select (user_id, display_name, role) on public.editors to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Row-level security
-- ---------------------------------------------------------------------------

alter table public.editors   enable row level security;
alter table public.items     enable row level security;
alter table public.tags      enable row level security;
alter table public.item_tags enable row level security;

-- editors ------------------------------------------------------------------

create policy "editors: public read"
  on public.editors for select
  to anon, authenticated
  using (true);

create policy "editors: owner can do anything"
  on public.editors for all
  to authenticated
  using (private.is_owner())
  with check (private.is_owner());

-- items --------------------------------------------------------------------

create policy "items: public read"
  on public.items for select
  to anon, authenticated
  using (true);

create policy "items: editors can insert as themselves"
  on public.items for insert
  to authenticated
  with check (private.is_editor() and added_by = (select auth.uid()));

create policy "items: editors can update their own"
  on public.items for update
  to authenticated
  using (private.is_editor() and added_by = (select auth.uid()))
  with check (private.is_editor() and added_by = (select auth.uid()));

create policy "items: editors can delete their own"
  on public.items for delete
  to authenticated
  using (private.is_editor() and added_by = (select auth.uid()));

create policy "items: owner can do anything"
  on public.items for all
  to authenticated
  using (private.is_owner())
  with check (private.is_owner());

-- tags ---------------------------------------------------------------------
-- tags has no added_by, so editors can create tags but only the owner can
-- rename, merge or delete them.

create policy "tags: public read"
  on public.tags for select
  to anon, authenticated
  using (true);

create policy "tags: editors can insert"
  on public.tags for insert
  to authenticated
  with check (private.is_editor());

create policy "tags: owner can do anything"
  on public.tags for all
  to authenticated
  using (private.is_owner())
  with check (private.is_owner());

-- item_tags ----------------------------------------------------------------
-- Editors can tag any item. They can remove tags only from items they added.

create policy "item_tags: public read"
  on public.item_tags for select
  to anon, authenticated
  using (true);

create policy "item_tags: editors can tag any item"
  on public.item_tags for insert
  to authenticated
  with check (private.is_editor());

create policy "item_tags: editors can untag their own items"
  on public.item_tags for delete
  to authenticated
  using (
    private.is_editor()
    and exists (
      select 1 from public.items i
      where i.id = item_id and i.added_by = (select auth.uid())
    )
  );

create policy "item_tags: owner can do anything"
  on public.item_tags for all
  to authenticated
  using (private.is_owner())
  with check (private.is_owner());

-- ---------------------------------------------------------------------------
-- Owner-only view of the allowlist, including emails. Returns no rows for
-- anyone who isn't the owner.
-- ---------------------------------------------------------------------------

create function public.editors_with_email()
returns table (user_id uuid, email text, display_name text, role text)
language sql
stable
security definer
set search_path = ''
as $$
  select e.user_id, e.email, e.display_name, e.role
  from public.editors e
  where private.is_owner()
  order by e.role desc, e.display_name;
$$;

revoke execute on function public.editors_with_email() from public, anon;
grant execute on function public.editors_with_email() to authenticated;

-- ---------------------------------------------------------------------------
-- Bootstrap (run once by hand, after Amy has signed in once so her auth user
-- exists). RLS blocks this from the app, so use the SQL editor:
--
--   insert into public.editors (user_id, email, display_name, role)
--   select id, email, 'Amy', 'owner' from auth.users where email = '<amy's email>';
-- ---------------------------------------------------------------------------
