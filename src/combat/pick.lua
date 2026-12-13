-- Shared target picker for the aimbot, silent aim and triggerbot: the valid enemy closest to the crosshair inside a pixel FOV.
-- Pick.Best{ fov, part = "Head"|"Torso"|"Closest"|"Random", wallCheck, maxDist, from, lock } -> { u, head, torso, part, d } or nil
--   lock: a unit that is already chosen (sticky aim); it is kept as long as it stays valid and visible, whatever the FOV says.
--   "Random" returns the head as `part`; silent aim re-rolls head / torso for every shot.
-- Crosshair = screen centre (the game shoots along the camera CFrame, see GunFeel.computeShot) unless Pick.UseMouse is set.
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer
local Targets = __import("combat/targets")
local Units = __import("combat/units")
local ESP = __import("visuals/esp")

local Pick = { UseMouse = false }

function Pick.GuiParent()
	local ok, h = pcall(function() return gethui and gethui() end)
	if ok and h then return h end
	ok, h = pcall(function() return game:GetService("CoreGui") end)
	if ok and h then return h end
	return lp:WaitForChild("PlayerGui")
end

function Pick.Center()
	local cam = workspace.CurrentCamera
	local vs = cam.ViewportSize
	if Pick.UseMouse and UIS.MouseBehavior ~= Enum.MouseBehavior.LockCenter then return UIS:GetMouseLocation() end
	return Vector2.new(vs.X / 2, vs.Y / 2)
end

local function torsoOf(ch) return ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso") or ch:FindFirstChild("HumanoidRootPart") end

local function screenDist(cam, part, c)
	local sp, on = cam:WorldToViewportPoint(part.Position)
	if not on or sp.Z <= 0 then return nil end
	return (Vector2.new(sp.X, sp.Y) - c).Magnitude
end

-- screen-space candidate only (no raycast): the wall check runs afterwards, nearest first, on at most WALL_TRIES units
local WALL_TRIES = 3
local function candidate(o, cam, c, origin, u)
	local ch = u.model
	local hrp = ch:FindFirstChild("HumanoidRootPart")
	if not hrp or (hrp.Position - origin).Magnitude > o.maxDist then return nil end
	local head, torso = ch:FindFirstChild("Head"), torsoOf(ch)
	local dh = head and screenDist(cam, head, c)
	local dt = torso and screenDist(cam, torso, c)
	local part, d
	if o.part == "Torso" then part, d = torso, dt
	elseif o.part == "Closest" then
		if dh and (not dt or dh <= dt) then part, d = head, dh else part, d = torso, dt end
	else part, d = head, dh end
	if not part or not d then return nil end
	if not (o.lock == u) and d > o.fov then return nil end
	return { u = u, head = head, torso = torso, part = part, d = d }
end

function Pick.Best(o)
	local cam = workspace.CurrentCamera
	if not cam then return nil end
	local c = Pick.Center()
	local from = o.from or cam.CFrame.Position
	local myHrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local origin = myHrp and myHrp.Position or from
	if o.lock and Targets.Valid(o.lock) then
		local r = candidate(o, cam, c, origin, o.lock)
		if r and (not o.wallCheck or ESP.CanSee(r.part, o.lock.model, from)) then return r end
	end
	local list = {}
	for _, u in ipairs(Units.List()) do
		if Targets.Valid(u) then
			local r = candidate(o, cam, c, origin, u)
			if r then list[#list + 1] = r end
		end
	end
	if #list == 0 then return nil end
	table.sort(list, function(x, y) return x.d < y.d end)
	if not o.wallCheck then return list[1] end
	for i = 1, math.min(#list, WALL_TRIES) do
		if ESP.CanSee(list[i].part, list[i].u.model, from) then return list[i] end
	end
	return nil
end

-- a thin ring on its own ScreenGui. circle:Update(visible, radius, centre, colour)
function Pick.NewCircle(order)
	local gui = Instance.new("ScreenGui")
	gui.Name = tostring(math.random(1e6, 9e6)); gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = order or 3
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Pick.GuiParent()
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(.5, .5); f.BackgroundTransparency = 1; f.BorderSizePixel = 0; f.Visible = false; f.Parent = gui
	Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
	local st = Instance.new("UIStroke"); st.Thickness = 1; st.Transparency = 0.35; st.Parent = f
	local self = {}
	function self:Update(visible, radius, centre, colour)
		if f.Visible ~= visible then f.Visible = visible end
		if visible then
			f.Size = UDim2.fromOffset(radius * 2, radius * 2)
			f.Position = UDim2.fromOffset(math.floor(centre.X + .5), math.floor(centre.Y + .5))
			st.Color = colour
		end
	end
	function self:Destroy() pcall(function() gui:Destroy() end) end
	return self
end

function Pick.Destroy() end

return Pick
