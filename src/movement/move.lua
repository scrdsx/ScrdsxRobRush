-- Movement: speed, fly, noclip, infinite jump, and the anti-cheat watcher.
-- Rob Rush's anti-cheat (from the dump): the server checks your position. When it doesn't like it, it fires RRACGuardEvent
-- ("lock" or "blocked", seconds) and the game shows "Actions paused - your position could not be checked" - you can't loot or use
-- prompts until it runs out; "clear" ends it. The thresholds are server-side and not in the dump, so the AC watcher tells you when
-- you tripped it: lower speed / fly speed until it stays quiet.
local U = __import("core/util")
local Features = __import("core/features")
local Scheduler = __import("core/scheduler")
local Keys = __import("core/keys")
local State = __import("core/state")
local Maid = __import("core/maid")

local lp = U.lp
local maid = Maid.new()

local function hum()
	local ch = lp.Character
	return ch and ch:FindFirstChildOfClass("Humanoid"), ch and ch:FindFirstChild("HumanoidRootPart")
end

-- AC WATCHER -----------------------------------------------------------------------------------------------------------------------
local ac = { untilT = 0, trips = 0 }
State.acLocked = function() return os.clock() < ac.untilT end

Features.add({
	id = "acwatch", page = "movement", section = "Safety", name = "Anti-cheat watcher", default = true,
	desc = "Warns you when the game pauses your actions",
	long = "Listens for the game's own anti-cheat message. When your movement trips it you get a warning with how long actions are paused, and \"Stop movement on trip\" turns speed and fly off for you.",
	keywords = "anticheat ac lock paused safety",
	settings = {
		{ key = "stopOnTrip", type = "toggle", name = "Stop movement on trip", default = true },
	},
	status = function(c)
		if not c.enabled then return "" end
		local left = ac.untilT - os.clock()
		return left > 0 and ("PAUSED " .. math.ceil(left) .. "s") or (ac.trips .. " trips")
	end,
	start = function(c)
		task.spawn(function()
			local ev = U.RS:WaitForChild("RRACGuardEvent", 60)
			if not ev then return end
			maid:give(ev.OnClientEvent:Connect(function(kind, secs)
				if kind == "clear" then ac.untilT = 0; return end
				if kind ~= "lock" and kind ~= "blocked" then return end
				ac.trips = ac.trips + 1
				ac.untilT = os.clock() + (type(secs) == "number" and secs or 10)
				if not c.enabled then return end
				State.notify(("<b>Anti-cheat tripped</b>: actions paused %ss"):format(type(secs) == "number" and math.ceil(secs) or "?"), "bad", 5)
				if c.stopOnTrip then
					Features.setEnabled("speed", false)
					Features.setEnabled("fly", false)
				end
			end))
		end)
	end,
	stop = function() maid:clean() end,
})

-- SPEED ----------------------------------------------------------------------------------------------------------------------------
-- adds distance along your move direction each frame (the game's own WalkSpeed / sprint stays untouched)
Features.add({
	id = "speed", page = "movement", section = "Move", name = "Speed",
	desc = "Run faster than the game lets you",
	long = "Pushes you along the direction you walk, on top of normal running. Big values trip the anti-cheat; keep the watcher on.",
	keywords = "speed walkspeed fast run",
	settings = {
		{ key = "extra", type = "slider", name = "Extra speed", min = 2, max = 120, step = 2, suffix = " studs/s", default = 14 },
		{ key = "hold", type = "keybind", name = "Only while held (none = always)", default = "None" },
	},
	status = function(c) return c.enabled and ("+" .. c.extra) or "" end,
	start = function(c)
		Scheduler.heartbeat("speed", function(dt)
			if not c.enabled or (c.hold ~= "None" and not Keys.isDown(c.hold)) or Keys.typing() then return end
			local h, root = hum()
			if not (h and root) or h.Health <= 0 then return end
			local dir = h.MoveDirection
			if dir.Magnitude < 0.05 then return end
			root.CFrame = root.CFrame + dir.Unit * c.extra * math.min(dt, 0.1)
		end)
	end,
})

-- FLY ------------------------------------------------------------------------------------------------------------------------------
local flying = false
Features.add({
	id = "fly", page = "movement", section = "Move", name = "Fly",
	desc = "WASD to fly, Space up, Ctrl down",
	long = "Flies where the camera looks. Space goes up, Left Ctrl goes down. Gravity is cancelled while it's on.",
	keywords = "fly flight air",
	settings = {
		{ key = "speed", type = "slider", name = "Fly speed", min = 10, max = 200, step = 5, suffix = " studs/s", default = 50 },
	},
	status = function(c) return c.enabled and (c.speed .. " studs/s") or "" end,
	start = function(c)
		Scheduler.heartbeat("fly", function()
			if not c.enabled then
				if flying then
					flying = false
					local h = hum()
					if h then pcall(h.ChangeState, h, Enum.HumanoidStateType.Freefall) end
				end
				return
			end
			local h, root = hum()
			if not (h and root) or h.Health <= 0 then return end
			flying = true
			local cam = workspace.CurrentCamera
			local move = Vector3.zero
			if not Keys.typing() then
				local look, right = cam.CFrame.LookVector, cam.CFrame.RightVector
				if U.UIS:IsKeyDown(Enum.KeyCode.W) then move = move + look end
				if U.UIS:IsKeyDown(Enum.KeyCode.S) then move = move - look end
				if U.UIS:IsKeyDown(Enum.KeyCode.D) then move = move + right end
				if U.UIS:IsKeyDown(Enum.KeyCode.A) then move = move - right end
				if U.UIS:IsKeyDown(Enum.KeyCode.Space) then move = move + Vector3.yAxis end
				if U.UIS:IsKeyDown(Enum.KeyCode.LeftControl) then move = move - Vector3.yAxis end
			end
			root.AssemblyLinearVelocity = move.Magnitude > 0 and move.Unit * c.speed or Vector3.zero
		end)
	end,
})

-- NOCLIP ---------------------------------------------------------------------------------------------------------------------------
local touched = setmetatable({}, { __mode = "k" })
local function restoreCollide()
	for p, v in pairs(touched) do pcall(function() p.CanCollide = v end) end
	table.clear(touched)
end
Features.add({
	id = "noclip", page = "movement", section = "Move", name = "Noclip",
	desc = "Walk through walls and doors",
	long = "Turns collision off on your character every physics step. Walking through a locked door gets you inside without opening it; the anti-cheat may still flag big jumps in position.",
	keywords = "noclip walls phase",
	start = function(c)
		maid:give(U.RunService.Stepped:Connect(function()
			if not c.enabled then return end
			local ch = lp.Character
			if not ch then return end
			for _, p in ipairs(ch:GetDescendants()) do
				if p:IsA("BasePart") and p.CanCollide then
					if touched[p] == nil then touched[p] = true end
					p.CanCollide = false
				end
			end
		end))
	end,
	onToggle = function(on) if not on then restoreCollide() end end,
	stop = restoreCollide,
})

-- INFINITE JUMP --------------------------------------------------------------------------------------------------------------------
Features.add({
	id = "infjump", page = "movement", section = "Move", name = "Infinite jump",
	desc = "Jump again in mid-air",
	keywords = "jump air climb",
	start = function(c)
		maid:give(U.UIS.JumpRequest:Connect(function()
			if not c.enabled then return end
			local h = hum()
			if h and h.Health > 0 then pcall(h.ChangeState, h, Enum.HumanoidStateType.Jumping) end
		end))
	end,
})

Features.onUnload(function()
	maid:clean()
	restoreCollide()
	if flying then
		local h = hum()
		if h then pcall(h.ChangeState, h, Enum.HumanoidStateType.Freefall) end
	end
end)

return true
