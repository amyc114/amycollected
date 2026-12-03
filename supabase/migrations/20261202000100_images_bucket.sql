-- Public image bucket (SPEC.md › Sharing and access: "images sit in a public
-- storage bucket"). items.image_path is a path inside this bucket.
--
-- Same rules as the items table: anyone can read, editors can upload,
-- editors can replace or delete only files they uploaded, the owner can do
-- anything.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'images',
  'images',
  true,
  10485760, -- 10 MB
  array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/avif']
)
on conflict (id) do nothing;

create policy "images: public read"
  on storage.objects for select
  to anon, authenticated
  using (bucket_id = 'images');

create policy "images: editors can upload"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'images' and private.is_editor());

create policy "images: editors can update their own"
  on storage.objects for update
  to authenticated
  using (bucket_id = 'images' and private.is_editor() and owner_id = (select auth.uid())::text)
  with check (bucket_id = 'images' and private.is_editor() and owner_id = (select auth.uid())::text);

create policy "images: editors can delete their own"
  on storage.objects for delete
  to authenticated
  using (bucket_id = 'images' and private.is_editor() and owner_id = (select auth.uid())::text);

create policy "images: owner can do anything"
  on storage.objects for all
  to authenticated
  using (bucket_id = 'images' and private.is_owner())
  with check (bucket_id = 'images' and private.is_owner());
