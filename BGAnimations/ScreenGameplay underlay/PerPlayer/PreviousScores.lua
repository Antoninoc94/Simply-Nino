-- Simply Nino: remember the scores this player already had on this chart *before* playing it.
--
-- By the time ScreenEvaluation loads, the engine has already inserted the new score in the
-- profile's HighScoreList, so ScreenEvaluation's Pane11 (current play vs. personal best) could
-- end up comparing a new record against itself.  Copy what it needs into plain tables now.

local player = ...
local pn = ToEnumShortString(player)

-- always start clean, so a previous song's scores can never be shown for this one
SL[pn].PreviousScores = {}

if GAMESTATE:IsCourseMode() or not PROFILEMAN:IsPersistentProfile(player) then return Def.Actor{} end

local song, steps = GAMESTATE:GetCurrentSong(), GAMESTATE:GetCurrentSteps(player)
if not (song and steps) then return Def.Actor{} end

for hs in ivalues(PROFILEMAN:GetProfile(player):GetHighScoreList(song, steps):GetHighScores()) do
	local w1 = hs:GetTapNoteScore("TapNoteScore_W1")
	-- in ITG mode the theme stores the white Fantastic count in the otherwise unused Score field
	-- see: ./BGAnimations/ScreenGameplay out.lua
	local whites = clamp(hs:GetScore(), 0, w1)

	table.insert(SL[pn].PreviousScores, {
		percent = hs:GetPercentDP(),
		date = hs:GetDate(),
		modifiers = hs:GetModifiers(),
		failed = hs:GetGrade() == "Grade_Failed",
		counts = {
			W0 = w1 - whites,
			W1 = whites,
			W2 = hs:GetTapNoteScore("TapNoteScore_W2"),
			W3 = hs:GetTapNoteScore("TapNoteScore_W3"),
			W4 = hs:GetTapNoteScore("TapNoteScore_W4"),
			W5 = hs:GetTapNoteScore("TapNoteScore_W5"),
			Miss = hs:GetTapNoteScore("TapNoteScore_Miss"),
			HitMine = hs:GetTapNoteScore("TapNoteScore_HitMine"),
			-- holds and rolls together, the engine doesn't tell them apart here
			Held = hs:GetHoldNoteScore("HoldNoteScore_Held"),
		}
	})
end

return Def.Actor{}
