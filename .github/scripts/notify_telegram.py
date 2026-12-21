#!/usr/bin/env python3
"""Send a short text message to the Telegram group (build failure notice)."""
import asyncio
import os
import sys

from send_to_telegram import resolve_chat


async def main_async(text: str) -> int:
    from telethon import TelegramClient
    from telethon.sessions import StringSession

    client = TelegramClient(
        StringSession(os.environ["TELEGRAM_SESSION"]),
        int(os.environ["TELEGRAM_API_ID"]),
        os.environ["TELEGRAM_API_HASH"],
    )
    await client.connect()
    try:
        if not await client.is_user_authorized():
            print("session not authorized")
            return 1
        target = await resolve_chat(
            client, os.environ.get("TELEGRAM_CHAT_ID") or "me")
        await client.send_message(target, text[:1000])
        print("notified")
        return 0
    finally:
        await client.disconnect()


if __name__ == "__main__":
    sys.exit(asyncio.run(main_async(sys.argv[1] if len(sys.argv) > 1 else "")))
