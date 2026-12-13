-- Silent aim + no spread, done at the one place the game builds a shot.
-- CombatClient fires with   GunFeel.computeShot(weaponCfg, handPos, stance, camera.CFrame, aimed, filterList)
-- and reads `computeShot` off the GunFeel table on every shot, so replacing that field in the module table redirects every shot:
--   * silent aim: the camera CFrame handed to computeShot is swapped for one that looks at the target; the game's own spread, recoil
--     pattern, muzzle start and wall logic then run around that direction. The real camera never moves.
--   * no spread: after computeShot, the shot direction and every pellet direction are set to the aim direction.
-- The game then raycasts (GunFeel.castPellet) and sends  Combat:FireServer("shoot", origin, positions, instances, carInfo).
-- NOT VERIFIED against the live server: the server may check the reported hit against line of sight. Keep Wall check on.
-- Needs `require` to hand back the game's cached module table (normal in executors); Info says when the first shot went through the hook.
local RunService = game:GetService("RunService")
local Rob = __import("game/rob")
local Pick = __import("combat/pick")

local Silent = {
	Enabled = false, FOV = 140, Part = "Head", HitChance = 100, HeadChance = 100, WallCheck = true, ShowFOV = true, MaxDist = 600,
	FovColor = Color3.fromRGB(255, 120, 140),
	NoSpread = false,
	Info = "off", Shots = 0, Redirected = 0,
}
Silent.Parts = { "Head", "Torso", "Closest", "Random" }

local GF, orig
local current -- Pick result for this frame, read by the hook
local circle, conn
local lastPick = 0

local function partFor(t)
	if Silent.Part == "Random" then
		return (math.random(1, 100) <= Silent.HeadChance) and t.head or t.torso or t.head
	end
	return t.part
end

-- runs inside the game's fire path: must never yield and never error
local function wrapped(cfg, a2, a3, camCF, aimed, filter)
	Silent.Shots = Silent.Shots + 1
	local look = camCF
	local t = Silent.Enabled and current
	if t and typeof(camCF) == "CFrame" and t.u.model.Parent and math.random(1, 100) <= Silent.HitChance then
		local part = partFor(t)
		if part and part.Parent then
			look = CFrame.lookAt(camCF.Position, part.Position)
			Silent.Redirected = Silent.Redirected + 1
		end
	end
	local res = orig(cfg, a2, a3, look, aimed, filter)
	if Silent.NoSpread and type(res) == "table" and typeof(look) == "CFrame" then
		local d = look.LookVector
		res.dir = d
		if type(res.pellets) == "table" then
			for i = 1, #res.pellets do res.pellets[i] = d end
		end
	end
	return res
end

-- installs the hook once; returns ok, why
function Silent.EnsureHook()
	if GF then return true end
	local mod = Rob.Remote("RobRushWeapons.GunFeel")
	if not (mod and mod:IsA("ModuleScript")) then return false, "ReplicatedStorage.RobRushWeapons.GunFeel not found" end
	local ok, t = pcall(require, mod)
	if not (ok and type(t) == "table" and type(t.computeShot) == "function") then return false, "GunFeel.computeShot not found (module changed?)" end
	GF, orig = t, t.computeShot
	t.computeShot = wrapped
	return true
end

local function frame()
	if not circle then return end
	local cam = workspace.CurrentCamera
	if not cam then return end
	local on = Silent.Enabled
	local now = os.clock()
	if not on then current = nil
	elseif now - lastPick >= 0.05 then -- 20 Hz is plenty for a shot target and keeps the raycasts cheap
		lastPick = now
		current = Pick.Best({ fov = Silent.FOV, part = Silent.Part == "Random" and "Closest" or Silent.Part, wallCheck = Silent.WallCheck, maxDist = Silent.MaxDist })
	end
	circle:Update(on and Silent.ShowFOV, Silent.FOV, Pick.Center(), current and Color3.fromRGB(120, 230, 160) or Silent.FovColor)
	if not GF then Silent.Info = on and "hook not installed" or "off"
	elseif on or Silent.NoSpread then
		Silent.Info = ("on%s | shots %d | redirected %d%s"):format(current and (" -> " .. current.u.name) or "", Silent.Shots, Silent.Redirected,
			Silent.Shots == 0 and " (fire once to confirm the hook)" or "")
	else Silent.Info = "off" end
end

function Silent.SetEnabled(v)
	if v then
		local ok, why = Silent.EnsureHook()
		if not ok then Silent.Info = why; return false, why end
	end
	Silent.Enabled = v
	return true
end

-- no spread works through the same hook
function Silent.SetNoSpread(v)
	if v then
		local ok, why = Silent.EnsureHook()
		if not ok then Silent.Info = why; return false, why end
	end
	Silent.NoSpread = v
	return true
end

function Silent.Start()
	if conn then return end
	circle = Pick.NewCircle(3)
	conn = RunService.RenderStepped:Connect(function()
		local ok, err = pcall(frame)
		if not ok and Silent.Info ~= "error" then Silent.Info = "error"; warn("[silent] " .. tostring(err)) end
	end)
end

function Silent.Destroy()
	Silent.Enabled, Silent.NoSpread = false, false
	if conn then pcall(function() conn:Disconnect() end); conn = nil end
	if GF and orig and GF.computeShot == wrapped then GF.computeShot = orig end -- someone else may have hooked on top: leave theirs alone
	GF, orig = nil, nil
	if circle then circle:Destroy(); circle = nil end
end

return Silent
