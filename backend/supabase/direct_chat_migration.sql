-- Migrasi idempotent: Fitur Chat Langsung Pembeli <-> Penjual (Nusaniaga)
-- Jalankan file ini sekali di Supabase SQL Editor.

begin;

create table if not exists public.direct_conversations (
    id uuid primary key default gen_random_uuid(),
    buyer_id uuid not null references public.profiles (id) on delete cascade,
    seller_id uuid not null references public.profiles (id) on delete cascade,
    product_id text,
    product_name text not null default '',
    product_price bigint not null default 0,
    product_image_url text not null default '',
    store_name text not null default '',
    buyer_name text not null default '',
    last_message text not null default '',
    last_message_at timestamptz not null default now(),
    created_at timestamptz not null default now(),
    constraint direct_conversations_distinct_users check (buyer_id <> seller_id)
);

-- Pisahkan ruang chat per kombinasi (pembeli, penjual, produk)
alter table public.direct_conversations
    drop constraint if exists direct_conversations_pair_unique;

create unique index if not exists idx_direct_conversations_pair_product
    on public.direct_conversations (buyer_id, seller_id, coalesce(product_id, ''));

create table if not exists public.direct_messages (
    id uuid primary key default gen_random_uuid(),
    conversation_id uuid not null references public.direct_conversations (id) on delete cascade,
    sender_id uuid not null references public.profiles (id) on delete cascade,
    body text not null check (char_length(btrim(body)) > 0),
    is_read boolean not null default false,
    is_edited boolean not null default false,
    edited_at timestamptz,
    is_deleted boolean not null default false,
    reply_to_id uuid references public.direct_messages (id) on delete set null,
    reply_to_body text,
    reply_to_sender_name text,
    created_at timestamptz not null default now()
);

alter table public.direct_messages add column if not exists is_edited boolean not null default false;
alter table public.direct_messages add column if not exists edited_at timestamptz;
alter table public.direct_messages add column if not exists is_deleted boolean not null default false;
alter table public.direct_messages add column if not exists reply_to_id uuid references public.direct_messages (id) on delete set null;
alter table public.direct_messages add column if not exists reply_to_body text;
alter table public.direct_messages add column if not exists reply_to_sender_name text;

create index if not exists idx_direct_conversations_buyer_time
    on public.direct_conversations (buyer_id, last_message_at desc);

create index if not exists idx_direct_conversations_seller_time
    on public.direct_conversations (seller_id, last_message_at desc);

create index if not exists idx_direct_messages_conv_created
    on public.direct_messages (conversation_id, created_at asc);

create index if not exists idx_direct_messages_unread
    on public.direct_messages (conversation_id, is_read, sender_id);

alter table public.direct_conversations enable row level security;
alter table public.direct_messages enable row level security;

drop policy if exists "Participants can view direct conversations" on public.direct_conversations;
create policy "Participants can view direct conversations"
    on public.direct_conversations for select to authenticated
    using (auth.uid() = buyer_id or auth.uid() = seller_id);

drop policy if exists "Buyers can create direct conversations" on public.direct_conversations;
create policy "Buyers can create direct conversations"
    on public.direct_conversations for insert to authenticated
    with check (auth.uid() = buyer_id or auth.uid() = seller_id);

drop policy if exists "Participants can update direct conversations" on public.direct_conversations;
create policy "Participants can update direct conversations"
    on public.direct_conversations for update to authenticated
    using (auth.uid() = buyer_id or auth.uid() = seller_id)
    with check (auth.uid() = buyer_id or auth.uid() = seller_id);

drop policy if exists "Participants can view direct messages" on public.direct_messages;
create policy "Participants can view direct messages"
    on public.direct_messages for select to authenticated
    using (
        exists (
            select 1
            from public.direct_conversations c
            where c.id = conversation_id
              and (c.buyer_id = auth.uid() or c.seller_id = auth.uid())
        )
    );

drop policy if exists "Participants can send direct messages" on public.direct_messages;
create policy "Participants can send direct messages"
    on public.direct_messages for insert to authenticated
    with check (
        auth.uid() = sender_id
        and exists (
            select 1
            from public.direct_conversations c
            where c.id = conversation_id
              and (c.buyer_id = auth.uid() or c.seller_id = auth.uid())
        )
    );

drop policy if exists "Recipients can mark direct messages read" on public.direct_messages;
create policy "Recipients can mark direct messages read"
    on public.direct_messages for update to authenticated
    using (
        sender_id <> auth.uid()
        and exists (
            select 1
            from public.direct_conversations c
            where c.id = conversation_id
              and (c.buyer_id = auth.uid() or c.seller_id = auth.uid())
        )
    )
    with check (
        sender_id <> auth.uid()
        and exists (
            select 1
            from public.direct_conversations c
            where c.id = conversation_id
              and (c.buyer_id = auth.uid() or c.seller_id = auth.uid())
        )
    );

drop policy if exists "Senders can edit or delete own direct messages" on public.direct_messages;
create policy "Senders can edit or delete own direct messages"
    on public.direct_messages for update to authenticated
    using (
        sender_id = auth.uid()
        and exists (
            select 1
            from public.direct_conversations c
            where c.id = conversation_id
              and (c.buyer_id = auth.uid() or c.seller_id = auth.uid())
        )
    )
    with check (
        sender_id = auth.uid()
        and exists (
            select 1
            from public.direct_conversations c
            where c.id = conversation_id
              and (c.buyer_id = auth.uid() or c.seller_id = auth.uid())
        )
    );

grant select, insert, update on public.direct_conversations to authenticated;
grant select, insert, update, delete on public.direct_messages to authenticated;
grant all on public.direct_conversations to service_role;
grant all on public.direct_messages to service_role;

-- RPC aman: hanya mengembalikan nama & foto profil lawan bicara yang satu obrolan dengan auth.uid()
create or replace function public.get_direct_chat_peers()
returns table (
    user_id uuid,
    full_name text,
    avatar_url text
)
language sql
security definer
set search_path = public
stable
as $$
    with peers as (
        select case
            when c.buyer_id = auth.uid() then c.seller_id
            else c.buyer_id
        end as peer_id
        from public.direct_conversations c
        where c.buyer_id = auth.uid() or c.seller_id = auth.uid()
    )
    select distinct
        p.id as user_id,
        coalesce(p.full_name, '')::text as full_name,
        coalesce(p.avatar_url, '')::text as avatar_url
    from peers
    join public.profiles p on p.id = peers.peer_id;
$$;

revoke all on function public.get_direct_chat_peers() from public;
grant execute on function public.get_direct_chat_peers() to authenticated, service_role;

-- Trigger otomatis: isi nama asli toko/akun penjual & pembeli meski RLS membatasi baca tabel profiles/businesses
create or replace function public.fill_direct_conversation_names()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    v_store_name text;
    v_buyer_name text;
begin
    select coalesce(nullif(btrim(b.name), ''), nullif(btrim(p.full_name), ''))
      into v_store_name
      from public.profiles p
      left join public.businesses b on b.owner_id = p.id
     where p.id = new.seller_id
     order by b.created_at desc nulls last
     limit 1;

    if v_store_name is not null then
        new.store_name := v_store_name;
    end if;

    select nullif(btrim(p.full_name), '')
      into v_buyer_name
      from public.profiles p
     where p.id = new.buyer_id
     limit 1;

    if v_buyer_name is not null then
        new.buyer_name := v_buyer_name;
    end if;

    return new;
end;
$$;

drop trigger if exists trg_fill_direct_conversation_names on public.direct_conversations;
create trigger trg_fill_direct_conversation_names
    before insert or update of buyer_id, seller_id, store_name, buyer_name
    on public.direct_conversations
    for each row
    execute function public.fill_direct_conversation_names();

notify pgrst, 'reload schema';

commit;
