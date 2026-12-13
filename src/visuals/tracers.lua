-- Bullet tracers: a fading beam for every pellet you fire, from the shot start (or your hand) to where the game's own ray stopped,
-- plus an optional dot where it hit. Read from the shared shot hook (castPellet returns the hit and the ray start), so the line is
-- exactly the ray the game sent to the server. Local only: nobody else sees them.
-- Parts live under the camera with CanQuery off, so neither the game's raycasts nor ours can hit them.
local U = __import("core/util")
local Features = __import("core/features")
local ShotHook = __import("combat/shothook")

local lp = U.lp
local cfg
local live = {} -- parts on screen, oldest first
local MAX = 80
local TS = game:GetService("TweenService")

local function part(shape)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Shape = shape or Enum.PartType.Block
	p.Name = "ScrdsxTracer"
	return p
end

local function keep(p)
	live[#live + 1] = p
	while #live > MAX do
		local old = table.remove(live, 1)
		pcall(old.Destroy, old)
	end
	local info = TweenInfo.new(cfg.time, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TS:Create(p, info, { Transparency = 1 }):Play()
	task.delay(cfg.time + 0.05, function()
		local i = table.find(live, p)
		if i then table.remove(live, i) end
		pcall(p.Destroy, p)
	end)
end

local function draw(from, to, hit)
	local cam = workspace.CurrentCamera
	if not cam then return end
	if cfg.from == "Hand" then
		local ch = lp.Character
		local hand = ch and (ch:FindFirstChild("RightHand") or ch:FindFirstChild("Right Arm"))
		if hand then from = hand.Position end
	end
	local len = (to - from).Magnitude
	if len < 0.5 then return end
	local beam = part()
	beam.Color = cfg.color
	beam.Transparency = 0.1
	beam.Size = Vector3.new(cfg.width, cfg.width, len)
	beam.CFrame = CFrame.lookAt((from + to) / 2, to)
	beam.Parent = cam
	keep(beam)
	if cfg.hits and hit then
		local dot = part(Enum.PartType.Ball)
		dot.Color = cfg.hitColor
		dot.Transparency = 0.05
		dot.Size = Vector3.new(0.6, 0.6, 0.6)
		dot.CFrame = CFrame.new(to)
		dot.Parent = cam
		keep(dot)
	end
end

ShotHook.pellet(function(from, dir, hit, res)
	if not (cfg and cfg.enabled) or typeof(from) ~= "Vector3" or typeof(dir) ~= "Vector3" then return end
	local to = hit and hit.Position or (from + dir * (res.range or 300))
	draw(from, to, hit ~= nil)
end)

local function clear()
	for _, p in ipairs(live) do pcall(p.Destroy, p) end
	table.clear(live)
end

return Features.add({
	id = "tracers", page = "visuals", section = "World", name = "Bullet tracers",
	desc = "A fading line for every shot you fire",
	long = "Draws the exact ray the game sent to the server for each bullet or pellet, and a dot where it hit. Only you see them.",
	keywords = "tracer bullet line beam hit marker",
	settings = {
		{ key = "color", type = "color", name = "Colour", default = Color3.fromRGB(194, 200, 255) },
		{ key = "width", type = "slider", name = "Width", min = 0.05, max = 0.6, step = 0.05, suffix = " studs", default = 0.15 },
		{ key = "time", type = "slider", name = "Fade time", min = 0.2, max = 4, step = 0.1, suffix = " s", default = 1.2 },
		{ key = "from", type = "choice", name = "Start at", options = { "Shot", "Hand" }, default = "Hand" },
		{ key = "hits", type = "toggle", name = "Hit dot", default = true },
		{ key = "hitColor", type = "color", name = "Hit dot colour", default = Color3.fromRGB(255, 110, 130) },
	},
	status = function(c) return c.enabled and (ShotHook.installed() and "" or "hook missing") or "" end,
	start = function(c) cfg = c end,
	onToggle = function(on)
		ShotHook.want("tracers", on)
		if not on then clear() end
	end,
	stop = clear,
})
