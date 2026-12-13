-- Who is an enemy and who may be shot. Shared by aimbot, silent aim, triggerbot and ESP colours.
-- Rob Rush roles (Player RRRole): Civilian, Criminal, Police.
--   Mode "Auto":     Police -> Criminals (+ Civilians if "Civilians"),  Criminal -> Police (+ Criminals / Civilians if on),
--                    Civilian -> everyone.
--   Mode "Everyone": every other player.
-- NPCs (workspace.RRNpcs) are only shot with "NPCs" on.
local U = __import("core/util")
local Config = __import("core/config")
local Rob = __import("game/rob")
local Units = __import("game/units")
local lp = U.lp

local Targets = {}
local cfg = Config.section("targets")
for k, v in pairs({
	mode = "Auto", civilians = false, criminals = false, npcs = false,
	skipDowned = true, skipImmune = true, skipFriends = true, maxDist = 1500,
}) do Config.define("targets", k, v) end

-- IsFriendsWith yields (web call): one background lookup per player, cached
local friends = {}
function Targets.isFriend(plr)
	if not plr then return false end
	local c = friends[plr.UserId]
	if c == nil then
		friends[plr.UserId] = false
		task.spawn(function()
			local ok, f = pcall(lp.IsFriendsWith, lp, plr.UserId)
			friends[plr.UserId] = ok and f == true
		end)
		return false
	end
	return c
end

-- the side check only (ESP colour); NPCs count as enemies here, valid() decides if they may be shot
function Targets.isEnemy(u)
	if u.npc then return true end
	if cfg.mode == "Everyone" then return true end
	local mine, theirs = Rob.MyRole(), Rob.RoleOf(u.plr, u.model)
	if mine == Rob.POLICE then
		return theirs == Rob.CRIMINAL or (cfg.civilians and theirs == Rob.CIVILIAN)
	elseif mine == Rob.CRIMINAL then
		return theirs == Rob.POLICE or (cfg.criminals and theirs == Rob.CRIMINAL) or (cfg.civilians and theirs == Rob.CIVILIAN)
	end
	return true
end

-- may this unit be shot right now
function Targets.valid(u)
	if not Units.ok(u) then return false end
	if u.hum.Health <= 0 then return false end
	if u.npc and not cfg.npcs then return false end
	if not Targets.isEnemy(u) then return false end
	local m = u.model
	if cfg.skipDowned and not Rob.InFight(m) then return false end
	if cfg.skipImmune and Rob.Immune(m) then return false end
	if cfg.skipFriends and Targets.isFriend(u.plr) then return false end
	if Rob.SameParty(u.plr) then return false end
	return true
end

Targets.cfg = cfg
return Targets
