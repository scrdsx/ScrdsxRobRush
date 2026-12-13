-- Status card (top left): your role, what the aimbot / silent aim are doing, loot counters. One small Slate card, updated 4x a second.
local Pick = __import("combat/pick")
local Hud = __import("core/hud")
local Aim = __import("combat/aim")
local Silent = __import("combat/silent")
local Loot = __import("game/loot")
local Rob = __import("game/rob")

local X = { Enabled = false }
local gui, card, label, running

local ROLE_COL = { Police = "6096ff", Criminal = "ff5c6e", Civilian = "aab0be" }

local function text()
	local role = Rob.MyRole()
	local aim = Aim.Enabled and Aim.Info or "off"
	local sil = Silent.Enabled and "on" or "off"
	return ('<font color="#8c94a4">ROLE</font>  <font color="#%s">%s</font>\n<font color="#8c94a4">AIM</font>  %s\n<font color="#8c94a4">SILENT</font>  %s  <font color="#8c94a4">redirected</font> %d\n<font color="#8c94a4">LOOT</font>  pressed %d  takeall %d')
		:format(ROLE_COL[role] or "e8ecf4", role, aim, sil, Silent.Redirected, Loot.Pressed, Loot.Taken)
end

function X.SetEnabled(v)
	X.Enabled = v
	if card then card.Visible = v end
end

function X.Start()
	if gui then return end
	gui = Instance.new("ScreenGui")
	gui.Name = tostring(math.random(1e6, 9e6)); gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 4
	gui.Parent = Pick.GuiParent()
	card = Instance.new("Frame")
	card.Position = UDim2.fromOffset(16, 150); card.Size = UDim2.fromOffset(210, 84); card.Visible = X.Enabled; card.Parent = gui
	Hud.Glass(card, 6)
	label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1; label.Position = UDim2.fromOffset(10, 6); label.Size = UDim2.new(1, -20, 1, -12)
	label.Font = Hud.FONT; label.TextSize = 13; label.TextColor3 = Hud.TEXT; label.RichText = true
	label.TextXAlignment = Enum.TextXAlignment.Left; label.TextYAlignment = Enum.TextYAlignment.Top; label.Text = ""; label.Parent = card
	running = true
	task.spawn(function()
		while running do
			if X.Enabled then pcall(function() label.Text = text() end) end
			task.wait(0.25)
		end
	end)
end

function X.Destroy()
	running = false
	if gui then pcall(function() gui:Destroy() end); gui = nil end
end

return X
