-- LinkSaver: downloads history table + Row Level Security.
-- Each row belongs to exactly one authenticated user; users may only
-- read/write their own rows.

create table if not exists public.downloads (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users (id) on delete cascade,
  source_url  text not null,
  video_url   text not null,
  caption     text not null default '',
  created_at  timestamptz not null default now()
);

-- Default user_id to the caller so inserts can omit it if desired.
alter table public.downloads
  alter column user_id set default auth.uid();

create index if not exists downloads_user_id_created_at_idx
  on public.downloads (user_id, created_at desc);

-- Enable RLS and lock the table down.
alter table public.downloads enable row level security;

drop policy if exists "Users can read their own downloads" on public.downloads;
create policy "Users can read their own downloads"
  on public.downloads
  for select
  using (auth.uid() = user_id);

drop policy if exists "Users can insert their own downloads" on public.downloads;
create policy "Users can insert their own downloads"
  on public.downloads
  for insert
  with check (auth.uid() = user_id);

drop policy if exists "Users can update their own downloads" on public.downloads;
create policy "Users can update their own downloads"
  on public.downloads
  for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "Users can delete their own downloads" on public.downloads;
create policy "Users can delete their own downloads"
  on public.downloads
  for delete
  using (auth.uid() = user_id);
