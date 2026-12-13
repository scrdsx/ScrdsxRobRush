-- Triggerbot: clicks while a valid, visible enemy sits under the crosshair.
-- Clicks go through the executor's mouse1press / mouse1release when present, else VirtualInputManager (Roblox-only input).
-- A press is always paired with its release; turning the feature off never leaves the button held.
local Features = __import("core/features")
local Scheduler = __import("core/scheduler")
local Keys = __import("core/keys")
local State = __import("core/state")
local Pick = __import("combat/pick")
local Overlay = __import("ui/overlay")

local seenAt, lastShot = nil, 0
local holding = false
local vim

local function press(down)
	if mouse1press and mouse1release then
		if down then mouse1press() else mouse1release() end
		return
	end
	vim = vim or game:GetService("VirtualInputManager")
	local c = Overlay.aimCenter(false)
	vim:SendMouseButtonEvent(c.X, c.Y, 0, down, game, 0)
end

local function click()
	if holding then return end
	holding = true
	pcall(press, true)
	task.delay(0.035, function()
		pcall(press, false)
		holding = false
	end)
end

return Features.add({
	id = "trigger", page = "combat", section = "Aim", name = "Triggerbot",
	desc = "Fires when an enemy is under your crosshair",
	long = "Clicks for you while an enemy that passes the Targets filter is under the crosshair and visible. With a key set, only while the key is held.",
	keywords = "trigger auto shoot",
	settings = {
		{ key = "key", type = "keybind", name = "Only while held (none = always)", default = "None" },
		{ key = "radius", type = "slider", name = "Crosshair radius", min = 2, max = 60, step = 1, suffix = " px", default = 10 },
		{ key = "delay", type = "slider", name = "Reaction delay", min = 0, max = 400, step = 10, suffix = " ms", default = 60 },
		{ key = "rate", type = "slider", name = "Max clicks per second", min = 1, max = 20, step = 1, default = 8 },
	},
	status = function(cfg)
		if not cfg.enabled then return "" end
		return seenAt and "target" or "waiting"
	end,
	start = function(cfg)
		Scheduler.heartbeat("trigger", function()
			if not cfg.enabled or State.menuOpen or Keys.typing() or (cfg.key ~= "None" and not Keys.isDown(cfg.key)) then
				seenAt = nil
				return
			end
			local t = Pick.best({ fov = cfg.radius, part = "Closest", wallCheck = true })
			if not t then seenAt = nil; return end
			local now = os.clock()
			seenAt = seenAt or now
			if now - seenAt >= cfg.delay / 1000 and now - lastShot >= 1 / cfg.rate then
				lastShot = now
				click()
			end
		end, 60)
	end,
	onToggle = function(on)
		if not on then seenAt = nil end
	end,
	stop = function()
		seenAt = nil
		if holding then pcall(press, false); holding = false end
	end,
})
