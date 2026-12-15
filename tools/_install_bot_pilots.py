# -*- coding: utf-8 -*-
"""Install BotPilots + BotRace into a place XML; remove legacy Bots. Does not touch other scripts."""
from __future__ import annotations

import re
import shutil
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
UPLOADS = Path(
    r"C:\Users\glebo\AppData\Local\Cursor\AgentStores"
    r"\cursor_agent_stores\bc-04d95460-4a09-4a7e-9c65-0493b9fc0b05\files\uploads"
)
SRC_SERVER = ROOT / "src" / "server" / "BotPilots.lua"
SRC_CLIENT = ROOT / "src" / "client" / "BotRace.lua"
PLACE = ROOT / "ПоследнийРейс_v1299.rbxlx"


def new_ids() -> tuple[str, str, str]:
    u = uuid.uuid4()
    referent = "RBX" + u.hex.upper()
    unique = u.hex
    guid = "{" + str(u).upper() + "}"
    return referent, unique, guid


def cdata_source(text: str) -> str:
    if "]]>" in text:
        raise SystemExit("source contains ]]> — cannot wrap in CDATA")
    # keep original newlines; Studio accepts LF
    return f"<![CDATA[{text}]]>"


def make_script(cls: str, name: str, source: str) -> str:
    referent, unique, guid = new_ids()
    disabled = (
        '<bool name="Disabled">false</bool>'
        '<Content name="LinkedSource"><null /></Content>'
        '<token name="RunContext">0</token>'
        if cls in ("Script", "LocalScript")
        else ""
    )
    return (
        f'<Item class="{cls}" referent="{referent}">'
        f"<Properties>"
        f'<ProtectedString name="Source">{cdata_source(source)}</ProtectedString>'
        f"{disabled}"
        f'<string name="ScriptGuid">{guid}</string>'
        f'<BinaryString name="AttributesSerialize" />'
        f'<SecurityCapabilities name="Capabilities">0</SecurityCapabilities>'
        f'<bool name="DefinesCapabilities">false</bool>'
        f'<UniqueId name="HistoryId">00000000000000000000000000000000</UniqueId>'
        f'<string name="Name">{name}</string>'
        f'<BinaryString name="SerializedOverrides" />'
        f'<int64 name="SourceAssetId">-1</int64>'
        f'<SharedString name="Tags">yuZpQdnvvUBOTYh1jqZ2cA==</SharedString>'
        f'<UniqueId name="UniqueId">{unique}</UniqueId>'
        f"</Properties>"
        f"</Item>"
    )


def remove_named_scripts(xml: str, names: set[str]) -> tuple[str, list[str]]:
    """Remove Script/LocalScript/ModuleScript Items whose Name is in names."""
    removed: list[str] = []
    # Match Item ... </Item> for scripts; Name can appear after Source (large),
    # so find Name first then expand to enclosing Item.
    pattern = re.compile(
        r'<Item class="(?:Script|LocalScript|ModuleScript)" referent="[^"]*">',
        re.MULTILINE,
    )

    def find_item_end(s: str, start: int) -> int:
        """Return index just past matching </Item> for Item starting at start."""
        i = start
        depth = 0
        while True:
            next_open = s.find("<Item ", i)
            next_close = s.find("</Item>", i)
            if next_close < 0:
                raise SystemExit("unbalanced Item while removing script")
            if next_open >= 0 and next_open < next_close:
                depth += 1
                i = next_open + 5
                continue
            depth -= 1
            i = next_close + len("</Item>")
            if depth == 0:
                return i

    out = []
    pos = 0
    for m in pattern.finditer(xml):
        start = m.start()
        end = find_item_end(xml, start)
        chunk = xml[start:end]
        nm = re.search(r'<string name="Name">([^<]+)</string>', chunk)
        name = nm.group(1) if nm else ""
        if name in names:
            out.append(xml[pos:start])
            removed.append(name)
            pos = end
            # eat following whitespace/newline
            while pos < len(xml) and xml[pos] in "\r\n\t ":
                # keep one newline structure simple: skip pure whitespace between items
                if xml[pos] == "\n" and (pos + 1 >= len(xml) or xml[pos + 1] not in "\r\n\t "):
                    pos += 1
                    break
                pos += 1
    out.append(xml[pos:])
    return "".join(out), removed


def ensure_child(xml: str, parent_class: str, parent_name: str, child_name: str, child_xml: str) -> tuple[str, str]:
    """Insert child_xml under parent if child_name not already present under that parent."""
    # Already installed anywhere with that exact Name as Script/LocalScript?
    if re.search(
        rf'<Item class="(?:Script|LocalScript)" referent="[^"]*">[\s\S]*?<string name="Name">{re.escape(child_name)}</string>',
        xml,
    ):
        return xml, "already present"

    # Find parent Item by class + Name, then insert before its closing </Item>
    # Parent Name appears early in Properties (small containers).
    parent_pat = re.compile(
        rf'<Item class="{re.escape(parent_class)}" referent="[^"]*">\s*'
        rf"<Properties>[\s\S]*?<string name=\"Name\">{re.escape(parent_name)}</string>",
        re.MULTILINE,
    )
    m = parent_pat.search(xml)
    if not m:
        raise SystemExit(f"parent not found: {parent_class}/{parent_name}")

    # Walk from parent start to its matching close (depth of Items)
    start = m.start()
    i = start
    depth = 0
    close_at = None
    while True:
        next_open = xml.find("<Item ", i)
        next_close = xml.find("</Item>", i)
        if next_close < 0:
            raise SystemExit(f"no close for {parent_name}")
        if next_open >= 0 and next_open < next_close:
            depth += 1
            i = next_open + 5
            continue
        depth -= 1
        if depth == 0:
            close_at = next_close
            break
        i = next_close + len("</Item>")

    assert close_at is not None
    insert = "\n\t\t" + child_xml + "\n\t"
    return xml[:close_at] + insert + xml[close_at:], "added"


def copy_sources() -> None:
    """Prefer existing src copies; otherwise copy from Project uploads as-is."""
    SRC_SERVER.parent.mkdir(parents=True, exist_ok=True)
    SRC_CLIENT.parent.mkdir(parents=True, exist_ok=True)
    if SRC_SERVER.exists() and SRC_CLIENT.exists():
        print("using existing", SRC_SERVER)
        print("using existing", SRC_CLIENT)
        return
    src_bot = UPLOADS / "BotPilots.server.lua"
    src_race = UPLOADS / "BotRace.client.lua"
    if not src_bot.exists() or not src_race.exists():
        raise SystemExit(f"uploads missing under {UPLOADS}")
    shutil.copy2(src_bot, SRC_SERVER)
    shutil.copy2(src_race, SRC_CLIENT)
    print("copied", SRC_SERVER)
    print("copied", SRC_CLIENT)


def main() -> None:
    copy_sources()
    bot_src = SRC_SERVER.read_text(encoding="utf-8")
    race_src = SRC_CLIENT.read_text(encoding="utf-8")
    if not PLACE.exists():
        raise SystemExit(f"missing place {PLACE}")

    bak = PLACE.with_suffix(PLACE.suffix + ".bots_bak")
    shutil.copy2(PLACE, bak)
    print("bak →", bak.name)

    xml = PLACE.read_text(encoding="utf-8")
    xml, removed = remove_named_scripts(xml, {"Bots", "BotPilots", "BotRace"})
    if removed:
        print("removed existing:", ", ".join(removed))
    else:
        print("no existing Bots/BotPilots/BotRace to remove")

    bot_item = make_script("Script", "BotPilots", bot_src)
    race_item = make_script("LocalScript", "BotRace", race_src)

    xml, st1 = ensure_child(xml, "ServerScriptService", "ServerScriptService", "BotPilots", bot_item)
    print("BotPilots:", st1)
    xml, st2 = ensure_child(xml, "StarterPlayerScripts", "StarterPlayerScripts", "BotRace", race_item)
    print("BotRace:", st2)

    PLACE.write_text(xml, encoding="utf-8")
    print("wrote", PLACE, "bytes", PLACE.stat().st_size)

    # verify
    data = PLACE.read_bytes()
    for name in (b"BotPilots", b"BotRace", b"Bots"):
        pat = b'<string name="Name">' + name + b"</string>"
        print(name.decode(), "Name hits:", data.count(pat))


if __name__ == "__main__":
    main()
