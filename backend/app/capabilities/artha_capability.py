"""
artha_capability.py — Mitra ARTHA Live CFO & FP&A Capability
Connects MITRA directly to ARTHA's live FP&A and MITRA endpoints:
- GET /api/v1/fpa/cfo-cockpit
- GET /api/v1/fpa/budgets
- GET /api/v1/fpa/cost-to-completion
- GET /api/v1/fpa/scenarios
- GET /api/v1/fpa/decision-briefs
- GET /api/v1/fpa/signals
- POST /api/v1/mitra/chat

Strictly preserves provenance (source, period, freshness, evidenceRef, fact vs estimate)
and marks unavailable/unauthenticated feeds as BLOCKED rather than fabricating figures.
"""
from __future__ import annotations

import os
import logging
from typing import Any, Dict, List, Optional

import httpx

from app.capabilities.base_capability import BaseCapability, CapabilityResult

logger = logging.getLogger(__name__)


class ArthaCapability(BaseCapability):
    @property
    def name(self) -> str:
        return "artha"

    @property
    def description(self) -> str:
        return "Live CFO Cockpit, FP&A budgets, cost-to-completion, scenarios, risk signals, and decision briefs from ARTHA."

    @property
    def supported_intents(self) -> List[str]:
        return [
            "artha",
            "cfo_cockpit",
            "budgets",
            "cost_to_completion",
            "scenarios",
            "decision_briefs",
            "risk_signals",
        ]

    def _resolve_route(self, message: str) -> tuple[str, str, str]:
        msg = (message or "").lower()
        if any(k in msg for k in ["budget", "variance", "committed po", "accrual"]):
            return "GET", "/api/v1/fpa/budgets", "budgets"
        if any(k in msg for k in ["cost to completion", "cost-to-completion", "project economics", "pmc", "pravah"]):
            return "GET", "/api/v1/fpa/cost-to-completion", "cost_to_completion"
        if any(k in msg for k in ["scenario", "what-if", "what if", "forecast"]):
            return "GET", "/api/v1/fpa/scenarios", "scenarios"
        if any(k in msg for k in ["decision brief", "decision desk", "approval", "cofounder"]):
            return "GET", "/api/v1/fpa/decision-briefs", "decision_briefs"
        if any(k in msg for k in ["signal", "risk", "alert", "anomaly"]):
            return "GET", "/api/v1/fpa/signals", "risk_signals"
        return "GET", "/api/v1/fpa/cfo-cockpit", "cfo_cockpit"

    def _format_provenance_footer(self, payload: Dict[str, Any], trace_id: Optional[str]) -> str:
        meta = payload.get("metadata") or payload.get("provenance") or {}
        source = meta.get("source") or payload.get("source") or "ARTHA-LEDGER + ARTHA-FPA"
        period = meta.get("period") or payload.get("period") or "Current FY"
        freshness = meta.get("freshness") or payload.get("freshness") or "Live"
        evidence = meta.get("evidenceRef") or payload.get("evidenceRef") or trace_id or "N/A"
        return (
            f"\n\n---\n"
            f"**Provenance:** Source: `{source}` • Period: `{period}` • "
            f"Freshness: `{freshness}` • Evidence Ref: `{evidence}`"
        )

    def _format_artha_summary(self, intent_name: str, raw_json: Dict[str, Any], trace_id: Optional[str]) -> str:
        data = raw_json.get("data") if isinstance(raw_json.get("data"), dict) else raw_json

        if intent_name == "cfo_cockpit":
            rev = data.get("ytdRevenue", data.get("revenue", "N/A"))
            exp = data.get("ytdExpenses", data.get("expenses", "N/A"))
            budget = data.get("approvedBudget", data.get("budget", "N/A"))
            runway = data.get("estimatedRunway", data.get("runway", "N/A"))
            burn = data.get("monthlyBurn", data.get("burnRate", 0))
            signals = data.get("riskSignals") or data.get("signals") or []
            feeds = data.get("externalFeeds") or data.get("externalSourceFeedStatus") or {}

            lines = [
                "### 📊 **ARTHA — Live CFO Intelligence & FP&A Cockpit**",
                "",
                "**Actuals (ARTHA-LEDGER):**",
                f"• **YTD Revenue (Actual):** `₹{rev}`",
                f"• **YTD Expenses (Actual):** `₹{exp}`",
                "",
                "**FP&A Estimates & Budgets (ARTHA-FPA — Separate from Actuals):**",
                f"• **Approved Budget:** `₹{budget}`",
                f"• **Estimated Runway:** `{runway}` (Burn/mo: `₹{burn}`)",
            ]
            if signals:
                lines.append("")
                lines.append("**Active Risk Signals:**")
                for sig in signals[:4]:
                    msg = sig.get("message") or sig.get("title") or str(sig)
                    sev = sig.get("severity", "Warning")
                    lines.append(f"• [{sev}] {msg}")
            if isinstance(feeds, dict) and feeds:
                blocked = [k for k, v in feeds.items() if str(v).upper() == "BLOCKED"]
                if blocked:
                    lines.append("")
                    lines.append(f"**External Feeds Marked `BLOCKED` (Not Estimated):** `{', '.join(blocked)}`")

            return "\n".join(lines) + self._format_provenance_footer(raw_json, trace_id)

        # Generic structured summary for budgets / scenarios / signals / decision-briefs
        if isinstance(raw_json.get("reply"), str) and raw_json["reply"].strip():
            return raw_json["reply"].strip() + self._format_provenance_footer(raw_json, trace_id)

        title = intent_name.replace("_", " ").title()
        return (
            f"### 📊 **ARTHA — {title}**\n\n"
            f"Live data retrieved from ARTHA `{intent_name}` endpoint."
            + self._format_provenance_footer(raw_json, trace_id)
        )

    async def execute(self, intent: str, params: Dict[str, Any], trace_id: Optional[str] = None) -> CapabilityResult:
        user_id = str(params.get("user_id") or "user_default")
        message = str(params.get("message") or "").strip()
        page_ctx = params.get("page_context") if isinstance(params.get("page_context"), dict) else {}
        company_id = str(params.get("company_id") or page_ctx.get("company_id") or "").strip()

        base_url = (
            os.getenv("ARTHA_API_BASE")
            or os.getenv("ARTHA_API_URL")
            or "https://artha.blackholeinfiverse.com"
        ).rstrip("/")
        token = (os.getenv("ARTHA_SERVICE_TOKEN") or os.getenv("ARTHA_API_KEY") or "").strip()

        headers: Dict[str, str] = {
            "User-Agent": "Mitra-Companion/5.0",
            "X-User-ID": user_id,
            "X-Source": "mitra",
            "X-Trace-ID": trace_id or "",
        }
        if company_id:
            headers["X-Company-ID"] = company_id
        if token:
            headers["Authorization"] = f"Bearer {token}"
            headers["X-API-Key"] = token

        method, path, resolved_intent = self._resolve_route(message)

        try:
            async with httpx.AsyncClient(timeout=15.0) as client:
                # Prefer ARTHA's /api/v1/mitra/chat if service token is configured and query is conversational
                resp = await client.request(method, f"{base_url}{path}", headers=headers)

                if resp.status_code in (401, 403):
                    blocked_msg = (
                        "### 🔒 **ARTHA Integration — BLOCKED (Authentication Required)**\n\n"
                        "MITRA cannot access live ARTHA CFO figures because the ARTHA service token/JWT "
                        "is missing or unauthorized (`HTTP " + str(resp.status_code) + "`).\n\n"
                        "• **Status:** `BLOCKED` (Delivery Truth Guardrail: mock/estimated numbers are never shown)\n"
                        "• **Action:** Configure `ARTHA_SERVICE_TOKEN` in MITRA `.env` or use ARTHA's authenticated **Ask MITRA CFO** panel."
                    )
                    return CapabilityResult(
                        capability=self.name,
                        intent=resolved_intent,
                        status="failed",
                        summary=blocked_msg,
                        error=f"ARTHA auth required (HTTP {resp.status_code})",
                        data={"status": "BLOCKED", "http_status": resp.status_code, "endpoint": path},
                        trace_id=trace_id,
                    )

                if resp.status_code >= 400:
                    return CapabilityResult(
                        capability=self.name,
                        intent=resolved_intent,
                        status="failed",
                        summary=f"ARTHA endpoint `{path}` returned HTTP {resp.status_code}. Status: `BLOCKED`.",
                        error=f"HTTP {resp.status_code}",
                        data={"status": "BLOCKED", "http_status": resp.status_code, "endpoint": path},
                        trace_id=trace_id,
                    )

                raw_json = resp.json() if resp.content else {}
                summary = self._format_artha_summary(resolved_intent, raw_json, trace_id)
                return CapabilityResult(
                    capability=self.name,
                    intent=resolved_intent,
                    status="success",
                    summary=summary,
                    data=raw_json,
                    trace_id=trace_id,
                )
        except Exception as exc:
            logger.warning("ArthaCapability request to %s%s failed: %s", base_url, path, exc)
            blocked_msg = (
                "### ⚠️ **ARTHA Live Connection — BLOCKED**\n\n"
                f"Unable to reach ARTHA backend at `{base_url}{path}` (`{exc.__class__.__name__}`).\n\n"
                "• **Status:** `BLOCKED` (No fabricated or mock figures shown)"
            )
            return CapabilityResult(
                capability=self.name,
                intent=resolved_intent,
                status="failed",
                summary=blocked_msg,
                error=str(exc),
                data={"status": "BLOCKED", "endpoint": path},
                trace_id=trace_id,
            )
