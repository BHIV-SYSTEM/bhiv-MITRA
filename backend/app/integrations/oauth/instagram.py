import os
import logging
from typing import Dict, Any, List, Optional
from urllib.parse import urlencode

import requests

from app.integrations.oauth.base import BaseOAuthProvider

logger = logging.getLogger(__name__)


class InstagramOAuthProvider(BaseOAuthProvider):
    """
    Instagram Business OAuth 2.0 Provider (Meta Graph API).
    Exchanges auth code for a long-lived token and resolves the linked
    Instagram Business Account ID (ig_user_id) and @username via Facebook Pages.
    """

    AUTH_URL = "https://www.facebook.com/v19.0/dialog/oauth"
    TOKEN_URL = "https://graph.facebook.com/v19.0/oauth/access_token"
    ACCOUNTS_URL = "https://graph.facebook.com/v19.0/me/accounts"

    DEFAULT_SCOPES = [
        "instagram_basic",
        "instagram_manage_messages",
        "pages_show_list",
        "pages_read_engagement",
    ]

    @property
    def provider_name(self) -> str:
        return "instagram"

    def _get_client_id(self) -> str:
        return (
            os.getenv("INSTAGRAM_CLIENT_ID")
            or os.getenv("INSTAGRAM_APP_ID")
            or os.getenv("META_APP_ID")
            or "1325283592858854"
        ).strip()

    def _get_client_secret(self) -> str:
        return (
            os.getenv("INSTAGRAM_CLIENT_SECRET")
            or os.getenv("INSTAGRAM_APP_SECRET")
            or os.getenv("META_APP_SECRET")
            or ""
        ).strip()

    def _get_default_redirect_uri(self) -> str:
        return os.getenv(
            "INSTAGRAM_REDIRECT_URI",
            "https://mitra.blackholeinfiverse.com/api/auth/instagram/callback",
        ).strip()

    def get_authorization_url(
        self,
        state: str,
        code_challenge: Optional[str] = None,
        scopes: Optional[List[str]] = None,
        redirect_uri: Optional[str] = None,
        purpose: str = "connect",
    ) -> str:
        client_id = self._get_client_id()
        target_redirect = redirect_uri or self._get_default_redirect_uri()
        effective_scopes = scopes or self.DEFAULT_SCOPES

        params = {
            "client_id": client_id,
            "redirect_uri": target_redirect,
            "state": state,
            "scope": ",".join(effective_scopes),
            "response_type": "code",
        }
        return f"{self.AUTH_URL}?{urlencode(params)}"

    def exchange_code(
        self,
        code: str,
        code_verifier: Optional[str] = None,
        redirect_uri: Optional[str] = None,
    ) -> Dict[str, Any]:
        client_id = self._get_client_id()
        client_secret = self._get_client_secret()
        if not client_secret:
            raise ValueError("INSTAGRAM_APP_SECRET / META_APP_SECRET is not configured on the server.")

        target_redirect = redirect_uri or self._get_default_redirect_uri()

        # 1. Exchange code for short-lived user access token
        res = requests.get(
            self.TOKEN_URL,
            params={
                "client_id": client_id,
                "client_secret": client_secret,
                "redirect_uri": target_redirect,
                "code": code,
            },
            timeout=15,
        )
        if res.status_code != 200:
            logger.error("Instagram token exchange failed: HTTP %s - %s", res.status_code, res.text)
            raise ValueError(f"Instagram token exchange failed (HTTP {res.status_code}).")

        short_data = res.json()
        short_token = short_data.get("access_token")
        if not short_token:
            raise ValueError("Instagram OAuth response did not include an access_token.")

        # 2. Exchange short-lived token for 60-day long-lived token
        long_token = short_token
        expires_in = short_data.get("expires_in", 5184000)
        try:
            long_res = requests.get(
                self.TOKEN_URL,
                params={
                    "grant_type": "fb_exchange_token",
                    "client_id": client_id,
                    "client_secret": client_secret,
                    "fb_exchange_token": short_token,
                },
                timeout=15,
            )
            if long_res.status_code == 200:
                long_data = long_res.json()
                if long_data.get("access_token"):
                    long_token = long_data["access_token"]
                    expires_in = long_data.get("expires_in", 5184000)
        except Exception as exc:
            logger.warning("Instagram long-lived token exchange warning (using short-lived token): %s", exc)

        return {
            "access_token": long_token,
            "refresh_token": None,
            "expires_in": expires_in,
            "token_type": "Bearer",
            "scope": " ".join(self.DEFAULT_SCOPES),
        }

    def get_user_identity(
        self,
        access_token: str,
        id_token: Optional[str] = None,
    ) -> Dict[str, Any]:
        """
        Resolve the linked Instagram Business/Creator Account via Facebook Pages.
        """
        res = requests.get(
            self.ACCOUNTS_URL,
            params={
                "fields": "id,name,access_token,instagram_business_account{id,username,name,profile_picture_url}",
                "access_token": access_token,
            },
            timeout=15,
        )
        if res.status_code != 200:
            logger.error("Instagram /me/accounts lookup failed: HTTP %s - %s", res.status_code, res.text)
            raise ValueError("Failed to fetch linked Facebook Pages and Instagram Business account.")

        pages = res.json().get("data") or []
        for page in pages:
            ig_acc = page.get("instagram_business_account")
            if ig_acc and ig_acc.get("id"):
                ig_user_id = str(ig_acc["id"])
                ig_username = ig_acc.get("username") or ig_acc.get("name") or ig_user_id
                handle = f"@{ig_username.lstrip('@')}"
                return {
                    "provider_subject": ig_user_id,
                    "email": handle,
                    "name": ig_acc.get("name") or handle,
                    "username": handle,
                    "ig_user_id": ig_user_id,
                    "page_id": str(page.get("id") or ""),
                    "page_access_token": page.get("access_token") or access_token,
                }

        raise ValueError(
            "No Instagram Business or Creator account linked to a Facebook Page was found. "
            "Please switch your Instagram account to Business/Creator and link it to a Facebook Page in Meta."
        )

    def refresh_access_token(self, refresh_token: str) -> Dict[str, Any]:
        raise ValueError("Instagram long-lived tokens must be re-authorized via Meta OAuth when expired.")

    def revoke_token(self, token: str) -> bool:
        return True
