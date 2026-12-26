create or replace function public.admin_dashboard_summary()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
    with utc_window as (
        select
            (now() at time zone 'UTC')::date as today,
            (((now() at time zone 'UTC')::date - 6)::timestamp
                at time zone 'UTC') as starts_at,
            (((now() at time zone 'UTC')::date + 1)::timestamp
                at time zone 'UTC') as ends_at
    ),
    profile_metrics as (
        select
            count(*) as users_total,
            count(*) filter (where is_buyer) as buyers_total,
            count(*) filter (where is_seller) as sellers_total
        from public.profiles
    ),
    product_metrics as (
        select
            count(*) as products_total,
            count(*) filter (
                where coalesce(stock, 0) > 0
                  and coalesce(is_active, true)
            ) as products_in_stock,
            count(*) filter (
                where coalesce(stock, 0) = 0
                  and coalesce(is_active, true)
            ) as products_out_of_stock
        from public.products
    ),
    order_metrics as (
        select
            count(*) as orders_total,
            count(*) filter (
                where created_at >= (
                    date_trunc('day', now() at time zone 'UTC')
                    at time zone 'UTC'
                )
            ) as orders_today,
            count(*) filter (
                where lower(coalesce(status, '')) = 'pending'
            ) as orders_pending,
            count(*) filter (
                where lower(coalesce(status, '')) = 'completed'
            ) as orders_completed,
            count(*) filter (
                where lower(coalesce(status, '')) = 'cancelled'
            ) as orders_cancelled
        from public.orders
    ),
    days as (
        select series.day::date as day
        from utc_window period
        cross join lateral generate_series(
            (period.today - 6)::timestamp,
            period.today::timestamp,
            interval '1 day'
        ) as series(day)
    ),
    users_by_day as (
        select
            (profile.created_at at time zone 'UTC')::date as day,
            count(*) as total
        from public.profiles profile
        cross join utc_window period
        where profile.created_at >= period.starts_at
          and profile.created_at < period.ends_at
        group by 1
    ),
    products_by_day as (
        select
            (product.created_at at time zone 'UTC')::date as day,
            count(*) as total
        from public.products product
        cross join utc_window period
        where product.created_at >= period.starts_at
          and product.created_at < period.ends_at
        group by 1
    ),
    orders_by_day as (
        select
            (orders.created_at at time zone 'UTC')::date as day,
            count(*) as total
        from public.orders orders
        cross join utc_window period
        where orders.created_at >= period.starts_at
          and orders.created_at < period.ends_at
        group by 1
    ),
    trend_metrics as (
        select coalesce(
            jsonb_agg(
                jsonb_build_object(
                    'date', to_char(days.day, 'YYYY-MM-DD'),
                    'users', coalesce(users_by_day.total, 0),
                    'products', coalesce(products_by_day.total, 0),
                    'orders', coalesce(orders_by_day.total, 0)
                )
                order by days.day
            ),
            '[]'::jsonb
        ) as trend
        from days
        left join users_by_day using (day)
        left join products_by_day using (day)
        left join orders_by_day using (day)
    )
    select jsonb_build_object(
        'users_total', profile_metrics.users_total,
        'buyers_total', profile_metrics.buyers_total,
        'sellers_total', profile_metrics.sellers_total,
        'products_total', product_metrics.products_total,
        'products_in_stock', product_metrics.products_in_stock,
        'products_out_of_stock', product_metrics.products_out_of_stock,
        'orders_total', order_metrics.orders_total,
        'orders_today', order_metrics.orders_today,
        'orders_pending', order_metrics.orders_pending,
        'orders_completed', order_metrics.orders_completed,
        'orders_cancelled', order_metrics.orders_cancelled,
        'trend', trend_metrics.trend
    )
    from profile_metrics
    cross join product_metrics
    cross join order_metrics
    cross join trend_metrics;
$$;

revoke all on function public.admin_dashboard_summary()
    from public, anon, authenticated;
grant execute on function public.admin_dashboard_summary() to service_role;
