"""Copy instances from one open Studio place to another through StudioMCP (no HTTP): serialize + zstd + base64 in the
source (kept in _G), read it out in 50k chunks, append them in the target's _G, then decode and parent them there.
usage: python copy_kit.py <SourcePlace> <TargetPlace>   (items below: name -> source path, target parent)"""
import json, os, subprocess, sys, glob

SRC, DST = sys.argv[1], sys.argv[2]
# optional 3rd arg: items as "name=sourceExpr>targetParentExpr;..." (default = the World 2 game kit below)
ITEMS = [  # (name, source expression, target parent expression)
    ("Compactor", "workspace.Map.Compactor", "workspace"),
    ("Shop", "workspace.Map.Shop", "workspace"),
    ("Crew", "workspace.Map.Crew", "workspace"),
    ("WorldPortal", "workspace.WorldPortal", "workspace"),
    ("ETBAssets", "game.ServerStorage.ETBAssets", "game.ServerStorage"),
    ("Remotes", "game.ReplicatedStorage.Remotes", "game.ReplicatedStorage"),
    ("ToolModels", "game.ReplicatedStorage.ToolModels", "game.ReplicatedStorage"),
    ("GameUI", "game.StarterGui.GameUI", "game.StarterGui"),
]
if len(sys.argv) > 3:
    ITEMS = [(x.split("=")[0], x.split("=")[1].split(">")[0], x.split(">")[1]) for x in sys.argv[3].split(";") if x]
vers = sorted(glob.glob(os.path.expandvars(r"%LOCALAPPDATA%\Roblox\Versions\*\StudioMCP.exe")), key=os.path.getmtime, reverse=True)
p = subprocess.Popen([vers[0], "--stdio"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, encoding="utf-8")
n = [10]


def call(name, args):
    n[0] += 1
    p.stdin.write(json.dumps({"jsonrpc": "2.0", "id": n[0], "method": "tools/call", "params": {"name": name, "arguments": args}}) + "\n")
    p.stdin.flush()
    while True:
        m = json.loads(p.stdout.readline())
        if m.get("id") == n[0]:
            return "".join(c.get("text", "") for c in m.get("result", {}).get("content", []))


p.stdin.write(json.dumps({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "etb", "version": "1"}}}) + "\n")
p.stdin.flush(); p.stdout.readline()
p.stdin.write(json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n"); p.stdin.flush()
studios = json.loads(call("list_roblox_studios", {}))["studios"]
sid = {s["name"].split(" (")[0]: s["id"] for s in studios}
run = lambda place, code: call("execute_luau", {"code": code, "datamodel_type": "Edit", "studio_id": sid[place]})

CH = 50000
for name, src, dst in ITEMS:
    ln = run(SRC, f'''
local Ser, ES = game:GetService("SerializationService"), game:GetService("EncodingService")
local b = Ser:SerializeInstancesAsync({{{src}}})
_G.KIT = buffer.tostring(ES:Base64Encode(ES:CompressBuffer(b, Enum.CompressionAlgorithm.Zstd, 9)))
return #_G.KIT''').strip()
    total = int(ln.split()[-1])
    run(DST, "_G.KIT = {} return 0")
    for i in range(0, total, CH):
        chunk = run(SRC, f"return _G.KIT:sub({i + 1}, {i + CH})")
        assert len(chunk) == min(CH, total - i), (name, i, len(chunk), chunk[:200])
        run(DST, f'table.insert(_G.KIT, "{chunk}") return #_G.KIT')
    res = run(DST, f'''
local Ser, ES = game:GetService("SerializationService"), game:GetService("EncodingService")
local s = table.concat(_G.KIT); _G.KIT = nil
if #s ~= {total} then return "LEN MISMATCH " .. #s end
local b = ES:DecompressBuffer(ES:Base64Decode(buffer.fromstring(s)), Enum.CompressionAlgorithm.Zstd)
local list = Ser:DeserializeInstancesAsync(b)
local parent = {dst}
local old = parent:FindFirstChild("{name}")
if old then old:Destroy() end
for _, inst in list do inst.Parent = parent end
return "OK {name} " .. #list''')
    print(name, total, res.strip())
run(SRC, "_G.KIT = nil return 0")
p.kill()
