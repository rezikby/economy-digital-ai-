-- Seller Dashboard Migration (compatible with existing UUID-based public schema)
-- 1) Profiles & active seller / superadmin helpers
-- 2) Businesses backfill for approved sellers & insert policy
-- 3) Products extensions (stock, category, is_active) & strict seller RLS
-- 4) Orders extensions + order_items (uuid) + seller isolation RLS
-- 5) Buyer requests & seller_offers (Penawaran Aktif = negosiasi permintaan pembeli)
-- 6) Seller audit logs (append-only)

-- ============================================================================
-- 1. PROFILES & ROLE HELPERS
-- ============================================================================
alter table public.profiles
    add column if not exists role text not null default 'pembeli'
        check (role in ('pembeli', 'penjual', 'superadmin')),
    add column if not exists full_name text,
    add column if not exists account_status text not null default 'ACTIVE',
    add column if not exists is_buyer boolean not null default true,
    add column if not exists is_seller boolean not null default false,
    add column if not exists is_superadmin boolean not null default false,
    add column if not exists updated_at timestamptz not null default now();

update public.profiles
set role = 'superadmin',
    is_buyer = false,
    is_seller = false
where is_superadmin = true;

update public.profiles
set role = 'penjual',
    is_buyer = false
where is_superadmin = false
  and is_seller = true
  and role = 'pembeli';

create or replace function public.is_seller()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select exists (
        select 1
        from public.profiles
        where id = (select auth.uid())
          and coalesce(is_seller, false) = true
          and coalesce(account_status, 'ACTIVE') = 'ACTIVE'
    );
$$;

create or replace function public.is_superadmin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select exists (
        select 1
        from public.profiles
        where id = (select auth.uid())
          and coalesce(is_superadmin, false) = true
    );
$$;

grant execute on function public.is_seller() to authenticated;
grant execute on function public.is_superadmin() to authenticated;

-- ============================================================================
-- 2. BUSINESSES BACKFILL & RLS
-- ============================================================================
-- Backfill businesses from approved seller_applications missing a business_id
with inserted_businesses as (
    insert into public.businesses (
        owner_id,
        name,
        business_category,
        address,
        phone,
        description,
        photo_url
    )
    select distinct on (sa.user_id)
        sa.user_id,
        sa.business_name,
        sa.business_category,
        sa.address,
        sa.phone,
        sa.description,
        sa.photo_url
    from public.seller_applications sa
    where sa.status = 'APPROVED'
      and sa.business_id is null
      and not exists (
          select 1
          from public.businesses b
          where b.owner_id = sa.user_id
      )
    order by sa.user_id, sa.created_at desc
    returning id, owner_id
)
update public.seller_applications sa
set business_id = b.id
from public.businesses b
where sa.user_id = b.owner_id
  and sa.status = 'APPROVED'
  and sa.business_id is null;

-- Backfill businesses for any active seller profile without a business row
insert into public.businesses (
    owner_id,
    name,
    business_category,
    address,
    phone,
    description
)
select
    p.id,
    coalesce(nullif(trim(p.full_name), ''), split_part(coalesce(p.email, 'Toko'), '@', 1)),
    'UMKM',
    '-',
    p.phone,
    ''
from public.profiles p
where coalesce(p.is_seller, false) = true
  and not exists (
      select 1
      from public.businesses b
      where b.owner_id = p.id
  );

alter table public.businesses enable row level security;
grant select, insert, update on table public.businesses to authenticated;

drop policy if exists "businesses_insert_own" on public.businesses;
create policy "businesses_insert_own"
    on public.businesses for insert to authenticated
    with check (
        owner_id = (select auth.uid())
        and (select public.is_seller())
    );

-- ============================================================================
-- 3. PRODUCTS EXTENSIONS & STRICT SELLER RLS
-- ============================================================================
alter table public.products
    add column if not exists seller_id uuid references public.profiles (id) on delete cascade,
    add column if not exists category varchar(80),
    add column if not exists stock integer not null default 0 check (stock >= 0),
    add column if not exists is_active boolean not null default true,
    add column if not exists updated_at timestamptz not null default now();

alter table public.products
    alter column unit set default 'pcs',
    alter column min_price set default 0;

-- Backfill seller_id from businesses.owner_id
update public.products p
set seller_id = b.owner_id
from public.businesses b
where p.business_id = b.id
  and p.seller_id is null;

-- Backfill stock from inventory if any inventory rows exist
update public.products p
set stock = greatest(0, coalesce(i.quantity, 0)::integer)
from public.inventory i
where i.product_id = p.id
  and p.stock = 0
  and coalesce(i.quantity, 0) > 0;

create index if not exists idx_products_seller_created
    on public.products (seller_id, created_at desc);

alter table public.products enable row level security;
grant select, insert, update, delete on table public.products to authenticated;

drop policy if exists "Authenticated users read products" on public.products;
create policy "Authenticated users read products"
    on public.products for select to authenticated
    using (
        (is_active = true and status = 'ACTIVE')
        or seller_id = (select auth.uid())
        or public.owns_business(business_id)
        or (select public.is_superadmin())
    );

drop policy if exists "Sellers insert own products" on public.products;
create policy "Sellers insert own products"
    on public.products for insert to authenticated
    with check (
        seller_id = (select auth.uid())
        and (select public.is_seller())
        and public.owns_business(business_id)
    );

drop policy if exists "Sellers update own products" on public.products;
create policy "Sellers update own products"
    on public.products for update to authenticated
    using (
        (seller_id = (select auth.uid()) or public.owns_business(business_id))
        and (select public.is_seller())
    )
    with check (
        seller_id = (select auth.uid())
        and (select public.is_seller())
        and public.owns_business(business_id)
    );

drop policy if exists "Sellers delete own products" on public.products;
create policy "Sellers delete own products"
    on public.products for delete to authenticated
    using (
        (seller_id = (select auth.uid()) or public.owns_business(business_id))
        and (select public.is_seller())
    );

-- ============================================================================
-- 4. ORDERS EXTENSIONS & ORDER ITEMS (UUID)
-- ============================================================================
alter table public.orders
    add column if not exists seller_id uuid references public.profiles (id) on delete cascade,
    add column if not exists buyer_name text,
    add column if not exists total integer,
    add column if not exists shipping_address text,
    add column if not exists notes text,
    add column if not exists courier varchar(60),
    add column if not exists tracking_number varchar(100),
    add column if not exists cancel_reason text,
    add column if not exists updated_at timestamptz not null default now();

-- Backfill seller_id and total from businesses / total_amount
update public.orders o
set seller_id = coalesce(o.seller_id, b.owner_id),
    total = coalesce(o.total, o.total_amount::integer, 0)
from public.businesses b
where o.business_id = b.id
  and (o.seller_id is null or o.total is null);

create table if not exists public.order_items (
    id uuid primary key default gen_random_uuid(),
    order_id uuid not null references public.orders (id) on delete cascade,
    product_id uuid references public.products (id) on delete set null,
    seller_id uuid not null references public.profiles (id) on delete cascade,
    product_name varchar(150) not null,
    unit_price integer not null check (unit_price >= 0),
    quantity integer not null check (quantity > 0),
    subtotal integer not null check (subtotal >= 0),
    created_at timestamptz not null default now()
);

create index if not exists idx_orders_seller_status_created
    on public.orders (seller_id, status, created_at desc);
create index if not exists idx_orders_buyer_created
    on public.orders (buyer_id, created_at desc);
create index if not exists idx_order_items_order_id
    on public.order_items (order_id);
create index if not exists idx_order_items_seller_id
    on public.order_items (seller_id);

alter table public.orders enable row level security;
alter table public.order_items enable row level security;

grant select, insert, update on table public.orders to authenticated;
grant select, insert on table public.order_items to authenticated;

drop policy if exists "Buyers, sellers, and admins read scoped orders" on public.orders;
create policy "Buyers, sellers, and admins read scoped orders"
    on public.orders for select to authenticated
    using (
        buyer_id = (select auth.uid())
        or ((seller_id = (select auth.uid()) or public.owns_business(business_id)) and (select public.is_seller()))
        or (select public.is_superadmin())
    );

drop policy if exists "Users insert own orders" on public.orders;
create policy "Users insert own orders"
    on public.orders for insert to authenticated
    with check (buyer_id = (select auth.uid()));

drop policy if exists "Sellers update own store orders" on public.orders;
create policy "Sellers update own store orders"
    on public.orders for update to authenticated
    using (
        ((seller_id = (select auth.uid()) or public.owns_business(business_id)) and (select public.is_seller()))
        or (select public.is_superadmin())
    )
    with check (
        ((seller_id = (select auth.uid()) or public.owns_business(business_id)) and (select public.is_seller()))
        or (select public.is_superadmin())
    );

drop policy if exists "Scoped read order items" on public.order_items;
create policy "Scoped read order items"
    on public.order_items for select to authenticated
    using (
        exists (
            select 1
            from public.orders o
            where o.id = order_items.order_id
              and (
                  o.buyer_id = (select auth.uid())
                  or ((o.seller_id = (select auth.uid()) or public.owns_business(o.business_id)) and (select public.is_seller()))
                  or (select public.is_superadmin())
              )
        )
    );

drop policy if exists "Buyers insert own order items" on public.order_items;
create policy "Buyers insert own order items"
    on public.order_items for insert to authenticated
    with check (
        exists (
            select 1
            from public.orders o
            where o.id = order_items.order_id
              and o.buyer_id = (select auth.uid())
        )
    );

-- ============================================================================
-- 5. PENAWARAN AKTIF: BUYER REQUESTS & SELLER OFFERS (NEGOSIASI PEMBELI)
-- ============================================================================
alter table public.buyer_requests
    add column if not exists buyer_name text,
    add column if not exists category varchar(80),
    add column if not exists expires_at timestamptz;

alter table public.buyer_requests
    alter column unit set default 'pcs';

create table if not exists public.seller_offers (
    id uuid primary key default gen_random_uuid(),
    request_id uuid not null references public.buyer_requests (id) on delete cascade,
    seller_id uuid not null references public.profiles (id) on delete cascade,
    product_id uuid references public.products (id) on delete set null,
    offered_price integer not null check (offered_price > 0),
    offered_quantity integer not null check (offered_quantity > 0),
    message text not null default '',
    status varchar(20) not null default 'PENDING'
        check (status in ('PENDING', 'ACCEPTED', 'REJECTED', 'WITHDRAWN', 'EXPIRED')),
    expires_at timestamptz not null default (now() + interval '5 minutes'),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index if not exists idx_buyer_requests_status_created
    on public.buyer_requests (status, created_at desc);
create index if not exists idx_seller_offers_seller_created
    on public.seller_offers (seller_id, created_at desc);
create index if not exists idx_seller_offers_request
    on public.seller_offers (request_id);

alter table public.buyer_requests enable row level security;
alter table public.seller_offers enable row level security;

grant select, insert, update on table public.buyer_requests to authenticated;
grant select, insert, update, delete on table public.seller_offers to authenticated;

drop policy if exists "Buyers and sellers read buyer requests" on public.buyer_requests;
create policy "Buyers and sellers read buyer requests"
    on public.buyer_requests for select to authenticated
    using (
        buyer_id = (select auth.uid())
        or (status in ('OPEN', 'MATCHED') and (select public.is_seller()))
        or (select public.is_superadmin())
    );

drop policy if exists "Sellers read own offers and buyers read request offers"
    on public.seller_offers;
create policy "Sellers read own offers and buyers read request offers"
    on public.seller_offers for select to authenticated
    using (
        (seller_id = (select auth.uid()) and (select public.is_seller()))
        or exists (
            select 1
            from public.buyer_requests br
            where br.id::text = seller_offers.request_id::text
              and br.buyer_id = (select auth.uid())
        )
        or (select public.is_superadmin())
    );

drop policy if exists "Sellers insert own offers" on public.seller_offers;
create policy "Sellers insert own offers"
    on public.seller_offers for insert to authenticated
    with check (
        seller_id = (select auth.uid())
        and (select public.is_seller())
        and (
            product_id is null
            or exists (
                select 1
                from public.products p
                where p.id = seller_offers.product_id
                  and p.seller_id = (select auth.uid())
            )
        )
    );

drop policy if exists "Sellers update own offers or buyers respond" on public.seller_offers;
create policy "Sellers update own offers or buyers respond"
    on public.seller_offers for update to authenticated
    using (
        (seller_id = (select auth.uid()) and (select public.is_seller()))
        or exists (
            select 1
            from public.buyer_requests br
            where br.id::text = seller_offers.request_id::text
              and br.buyer_id = (select auth.uid())
        )
        or (select public.is_superadmin())
    )
    with check (
        (seller_id = (select auth.uid()) and (select public.is_seller()))
        or exists (
            select 1
            from public.buyer_requests br
            where br.id::text = seller_offers.request_id::text
              and br.buyer_id = (select auth.uid())
        )
        or (select public.is_superadmin())
    );

drop policy if exists "Sellers delete own offers" on public.seller_offers;
create policy "Sellers delete own offers"
    on public.seller_offers for delete to authenticated
    using (
        seller_id = (select auth.uid())
        and (select public.is_seller())
    );

-- ============================================================================
-- 6. SELLER AUDIT LOGS (APPEND-ONLY)
-- ============================================================================
create table if not exists public.seller_audit_logs (
    id uuid primary key default gen_random_uuid(),
    seller_id uuid not null references public.profiles (id) on delete cascade,
    actor_id uuid not null references public.profiles (id) on delete cascade,
    action varchar(60) not null,
    entity_type varchar(40) not null,
    entity_id text not null,
    metadata jsonb not null default '{}'::jsonb,
    created_at timestamptz not null default now()
);

create index if not exists idx_seller_audit_logs_seller_created
    on public.seller_audit_logs (seller_id, created_at desc);

alter table public.seller_audit_logs enable row level security;
grant select, insert on table public.seller_audit_logs to authenticated;

drop policy if exists "Sellers read own audit logs or admins read all"
    on public.seller_audit_logs;
create policy "Sellers read own audit logs or admins read all"
    on public.seller_audit_logs for select to authenticated
    using (
        (seller_id = (select auth.uid()) and (select public.is_seller()))
        or (select public.is_superadmin())
    );

drop policy if exists "Sellers insert own audit logs" on public.seller_audit_logs;
create policy "Sellers insert own audit logs"
    on public.seller_audit_logs for insert to authenticated
    with check (
        seller_id = (select auth.uid())
        and actor_id = (select auth.uid())
        and (select public.is_seller())
    );

notify pgrst, 'reload schema';
