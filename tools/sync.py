"""Generate a Luau snippet that pushes every script in src/ into Roblox Studio.

src/<Service>/<path>/<Name>.server.luau -> Script
src/<Service>/<path>/<Name>.client.luau -> LocalScript
src/<Service>/<path>/<Name>.luau        -> ModuleScript
StarterPlayerScripts maps to StarterPlayer.StarterPlayerScripts.
Usage: python tools/sync.py [game|lobby|world2|world3] > out.luau  (then run it with execute_luau)
  game  (default) = everything in src/            -> place "Game"
  lobby           = everything in lobby/ + the shared Config, Data, Outfit modules, AdminClient and the LoadingScreen from src/
                    -> the start place ERASETHEBOARD (the lobby)
"""
import os, pathlib, sys

BASE = pathlib.Path(__file__).resolve().parent.parent
TARGET = sys.argv[1] if len(sys.argv) > 1 else "game"
W2 = [
    "ReplicatedStorage/Shared/Config.luau", "ReplicatedStorage/Shared/Raster.luau", "ReplicatedStorage/Shared/Curse.luau", "ReplicatedStorage/Shared/StrokeFont.luau",
    "ReplicatedStorage/Shared/Sounds.luau", "ReplicatedStorage/Shared/RexRig.luau",
    "ServerScriptService/Core/Data.luau", "ServerScriptService/Core/Outfit.luau", "ServerScriptService/Core/Staff.luau", "ServerScriptService/Core/AdminSave.luau",
    "ServerScriptService/BoardServer.server.luau", "ServerScriptService/CompactorServer.server.luau",
    "ServerScriptService/PlayerServer.server.luau", "ServerScriptService/ToolServer.server.luau",
    "ServerScriptService/AdminServer.server.luau", "ServerScriptService/TravelServer.server.luau",
    "ServerScriptService/ShopServer.server.luau", "ServerScriptService/DroneServer.server.luau",
    "ServerScriptService/CartServer.server.luau", "ServerScriptService/RebirthServer.server.luau",
    "ServerScriptService/ClassServer.server.luau", "ServerScriptService/CosmeticServer.server.luau",
    "ServerScriptService/MagicServer.server.luau", "StarterPlayerScripts/MagicEraserClient.client.luau",
    "StarterPlayerScripts/CartClient.client.luau", "StarterPlayerScripts/RebirthClient.client.luau",
    "StarterPlayerScripts/BoardRenderClient.client.luau", "StarterPlayerScripts/EraserClient.client.luau",
    "StarterPlayerScripts/HUDClient.client.luau", "StarterPlayerScripts/BoardCleanClient.client.luau",
    "StarterPlayerScripts/CurseFXClient.client.luau", "StarterPlayerScripts/JetpackClient.client.luau",
    "StarterPlayerScripts/AdminClient.client.luau", "StarterPlayerScripts/SoundClient.client.luau",
    "StarterPlayerScripts/OutfitMotionClient.client.luau", "StarterPlayerScripts/TravelClient.client.luau",
    "StarterPlayerScripts/PortalClient.client.luau", "StarterPlayerScripts/ShopClient.client.luau",
    "StarterPlayerScripts/ClassClient.client.luau", "StarterPlayerScripts/ClassFXClient.client.luau",
    "StarterPlayerScripts/CosmeticClient.client.luau",
    "ServerScriptService/SettingsServer.server.luau", "StarterPlayerScripts/SettingsClient.client.luau",
    "StarterPlayerScripts/BossClient.client.luau",  # boss bar / warnings / weak-point hits / knock-back (Ghost Librarian)
    "ReplicatedFirst/LoadingScreen.client.luau",
]
if TARGET == "lobby":
    FILES = sorted((BASE / "lobby").rglob("*.luau")) + [
        BASE / "src/ReplicatedStorage/Shared/Config.luau",
        BASE / "src/ServerScriptService/Core/Data.luau",
        BASE / "src/ServerScriptService/Core/Outfit.luau",
        BASE / "src/ServerScriptService/Core/Staff.luau",
        BASE / "src/ServerScriptService/Core/AdminSave.luau",
        BASE / "src/StarterPlayerScripts/AdminClient.client.luau",
        BASE / "src/ReplicatedFirst/LoadingScreen.client.luau",
        BASE / "src/ReplicatedStorage/Shared/Sounds.luau",
        BASE / "src/StarterPlayerScripts/SoundClient.client.luau",
        BASE / "src/StarterPlayerScripts/OutfitMotionClient.client.luau",
        BASE / "src/ServerScriptService/CosmeticServer.server.luau",
        BASE / "src/ServerScriptService/SettingsServer.server.luau",
        BASE / "src/StarterPlayerScripts/SettingsClient.client.luau",
    ]
    ROOTS = {BASE / "lobby", BASE / "src"}
elif TARGET == "world2":
    # World 2 (Haunted Library): its own scripts in world2/ + the shared game systems it uses for now
    # (erase + ink bucket + SELL + jetpack + upgrade shop + drones + classes; no cart (it only wipes wall boards) /
    # scribbler / rebirth / stickers yet; its boss is world2/ServerScriptService/LibrarianServer)
    FILES = sorted((BASE / "world2").rglob("*.luau")) + [BASE / "src" / f for f in W2]
    ROOTS = {BASE / "world2", BASE / "src"}
elif TARGET == "world3":
    # World 3 (Sumi-Ink Citadel): the same shared systems as World 2 (erase + bucket + SELL + jetpack + shop + drones +
    # classes + Magic Eraser + BossClient). Its own scripts live in world3/ (boss: ShogunServer / ShogunClient / ShogunClips).
    W3 = list(W2)
    FILES = sorted((BASE / "world3").rglob("*.luau")) + [BASE / "src" / f for f in W3]
    ROOTS = {BASE / "world3", BASE / "src"}
else:
    FILES = sorted((BASE / "src").rglob("*.luau"))
    ROOTS = {BASE / "src"}
# SYNC_ONLY=a.luau,b.luau  -> push only the files whose name is in the list (e.g. one new script into one place)
if os.environ.get("SYNC_ONLY"):
    _only = set(os.environ["SYNC_ONLY"].split(","))
    FILES = [f for f in FILES if f.name in _only]
SERVICES = {
    "ReplicatedStorage": 'game:GetService("ReplicatedStorage")',
    "ReplicatedFirst": 'game:GetService("ReplicatedFirst")',
    "ServerScriptService": 'game:GetService("ServerScriptService")',
    "StarterPlayerScripts": 'game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts")',
}

def long_string(text: str) -> str:
    level = 1
    while "]" + "=" * level + "]" in text:
        level += 1
    eq = "=" * level
    return f"[{eq}[\n{text}]{eq}]"

lines = [
    'local CH = game:GetService("ChangeHistoryService")',
    'local rec = CH:TryBeginRecording("ETB sync scripts")',
    "local done = {}",
    "local function folder(parent, name)",
    "  local f = parent:FindFirstChild(name)",
    "  if not f then f = Instance.new('Folder') f.Name = name f.Parent = parent end",
    "  return f",
    "end",
    "local function put(parent, name, class, source)",
    "  local s = parent:FindFirstChild(name)",
    "  if s and s.ClassName ~= class then s:Destroy() s = nil end",
    "  if not s then s = Instance.new(class) s.Name = name s.Parent = parent end",
    "  s.Source = source",
    "  table.insert(done, s:GetFullName())",
    "end",
]
for f in FILES:
    root = next(r for r in ROOTS if r in f.parents)
    rel = f.relative_to(root).parts
    service, dirs, file = rel[0], rel[1:-1], rel[-1]
    if file.endswith(".server.luau"):
        name, cls = file[: -len(".server.luau")], "Script"
    elif file.endswith(".client.luau"):
        name, cls = file[: -len(".client.luau")], "LocalScript"
    else:
        name, cls = file[: -len(".luau")], "ModuleScript"
    parent = SERVICES[service]
    for d in dirs:
        parent = f"folder({parent}, {d!r})"
    src = f.read_text(encoding="utf-8")
    lines.append(f"put({parent}, {name!r}, {cls!r}, {long_string(src)})")
lines += [
    "if rec then CH:FinishRecording(rec, Enum.FinishRecordingOperation.Commit) end",
    "return table.concat(done, '\\n')",
]
sys.stdout.buffer.write("\n".join(lines).encode("utf-8"))
