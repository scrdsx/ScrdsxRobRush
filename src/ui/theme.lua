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

-- surfaces are shared; presets only bring their own background tint and accent
local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
Theme.PRESETS = {
	{ name = "Heist", accent = rgb(245, 190, 70), bg = rgb(12, 11, 10) },
	{ name = "Ice", accent = rgb(110, 160, 255), bg = rgb(10, 11, 14) },
	{ name = "Mint", accent = rgb(80, 220, 160), bg = rgb(9, 12, 11) },
	{ name = "Crimson", accent = rgb(255, 86, 102), bg = rgb(13, 10, 11) },
	{ name = "Violet", accent = rgb(168, 128, 255), bg = rgb(11, 10, 14) },
	{ name = "Mono", accent = rgb(236, 236, 236), bg = rgb(10, 10, 10) },
}
Theme.PRESET_NAMES = {}
for i, p in ipairs(Theme.PRESETS) do Theme.PRESET_NAMES[i] = p.name end

local function lift(c, d)
	return rgb(math.clamp(c.R * 255 + d, 0, 255), math.clamp(c.G * 255 + d, 0, 255), math.clamp(c.B * 255 + d, 0, 255))
end

-- the full palette from a background and an accent
function Theme.build(bg, accent)
	local white = rgb(255, 255, 255)
	return {
		bg = bg,                         -- window body
		rail = lift(bg, 3),              -- icon rail
		panel = lift(bg, 6),             -- drawer, cards
		row = lift(bg, 9),               -- list rows
		hover = lift(bg, 15),
		elem = lift(bg, 18),             -- inputs, tracks
		stroke = lift(bg, 22),
		strokeHi = lift(bg, 40),
		text = rgb(238, 236, 232),
		sub = rgb(160, 156, 150),
		dim = rgb(104, 101, 96),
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

Theme.c = Theme.build(Theme.PRESETS[1].bg, Theme.PRESETS[1].accent)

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

function Theme.apply(bg, accent)
	Theme.c = Theme.build(bg, accent)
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
