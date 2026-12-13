-- Gun mods: edit the game's weapon table (ReplicatedStorage.RobRushWeapons.Config) in place. CombatClient reads the weapon's
-- table on every shot (cfg.rpm, cfg.mode, cfg.spread, cfg.cam, cfg.reloadTime), so a change applies on the next shot.
-- Weapon fields (from the dump): mode "auto"/"semi", rpm, mag, reloadTime, spread = { hip = {min,max}, aim, move, air, perShot, ... },
-- cam = { roll, rollDisp, attack, decay, fov } (the camera kick per shot).
-- What the server owns: ammo (attribute RRMag_<weapon>, set by the server) and damage. Those can't be changed from here.
-- The server may also drop shots that come faster than the gun's real rpm: if Fire rate stops dealing damage, lower it.
local Features = __import("core/features")
local Config = __import("core/config")
local State = __import("core/state")
local Rob = __import("game/rob")

local saved = {} -- weapon table -> { field path -> original value }
local cfg
local applied = 0

local function weapons()
	local C = Rob.Module("RobRushWeapons.Config")
	local out = {}
	if not C then return out end
	local seen = {}
	for _, w in pairs(C) do
		if type(w) == "table" and type(w.rpm) == "number" and not seen[w] then seen[w] = true; out[#out + 1] = w end
	end
	return out
end

local function remember(w, key, sub, value)
	local s = saved[w]
	if not s then s = {}; saved[w] = s end
	local id = sub and (sub .. "." .. key) or key
	if s[id] == nil then
		local t = sub and w[sub] or w
		s[id] = { t = t, key = key, v = t[key] }
	end
	local t = sub and w[sub] or w
	t[key] = value
end

local function restore()
	for _, s in pairs(saved) do
		for _, r in pairs(s) do pcall(function() r.t[r.key] = r.v end) end
	end
	table.clear(saved)
	applied = 0
end

local function apply()
	restore()
	if not cfg.enabled then return end
	local list = weapons()
	if #list == 0 then State.notify("Gun mods: weapon config not found (game updated?)", "bad"); return end
	for _, w in ipairs(list) do
		if cfg.fullAuto and w.mode ~= "auto" then remember(w, "mode", nil, "auto") end
		if cfg.fireRate ~= 100 then remember(w, "rpm", nil, w.rpm * cfg.fireRate / 100) end
		if cfg.reload ~= 100 and type(w.reloadTime) == "number" then remember(w, "reloadTime", nil, w.reloadTime * cfg.reload / 100) end
		if cfg.noRecoil and type(w.cam) == "table" then
			for _, k in ipairs({ "roll", "rollDisp" }) do
				if type(w.cam[k]) == "number" then remember(w, k, "cam", 0) end
			end
		end
		if cfg.noSpread and type(w.spread) == "table" then
			for _, k in ipairs({ "hip", "aim", "move", "air" }) do
				if type(w.spread[k]) == "table" then remember(w, k, "spread", { 0, 0 }) end
			end
			if type(w.spread.perShot) == "number" then remember(w, "perShot", "spread", 0) end
		end
	end
	applied = #list
end

return Features.add({
	id = "gunmods", page = "combat", section = "Guns", name = "Gun mods",
	desc = "No recoil, no spread, full auto, fire rate",
	long = "Changes every gun's stats on your side: camera kick, spread, fire mode, fire rate and reload speed. Ammo and damage are kept by the server and can't be changed. If extra fire rate stops dealing damage, the server is dropping the extra shots: turn it down.",
	keywords = "recoil spread auto fire rate rpm reload gun weapon",
	settings = {
		{ type = "chips", name = "Mods", keys = { { "noRecoil", "No recoil" }, { "noSpread", "No spread" }, { "fullAuto", "Full auto" } } },
		{ key = "fireRate", type = "slider", name = "Fire rate", min = 50, max = 300, step = 10, suffix = "%", default = 100 },
		{ key = "reload", type = "slider", name = "Reload time", min = 10, max = 100, step = 5, suffix = "%", default = 100 },
	},
	defaults = { noRecoil = true, noSpread = true, fullAuto = true },
	status = function(c) return c.enabled and (applied .. " guns modded") or "" end,
	start = function(c)
		cfg = c
		for _, k in ipairs({ "noRecoil", "noSpread", "fullAuto", "fireRate", "reload" }) do
			Config.on("gunmods", k, function() if c.enabled then apply() end end)
		end
	end,
	onToggle = function() apply() end,
	stop = restore,
})
