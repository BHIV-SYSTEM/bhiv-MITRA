"""
github_capability.py — Mitra GitHub Developer Capability
Connects natural language GitHub queries to the user's encrypted GitHub token in the vault.
"""
from __future__ import annotations

import logging
import re
from typing import Any, Dict, List, Optional

from app.capabilities.base_capability import BaseCapability, CapabilityResult
from app.executors.github_executor import GitHubExecutor

logger = logging.getLogger(__name__)


class GitHubCapability(BaseCapability):
    def __init__(self) -> None:
        self._executor = GitHubExecutor()

    @property
    def name(self) -> str:
        return "github"

    @property
    def description(self) -> str:
        return "Access connected GitHub repositories, commits, issues, and pull requests."

    @property
    def supported_intents(self) -> List[str]:
        return [
            "github",
            "list_github_repos",
            "list_repos",
            "list_issues",
            "create_issue",
            "list_prs",
            "list_pull_requests",
            "list_commits",
        ]

    @staticmethod
    def _extract_owner_repo(text: str) -> Optional[tuple[str, str]]:
        match = re.search(r"\b([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)\b", text)
        if match:
            return match.group(1), match.group(2)
        return None

    async def execute(
        self, intent: str, params: Dict[str, Any], trace_id: Optional[str] = None
    ) -> CapabilityResult:
        user_id = str(params.get("user_id") or "")
        message = str(params.get("message") or "").strip()
        lower = message.lower()

        if not user_id:
            return CapabilityResult.error_result(
                self.name, intent, "Missing user_id for GitHub access.", trace_id
            )

        owner_repo = self._extract_owner_repo(message)

        try:
            # 1. Commits
            if "commit" in lower and owner_repo:
                owner, repo = owner_repo
                res = self._executor.list_commits(user_id, owner, repo)
                if res.get("status") != "success":
                    return self._format_error(intent, res.get("error", "GitHub error"), trace_id)
                commits = res.get("commits", [])
                if not commits:
                    summary = f"No recent commits found in **{owner}/{repo}**."
                else:
                    lines = [f"Recent commits in **{owner}/{repo}**:"]
                    for c in commits[:10]:
                        lines.append(f"- `{c['sha']}` {c['message']} ({c.get('author') or 'unknown'})")
                    summary = "\n".join(lines)
                return CapabilityResult(
                    capability=self.name,
                    intent=intent,
                    status="success",
                    summary=summary,
                    data=res,
                    trace_id=trace_id,
                )

            # 2. Create Issue
            if "create" in lower and "issue" in lower and owner_repo:
                owner, repo = owner_repo
                title_match = re.search(r'(?:titled|title)\s+["\']([^"\']+)["\']', message, re.IGNORECASE)
                if not title_match:
                    title_match = re.search(r'["\']([^"\']+)["\']', message)
                title = title_match.group(1) if title_match else "Issue from MITRA"
                res = self._executor.create_issue(user_id, owner, repo, title=title)
                if res.get("status") != "success":
                    return self._format_error(intent, res.get("error", "GitHub error"), trace_id)
                issue = res.get("issue", {})
                summary = (
                    f"Created GitHub issue **#{issue.get('number')}**: {issue.get('title')}\n"
                    f"{issue.get('url', '')}"
                )
                return CapabilityResult(
                    capability=self.name,
                    intent=intent,
                    status="success",
                    summary=summary,
                    data=res,
                    trace_id=trace_id,
                )

            # 3. List Issues
            if "issue" in lower and owner_repo:
                owner, repo = owner_repo
                res = self._executor.list_issues(user_id, owner, repo)
                if res.get("status") != "success":
                    return self._format_error(intent, res.get("error", "GitHub error"), trace_id)
                issues = res.get("issues", [])
                if not issues:
                    summary = f"No open issues found in **{owner}/{repo}**."
                else:
                    lines = [f"Open issues in **{owner}/{repo}** ({len(issues)}):"]
                    for iss in issues[:15]:
                        lines.append(f"- **#{iss['number']}** {iss['title']} (`{iss.get('state', 'open')}`)")
                    summary = "\n".join(lines)
                return CapabilityResult(
                    capability=self.name,
                    intent=intent,
                    status="success",
                    summary=summary,
                    data=res,
                    trace_id=trace_id,
                )

            # 4. List Pull Requests
            if ("pull request" in lower or re.search(r"\bprs?\b", lower)) and owner_repo:
                owner, repo = owner_repo
                res = self._executor.list_pull_requests(user_id, owner, repo)
                if res.get("status") != "success":
                    return self._format_error(intent, res.get("error", "GitHub error"), trace_id)
                prs = res.get("pull_requests", [])
                if not prs:
                    summary = f"No open pull requests found in **{owner}/{repo}**."
                else:
                    lines = [f"Open pull requests in **{owner}/{repo}** ({len(prs)}):"]
                    for pr in prs[:15]:
                        lines.append(f"- **#{pr['number']}** {pr['title']} (`{pr.get('state', 'open')}`)")
                    summary = "\n".join(lines)
                return CapabilityResult(
                    capability=self.name,
                    intent=intent,
                    status="success",
                    summary=summary,
                    data=res,
                    trace_id=trace_id,
                )

            # 5. Default: List Repositories
            res = self._executor.list_repositories(user_id=user_id, max_results=20)
            if res.get("status") != "success":
                return self._format_error(intent, res.get("error", "GitHub error"), trace_id)
            repos = res.get("repositories", [])
            if not repos:
                summary = "Your connected GitHub account has no repositories."
            else:
                lines = [f"Here are your connected GitHub repositories ({len(repos)}):"]
                for r in repos[:15]:
                    vis = "private" if r.get("private") else "public"
                    lang = f" · {r['language']}" if r.get("language") else ""
                    lines.append(f"- **{r['full_name']}** ({vis}{lang})")
                summary = "\n".join(lines)
            return CapabilityResult(
                capability=self.name,
                intent=intent,
                status="success",
                summary=summary,
                data=res,
                trace_id=trace_id,
            )
        except Exception as exc:
            logger.warning("GitHubCapability failed: %s", exc)
            return CapabilityResult.error_result(self.name, intent, str(exc), trace_id)

    def _format_error(self, intent: str, error_msg: str, trace_id: Optional[str]) -> CapabilityResult:
        if "No active GitHub connection" in error_msg:
            friendly = (
                "Your GitHub account is not connected yet. "
                "Please open **Settings -> MITRA Service Connections** and click **Connect GitHub**."
            )
            return CapabilityResult(
                capability=self.name,
                intent=intent,
                status="failed",
                summary=friendly,
                error=error_msg,
                trace_id=trace_id,
            )
        return CapabilityResult.error_result(self.name, intent, error_msg, trace_id)
