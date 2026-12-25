grant usage on schema public to service_role;
grant select on table public.profiles to service_role;
grant select, delete on table public.seller_applications to service_role;

create or replace function public.review_seller_application(
    p_application_id uuid,
    p_decision text,
    p_reviewed_by uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    application_user_id uuid;
    application_status text;
    new_status text;
begin
    if p_decision is null or p_decision not in ('approve', 'reject') then
        raise exception 'Invalid seller application decision';
    end if;

    select user_id, status
    into application_user_id, application_status
    from public.seller_applications
    where id = p_application_id
    for update;

    if not found then
        raise exception 'Seller application not found';
    end if;

    if upper(coalesce(application_status, '')) <> 'PENDING' then
        raise exception 'Seller application is not pending';
    end if;

    new_status := case p_decision
        when 'approve' then 'APPROVED'
        else 'REJECTED'
    end;

    if p_decision = 'approve' then
        update public.profiles
        set role = 'penjual',
            is_buyer = false,
            is_seller = true,
            updated_at = now()
        where id = application_user_id
          and is_superadmin = false;

        if not found then
            raise exception 'Seller applicant profile not found or is a superadmin';
        end if;
    end if;

    update public.seller_applications
    set status = new_status,
        reviewed_by = p_reviewed_by,
        reviewed_at = now(),
        updated_at = now()
    where id = p_application_id;

    return jsonb_build_object(
        'application_id', p_application_id,
        'user_id', application_user_id,
        'status', new_status
    );
end;
$$;

revoke all on function public.review_seller_application(uuid, text, uuid)
    from public, anon, authenticated;
grant execute on function public.review_seller_application(uuid, text, uuid)
    to service_role;

notify pgrst, 'reload schema';
