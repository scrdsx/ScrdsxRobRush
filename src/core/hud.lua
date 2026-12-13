-- HUD style (v7 "Slate"): one look for every on-screen panel outside the menu (match card, hit log). Flat graphite, a faint
-- ice-blue hairline, cool white text. No gradients.
local Theme = __import("ui/theme")

local Hud = {
	BG = Color3.fromRGB(14, 15, 19),
	BG_T = 0.1,
	TEXT = Color3.fromRGB(232, 236, 244),
	SUB = Color3.fromRGB(140, 148, 164),
	OFF = Color3.fromRGB(52, 57, 67),
	EDGE = Color3.fromRGB(122, 162, 255),
	FONT = Enum.Font.BuilderSansMedium,
	BOLD = Enum.Font.BuilderSansBold,
}

function Hud.Accent() return Theme.T.accent end

-- makes a frame a HUD card: corner (pill when no radius), a faint accent hairline. Returns the UIStroke (tint it for state).
-- noGradient is kept for old callers; there is no gradient any more.
function Hud.Glass(f, radius, _noGradient)
	f.BackgroundColor3 = Hud.BG
	f.BackgroundTransparency = Hud.BG_T
	f.BorderSizePixel = 0
	local c = Instance.new("UICorner"); c.CornerRadius = radius and UDim.new(0, radius) or UDim.new(0, 6); c.Parent = f
	local st = Instance.new("UIStroke"); st.Color = Hud.EDGE; st.Transparency = 0.84; st.Thickness = 1; st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; st.Parent = f
	return st
end

return Hud
