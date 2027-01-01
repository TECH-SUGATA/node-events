-- NODE extras: run once in the Supabase SQL Editor, before using the new page
alter table events
  add column if not exists end_time time,
  add column if not exists mode text,
  add column if not exists link text check (link ~* '^https://'),
  add column if not exists link_label text,
  add column if not exists about text,
  add column if not exists prizes text,
  add column if not exists instructions text;
