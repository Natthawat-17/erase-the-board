-- BOSS CONTACT server (Claude, 2026-12-06, user): bosses and their minions are "solid". BossContactClient sees the
-- bodies as they are drawn (several bosses are posed only on the client) and reports a touch here; this takes a little
-- HP (12% of max) and knocks the player back out through Remotes.BossFX "hit" (BossClient: push + short slow + splat).
-- At most one touch a second per player, only while a boss fight is on. A client can only ever hurt itself with this.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

local remotes = RS:WaitForChild("Remotes")
local fx = remotes:WaitForChild("BossFX", 60) :: RemoteEvent?
local touch = remotes:FindFirstChild("BossTouch") :: RemoteEvent?
if not touch then
	local e = Instance.new("RemoteEvent")
	e.Name = "BossTouch"
	e.Parent = remotes
	touch = e
end
if not fx then
	return
end

local DAMAGE_FRAC = 0.12
local COOLDOWN = 0.9
local FORCE, STUN = 62, 0.3

local last: { [Player]: number } = {}
Players.PlayerRemoving:Connect(function(p)
	last[p] = nil
end)

;(touch :: RemoteEvent).OnServerEvent:Connect(function(plr: Player, away: any)
	if RS:GetAttribute("BossActive") ~= true or typeof(away) ~= "Vector3" then
		return
	end
	local now = os.clock()
	if now - (last[plr] or 0) < COOLDOWN then
		return
	end
	local ch = plr.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or ch:FindFirstChildOfClass("ForceField") then
		return
	end
	last[plr] = now
	local flat = Vector3.new(away.X, 0, away.Z)
	flat = if flat.Magnitude > 0.1 and flat.Magnitude < 2 then flat.Unit else Vector3.zAxis
	hum:TakeDamage(math.max(1, math.floor(hum.MaxHealth * DAMAGE_FRAC + 0.5)))
	;(fx :: RemoteEvent):FireClient(plr, "hit", flat, FORCE, STUN)
end)
