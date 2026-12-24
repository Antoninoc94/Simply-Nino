-- Simply Nino: Pane11 compares this play against the player's previous best on the same chart.
--
-- The previous scores are copied before the song starts, see:
-- ./BGAnimations/ScreenGameplay underlay/PerPlayer/PreviousScores.lua
--
-- "Best" means best EX score if the player uses ShowExScore, best ITG score otherwise.
--
-- The 10ms Fantastics (and so the Hard EX score) of a previous score are only known if it was
-- earned after ./BGAnimations/ScreenEvaluation common/PerPlayer/TenMsCounts.lua was added.
-- "--" is shown for the older ones.

local player = unpack(...)
local pn = ToEnumShortString(player)

-- the white Fantastic count needed for EX is only stored in ITG mode
if SL.Global.GameMode ~= "ITG" or GAMESTATE:IsCourseMode() then return end
if ToEnumShortString(GAMESTATE:GetCurrentStyle():GetStyleType()) == "TwoPlayersSharedSides" then return end

local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(player)
local show_ex = SL[pn].ActiveModifiers.ShowExScore
local show_hard_ex = SL[pn].ActiveModifiers.ShowHardEXScore
local show_10ms = SL[pn].ActiveModifiers.SmallerWhite

-- -----------------------------------------------------------------------
-- data

-- 0.9820 -> 98.20, rounded the same way the rest of the theme does
local ToPercent = function(dp)
	return tonumber((FormatPercentScore(dp):gsub("%%", "")))
end

-- Calculate is either CalculateExScore or CalculateHardExScore, with their matching weights.
-- They apply the *current* NoMines option, but the old score may have been played with the
-- opposite setting.
local GetPreviousEx = function(score, Calculate, weights)
	local ex, points, possible = Calculate(player, score.counts)
	local no_mines_now  = GAMESTATE:GetPlayerState(player):GetPlayerOptions("ModsLevel_Preferred"):NoMines() and true or false
	local no_mines_then = score.modifiers:find("NoMines") ~= nil

	if no_mines_now ~= no_mines_then and possible > 0 then
		local mines = GAMESTATE:GetCurrentSteps(player):GetRadarValues(player):GetValue("RadarCategory_Mines")
		points = points + mines * weights.HitMine * (no_mines_then and 1 or -1)
		ex = math.max(0, math.floor(points/possible * 10000) / 100)
	end
	return ex
end

local current = {
	itg = ToPercent(pss:GetPercentDancePoints()),
	ex = CalculateExScore(player),
	hard_ex = CalculateHardExScore(player),
	failed = pss:GetFailed(),
	counts = GetExJudgmentCounts(player),
}
-- these two are counted per hold/mine type by GetExJudgmentCounts(); use the same source as HighScores
current.counts.Held = pss:GetHoldNoteScores("HoldNoteScore_Held")
current.counts.HitMine = pss:GetTapNoteScores("TapNoteScore_HitMine")

-- a passed score always beats a failed one; fails are only used if there's nothing else
local best
for score in ivalues(SL[pn].PreviousScores or {}) do
	score.itg = ToPercent(score.percent)
	score.ex = GetPreviousEx(score, CalculateExScore, SL.ExWeights)
	-- stays nil if the 10ms count is unknown
	score.hard_ex = score.counts.W010 and GetPreviousEx(score, CalculateHardExScore, SL.HardExWeights)

	local key = show_ex and "ex" or "itg"
	if not best
	or (best.failed and not score.failed)
	or (best.failed == score.failed and score[key] > best[key]) then
		best = score
	end
end

-- -----------------------------------------------------------------------
-- actors; (0,0) is the center of the 300x180 pane

local fonts = {
	normal = ThemePrefs.Get("ThemeFont") .. " Normal",
	bold   = ThemePrefs.Get("ThemeFont") .. " Bold",
}

local pane_width, pane_height = 300, 180
-- an extra line is needed for the Hard EX score
local top_height = show_hard_ex and 58 or 52
local bottom_height = 16
local row_height = (pane_height - top_height - bottom_height) / 9
-- numbers are right-aligned to these
local x = { label=-139, current=24, best=84, diff=143 }

local better, worse = color("#66c955"), color("#ff3030")
local neutral = color("#9a9fa3")
local dim = color("#5A6166")
local gold = SL.JudgmentColors["ITG"][2]

local Str = function(key) return THEME:GetString("ScreenEvaluation", key) end

local pane = Def.ActorFrame{
	InitCommand=function(self) self:y(_screen.cy+34) end
}

-- where AddText() and AddQuad() add their actors
local parent = pane

-- max is the widest the text can get on screen; longer text is squeezed to fit
local AddText = function(font, zoom, text, xpos, ypos, align, diffuse, max)
	parent[#parent+1] = LoadFont(font)..{
		Text=text,
		InitCommand=function(self)
			self:zoom(zoom):horizalign(align):xy(xpos, ypos):diffuse(diffuse):maxwidth(max/zoom)
		end
	}
end

local AddQuad = function(xpos, ypos, width, height, diffuse, alpha)
	parent[#parent+1] = Def.Quad{
		InitCommand=function(self)
			self:xy(xpos, ypos):zoomto(width, height):diffuse(diffuse):diffusealpha(alpha)
		end
	}
end

-- dark bands behind the scores and the date, as in the other panes
local band_alpha = ({ Technique=0.5, Transistor=0.7 })[ThemePrefs.Get("VisualStyle")] or 1
local AddBand = function(ypos, height)
	AddQuad(0, ypos, pane_width, height, color("#101519"), band_alpha)
end

if not best then
	AddBand(0, 34)
	AddText(fonts.normal, 1, Str("CompareNoRecord"), 0, 0, center, Color.White, pane_width-20)
	return pane
end

-- good:  1 if higher is better, -1 if lower is better, 0 if it's neither
-- before is nil if it's unknown
local GetDiff = function(now, before, good, fmt)
	if not before then return "--", dim end

	-- avoid floating point leftovers like 1.8299999
	local diff = math.floor((now - before) * 100 + 0.5) / 100
	if diff == 0 then return "=", dim end

	local text = (diff > 0 and "+" or "-") .. fmt:format(math.abs(diff))
	return text, (diff * good > 0 and better) or (diff * good < 0 and worse) or neutral
end

-- -----------------------------------------------------------------------
-- top: column names and percentages, with the score used to choose the record in evidence

local top = -pane_height/2
AddBand(top + top_height/2, top_height)

AddText(fonts.normal, 0.6, Str("CompareCurrent"), x.current, top+7, right, neutral, 70)
AddText(fonts.normal, 0.6, Str("CompareBest"),    x.best,    top+7, right, neutral, 54)
AddText(fonts.normal, 0.6, Str("CompareDiff"),    x.diff,    top+7, right, neutral, 54)

local AddScore = function(ypos, zoom, small_zoom, label, key, diffuse)
	local diff, diff_color = GetDiff(current[key], best[key], 1, "%.2f")

	local before = best[key] and ("%.2f"):format(best[key]) or "--"

	AddText(fonts.bold, small_zoom, label,                         x.label,   ypos, left,  diffuse,    70)
	AddText(fonts.bold, zoom,       ("%.2f"):format(current[key]), x.current, ypos, right, diffuse,    86)
	AddText(fonts.bold, small_zoom, before,                        x.best,    ypos, right, best[key] and neutral or dim, 54)
	AddText(fonts.bold, small_zoom, diff,                          x.diff,    ypos, right, diff_color, 54)
end

local scores = {
	{ "ITG", "itg", Color.White },
	{ "EX",  "ex",  SL.JudgmentColors["ITG"][1] },
}
local first, second = scores[show_ex and 2 or 1], scores[show_ex and 1 or 2]
if show_hard_ex then
	AddScore(top+22, 0.48, 0.32, unpack(first))
	AddScore(top+38, 0.26, 0.23, unpack(second))
	AddScore(top+50, 0.26, 0.23, "H.EX", "hard_ex", color("#FF00CC"))
else
	AddScore(top+24, 0.52, 0.34, unpack(first))
	AddScore(top+42, 0.28, 0.24, unpack(second))
end

-- -----------------------------------------------------------------------
-- middle: judgment counts

-- A fail stops counting judgments midway, so having fewer Greats (for example) than the other
-- score doesn't mean anything.  Only color the two percentages in that case.
local comparable = not current.failed and not best.failed

local rows = {
	{ "W0",      THEME:GetString("TapNoteScore", "W1").."+", SL.JudgmentColors["ITG"][1],  1 },
	-- fewer whites may mean more blues or more Excellents, so it's neither good nor bad
	{ "W1",      THEME:GetString("TapNoteScore", "W1"),      SL.JudgmentColors["FA+"][2],  0 },
	{ "W2",      THEME:GetString("TapNoteScore", "W2"),      SL.JudgmentColors["ITG"][2], -1 },
	{ "W3",      THEME:GetString("TapNoteScore", "W3"),      SL.JudgmentColors["ITG"][3], -1 },
	{ "W4",      THEME:GetString("TapNoteScore", "W4"),      SL.JudgmentColors["ITG"][4], -1 },
	{ "W5",      THEME:GetString("TapNoteScore", "W5"),      SL.JudgmentColors["ITG"][5], -1 },
	{ "Miss",    THEME:GetString("TapNoteScore", "Miss"),    SL.JudgmentColors["ITG"][6], -1 },
	{ "Held",    Str("CompareHeld"),                         Color.White,                  1 },
	{ "HitMine", Str("CompareMinesHit"),                     Color.White,                 -1 },
}

-- tag is an optional small text after the label
local AddRow = function(i, now, before, tag)
	local _, label, label_color, good = unpack(rows[i])
	local diff, diff_color = GetDiff(now, before, comparable and good or 0, "%d")
	local ypos = top + top_height + (i-0.5)*row_height

	if i % 2 == 0 then AddQuad(0, ypos, pane_width, row_height, Color.White, 0.04) end
	AddQuad(-pane_width/2 + 2, ypos, 4, row_height-1, label_color, 0.9)
	-- tint behind changes that are clearly good or bad
	if diff_color == better or diff_color == worse then
		AddQuad(120, ypos, 52, row_height-1, diff_color, 0.18)
	end

	AddText(fonts.normal, 0.7,  label:upper(),        x.label,   ypos, left,  label_color, tag and 64 or 104)
	if tag then AddText(fonts.normal, 0.55, tag, x.label+67, ypos+1, left, label_color, 26) end
	AddText(fonts.bold,   0.24, ("%d"):format(now),   x.current, ypos, right, now == 0 and dim or Color.White, 54)
	AddText(fonts.bold,   0.24, before and ("%d"):format(before) or "--", x.best, ypos, right, (before or 0) == 0 and dim or neutral, 54)
	AddText(fonts.bold,   0.24, diff,                 x.diff,    ypos, right, diff_color, 48)
end

-- with the 10ms window enabled, the two Fantastic rows alternate between 10ms and 15ms (as in Pane2)
local first_row = 1
if show_10ms then
	first_row = 3

	local windows = {
		{ name="10ms", keys={ "W010", "W110" } },
		{ name="15ms", keys={ "W0", "W1" } },
	}
	local marquee = Def.ActorFrame{
		BeginCommand=function(self)
			self:GetChild("15ms"):visible(false)
			self:sleep(2):queuecommand("Marquee")
		end,
		MarqueeCommand=function(self)
			for window in ivalues(windows) do
				local child = self:GetChild(window.name)
				child:visible(not child:GetVisible())
			end
			self:sleep(2):queuecommand("Marquee")
		end
	}
	for window in ivalues(windows) do
		parent = Def.ActorFrame{ Name=window.name }
		for i, key in ipairs(window.keys) do
			AddRow(i, current.counts[key], best.counts[key], i == 1 and window.name or nil)
		end
		marquee[#marquee+1] = parent
	end
	parent = pane
	pane[#pane+1] = marquee
end

for i=first_row, #rows do
	local key = rows[i][1]
	AddRow(i, current.counts[key] or 0, best.counts[key] or 0)
end

-- -----------------------------------------------------------------------
-- bottom: when the record was set, plus anything that makes the comparison less direct

local year, month, day = best.date:match("(%d+)-(%d+)-(%d+)")
local info = year
	and ("%d %s %s"):format(tonumber(day), THEME:GetString("HighScoreList", "Month"..tonumber(month)), year)
	or best.date
local rate = best.modifiers:match("([%d%.]+)xMusic")
if rate then info = info .. "  -  " .. rate .. "x" end
if best.failed then info = info .. "  -  " .. Str("CompareFailed") end

local bottom = pane_height/2 - bottom_height/2
AddBand(bottom, bottom_height)
AddText(fonts.normal, 0.7, Str("CompareBestDate"):format(info), x.label, bottom, left, Color.White, 170)

if current[first[2]] > best[first[2]] and not current.failed and not pss:IsDisqualified() then
	pane[#pane+1] = LoadFont(fonts.bold)..{
		Text=Str("CompareNewRecord"),
		InitCommand=function(self)
			self:zoom(0.22):horizalign(right):xy(x.diff, bottom):maxwidth(100/0.22)
			self:diffuseshift():effectperiod(4/3):effectcolor1(gold):effectcolor2(Color.White)
		end
	}
end

return pane
