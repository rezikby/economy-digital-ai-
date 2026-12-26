import unittest
from unittest.mock import patch
from uuid import UUID

from app.api.v1.admin import (
    AdminComplaintDecision,
    AdminComplaintMessage,
    AdminComplaintStatusUpdate,
    add_admin_complaint_message,
    decide_admin_complaint,
    update_admin_complaint_status,
)
from app.services.admin_complaints import (
    _fetch_all_rows,
    get_admin_complaint_attachment_url,
    get_admin_complaint,
    handle_admin_complaint,
    list_admin_complaints,
)


_ADMIN_ID = UUID("b71a45f7-6307-4af6-9cc8-21b603072019")
_COMPLAINT_ID = UUID("018f6f0a-e96c-7c81-b9aa-046e8d416bcb")
_BUYER_ID = "97af2609-0f47-4e8e-9f22-ec42bc43a030"
_SELLER_ID = "df249d50-a67d-44a7-a48a-8cfe4c3a0eb1"
_ORDER_ID = "6a70b118-e953-40e9-aaf7-f641883b49c9"


class AdminComplaintServiceTests(unittest.TestCase):
    @patch("app.services.admin_complaints._fetch_orders")
    @patch("app.services.admin_complaints._fetch_profiles")
    @patch("app.services.admin_complaints.supabase_service_page")
    def test_list_filters_and_enriches_complaints(
        self,
        mock_page,
        mock_profiles,
        mock_orders,
    ):
        mock_page.return_value = (
            [
                {
                    "id": str(_COMPLAINT_ID),
                    "buyer_id": _BUYER_ID,
                    "seller_id": _SELLER_ID,
                    "order_id": _ORDER_ID,
                    "status": "OPEN",
                }
            ],
            1,
        )
        mock_profiles.return_value = {
            _BUYER_ID: {"id": _BUYER_ID, "full_name": "Buyer"},
            _SELLER_ID: {"id": _SELLER_ID, "full_name": "Seller"},
        }
        mock_orders.return_value = {_ORDER_ID: {"id": _ORDER_ID, "status": "pending"}}

        result = list_admin_complaints(
            status="OPEN",
            search="  ticket-42  ",
            limit=20,
            offset=0,
        )

        self.assertEqual(result["total"], 1)
        self.assertEqual(result["items"][0]["buyer"]["full_name"], "Buyer")
        self.assertEqual(result["items"][0]["seller"]["full_name"], "Seller")
        self.assertEqual(result["items"][0]["order"]["status"], "pending")
        params = mock_page.call_args.kwargs["params"]
        self.assertEqual(params["status"], "eq.OPEN")
        self.assertIn("ticket-42", params["or"])

    @patch("app.services.admin_complaints.supabase_service_page")
    def test_list_rejects_search_without_searchable_characters(self, mock_page):
        with self.assertRaisesRegex(ValueError, "pencarian komplain tidak valid"):
            list_admin_complaints(
                status="ALL",
                search="!!!",
                limit=20,
                offset=0,
            )
        mock_page.assert_not_called()

    @patch("app.services.admin_complaints._fetch_profiles")
    @patch("app.services.admin_complaints._fetch_orders")
    @patch("app.services.admin_complaints._fetch_all_rows")
    @patch("app.services.admin_complaints._fetch_rows")
    def test_detail_includes_messages_events_and_attachments(
        self,
        mock_rows,
        mock_all_rows,
        mock_orders,
        mock_profiles,
    ):
        mock_rows.return_value = [
            {
                "id": str(_COMPLAINT_ID),
                "buyer_id": _BUYER_ID,
                "seller_id": _SELLER_ID,
                "order_id": _ORDER_ID,
            }
        ]
        mock_all_rows.side_effect = [
            [{"id": "message-1", "sender_id": _BUYER_ID, "body": "Need help"}],
            [{"id": "event-1", "actor_id": _ADMIN_ID.hex}],
            [{"id": "attachment-1", "uploader_id": _BUYER_ID}],
        ]
        mock_profiles.side_effect = [
            {_BUYER_ID: {"id": _BUYER_ID}, _SELLER_ID: {"id": _SELLER_ID}},
            {_BUYER_ID: {"id": _BUYER_ID, "full_name": "Buyer"}},
        ]
        mock_orders.return_value = {}

        result = get_admin_complaint(complaint_id=str(_COMPLAINT_ID))

        self.assertEqual(result["messages"][0]["sender"]["full_name"], "Buyer")
        self.assertEqual(result["attachments"][0]["uploader"]["full_name"], "Buyer")
        self.assertEqual(len(result["events"]), 1)

    @patch("app.services.admin_complaints.supabase_service_page")
    def test_related_rows_are_fetched_across_pages(self, mock_page):
        mock_page.side_effect = [
            ([{"id": "one"}], 2),
            ([{"id": "two"}], 2),
        ]

        result = _fetch_all_rows("complaint_messages", params={"select": "*"})

        self.assertEqual([row["id"] for row in result], ["one", "two"])
        self.assertEqual(mock_page.call_args_list[1].kwargs["offset"], 1)

    @patch("app.services.admin_complaints.supabase_service_request")
    def test_action_uses_atomic_rpc_and_verified_actor(self, mock_request):
        mock_request.return_value = {
            "complaint_id": str(_COMPLAINT_ID),
            "status": "RESOLVED",
        }

        result = handle_admin_complaint(
            complaint_id=_COMPLAINT_ID,
            actor_id=_ADMIN_ID,
            action="DECIDE",
            body="Refund dicatat untuk tindak lanjut manual.",
            resolution_type="REFUND",
        )

        self.assertEqual(result["status"], "RESOLVED")
        self.assertEqual(
            mock_request.call_args.args,
            ("POST", "rest/v1/rpc/admin_handle_complaint"),
        )
        self.assertEqual(
            mock_request.call_args.kwargs["payload"]["p_actor_id"],
            str(_ADMIN_ID),
        )
        self.assertIsNone(
            mock_request.call_args.kwargs["payload"]["p_target_status"]
        )

    @patch("app.services.admin_complaints.settings.supabase_url", "https://db.example")
    @patch("app.services.admin_complaints.supabase_service_request")
    @patch("app.services.admin_complaints._fetch_rows")
    def test_attachment_uses_short_lived_signed_url(
        self,
        mock_rows,
        mock_request,
    ):
        mock_rows.return_value = [
            {"storage_bucket": "complaint-files", "storage_path": "case/file name.jpg"}
        ]
        mock_request.return_value = {
            "signedURL": "/object/sign/complaint-files/case/file?token=short"
        }

        result = get_admin_complaint_attachment_url(
            complaint_id=_COMPLAINT_ID,
            attachment_id=UUID("df249d50-a67d-44a7-a48a-8cfe4c3a0eb1"),
        )

        self.assertEqual(
            result,
            "https://db.example/storage/v1/object/sign/complaint-files/case/file?token=short",
        )
        self.assertEqual(mock_request.call_args.args[0], "POST")
        self.assertEqual(mock_request.call_args.kwargs["payload"], {"expiresIn": 300})


class AdminComplaintEndpointTests(unittest.TestCase):
    @patch("app.api.v1.admin.handle_admin_complaint")
    def test_public_reply_uses_verified_admin_and_normalized_body(self, mock_action):
        mock_action.return_value = {"status": "UNDER_REVIEW"}

        result = add_admin_complaint_message(
            _COMPLAINT_ID,
            AdminComplaintMessage(body="  Kami sedang memeriksa  "),
            {"user_id": str(_ADMIN_ID)},
        )

        self.assertEqual(result["status"], "UNDER_REVIEW")
        mock_action.assert_called_once_with(
            complaint_id=_COMPLAINT_ID,
            actor_id=_ADMIN_ID,
            action="PUBLIC_REPLY",
            body="Kami sedang memeriksa",
            resolution_type=None,
            target_status=None,
        )

    @patch("app.api.v1.admin.handle_admin_complaint")
    def test_decision_is_recorded_without_order_side_effects(self, mock_action):
        mock_action.return_value = {"status": "RESOLVED"}

        result = decide_admin_complaint(
            _COMPLAINT_ID,
            AdminComplaintDecision(
                resolution_type="CANCEL",
                note="Pesanan dinyatakan batal; tindak lanjut dilakukan manual.",
            ),
            {"user_id": str(_ADMIN_ID)},
        )

        self.assertEqual(result["status"], "RESOLVED")
        mock_action.assert_called_once_with(
            complaint_id=_COMPLAINT_ID,
            actor_id=_ADMIN_ID,
            action="DECIDE",
            body="Pesanan dinyatakan batal; tindak lanjut dilakukan manual.",
            resolution_type="CANCEL",
            target_status=None,
        )

    def test_message_rejects_empty_body(self):
        with self.assertRaises(ValueError):
            AdminComplaintMessage(body="   ")

    @patch("app.api.v1.admin.handle_admin_complaint")
    def test_status_change_uses_verified_admin_and_status_note(self, mock_action):
        mock_action.return_value = {"status": "WAITING_BUYER"}

        result = update_admin_complaint_status(
            _COMPLAINT_ID,
            AdminComplaintStatusUpdate(
                status="WAITING_BUYER",
                note="Menunggu foto tambahan dari pembeli.",
            ),
            {"user_id": str(_ADMIN_ID)},
        )

        self.assertEqual(result["status"], "WAITING_BUYER")
        mock_action.assert_called_once_with(
            complaint_id=_COMPLAINT_ID,
            actor_id=_ADMIN_ID,
            action="SET_STATUS",
            body="Menunggu foto tambahan dari pembeli.",
            resolution_type=None,
            target_status="WAITING_BUYER",
        )

