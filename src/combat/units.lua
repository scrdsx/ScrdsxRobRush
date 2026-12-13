-- Every fighter on the map: player characters (direct children of Workspace, one Model per player) and the RRNpcs civilians.
-- Units.List() -> array of { model, plr (nil for NPCs), name, npc }. Kept up to date by a 1 s sweep (cheap: two GetChildren calls) plus
-- ChildAdded on Workspace, because a character gets its Humanoid a moment after it is parented.
local Players = game:GetService("Players")
local lp = Players.LocalPlayer

local Units = {}
local byModel = {}  -- model -> unit
local list = {}     -- array, rebuilt when the set changes
local dirty = true
local conns = {}
local running = false

local function consider(m)
	if byModel[m] or not m:IsA("Model") or m == lp.Character then return end
	if not m:FindFirstChildOfClass("Humanoid") then return end
	local plr = Players:GetPlayerFromCharacter(m)
	byModel[m] = { model = m, plr = plr, name = plr and plr.DisplayName or m.Name, npc = plr == nil }
	dirty = true
end

local function sweep()
	for _, c in ipairs(workspace:GetChildren()) do consider(c) end
	local npcs = workspace:FindFirstChild("RRNpcs")
	if npcs then for _, c in ipairs(npcs:GetChildren()) do consider(c) end end
	for m in pairs(byModel) do
		if not m.Parent or m == lp.Character then byModel[m] = nil; dirty = true end
	end
end

function Units.List()
	if dirty then
		table.clear(list)
		for m, u in pairs(byModel) do
			if m.Parent and m ~= lp.Character then
				if not u.plr and u.npc then -- a model can be claimed by a player after it was first seen
					local plr = Players:GetPlayerFromCharacter(m)
					if plr then u.plr, u.name, u.npc = plr, plr.DisplayName, false end
				end
				list[#list + 1] = u
			end
		end
		dirty = false
	end
	return list
end

function Units.Of(model) return byModel[model] end

function Units.Start()
	if running then return end
	running = true
	sweep()
	conns[#conns + 1] = workspace.ChildAdded:Connect(function(c) task.defer(consider, c) end)
	task.spawn(function()
		while running do
			task.wait(1)
			pcall(sweep)
		end
	end)
end

function Units.Destroy()
	running = false
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	table.clear(conns)
	table.clear(byModel); table.clear(list)
end

return Units
