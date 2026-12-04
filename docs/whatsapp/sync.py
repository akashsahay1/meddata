#!/usr/bin/env python3
"""Exports only the Medikabiz group (MedikaBiz Dev - Akash Sir) from the Mac WhatsApp app into group.txt.

Read-only on WhatsApp's database. Run: python3 docs/whatsapp/sync.py
group.txt is gitignored: it holds private messages and phone numbers.
"""
import os
import sqlite3
from datetime import datetime, timedelta, timezone

GROUP = "MedikaBiz Dev - Akash Sir"
ROOT = os.path.expanduser("~/Library/Group Containers/group.net.whatsapp.WhatsApp.shared")
HERE = os.path.dirname(os.path.abspath(__file__))
IST = timezone(timedelta(hours=5, minutes=30))
KINDS = {1: "image", 2: "video", 3: "audio", 4: "contact", 5: "location", 7: "link", 8: "document", 14: "deleted", 15: "sticker"}

db = sqlite3.connect(f"file:{ROOT}/ChatStorage.sqlite?mode=ro", uri=True)
rows = db.execute("""
    -- Contact name, else the sender's WhatsApp profile name: for members not
    -- in contacts ZFIRSTNAME holds a code like "+GLzl39cG".
    select m.ZMESSAGEDATE, m.ZISFROMME, coalesce(nullif(g.ZCONTACTNAME, ''), nullif(p.ZPUSHNAME, ''), nullif(g.ZFIRSTNAME, ''), g.ZMEMBERJID, '?'),
           m.ZMESSAGETYPE, m.ZTEXT, i.ZMEDIALOCALPATH, i.ZTITLE
    from ZWAMESSAGE m
    join ZWACHATSESSION s on s.Z_PK = m.ZCHATSESSION
    left join ZWAGROUPMEMBER g on g.Z_PK = m.ZGROUPMEMBER
    left join ZWAMEDIAITEM i on i.Z_PK = m.ZMEDIAITEM
    left join ZWAPROFILEPUSHNAME p on p.ZJID = g.ZMEMBERJID
    where s.ZPARTNERNAME = ?
    order by m.ZMESSAGEDATE
""", (GROUP,)).fetchall()

lines, media = [], 0
for date, mine, who, kind, text, path, title in rows:
    when = (datetime(2001, 1, 1, tzinfo=timezone.utc) + timedelta(seconds=date)).astimezone(IST)
    body = (text or "").strip()
    if kind in KINDS and kind != 0:
        label = f"[{KINDS[kind]}{': ' + title if title else ''}{' -> ' + os.path.join(ROOT, 'Message', path) if path else ''}]"
        media += 1 if path else 0
        body = f"{label} {body}".strip()
    if not body:
        continue
    lines.append(f"{when:%Y-%m-%d %H:%M} {'Akash' if mine else who}: {body}")

with open(os.path.join(HERE, "group.txt"), "w", encoding="utf-8") as f:
    f.write("\n".join(lines) + "\n")
print(f"{len(lines)} messages, {media} media files, last: {lines[-1][:16]}")
