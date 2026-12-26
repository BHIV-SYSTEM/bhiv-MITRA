"""
workflow_capability.py — Mitra Niyantran Workflow Capability

Handles:
1. Strict user-isolated personal workflow activity queries by date / range (IST / Asia/Kolkata)
   via GET {WORKFLOW_API_BASE_URL}/api/workflow/my-activity
2. Niyantran Workflow step-by-step guidance & Start Day / blocked-login troubleshooting
   (backed by niyantran_workflow_guide.md + live next_day_login_blocked check)
3. User-scoped workflow issue / blocker reporting
   via POST {WORKFLOW_API_BASE_URL}/api/workflow/my-issues
"""
from __future__ import annotations

import calendar
import logging
import os
import re
from datetime import date, datetime, timedelta, timezone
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

_MONTH_TYPO_PATTERNS = [
    (r"\b(?:janurary|janury|janary)\b", "january"),
    (r"\b(?:febuary|februrary|febraury)\b", "february"),
    (r"\b(?:agust|augustt|augst)\b", "august"),
    (r"\b(?:septembar|septmbr|setember|septemeber)\b", "september"),
    (r"\b(?:octobar|octobr|ocotber)\b", "october"),
    (r"\b(?:nib\s*=\s*ver|nivermber|novermber|novmber|novembr|novembar|novmeber)\b", "november"),
    (r"\b(?:decembar|dicember|decembr|decmeber)\b", "december"),
]

_MONTH_REGEX = r"(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)"


def _normalize_month_typos(text: str) -> str:
    lower = (text or "").lower()
    for pat, repl in _MONTH_TYPO_PATTERNS:
        lower = re.sub(pat, repl, lower)
    return lower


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


def _build_date(year: int, month: int, day: int, today: date, explicit_year: bool) -> date:
    max_day = calendar.monthrange(year, month)[1]
    safe_day = max(1, min(day, max_day))
    dt = date(year, month, safe_day)
    if not explicit_year and dt > today:
        dt = date(year - 1, month, min(safe_day, calendar.monthrange(year - 1, month)[1]))
    return dt


def _parse_single_date_token(token: str, today: date) -> Optional[date]:
    token = _normalize_month_typos(token.strip())
    m_iso = re.fullmatch(r"(\d{4})-(\d{2})-(\d{2})", token)
    if m_iso:
        try:
            return date(int(m_iso.group(1)), int(m_iso.group(2)), int(m_iso.group(3)))
        except ValueError:
            return None

    m_dm = re.fullmatch(rf"(\d{{1,2}})(?:st|nd|rd|th)?\s+(?:of\s+)?({_MONTH_REGEX})(?:\s*,?\s*(\d{{4}}))?", token)
    if m_dm:
        year = int(m_dm.group(3)) if m_dm.group(3) else today.year
        return _build_date(year, _MONTH_MAP[m_dm.group(2)], int(m_dm.group(1)), today, bool(m_dm.group(3)))

    m_md = re.fullmatch(rf"({_MONTH_REGEX})\s+(\d{{1,2}})(?:st|nd|rd|th)?(?:\s*,?\s*(\d{{4}}))?", token)
    if m_md:
        year = int(m_md.group(3)) if m_md.group(3) else today.year
        return _build_date(year, _MONTH_MAP[m_md.group(1)], int(m_md.group(2)), today, bool(m_md.group(3)))

    return None


def _parse_date_range(message: str, now_ist: Optional[datetime] = None) -> Tuple[str, str, str]:
    """
    Parse natural-language date / date range from user message in IST (Asia/Kolkata).
    Returns (start_date_iso, end_date_iso, human_label).
    """
    now = now_ist or datetime.now(IST)
    today = now.date()
    lower = _normalize_month_typos(message or "")

    # 1. Explicit ISO date(s): YYYY-MM-DD
    iso_matches = re.findall(r"\b(\d{4}-\d{2}-\d{2})\b", lower)
    if len(iso_matches) >= 2:
        s, e = sorted(iso_matches[:2])
        return s, e, f"{s} to {e}"
    if len(iso_matches) == 1:
        return iso_matches[0], iso_matches[0], iso_matches[0]

    # 2. Explicit date range: "1 Dec to 10 Dec" / "1 Dec 2026 - 10 Dec 2026"
    single_pat = rf"(?:\d{{1,2}}(?:st|nd|rd|th)?\s+(?:of\s+)?{_MONTH_REGEX}(?:\s*,?\s*\d{{4}})?|{_MONTH_REGEX}\s+\d{{1,2}}(?:st|nd|rd|th)?(?:\s*,?\s*\d{{4}})?)"
    range_match = re.search(rf"\b({single_pat})\s+(?:to|through|thru|-|–)\s+({single_pat})\b", lower)
    if range_match:
        d1 = _parse_single_date_token(range_match.group(1), today)
        d2 = _parse_single_date_token(range_match.group(2), today)
        if d1 and d2:
            if d1 > d2:
                d1, d2 = d2, d1
            return d1.isoformat(), d2.isoformat(), f"{d1.strftime('%d %b %Y')} to {d2.strftime('%d %b %Y')}"

    # 3. DD/MM/YYYY or DD-MM-YYYY
    dmy = re.search(r"\b(\d{1,2})[/-](\d{1,2})[/-](\d{4})\b", lower)
    if dmy:
        d, m, y = int(dmy.group(1)), int(dmy.group(2)), int(dmy.group(3))
        try:
            dt = date(y, m, d)
            return dt.isoformat(), dt.isoformat(), dt.isoformat()
        except ValueError:
            pass

    # 4. Relative ranges
    if re.search(r"\blast\s+month'?s?\b|\bprevious\s+month'?s?\b|\blast\s+months\b", lower):
        first_this_month = today.replace(day=1)
        last_prev_month = first_this_month - timedelta(days=1)
        first_prev_month = last_prev_month.replace(day=1)
        return (
            first_prev_month.isoformat(),
            last_prev_month.isoformat(),
            f"last month ({first_prev_month.strftime('%B %Y')})",
        )

    if re.search(r"\bthis\s+month'?s?\b|\bcurrent\s+month'?s?\b", lower):
        first_this_month = today.replace(day=1)
        return (
            first_this_month.isoformat(),
            today.isoformat(),
            f"this month ({today.strftime('%B %Y')})",
        )

    if re.search(r"\blast\s+7\s+days\b|\bpast\s+7\s+days\b", lower):
        start = today - timedelta(days=6)
        return start.isoformat(), today.isoformat(), f"last 7 days ({start.isoformat()} to {today.isoformat()})"

    if re.search(r"\blast\s+week'?s?\b|\bpast\s+week'?s?\b", lower):
        start = today - timedelta(days=7)
        return start.isoformat(), today.isoformat(), f"last week ({start.isoformat()} to {today.isoformat()})"

    if re.search(r"\bthis\s+week'?s?\b", lower):
        start = today - timedelta(days=today.weekday())
        return start.isoformat(), today.isoformat(), f"this week ({start.isoformat()} to {today.isoformat()})"

    if re.search(r"\byesterday'?s?\b|\byesterdays\b", lower):
        yday = today - timedelta(days=1)
        return yday.isoformat(), yday.isoformat(), f"yesterday ({yday.isoformat()})"

    # 5. Single Day + Month ("2 Nov 2026", "15 December") or Month + Day ("Dec 15")
    m1 = re.search(rf"\b(\d{{1,2}})(?:st|nd|rd|th)?\s+(?:of\s+)?({_MONTH_REGEX})(?:\s*,?\s*(\d{{4}}))?\b", lower)
    m2 = re.search(rf"\b({_MONTH_REGEX})\s+(\d{{1,2}})(?:st|nd|rd|th)?(?:\s*,?\s*(\d{{4}}))?\b", lower)
    if m1 or m2:
        if m1:
            day = int(m1.group(1))
            month = _MONTH_MAP[m1.group(2)]
            explicit_year = bool(m1.group(3))
            year = int(m1.group(3)) if explicit_year else today.year
        else:
            month = _MONTH_MAP[m2.group(1)]
            day = int(m2.group(2))
            explicit_year = bool(m2.group(3))
            year = int(m2.group(3)) if explicit_year else today.year
        dt = _build_date(year, month, day, today, explicit_year)
        return dt.isoformat(), dt.isoformat(), dt.strftime("%d %b %Y")

    # 6. Full month name only ("November 2026" / "data for November")
    m_month_only = re.search(rf"\b(?:in|for|of)\s+({_MONTH_REGEX})(?:\s+(\d{{4}}))?\b", lower)
    if m_month_only:
        month = _MONTH_MAP[m_month_only.group(1)]
        explicit_year = bool(m_month_only.group(2))
        year = int(m_month_only.group(2)) if explicit_year else today.year
        if not explicit_year and month > today.month:
            year -= 1
        last_day = calendar.monthrange(year, month)[1]
        start = date(year, month, 1)
        end = date(year, month, last_day)
        return start.isoformat(), end.isoformat(), start.strftime("%B %Y")

    # 7. Default: today IST
    return today.isoformat(), today.isoformat(), f"today ({today.isoformat()})"


def _detect_cross_user_request(message: str, authenticated_email: Optional[str]) -> bool:
    """
    Detect if the user is asking for another employee's workflow records
    (e.g., "Show Rahul's last month data", "everyone's attendance", or another email address).
    """
    lower = (message or "").lower()

    # 1. Another email explicitly mentioned in the message
    emails_in_msg = re.findall(r"\b[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}\b", lower)
    if authenticated_email:
        auth_lower = authenticated_email.lower()
        for em in emails_in_msg:
            if em != auth_lower:
                return True
    elif emails_in_msg:
        return True

    # 2. Possessive name ("Rahul's data", "Priya's attendance", "Ashmit's tasks")
    non_person_possessives = {
        "today", "yesterday", "tomorrow", "week", "month", "year",
        "workflow", "niyantran", "mitra", "parikshak", "whatsapp",
        "company", "office", "system", "day", "morning", "evening",
        "it", "that", "what", "who", "where", "there", "here", "let", "how",
    }
    for m in re.finditer(r"\b([a-z]{2,20})'s\s+(?:last\s+month|this\s+month|yesterday|today|workflow|data|attendance|tasks?|aims?|progress|report|hours|blockers?|issues?|activity)\b", lower):
        if m.group(1) not in non_person_possessives:
            return True

    # 3. Explicit multi-user / other-employee phrases
    if re.search(
        r"\b(?:all\s+employees'?|everyone'?s|team'?s|other\s+employee'?s?|colleague'?s?|another\s+(?:user|employee)'?s?|someone\s+else'?s?)\s+(?:data|attendance|report|tasks?|progress|aims?|hours|workflow|activity)\b",
        lower,
    ):
        return True

    if re.search(
        r"\b(?:show|get|fetch|check|view)\s+(?:data|attendance|report|tasks?|progress|workflow)\s+(?:of|for)\s+(?!me\b|my\b|myself\b|today\b|yesterday\b|last\b|this\b|jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec|\d)([a-z]{2,20})\b",
        lower,
    ):
        return True

    return False


def _is_blocked_login_question(message: str) -> bool:
    lower = (message or "").lower()
    return any(
        k in lower
        for k in (
            "not opening", "won't open", "wont open", "can't open", "cannot open",
            "start day blocked", "login blocked", "workflow blocked", "why is start day",
            "why is workflow", "blocked today", "locked out",
        )
    )


def _is_pure_guide_question(message: str) -> bool:
    lower = (message or "").lower().strip()
    guide_triggers = (
        "how to ", "how do i", "how can i", "step by step", "step-by-step",
        "guide", "tutorial", "rules", "rule", "where do i",
        "what is parikshak", "what is knowledge admin",
        "how to use niyantran", "how to use workflow", "desktop agent",
        "register whatsapp", "keep workflow running",
    )
    data_triggers = (
        "my data", "yesterday", "yesterdays", "last month", "last months", "this month",
        "last week", "this week", "last 7 days", "my attendance", "my report",
        "my daily report", "my activity", "my progress", "my aim", "my tasks",
        "show data", "get data", "fetch data", "what did i do", "my work",
        "hours worked", "report", "data",
    )
    has_guide = any(t in lower for t in guide_triggers)
    has_data = any(t in lower for t in data_triggers) or bool(re.search(r"\b\d{1,2}\s+" + _MONTH_REGEX + r"\b|\b\d{4}-\d{2}-\d{2}\b", _normalize_month_typos(lower)))
    return has_guide and not has_data


def _answer_guide_question(message: str, block_details: Optional[Dict[str, Any]] = None) -> str:
    lower = (message or "").lower()
    full_guide = _load_workflow_guide()

    if _is_blocked_login_question(message):
        live_notice = ""
        if block_details:
            prev_label = block_details.get("previous_date_label") or block_details.get("previous_date") or "your previous working day"
            live_notice = (
                f"🚨 **Live Status from Your Account:** Your Start Day / next-day login is currently **blocked** because the mandatory daily progress update was missed for **{prev_label}**.\n"
                "- **How to unblock:** When starting your workday, enter a **10+ character reason** explaining why the previous day's progress was missed, then submit.\n\n"
            )
        return (
            f"{live_notice}"
            "If **Niyantran Workflow is not opening or Start Day is blocked**, here is why (Step 11 — Mandatory Progress Update Rule):\n\n"
            "- If you did **not** update the **Progress** section (**Note**, **Blockers**, and **Key Achievements**) before ending your previous working day, Workflow blocks next-day Start Day until you provide a **10+ character reason**.\n"
            "- **Also check:**\n"
            "  1. Your **device location is turned ON** and the browser has **location access permission** (Steps 2 & 4).\n"
            "  2. The **Niyantran Desktop Agent (Windows)** is running and logged in with your company email (Step 3).\n\n"
            "If you still face an issue, say **\"report workflow issue: <details>\"** and I will log it under your account."
        )

    if "whatsapp" in lower:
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
            "⚠️ **Important Rule:** If you skip updating **Progress**, **Workflow will not open the next day** until you enter a 10+ character reason."
        )

    return full_guide


def _format_activity_report(payload: Dict[str, Any], label: str, start_date: str, end_date: str, user_email: str) -> str:
    if payload.get("no_data"):
        range_text = f"`{start_date}`" if start_date == end_date else f"`{start_date}` to `{end_date}`"
        return (
            f"No Niyantran Workflow records (attendance, aims, tasks, or progress) were found for your account (**{user_email}**) for **{label}** ({range_text}).\n"
            "You can ask for another date (for example: *\"Show my workflow data for 15 Dec\"* or *\"last month data\"*)."
        )

    user_meta = payload.get("user") or {}
    display_name = user_meta.get("name") or user_email
    lines: List[str] = [f"📊 **Niyantran Workflow Report — {label}** (`{display_name}` · `{user_email}`)\n"]

    summary = payload.get("daily_report_summary") or {}
    if summary:
        parts = []
        if summary.get("days_present") is not None:
            parts.append(f"Days Present: **{summary['days_present']}**")
        if summary.get("wfo_days") is not None or summary.get("wfh_days") is not None:
            parts.append(f"WFO: **{summary.get('wfo_days', 0)}** · WFH: **{summary.get('wfh_days', 0)}**")
        if summary.get("total_hours_worked") is not None:
            parts.append(f"Total Hours: **{summary['total_hours_worked']}h**")
        if parts:
            lines.append(" · ".join(parts) + "\n")

    if summary.get("next_day_login_blocked"):
        blk = summary.get("next_day_login_block_details") or {}
        prev_label = blk.get("previous_date_label") or blk.get("previous_date") or "a previous working day"
        lines.append(
            f"🚨 **Start Day / Next-Day Login Blocked:** Mandatory daily progress update was missed for **{prev_label}**. "
            "You will need to enter a **10+ character reason** when starting your workday.\n"
        )

    attendance = payload.get("attendance") or []
    if attendance:
        lines.append("**🕒 Attendance & Work Mode:**")
        for a in attendance[:7]:
            dt = a.get("date") or a.get("startDayTime") or ""
            loc = a.get("workMode") or a.get("workLocationType") or "N/A"
            hrs = a.get("hoursWorked")
            ot = a.get("overtimeHours")
            hrs_str = f"{hrs}h" if hrs is not None else "N/A"
            if ot:
                hrs_str += f" (+{ot}h OT)"
            status = a.get("status") or ("Completed" if a.get("endDayTime") else "Active")
            extra = " ⚠️ Discrepancy" if a.get("hasDiscrepancy") else ""
            if a.get("missedProgressReason"):
                extra += f" (Missed progress reason: {a['missedProgressReason']})"
            lines.append(f"- **{dt}**: {status} | Mode: **{loc}** | Hours: {hrs_str}{extra}")

    aims = payload.get("aims") or []
    if aims:
        lines.append("\n**🎯 Daily AIM:**")
        for aim in aims[:5]:
            text = aim.get("aim") or aim.get("aims") or aim.get("title") or "AIM recorded"
            st = aim.get("completionStatus") or "recorded"
            comment = aim.get("completionComment")
            suffix = f" — {comment}" if comment else ""
            lines.append(f"- {text} (*{st}*){suffix}")

    tasks = payload.get("tasks") or []
    wa_tasks = payload.get("whatsapp_tasks") or []
    if tasks or wa_tasks:
        lines.append(f"\n**✅ Tasks ({len(tasks)} assigned, {len(wa_tasks)} WhatsApp):**")
        for t in tasks[:6]:
            tid = f"[{t['task_id']}] " if t.get("task_id") else ""
            wa_tag = " 📱WhatsApp" if t.get("isWhatsAppTask") else ""
            lines.append(f"- {tid}{t.get('title', 'Task')} — {t.get('status', 'open')} ({t.get('progress', 0)}%){wa_tag}")

    ka = payload.get("knowledge_admin") or {}
    parikshak = ka.get("parikshak_reviews") or []
    if parikshak:
        lines.append(f"\n**🧪 Parikshak / Knowledge Admin Reviews ({len(parikshak)}):**")
        for r in parikshak[:4]:
            pr = r.get("parikshakReview") or {}
            score = pr.get("score")
            status = r.get("status") or pr.get("status") or "reviewed"
            fb = pr.get("feedback") or pr.get("review") or ""
            score_str = f"Score: {score}" if score is not None else ""
            lines.append(f"- {status} {score_str} {('— ' + str(fb)[:120]) if fb else ''}".strip())

    progress_updates = payload.get("progress_updates") or []
    if progress_updates:
        lines.append(f"\n**📝 Progress Updates ({len(progress_updates)}):**")
        for p in progress_updates[:5]:
            note = p.get("note") or p.get("notes") or "Progress logged"
            ach = p.get("keyAchievements") or p.get("achievements")
            blockers = p.get("blockers")
            bits = [str(note)]
            if ach:
                bits.append(f"Achievements: {ach}")
            if blockers:
                bits.append(f"Blockers: {blockers}")
            lines.append("- " + " | ".join(bits))

    issues = payload.get("issues") or []
    if issues:
        lines.append(f"\n**⚠️ Logged Issues ({len(issues)}):**")
        for iss in issues[:4]:
            lines.append(f"- [{iss.get('category', 'general')}] {iss.get('title') or iss.get('message', '')}")

    lines.append("\n💬 You can ask follow-up questions about your report, or say **\"report workflow issue: <details>\"** to log an issue.")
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

    async def _resolve_verified_email(self, params: Dict[str, Any]) -> Optional[str]:
        # 1. Server-injected authenticated email from verified JWT (never client-supplied)
        page_ctx = params.get("page_context") or {}
        trusted_email = (page_ctx.get("_authenticated_email") or "").strip()
        if trusted_email and "@" in trusted_email and not trusted_email.endswith("@guest.local") and trusted_email != "guest@local":
            return trusted_email

        # 2. Resolve from auth_service by verified JWT user_id
        user_id = params.get("user_id", "")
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

    def _get_workflow_config(self) -> Tuple[str, str]:
        base = (
            os.getenv("WORKFLOW_API_BASE_URL")
            or os.getenv("WORKFLOW_API_BASE")
            or os.getenv("NIYANTRAN_API_BASE")
            or ""
        ).strip().strip('"').strip("'").rstrip("/")
        service_key = (
            os.getenv("MITRA_SERVICE_KEY")
            or os.getenv("WORKFLOW_SERVICE_KEY")
            or ""
        ).strip().strip('"').strip("'")
        return base, service_key

    async def _fetch_activity(
        self,
        base_url: str,
        service_key: str,
        user_email: str,
        start_date: str,
        end_date: str,
    ) -> Tuple[int, Optional[Dict[str, Any]], Optional[str]]:
        headers = {
            "Content-Type": "application/json",
            "X-User-Email": user_email,
        }
        if service_key:
            headers["X-Mitra-Service-Key"] = service_key

        try:
            async with httpx.AsyncClient(timeout=8.0) as client:
                res = await client.get(
                    f"{base_url}/api/workflow/my-activity",
                    headers=headers,
                    params={"start_date": start_date, "end_date": end_date},
                )
            if res.status_code != 200:
                return res.status_code, None, f"HTTP {res.status_code}"
            return 200, res.json(), None
        except Exception as exc:
            return 0, None, str(exc)

    async def execute(
        self,
        intent: str,
        params: Dict[str, Any],
        trace_id: Optional[str] = None,
    ) -> CapabilityResult:
        message = (params.get("message") or "").strip()
        lower = message.lower()

        user_email = await self._resolve_verified_email(params)

        # 1. STRICT USER ISOLATION: Refuse any request asking for another employee's data
        if _detect_cross_user_request(message, user_email):
            refusal = (
                "I'm your personal Niyantran Workflow assistant, so for privacy and security I can **only access your own** "
                "attendance, AIMs, tasks, progress, and daily reports—never another employee's records."
            )
            return CapabilityResult(
                capability=self.name,
                intent="workflow_activity",
                status="success",
                summary=refusal,
                data={"mode": "cross_user_refused", "result": refusal},
                trace_id=trace_id,
            )

        workflow_api_base, service_key = self._get_workflow_config()

        # 2. Pure guide questions (e.g. "How do I register a WhatsApp task?", "What is Parikshak?")
        if _is_pure_guide_question(message):
            answer = _answer_guide_question(message)
            return CapabilityResult(
                capability=self.name,
                intent="workflow_guide",
                status="success",
                summary=answer,
                data={"mode": "guide", "result": answer},
                trace_id=trace_id,
            )

        # 3. "Why is Workflow not opening today?" / "Why is Start Day blocked?"
        #    Check live account block status if configured, and combine with Step 11 guide!
        if _is_blocked_login_question(message):
            block_details = None
            if user_email and workflow_api_base:
                today_iso = datetime.now(IST).date().isoformat()
                status_code, payload, _ = await self._fetch_activity(
                    workflow_api_base, service_key, user_email, today_iso, today_iso
                )
                if status_code == 200 and payload:
                    summary = payload.get("daily_report_summary") or {}
                    if summary.get("next_day_login_blocked"):
                        block_details = summary.get("next_day_login_block_details") or {}
            answer = _answer_guide_question(message, block_details=block_details)
            return CapabilityResult(
                capability=self.name,
                intent="workflow_guide",
                status="success",
                summary=answer,
                data={"mode": "blocked_guide", "block_details": block_details, "result": answer},
                trace_id=trace_id,
            )

        # 4. Personal data or issue logging requires a verified logged-in non-guest user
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

        start_date, end_date, label = _parse_date_range(message)

        if not workflow_api_base:
            msg = (
                f"I understood you want your Niyantran Workflow data for **{label}** (`{start_date}` to `{end_date}`) "
                f"for **{user_email}**, but `WORKFLOW_API_BASE_URL` is not configured on the MITRA backend yet.\n\n"
                "Once `WORKFLOW_API_BASE_URL` and `MITRA_SERVICE_KEY` are added to MITRA's environment variables, "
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

        # 5. Optional Issue Logging: POST /api/workflow/my-issues
        if any(k in lower for k in ("report workflow issue", "report issue", "log issue", "raise issue", "report blocker", "log blocker")):
            issue_text = re.sub(
                r"^(?:please\s+)?(?:report\s+workflow\s+issue|report\s+issue|log\s+issue|raise\s+issue|report\s+blocker|log\s+blocker)\s*:?\s*",
                "",
                message,
                flags=re.IGNORECASE,
            ).strip() or message
            category = "general"
            if "attendance" in lower or "start day" in lower or "end day" in lower:
                category = "attendance"
            elif "parikshak" in lower or "knowledge admin" in lower:
                category = "parikshak_doubt"
            elif "progress" in lower:
                category = "progress_issue"
            elif "blocker" in lower or "task" in lower:
                category = "task_blocker"

            headers = {
                "Content-Type": "application/json",
                "X-User-Email": user_email,
            }
            if service_key:
                headers["X-Mitra-Service-Key"] = service_key

            try:
                async with httpx.AsyncClient(timeout=8.0) as client:
                    res = await client.post(
                        f"{workflow_api_base}/api/workflow/my-issues",
                        headers=headers,
                        json={
                            "date": start_date,
                            "category": category,
                            "title": issue_text[:80],
                            "message": issue_text,
                        },
                    )
                if res.status_code in (200, 201):
                    summary = f"Your workflow issue for **{start_date}** (`{category}`) has been logged under **{user_email}**."
                    return CapabilityResult(
                        capability=self.name,
                        intent="workflow_issue",
                        status="success",
                        summary=summary,
                        data={"mode": "issue_logged", "date": start_date, "category": category, "result": summary},
                        trace_id=trace_id,
                    )
                return CapabilityResult.error_result(
                    self.name, "workflow_issue", f"Workflow API returned HTTP {res.status_code}", trace_id
                )
            except Exception as exc:
                logger.warning("Workflow issue logging failed: %s", exc)
                return CapabilityResult.error_result(self.name, "workflow_issue", str(exc), trace_id)

        # 6. Fetch user-isolated activity: GET /api/workflow/my-activity
        status_code, payload, err = await self._fetch_activity(
            workflow_api_base, service_key, user_email, start_date, end_date
        )
        if status_code != 200 or payload is None:
            msg = f"Niyantran Workflow service is currently unavailable ({err}). Please try again shortly."
            return CapabilityResult(
                capability=self.name,
                intent="workflow_activity",
                status="error",
                summary=msg,
                error=err or f"HTTP {status_code}",
                data={"mode": "unavailable", "result": msg},
                trace_id=trace_id,
            )

        report = _format_activity_report(payload, label, start_date, end_date, user_email)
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
                "no_data": bool(payload.get("no_data")),
                "activity": payload,
                "result": report,
            },
            trace_id=trace_id,
        )
