-- NODE event posters: run once in the Supabase SQL Editor
alter table events add column if not exists image_url text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('posters', 'posters', true, 2097152, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

drop policy if exists "organiser manages posters" on storage.objects;
create policy "organiser manages posters" on storage.objects for all to authenticated
using (bucket_id = 'posters' and public.is_admin())
with check (bucket_id = 'posters' and public.is_admin());
