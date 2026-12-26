create or replace function public.admin_handle_complaint(
    p_complaint_id uuid,
    p_actor_id uuid,
    p_action text,
    p_body text default null,
    p_resolution_type text default null,
    p_target_status text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    complaint_row public.complaints%rowtype;
    next_status text;
    message_id uuid;
    action_event text;
begin
    if not exists (
        select 1
        from public.profiles
        where id = p_actor_id
          and is_superadmin = true
    ) then
        raise exception 'Aktor bukan Super Admin'
            using errcode = '42501';
    end if;

    select *
    into complaint_row
    from public.complaints
    where id = p_complaint_id
    for update;

    if not found then
        raise exception 'Komplain tidak ditemukan'
            using errcode = 'P0002';
    end if;

    next_status := complaint_row.status;

    case p_action
        when 'START_REVIEW', 'SET_STATUS' then
            if complaint_row.status in ('RESOLVED', 'REJECTED', 'CLOSED') then
                raise exception 'Status komplain yang sudah selesai tidak dapat diubah'
                    using errcode = 'P0001';
            end if;
            next_status := case
                when p_action = 'START_REVIEW' then 'UNDER_REVIEW'
                else p_target_status
            end;
            if next_status is null
               or next_status not in ('UNDER_REVIEW', 'WAITING_BUYER', 'WAITING_SELLER') then
                raise exception 'Status komplain tujuan tidak valid'
                    using errcode = '22023';
            end if;
            if next_status = complaint_row.status then
                raise exception 'Komplain sudah berada pada status tersebut'
                    using errcode = 'P0001';
            end if;
            update public.complaints
            set status = next_status
            where id = p_complaint_id;
            action_event := 'STATUS_CHANGED';

        when 'PUBLIC_REPLY', 'INTERNAL_NOTE' then
            if complaint_row.status = 'CLOSED' then
                raise exception 'Komplain yang sudah ditutup tidak dapat menerima pesan'
                    using errcode = 'P0001';
            end if;
            if p_body is null or btrim(p_body) = '' then
                raise exception 'Isi pesan wajib diisi'
                    using errcode = '22023';
            end if;
            insert into public.complaint_messages (
                complaint_id,
                sender_id,
                sender_role,
                body,
                is_internal,
                message_type
            )
            values (
                p_complaint_id,
                p_actor_id,
                'superadmin',
                btrim(p_body),
                p_action = 'INTERNAL_NOTE',
                case
                    when p_action = 'INTERNAL_NOTE' then 'INTERNAL_NOTE'
                    else 'MESSAGE'
                end
            )
            returning id into message_id;

            action_event := case
                when p_action = 'INTERNAL_NOTE' then 'INTERNAL_NOTE_ADDED'
                else 'MESSAGE_ADDED'
            end;

        when 'DECIDE' then
            if complaint_row.status in ('RESOLVED', 'REJECTED', 'CLOSED') then
                raise exception 'Komplain ini sudah diputuskan'
                    using errcode = 'P0001';
            end if;
            if p_resolution_type is null
               or p_resolution_type not in ('REFUND', 'RESHIP', 'VOUCHER', 'CANCEL', 'REJECT') then
                raise exception 'Jenis keputusan komplain tidak valid'
                    using errcode = '22023';
            end if;
            if p_body is null or btrim(p_body) = '' then
                raise exception 'Alasan keputusan wajib diisi'
                    using errcode = '22023';
            end if;

            next_status := case
                when p_resolution_type = 'REJECT' then 'REJECTED'
                else 'RESOLVED'
            end;
            update public.complaints
            set status = next_status,
                decision_resolution_type = p_resolution_type,
                decision_note = btrim(p_body),
                decided_by = p_actor_id,
                decided_at = now()
            where id = p_complaint_id;

            insert into public.complaint_messages (
                complaint_id,
                sender_id,
                sender_role,
                body,
                is_internal,
                message_type,
                metadata
            )
            values (
                p_complaint_id,
                p_actor_id,
                'superadmin',
                btrim(p_body),
                false,
                'DECISION',
                jsonb_build_object('resolution_type', p_resolution_type)
            )
            returning id into message_id;
            action_event := 'DECISION_MADE';

        when 'CLOSE' then
            if complaint_row.status not in ('RESOLVED', 'REJECTED') then
                raise exception 'Komplain harus diputuskan sebelum ditutup'
                    using errcode = 'P0001';
            end if;
            next_status := 'CLOSED';
            update public.complaints
            set status = next_status,
                closed_by = p_actor_id,
                closed_at = now()
            where id = p_complaint_id;
            action_event := 'STATUS_CHANGED';

        else
            raise exception 'Aksi komplain tidak valid'
                using errcode = '22023';
    end case;

    insert into public.complaint_events (
        complaint_id,
        actor_id,
        actor_role,
        event_type,
        from_status,
        to_status,
        note,
        metadata
    )
    values (
        p_complaint_id,
        p_actor_id,
        'superadmin',
        action_event,
        complaint_row.status,
        next_status,
        case
            when p_action in ('DECIDE', 'CLOSE') then nullif(btrim(p_body), '')
            else null
        end,
        jsonb_build_object(
            'action', p_action,
            'message_id', message_id,
            'resolution_type', p_resolution_type,
            'target_status', p_target_status
        )
    );

    return jsonb_build_object(
        'complaint_id', p_complaint_id,
        'status', next_status,
        'action', p_action,
        'message_id', message_id
    );
end;
$$;

revoke all on function public.admin_handle_complaint(uuid, uuid, text, text, text, text)
    from public, anon, authenticated;
grant execute on function public.admin_handle_complaint(uuid, uuid, text, text, text, text)
    to service_role;

notify pgrst, 'reload schema';
