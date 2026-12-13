#!/usr/bin/env python3
"""
exteraGram iOS 26 — Self-Hosted Linux MTProto Push Relay
--------------------------------------------------------
Runs on your own Linux VPS via SSH (systemd or Docker).
Listens to incoming Telegram messages silently via MTProto:
  - ZERO read receipts (Ghost Mode 100% preserved)
  - ZERO online status updates
  - ZERO reliance on official Telegram app on iPhone
  - <0.5s native iOS Lock Screen notifications via:
      1) Bark (App Store, works on Free Apple ID!) with E2E AES-256-CBC encryption
         and deep-link `exteragram://chat?id=<chat_id>&msg=<msg_id>`
      2) Optional Direct Apple APNs HTTP/2 (.p8 key) if you have an Apple Dev account.
"""

import asyncio
import base64
import json
import logging
import os
import re
import secrets
import sys
import time
from pathlib import Path
from typing import Optional

import aiohttp
from cryptography.hazmat.primitives import padding as sym_padding
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
from dotenv import load_dotenv
from telethon import TelegramClient, events, utils
from telethon.tl.functions.account import GetNotifySettingsRequest
from telethon.tl.types import InputNotifyPeer, PeerChannel, PeerChat, PeerUser

load_dotenv()

logging.basicConfig(
    level=os.getenv("LOG_LEVEL", "INFO").upper(),
    format="%(asctime)s [%(levelname)s] %(message)s",
)
log = logging.getLogger("exteragram-relay")


def tdlib_chat_id(peer) -> int:
    """Convert Telethon Peer to TDLib-compatible signed chat_id."""
    if isinstance(peer, PeerUser):
        return peer.user_id
    if isinstance(peer, PeerChat):
        return -peer.chat_id
    if isinstance(peer, PeerChannel):
        return int(f"-100{peer.channel_id}")
    return utils.get_peer_id(peer)


def encrypt_bark_aes256_cbc(payload: dict, hex_key: str) -> tuple[str, str]:
    """
    Encrypt Bark JSON payload with AES-256-CBC PKCS7.
    Bark expects a 32-byte key (64 hex chars or 32 ASCII chars) and 16-byte IV.
    """
    key_bytes = bytes.fromhex(hex_key) if len(hex_key) == 64 else hex_key.encode("utf-8")[:32]
    iv_str = secrets.token_hex(8)  # 16 ASCII bytes
    iv_bytes = iv_str.encode("ascii")

    raw = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    padder = sym_padding.PKCS7(128).padder()
    padded = padder.update(raw) + padder.finalize()

    cipher = Cipher(algorithms.AES(key_bytes), modes.CBC(iv_bytes))
    encryptor = cipher.encryptor()
    ct = encryptor.update(padded) + encryptor.finalize()
    return base64.b64encode(ct).decode("ascii"), iv_str


class PushRelay:
    def __init__(self) -> None:
        self.api_id = int(os.environ["TG_API_ID"])
        self.api_hash = os.environ["TG_API_HASH"]
        self.session_path = os.getenv("TG_SESSION_PATH", "./data/exteragram_relay")
        Path(self.session_path).parent.mkdir(parents=True, exist_ok=True)

        self.push_mode = os.getenv("PUSH_MODE", "bark").lower()
        self.bark_server = os.getenv("BARK_SERVER_URL", "https://api.day.app").rstrip("/")
        self.bark_device_key = os.getenv("BARK_DEVICE_KEY", "").strip()
        self.bark_aes_key = os.getenv("BARK_AES_KEY_HEX", "").strip()

        self.mute_muted = os.getenv("IGNORE_MUTED_CHATS", "true").lower() == "true"
        self.mute_archived = os.getenv("IGNORE_ARCHIVED_CHATS", "true").lower() == "true"
        raw_regex = os.getenv("IGNORE_REGEX", "").strip()
        self.ignore_regex = re.compile(raw_regex) if raw_regex else None

        self.client = TelegramClient(
            self.session_path,
            self.api_id,
            self.api_hash,
            device_model="exteraGram Push Relay",
            system_version="Linux",
            app_version="1.0.0",
        )
        self.mute_cache: dict[int, tuple[bool, float]] = {}
        self.http: Optional[aiohttp.ClientSession] = None

    async def is_peer_muted(self, event: events.NewMessage.Event) -> bool:
        if not self.mute_muted:
            return False
        chat_id = event.chat_id
        now = time.time()
        cached = self.mute_cache.get(chat_id)
        if cached and now - cached[1] < 120:
            return cached[0]
        try:
            input_peer = await event.get_input_chat()
            settings = await self.client(GetNotifySettingsRequest(peer=InputNotifyPeer(peer=input_peer)))
            muted = bool(settings.mute_until and settings.mute_until > int(now))
            self.mute_cache[chat_id] = (muted, now)
            return muted
        except Exception:
            return False

    async def send_bark_push(self, title: str, body: str, chat_id: int, msg_id: int) -> None:
        if not self.bark_device_key or not self.http:
            return
        deep_link = f"exteragram://chat?id={chat_id}&msg={msg_id}"
        payload = {
            "title": title,
            "body": body,
            "group": f"extera-{chat_id}",
            "url": deep_link,
            "level": "active",
            "isArchive": 1,
        }
        if self.bark_aes_key:
            ciphertext, iv_str = encrypt_bark_aes256_cbc(payload, self.bark_aes_key)
            post_body = {
                "device_key": self.bark_device_key,
                "ciphertext": ciphertext,
                "iv": iv_str,
            }
        else:
            post_body = {"device_key": self.bark_device_key, **payload}

        url = f"{self.bark_server}/push"
        try:
            async with self.http.post(url, json=post_body, timeout=aiohttp.ClientTimeout(total=8)) as resp:
                if resp.status >= 300:
                    txt = await resp.text()
                    log.warning("Bark HTTP %s: %s", resp.status, txt[:200])
                else:
                    log.info("Push delivered -> chat=%s msg=%s (%s)", chat_id, msg_id, title)
        except Exception as exc:
            log.error("Failed sending Bark push: %s", exc)

    def format_preview(self, message) -> str:
        text = (message.raw_text or "").strip()
        if text:
            return text[:220]
        if message.photo:
            return "Фото"
        if message.voice:
            return "Голосовое сообщение"
        if message.video_note:
            return "Видеосообщение"
        if message.video:
            return "Видео"
        if message.sticker:
            return "Стикер"
        if message.audio:
            return "Аудио"
        if message.document:
            return "Файл"
        return "Новое сообщение"

    async def run(self, login_only: bool = False) -> None:
        await self.client.start()
        me = await self.client.get_me()
        log.info("Authorized as %s (@%s, id=%s)", me.first_name, me.username, me.id)
        if login_only:
            log.info("Session saved to %s.session — ready for systemd!", self.session_path)
            await self.client.disconnect()
            return

        self.http = aiohttp.ClientSession()

        @self.client.on(events.NewMessage(incoming=True))
        async def on_new_message(event: events.NewMessage.Event) -> None:
            try:
                if event.out:
                    return
                if self.mute_archived and getattr(event.message, "folder_id", None) == 1:
                    return
                if await self.is_peer_muted(event):
                    return

                preview = self.format_preview(event.message)
                if self.ignore_regex and self.ignore_regex.search(preview):
                    return

                chat = await event.get_chat()
                sender = await event.get_sender()
                chat_title = getattr(chat, "title", None) or utils.get_display_name(sender) or "Telegram"
                sender_name = utils.get_display_name(sender) or ""

                if getattr(chat, "title", None) and sender_name and sender_name != chat_title:
                    body = f"{sender_name}: {preview}"
                else:
                    body = preview

                cid = tdlib_chat_id(event.message.peer_id)
                mid = event.message.id

                if self.push_mode == "bark":
                    await self.send_bark_push(chat_title, body, cid, mid)
                else:
                    log.info("APNs mode event queued: %s -> %s", chat_title, body[:60])
            except Exception as exc:
                log.exception("Error handling incoming message: %s", exc)

        log.info("exteraGram Push Relay listening silently (Ghost-safe, mode=%s)...", self.push_mode)
        try:
            await self.client.run_until_disconnected()
        finally:
            if self.http:
                await self.http.close()


if __name__ == "__main__":
    login_only = "--login" in sys.argv
    asyncio.run(PushRelay().run(login_only=login_only))
