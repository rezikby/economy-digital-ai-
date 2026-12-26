-- Complaints & In-App Notifications Migration
-- Apply in Supabase SQL Editor after schema.sql, seller_dashboard_migration.sql,
-- and admin_account_lifecycle_migration.sql.

begin;

-- ============================================================================
-- 1. COMPLAINTS TABLE (compatible with UUID or BIGINT orders.id)
-- ============================================================================
do $$
declare
    v_order_id_type text;
begin
    select c.udt_name
    into v_order_id_type
    from information_schema.columns c
    where c.table_schema = 'public'
      and c.table_name = 'orders'
      and c.column_name = 'id';

    if v_order_id_type is null then
        raise exception 'Table public.orders(id) must exist before running complaints_migration.sql';
    end if;

    if v_order_id_type not in ('uuid', 'int8', 'int4') then
        v_order_id_type := 'uuid';
    end if;

    execute format(
        $sql$
        create table if not exists public.complaints (
            id uuid primary key default gen_random_uuid(),
            ticket_number text not null unique,
            order_id %1$s not null references public.orders (id) on delete cascade,
            buyer_id uuid not null references public.profiles (id) on delete cascade,
            seller_id uuid not null references public.profiles (id) on delete cascade,
            category varchar(60) not null
                check (category in (
                    'DAMAGED',
                    'NOT_AS_DESCRIBED',
                    'MISSING_ITEM',
                    'WRONG_ITEM',
                    'LATE_DELIVERY',
                    'OTHER'
                )),
            title varchar(180) not null default '',
            description text not null,
            status varchar(30) not null default 'OPEN'
                check (status in (
                    'OPEN',
                    'WAITING_SELLER',
                    'WAITING_BUYER',
                    'UNDER_REVIEW',
                    'RESOLVED',
                    'REJECTED',
                    'CLOSED'
                )),
            estimated_response_at timestamptz not null default (now() + interval '24 hours'),
            sla_due_at timestamptz not null default (now() + interval '48 hours'),
            proposed_resolution_type varchar(30)
                check (
                    proposed_resolution_type is null
                    or proposed_resolution_type in ('REFUND', 'RESHIP', 'VOUCHER', 'CANCEL', 'REJECT')
                ),
            proposed_resolution_note text,
            proposed_by uuid references public.profiles (id) on delete set null,
            proposed_at timestamptz,
            proposal_status varchar(20) not null default 'NONE'
                check (proposal_status in ('NONE', 'PROPOSED', 'ACCEPTED', 'REJECTED')),
            decision_resolution_type varchar(30)
                check (
                    decision_resolution_type is null
                    or decision_resolution_type in ('REFUND', 'RESHIP', 'VOUCHER', 'CANCEL', 'REJECT')
                ),
            decision_note text,
            decided_by uuid references public.profiles (id) on delete set null,
            decided_at timestamptz,
            closed_by uuid references public.profiles (id) on delete set null,
            closed_at timestamptz,
            reopened_count integer not null default 0 check (reopened_count >= 0),
            created_at timestamptz not null default now(),
            updated_at timestamptz not null default now()
        )
        $sql$,
        v_order_id_type
    );
end
$$;

create index if not exists idx_complaints_order_id
    on public.complaints (order_id);
create index if not exists idx_complaints_buyer_created
    on public.complaints (buyer_id, created_at desc);
create index if not exists idx_complaints_seller_created
    on public.complaints (seller_id, created_at desc);
create index if not exists idx_complaints_status_updated
    on public.complaints (status, updated_at desc);
create unique index if not exists idx_complaints_one_active_per_order
    on public.complaints (order_id)
    where status <> 'CLOSED';

-- ============================================================================
-- 2. COMPLAINT MESSAGES (Thread + Superadmin-only internal notes)
-- ============================================================================
create table if not exists public.complaint_messages (
    id uuid primary key default gen_random_uuid(),
    complaint_id uuid not null references public.complaints (id) on delete cascade,
    sender_id uuid not null references public.profiles (id) on delete cascade,
    sender_role varchar(20) not null
        check (sender_role in ('pembeli', 'penjual', 'superadmin', 'system')),
    body text not null,
    is_internal boolean not null default false,
    message_type varchar(30) not null default 'MESSAGE'
        check (message_type in ('MESSAGE', 'PROPOSAL', 'DECISION', 'INTERNAL_NOTE', 'SYSTEM')),
    metadata jsonb not null default '{}'::jsonb,
    created_at timestamptz not null default now()
);

create index if not exists idx_complaint_messages_complaint_created
    on public.complaint_messages (complaint_id, created_at asc);
create index if not exists idx_complaint_messages_sender_id
    on public.complaint_messages (sender_id);
create index if not exists idx_complaint_messages_complaint_internal
    on public.complaint_messages (complaint_id, is_internal, created_at asc);

-- ============================================================================
-- 3. COMPLAINT ATTACHMENTS (Metadata for private Storage bucket)
-- ============================================================================
create table if not exists public.complaint_attachments (
    id uuid primary key default gen_random_uuid(),
    complaint_id uuid not null references public.complaints (id) on delete cascade,
    message_id uuid references public.complaint_messages (id) on delete set null,
    uploader_id uuid not null references public.profiles (id) on delete cascade,
    uploader_role varchar(20) not null
        check (uploader_role in ('pembeli', 'penjual', 'superadmin')),
    storage_bucket text not null default 'complaint-attachments',
    storage_path text not null unique,
    file_name text not null,
    content_type text not null
        check (content_type in ('image/jpeg', 'image/png', 'image/webp', 'application/pdf')),
    file_size_bytes integer not null check (file_size_bytes > 0 and file_size_bytes <= 5242880),
    moderation_status varchar(20) not null default 'APPROVED'
        check (moderation_status in ('PENDING', 'APPROVED', 'FLAGGED', 'REMOVED')),
    moderation_note text,
    created_at timestamptz not null default now()
);

create index if not exists idx_complaint_attachments_complaint_created
    on public.complaint_attachments (complaint_id, created_at asc);
create index if not exists idx_complaint_attachments_message_id
    on public.complaint_attachments (message_id);
create index if not exists idx_complaint_attachments_uploader_id
    on public.complaint_attachments (uploader_id);

-- ============================================================================
-- 4. COMPLAINT EVENTS (Immutable audit & status history trail)
-- ============================================================================
create table if not exists public.complaint_events (
    id uuid primary key default gen_random_uuid(),
    complaint_id uuid not null references public.complaints (id) on delete cascade,
    actor_id uuid references public.profiles (id) on delete set null,
    actor_role varchar(20) not null
        check (actor_role in ('pembeli', 'penjual', 'superadmin', 'system')),
    event_type varchar(50) not null,
    from_status varchar(30),
    to_status varchar(30),
    note text,
    metadata jsonb not null default '{}'::jsonb,
    created_at timestamptz not null default now()
);

create index if not exists idx_complaint_events_complaint_created
    on public.complaint_events (complaint_id, created_at asc);
create index if not exists idx_complaint_events_actor_id
    on public.complaint_events (actor_id);

-- ============================================================================
-- 5. IN-APP NOTIFICATIONS
-- ============================================================================
create table if not exists public.notifications (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null references public.profiles (id) on delete cascade,
    recipient_role varchar(20) not null
        check (recipient_role in ('pembeli', 'penjual', 'superadmin')),
    type varchar(50) not null,
    title text not null,
    body text not null,
    entity_type varchar(40) not null default 'complaint',
    entity_id text not null,
    metadata jsonb not null default '{}'::jsonb,
    is_read boolean not null default false,
    read_at timestamptz,
    created_at timestamptz not null default now()
);

create index if not exists idx_notifications_user_unread_created
    on public.notifications (user_id, is_read, created_at desc);

-- ============================================================================
-- 6. UPDATED_AT TRIGGER & PARTICIPANT ACCESS HELPER
-- ============================================================================
do $$
begin
    if to_regprocedure('public.is_active_user()') is null then
        execute $fn$
        create function public.is_active_user()
        returns boolean
        language sql
        stable
        security definer
        set search_path = ''
        as $body$
            select exists (
                select 1
                from public.profiles
                where id = (select auth.uid())
                  and upper(coalesce(account_status, 'ACTIVE')) = 'ACTIVE'
            );
        $body$;
        $fn$;
        grant execute on function public.is_active_user() to authenticated;
    end if;
end
$$;

create or replace function public.touch_complaint_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
    new.updated_at := now();
    return new;
end;
$$;

drop trigger if exists trg_complaints_updated_at on public.complaints;
create trigger trg_complaints_updated_at
    before update on public.complaints
    for each row execute procedure public.touch_complaint_updated_at();

create or replace function public.can_access_complaint(p_complaint_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select exists (
        select 1
        from public.complaints c
        where c.id = p_complaint_id
          and (
              (select public.is_superadmin())
              or (
                  (select public.is_active_user())
                  and (
                      c.buyer_id = (select auth.uid())
                      or (c.seller_id = (select auth.uid()) and (select public.is_seller()))
                  )
              )
          )
    );
$$;

revoke all on function public.can_access_complaint(uuid) from public, anon;
grant execute on function public.can_access_complaint(uuid) to authenticated;

-- ============================================================================
-- 7. ROW LEVEL SECURITY & GRANTS
-- ============================================================================
alter table public.complaints enable row level security;
alter table public.complaint_messages enable row level security;
alter table public.complaint_attachments enable row level security;
alter table public.complaint_events enable row level security;
alter table public.notifications enable row level security;

grant usage on schema public to authenticated, service_role;
grant select, insert, update on table public.complaints to authenticated;
grant select, insert on table public.complaint_messages to authenticated;
grant select, insert on table public.complaint_attachments to authenticated;
grant select, insert on table public.complaint_events to authenticated;
grant select, update on table public.notifications to authenticated;

grant all on table public.complaints to service_role;
grant all on table public.complaint_messages to service_role;
grant all on table public.complaint_attachments to service_role;
grant all on table public.complaint_events to service_role;
grant all on table public.notifications to service_role;

-- Complaints policies
drop policy if exists "Scoped read complaints" on public.complaints;
create policy "Scoped read complaints"
    on public.complaints for select to authenticated
    using (
        (select public.is_active_user())
        and (
            buyer_id = (select auth.uid())
            or (seller_id = (select auth.uid()) and (select public.is_seller()))
            or (select public.is_superadmin())
        )
    );

drop policy if exists "Buyers insert own order complaints" on public.complaints;
create policy "Buyers insert own order complaints"
    on public.complaints for insert to authenticated
    with check (
        (select public.is_active_user())
        and buyer_id = (select auth.uid())
        and status = 'OPEN'
        and exists (
            select 1
            from public.orders o
            where o.id = complaints.order_id
              and o.buyer_id = (select auth.uid())
              and (
                  o.seller_id = complaints.seller_id
                  or exists (
                      select 1
                      from public.businesses b
                      where b.id = o.business_id
                        and b.owner_id = complaints.seller_id
                  )
              )
        )
    );

drop policy if exists "Scoped update complaints" on public.complaints;
create policy "Scoped update complaints"
    on public.complaints for update to authenticated
    using (
        (select public.is_active_user())
        and (
            (select public.is_superadmin())
            or (
                status <> 'CLOSED'
                and (
                    buyer_id = (select auth.uid())
                    or (seller_id = (select auth.uid()) and (select public.is_seller()))
                )
            )
        )
    )
    with check (
        (select public.is_active_user())
        and (
            (select public.is_superadmin())
            or (
                status <> 'CLOSED'
                and (
                    buyer_id = (select auth.uid())
                    or (seller_id = (select auth.uid()) and (select public.is_seller()))
                )
            )
        )
    );

-- Complaint messages policies (internal notes strictly hidden from non-superadmin)
drop policy if exists "Scoped read complaint messages" on public.complaint_messages;
create policy "Scoped read complaint messages"
    on public.complaint_messages for select to authenticated
    using (
        (select public.is_superadmin())
        or (
            is_internal = false
            and (select public.can_access_complaint(complaint_id))
        )
    );

drop policy if exists "Scoped insert complaint messages" on public.complaint_messages;
create policy "Scoped insert complaint messages"
    on public.complaint_messages for insert to authenticated
    with check (
        (select public.is_active_user())
        and sender_id = (select auth.uid())
        and (
            (select public.is_superadmin())
            or (
                is_internal = false
                and exists (
                    select 1
                    from public.complaints c
                    where c.id = complaint_messages.complaint_id
                      and c.status <> 'CLOSED'
                      and (
                          c.buyer_id = (select auth.uid())
                          or (c.seller_id = (select auth.uid()) and (select public.is_seller()))
                      )
                )
            )
        )
    );

-- Complaint attachments policies
drop policy if exists "Scoped read complaint attachments" on public.complaint_attachments;
create policy "Scoped read complaint attachments"
    on public.complaint_attachments for select to authenticated
    using (
        (select public.is_superadmin())
        or (
            moderation_status <> 'REMOVED'
            and (select public.can_access_complaint(complaint_id))
        )
    );

drop policy if exists "Scoped insert complaint attachments" on public.complaint_attachments;
create policy "Scoped insert complaint attachments"
    on public.complaint_attachments for insert to authenticated
    with check (
        (select public.is_active_user())
        and uploader_id = (select auth.uid())
        and (
            (select public.is_superadmin())
            or exists (
                select 1
                from public.complaints c
                where c.id = complaint_attachments.complaint_id
                  and c.status <> 'CLOSED'
                  and (
                      c.buyer_id = (select auth.uid())
                      or (c.seller_id = (select auth.uid()) and (select public.is_seller()))
                  )
            )
        )
    );

-- Complaint events policies (append-only; internal note events hidden from non-superadmin)
drop policy if exists "Scoped read complaint events" on public.complaint_events;
create policy "Scoped read complaint events"
    on public.complaint_events for select to authenticated
    using (
        (select public.is_superadmin())
        or (
            event_type <> 'INTERNAL_NOTE_ADDED'
            and (select public.can_access_complaint(complaint_id))
        )
    );

drop policy if exists "Scoped insert complaint events" on public.complaint_events;
create policy "Scoped insert complaint events"
    on public.complaint_events for insert to authenticated
    with check (
        (select public.is_active_user())
        and actor_id = (select auth.uid())
        and (select public.can_access_complaint(complaint_id))
    );

-- Notifications policies
drop policy if exists "Users read own notifications" on public.notifications;
create policy "Users read own notifications"
    on public.notifications for select to authenticated
    using (
        (select public.is_active_user())
        and user_id = (select auth.uid())
    );

drop policy if exists "Users mark own notifications read" on public.notifications;
create policy "Users mark own notifications read"
    on public.notifications for update to authenticated
    using (
        (select public.is_active_user())
        and user_id = (select auth.uid())
    )
    with check (
        (select public.is_active_user())
        and user_id = (select auth.uid())
    );

-- ============================================================================
-- 8. PRIVATE STORAGE BUCKET & OBJECT RLS FOR COMPLAINT ATTACHMENTS
-- ============================================================================
insert into storage.buckets (
    id,
    name,
    public,
    file_size_limit,
    allowed_mime_types
)
values (
    'complaint-attachments',
    'complaint-attachments',
    false,
    5242880,
    array['image/jpeg', 'image/png', 'image/webp', 'application/pdf']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Scoped read complaint attachment objects" on storage.objects;
create policy "Scoped read complaint attachment objects"
    on storage.objects for select to authenticated
    using (
        bucket_id = 'complaint-attachments'
        and (select public.is_active_user())
        and (
            (select public.is_superadmin())
            or (
                case
                    when (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                        then (select public.can_access_complaint(((storage.foldername(name))[1])::uuid))
                    else false
                end
            )
        )
    );

drop policy if exists "Scoped insert complaint attachment objects" on storage.objects;
create policy "Scoped insert complaint attachment objects"
    on storage.objects for insert to authenticated
    with check (
        bucket_id = 'complaint-attachments'
        and (select public.is_active_user())
        and (
            (select public.is_superadmin())
            or (
                (storage.foldername(name))[2] = ((select auth.uid())::text)
                and case
                    when (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                        then (select public.can_access_complaint(((storage.foldername(name))[1])::uuid))
                    else false
                end
            )
        )
    );

drop policy if exists "Superadmin manage complaint attachment objects" on storage.objects;
create policy "Superadmin manage complaint attachment objects"
    on storage.objects for delete to authenticated
    using (
        bucket_id = 'complaint-attachments'
        and (select public.is_superadmin())
    );

notify pgrst, 'reload schema';

commit;
