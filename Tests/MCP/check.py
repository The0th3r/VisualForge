import base64
import json
from pathlib import Path
import struct
import subprocess
import sys
import zlib

root = Path(sys.argv[1])
# Replace only the endpoint in a disposable copy of the adapter.
script = Path("scripts/visualforge_mcp.py").read_text()
script = script.replace('Path.home() / "Library/Application Support/Visual Forge/MCP/app.sock"', 'Path(sys.argv[1]) / "app.sock"')
child = subprocess.Popen([sys.executable, "-I", "-c", script, str(root)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)


def rpc(method, **params):
    print(json.dumps(dict(jsonrpc="2.0", method=method, params=params, id=1)), file=child.stdin, flush=True)
    return json.loads(child.stdout.readline())["result"]


def call(tool, error=False, **args):
    result = rpc("tools/call", name=tool, arguments=args)
    assert result["isError"] == error, result
    return json.loads(result["content"][0]["text"])


assert rpc("initialize", protocolVersion="2025-11-25")["capabilities"] == {"tools": {}}
print('{"jsonrpc":"2.0","method":"notifications/initialized"}', file=child.stdin, flush=True)
assert len(rpc("tools/list")["tools"]) == 9
assert not call("list_characters")["characters"]
uid = call("create_character", name="Test", concept="Ranger")["id"]
call("update_character", id=uid, head="Brown eyes", hair="Dark curls", body="Long legs")
assert call("get_character", id=uid)["identity"]["concept"] == "Ranger"
call("create_character", name="Test", error=True)
call("update_character", id=uid, apiKey="ignored", error=True)
portrait = call("prepare_generation", id=uid, step="Portrait")["prompt"]
assert "Brown eyes" in portrait and "Dark curls" in portrait and "Long legs" not in portrait
call("prepare_generation", id=uid, step="Avatar", error=True)
call("generate_image", id=uid, step="Portrait", error=True)
call("export_marinara", id=uid, image="missing", owner="persona", target="dummy", error=True)
card = root / "test.json"
card.write_text(json.dumps({"data": {"name": "First", "summary": "Pilot", "system_prompt": "ignored"}}))
assert call("import_card", path=str(card))["concept"] == "Pilot"


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))


png = root / "test.png"
png.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"tEXt", b"chara\0" + base64.b64encode(card.read_bytes())) + chunk(b"IEND", b""))
assert call("import_card", path=str(png), name="Second", wardrobe="Blue")["wardrobe"] == "Blue"
child.stdin.close()
assert child.wait() == 0
