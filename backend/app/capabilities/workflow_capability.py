"""
workflow_capability.py — Mitra Niyantran Workflow Capability

Handles:
1. Niyantran Workflow step-by-step guidance & troubleshooting (backed by niyantran_workflow_guide.md)
2. Strict user-isolated personal activity queries by date / range (yesterday, last month, 15 Dec, etc.)
   via GET {WORKFLOW_API_BASE}/api/workflow/my-activity
3. User-scoped workflow issue / blocker reporting via POST {WORKFLOW_API_BASE}/api/workflow/my-issues
"""
from __future__ import annotations

import calendar
import logging
import os
import re
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import httpx

from app.capabilities.base_capability import BaseCapability, CapabilityResult
from app.services.auth_service import auth_service

logger = logging.getLogger(__name__)

IST = timezone(timedelta(hours=5, minutes=30))
GUIDE_PATH = Path(__file__).with_name("niyantran_workflow_guide.md")

_MONTH_MAP = {
    "jan": 1, "january": 1,
    "feb": 2, "february": 2,
    "mar": 3, "march": 3,
    "apr": 4, "april": 4,
    "may": 5,
    "jun": 6, "june": 6,
    "jul": 7, "july": 7,
    "aug": 8, "august": 8,
    "sep": 9, "sept": 9, "september": 9,
    "oct": 10, "october": 10,
    "nov": 11, "november": 11,
    "dec": 12, "december": 12,
}


def _load_workflow_guide() -> str:
    try:
        if GUIDE_PATH.exists():
            return GUIDE_PATH.read_text(encoding="utf-8").strip()
    except Exception as exc:
        logger.warning("Failed to read niyantran_workflow_guide.md: %s", exc)
    return (
        "Niyantran Workflow Daily Steps:\n"
        "1. Log in with your company Email ID and Password.\n"
        "2. Select WFH/WFO and enable location access.\n"
        "3. Log into the Niyantran Desktop Agent (Windows).\n"
        "4. Click Start Day and set your Daily AIM.\n"
        "5. Keep Workflow open in the background.\n"
        "6. Update Progress (Note, Blockers, Key Achievements) before End Day — otherwise Workflow will not open the next day."
    )


def _parse_date_range(message: str, now_ist: Optional[datetime] = None) -> Tuple[str, str, str]:
    """
    Parse natural-language date / date range from user message in IST.
    Returns (start_date_iso, end_date_iso, human_label).
    """
    now = now_ist or datetime.now(IST)
    today = now.date()
    lower = (message or "").lower()

    # 1. Explicit ISO date: YYYY-MM-DD
    iso_matches = re.findall(r"\b(\d{4}-\d{2}-\d{2})\b", lower)
    if len(iso_matches) >= 2:
        return iso_matches[0], iso_matches[1], f"{iso_matches[0]} to {iso_matches[1]}"
    if len(iso_matches) == 1:
        return iso_matches[0], iso_matches[0], iso_matches[0]

    # 2. DD/MM/YYYY or DD-MM-YYYY
    dmy = re.search(r"\b(\d{1,2})[/-](\d{1,2})[/-](\d{4})\b", lower)
    if dmy:
        d, m, y = int(dmy.group(1)), int(dmy.group(2)), int(dmy.group(3))
        try:
            dt = datetime(y, m, d).date()
            return dt.isoformat(), dt.isoformat(), dt.isoformat()
        except ValueError:
            pass

    # 3. Relative ranges
    if re.search(r"\blast\s+month\b|\bprevious\s+month\b", lower):
        first_this_month = today.replace(day=1)
        last_prev_month = first_this_month - timedelta(days=1)
        first_prev_month = last_prev_month.replace(day=1)
        return (
            first_prev_month.isoformat(),
            last_prev_month.isoformat(),
            f"last month ({first_prev_month.strftime('%B %Y')})",
        )

    if re.search(r"\bthis\s+month\b", lower):
        first_this_month = today.replace(day=1)
        return (
            first_this_month.isoformat(),
            today.isoformat(),
            f"this month ({today.strftime('%B %Y')})",
        )

    if re.search(r"\blast\s+week\b|\bpast\s+week\b", lower):
        start = today - timedelta(days=7)
        return start.isoformat(), today.isoformat(), f"last 7 days ({start.isoformat()} to {today.isoformat()})"

    if re.search(r"\byesterday'?s?\b|\byesterdays\b", lower):
        yday = today - timedelta(days=1)
        return yday.isoformat(), yday.isoformat(), f"yesterday ({yday.isoformat()})"

    # 4. Day + Month ("15 Dec", "15th December 2026") or Month + Day ("Dec 15")
    m1 = re.search(
        r"\b(\d{1,2})(?:st|nd|rd|th)?\s+(?:of\s+)?(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)(?:\s+(\d{4}))?\b",
        lower,
    )
    m2 = re.search(
        r"\b(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\s+(\d{1,2})(?:st|nd|rd|th)?(?:\s*,?\s*(\d{4}))?\b",
        lower,
    )
    if m1 or m2:
        if m1:
            day = int(m1.group(1))
            month = _MONTH_MAP[m1.group(2)]
            year = int(m1.group(3)) if m1.group(3) else today.year
        else:
            month = _MONTH_MAP[m2.group(1)]
            day = int(m2.group(2))
            year = int(m2.group(3)) if m2.group(3) else today.year
        # If no year specified and date is in the future, assume previous year for historical lookup
        max_day = calendar.monthrange(year, month)[1]
        day = min(day, max_day)
        dt = datetime(year, month, day).date()
        if not (m1 and m1.group(3)) and not (m2 and m2.group(3)) and dt > today:
            dt = dt.replace(year=year - 1)
        return dt.isoformat(), dt.isoformat(), dt.strftime("%d %b %Y")

    # 5. Default: today
    return today.isoformat(), today.isoformat(), f"today ({today.isoformat()})"


def _is_guide_question(message: str) -> bool:
    lower = (message or "").lower().strip()
    guide_triggers = (
        "how to ", "how do i", "how can i", "why is workflow", "why workflow",
        "not opening", "won't open", "wont open", "cannot open", "can't open",
        "step by step", "step-by-step", "guide", "tutorial", "rules", "rule",
        "where do i", "what is parikshak", "what is knowledge admin",
        "how to use niyantran", "how to use workflow", "desktop agent",
        "whatsapp task", "register whatsapp", "start day", "end day",
        "set aim", "set my aim", "background", "wfh", "wfo", "location access",
    )
    data_triggers = (
        "my data", "yesterday", "yesterdays", "last month", "this month", "last week",
        "my attendance", "my report", "my daily report", "my activity", "my progress",
        "my aim", "show data", "get data", "fetch data", "what did i do", "my work",
    )
    has_guide = any(t in lower for t in guide_triggers)
    has_data = any(t in lower for t in data_triggers)
    if has_guide and not has_data:
        return True
    if "not opening" in lower or "won't open" in lower or "wont open" in lower:
        return True
    return False


def _answer_guide_question(message: str) -> str:
    lower = (message or "").lower()
    full_guide = _load_workflow_guide()

    if any(k in lower for k in ("not opening", "won't open", "wont open", "blocked", "locked", "can't open", "cannot open")):
        return (
            "If **Niyantran Workflow is not opening today**, the most common reason is **Step 11 (Mandatory Progress Update Rule)**:\n\n"
            "- If you did **not** update the **Progress** section (**Note**, **Blockers**, and **Key Achievements**) before ending your previous working day, Workflow automatically blocks opening the next day.\n"
            "- **What to check:**\n"
            "  1. Make sure your previous day's **Progress** section was saved.\n"
            "  2. Check that your **device location is turned ON** and the browser has **location permission** enabled (Steps 2 & 4).\n"
            "  3. Make sure the **Niyantran Desktop Agent (Windows)** is running and logged in with your company email (Step 3).\n\n"
            "If you already updated Progress and it still won't open, tell me the date or say **\"report workflow issue: <details>\"** and I can help log it."
        )

    if any(k in lower for k in ("whatsapp",)):
        return (
            "**How to Register a WhatsApp Task (Step 8):**\n"
            "1. Open **My Tasks** in Niyantran Workflow.\n"
            "2. Select the **WhatsApp** option.\n"
            "3. Enter the **Task Title**, **Task ID**, and full **Task Details** so it is tracked properly."
        )

    if any(k in lower for k in ("parikshak", "knowledge admin")):
        return (
            "**How to Use Knowledge Admin / Parikshak (Step 7):**\n"
            "- Go to **Knowledge Admin (Parikshak)** and write down the full details of what you are going to do for your task.\n"
            "- When you submit your task, Parikshak verifies your submission against those details to confirm all requirements were completed."
        )

    if any(k in lower for k in ("start day", "wfh", "wfo", "location", "desktop agent")):
        return (
            "**How to Start Your Day in Niyantran Workflow (Steps 1–5):**\n"
            "1. **Login** with your company Email ID and Password.\n"
            "2. **Set Location & Grant Access:** Choose **WFH** or **WFO** and allow browser/device location access.\n"
            "3. **Desktop Agent:** Download the **Niyantran Desktop Agent (Windows)** from the top of the Workflow page and log in.\n"
            "4. **Click Start Day** and confirm **WFH** or **WFO** with location ON.\n"
            "5. **Set Daily AIM:** Go to **Set AIM** and write clearly what you are working on today.\n"
            "6. **Keep the Workflow tab open** in the background so activity tracking does not stop."
        )

    if any(k in lower for k in ("end day", "progress", "daily report", "blocker", "achievement")):
        return (
            "**How to Update Progress & End Your Day (Steps 9–11):**\n"
            "1. Before clicking End Day, go to the **Progress** section.\n"
            "2. Fill in your **Note**, **Blockers**, and **Key Achievements** based on your Daily AIM.\n"
            "3. Click **End Day** to view your **Daily Report**.\n"
            "⚠️ **Important Rule:** If you skip updating **Progress**, **Workflow will not open the next day**."
        )

    return full_guide


def _format_activity_report(payload: Dict[str, Any], label: str, user_email: str) -> str:
    if payload.get("no_data"):
        return (
            f"No Niyantran Workflow records were found for your account (**{user_email}**) for **{label}**.\n"
            "You can ask for another date (for example: *\"Show my workflow data for 15 Dec\"* or *\"last month data\"*)."
        )

    lines: List[str] = [f"📊 **Your Niyantran Workflow Report — {label}** (`{user_email}`)\n"]

    attendance = payload.get("attendance") or []
    if attendance:
        lines.append("**🕒 Attendance & Location:**")
        for a in attendance[:7]:
            dt = a.get("date") or a.get("startDayTime") or ""
            loc = a.get("workLocationType") or a.get("locationType") or "N/A"
            hrs = a.get("hoursWorked")
            hrs_str = f"{hrs}h" if hrs is not None else "N/A"
            status = a.get("status") or ("Completed" if a.get("endDayTime") else "Active")
            lines.append(f"- {dt}: {status} | Mode: **{loc}** | Hours: {hrs_str}")

    aims = payload.get("aims") or []
    if aims:
        lines.append("\n**🎯 Daily AIM:**")
        for aim in aims[:5]:
            text = aim.get("aims") or aim.get("title") or "AIM recorded"
            st = aim.get("completionStatus") or "recorded"
            lines.append(f"- {text} (*{st}*)")

    tasks = payload.get("tasks") or []
    wa_tasks = payload.get("whatsapp_tasks") or []
    if tasks or wa_tasks:
        lines.append(f"\n**✅ Tasks ({len(tasks)} total, {len(wa_tasks)} WhatsApp):**")
        for t in tasks[:6]:
            lines.append(f"- {t.get('title', 'Task')} [{t.get('status', 'open')}] ({t.get('progress', 0)}%)")

    progress_updates = payload.get("progress_updates") or []
    if progress_updates:
        lines.append(f"\n**📝 Progress Updates ({len(progress_updates)}):**")
        for p in progress_updates[:5]:
            note = p.get("notes") or p.get("achievements") or "Progress logged"
            blockers = p.get("blockers")
            extra = f" | Blockers: {blockers}" if blockers else ""
            lines.append(f"- {note}{extra}")

    summary = payload.get("daily_report_summary") or {}
    if summary.get("blocked_next_day") or summary.get("missed_progress_days"):
        missed = summary.get("missed_progress_days") or []
        lines.append(
            f"\n⚠️ **Progress Alert:** Missing mandatory progress update detected ({len(missed)} day(s)). "
            "Updating Progress is required so Workflow opens cleanly the next day."
        )

    lines.append("\n💬 You can ask follow-up questions about this data, or say **\"report workflow issue: <details>\"** if you need help.")
    return "\n".join(lines)


class WorkflowCapability(BaseCapability):
    @property
    def name(self) -> str:
        return "workflow"

    @property
    def description(self) -> str:
        return "Niyantran Workflow daily step-by-step guide, user-isolated activity reports by date, and issue logging."

    @property
    def supported_intents(self) -> List[str]:
        return [
            "workflow",
            "workflow_guide",
            "workflow_activity",
            "workflow_issue",
            "niyantran",
        ]

    async def _resolve_verified_email(self, user_id: str) -> Optional[str]:
        if not user_id or user_id.startswith("usr_guest_") or user_id == "guest_user":
            return None
        try:
            user = await auth_service.get_public_user_by_id(user_id)
            if user and user.get("email"):
                email = str(user["email"]).strip()
                if email and not email.endswith("@guest.local") and email != "guest@local":
                    return email
        except Exception as exc:
            logger.warning("WorkflowCapability user lookup failed: %s", exc)
        return None

    async def execute(
        self,
        intent: str,
        params: Dict[str, Any],
        trace_id: Optional[str] = None,
    ) -> CapabilityResult:
        message = (params.get("message") or "").strip()
        user_id = params.get("user_id", "")
        lower = message.lower()

        # 1. Guide / troubleshooting questions (always works even if Workflow API is offline)
        if _is_guide_question(message):
            answer = _answer_guide_question(message)
            return CapabilityResult(
                capability=self.name,
                intent="workflow_guide",
                status="success",
                summary=answer,
                data={"mode": "guide", "result": answer},
                trace_id=trace_id,
            )

        # 2. Personal data or issue logging requires a logged-in non-guest user
        user_email = await self._resolve_verified_email(user_id)
        if not user_email:
            msg = (
                "Please log in with your company email ID first so I can safely fetch **only your** Niyantran Workflow data.\n"
                "If you have a general question about how Niyantran Workflow works, feel free to ask!"
            )
            return CapabilityResult(
                capability=self.name,
                intent="workflow_activity",
                status="success",
                summary=msg,
                data={"mode": "auth_required", "result": msg},
                trace_id=trace_id,
            )

        workflow_api_base = (
            os.getenv("WORKFLOW_API_BASE")
            or os.getenv("NIYANTRAN_API_BASE")
            or ""
        ).strip().rstrip("/")
        service_key = (os.getenv("MITRA_SERVICE_KEY") or os.getenv("WORKFLOW_SERVICE_KEY") or "").strip()

        if not workflow_api_base:
            start_date, end_date, label = _parse_date_range(message)
            msg = (
                f"I understood you want your Niyantran Workflow data for **{label}** (`{start_date}` to `{end_date}`) "
                f"for **{user_email}**, but `WORKFLOW_API_BASE` is not configured on the MITRA backend yet.\n\n"
                "Once `WORKFLOW_API_BASE` and `MITRA_SERVICE_KEY` are added to MITRA's environment variables, "
                "I will fetch your live attendance, AIM, tasks, Parikshak reviews, and progress directly."
            )
            return CapabilityResult(
                capability=self.name,
                intent="workflow_activity",
                status="success",
                summary=msg,
                data={
                    "mode": "not_configured",
                    "user_email": user_email,
                    "start_date": start_date,
                    "end_date": end_date,
                    "result": msg,
                },
                trace_id=trace_id,
            )

        headers = {
            "Content-Type": "application/json",
            "X-User-Email": user_email,
            "X-User-ID": user_id,
        }
        if service_key:
            headers["X-Mitra-Service-Key"] = service_key

        start_date, end_date, label = _parse_date_range(message)

        # 3. Issue reporting
        if any(k in lower for k in ("report workflow issue", "report issue", "log issue", "raise issue", "report blocker")):
            issue_text = re.sub(
                r"^(?:please\s+)?(?:report\s+workflow\s+issue|report\s+issue|log\s+issue|raise\s+issue|report\s+blocker)\s*:?\s*",
                "",
                message,
                flags=re.IGNORECASE,
            ).strip() or message
            try:
                async with httpx.AsyncClient(timeout=8.0) as client:
                    res = await client.post(
                        f"{workflow_api_base}/api/workflow/my-issues",
                        headers=headers,
                        json={"date": start_date, "category": "general", "message": issue_text},
                    )
                if res.status_code in (200, 201):
                    summary = f"Your workflow issue for **{start_date}** has been logged under **{user_email}**."
                    return CapabilityResult(
                        capability=self.name,
                        intent="workflow_issue",
                        status="success",
                        summary=summary,
                        data={"mode": "issue_logged", "date": start_date, "result": summary},
                        trace_id=trace_id,
                    )
                return CapabilityResult.error_result(
                    self.name, "workflow_issue", f"Workflow API returned HTTP {res.status_code}", trace_id
                )
            except Exception as exc:
                logger.warning("Workflow issue logging failed: %s", exc)
                return CapabilityResult.error_result(self.name, "workflow_issue", str(exc), trace_id)

        # 4. Fetch user-isolated activity from Workflow backend
        try:
            async with httpx.AsyncClient(timeout=8.0) as client:
                res = await client.get(
                    f"{workflow_api_base}/api/workflow/my-activity",
                    headers=headers,
                    params={"start_date": start_date, "end_date": end_date},
                )
            if res.status_code != 200:
                msg = f"Could not reach your Niyantran Workflow data right now (HTTP {res.status_code}). Please try again shortly."
                return CapabilityResult(
                    capability=self.name,
                    intent="workflow_activity",
                    status="error",
                    summary=msg,
                    error=f"Workflow API HTTP {res.status_code}",
                    data={"mode": "api_error", "result": msg},
                    trace_id=trace_id,
                )

            payload = res.json()
            report = _format_activity_report(payload, label, user_email)
            return CapabilityResult(
                capability=self.name,
                intent="workflow_activity",
                status="success",
                summary=report,
                data={
                    "mode": "activity_report",
                    "user_email": user_email,
                    "start_date": start_date,
                    "end_date": end_date,
                    "activity": payload,
                    "result": report,
                },
                trace_id=trace_id,
            )
        except Exception as exc:
            logger.warning("WorkflowCapability fetch failed: %s", exc)
            msg = f"Niyantran Workflow service is currently unavailable ({exc}). Please try again in a moment."
            return CapabilityResult(
                capability=self.name,
                intent="workflow_activity",
                status="error",
                summary=msg,
                error=str(exc),
                data={"mode": "unavailable", "result": msg},
                trace_id=trace_id,
            )
