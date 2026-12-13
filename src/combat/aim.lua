-- Aimbot: while the aim key is held, turn toward the best enemy inside the FOV ring.
-- Rob Rush fires along the camera CFrame (CombatClient -> GunFeel.computeShot(cfg, hand, stance, camera.CFrame, ...)), so turning the
-- camera is what aims the gun.
--   Mouse method (default):  mousemoverel (executor function) moves the mouse, so the game's own camera turns. Rob Rush runs its own
--                            shoulder camera (CombatClient "RRShoulder" at Camera-2, "RRRecoilUndo" at Camera-1, "RRCombat" at Camera+1),
--                            which can overwrite a camera that was turned directly; moving the mouse can't be overwritten.
--   Camera method:           rotates workspace.CurrentCamera right after the game's camera (fallback without mousemoverel).
-- Smoothing is time-based: each frame closes 1 - e^(-smooth * dt) of the remaining angle, so the feel is the same at 60 and 240 fps.
-- Smooth 30 = snap.
local Features = __import("core/features")
local Scheduler = __import("core/scheduler")
local Keys = __import("core/keys")
local State = __import("core/state")
local Pick = __import("combat/pick")
local Rob = __import("game/rob")
local Overlay = __import("ui/overlay")

local ring
local locked

local function idle()
	locked = nil
	State.aimTarget = nil
end

local spec = Features.add({
	id = "aim", page = "combat", section = "Aim", name = "Aimbot",
	desc = "Hold a key to lock onto the closest enemy",
	long = "Hold the aim key and the camera turns onto the enemy closest to your crosshair inside the ring. Only targets that pass the Targets filter.",
	keywords = "aimlock lock camlock",
	settings = {
		{ key = "key", type = "keybind", name = "Aim key", default = "MouseButton2" },
		{ key = "part", type = "choice", name = "Aim at", options = { "Head", "Torso", "Closest" }, default = "Head" },
		{ key = "sort", type = "choice", name = "Pick", options = { "Crosshair", "Distance", "Health" }, default = "Crosshair" },
		{ key = "fov", type = "slider", name = "FOV radius", min = 20, max = 1200, step = 10, suffix = " px", default = 200 },
		{ key = "predict", type = "toggle", name = "Ping prediction", default = true },
		{ key = "smooth", type = "slider", name = "Speed (30 = snap)", min = 1, max = 30, step = 1, default = 14 },
		{ key = "method", type = "choice", name = "Method", options = { "Mouse", "Camera" }, default = "Mouse" },
		{ key = "gain", type = "slider", name = "Mouse strength (shaky = lower)", min = 0.1, max = 3, step = 0.1, default = 1 },
		{ key = "wallCheck", type = "toggle", name = "Visible targets only", default = true },
		{ key = "sticky", type = "toggle", name = "Stay on target", default = true },
		{ key = "useMouse", type = "toggle", name = "Measure from the mouse (free cursor)", default = false },
		{ key = "showFov", type = "toggle", name = "Show FOV ring", default = true },
		{ key = "fovColor", type = "color", name = "Ring colour", default = Color3.fromRGB(245, 190, 70) },
		{ type = "info", name = "Targets", get = function()
			return Pick.explain() .. (mousemoverel and "" or "\nno mousemoverel: Mouse method falls back to Camera")
		end },
	},
	status = function(cfg)
		if not cfg.enabled then return "" end
		local t = State.aimTarget
		return t and ("on " .. t.u.name) or ("hold " .. Keys.label(cfg.key))
	end,
	start = function(cfg)
		ring = Overlay.ring(1)
		Scheduler.render("aim.ring", function()
			ring.update(cfg.enabled and cfg.showFov, cfg.fov, Overlay.aimCenter(cfg.useMouse), locked and Color3.fromRGB(120, 230, 160) or cfg.fovColor)
		end)
		Scheduler.camera("aim", function(dt)
			if not (cfg.enabled and Keys.isDown(cfg.key)) or State.menuOpen or Keys.typing() then idle(); return end
			local cam = workspace.CurrentCamera
			local t = Pick.best({ fov = cfg.fov, part = cfg.part, wallCheck = cfg.wallCheck, lock = cfg.sticky and locked or nil, useMouse = cfg.useMouse, sort = cfg.sort })
			if not t then idle(); return end
			locked, State.aimTarget = t.u, t
			local pos = t.part.Position
			if cfg.predict and t.u.root then
				pos = pos + t.u.root.AssemblyLinearVelocity * math.clamp(Rob.Ping() / 2000, 0, 0.25)
			end
			local alpha = cfg.smooth >= 30 and 1 or (1 - math.exp(-cfg.smooth * dt))
			if cfg.method == "Mouse" and mousemoverel then
				local sp = cam:WorldToViewportPoint(pos)
				local c = Overlay.aimCenter(cfg.useMouse)
				local k = math.min(alpha * cfg.gain, 1)
				mousemoverel((sp.X - c.X) * k, (sp.Y - c.Y) * k)
			else
				local cf = cam.CFrame
				cam.CFrame = cf:Lerp(CFrame.lookAt(cf.Position, pos), alpha)
			end
		end)
	end,
	onToggle = function(on) if not on then idle() end end,
	stop = function()
		idle()
		if ring then ring.destroy(); ring = nil end
	end,
})

return spec
