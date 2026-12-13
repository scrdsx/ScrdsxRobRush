-- Rob Rush game layer. Every name here comes from the 2026-12-13 dump (ROB RUSH_134478737307892_20261213_031847):
--   * Player attribute RRRole = "Civilian" | "Criminal" | "Police" (Roles.lua; ViolationClient reads it off the LocalPlayer). Civilians cannot use weapons.
--   * Character attribute RRState (nil = normal; "Knocked", "Dead", "Surrender", ... = out of the fight), RRImmuneUntil (server time),
--     Weapon (equipped weapon id), RRAiming / RRSprint / RRCrouch / RRReloading.
--   * Remotes live in ReplicatedStorage: RobRushCharacter.Inventory, RobRushWeapons.Combat, ...
-- Nothing here sends anything to the server.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local lp = Players.LocalPlayer

local Rob = { CIVILIAN = "Civilian", CRIMINAL = "Criminal", POLICE = "Police" }

function Rob.RoleOf(plr, model)
	local r = plr and plr:GetAttribute("RRRole")
	if r == nil and model then r = model:GetAttribute("RRRole") end
	return r or Rob.CIVILIAN
end
function Rob.MyRole() return Rob.RoleOf(lp, lp.Character) end

-- true while the server says this character has spawn / arrest immunity
function Rob.Immune(model)
	local u = model:GetAttribute("RRImmuneUntil")
	return type(u) == "number" and u > workspace:GetServerTimeNow()
end

-- a path like "RobRushCharacter.Inventory" under ReplicatedStorage; nil when the game renamed it
local cache = {}
function Rob.Remote(path)
	local r = cache[path]
	if r and r.Parent then return r end
	r = RS
	for seg in path:gmatch("[^%.]+") do r = r and r:FindFirstChild(seg) end
	cache[path] = r
	return r
end

-- the game's own Loot module (ReplicatedStorage.RobRushCharacter.Loot): Loot.countOf(player, itemId) reads the RRInv attribute,
-- Loot.ITEMS[itemId].name is the display name. Prompts that need an item carry RRNeedItem = itemId (lockpick_1, drill_1,
-- mini_drill_1, glass_cutter_1, keycards, room / vip keys); RRNeedCriminal = only Criminals may use it. RobRushScreens.fitHold sets the
-- hold time to 0 when you lack the item (the press then does nothing and the server refuses it).
local lootMod
local function loot()
	if lootMod ~= nil then return lootMod or nil end
	local m = RS:FindFirstChild("RobRushCharacter")
	m = m and m:FindFirstChild("Loot")
	local ok, t = false, nil
	if m and m:IsA("ModuleScript") then ok, t = pcall(require, m) end
	lootMod = (ok and type(t) == "table") and t or false
	return lootMod or nil
end

function Rob.ItemCount(id)
	local L = loot()
	if not (L and type(L.countOf) == "function") then return nil end
	local ok, n = pcall(L.countOf, lp, id)
	return ok and tonumber(n) or nil
end

function Rob.ItemName(id)
	local L = loot()
	local it = L and type(L.ITEMS) == "table" and L.ITEMS[id]
	if type(it) == "table" and type(it.name) == "string" then return it.name end
	return (tostring(id):gsub("_%d+$", ""):gsub("_", " "):gsub("^%l", string.upper))
end

-- why this prompt cannot be used by you right now, or nil when it can
function Rob.PromptBlocked(p)
	if not p.Enabled then return "disabled" end
	if p:GetAttribute("RRNeedCriminal") and Rob.MyRole() ~= Rob.CRIMINAL then return "Criminal only" end
	local need = p:GetAttribute("RRNeedItem")
	if need then
		local n = Rob.ItemCount(need)
		if n ~= nil and n <= 0 then return "needs " .. Rob.ItemName(need) end
	end
	return nil
end

function Rob.Cash()
	local c, d = lp:GetAttribute("RRCash"), lp:GetAttribute("RRDirtyCash")
	return type(c) == "number" and c or nil, type(d) == "number" and d or nil
end

return Rob
