from unittest.mock import patch, MagicMock, AsyncMock
import pytest

from app.capabilities.artha_capability import ArthaCapability
from app.ecosystem.adapter_registry import register_all_adapters
from app.companion.capability_registry import capability_registry
from app.capabilities import register_all_capabilities


def test_artha_capability_and_adapter_registered():
    register_all_capabilities()
    cap = capability_registry.get("artha")
    assert cap is not None
    assert cap.name == "artha"

    reg = register_all_adapters()
    adapter = reg.get_adapter("ARTHA")
    assert adapter is not None
    assert adapter.product_name == "ARTHA"


@pytest.mark.asyncio
async def test_artha_capability_returns_live_cfo_data_with_provenance():
    cap = ArthaCapability()
    mock_resp = MagicMock()
    mock_resp.status_code = 200
    mock_resp.content = b'{"ok": true}'
    mock_resp.json.return_value = {
        "data": {
            "ytdRevenue": 0,
            "ytdExpenses": 0,
            "approvedBudget": 1500000,
            "estimatedRunway": "N/A",
            "monthlyBurn": 0,
            "riskSignals": [
                {"severity": "Warning", "message": "Project ARTHA (ARTHA-V2) projected cost exceeds approved budget"}
            ],
            "externalSourceFeedStatus": {"SETUPMC": "BLOCKED", "PRAVAHINFRA": "BLOCKED"},
        },
        "metadata": {
            "source": "ARTHA-LEDGER + ARTHA-FPA",
            "period": "FY 2026-27",
            "freshness": "2026-12-17T14:21:25Z",
            "evidenceRef": "TRACE-ARTHA-001",
        },
    }

    with patch("app.capabilities.artha_capability.httpx.AsyncClient") as mock_client_cls:
        mock_client = AsyncMock()
        mock_client.request.return_value = mock_resp
        mock_client_cls.return_value.__aenter__.return_value = mock_client

        res = await cap.execute(
            intent="artha",
            params={
                "user_id": "usr_cfo_1",
                "message": "What is our current CFO financial health and runway?",
                "page_context": {"host_app": "artha", "company_id": "comp_bhiv_1"},
            },
            trace_id="trace_artha_test",
        )

    assert res.status == "success"
    assert res.capability == "artha"
    assert res.intent == "cfo_cockpit"
    assert "ARTHA — Live CFO Intelligence & FP&A Cockpit" in res.summary
    assert "1500000" in res.summary
    assert "ARTHA-LEDGER + ARTHA-FPA" in res.summary
    assert "FY 2026-27" in res.summary
    assert "TRACE-ARTHA-001" in res.summary
    assert "BLOCKED" in res.summary


@pytest.mark.asyncio
async def test_artha_capability_marks_unauthenticated_as_blocked_without_mock_numbers():
    cap = ArthaCapability()
    mock_resp = MagicMock()
    mock_resp.status_code = 401
    mock_resp.content = b'{"error": "Unauthorized"}'

    with patch("app.capabilities.artha_capability.httpx.AsyncClient") as mock_client_cls:
        mock_client = AsyncMock()
        mock_client.request.return_value = mock_resp
        mock_client_cls.return_value.__aenter__.return_value = mock_client

        res = await cap.execute(
            intent="artha",
            params={"user_id": "usr_cfo_1", "message": "Show budgets"},
            trace_id="trace_artha_401",
        )

    assert res.status == "failed"
    assert res.data["status"] == "BLOCKED"
    assert "BLOCKED" in res.summary
    assert "14,85,250" not in res.summary
