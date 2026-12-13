-- Target filter shared by the aimbot, silent aim, triggerbot and ESP colours: who counts as an enemy, who must NOT be shot.
-- Rob Rush has three roles on the Player (RRRole): Civilian, Criminal, Police. Civilians cannot use weapons.
--   Mode "Auto":     Police -> Criminals (+ Civilians if "Shoot civilians"),  Criminal -> Police (+ other Criminals if "Shoot other criminals"),
--                    Civilian (cannot shoot) -> everyone else.
--   Mode "Everyone": every other player.
-- NPCs (workspace.RRNpcs) are only ever shot when "Include NPCs" is on.
-- "Out of the fight" = the character has an RRState attribute (Knocked / Dead / Surrender / arrested ...); "immune" = RRImmuneUntil is in the future.
local Players = game:GetService("Players")
local lp = Players.LocalPlayer
local Rob = __import("game/rob")

local Targets = {
	Mode = "Auto",
	ShootCivilians = false,
	ShootCriminals = false,
	IncludeNPCs = false,
	SkipOutOfFight = true,
	SkipImmune = true,
	SkipFriends = true,
}
Targets.Modes = { "Auto", "Everyone" }

-- IsFriendsWith is a web call that yields, so it runs once per player in the background and is cached
local friendCache = {}
function Targets.IsFriend(plr)
	if not plr then return false end
	local c = friendCache[plr.UserId]
	if c == nil then
		friendCache[plr.UserId] = false
		task.spawn(function()
			local ok, f = pcall(lp.IsFriendsWith, lp, plr.UserId)
			friendCache[plr.UserId] = ok and f or false
		end)
		return false
	end
	return c
end

-- the enemy check ESP uses for colours (no alive / immunity filtering). NPCs always read as "enemy" here; Valid() decides if they are shot.
function Targets.IsEnemy(u)
	if u.model == lp.Character or u.plr == lp then return false end
	if u.npc then return true end
	if Targets.Mode == "Everyone" then return true end
	local mine, theirs = Rob.MyRole(), Rob.RoleOf(u.plr, u.model)
	if mine == Rob.POLICE then
		return theirs == Rob.CRIMINAL or (Targets.ShootCivilians and theirs == Rob.CIVILIAN)
	elseif mine == Rob.CRIMINAL then
		return theirs == Rob.POLICE or (Targets.ShootCriminals and theirs == Rob.CRIMINAL) or (Targets.ShootCivilians and theirs == Rob.CIVILIAN)
	end
	return true -- civilian: no side
end

-- true if this unit may be shot right now
function Targets.Valid(u)
	local ch = u.model
	local hum = ch and ch.Parent and ch:FindFirstChildOfClass("Humanoid")
	if not (hum and hum.Health > 0) then return false end
	if u.npc and not Targets.IncludeNPCs then return false end
	if not Targets.IsEnemy(u) then return false end
	if Targets.SkipOutOfFight and ch:GetAttribute("RRState") ~= nil then return false end
	if Targets.SkipImmune and Rob.Immune(ch) then return false end
	if Targets.SkipFriends and Targets.IsFriend(u.plr) then return false end
	return true
end

function Targets.Destroy() end

return Targets
