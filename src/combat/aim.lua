-- Aimbot (hold a key: the camera or the mouse turns to the best enemy inside the FOV circle) and an optional triggerbot.
-- Rob Rush shoots along the camera CFrame (GunFeel.computeShot(cfg, hand, stance, camera.CFrame, aimed, filter)), so turning the camera is
-- what aims the gun. The game builds its own camera (shoulder / first person) at the Camera render priority; this binds one step after it.
--   Camera method  lerps workspace.CurrentCamera.CFrame toward the target. Speed is a rate per second (frame-rate independent): 30 = snap.
--   Mouse method   mousemoverel toward the target (needs the executor function); use it if the camera method gets overwritten by the game.
-- Triggerbot: clicks the left mouse button through VirtualInputManager (Roblox only, never reaches Windows) while an enemy is under the
-- crosshair. Click and release are paired; disabling it or losing the target never leaves the button held.
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Pick = __import("combat/pick")

local Aim = {
	Enabled = false, Key = "Right mouse", Part = "Head", FOV = 160, Speed = 16, Method = "Camera", WallCheck = true, Sticky = true, MaxDist = 600,
	ShowFOV = true, FovColor = Color3.fromRGB(122, 162, 255),
	Trigger = false, TriggerFOV = 14, FireRate = 10,
	Target = nil, Info = "off", MenuOpen = function() return false end,
}
Aim.Keys = { "Right mouse", "Left mouse", "Left Alt", "Left Ctrl", "E", "Q", "C", "X", "Always" }
Aim.Parts = { "Head", "Torso", "Closest" }
Aim.Methods = { "Camera", "Mouse" }

local BIND = "ScrdsxRobRushAim"
local circle, bound, trigThread, vim
local locked

local function keyDown()
	local k = Aim.Key
	if k == "Always" then return true end
	if k == "Right mouse" then return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) end
	if k == "Left mouse" then return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) end
	if k == "Left Alt" then return UIS:IsKeyDown(Enum.KeyCode.LeftAlt) end
	if k == "Left Ctrl" then return UIS:IsKeyDown(Enum.KeyCode.LeftControl) end
	local kc = Enum.KeyCode[k]
	return kc and UIS:IsKeyDown(kc) or false
end

local function step(dt)
	local cam = workspace.CurrentCamera
	if not (cam and circle) then return end
	local c = Pick.Center()
	local active = Aim.Enabled and keyDown() and not Aim.MenuOpen() and not UIS:GetFocusedTextBox()
	circle:Update(Aim.Enabled and Aim.ShowFOV, Aim.FOV, c, locked and Color3.fromRGB(120, 230, 160) or Aim.FovColor)
	if not active then locked, Aim.Target = nil, nil; Aim.Info = Aim.Enabled and "idle (hold " .. Aim.Key .. ")" or "off"; return end
	local t = Pick.Best({ fov = Aim.FOV, part = Aim.Part, wallCheck = Aim.WallCheck, maxDist = Aim.MaxDist, lock = Aim.Sticky and locked or nil })
	if not t then locked, Aim.Target = nil, nil; Aim.Info = "no target"; return end
	locked, Aim.Target = t.u, t
	local pos = t.part.Position
	local alpha = Aim.Speed >= 30 and 1 or (1 - math.exp(-Aim.Speed * dt))
	if Aim.Method == "Mouse" and mousemoverel then
		local sp = cam:WorldToViewportPoint(pos)
		mousemoverel((sp.X - c.X) * alpha, (sp.Y - c.Y) * alpha)
	else
		cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(cam.CFrame.Position, pos), alpha)
	end
	Aim.Info = "locked on " .. t.u.name
end

-- TRIGGERBOT -----------------------------------------------------------------------------------------------------------------------
local function click()
	vim = vim or game:GetService("VirtualInputManager")
	local c = Pick.Center()
	pcall(function() vim:SendMouseButtonEvent(c.X, c.Y, 0, true, game, 0) end)
	task.delay(0.03, function() pcall(function() vim:SendMouseButtonEvent(c.X, c.Y, 0, false, game, 0) end) end)
end

local function startTrigger()
	if trigThread then return end
	trigThread = task.spawn(function()
		while true do
			task.wait(1 / math.clamp(Aim.FireRate, 1, 30))
			if Aim.Trigger and not Aim.MenuOpen() and not UIS:GetFocusedTextBox() then
				local t = Pick.Best({ fov = Aim.TriggerFOV, part = "Closest", wallCheck = true, maxDist = Aim.MaxDist })
				if t then click() end
			end
		end
	end)
end

function Aim.Start()
	if bound then return end
	circle = Pick.NewCircle(3)
	bound = true
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, function(dt)
		local ok, err = pcall(step, dt)
		if not ok and Aim.Info ~= "error" then Aim.Info = "error"; warn("[aim] " .. tostring(err)) end
	end)
	startTrigger()
end

function Aim.Destroy()
	Aim.Enabled, Aim.Trigger = false, false
	if bound then pcall(function() RunService:UnbindFromRenderStep(BIND) end); bound = nil end
	if trigThread then pcall(task.cancel, trigThread); trigThread = nil end
	if circle then circle:Destroy(); circle = nil end
end

return Aim
