import unittest
from unittest.mock import patch
from uuid import UUID

from app.api.v1.admin import (
    AdminAiApprovalDecision,
    decide_admin_ai_approval,
    read_ai_approvals,
)
from app.services.ai_approval import decide_ai_approval, list_ai_approvals


_ADMIN_ID = "b71a45f7-6307-4af6-9cc8-21b603072019"
_APPROVAL_ID = "018f6f0a-e96c-7c81-b9aa-046e8d416bcb"
_TASK_ID = "6a70b118-e953-40e9-aaf7-f641883b49c9"
_AGENT_ID = "df249d50-a67d-44a7-a48a-8cfe4c3a0eb1"
_REQUESTER_ID = "97af2609-0f47-4e8e-9f22-ec42bc43a030"


class AiApprovalTests(unittest.TestCase):
    @patch("app.services.ai_approval.supabase_service_request")
    @patch("app.services.ai_approval.supabase_service_page")
    def test_list_joins_approval_to_task_agent_and_requester(
        self,
        mock_page,
        mock_request,
    ):
        mock_page.return_value = (
            [
                {
                    "id": _APPROVAL_ID,
                    "task_id": _TASK_ID,
                    "approver_id": None,
                    "action": "create_order",
                    "risk_level": "MEDIUM",
                    "payload": {"order_id": "order-id"},
                    "status": "PENDING",
                    "created_at": "2026-12-26T00:00:00+00:00",
                }
            ],
            1,
        )
        mock_request.side_effect = [
            [
                {
                    "id": _TASK_ID,
                    "agent_id": _AGENT_ID,
                    "requested_by": _REQUESTER_ID,
                    "task_type": "order_create",
                    "status": "WAITING_APPROVAL",
                    "input": {"product": "Rice"},
                }
            ],
            [{"id": _AGENT_ID, "name": "Order assistant"}],
            [
                {
                    "id": _REQUESTER_ID,
                    "full_name": "Buyer Example",
                    "email": "buyer@example.com",
                }
            ],
        ]

        result = list_ai_approvals(
            status="PENDING",
            current_admin_id=_ADMIN_ID,
            limit=20,
            offset=0,
        )

        self.assertEqual(result["total"], 1)
        item = result["items"][0]
        self.assertTrue(item["can_decide"])
        self.assertEqual(item["task"]["agent"]["name"], "Order assistant")
        self.assertEqual(item["task"]["requester"]["full_name"], "Buyer Example")
        self.assertEqual(
            mock_page.call_args.kwargs["params"]["status"],
            "eq.PENDING",
        )

    @patch("app.services.ai_approval.supabase_service_request")
    def test_assigned_approval_is_only_decidable_by_assigned_admin(
        self,
        mock_request,
    ):
        mock_request.return_value = {
            "approval_status": "APPROVED",
            "task_status": "QUEUED",
        }

        result = decide_ai_approval(
            approval_id=_APPROVAL_ID,
            decision="approve",
            decided_by=_ADMIN_ID,
            decision_note="Checked by admin",
        )

        self.assertEqual(result["task_status"], "QUEUED")
        self.assertEqual(
            mock_request.call_args.args,
            ("POST", "rest/v1/rpc/decide_ai_approval"),
        )
        self.assertEqual(
            mock_request.call_args.kwargs["payload"],
            {
                "p_approval_id": _APPROVAL_ID,
                "p_decision": "approve",
                "p_decided_by": _ADMIN_ID,
                "p_decision_note": "Checked by admin",
            },
        )

    @patch("app.api.v1.admin.decide_ai_approval")
    def test_decision_endpoint_uses_verified_admin_and_normalized_note(
        self,
        mock_decide,
    ):
        mock_decide.return_value = {
            "approval_status": "REJECTED",
            "task_status": "REJECTED",
        }

        response = decide_admin_ai_approval(
            UUID(_APPROVAL_ID),
            AdminAiApprovalDecision(
                decision="reject",
                decision_note="  Tidak sesuai kebijakan  ",
            ),
            {"user_id": _ADMIN_ID},
        )

        self.assertEqual(response["task_status"], "REJECTED")
        mock_decide.assert_called_once_with(
            approval_id=_APPROVAL_ID,
            decision="reject",
            decided_by=_ADMIN_ID,
            decision_note="Tidak sesuai kebijakan",
        )

    @patch("app.api.v1.admin.list_ai_approvals")
    def test_list_endpoint_defaults_to_pending(self, mock_list):
        mock_list.return_value = {"items": [], "total": 0, "limit": 20, "offset": 0}

        result = read_ai_approvals(
            approval_status="PENDING",
            limit=20,
            offset=0,
            current_admin={"user_id": _ADMIN_ID},
        )

        self.assertEqual(result["items"], [])
        mock_list.assert_called_once_with(
            status="PENDING",
            current_admin_id=_ADMIN_ID,
            limit=20,
            offset=0,
        )
