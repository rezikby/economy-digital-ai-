import logging
from typing import Any

from app.db.supabase import SupabaseAPIError, supabase_request

logger = logging.getLogger(__name__)


def record_seller_audit(
    *,
    access_token: str,
    seller_id: str,
    action: str,
    entity_type: str,
    entity_id: str | int,
    metadata: dict[str, Any] | None = None,
) -> None:
    """Append an audit log entry scoped to the seller's own store."""
    try:
        supabase_request(
            "POST",
            "rest/v1/seller_audit_logs",
            access_token=access_token,
            payload={
                "seller_id": seller_id,
                "actor_id": seller_id,
                "action": action,
                "entity_type": entity_type,
                "entity_id": str(entity_id),
                "metadata": metadata or {},
            },
        )
    except SupabaseAPIError as exc:
        if exc.code in {"42P01", "PGRST205"}:
            logger.warning(
                "seller_audit_logs table unavailable; skipping audit for %s:%s",
                entity_type,
                entity_id,
            )
            return
        raise
