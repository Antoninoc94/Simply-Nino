-- Simply Nino: Pane11 compares this play against the player's previous best on the same chart.
--
-- The previous scores are copied before the song starts, see:
-- ./BGAnimations/ScreenGameplay underlay/PerPlayer/PreviousScores.lua
--
-- "Best" means best EX score if the player uses ShowExScore, best ITG score otherwise.

local player = unpack(...)
local pn = ToEnumShortString(player)

-- the white Fantastic count needed for EX is only stored in ITG mode
if SL.Global.GameMode ~= "ITG" or GAMESTATE:IsCourseMode() then return end
if ToEnumShortString(GAMESTATE:GetCurrentStyle():GetStyleType()) == "TwoPlayersSharedSides" then return end

local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(player)
local show_ex = SL[pn].ActiveModifiers.ShowExScore

-- -----------------------------------------------------------------------
-- data

-- 0.9820 -> 98.20, rounded the same way the rest of the theme does
local ToPercent = function(dp)
	return tonumber((FormatPercentScore(dp):gsub("%%", "")))
end

-- CalculateExScore() applies the *current* NoMines option, but the old score may have been
-- played with the opposite setting.
local GetPreviousEx = function(score)
	local ex, points, possible = CalculateExScore(player, score.counts)
	local no_mines_now  = GAMESTATE:GetPlayerState(player):GetPlayerOptions("ModsLevel_Preferred"):NoMines() and true or false
	local no_mines_then = score.modifiers:find("NoMines") ~= nil

	if no_mines_now ~= no_mines_then and possible > 0 then
		local mines = GAMESTATE:GetCurrentSteps(player):GetRadarValues(player):GetValue("RadarCategory_Mines")
		points = points + mines * SL.ExWeights.HitMine * (no_mines_then and 1 or -1)
		ex = math.max(0, math.floor(points/possible * 10000) / 100)
	end
	return ex
end

local current = {
	itg = ToPercent(pss:GetPercentDancePoints()),
	ex = CalculateExScore(player),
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
	score.ex = GetPreviousEx(score)

	local key = show_ex and "ex" or "itg"
	if not best
	or (best.failed and not score.failed)
	or (best.failed == score.failed and score[key] > best[key]) then
		best = score
	end
end

-- -----------------------------------------------------------------------
-- actors; (0,0) is the horizontal center of the 300x180 pane

local font = ThemePrefs.Get("ThemeFont") .. " Normal"
local pane_width, pane_height = 300, 180
local bar_height = 16
local x = { label=-142, current=34, best=92, diff=143 }

local better, worse = color("#66c955"), color("#ff3030")
local neutral = color("#9a9fa3")

local Str = function(key) return THEME:GetString("ScreenEvaluation", key) end

local pane = Def.ActorFrame{
	InitCommand=function(self) self:y(_screen.cy+34) end
}

local AddText = function(text, xpos, ypos, align, diffuse, max)
	pane[#pane+1] = LoadFont(font)..{
		Text=text,
		InitCommand=function(self)
			self:zoom(0.7):horizalign(align):xy(xpos, ypos):diffuse(diffuse)
			if max then self:maxwidth(max/0.7) end
		end
	}
end

local AddBar = function(ypos)
	pane[#pane+1] = Def.Quad{
		InitCommand=function(self)
			self:zoomto(pane_width, bar_height):y(ypos):diffuse(color("#101519"))
			if ThemePrefs.Get("VisualStyle") == "Technique" then
				self:diffusealpha(0.5)
			elseif ThemePrefs.Get("VisualStyle") == "Transistor" then
				self:diffusealpha(0.7)
			end
		end
	}
end

if not best then
	AddText(Str("CompareNoRecord"), 0, 0, center, Color.White, pane_width-20)
	return pane
end

local top = -pane_height/2 + bar_height/2

AddBar(top)
AddText(Str("CompareCurrent"), x.current, top, right, Color.White, 56)
AddText(Str("CompareBest"),    x.best,    top, right, Color.White, 54)
AddText(Str("CompareDiff"),    x.diff,    top, right, Color.White, 46)

-- A fail stops counting judgments midway, so having fewer Greats (for example) than the other
-- score doesn't mean anything.  Only color the two percentages in that case.
local comparable = not current.failed and not best.failed

-- good:  1 if higher is better, -1 if lower is better, 0 if it's neither
local AddRow = function(ypos, label, label_color, now, before, good, fmt)
	-- avoid floating point leftovers like 1.8299999
	local diff = math.floor((now - before) * 100 + 0.5) / 100
	local diff_color = neutral
	if diff * good > 0 then diff_color = better elseif diff * good < 0 then diff_color = worse end

	AddText(label:upper(),      x.label,   ypos, left,  label_color, 112)
	AddText(fmt:format(now),    x.current, ypos, right, Color.White, 56)
	AddText(fmt:format(before), x.best,    ypos, right, Color.White, 54)
	AddText(diff == 0 and "=" or fmt:gsub("%%", "%%+"):format(diff), x.diff, ypos, right, diff_color, 46)
end

-- the score used to choose the record goes first
local AddItg = function(ypos) AddRow(ypos, "ITG", Color.White, current.itg, best.itg, 1, "%.2f") end
local AddEx  = function(ypos) AddRow(ypos, "EX", SL.JudgmentColors["ITG"][1], current.ex, best.ex, 1, "%.2f") end
if show_ex then
	AddEx(-67) AddItg(-53)
else
	AddItg(-67) AddEx(-53)
end

pane[#pane+1] = Def.Quad{
	InitCommand=function(self) self:zoomto(pane_width-16, 1):y(-44):diffuse(1,1,1,0.33) end
}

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

for i, row in ipairs(rows) do
	local key, label, label_color, good = unpack(row)
	AddRow(-48 + i*13, label, label_color, current.counts[key] or 0, best.counts[key] or 0, comparable and good or 0, "%d")
end

-- when the record was set, plus anything that makes the comparison less direct
local year, month, day = best.date:match("(%d+)-(%d+)-(%d+)")
local info = year
	and ("%d %s %s"):format(tonumber(day), THEME:GetString("HighScoreList", "Month"..tonumber(month)), year)
	or best.date
local rate = best.modifiers:match("([%d%.]+)xMusic")
if rate then info = info .. "  -  " .. rate .. "x" end
if best.failed then info = info .. "  -  " .. Str("CompareFailed") end

AddBar(-top)
AddText(Str("CompareBestDate"):format(info), 0, -top, center, Color.White, pane_width-20)

return pane
