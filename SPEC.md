# Amy, Collected — Spec v1

*Things I love. Things I make. Things I'm becoming.*

## Overview

A personal lookbook: save fashion items from a product link or a pasted image, plus things Amy makes herself, tag them, and browse them in a filterable grid. It's built for the laptop first. Anyone with the link can view it, and friends Amy invites can add items too. Amy can also group items into collections and make a collection visible only to people she chooses.

Price is captured once, when an item is saved, along with the date. There's no price tracking, so the app needs no scheduled jobs.

## Version 1 scope

**In:**

- Save an item from a URL, with title, image, description, brand, retailer and price pulled in automatically where possible
- Save an item from a pasted or dropped image, with or without a link. This is also how Amy adds her own makes, with status set to made
- Edit any field by hand
- Free-form tags with autocomplete
- Grid view, filterable by tag (AND across selected tags) and searchable by text
- Item detail view with notes and a link back to the source
- Public read-only view for sharing, plus invited friends who can add and tag items
- Collections: named groups of items. Each one is either public or restricted, and a restricted collection is visible only to the people Amy lists for it

**Out:**

- Price tracking, re-checks and alerts
- Mobile share sheet / PWA
- Real-time collaboration, comments or likes
- AI features (tag suggestions, image descriptions)
- Outfits as separate objects
- Making the whole site private, or hiding single items one at a time (privacy works through restricted collections)

## Core flows

**Save by link**

1. Paste a URL into the add box (or paste it anywhere on the page).
2. The server fetches the page and returns a draft: image, title, brand, price, description.
3. Amy reviews the draft, fixes any field, adds tags and a note, and saves.
4. The image is copied into app storage, so it survives the retailer taking the product down.

**Save by image**

1. Paste (Cmd+V) or drag an image onto the page.
2. A draft opens with the image and empty fields; a link is optional.
3. If a link is added, the fetched data fills empty fields only and never replaces the pasted image.

**Tag**

- Type to add; existing tags autocomplete. Tags are stored lowercase, and the same tag can't be added twice.
- Tags can be renamed or merged from a simple tag list.

**Browse**

- Masonry grid, newest first. Click tags to filter; text search covers title, brand and notes.
- The filter is kept in the URL (`?tags=fall,sweater`), so a filtered view can be bookmarked or shared. That's a quick public "board" with nothing to set up.

**Collections**

- Amy creates a collection with a name and picks its visibility: **public** or **restricted**.
- Items are added to a collection from the grid or the item detail view. An item can be in several collections.
- Each collection has its own page (`/c/<slug>`), the same grid filtered to its items, with tag filters and search working inside it.
- For a restricted collection, Amy lists the emails of the people who can see it. They sign in by magic link to view it.
- Anything in a restricted collection is hidden everywhere from people who can't see that collection, including the main grid, tag filters, search and direct links.

**Share**

- The public site is the same grid with no edit controls. Send the friend the root URL, a filtered URL or a collection URL. To let her add items, put her email on the editors list. To let her see a restricted collection, add her email to that collection's viewers.

## Link data extraction

One server endpoint (`POST /api/extract { url }`) tries each source in order, fills only the fields still empty, and returns a draft item.

1. **Shopify product JSON.** If the URL looks like `/products/<handle>`, request `<url>.json`. This gives clean title, vendor, images, description and prices for each variant.
2. **schema.org Product JSON-LD.** Parse `<script type="application/ld+json">` for `name`, `brand`, `image`, `description`, `offers.price`, `offers.priceCurrency`.
3. **Open Graph / meta tags.** `og:image`, `og:title`, `og:description`, `og:site_name`, plus `product:price:amount` where present.
4. **LLM fallback (optional).** Send cleaned page text to a model and ask for the same fields as JSON. Worth adding only if steps 1–3 come up short often.
5. **Manual.** Whatever's still missing stays blank and editable.

**Known limits**

- Some large retailers (Amazon, Nordstrom, Zara and similar) block requests from servers. Expect to get only a title, or nothing, from those sites.
- A server fetch sends a browser-like User-Agent and gives up after about 8 seconds.
- Price is whatever the page shows when you save. Sale prices and size variants make this approximate, which is fine with no tracking.
- For blocked sites, the strongest fix on a laptop is a **bookmarklet**. You click it while you're on the product page, and it reads the metadata from your own browser session, so nothing gets blocked. It then sends that data to the app. It's a small addition, so it's a good first item for version 1.1.

## Data model

There are seven tables: four core tables (build step 1) and three for collections (build step 5). Price lives on the item because it's captured only once.

**items**

| Field | Type | Notes |
| --- | --- | --- |
| id | uuid | primary key |
| source_url | text, nullable | null for image-only saves |
| title | text | |
| brand | text, nullable | |
| retailer | text, nullable | from `og:site_name` or the domain |
| description | text, nullable | |
| image_path | text | path in app storage, not the retailer's URL |
| original_image_url | text, nullable | kept for reference |
| price | numeric, nullable | at save time |
| currency | text, nullable | e.g. USD |
| note | text, nullable | the note of whoever added it |
| status | text | want / bought / passed / made; defaults to want |
| added_by | uuid | foreign key to editors.user_id |
| created_at | timestamptz | doubles as the price date |

**tags**

| Field | Type | Notes |
| --- | --- | --- |
| id | uuid | primary key |
| name | text, unique | lowercase |

**item_tags**

| Field | Type | Notes |
| --- | --- | --- |
| item_id | uuid | foreign key to items, cascade delete |
| tag_id | uuid | foreign key to tags, cascade delete |

The primary key for item_tags is (item_id, tag_id).

**editors**

| Field | Type | Notes |
| --- | --- | --- |
| user_id | uuid | primary key; Supabase auth user |
| email | text, unique | the allowlist |
| display_name | text | shown on cards |
| role | text | owner / editor |

**collections**

| Field | Type | Notes |
| --- | --- | --- |
| id | uuid | primary key |
| name | text | |
| slug | text, unique | used in the URL `/c/<slug>` |
| visibility | text | public / restricted; defaults to restricted |
| created_by | uuid | foreign key to editors.user_id |
| created_at | timestamptz | |

**collection_items**

| Field | Type | Notes |
| --- | --- | --- |
| collection_id | uuid | foreign key to collections, cascade delete |
| item_id | uuid | foreign key to items, cascade delete |

The primary key for collection_items is (collection_id, item_id).

**collection_viewers**

| Field | Type | Notes |
| --- | --- | --- |
| collection_id | uuid | foreign key to collections, cascade delete |
| email | text | lowercase; can be added before the person has ever signed in |

The primary key for collection_viewers is (collection_id, email). Matching is by the signed-in user's email, so Amy can share with someone who hasn't made an account yet.

## Sharing and access

Anyone with the link can view everything except restricted collections. Invited friends can add items, and only Amy can edit everything.

- **Reading:** public, except for restricted collections. Until build step 5, row-level security allows `select` for anyone and images sit in a public storage bucket. Step 5 changes this as described under "Restricted collections" below.
- **Editor emails are private.** `editors.email` can't be read through the API by anyone. Amy reads the list with emails through an owner-only function.
- **Who can add:** an `editors` allowlist. Amy is the owner, and friends are added by email. Sign-in is by magic link, and only emails on the editors list or on some collection's viewer list can sign in.
- **Permissions:** editors can add items, create tags and tag any item. They can edit or delete only the items they added. Amy can edit or delete anything.
- **Attribution:** each item records who added it, and its card shows that person's name or initial.
- **Edit controls** appear only when signed in. Everyone else sees the same site without them.
- **Search engines:** add `noindex` so the site is public by link but doesn't turn up in Google.

**Restricted collections**

The rule, enforced in row-level security rather than only in the UI:

- An item that is in **no restricted collection** is public, as before.
- An item that is in **at least one restricted collection** can be seen only by Amy, by whoever added the item, and by the viewers of any restricted collection it's in. If an item is in both a public and a restricted collection, restricted wins and it's hidden from the public.
- A restricted collection itself (its name, slug and page) can be seen only by Amy and its viewers. Public collections can be seen by anyone.
- `item_tags` and `collection_items` rows follow the visibility of their item, so tag filters and counts don't reveal hidden items.
- Viewer lists can be seen and changed only by Amy.
- **Who manages collections:** only Amy creates, renames and deletes collections, sets their visibility, adds or removes items, and edits viewer lists. Editors can view a restricted collection only if they are on its viewer list.
- **Viewers aren't editors.** Someone on a viewer list can sign in and see that collection, but sees no edit controls and can't add items unless they're also on the editors list.
- **Images:** a public bucket would let anyone who has an image's URL see a hidden item's image. Step 5 makes the `images` bucket private, with a storage `select` policy that matches the item rule above. The app shows images through short-lived signed URLs.
- **Tag names** stay public. Don't put anything secret in a tag name.

## Suggested stack

| Piece | Choice | Why |
| --- | --- | --- |
| Framework | Next.js (App Router) | the UI and the `/api/extract` route live in one project |
| Database + auth + storage | Supabase | Postgres, row-level security, magic-link auth and image storage in one service |
| HTML parsing | cheerio | reads JSON-LD and meta tags on the server |
| UI | Tailwind + shadcn/ui | fast to build the grid, the tag input and the dialogs |
| Hosting | Vercel | free tier is enough for this |

With no price tracking there are no scheduled jobs, so everything runs on free tiers.

## Decisions and later

**Decided:**

- Friends can edit and delete only their own items. Amy can edit everything.
- Editor email addresses are never readable through the API.
- Privacy works through restricted collections. Only Amy manages collections and who can see them.

**Later, roughly in order:**

1. Bookmarklet for saving from sites that block server requests
2. LLM fallback for extracting data from links
3. AI tag suggestions from the image and title
4. Outfits: group several items into one look
5. Mobile share sheet (PWA)

## Build order

Build one step per session, and check each step before starting the next.

1. **Setup.** Next.js + Tailwind + shadcn/ui; Supabase migration for the four tables, row-level security policies, public image bucket.
2. **Add items by hand.** Paste/drop image, item form, tags, grid with tag filter and search.
3. **Link extraction.** `/api/extract` with the Shopify → JSON-LD → Open Graph order; test against real product links.
4. **Accounts and sharing.** Magic-link sign-in, editors allowlist, hide edit controls when signed out.
5. **Collections and restricted access.** Migration for the three collection tables. Replace the public `select` policies with the visibility rule. Make the `images` bucket private and switch the app to signed URLs. Allow viewer emails to sign in. Add collection pages and management UI. Test signed in as owner, as an editor, as a viewer, and signed out.
6. **Deploy.** Vercel, add the friend to editors.
