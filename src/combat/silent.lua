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

local GF, orig
local stats = { shots = 0, redirected = 0 }
local silentCfg, spreadCfg
local ring

-- runs inside the game's fire path: must never yield or error
local function wrapped(cfg, hand, stance, camCF, aimed, filter)
	stats.shots = stats.shots + 1
	local look = camCF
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
	local res = orig(cfg, hand, stance, look, aimed, filter)
	if spreadCfg and spreadCfg.enabled and type(res) == "table" and typeof(look) == "CFrame" then
		local d = look.LookVector
		res.dir = d
		if type(res.pellets) == "table" then
			for i = 1, #res.pellets do res.pellets[i] = d end
		end
	end
	return res
end

local hookErr
local function ensureHook()
	if GF then return true end
	local t = Rob.Module("RobRushWeapons.GunFeel")
	if not (t and type(t.computeShot) == "function") then
		hookErr = "GunFeel.computeShot not found (game updated?)"
		return false
	end
	GF, orig = t, t.computeShot
	t.computeShot = wrapped
	hookErr = nil
	return true
end

local function unhook()
	if GF and GF.computeShot == wrapped then GF.computeShot = orig end -- if someone hooked on top, leave theirs alone
	GF, orig = nil, nil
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
		{ type = "info", name = "Hook", get = function()
			if not GF then return hookErr or "not installed (turn it on)" end
			return ("shots %d  ·  redirected %d%s"):format(stats.shots, stats.redirected, stats.shots == 0 and "\nfire once to confirm the hook" or "")
		end },
	},
	status = function(cfg)
		if not cfg.enabled then return "" end
		if not GF then return "hook missing" end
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
	status = function(cfg) return cfg.enabled and (GF and "hooked" or "hook missing") or "" end,
	start = function(cfg) spreadCfg = cfg end,
	onToggle = function() syncHook() end,
})

return silent
