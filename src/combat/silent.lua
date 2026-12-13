-- Silent aim, no spread, and "reach" - all through the shared shot hook (combat/shothook).
--   silent aim  computeShot gets a camera CFrame looking at the target, so the game's own aim point, muzzle and wall logic follow it.
--               Then every pellet is pointed exactly from the shot start to the target (spread can't pull it off).
--   reach       the game ends every shot at the gun's range (rr.dmg.range * scale: a few hundred studs). With a target farther
--               than that the cast is stretched to reach it - this is why far targets used to miss. The server may still apply
--               its own range or damage falloff.
--   prediction  leads a moving target by its velocity x (ping / 2): other players are drawn where they were ~half a ping ago.
--   no spread   every pellet goes along the aim direction (works without silent aim too).
local Features = __import("core/features")
local Scheduler = __import("core/scheduler")
local State = __import("core/state")
local Pick = __import("combat/pick")
local Rob = __import("game/rob")
local ShotHook = __import("combat/shothook")
local Overlay = __import("ui/overlay")

local silentCfg, spreadCfg
local ring
local redirected = 0
local aimPos -- where this shot is going (set in pre, used in post)
local lastAimSync = 0

local function predicted(t)
	local part = t.part
	if silentCfg.part == "Random" then
		part = (math.random(1, 100) <= silentCfg.headChance) and t.head or t.torso
	end
	if not (part and part.Parent) then return nil end
	local pos = part.Position
	if silentCfg.predict then
		local v = t.u.root and t.u.root.AssemblyLinearVelocity or Vector3.zero
		pos = pos + v * math.clamp(Rob.Ping() / 2000, 0, 0.25)
	end
	return pos
end

ShotHook.pre(function(camCF)
	aimPos = nil
	if not (silentCfg and silentCfg.enabled) then return nil end
	local t = State.silentTarget
	if not (t and t.u.model.Parent) or math.random(1, 100) > silentCfg.hitChance then return nil end
	local pos = predicted(t)
	if not pos then return nil end
	aimPos = pos
	redirected = redirected + 1
	local look = CFrame.lookAt(camCF.Position, pos)
	-- the game reports where you aim with Combat:FireServer("aim", model, dir, origin) (CombatClient, throttled 0.3 s);
	-- send the redirected direction first so the server's last-known aim matches the shot
	if silentCfg.syncAim then
		local now = os.clock()
		if now - lastAimSync > 0.08 then
			lastAimSync = now
			local r = ShotHook.remote()
			if r then pcall(r.FireServer, r, "aim", nil, look.LookVector, camCF.Position) end
		end
	end
	-- turn the body to the target (the server may compare the shot with where you face)
	if silentCfg.face then
		local ch = Rob.MyRoot()
		if ch then
			local flat = Vector3.new(pos.X, ch.Position.Y, pos.Z)
			if (flat - ch.Position).Magnitude > 0.5 then ch.CFrame = CFrame.lookAt(ch.Position, flat) end
		end
	end
	return look
end)

ShotHook.post(function(res, look)
	local origin, start = res.origin, res.start or 0
	if aimPos and typeof(origin) == "Vector3" then
		local from = origin + (res.dir or look.LookVector) * start
		local to = aimPos - from
		local dist = to.Magnitude
		if dist > 0.05 then
			local d = to.Unit
			res.dir = d
			if type(res.pellets) == "table" and ((spreadCfg and spreadCfg.enabled) or silentCfg.allPellets) then
				for i = 1, #res.pellets do res.pellets[i] = d end
			elseif type(res.pellets) == "table" and #res.pellets == 1 then
				res.pellets[1] = d
			end
			if silentCfg.reach and type(res.range) == "number" and res.range < dist + 6 then res.range = dist + 6 end
		end
		aimPos = nil
		return
	end
	if spreadCfg and spreadCfg.enabled and typeof(look) == "CFrame" then
		local d = look.LookVector
		res.dir = d
		if type(res.pellets) == "table" then
			for i = 1, #res.pellets do res.pellets[i] = d end
		end
	end
end)

local silent = Features.add({
	id = "silent", page = "combat", section = "Aim", name = "Silent aim",
	desc = "Shots go to the target, your camera stays put",
	long = "Redirects each shot inside the game's own shot code toward the best enemy. Far targets: Reach stretches the shot past the gun's range (the game cuts shots off at a few hundred studs). Any direction picks targets behind you too.",
	keywords = "silent redirect bullet far range",
	settings = {
		{ key = "part", type = "choice", name = "Hit", options = { "Head", "Torso", "Closest", "Random" }, default = "Head" },
		{ key = "headChance", type = "slider", name = "Head chance (Random)", min = 0, max = 100, step = 5, suffix = "%", default = 60 },
		{ key = "hitChance", type = "slider", name = "Hit chance", min = 0, max = 100, step = 5, suffix = "%", default = 100 },
		{ key = "sort", type = "choice", name = "Pick", options = { "Crosshair", "Distance", "Health" }, default = "Crosshair" },
		{ key = "fov", type = "slider", name = "FOV radius", min = 20, max = 1200, step = 10, suffix = " px", default = 260 },
		{ key = "any", type = "toggle", name = "Any direction (ignore FOV)", default = false },
		{ key = "reach", type = "toggle", name = "Reach past gun range", default = true },
		{ key = "predict", type = "toggle", name = "Ping prediction", default = true },
		{ key = "allPellets", type = "toggle", name = "All shotgun pellets on target", default = true },
		{ key = "syncAim", type = "toggle", name = "Tell the server I'm aiming there", default = true },
		{ key = "face", type = "toggle", name = "Turn body to target on shot", default = true },
		{ key = "wallCheck", type = "toggle", name = "Visible targets only", default = true },
		{ key = "showFov", type = "toggle", name = "Show FOV ring", default = true },
		{ key = "fovColor", type = "color", name = "Ring colour", default = Color3.fromRGB(194, 200, 210) },
		{ type = "info", name = "Targets", get = function() return Pick.explain() end },
		{ type = "info", name = "Hook", get = function() return ShotHook.describe() .. "\nredirected " .. redirected end },
		{ type = "button", name = "Copy report (send it to me)", run = function()
			local text = "Targets: " .. Pick.explain() .. "\nHook: " .. ShotHook.describe() .. "\nredirected " .. redirected
			if setclipboard then pcall(setclipboard, text); State.notify("Report copied", "good", 2) else print(text); State.notify("Printed to F9", "good", 2) end
		end },
	},
	status = function(cfg)
		if not cfg.enabled then return "" end
		if not ShotHook.installed() then return "hook missing" end
		local t = State.silentTarget
		return t and (t.u.name .. "  " .. math.floor(t.dist or 0) .. "m") or "no target"
	end,
	start = function(cfg)
		silentCfg = cfg
		ring = Overlay.ring(1)
		-- 20 Hz pick: plenty for a shot target, keeps the raycasts cheap
		Scheduler.heartbeat("silent.pick", function()
			if not cfg.enabled then State.silentTarget = nil; return end
			local part = cfg.part == "Random" and "Closest" or cfg.part
			State.silentTarget = Pick.best({ fov = cfg.fov, part = part, wallCheck = cfg.wallCheck, any = cfg.any, sort = cfg.sort })
		end, 20)
		Scheduler.render("silent.ring", function()
			ring.update(cfg.enabled and cfg.showFov and not cfg.any, cfg.fov, Overlay.aimCenter(false),
				State.silentTarget and Color3.fromRGB(120, 230, 160) or cfg.fovColor)
		end)
	end,
	onToggle = function(on) ShotHook.want("silent", on) end,
	stop = function()
		State.silentTarget = nil
		ShotHook.uninstall()
		if ring then ring.destroy(); ring = nil end
	end,
})

Features.add({
	id = "nospread", page = "combat", section = "Aim", name = "No spread",
	desc = "Every bullet and pellet flies straight",
	long = "Points the shot and every shotgun pellet exactly along your aim after the game rolls spread. Works with or without silent aim.",
	keywords = "spread accuracy",
	status = function(cfg) return cfg.enabled and (ShotHook.installed() and "hooked" or "hook missing") or "" end,
	start = function(cfg) spreadCfg = cfg end,
	onToggle = function(on) ShotHook.want("nospread", on) end,
})

return silent
