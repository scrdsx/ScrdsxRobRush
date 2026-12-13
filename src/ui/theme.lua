-- Colour tokens + presets. Every themed property is registered with Theme.bind(instance, property, token), so switching preset or
-- accent re-colours the whole UI in one pass (weak table: destroyed instances drop out by themselves).
local Theme = {}

local function pickFont(name, fallback)
	local ok, f = pcall(function() return Enum.Font[name] end)
	return (ok and f) or fallback
end
Theme.font = pickFont("BuilderSansMedium", Enum.Font.Gotham)
Theme.semi = pickFont("BuilderSansBold", Enum.Font.GothamMedium)
Theme.bold = pickFont("BuilderSansExtraBold", Enum.Font.GothamBold)
Theme.mono = pickFont("RobotoMono", Enum.Font.Code)

-- surfaces are shared; presets bring their background tint and a two-colour accent gradient
local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
Theme.PRESETS = {
	{ name = "Neon", accent = rgb(150, 92, 255), accent2 = rgb(255, 80, 200), bg = rgb(11, 9, 18) },
	{ name = "Ocean", accent = rgb(40, 200, 255), accent2 = rgb(90, 110, 255), bg = rgb(8, 11, 18) },
	{ name = "Sunset", accent = rgb(255, 150, 60), accent2 = rgb(255, 70, 130), bg = rgb(16, 10, 12) },
	{ name = "Toxic", accent = rgb(160, 255, 80), accent2 = rgb(30, 210, 170), bg = rgb(8, 14, 11) },
	{ name = "Blood", accent = rgb(255, 60, 80), accent2 = rgb(255, 150, 60), bg = rgb(15, 8, 9) },
	{ name = "Gold", accent = rgb(255, 205, 90), accent2 = rgb(255, 140, 50), bg = rgb(14, 12, 9) },
}
Theme.PRESET_NAMES = {}
for i, p in ipairs(Theme.PRESETS) do Theme.PRESET_NAMES[i] = p.name end

local function lift(c, d)
	return rgb(math.clamp(c.R * 255 + d, 0, 255), math.clamp(c.G * 255 + d, 0, 255), math.clamp(c.B * 255 + d, 0, 255))
end

-- the full palette from a background and an accent
function Theme.build(bg, accent, accent2)
	local white = rgb(255, 255, 255)
	accent2 = accent2 or accent:Lerp(white, 0.3)
	return {
		grad1 = accent, grad2 = accent2,
		bg = bg,                         -- window body
		rail = lift(bg, 3),              -- icon rail
		panel = lift(bg, 6),             -- drawer, cards
		row = lift(bg, 9),               -- list rows
		hover = lift(bg, 15),
		elem = lift(bg, 18),             -- inputs, tracks
		stroke = lift(bg, 22),
		strokeHi = lift(bg, 40),
		text = rgb(242, 238, 255),
		sub = rgb(172, 166, 194),
		dim = rgb(112, 106, 134),
		accent = accent,
		accentText = accent:Lerp(white, 0.25),
		accentSoft = bg:Lerp(accent, 0.16),
		accentLine = bg:Lerp(accent, 0.45),
		onAccent = (accent.R * 0.299 + accent.G * 0.587 + accent.B * 0.114) > 0.6 and rgb(18, 16, 12) or white,
		good = rgb(110, 214, 150),
		warn = rgb(240, 186, 90),
		bad = rgb(236, 96, 104),
		shadow = rgb(0, 0, 0),
	}
end

Theme.c = Theme.build(Theme.PRESETS[1].bg, Theme.PRESETS[1].accent, Theme.PRESETS[1].accent2)

local bound = setmetatable({}, { __mode = "k" }) -- instance -> { prop = token }
local hooks = {}

function Theme.bind(inst, prop, token)
	local t = bound[inst]
	if not t then t = {}; bound[inst] = t end
	t[prop] = token
	inst[prop] = Theme.c[token]
	return inst
end

-- functions that redraw state-dependent colours (switch on/off etc.) after a palette change
function Theme.onChange(fn) hooks[#hooks + 1] = fn end

-- UIGradients that carry the accent gradient (grad1 -> grad2)
local gradients = setmetatable({}, { __mode = "k" })
function Theme.gradient(parent, rotation)
	local g = Instance.new("UIGradient")
	g.Rotation = rotation or 0
	g.Color = ColorSequence.new(Theme.c.grad1, Theme.c.grad2)
	g.Parent = parent
	gradients[g] = true
	return g
end

function Theme.apply(bg, accent, accent2)
	Theme.c = Theme.build(bg, accent, accent2)
	for g in pairs(gradients) do
		pcall(function() g.Color = ColorSequence.new(Theme.c.grad1, Theme.c.grad2) end)
	end
	for inst, props in pairs(bound) do
		for prop, token in pairs(props) do
			pcall(function() inst[prop] = Theme.c[token] end)
		end
	end
	for _, fn in ipairs(hooks) do pcall(fn) end
end

function Theme.preset(name)
	for _, p in ipairs(Theme.PRESETS) do if p.name == name then return p end end
	return Theme.PRESETS[1]
end

return Theme
