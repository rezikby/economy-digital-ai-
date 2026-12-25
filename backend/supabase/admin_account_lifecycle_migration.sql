-- Apply after schema.sql and seller_dashboard_migration.sql.
-- Suspended accounts must not retain access through existing Supabase JWTs.

begin;

alter table public.profiles
    add column if not exists name text not null default '',
    add column if not exists role text not null default 'pembeli'
    check (role in ('pembeli', 'penjual', 'superadmin'));

with role_facts as (
    select
        profile.id,
        coalesce(
            auth_user.raw_app_meta_data ->> 'role' = 'superadmin',
            false
        ) as should_be_superadmin,
        (
            coalesce(profile.is_seller, false)
            or coalesce(profile.role = 'penjual', false)
            or exists (
                select 1
                from public.seller_applications as application
                where application.user_id = profile.id
                  and upper(coalesce(application.status, '')) = 'APPROVED'
            )
        ) as should_be_seller
    from public.profiles as profile
    join auth.users as auth_user on auth_user.id = profile.id
)
update public.profiles as profile
set is_superadmin = role_facts.should_be_superadmin,
    role = case
        when role_facts.should_be_superadmin then 'superadmin'
        when role_facts.should_be_seller then 'penjual'
        else 'pembeli'
    end,
    is_buyer = not role_facts.should_be_superadmin
        and not role_facts.should_be_seller,
    is_seller = not role_facts.should_be_superadmin
        and role_facts.should_be_seller
from role_facts
where role_facts.id = profile.id;

alter table public.profiles
    alter column role set not null,
    alter column is_buyer set not null,
    alter column is_seller set not null,
    alter column is_superadmin set not null;

alter table public.profiles
    drop constraint if exists profiles_one_role_only;
alter table public.profiles
    add constraint profiles_one_role_only check (
        (role = 'pembeli' and is_buyer and not is_seller and not is_superadmin)
        or (role = 'penjual' and not is_buyer and is_seller and not is_superadmin)
        or (role = 'superadmin' and not is_buyer and not is_seller and is_superadmin)
    );

create or replace function public.is_active_user()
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
          and upper(coalesce(account_status, 'ACTIVE')) = 'ACTIVE'
    );
$$;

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
          and upper(coalesce(account_status, 'ACTIVE')) = 'ACTIVE'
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
          and upper(coalesce(account_status, 'ACTIVE')) = 'ACTIVE'
    );
$$;

grant execute on function public.is_active_user() to authenticated;
grant execute on function public.is_seller() to authenticated;
grant execute on function public.is_superadmin() to authenticated;

create or replace function public.admin_dashboard_summary()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    with profile_metrics as (
        select
            count(*) as users_total,
            count(*) filter (where is_buyer) as buyers_total,
            count(*) filter (where is_seller) as sellers_total
        from public.profiles
    ),
    product_metrics as (
        select count(*) as products_total
        from public.products
    ),
    order_metrics as (
        select
            count(*) as orders_total,
            count(*) filter (
                where created_at >= (
                    date_trunc('day', now() at time zone 'UTC') at time zone 'UTC'
                )
            ) as orders_today,
            count(*) filter (where status = 'pending') as orders_pending,
            count(*) filter (where status = 'completed') as orders_completed,
            count(*) filter (where status = 'cancelled') as orders_cancelled
        from public.orders
    )
    select jsonb_build_object(
        'users_total', profile_metrics.users_total,
        'buyers_total', profile_metrics.buyers_total,
        'sellers_total', profile_metrics.sellers_total,
        'products_total', product_metrics.products_total,
        'orders_total', order_metrics.orders_total,
        'orders_today', order_metrics.orders_today,
        'orders_pending', order_metrics.orders_pending,
        'orders_completed', order_metrics.orders_completed,
        'orders_cancelled', order_metrics.orders_cancelled
    )
    from profile_metrics
    cross join product_metrics
    cross join order_metrics;
$$;

revoke all on function public.admin_dashboard_summary()
    from public, anon, authenticated;
grant execute on function public.admin_dashboard_summary() to service_role;

create table if not exists public.ai_audit_logs (
    id uuid primary key default gen_random_uuid(),
    actor_id uuid references public.profiles (id) on delete set null,
    actor_role text not null,
    action text not null,
    details jsonb not null default '{}'::jsonb,
    requires_approval boolean not null default false,
    created_at timestamptz not null default now()
);

alter table public.ai_audit_logs
    add column if not exists requires_approval boolean not null default false;
alter table public.ai_audit_logs enable row level security;
grant select on public.ai_audit_logs to authenticated;
grant select, insert on public.ai_audit_logs to service_role;

drop policy if exists "Active superadmins read AI audit logs"
    on public.ai_audit_logs;
create policy "Active superadmins read AI audit logs"
    on public.ai_audit_logs for select to authenticated
    using ((select public.is_superadmin()));

drop policy if exists "Users read own profile or admins read all"
    on public.profiles;
create policy "Users read own profile or admins read all"
    on public.profiles for select to authenticated
    using (
        (select public.is_active_user())
        and (
            (select auth.uid()) = id
            or (select public.is_superadmin())
        )
    );

drop policy if exists "Authenticated users read products"
    on public.products;
create policy "Authenticated users read products"
    on public.products for select to authenticated
    using (
        (select public.is_active_user())
        and (
            (is_active = true and status = 'ACTIVE')
            or seller_id = (select auth.uid())
            or public.owns_business(business_id)
            or (select public.is_superadmin())
        )
    );

drop policy if exists "Sellers insert own products" on public.products;
create policy "Sellers insert own products"
    on public.products for insert to authenticated
    with check (
        (select public.is_active_user())
        and seller_id = (select auth.uid())
        and (select public.is_seller())
        and public.owns_business(business_id)
    );

drop policy if exists "Sellers update own products" on public.products;
create policy "Sellers update own products"
    on public.products for update to authenticated
    using (
        (select public.is_active_user())
        and (seller_id = (select auth.uid()) or public.owns_business(business_id))
        and (select public.is_seller())
    )
    with check (
        (select public.is_active_user())
        and seller_id = (select auth.uid())
        and (select public.is_seller())
        and public.owns_business(business_id)
    );

drop policy if exists "Sellers delete own products" on public.products;
create policy "Sellers delete own products"
    on public.products for delete to authenticated
    using (
        (select public.is_active_user())
        and (seller_id = (select auth.uid()) or public.owns_business(business_id))
        and (select public.is_seller())
    );

drop policy if exists "Buyers, sellers, and admins read scoped orders"
    on public.orders;
create policy "Buyers, sellers, and admins read scoped orders"
    on public.orders for select to authenticated
    using (
        (select public.is_active_user())
        and (
            buyer_id = (select auth.uid())
            or (
                (seller_id = (select auth.uid()) or public.owns_business(business_id))
                and (select public.is_seller())
            )
            or (select public.is_superadmin())
        )
    );

drop policy if exists "Users insert own orders" on public.orders;
create policy "Users insert own orders"
    on public.orders for insert to authenticated
    with check (
        (select public.is_active_user())
        and buyer_id = (select auth.uid())
    );

drop policy if exists "Sellers update own store orders" on public.orders;
create policy "Sellers update own store orders"
    on public.orders for update to authenticated
    using (
        (select public.is_active_user())
        and (
            (
                (seller_id = (select auth.uid()) or public.owns_business(business_id))
                and (select public.is_seller())
            )
            or (select public.is_superadmin())
        )
    )
    with check (
        (select public.is_active_user())
        and (
            (
                (seller_id = (select auth.uid()) or public.owns_business(business_id))
                and (select public.is_seller())
            )
            or (select public.is_superadmin())
        )
    );

drop policy if exists "Scoped read order items" on public.order_items;
create policy "Scoped read order items"
    on public.order_items for select to authenticated
    using (
        (select public.is_active_user())
        and exists (
            select 1
            from public.orders o
            where o.id = order_items.order_id
              and (
                  o.buyer_id = (select auth.uid())
                  or (
                      (o.seller_id = (select auth.uid()) or public.owns_business(o.business_id))
                      and (select public.is_seller())
                  )
                  or (select public.is_superadmin())
              )
        )
    );

drop policy if exists "Buyers insert own order items" on public.order_items;
create policy "Buyers insert own order items"
    on public.order_items for insert to authenticated
    with check (
        (select public.is_active_user())
        and exists (
            select 1
            from public.orders o
            where o.id = order_items.order_id
              and o.buyer_id = (select auth.uid())
        )
    );

drop policy if exists "Buyers and sellers read buyer requests"
    on public.buyer_requests;
create policy "Buyers and sellers read buyer requests"
    on public.buyer_requests for select to authenticated
    using (
        (select public.is_active_user())
        and (
            buyer_id = (select auth.uid())
            or (status in ('OPEN', 'MATCHED', 'NEGOTIATING') and (select public.is_seller()))
            or (select public.is_superadmin())
        )
    );

drop policy if exists "Buyers insert own requests" on public.buyer_requests;
create policy "Buyers insert own requests"
    on public.buyer_requests for insert to authenticated
    with check (
        (select public.is_active_user())
        and buyer_id = (select auth.uid())
    );

drop policy if exists "Buyers update own requests" on public.buyer_requests;
create policy "Buyers update own requests"
    on public.buyer_requests for update to authenticated
    using (
        (select public.is_active_user())
        and (
            buyer_id = (select auth.uid())
            or (select public.is_superadmin())
        )
    )
    with check (
        (select public.is_active_user())
        and (
            buyer_id = (select auth.uid())
            or (select public.is_superadmin())
        )
    );

drop policy if exists "Sellers read own offers and buyers read request offers"
    on public.seller_offers;
create policy "Sellers read own offers and buyers read request offers"
    on public.seller_offers for select to authenticated
    using (
        (select public.is_active_user())
        and (
            (seller_id = (select auth.uid()) and (select public.is_seller()))
            or exists (
                select 1
                from public.buyer_requests br
                where br.id::text = seller_offers.request_id::text
                  and br.buyer_id = (select auth.uid())
            )
            or (select public.is_superadmin())
        )
    );

drop policy if exists "Sellers insert own offers" on public.seller_offers;
create policy "Sellers insert own offers"
    on public.seller_offers for insert to authenticated
    with check (
        (select public.is_active_user())
        and seller_id = (select auth.uid())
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

drop policy if exists "Sellers update own offers or buyers respond"
    on public.seller_offers;
create policy "Sellers update own offers or buyers respond"
    on public.seller_offers for update to authenticated
    using (
        (select public.is_active_user())
        and (
            (seller_id = (select auth.uid()) and (select public.is_seller()))
            or exists (
                select 1
                from public.buyer_requests br
                where br.id::text = seller_offers.request_id::text
                  and br.buyer_id = (select auth.uid())
            )
            or (select public.is_superadmin())
        )
    )
    with check (
        (select public.is_active_user())
        and (
            (seller_id = (select auth.uid()) and (select public.is_seller()))
            or exists (
                select 1
                from public.buyer_requests br
                where br.id::text = seller_offers.request_id::text
                  and br.buyer_id = (select auth.uid())
            )
            or (select public.is_superadmin())
        )
    );

drop policy if exists "Sellers delete own offers" on public.seller_offers;
create policy "Sellers delete own offers"
    on public.seller_offers for delete to authenticated
    using (
        (select public.is_active_user())
        and seller_id = (select auth.uid())
        and (select public.is_seller())
    );

drop policy if exists "Sellers read own audit logs or admins read all"
    on public.seller_audit_logs;
create policy "Sellers read own audit logs or admins read all"
    on public.seller_audit_logs for select to authenticated
    using (
        (select public.is_active_user())
        and (
            (seller_id = (select auth.uid()) and (select public.is_seller()))
            or (select public.is_superadmin())
        )
    );

drop policy if exists "Sellers insert own audit logs" on public.seller_audit_logs;
create policy "Sellers insert own audit logs"
    on public.seller_audit_logs for insert to authenticated
    with check (
        (select public.is_active_user())
        and seller_id = (select auth.uid())
        and actor_id = (select auth.uid())
        and (select public.is_seller())
    );

drop policy if exists "Users read own seller applications"
    on public.seller_applications;
create policy "Users read own seller applications"
    on public.seller_applications for select to authenticated
    using (
        (select public.is_active_user())
        and (
            user_id = (select auth.uid())
            or (select public.is_superadmin())
        )
    );

drop policy if exists "Users insert own pending seller applications"
    on public.seller_applications;
create policy "Users insert own pending seller applications"
    on public.seller_applications for insert to authenticated
    with check (
        (select public.is_active_user())
        and user_id = (select auth.uid())
        and status = 'PENDING'
    );

create or replace function public.admin_manage_accounts_bulk(
    p_user_ids uuid[],
    p_operation text
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    eligible_count integer;
    affected_count integer;
begin
    if p_user_ids is null or cardinality(p_user_ids) = 0 then
        raise exception 'Daftar akun untuk aksi massal tidak boleh kosong.';
    end if;
    if p_operation is null
       or p_operation not in (
           'activate_suspended',
           'delete_suspended',
           'delete_all'
       ) then
        raise exception 'Jenis aksi massal tidak valid.';
    end if;
    if exists (
        select 1
        from unnest(p_user_ids) as requested(user_id)
        where requested.user_id is null
    ) then
        raise exception 'Daftar akun tidak boleh berisi ID kosong.';
    end if;
    if cardinality(p_user_ids) <> (
        select count(distinct requested.user_id)
        from unnest(p_user_ids) as requested(user_id)
    ) then
        raise exception 'Daftar akun berisi ID duplikat.';
    end if;

    perform 1
    from public.profiles as profile
    where profile.id = any(p_user_ids)
    for update;
    perform 1
    from auth.users as auth_user
    where auth_user.id = any(p_user_ids)
    for update;

    select count(*)
    into eligible_count
    from public.profiles as profile
    where profile.id = any(p_user_ids)
      and coalesce(profile.is_superadmin, false) = false
      and lower(coalesce(profile.role, '')) <> 'superadmin'
      and (
          coalesce(profile.is_buyer, false) = true
          or coalesce(profile.is_seller, false) = true
      )
      and not exists (
          select 1
          from auth.users as auth_user
          where auth_user.id = profile.id
            and lower(
                coalesce(auth_user.raw_app_meta_data ->> 'role', '')
            ) = 'superadmin'
      )
      and (
          p_operation = 'delete_all'
          or upper(coalesce(profile.account_status, 'ACTIVE')) = 'SUSPENDED'
      );

    if eligible_count <> cardinality(p_user_ids) then
        raise exception
            'Target berubah, tidak ditemukan, atau termasuk akun terlindungi. Tidak ada perubahan yang dilakukan.';
    end if;

    if p_operation = 'activate_suspended' then
        update public.profiles
        set account_status = 'ACTIVE',
            updated_at = now()
        where id = any(p_user_ids)
          and upper(coalesce(account_status, 'ACTIVE')) = 'SUSPENDED';
        get diagnostics affected_count = row_count;

        if affected_count <> eligible_count then
            raise exception 'Tidak semua akun suspend berhasil diaktifkan.';
        end if;
        return affected_count;
    end if;

    delete from public.payments as payment
    where payment.order_id in (
        select order_row.id
        from public.orders as order_row
        where order_row.buyer_id = any(p_user_ids)
           or order_row.seller_id = any(p_user_ids)
           or order_row.business_id in (
               select business.id
               from public.businesses as business
               where business.owner_id = any(p_user_ids)
           )
           or order_row.product_id in (
               select product.id
               from public.products as product
               where product.seller_id = any(p_user_ids)
                  or product.business_id in (
                      select business.id
                      from public.businesses as business
                      where business.owner_id = any(p_user_ids)
                  )
           )
           or order_row.offer_id in (
               select offer.id
               from public.offers as offer
               where offer.buyer_id = any(p_user_ids)
                  or offer.business_id in (
                      select business.id
                      from public.businesses as business
                      where business.owner_id = any(p_user_ids)
                  )
                  or offer.product_id in (
                      select product.id
                      from public.products as product
                      where product.seller_id = any(p_user_ids)
                         or product.business_id in (
                             select business.id
                             from public.businesses as business
                             where business.owner_id = any(p_user_ids)
                         )
                  )
           )
    );

    delete from public.orders as order_row
    where order_row.buyer_id = any(p_user_ids)
       or order_row.seller_id = any(p_user_ids)
       or order_row.business_id in (
           select business.id
           from public.businesses as business
           where business.owner_id = any(p_user_ids)
       )
       or order_row.product_id in (
           select product.id
           from public.products as product
           where product.seller_id = any(p_user_ids)
              or product.business_id in (
                  select business.id
                  from public.businesses as business
                  where business.owner_id = any(p_user_ids)
              )
       )
       or order_row.offer_id in (
           select offer.id
           from public.offers as offer
           where offer.buyer_id = any(p_user_ids)
              or offer.business_id in (
                  select business.id
                  from public.businesses as business
                  where business.owner_id = any(p_user_ids)
              )
              or offer.product_id in (
                  select product.id
                  from public.products as product
                  where product.seller_id = any(p_user_ids)
                     or product.business_id in (
                         select business.id
                         from public.businesses as business
                         where business.owner_id = any(p_user_ids)
                     )
              )
       );

    delete from public.offers as offer
    where offer.buyer_id = any(p_user_ids)
       or offer.business_id in (
           select business.id
           from public.businesses as business
           where business.owner_id = any(p_user_ids)
       )
       or offer.product_id in (
           select product.id
           from public.products as product
           where product.seller_id = any(p_user_ids)
              or product.business_id in (
                  select business.id
                  from public.businesses as business
                  where business.owner_id = any(p_user_ids)
              )
       );

    delete from auth.users as auth_user
    where auth_user.id = any(p_user_ids);
    get diagnostics affected_count = row_count;

    if affected_count <> eligible_count then
        raise exception 'Tidak semua akun Auth berhasil dihapus.';
    end if;

    return affected_count;
end;
$$;

create or replace function public.admin_delete_user_cascade(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform public.admin_manage_accounts_bulk(
        array[p_user_id],
        'delete_all'
    );
end;
$$;

revoke all on function public.admin_manage_accounts_bulk(uuid[], text)
    from public, anon, authenticated;
grant execute on function public.admin_manage_accounts_bulk(uuid[], text)
    to service_role;
revoke all on function public.admin_delete_user_cascade(uuid)
    from public, anon, authenticated;
grant execute on function public.admin_delete_user_cascade(uuid)
    to service_role;

notify pgrst, 'reload schema';

commit;
