-- Spinbot / anti-aim: turns your character's body every frame so other players see you spinning, jittering or facing away.
-- Shots don't care: Rob Rush aims from the camera (GunFeel.computeShot gets camera.CFrame), not from where your body faces.
-- Written at Heartbeat, after physics and right before the position is sent to the server, so the server copy is the spun one.
-- The game's shoulder camera may turn the body back for your own view each frame; what others see is the replicated rotation.
local U = __import("core/util")
local Features = __import("core/features")
local Scheduler = __import("core/scheduler")
local ShotHook = __import("combat/shothook")

local lp = U.lp
local yaw = 0
local touchedHum

local function restore()
	if touchedHum and touchedHum.Parent then touchedHum.AutoRotate = true end
	touchedHum = nil
end

return Features.add({
	id = "spin", page = "combat", section = "Anti-aim", name = "Spinbot",
	desc = "Spin, jitter or face away for everyone else",
	long = "Turns your body every frame. Other players see it; your aim is unaffected because shots come from the camera. Off while you sit in a car.",
	keywords = "spin spinbot antiaim anti aim jitter",
	settings = {
		{ key = "mode", type = "choice", name = "Mode", options = { "Spin", "Jitter", "Backwards" }, default = "Spin" },
		{ key = "speed", type = "slider", name = "Spin speed", min = 90, max = 3600, step = 90, suffix = "°/s", default = 1440 },
		{ key = "jitter", type = "slider", name = "Jitter angle", min = 10, max = 180, step = 5, suffix = "°", default = 90 },
		{ key = "pause", type = "toggle", name = "Stop spinning while shooting", default = true },
	},
	status = function(c) return c.enabled and c.mode or "" end,
	start = function(c)
		Scheduler.heartbeat("spin", function(dt)
			if not c.enabled then return end
			if c.pause and os.clock() - ShotHook.lastShot < 0.5 then restore(); return end
			local ch = lp.Character
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			local root = ch and ch:FindFirstChild("HumanoidRootPart")
			if not (hum and root) or hum.Health <= 0 or hum.SeatPart then restore(); return end
			if touchedHum ~= hum then restore(); touchedHum = hum end
			hum.AutoRotate = false
			local face
			if c.mode == "Spin" then
				yaw = (yaw + math.rad(c.speed) * dt) % (math.pi * 2)
				face = yaw
			elseif c.mode == "Jitter" then
				local look = workspace.CurrentCamera.CFrame.LookVector
				local base = math.atan2(-look.X, -look.Z)
				face = base + math.rad((math.random() * 2 - 1) * c.jitter)
			else
				local look = workspace.CurrentCamera.CFrame.LookVector
				face = math.atan2(-look.X, -look.Z) + math.pi
			end
			root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, face, 0)
		end)
	end,
	onToggle = function(on) if not on then restore() end end,
	stop = restore,
})
