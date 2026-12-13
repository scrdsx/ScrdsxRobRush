-- Silent aim + no spread, at the one place the game builds a shot.
-- CombatClient fires with  GunFeel.computeShot(weaponCfg, handPos, stance, camera.CFrame, aimed, filter)  and reads computeShot off the
-- GunFeel module table on every shot, so replacing that field redirects every shot:
--   silent aim  the camera CFrame handed to computeShot is swapped for one looking at the target; the game's own spread, recoil, muzzle
--               start and wall logic then run around that direction. Your camera never moves.
--   no spread   after computeShot, the shot direction and every pellet direction are set to the aim direction.
-- The game then raycasts and sends Combat:FireServer("shoot", ...). The server may check the hit against line of sight: keep
-- "Visible targets only" on.
local Features = __import("core/features")
local Scheduler = __import("core/scheduler")
local State = __import("core/state")
local Rob = __import("game/rob")
local Pick = __import("combat/pick")
local Overlay = __import("ui/overlay")

local hooked = {} -- GunFeel table -> the game's original computeShot (every live copy gets patched)
local hookedN = 0
local stats = { shots = 0, redirected = 0 }
local silentCfg, spreadCfg
local ring

-- runs inside the game's fire path: must never yield or error
local function call(orig, cfg, hand, stance, camCF, aimed, filter)
	stats.shots = stats.shots + 1
	local look = camCF
	pcall(function()
		local t = silentCfg.enabled and State.silentTarget
		if t and typeof(camCF) == "CFrame" and t.u.model.Parent and math.random(1, 100) <= silentCfg.hitChance then
			local part = t.part
			if silentCfg.part == "Random" then
				part = (math.random(1, 100) <= silentCfg.headChance) and t.head or t.torso
			end
			if part and part.Parent then
				look = CFrame.lookAt(camCF.Position, part.Position)
				stats.redirected = stats.redirected + 1
			end
		end
	end)
	-- a bug here must never eat the player's shot: anything odd falls back to the game's own call
	local res = orig(cfg, hand, stance, look, aimed, filter)
	pcall(function()
		if spreadCfg and spreadCfg.enabled and type(res) == "table" and typeof(look) == "CFrame" then
			local d = look.LookVector
			res.dir = d
			if type(res.pellets) == "table" then
				for i = 1, #res.pellets do res.pellets[i] = d end
			end
		end
	end)
	return res
end

-- one wrapper per table, so each calls its own original
local function makeWrapper(t, orig)
	local w = function(...) return call(orig, ...) end
	hooked[t] = { orig = orig, w = w }
	return w
end

local hookErr
local function ensureHook()
	local list = Rob.LiveTables(function(t)
		return type(rawget(t, "computeShot")) == "function" and type(rawget(t, "castPellet")) == "function"
	end, "RobRushWeapons.GunFeel")
	for _, t in ipairs(list) do
		if not hooked[t] then
			local f = rawget(t, "computeShot")
			t.computeShot = makeWrapper(t, f)
		end
	end
	hookedN = 0
	for _ in pairs(hooked) do hookedN = hookedN + 1 end
	if hookedN == 0 then
		hookErr = "GunFeel.computeShot not found (game updated?)"
		return false
	end
	hookErr = nil
	return true
end

local function unhook()
	for t, h in pairs(hooked) do
		if rawget(t, "computeShot") == h.w then t.computeShot = h.orig end -- if someone hooked on top, leave theirs alone
	end
	table.clear(hooked)
	hookedN = 0
end

local function syncHook()
	if (silentCfg and silentCfg.enabled) or (spreadCfg and spreadCfg.enabled) then
		if not ensureHook() then State.notify("Silent aim: " .. hookErr, "bad") end
	else
		unhook()
	end
end

local silent = Features.add({
	id = "silent", page = "combat", section = "Aim", name = "Silent aim",
	desc = "Shots go to the target, your camera stays put",
	long = "Redirects each shot inside the game's own shot builder (GunFeel.computeShot) toward the closest enemy in the ring. Spread and recoil still apply unless No spread is on.",
	keywords = "silent redirect bullet",
	settings = {
		{ key = "part", type = "choice", name = "Hit", options = { "Head", "Torso", "Closest", "Random" }, default = "Head" },
		{ key = "headChance", type = "slider", name = "Head chance (Random)", min = 0, max = 100, step = 5, suffix = "%", default = 60 },
		{ key = "hitChance", type = "slider", name = "Hit chance", min = 0, max = 100, step = 5, suffix = "%", default = 100 },
		{ key = "fov", type = "slider", name = "FOV radius", min = 20, max = 800, step = 5, suffix = " px", default = 180 },
		{ key = "wallCheck", type = "toggle", name = "Visible targets only", default = true },
		{ key = "showFov", type = "toggle", name = "Show FOV ring", default = true },
		{ key = "fovColor", type = "color", name = "Ring colour", default = Color3.fromRGB(255, 110, 130) },
		{ type = "info", name = "Targets", get = function() return Pick.explain() end },
		{ type = "info", name = "Hook", get = function()
			if hookedN == 0 then return hookErr or "not installed (turn it on)" end
			return ("%d copy hooked  ·  shots %d  ·  redirected %d%s"):format(hookedN, stats.shots, stats.redirected,
				stats.shots == 0 and "\nfire once: if shots stays 0 the game isn't using the hooked copy" or "")
		end },
	},
	status = function(cfg)
		if not cfg.enabled then return "" end
		if hookedN == 0 then return "hook missing" end
		local t = State.silentTarget
		return t and ("→ " .. t.u.name) or "no target"
	end,
	start = function(cfg)
		silentCfg = cfg
		ring = Overlay.ring(1)
		-- 20 Hz pick: plenty for a shot target, keeps the raycasts cheap
		Scheduler.heartbeat("silent.pick", function()
			if not cfg.enabled then State.silentTarget = nil; return end
			local part = cfg.part == "Random" and "Closest" or cfg.part
			State.silentTarget = Pick.best({ fov = cfg.fov, part = part, wallCheck = cfg.wallCheck })
		end, 20)
		-- the heap walk is heavy: retry only while nothing is hooked (GunFeel not loaded yet when the script started)
		Scheduler.heartbeat("silent.rehook", function()
			if hookedN == 0 and ((silentCfg and silentCfg.enabled) or (spreadCfg and spreadCfg.enabled)) then ensureHook() end
		end, 1 / 3)
		Scheduler.render("silent.ring", function()
			ring.update(cfg.enabled and cfg.showFov, cfg.fov, Overlay.aimCenter(false), State.silentTarget and Color3.fromRGB(120, 230, 160) or cfg.fovColor)
		end)
	end,
	onToggle = function() syncHook() end,
	stop = function()
		State.silentTarget = nil
		unhook()
		if ring then ring.destroy(); ring = nil end
	end,
})

Features.add({
	id = "nospread", page = "combat", section = "Aim", name = "No spread",
	desc = "Every bullet and pellet flies straight",
	long = "Sets the shot direction and every shotgun pellet to the exact aim direction after the game rolls spread. Works with or without silent aim.",
	keywords = "spread accuracy recoil",
	status = function(cfg) return cfg.enabled and (hookedN > 0 and "hooked" or "hook missing") or "" end,
	start = function(cfg) spreadCfg = cfg end,
	onToggle = function() syncHook() end,
})

return silent
