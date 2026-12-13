-- UI theme: the colour tokens every part of the window is drawn with, and the maths that turns two picked colours (accent, background)
-- into a whole palette. ui/window.lua applies a palette (every bound colour is recomputed).
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local function pickFont(n, fb) local ok, f = pcall(function() return Enum.Font[n] end); return (ok and f) or fb end
local T = {
	-- v7 "Slate": cool graphite surfaces, crisp hairlines, a cold ice-blue accent. Flat (no glow, no wash), tighter corners.
	bg = Color3.fromRGB(12, 13, 16),
	side = Color3.fromRGB(16, 17, 21),
	panel = Color3.fromRGB(20, 22, 27),
	elem = Color3.fromRGB(28, 31, 37),
	hover = Color3.fromRGB(36, 40, 48),
	stroke = Color3.fromRGB(34, 37, 44),
	text = Color3.fromRGB(232, 236, 244),
	sub = Color3.fromRGB(150, 158, 174),
	dim = Color3.fromRGB(96, 104, 120),
	accent = Color3.fromRGB(122, 162, 255),
	accentDim = Color3.fromRGB(28, 36, 58),
	off = Color3.fromRGB(52, 57, 67),
	chip = Color3.fromRGB(196, 214, 255),
	gradA = Color3.fromRGB(96, 136, 255),
	gradB = Color3.fromRGB(150, 196, 255),
	strokeOn = Color3.fromRGB(62, 86, 148),
	font = pickFont("BuilderSansMedium", Enum.Font.Gotham),
	bold = pickFont("BuilderSansBold", Enum.Font.GothamBold),
	semi = pickFont("BuilderSansBold", Enum.Font.GothamBold),
	-- corner radii (v7 is sharper than Mocha)
	rWin = 10, rCard = 8, rRow = 6, rCtl = 5,
}

local Theme = { T = T }
local PALETTE_KEYS = { "accent", "accentDim", "chip", "gradA", "gradB", "strokeOn", "bg", "side", "panel", "elem", "hover", "stroke", "off", "dim" }
local function lift(c, d) return Color3.fromRGB(math.clamp(c.R * 255 + d, 0, 255), math.clamp(c.G * 255 + d, 0, 255), math.clamp(c.B * 255 + d, 0, 255)) end
local DEFAULT_P = {}
for _, k in ipairs(PALETTE_KEYS) do DEFAULT_P[k] = T[k] end
local curP = {}
for k, v in pairs(DEFAULT_P) do curP[k] = v end

-- every colour of the theme derived from two picked colours
function Theme.Palette(accent, bg)
	if not accent and not bg then return DEFAULT_P end
	accent, bg = accent or DEFAULT_P.accent, bg or DEFAULT_P.bg
	return {
		accent = accent, accentDim = bg:Lerp(accent, .16), chip = accent:Lerp(WHITE, .45), gradA = accent:Lerp(BLACK, .15),
		gradB = accent:Lerp(WHITE, .3), strokeOn = bg:Lerp(accent, .42),
		bg = bg, side = lift(bg, 4), panel = lift(bg, 8), elem = lift(bg, 16), hover = lift(bg, 24), stroke = lift(bg, 22), off = lift(bg, 40), dim = lift(bg, 84),
	}
end

local function ckey(c) return math.floor(c.R * 255 + .5) .. "," .. math.floor(c.G * 255 + .5) .. "," .. math.floor(c.B * 255 + .5) end

-- recolour everything under root whose colour is a key of map (key -> new Color3); used for the HUD pieces outside the window
function Theme.Remap(root, map)
	local function fix(c) return map[ckey(c)] end
	local function visit(o)
		pcall(function()
			if o:IsA("GuiObject") then
				local n = fix(o.BackgroundColor3); if n then o.BackgroundColor3 = n end
				if o:IsA("ImageLabel") or o:IsA("ImageButton") then local ic = fix(o.ImageColor3); if ic then o.ImageColor3 = ic end end
				if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then local t = fix(o.TextColor3); if t then o.TextColor3 = t end end
			elseif o:IsA("UIStroke") then
				local n = fix(o.Color); if n then o.Color = n end
			end
		end)
	end
	visit(root)
	for _, o in ipairs(root:GetDescendants()) do visit(o) end
end

function Theme.PaletteMap(old, new_)
	local map = {}
	for _, k in ipairs(PALETTE_KEYS) do
		if old[k] and new_[k] and ckey(old[k]) ~= ckey(new_[k]) then map[ckey(old[k])] = new_[k] end
	end
	return map
end

Theme.KEYS, Theme.cur = PALETTE_KEYS, curP
return Theme
