-- Migrasi idempotent: Tabel token FCM untuk push notification Android (Nusaniaga)
-- Jalankan file ini sekali di Supabase SQL Editor.

begin;

create table if not exists public.fcm_tokens (
    token text primary key,
    user_id uuid not null references public.profiles (id) on delete cascade,
    platform text not null default 'android',
    updated_at timestamptz not null default now()
);

create index if not exists idx_fcm_tokens_user_id
    on public.fcm_tokens (user_id);

alter table public.fcm_tokens enable row level security;

drop policy if exists "Users manage own fcm tokens" on public.fcm_tokens;
create policy "Users manage own fcm tokens"
    on public.fcm_tokens for all to authenticated
    using (auth.uid() = user_id)
    with check (auth.uid() = user_id);

grant select, insert, update, delete on public.fcm_tokens to authenticated;
grant all on public.fcm_tokens to service_role;

notify pgrst, 'reload schema';

commit;
