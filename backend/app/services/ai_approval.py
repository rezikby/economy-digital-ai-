from typing import Any, Literal

from app.db.supabase import supabase_service_page, supabase_service_request

AiApprovalStatus = Literal["ALL", "PENDING", "APPROVED", "REJECTED", "EXPIRED"]

_TASK_FIELDS = (
    "id,agent_id,policy_id,requested_by,business_id,task_type,status,input,"
    "result,error_message,requires_approval,created_at,started_at,finished_at"
)


def _rows(resource: str, *, params: dict[str, str]) -> list[dict[str, Any]]:
    response = supabase_service_request("GET", resource, params=params)
    if not isinstance(response, list) or not all(
        isinstance(row, dict) for row in response
    ):
        raise RuntimeError(f"Supabase mengembalikan data {resource} yang tidak valid.")
    return response


def list_ai_approvals(
    *,
    status: AiApprovalStatus,
    current_admin_id: str,
    offset: int,
    limit: int,
) -> dict[str, Any]:
    params = {"select": "*", "order": "created_at.desc,id.desc"}
    if status != "ALL":
        params["status"] = f"eq.{status}"

    approvals, total = supabase_service_page(
        "rest/v1/ai_approvals",
        params=params,
        offset=offset,
        limit=limit,
    )
    if not isinstance(approvals, list) or not all(
        isinstance(approval, dict) for approval in approvals
    ):
        raise RuntimeError("Supabase mengembalikan daftar persetujuan AI yang tidak valid.")

    task_ids = list(
        dict.fromkeys(
            str(approval["task_id"])
            for approval in approvals
            if isinstance(approval.get("task_id"), str)
        )
    )
    tasks = (
        _rows(
            "rest/v1/ai_tasks",
            params={"select": _TASK_FIELDS, "id": f"in.({','.join(task_ids)})"},
        )
        if task_ids
        else []
    )
    tasks_by_id = {str(task["id"]): task for task in tasks if task.get("id")}

    agent_ids = list(
        dict.fromkeys(
            str(task["agent_id"])
            for task in tasks
            if isinstance(task.get("agent_id"), str)
        )
    )
    agents = (
        _rows(
            "rest/v1/ai_agents",
            params={"select": "id,name,agent_type,description", "id": f"in.({','.join(agent_ids)})"},
        )
        if agent_ids
        else []
    )
    agents_by_id = {str(agent["id"]): agent for agent in agents if agent.get("id")}

    requester_ids = list(
        dict.fromkeys(
            str(task["requested_by"])
            for task in tasks
            if isinstance(task.get("requested_by"), str)
        )
    )
    requesters = (
        _rows(
            "rest/v1/profiles",
            params={
                "select": "id,full_name,email",
                "id": f"in.({','.join(requester_ids)})",
            },
        )
        if requester_ids
        else []
    )
    requesters_by_id = {
        str(requester["id"]): requester
        for requester in requesters
        if requester.get("id")
    }

    items = []
    for approval in approvals:
        task = tasks_by_id.get(str(approval.get("task_id") or ""))
        if task is None:
            raise RuntimeError("Data task untuk persetujuan AI tidak ditemukan.")
        task_with_context = {
            **task,
            "agent": agents_by_id.get(str(task.get("agent_id") or "")),
            "requester": requesters_by_id.get(
                str(task.get("requested_by") or "")
            ),
        }
        items.append(
            {
                **approval,
                "can_decide": (
                    approval.get("approver_id") is None
                    or approval.get("approver_id") == current_admin_id
                ),
                "task": task_with_context,
            }
        )

    return {
        "items": items,
        "total": total,
        "limit": limit,
        "offset": offset,
    }


def decide_ai_approval(
    *,
    approval_id: str,
    decision: Literal["approve", "reject"],
    decided_by: str,
    decision_note: str | None,
) -> dict[str, Any]:
    result = supabase_service_request(
        "POST",
        "rest/v1/rpc/decide_ai_approval",
        payload={
            "p_approval_id": approval_id,
            "p_decision": decision,
            "p_decided_by": decided_by,
            "p_decision_note": decision_note,
        },
    )
    if not isinstance(result, dict):
        raise RuntimeError("Supabase mengembalikan hasil keputusan AI yang tidak valid.")
    return result
