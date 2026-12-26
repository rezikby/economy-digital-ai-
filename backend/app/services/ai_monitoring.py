from concurrent.futures import ThreadPoolExecutor
from typing import Any

from app.db.supabase import supabase_service_count, supabase_service_page

_AGENT_FIELDS = "id,name,agent_type,description,status,created_at,updated_at"
_TASK_FIELDS = (
    "id,agent_id,task_type,status,error_message,requires_approval,"
    "created_at,started_at,finished_at"
)
_TOOL_LOG_FIELDS = "id,task_id,tool_name,success,duration_ms,created_at"
_AUDIT_LOG_FIELDS = {
    "id",
    "task_id",
    "actor_type",
    "actor_role",
    "actor_id",
    "action",
    "entity_type",
    "entity_id",
    "details",
    "result",
    "created_at",
    "requires_approval",
}


def _page(
    resource: str,
    *,
    select: str,
    limit: int,
) -> list[dict[str, Any]]:
    rows, _total = supabase_service_page(
        resource,
        params={"select": select, "order": "created_at.desc"},
        offset=0,
        limit=limit,
    )
    if not isinstance(rows, list) or not all(isinstance(row, dict) for row in rows):
        raise RuntimeError(f"Supabase mengembalikan daftar {resource} yang tidak valid.")
    return rows


def _count(resource: str, *, status_filter: str | None = None) -> int:
    params = {"status": status_filter} if status_filter is not None else None
    return supabase_service_count(resource, params=params)


def get_ai_monitoring_snapshot() -> dict[str, Any]:
    jobs = {
        "agents": ("page", "rest/v1/ai_agents", _AGENT_FIELDS, 100),
        "tasks": ("page", "rest/v1/ai_tasks", _TASK_FIELDS, 20),
        "tool_logs": ("page", "rest/v1/ai_tool_logs", _TOOL_LOG_FIELDS, 20),
        "audit_logs": (
            "page",
            "rest/v1/ai_audit_logs",
            "*",
            20,
        ),
        "agents_total": ("count", "rest/v1/ai_agents", None, None),
        "agents_active": ("count", "rest/v1/ai_agents", "eq.ACTIVE", None),
        "tasks_total": ("count", "rest/v1/ai_tasks", None, None),
        "tasks_queued": ("count", "rest/v1/ai_tasks", "eq.QUEUED", None),
        "tasks_running": ("count", "rest/v1/ai_tasks", "eq.RUNNING", None),
        "tasks_waiting_approval": (
            "count",
            "rest/v1/ai_tasks",
            "eq.WAITING_APPROVAL",
            None,
        ),
        "tasks_completed": ("count", "rest/v1/ai_tasks", "eq.COMPLETED", None),
        "tasks_failed": (
            "count",
            "rest/v1/ai_tasks",
            "in.(FAILED,ESCALATED)",
            None,
        ),
        "approvals_pending": (
            "count",
            "rest/v1/ai_approvals",
            "eq.PENDING",
            None,
        ),
    }

    def run_job(job: tuple[str, str, str | None, int | None]) -> Any:
        kind, resource, option, limit = job
        if kind == "page":
            if option is None or limit is None:
                raise RuntimeError("Konfigurasi halaman monitoring AI tidak valid.")
            return _page(resource, select=option, limit=limit)
        return _count(resource, status_filter=option)

    with ThreadPoolExecutor(max_workers=8) as executor:
        futures = {
            name: executor.submit(run_job, job) for name, job in jobs.items()
        }
        results = {name: future.result() for name, future in futures.items()}

    agents = results["agents"]
    tasks = results["tasks"]
    agents_by_id = {
        str(agent["id"]): agent for agent in agents if agent.get("id") is not None
    }
    recent_tasks = [
        {
            **task,
            "agent": agents_by_id.get(str(task.get("agent_id") or "")),
        }
        for task in tasks
    ]
    audit_logs = [
        {key: value for key, value in row.items() if key in _AUDIT_LOG_FIELDS}
        for row in results["audit_logs"]
    ]

    return {
        "summary": {
            "agents_total": results["agents_total"],
            "agents_active": results["agents_active"],
            "tasks_total": results["tasks_total"],
            "tasks_queued": results["tasks_queued"],
            "tasks_running": results["tasks_running"],
            "tasks_waiting_approval": results["tasks_waiting_approval"],
            "tasks_completed": results["tasks_completed"],
            "tasks_failed": results["tasks_failed"],
            "approvals_pending": results["approvals_pending"],
        },
        "agents": agents,
        "recent_tasks": recent_tasks,
        "recent_tool_logs": results["tool_logs"],
        "recent_audit_logs": audit_logs,
    }
