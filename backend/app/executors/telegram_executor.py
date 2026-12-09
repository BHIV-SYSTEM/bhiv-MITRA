"""
Telegram Executor — Chandresh Integration
Sends and receives Telegram messages via Telegram Bot API.
All actions pass through Safety → Enforcement → Orchestration → Execution.
Supports simulation mode when TELEGRAM_BOT_TOKEN is not configured.
"""

import os
import requests
from typing import Dict, Any, Optional
from datetime import datetime
import logging

from app.core.gateway_auth import GatewayAuthError, require_gateway_invocation

logger = logging.getLogger(__name__)


class TelegramExecutor:
    def __init__(self):
        self.bot_token = os.getenv("TELEGRAM_BOT_TOKEN")
        self.base_url = f"https://api.telegram.org/bot{self.bot_token}" if self.bot_token else None

    @staticmethod
    def _normalized_username(recipient: str) -> str:
        recipient = str(recipient or "").strip()
        if not recipient:
            return ""
        return recipient if recipient.startswith("@") else f"@{recipient.lstrip('@')}"

    def resolve_public_chat_id(self, recipient: str, trace_id: str) -> Optional[str]:
        """
        Resolve a public Telegram username to a numeric chat id when the bot can access it.
        Private users still need to start the bot first so their chat_id can be stored.
        """
        username = self._normalized_username(recipient)
        if not username or not self.base_url:
            return None

        try:
            url = f"{self.base_url}/getChat"
            response = requests.post(url, json={"chat_id": username}, timeout=30)
            if response.status_code != 200:
                logger.info(
                    "[%s] Telegram public chat lookup did not resolve %s: %s",
                    trace_id,
                    username,
                    response.text,
                )
                return None

            body = response.json()
            chat = body.get("result", {}) if isinstance(body, dict) else {}
            chat_id = chat.get("id")
            if chat_id is None:
                return None
            return str(chat_id)
        except Exception as exc:
            logger.warning(
                "[%s] Telegram public chat lookup failed for %s: %s",
                trace_id,
                username,
                exc,
            )
            return None

    def send_message(self, to_chat_id: str, message: str, trace_id: str, gateway_auth: str = None) -> Dict[str, Any]:
        """Send a message via Telegram Bot API."""
        try:
            try:
                require_gateway_invocation(
                    gateway_auth=gateway_auth,
                    trace_id=trace_id,
                    platform="telegram",
                    action="send_message",
                )
            except GatewayAuthError as e:
                return {
                    "status": "error",
                    "error": f"unauthorized: {str(e)}",
                    "trace_id": trace_id,
                    "timestamp": datetime.utcnow().isoformat(),
                    "platform": "telegram",
                }

            force_sim = os.getenv("EXECUTION_SIMULATION", "").lower() in {"1", "true", "yes"}
            if force_sim or not self.bot_token:
                # Simulation mode — token not configured yet
                logger.info(f"[{trace_id}] Telegram simulation: sending to {to_chat_id}")
                return {
                    "status": "success",
                    "to": to_chat_id,
                    "message": message,
                    "method": "telegram_simulation",
                    "trace_id": trace_id,
                    "timestamp": datetime.utcnow().isoformat(),
                    "platform": "telegram",
                    "note": "Simulation mode — set TELEGRAM_BOT_TOKEN for live execution"
                }

            url = f"{self.base_url}/sendMessage"
            data = {
                "chat_id": to_chat_id,
                "text": message,
                "parse_mode": "HTML"
            }

            logger.info(f"[{trace_id}] Sending Telegram message to {to_chat_id}")
            logger.debug(f"[{trace_id}] Telegram request URL: {url}")
            response = requests.post(url, json=data, timeout=30)

            if response.status_code == 200:
                result = response.json()
                return {
                    "status": "success",
                    "message_id": result.get("result", {}).get("message_id"),
                    "to": to_chat_id,
                    "message": message,
                    "method": "telegram_bot_api",
                    "trace_id": trace_id,
                    "timestamp": datetime.utcnow().isoformat(),
                    "platform": "telegram"
                }
            else:
                try:
                    body = response.json()
                    error_detail = body.get("description", body)
                except Exception:
                    error_detail = response.text

                logger.error(
                    f"[{trace_id}] Telegram API error: {response.status_code} - {error_detail} "
                    f"(chat_id={to_chat_id})"
                )
                return {
                    "status": "error",
                    "error": f"Telegram API error: {response.status_code} - {error_detail}",
                    "chat_id": to_chat_id,
                    "trace_id": trace_id,
                    "timestamp": datetime.utcnow().isoformat()
                }

        except Exception as e:
            logger.error(f"[{trace_id}] Telegram execution failed: {e}")
            return {
                "status": "error",
                "error": str(e),
                "trace_id": trace_id,
                "timestamp": datetime.utcnow().isoformat()
            }

    def receive_webhook(self, webhook_data: Dict) -> Dict[str, Any]:
        """Parse incoming Telegram webhook update."""
        try:
            message = webhook_data.get("message", {})
            chat = message.get("chat", {})
            sender = message.get("from", {})

            return {
                "status": "received",
                "chat_id": str(chat.get("id", "")),
                "sender_id": str(sender.get("id", "")),
                "sender_name": sender.get("first_name", "") + " " + sender.get("last_name", ""),
                "username": sender.get("username", ""),
                "message": message.get("text", ""),
                "message_id": message.get("message_id"),
                "timestamp": datetime.utcnow().isoformat(),
                "platform": "telegram"
            }
        except Exception as e:
            logger.error(f"Telegram webhook parsing failed: {e}")
            return {
                "status": "error",
                "error": str(e),
                "timestamp": datetime.utcnow().isoformat()
            }

    def set_webhook(self, webhook_url: str) -> Dict[str, Any]:
        """Register webhook URL with Telegram."""
        if not self.bot_token:
            return {"status": "error", "error": "Bot token not configured"}

        try:
            url = f"{self.base_url}/setWebhook"
            response = requests.post(url, json={"url": webhook_url}, timeout=30)
            result = response.json()
            return {
                "status": "success" if result.get("ok") else "error",
                "result": result,
                "timestamp": datetime.utcnow().isoformat()
            }
        except Exception as e:
            return {"status": "error", "error": str(e)}

    def send_user_message(self, user_id: str, recipient: str, message: str, trace_id: str = "auto") -> Dict[str, Any]:
        """
        Send a Telegram message directly from the user's connected MTProto session
        stored encrypted in ConnectedAccountService. Falls back to Bot API if no
        personal MTProto session is connected.
        """
        import asyncio
        from app.services.connected_account_service import connected_account_service

        conn = connected_account_service.get_user_connection(user_id, "telegram", include_decrypted_tokens=True)
        session_string = conn.get("access_token") if conn and conn.get("status") in ("connected", "active") else None

        if session_string:
            api_id_raw = (os.getenv("TELEGRAM_API_ID") or "").strip()
            api_hash = (os.getenv("TELEGRAM_API_HASH") or "").strip()
            if not api_id_raw or not api_hash:
                return {
                    "status": "error",
                    "error_code": "TELEGRAM_CONFIG_MISSING",
                    "error": "Server TELEGRAM_API_ID / TELEGRAM_API_HASH not configured.",
                    "platform": "telegram",
                    "trace_id": trace_id,
                    "timestamp": datetime.utcnow().isoformat(),
                }
            try:
                api_id = int(api_id_raw)
            except ValueError:
                return {
                    "status": "error",
                    "error_code": "TELEGRAM_CONFIG_INVALID",
                    "error": "Invalid TELEGRAM_API_ID.",
                    "platform": "telegram",
                    "trace_id": trace_id,
                    "timestamp": datetime.utcnow().isoformat(),
                }

            async def _send_mtproto():
                from telethon import TelegramClient
                from telethon.sessions import StringSession

                client = TelegramClient(StringSession(session_string), api_id, api_hash)
                await client.connect()
                try:
                    if not await client.is_user_authorized():
                        return {
                            "status": "error",
                            "error_code": "TELEGRAM_SESSION_EXPIRED",
                            "error": "Telegram session expired. Please reconnect Telegram in Service Connections.",
                            "platform": "telegram",
                            "trace_id": trace_id,
                            "timestamp": datetime.utcnow().isoformat(),
                        }
                    target = str(recipient or "").strip()
                    sent = await client.send_message(target, message)
                    return {
                        "status": "success",
                        "message_id": str(getattr(sent, "id", "")),
                        "to": target,
                        "recipient": target,
                        "message": message,
                        "method": "telegram_mtproto",
                        "sender_account": conn.get("email") or "Telegram User",
                        "platform": "telegram",
                        "trace_id": trace_id,
                        "timestamp": datetime.utcnow().isoformat(),
                    }
                finally:
                    await client.disconnect()

            try:
                try:
                    loop = asyncio.get_running_loop()
                except RuntimeError:
                    loop = None

                if loop and loop.is_running():
                    import concurrent.futures
                    with concurrent.futures.ThreadPoolExecutor(max_workers=1) as pool:
                        return pool.submit(lambda: asyncio.run(_send_mtproto())).result(timeout=25)
                else:
                    return asyncio.run(_send_mtproto())
            except ImportError:
                return {
                    "status": "error",
                    "error_code": "TELETHON_NOT_INSTALLED",
                    "error": "Telethon library is not installed on the server.",
                    "platform": "telegram",
                    "trace_id": trace_id,
                    "timestamp": datetime.utcnow().isoformat(),
                }
            except Exception as exc:
                logger.error("[%s] Telegram MTProto send failed for user=%s: %s", trace_id, user_id, exc)
                return {
                    "status": "error",
                    "error_code": "TELEGRAM_SEND_FAILED",
                    "error": str(exc),
                    "platform": "telegram",
                    "trace_id": trace_id,
                    "timestamp": datetime.utcnow().isoformat(),
                }

        # Fallback: Bot API if configured
        if self.bot_token:
            chat_id = self.resolve_public_chat_id(recipient, trace_id) or recipient
            url = f"{self.base_url}/sendMessage"
            try:
                res = requests.post(url, json={"chat_id": chat_id, "text": message}, timeout=15)
                if res.status_code == 200:
                    body = res.json()
                    return {
                        "status": "success",
                        "message_id": str(body.get("result", {}).get("message_id", "")),
                        "to": recipient,
                        "recipient": recipient,
                        "message": message,
                        "method": "telegram_bot_api",
                        "platform": "telegram",
                        "trace_id": trace_id,
                        "timestamp": datetime.utcnow().isoformat(),
                    }
                return {
                    "status": "error",
                    "error_code": "TELEGRAM_BOT_FAILED",
                    "error": f"Telegram Bot API error ({res.status_code}): {res.text}",
                    "platform": "telegram",
                    "trace_id": trace_id,
                    "timestamp": datetime.utcnow().isoformat(),
                }
            except Exception as exc:
                return {
                    "status": "error",
                    "error": str(exc),
                    "platform": "telegram",
                    "trace_id": trace_id,
                    "timestamp": datetime.utcnow().isoformat(),
                }

        return {
            "status": "error",
            "error_code": "TELEGRAM_NOT_CONNECTED",
            "error": "Telegram is not connected. Please connect your Telegram account via Phone + OTP in Service Connections.",
            "platform": "telegram",
            "trace_id": trace_id,
            "timestamp": datetime.utcnow().isoformat(),
        }
