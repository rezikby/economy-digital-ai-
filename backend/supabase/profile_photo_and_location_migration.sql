-- Migration: Profile photo upload & runtime location data
-- 1) Profiles: default_address, latitude, longitude, location_updated_at + safe self-update RLS
-- 2) Orders: shipping_latitude, shipping_longitude, shipping_location_updated_at (strict existing RLS preserved)
-- 3) Seller applications & businesses: latitude, longitude, location_updated_at + scoped update RLS
-- 4) Supabase Storage bucket `profile-avatars` (2 MB, JPG/PNG/WEBP) + owner-scoped object RLS

begin;

-- ============================================================================
-- 1. PROFILES: LOCATION COLUMNS, COORDINATE VALIDATION & SELF-UPDATE RLS
-- ============================================================================
alter table public.profiles
    add column if not exists default_address text,
    add column if not exists latitude double precision,
    add column if not exists longitude double precision,
    add column if not exists location_updated_at timestamptz;

do $$
begin
    if not exists (
        select 1 from pg_constraint
        where conname = 'profiles_latitude_range_check'
          and conrelid = 'public.profiles'::regclass
    ) then
        alter table public.profiles
            add constraint profiles_latitude_range_check
            check (latitude is null or (latitude >= -90 and latitude <= 90));
    end if;

    if not exists (
        select 1 from pg_constraint
        where conname = 'profiles_longitude_range_check'
          and conrelid = 'public.profiles'::regclass
    ) then
        alter table public.profiles
            add constraint profiles_longitude_range_check
            check (longitude is null or (longitude >= -180 and longitude <= 180));
    end if;
end
$$;

-- Restrict authenticated updates strictly to safe self-profile columns
-- (never role, is_buyer, is_seller, is_superadmin, account_status, or email)
grant update (
    full_name,
    name,
    phone,
    avatar_url,
    default_address,
    latitude,
    longitude,
    location_updated_at,
    updated_at
) on table public.profiles to authenticated;

drop policy if exists "Users update own profile" on public.profiles;
create policy "Users update own profile"
    on public.profiles for update to authenticated
    using ((select auth.uid()) = id)
    with check ((select auth.uid()) = id);

-- ============================================================================
-- 2. ORDERS: SHIPPING COORDINATES & VALIDATION
-- ============================================================================
alter table public.orders
    add column if not exists shipping_latitude double precision,
    add column if not exists shipping_longitude double precision,
    add column if not exists shipping_location_updated_at timestamptz;

do $$
begin
    if not exists (
        select 1 from pg_constraint
        where conname = 'orders_shipping_latitude_range_check'
          and conrelid = 'public.orders'::regclass
    ) then
        alter table public.orders
            add constraint orders_shipping_latitude_range_check
            check (
                shipping_latitude is null
                or (shipping_latitude >= -90 and shipping_latitude <= 90)
            );
    end if;

    if not exists (
        select 1 from pg_constraint
        where conname = 'orders_shipping_longitude_range_check'
          and conrelid = 'public.orders'::regclass
    ) then
        alter table public.orders
            add constraint orders_shipping_longitude_range_check
            check (
                shipping_longitude is null
                or (shipping_longitude >= -180 and shipping_longitude <= 180)
            );
    end if;
end
$$;

-- Re-assert strict order read RLS so shipping address & coordinates remain scoped
-- only to the order's buyer, the order's seller, or a superadmin.
drop policy if exists "Buyers, sellers, and admins read scoped orders" on public.orders;
create policy "Buyers, sellers, and admins read scoped orders"
    on public.orders for select to authenticated
    using (
        buyer_id = (select auth.uid())
        or (seller_id = (select auth.uid()) and (select public.is_seller()))
        or (select public.is_superadmin())
    );

-- ============================================================================
-- 3. SELLER APPLICATIONS & BUSINESSES: LOCATION COLUMNS & UPDATE RLS
-- ============================================================================
alter table public.seller_applications
    add column if not exists latitude double precision,
    add column if not exists longitude double precision,
    add column if not exists location_updated_at timestamptz;

do $$
begin
    if not exists (
        select 1 from pg_constraint
        where conname = 'seller_applications_latitude_range_check'
          and conrelid = 'public.seller_applications'::regclass
    ) then
        alter table public.seller_applications
            add constraint seller_applications_latitude_range_check
            check (latitude is null or (latitude >= -90 and latitude <= 90));
    end if;

    if not exists (
        select 1 from pg_constraint
        where conname = 'seller_applications_longitude_range_check'
          and conrelid = 'public.seller_applications'::regclass
    ) then
        alter table public.seller_applications
            add constraint seller_applications_longitude_range_check
            check (longitude is null or (longitude >= -180 and longitude <= 180));
    end if;
end
$$;

do $$
begin
    if to_regclass('public.businesses') is not null then
        alter table public.businesses
            add column if not exists latitude double precision,
            add column if not exists longitude double precision,
            add column if not exists location_updated_at timestamptz;

        if not exists (
            select 1 from pg_constraint
            where conname = 'businesses_latitude_range_check'
              and conrelid = 'public.businesses'::regclass
        ) then
            alter table public.businesses
                add constraint businesses_latitude_range_check
                check (latitude is null or (latitude >= -90 and latitude <= 90));
        end if;

        if not exists (
            select 1 from pg_constraint
            where conname = 'businesses_longitude_range_check'
              and conrelid = 'public.businesses'::regclass
        ) then
            alter table public.businesses
                add constraint businesses_longitude_range_check
                check (longitude is null or (longitude >= -180 and longitude <= 180));
        end if;

        drop policy if exists "businesses_update_own" on public.businesses;
        create policy "businesses_update_own"
            on public.businesses for update to authenticated
            using (
                (owner_id = (select auth.uid()) and (select public.is_seller()))
                or (select public.is_superadmin())
            )
            with check (
                (owner_id = (select auth.uid()) and (select public.is_seller()))
                or (select public.is_superadmin())
            );
    end if;
end
$$;

-- ============================================================================
-- 4. SUPABASE STORAGE BUCKET `profile-avatars` (2 MB, JPG/PNG/WEBP)
-- ============================================================================
insert into storage.buckets (
    id,
    name,
    public,
    file_size_limit,
    allowed_mime_types
)
values (
    'profile-avatars',
    'profile-avatars',
    true,
    2097152,
    array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- Owner-scoped SELECT, INSERT, UPDATE, DELETE on storage.objects
-- (SELECT + INSERT + UPDATE are required for upsert; public URL display uses public bucket CDN)
drop policy if exists "Users read own profile avatar objects" on storage.objects;
create policy "Users read own profile avatar objects"
    on storage.objects for select to authenticated
    using (
        bucket_id = 'profile-avatars'
        and (storage.foldername(name))[1] = ((select auth.uid())::text)
    );

drop policy if exists "Users upload own profile avatar objects" on storage.objects;
create policy "Users upload own profile avatar objects"
    on storage.objects for insert to authenticated
    with check (
        bucket_id = 'profile-avatars'
        and (storage.foldername(name))[1] = ((select auth.uid())::text)
    );

drop policy if exists "Users update own profile avatar objects" on storage.objects;
create policy "Users update own profile avatar objects"
    on storage.objects for update to authenticated
    using (
        bucket_id = 'profile-avatars'
        and (storage.foldername(name))[1] = ((select auth.uid())::text)
    )
    with check (
        bucket_id = 'profile-avatars'
        and (storage.foldername(name))[1] = ((select auth.uid())::text)
    );

drop policy if exists "Users delete own profile avatar objects" on storage.objects;
create policy "Users delete own profile avatar objects"
    on storage.objects for delete to authenticated
    using (
        bucket_id = 'profile-avatars'
        and (storage.foldername(name))[1] = ((select auth.uid())::text)
    );

notify pgrst, 'reload schema';

commit;
