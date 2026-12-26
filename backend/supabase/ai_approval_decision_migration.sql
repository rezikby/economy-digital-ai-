create or replace function public.decide_ai_approval(
    p_approval_id uuid,
    p_decision text,
    p_decided_by uuid,
    p_decision_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    approval_row public.ai_approvals%rowtype;
    task_row public.ai_tasks%rowtype;
    approval_status text;
    task_status text;
begin
    if p_decision is null or p_decision not in ('approve', 'reject') then
        raise exception 'Keputusan harus approve atau reject'
            using errcode = '22023';
    end if;

    select *
    into approval_row
    from public.ai_approvals
    where id = p_approval_id
    for update;

    if not found then
        raise exception 'Persetujuan AI tidak ditemukan'
            using errcode = 'P0002';
    end if;

    if approval_row.status <> 'PENDING' then
        raise exception 'Persetujuan AI ini sudah diproses'
            using errcode = 'P0001';
    end if;

    if approval_row.approver_id is not null
       and approval_row.approver_id <> p_decided_by then
        raise exception 'Persetujuan ini ditugaskan kepada admin lain'
            using errcode = '42501';
    end if;

    select *
    into task_row
    from public.ai_tasks
    where id = approval_row.task_id
    for update;

    if not found then
        raise exception 'Task AI terkait tidak ditemukan'
            using errcode = 'P0002';
    end if;

    if task_row.status <> 'WAITING_APPROVAL' then
        raise exception 'Status task tidak lagi menunggu persetujuan'
            using errcode = 'P0001';
    end if;

    approval_status := case p_decision
        when 'approve' then 'APPROVED'
        else 'REJECTED'
    end;
    task_status := case p_decision
        when 'approve' then 'QUEUED'
        else 'REJECTED'
    end;

    update public.ai_approvals
    set status = approval_status,
        decision_note = nullif(btrim(p_decision_note), ''),
        decided_by = p_decided_by,
        decided_at = now()
    where id = p_approval_id;

    update public.ai_tasks
    set status = task_status,
        finished_at = case
            when p_decision = 'reject' then now()
            else null
        end
    where id = approval_row.task_id;

    return jsonb_build_object(
        'approval_id', p_approval_id,
        'task_id', approval_row.task_id,
        'approval_status', approval_status,
        'task_status', task_status,
        'decided_by', p_decided_by
    );
end;
$$;

revoke all on function public.decide_ai_approval(uuid, text, uuid, text)
    from public, anon, authenticated;
grant execute on function public.decide_ai_approval(uuid, text, uuid, text)
    to service_role;

notify pgrst, 'reload schema';
