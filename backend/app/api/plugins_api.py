"""
plugins_api.py — Unified Plugin Hub Backend for MITRA
Handles:
- Telegram In-App Phone + OTP (MTProto via Telethon)
- AI Model Plugins (ChatGPT/OpenAI, Claude/Anthropic, Gemini/Google) BYOK validation + encrypted storage
- Unified Plugin Hub status endpoint (with org .env fallback indicators)
"""
import os
import time
import logging
from typing import Dict, Any, Optional

import httpx
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel

from app.core.auth_dependencies import get_current_user
from app.services.connected_account_service import connected_account_service

logger = logging.getLogger(__name__)

router = APIRouter(tags=["Plugins Hub"])

# Short-lived in-memory store for pending Telegram OTP login sessions
# Keyed by f"{user_id}:{phone}" -> { "phone_code_hash": str, "session_string": str, "created_at": float }
_PENDING_TELEGRAM_OTP: Dict[str, Dict[str, Any]] = {}
_TELEGRAM_OTP_TTL_SECONDS = 600


class TelegramSendCodeRequest(BaseModel):
    phone: str


class TelegramVerifyCodeRequest(BaseModel):
    phone: str
    code: str
    password: Optional[str] = None
    phone_code_hash: Optional[str] = None


class AIPluginConnectRequest(BaseModel):
    api_key: str


def _require_non_guest(current_user: Dict[str, Any]) -> str:
    if current_user.get("is_guest"):
        raise HTTPException(
            status_code=403,
            detail="Guest sessions cannot connect external plugins. Please sign in to a full MITRA account.",
        )
    user_id = str(current_user.get("user_id") or "").strip()
    if not user_id:
        raise HTTPException(status_code=401, detail="Authenticated user_id is required.")
    return user_id


def _get_telegram_api_creds() -> tuple[int, str]:
    raw_id = (os.getenv("TELEGRAM_API_ID") or "").strip()
    api_hash = (os.getenv("TELEGRAM_API_HASH") or "").strip()
    if not raw_id or not api_hash:
        raise HTTPException(
            status_code=503,
            detail="Telegram MTProto is not configured on this server (missing TELEGRAM_API_ID / TELEGRAM_API_HASH).",
        )
    try:
        return int(raw_id), api_hash
    except ValueError:
        raise HTTPException(status_code=503, detail="Invalid TELEGRAM_API_ID format in server configuration.")


def _normalize_phone(phone: str) -> str:
    cleaned = "".join(ch for ch in (phone or "").strip() if ch.isdigit() or ch == "+")
    if not cleaned:
        raise HTTPException(status_code=400, detail="A valid phone number in international format (e.g. +919876543210) is required.")
    if not cleaned.startswith("+"):
        cleaned = f"+{cleaned}"
    return cleaned


@router.post("/api/plugins/telegram/send-code")
async def telegram_send_code(
    body: TelegramSendCodeRequest,
    current_user: Dict[str, Any] = Depends(get_current_user),
):
    """Send Telegram MTProto login OTP to the user's phone number."""
    user_id = _require_non_guest(current_user)
    phone = _normalize_phone(body.phone)
    api_id, api_hash = _get_telegram_api_creds()

    try:
        from telethon import TelegramClient
        from telethon.sessions import StringSession
    except ImportError:
        raise HTTPException(
            status_code=503,
            detail="Telethon library is not installed on the server. Install 'telethon' to enable Telegram MTProto.",
        )

    client = TelegramClient(StringSession(), api_id, api_hash)
    try:
        await client.connect()
        sent = await client.send_code_request(phone)
        temp_session = client.session.save()
        _PENDING_TELEGRAM_OTP[f"{user_id}:{phone}"] = {
            "phone_code_hash": sent.phone_code_hash,
            "session_string": temp_session,
            "created_at": time.time(),
        }
        return {
            "status": "code_sent",
            "phone": phone,
            "phone_code_hash": sent.phone_code_hash,
            "message": f"Verification code sent to {phone} via Telegram.",
        }
    except HTTPException:
        raise
    except Exception as exc:
        err_name = exc.__class__.__name__
        logger.warning("Telegram send_code failed for user=%s: %s: %s", user_id, err_name, exc)
        if "FloodWait" in err_name:
            raise HTTPException(status_code=429, detail=f"Telegram rate limit: {exc}")
        if "PhoneNumberInvalid" in err_name:
            raise HTTPException(status_code=400, detail="Invalid Telegram phone number. Include country code (e.g. +91...).")
        raise HTTPException(status_code=400, detail=f"Failed to send Telegram verification code: {exc}")
    finally:
        try:
            await client.disconnect()
        except Exception:
            pass


@router.post("/api/plugins/telegram/verify-code")
async def telegram_verify_code(
    body: TelegramVerifyCodeRequest,
    current_user: Dict[str, Any] = Depends(get_current_user),
):
    """Verify Telegram OTP (and optional 2FA password) and store encrypted session_string."""
    user_id = _require_non_guest(current_user)
    phone = _normalize_phone(body.phone)
    code = (body.code or "").strip()
    if not code and not body.password:
        raise HTTPException(status_code=400, detail="Verification code is required.")

    api_id, api_hash = _get_telegram_api_creds()
    pending_key = f"{user_id}:{phone}"
    pending = _PENDING_TELEGRAM_OTP.get(pending_key)
    if not pending or (time.time() - pending.get("created_at", 0) > _TELEGRAM_OTP_TTL_SECONDS):
        _PENDING_TELEGRAM_OTP.pop(pending_key, None)
        raise HTTPException(status_code=400, detail="OTP session expired or not found. Please request a new code.")

    phone_code_hash = body.phone_code_hash or pending.get("phone_code_hash")
    temp_session = pending.get("session_string") or ""

    try:
        from telethon import TelegramClient
        from telethon.sessions import StringSession
        from telethon.errors import SessionPasswordNeededError, PhoneCodeInvalidError, PhoneCodeExpiredError, PasswordHashInvalidError
    except ImportError:
        raise HTTPException(
            status_code=503,
            detail="Telethon library is not installed on the server.",
        )

    client = TelegramClient(StringSession(temp_session), api_id, api_hash)
    try:
        await client.connect()
        try:
            await client.sign_in(phone=phone, code=code, phone_code_hash=phone_code_hash)
        except SessionPasswordNeededError:
            if not body.password:
                # Keep pending session alive so user can submit 2FA password
                pending["session_string"] = client.session.save()
                return {
                    "status": "2fa_required",
                    "phone": phone,
                    "message": "Two-step verification password is required for this Telegram account.",
                }
            await client.sign_in(password=body.password)
        except PhoneCodeInvalidError:
            raise HTTPException(status_code=400, detail="Invalid Telegram OTP code. Please check and try again.")
        except PhoneCodeExpiredError:
            _PENDING_TELEGRAM_OTP.pop(pending_key, None)
            raise HTTPException(status_code=400, detail="Telegram OTP code expired. Please request a new code.")
        except PasswordHashInvalidError:
            raise HTTPException(status_code=400, detail="Incorrect Telegram 2FA password.")

        me = await client.get_me()
        session_string = client.session.save()
        _PENDING_TELEGRAM_OTP.pop(pending_key, None)

        username = getattr(me, "username", None)
        tg_id = str(getattr(me, "id", phone))
        display_label = f"@{username}" if username else phone

        connected_account_service.create_connection(
            user_id=user_id,
            provider="telegram",
            email=display_label,
            access_token=session_string,
            provider_account_id=tg_id,
            scopes=["mtproto:user"],
            extra_data={
                "phone": phone,
                "username": username,
                "telegram_user_id": tg_id,
                "first_name": getattr(me, "first_name", None),
            },
        )

        return {
            "status": "connected",
            "provider": "telegram",
            "account": display_label,
            "phone": phone,
            "username": username,
            "message": f"Telegram connected as {display_label}.",
        }
    except HTTPException:
        raise
    except Exception as exc:
        logger.warning("Telegram verify_code failed for user=%s: %s", user_id, exc)
        raise HTTPException(status_code=400, detail=f"Telegram verification failed: {exc}")
    finally:
        try:
            await client.disconnect()
        except Exception:
            pass


@router.post("/api/plugins/telegram/disconnect")
@router.delete("/api/plugins/telegram/disconnect")
async def telegram_disconnect(current_user: Dict[str, Any] = Depends(get_current_user)):
    user_id = _require_non_guest(current_user)
    connected_account_service.delete_connection(user_id, "telegram")
    return {"status": "disconnected", "provider": "telegram"}


# ── AI Model Plugins (BYOK + Fallback) ───────────────────────────────────────

_AI_PROVIDER_ALIASES = {
    "chatgpt": "openai",
    "openai": "openai",
    "claude": "anthropic",
    "anthropic": "anthropic",
    "gemini": "gemini",
    "google": "gemini",
}


def _normalize_ai_provider(provider: str) -> str:
    norm = _AI_PROVIDER_ALIASES.get((provider or "").strip().lower())
    if not norm:
        raise HTTPException(
            status_code=400,
            detail="Unsupported AI plugin provider. Supported: openai (chatgpt), anthropic (claude), gemini.",
        )
    return norm


async def _validate_ai_api_key(provider: str, api_key: str) -> None:
    key = (api_key or "").strip()
    if len(key) < 12:
        raise HTTPException(status_code=400, detail="API key looks too short. Please paste a valid key.")

    async with httpx.AsyncClient(timeout=10.0) as client:
        try:
            if provider == "openai":
                res = await client.get(
                    "https://api.openai.com/v1/models",
                    headers={"Authorization": f"Bearer {key}"},
                )
                if res.status_code == 401:
                    raise HTTPException(status_code=400, detail="Invalid OpenAI API key (401 Unauthorized).")
                if res.status_code >= 400:
                    raise HTTPException(status_code=400, detail=f"OpenAI key check failed (HTTP {res.status_code}).")
            elif provider == "anthropic":
                res = await client.get(
                    "https://api.anthropic.com/v1/models",
                    headers={
                        "x-api-key": key,
                        "anthropic-version": "2023-06-01",
                    },
                )
                if res.status_code == 401:
                    raise HTTPException(status_code=400, detail="Invalid Anthropic API key (401 Unauthorized).")
                if res.status_code >= 400:
                    raise HTTPException(status_code=400, detail=f"Anthropic key check failed (HTTP {res.status_code}).")
            elif provider == "gemini":
                res = await client.get(
                    "https://generativelanguage.googleapis.com/v1beta/models",
                    params={"key": key},
                )
                if res.status_code in (400, 401, 403):
                    raise HTTPException(status_code=400, detail="Invalid Google Gemini API key.")
                if res.status_code >= 400:
                    raise HTTPException(status_code=400, detail=f"Gemini key check failed (HTTP {res.status_code}).")
        except HTTPException:
            raise
        except Exception as exc:
            raise HTTPException(status_code=502, detail=f"Could not reach {provider} validation endpoint: {exc}")


@router.post("/api/plugins/ai/{provider}/connect")
async def connect_ai_plugin(
    provider: str,
    body: AIPluginConnectRequest,
    current_user: Dict[str, Any] = Depends(get_current_user),
):
    """Validate and store an encrypted BYOK API key for OpenAI, Anthropic, or Gemini."""
    user_id = _require_non_guest(current_user)
    norm_provider = _normalize_ai_provider(provider)
    api_key = (body.api_key or "").strip()

    await _validate_ai_api_key(norm_provider, api_key)

    key_hint = f"••••{api_key[-4:]}" if len(api_key) >= 4 else "••••"
    connected_account_service.create_connection(
        user_id=user_id,
        provider=norm_provider,
        email=f"BYOK ({key_hint})",
        access_token=api_key,
        provider_account_id=f"{norm_provider}_byok",
        scopes=["ai:byok"],
        extra_data={"key_hint": key_hint, "mode": "byok"},
    )

    return {
        "status": "connected",
        "provider": norm_provider,
        "key_hint": key_hint,
        "message": f"{norm_provider.capitalize()} API key verified and saved to your encrypted vault.",
    }


@router.delete("/api/plugins/ai/{provider}/disconnect")
@router.post("/api/plugins/ai/{provider}/disconnect")
async def disconnect_ai_plugin(
    provider: str,
    current_user: Dict[str, Any] = Depends(get_current_user),
):
    user_id = _require_non_guest(current_user)
    norm_provider = _normalize_ai_provider(provider)
    connected_account_service.delete_connection(user_id, norm_provider)
    return {
        "status": "disconnected",
        "provider": norm_provider,
        "message": f"Personal {norm_provider.capitalize()} key removed. Org fallback will be used if configured.",
    }


@router.get("/api/plugins/status")
async def get_unified_plugin_status(
    current_user: Dict[str, Any] = Depends(get_current_user),
):
    """Unified Plugin Hub status across Messaging, Productivity/Dev, and AI BYOK plugins."""
    user_id = str(current_user.get("user_id") or "").strip()
    conns = connected_account_service.list_user_connections(user_id) if user_id else []
    by_provider = {str(c.get("provider") or "").lower(): c for c in conns}

    def _conn_summary(provider_key: str) -> Dict[str, Any]:
        c = by_provider.get(provider_key)
        if not c or c.get("status") not in ("connected", "active", "needs_reauthorization"):
            return {"connected": False, "status": "not_connected", "account": None}
        extra = c.get("extra_data") or {}
        account = extra.get("username") or c.get("email") or c.get("provider_account_id")
        return {
            "connected": c.get("status") in ("connected", "active"),
            "status": c.get("status", "connected"),
            "account": account,
            "extra_data": extra,
        }

    org_fallbacks = {
        "openai": bool((os.getenv("OPENAI_API_KEY") or "").strip()),
        "anthropic": bool((os.getenv("ANTHROPIC_API_KEY") or "").strip()),
        "gemini": bool((os.getenv("GEMINI_API_KEY") or os.getenv("GOOGLE_API_KEY") or "").strip()),
    }

    return {
        "status": "ok",
        "plugins": {
            "whatsapp_business": _conn_summary("whatsapp_business"),
            "telegram": _conn_summary("telegram"),
            "instagram": _conn_summary("instagram"),
            "microsoft": _conn_summary("microsoft"),
            "github": _conn_summary("github"),
            "google": _conn_summary("google"),
            "apple": _conn_summary("apple"),
            "openai": {**_conn_summary("openai"), "org_fallback_available": org_fallbacks["openai"]},
            "anthropic": {**_conn_summary("anthropic"), "org_fallback_available": org_fallbacks["anthropic"]},
            "gemini": {**_conn_summary("gemini"), "org_fallback_available": org_fallbacks["gemini"]},
        },
    }
