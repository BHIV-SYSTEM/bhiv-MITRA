"""
Unit tests for Niyantran Workflow integration in MITRA:
  (a) No calendar hijack on workflow/date queries (both IntentFlow and frontend parseCalendarEvent)
  (b) Natural-language IST date parsing (yesterday, last month, specific dates, typos, ranges)
  (c) Strict X-User-Email isolation & cross-user request refusal
  (d) Clean no_data: true handling, next_day_login_blocked alert, and issue logging
"""
from __future__ import annotations

import asyncio
import os
import subprocess
from datetime import datetime
from unittest.mock import AsyncMock, MagicMock, patch

from app.capabilities.workflow_capability import (
    IST,
    WorkflowCapability,
    _detect_cross_user_request,
    _parse_date_range,
)
from app.core.intentflow import intent_flow


# ── (a) No calendar hijack ──────────────────────────────────────────────────

def test_intentflow_routes_workflow_queries_not_calendar():
    for query in [
        "Why is Workflow not opening today?",
        "yesterdays data",
        "show my last month's data",
        "How do I register a WhatsApp task?",
        "What is Parikshak?",
        "report workflow issue: Start Day blocked",
    ]:
        assert intent_flow.classify_intent(query) == "workflow", f"Expected workflow for: {query}"


def test_frontend_parse_calendar_event_no_hijack():
    """Verify src/services/controlPlane.js parseCalendarEvent does not hijack workflow/date queries."""
    repo_root = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
    js_test = r"""
    const fs = require('fs');
    const path = require('path');
    const code = fs.readFileSync(path.join(process.argv[1], 'src', 'services', 'controlPlane.js'), 'utf8');
    // Extract parseCalendarEvent method body cleanly by loading it inside a stub class
    const start = code.indexOf('parseCalendarEvent(rawText) {');
    const end = code.indexOf('async simulateResponse(', start);
    if (start === -1 || end === -1) throw new Error('Could not locate parseCalendarEvent');
    const snippet = 'class Stub { ' + code.slice(start, end) + ' } module.exports = new Stub();';
    const mod = { exports: {} };
    new Function('module', 'exports', snippet)(mod, mod.exports);
    const cp = mod.exports;

    const blockedQueries = [
      'Why is Workflow not opening today?',
      '2 Nov 2026 data',
      '15 Dec report',
      'yesterdays data',
      'show my last months data',
      'How do I start my day?',
    ];
    for (const q of blockedQueries) {
      const res = cp.parseCalendarEvent(q);
      if (res.isCreate || res.isCalendarIntent) {
        throw new Error(`Calendar hijack detected for "${q}": ${JSON.stringify(res)}`);
      }
    }
    const allowed = cp.parseCalendarEvent('Schedule a meeting tomorrow at 3pm');
    if (!allowed.isCreate) {
      throw new Error(`Expected explicit calendar schedule to remain isCreate=true: ${JSON.stringify(allowed)}`);
    }
    console.log('FRONTEND_PARSE_CALENDAR_OK');
    """
    proc = subprocess.run(
        ["node", "-e", js_test, repo_root],
        capture_output=True,
        text=True,
        check=False,
    )
    assert proc.returncode == 0, f"Node check failed: {proc.stderr}\n{proc.stdout}"
    assert "FRONTEND_PARSE_CALENDAR_OK" in proc.stdout


# ── (b) Natural-language IST date parsing ───────────────────────────────────

def test_parse_date_range_ist_cases():
    fixed_now = datetime(2026, 12, 25, 11, 0, tzinfo=IST)

    s, e, _ = _parse_date_range("yesterdays data", fixed_now)
    assert (s, e) == ("2026-12-24", "2026-12-24")

    s, e, _ = _parse_date_range("show my last months data", fixed_now)
    assert (s, e) == ("2026-11-01", "2026-11-30")

    s, e, _ = _parse_date_range("this month report", fixed_now)
    assert (s, e) == ("2026-12-01", "2026-12-25")

    s, e, _ = _parse_date_range("2 Nov 2026 data", fixed_now)
    assert (s, e) == ("2026-11-02", "2026-11-02")

    s, e, _ = _parse_date_range("2 nib=ver 2026 data", fixed_now)
    assert (s, e) == ("2026-11-02", "2026-11-02")

    s, e, _ = _parse_date_range("15 December", fixed_now)
    assert (s, e) == ("2026-12-15", "2026-12-15")

    s, e, _ = _parse_date_range("2026-12-15", fixed_now)
    assert (s, e) == ("2026-12-15", "2026-12-15")

    s, e, _ = _parse_date_range("1 Dec to 10 Dec", fixed_now)
    assert (s, e) == ("2026-12-01", "2026-12-10")


# ── (c) Strict X-User-Email isolation & cross-user refusal ──────────────────

def test_detect_cross_user_requests():
    assert _detect_cross_user_request("Show Rahul's last month data", "ashwini@blackholeinfiverse.com") is True
    assert _detect_cross_user_request("Show data for priya@blackholeinfiverse.com", "ashwini@blackholeinfiverse.com") is True
    assert _detect_cross_user_request("Show everyone's attendance", "ashwini@blackholeinfiverse.com") is True
    assert _detect_cross_user_request("Show my yesterday's data", "ashwini@blackholeinfiverse.com") is False
    assert _detect_cross_user_request("Why is Workflow not opening today?", "ashwini@blackholeinfiverse.com") is False


def test_cross_user_request_refused_without_calling_api():
    cap = WorkflowCapability()
    with patch.dict(os.environ, {"WORKFLOW_API_BASE_URL": "https://niyantran.blackholeinfiverse.com", "MITRA_SERVICE_KEY": "test_secret"}):
        with patch.object(cap, "_fetch_activity", new_callable=AsyncMock) as mock_fetch:
            res = asyncio.run(cap.execute(
                "workflow",
                {
                    "message": "Show Rahul's last month data",
                    "user_id": "user_1",
                    "page_context": {"host_app": "workflow", "_authenticated_email": "ashwini@blackholeinfiverse.com"},
                },
                trace_id="t1",
            ))
            mock_fetch.assert_not_called()
            assert res.status == "success"
            assert res.data["mode"] == "cross_user_refused"
            assert "only access your own" in res.summary.lower()


def test_authenticated_user_header_sent_strictly():
    cap = WorkflowCapability()
    mock_resp = MagicMock()
    mock_resp.status_code = 200
    mock_resp.json.return_value = {
        "no_data": False,
        "user": {"email": "ashwini@blackholeinfiverse.com", "name": "Ashwini"},
        "attendance": [{"date": "2026-12-24", "workMode": "WFO", "hoursWorked": 8.5, "status": "Completed"}],
        "aims": [{"aim": "Integrate MITRA with Workflow", "completionStatus": "completed"}],
        "tasks": [{"task_id": "T-101", "title": "MITRA API", "status": "done", "progress": 100, "isWhatsAppTask": False}],
        "whatsapp_tasks": [],
        "knowledge_admin": {"parikshak_reviews": []},
        "progress_updates": [{"note": "Finished API", "keyAchievements": "Tests green", "blockers": ""}],
        "issues": [],
        "daily_report_summary": {
            "days_present": 1,
            "wfo_days": 1,
            "wfh_days": 0,
            "total_hours_worked": 8.5,
            "next_day_login_blocked": False,
        },
    }

    with patch.dict(os.environ, {"WORKFLOW_API_BASE_URL": "https://niyantran.blackholeinfiverse.com", "MITRA_SERVICE_KEY": "svc_key_123"}):
        with patch("httpx.AsyncClient.get", new_callable=AsyncMock, return_value=mock_resp) as mock_get:
            res = asyncio.run(cap.execute(
                "workflow",
                {
                    "message": "2026-12-24 data",
                    "user_id": "user_1",
                    "page_context": {"host_app": "workflow", "_authenticated_email": "ashwini@blackholeinfiverse.com"},
                },
                trace_id="t2",
            ))
            assert res.status == "success"
            call_kwargs = mock_get.call_args.kwargs
            assert call_kwargs["headers"]["X-User-Email"] == "ashwini@blackholeinfiverse.com"
            assert call_kwargs["headers"]["X-Mitra-Service-Key"] == "svc_key_123"
            assert call_kwargs["params"] == {"start_date": "2026-12-24", "end_date": "2026-12-24"}
            assert "8.5h" in res.summary
            assert "WFO" in res.summary


# ── (d) Clean no_data & next_day_login_blocked handling ─────────────────────

def test_no_data_response_is_clean_and_grounded():
    cap = WorkflowCapability()
    with patch.dict(os.environ, {"WORKFLOW_API_BASE_URL": "https://niyantran.blackholeinfiverse.com", "MITRA_SERVICE_KEY": "svc_key_123"}):
        with patch.object(cap, "_fetch_activity", new_callable=AsyncMock, return_value=(200, {"no_data": True}, None)):
            res = asyncio.run(cap.execute(
                "workflow",
                {
                    "message": "2 Nov 2026 data",
                    "user_id": "user_1",
                    "page_context": {"host_app": "workflow", "_authenticated_email": "ashwini@blackholeinfiverse.com"},
                },
                trace_id="t3",
            ))
            assert res.status == "success"
            assert res.data["no_data"] is True
            assert "no niyantran workflow records" in res.summary.lower()
            assert "2026-11-02" in res.summary


def test_blocked_start_day_highlights_previous_date_and_10_char_rule():
    cap = WorkflowCapability()
    blocked_payload = {
        "no_data": False,
        "daily_report_summary": {
            "next_day_login_blocked": True,
            "next_day_login_block_details": {"previous_date_label": "23 Dec 2026"},
        },
    }
    with patch.dict(os.environ, {"WORKFLOW_API_BASE_URL": "https://niyantran.blackholeinfiverse.com", "MITRA_SERVICE_KEY": "svc_key_123"}):
        with patch.object(cap, "_fetch_activity", new_callable=AsyncMock, return_value=(200, blocked_payload, None)):
            res = asyncio.run(cap.execute(
                "workflow",
                {
                    "message": "Why is Workflow not opening today?",
                    "user_id": "user_1",
                    "page_context": {"host_app": "workflow", "_authenticated_email": "ashwini@blackholeinfiverse.com"},
                },
                trace_id="t4",
            ))
            assert res.status == "success"
            assert "23 Dec 2026" in res.summary
            assert "10+ character reason" in res.summary
