import unittest
from unittest.mock import patch

from app.api.v1.admin import read_ai_monitoring
from app.core.security import UserRole
from app.db.supabase import SupabaseAPIError
from app.services.ai_agent import _record_ai_audit
from app.services.ai_monitoring import get_ai_monitoring_snapshot


_AGENT_ID = "df249d50-a67d-44a7-a48a-8cfe4c3a0eb1"
_TASK_ID = "6a70b118-e953-40e9-aaf7-f641883b49c9"
_ADMIN_ID = "b71a45f7-6307-4af6-9cc8-21b603072019"


class AiMonitoringTests(unittest.TestCase):
    @patch("app.services.ai_agent.supabase_service_request")
    def test_audit_writer_matches_existing_ai_audit_logs_columns(
        self,
        mock_request,
    ):
        _record_ai_audit(
            user_id=_ADMIN_ID,
            role=UserRole.SUPERADMIN,
            tool_name="update_product",
            summary="Product updated",
            requires_approval=True,
            approval_status="PENDING",
        )

        payload = mock_request.call_args.kwargs["payload"]
        self.assertEqual(payload["actor_type"], "superadmin")
        self.assertEqual(payload["entity_type"], "AI_ACTION")
        self.assertEqual(payload["result"], "Product updated")
        self.assertTrue(payload["requires_approval"])
        self.assertEqual(payload["details"]["approval_status"], "PENDING")

    @patch("app.services.ai_agent.supabase_service_request")
    def test_audit_writer_supports_legacy_actor_role_column(self, mock_request):
        mock_request.side_effect = [
            SupabaseAPIError(
                400,
                {
                    "code": "PGRST204",
                    "message": "Could not find actor_type column",
                },
            ),
            None,
        ]

        _record_ai_audit(
            user_id=_ADMIN_ID,
            role=UserRole.SUPERADMIN,
            tool_name="update_product",
            summary="Product updated",
        )

        self.assertEqual(mock_request.call_count, 2)
        legacy_payload = mock_request.call_args_list[1].kwargs["payload"]
        self.assertEqual(legacy_payload["actor_role"], "superadmin")
        self.assertNotIn("actor_type", legacy_payload)

    @patch("app.services.ai_monitoring.supabase_service_count")
    @patch("app.services.ai_monitoring.supabase_service_page")
    def test_snapshot_aggregates_counts_and_recent_records(
        self,
        mock_page,
        mock_count,
    ):
        agents = [{"id": _AGENT_ID, "name": "Task monitor", "status": "ACTIVE"}]

        def page(resource, *, params, offset, limit):
            records = {
                "rest/v1/ai_agents": agents,
                "rest/v1/ai_tasks": [
                    {
                        "id": _TASK_ID,
                        "agent_id": _AGENT_ID,
                        "task_type": "index_products",
                        "status": "FAILED",
                        "error_message": "Worker timeout",
                    }
                ],
                "rest/v1/ai_tool_logs": [
                    {
                        "id": "tool-log",
                        "task_id": _TASK_ID,
                        "tool_name": "search_products",
                        "success": False,
                        "duration_ms": 120,
                    }
                ],
                "rest/v1/ai_audit_logs": [
                    {
                        "id": 4,
                        "actor_type": "SUPERADMIN",
                        "action": "task_failed",
                        "data_read": {"sensitive": "omit"},
                        "details": {"summary": "Task failed"},
                    }
                ],
            }
            return records[resource], len(records[resource])

        def count(resource, *, params):
            return {
                ("rest/v1/ai_agents", None): 1,
                ("rest/v1/ai_agents", "eq.ACTIVE"): 1,
                ("rest/v1/ai_tasks", None): 8,
                ("rest/v1/ai_tasks", "eq.QUEUED"): 2,
                ("rest/v1/ai_tasks", "eq.RUNNING"): 1,
                ("rest/v1/ai_tasks", "eq.WAITING_APPROVAL"): 1,
                ("rest/v1/ai_tasks", "eq.COMPLETED"): 3,
                ("rest/v1/ai_tasks", "in.(FAILED,ESCALATED)"): 1,
                ("rest/v1/ai_approvals", "eq.PENDING"): 1,
            }[(resource, (params or {}).get("status"))]

        mock_page.side_effect = page
        mock_count.side_effect = count

        snapshot = get_ai_monitoring_snapshot()

        self.assertEqual(snapshot["summary"]["tasks_total"], 8)
        self.assertEqual(snapshot["summary"]["tasks_failed"], 1)
        self.assertEqual(snapshot["recent_tasks"][0]["agent"]["name"], "Task monitor")
        self.assertEqual(snapshot["recent_tool_logs"][0]["duration_ms"], 120)
        self.assertNotIn("data_read", snapshot["recent_audit_logs"][0])
        self.assertEqual(mock_page.call_count, 4)
        self.assertEqual(mock_count.call_count, 9)

    @patch("app.api.v1.admin.get_ai_monitoring_snapshot")
    def test_monitoring_endpoint_returns_snapshot_for_verified_admin(
        self,
        mock_snapshot,
    ):
        mock_snapshot.return_value = {"summary": {}, "agents": []}

        response = read_ai_monitoring(current_admin={"user_id": _ADMIN_ID})

        self.assertEqual(response, {"summary": {}, "agents": []})
        mock_snapshot.assert_called_once_with()
