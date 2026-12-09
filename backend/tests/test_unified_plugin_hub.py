import os
from unittest.mock import patch, MagicMock, AsyncMock
import pytest
from fastapi.testclient import TestClient

from app.main import app
from app.core.security import create_access_token
from app.services.connected_account_service import connected_account_service
from app.integrations.oauth.registry import oauth_provider_registry
from app.core.llm_bridge import llm_bridge

client = TestClient(app)


def _auth_header(user_id: str = "usr_plugin_test_1"):
    token = create_access_token({"user_id": user_id, "sub": "plugintest@example.com", "is_guest": False})
    return {"Authorization": f"Bearer {token}"}


def test_unified_plugin_status_returns_all_categories():
    uid = "usr_plugin_status_1"
    connected_account_service.create_connection(
        user_id=uid,
        provider="telegram",
        email="@mitra_tg",
        access_token="session_abc",
        provider_account_id="123456",
    )
    res = client.get("/api/plugins/status", headers=_auth_header(uid))
    assert res.status_code == 200
    data = res.json()
    assert data["status"] == "ok"
    plugins = data["plugins"]
    for key in ("whatsapp_business", "telegram", "instagram", "microsoft", "github", "openai", "anthropic", "gemini"):
        assert key in plugins
    assert plugins["telegram"]["connected"] is True
    assert plugins["telegram"]["account"] == "@mitra_tg"
    connected_account_service.delete_connection(uid, "telegram")


def test_ai_byok_connect_validates_encrypts_and_disconnects():
    uid = "usr_ai_byok_1"
    mock_resp = MagicMock()
    mock_resp.status_code = 200

    with patch("app.api.plugins_api.httpx.AsyncClient") as mock_client_cls:
        mock_async_client = AsyncMock()
        mock_async_client.get.return_value = mock_resp
        mock_client_cls.return_value.__aenter__.return_value = mock_async_client

        res = client.post(
            "/api/plugins/ai/anthropic/connect",
            json={"api_key": "sk-ant-test-key-1234567890"},
            headers=_auth_header(uid),
        )
        assert res.status_code == 200
        body = res.json()
        assert body["status"] == "connected"
        assert body["provider"] == "anthropic"

    # Verify stored encrypted & resolved by LLMBridge
    conn = connected_account_service.get_user_connection(uid, "anthropic", include_decrypted_tokens=True)
    assert conn is not None
    assert conn["access_token"] == "sk-ant-test-key-1234567890"
    assert llm_bridge._resolve_user_api_key(uid, "anthropic") == "sk-ant-test-key-1234567890"

    # Disconnect
    del_res = client.delete("/api/plugins/ai/anthropic/disconnect", headers=_auth_header(uid))
    assert del_res.status_code == 200
    assert llm_bridge._resolve_user_api_key(uid, "anthropic") is None


def test_instagram_oauth_provider_registered_with_business_error():
    ig = oauth_provider_registry.get("instagram")
    url = ig.get_authorization_url(state="test_state", redirect_uri="https://mitra.blackholeinfiverse.com/api/auth/instagram/callback")
    assert "instagram_basic" in url
    assert "instagram_manage_messages" in url
    assert "pages_show_list" in url

    mock_pages = MagicMock()
    mock_pages.status_code = 200
    mock_pages.json.return_value = {"data": [{"id": "page_1", "name": "My Page"}]}
    with patch("app.integrations.oauth.instagram.requests.get", return_value=mock_pages):
        with pytest.raises(ValueError, match="Business or Creator"):
            ig.get_user_identity("fake_token")


def test_microsoft_oauth_includes_user_read_and_mail_readwrite():
    ms = oauth_provider_registry.get("microsoft")
    url = ms.get_authorization_url(state="ms_state", purpose="connect")
    assert "login.microsoftonline.com/common/oauth2/v2.0/authorize" in url
    assert "User.Read" in url
    assert "Mail.ReadWrite" in url
    assert "Mail.Send" in url
    assert "Calendars.ReadWrite" in url
    assert "offline_access" in url
