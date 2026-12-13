-- Two combat entries without a switch of their own: the Targets filter (who aim / silent / trigger may shoot) and the Target card
-- (who you are on right now, under the crosshair).
local U = __import("core/util")
local Features = __import("core/features")
local Scheduler = __import("core/scheduler")
local State = __import("core/state")
local Rob = __import("game/rob")
local Theme = __import("ui/theme")
local Overlay = __import("ui/overlay")

Features.add({
	id = "targets", page = "combat", section = "Filter", name = "Targets", toggle = false,
	desc = "Who aimbot, silent aim and triggerbot may shoot",
	long = "Auto follows your role: Police shoot Criminals, Criminals shoot Police, Civilians shoot anyone. Everyone ignores roles.",
	keywords = "team friendly filter role police criminal civilian npc",
	settings = {
		{ key = "mode", type = "choice", name = "Mode", options = { "Auto", "Everyone" }, default = "Auto" },
		{ type = "chips", name = "Also shoot", keys = { { "civilians", "Civilians" }, { "criminals", "Other criminals" }, { "npcs", "NPCs" } } },
		{ type = "chips", name = "Never shoot", keys = { { "skipDowned", "Knocked / surrendered" }, { "skipImmune", "Spawn immune" }, { "skipFriends", "Friends" } } },
		{ key = "maxDist", type = "slider", name = "Max distance", min = 50, max = 3000, step = 50, suffix = " studs", default = 1500 },
	},
	status = function(cfg) return cfg.mode == "Auto" and ("as " .. Rob.MyRole()) or "everyone" end,
})

local card
local function build()
	local g = Overlay.gui()
	local f = U.new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(190, 48), BorderSizePixel = 0, Visible = false, Parent = g },
		{ U.corner(8), U.pad(10, 10, 7, 7) })
	f.BackgroundColor3 = Theme.c.panel
	f.BackgroundTransparency = 0.08
	local st = U.stroke(Theme.c.stroke); st.Parent = f
	local name = U.new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -50, 0, 16), Font = Theme.semi, TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Theme.c.text, Parent = f })
	local dist = U.new("TextLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), BackgroundTransparency = 1, Size = UDim2.new(0, 50, 0, 16),
		Font = Theme.font, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Theme.c.sub, Parent = f })
	local sub = U.new("TextLabel", { Position = UDim2.fromOffset(0, 17), BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 12), Font = Theme.font, TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.c.sub, Parent = f })
	local track = U.new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 3), BorderSizePixel = 0,
		BackgroundColor3 = Theme.c.elem, Parent = f }, { U.corner(2) })
	local fill = U.new("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, BackgroundColor3 = Theme.c.good, Parent = track }, { U.corner(2) })
	card = { f = f, name = name, dist = dist, sub = sub, fill = fill }
end

return Features.add({
	id = "targetcard", page = "combat", section = "Display", name = "Target card", default = true,
	desc = "Shows who you're locked on, under the crosshair",
	long = "A small card under the crosshair with the aimbot or silent-aim target: name, role, weapon, health and distance.",
	settings = {
		{ key = "offset", type = "slider", name = "Distance below crosshair", min = 20, max = 300, step = 5, suffix = " px", default = 70 },
	},
	start = function(cfg)
		build()
		Scheduler.render("targetcard", function()
			local t = cfg.enabled and (State.aimTarget or State.silentTarget)
			if not t or not t.u.model.Parent then card.f.Visible = false; return end
			local u = t.u
			local cam = workspace.CurrentCamera
			local c = cam.ViewportSize
			card.f.Position = UDim2.fromOffset(c.X / 2, c.Y / 2 + cfg.offset)
			local role = Rob.RoleOf(u.plr, u.model)
			card.name.Text = u.name
			card.name.TextColor3 = Rob.ROLE_COLOR[role] or Theme.c.text
			local w = u.model:GetAttribute("Weapon")
			card.sub.Text = role .. ((type(w) == "string" and w ~= "") and ("  ·  " .. w) or "")
			local me = Rob.MyRoot()
			card.dist.Text = me and u.root and (math.floor((u.root.Position - me.Position).Magnitude) .. "m") or ""
			local hp = u.hum and math.clamp(u.hum.Health / math.max(u.hum.MaxHealth, 1), 0, 1) or 0
			card.fill.Size = UDim2.fromScale(hp, 1)
			card.fill.BackgroundColor3 = Theme.c.bad:Lerp(Theme.c.good, hp)
			card.f.Visible = true
		end, 20)
	end,
	onToggle = function(on) if not on and card then card.f.Visible = false end end,
	stop = function() if card then card.f:Destroy(); card = nil end end,
})
