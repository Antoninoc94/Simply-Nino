-- Simply Nino: keep the 10ms Fantastic count of each score.
--
-- The engine's HighScores have no room for it (the theme already uses their Score field for the
-- 15ms whites), so it's saved in the player's profile in one small file per chart:
--   <profile>/SimplyNino-10ms/<chart hash>.json  ->  { "<HighScore date>": <10ms count>, ... }
--
-- This has to be loaded before the Panes: it also adds the saved counts to SL[pn].PreviousScores,
-- which Pane11 needs to compare Hard EX scores and 10ms Fantastics.

local player = ...
local pn = ToEnumShortString(player)

if SL.Global.GameMode ~= "ITG" or GAMESTATE:IsCourseMode() then return end
if ToEnumShortString(GAMESTATE:GetCurrentStyle():GetStyleType()) == "TwoPlayersSharedSides" then return end
if not PROFILEMAN:IsPersistentProfile(player) or IsAutoplay(player) then return end

local hash = SL[pn].Streams.Hash
local dir = PROFILEMAN:GetProfileDir(player == PLAYER_1 and "ProfileSlot_Player1" or "ProfileSlot_Player2")
if not hash or hash == "" or not dir or dir == "" then return end

local path = dir .. "SimplyNino-10ms/" .. hash .. ".json"

-- -----------------------------------------------------------------------
-- read what was saved for the previous scores

local saved = {}
if FILEMAN:DoesFileExist(path) then
	local f = RageFileUtil:CreateRageFile()
	if f:Open(path, 1) then
		local ok, data = pcall(JsonDecode, f:Read())
		if ok and type(data) == "table" then saved = data end
		f:Close()
	end
	f:destroy()
end

-- scores the engine has dropped from the HighScoreList aren't carried over, so the file stays small
local keep = {}
for score in ivalues(SL[pn].PreviousScores or {}) do
	local count = tonumber(saved[score.date])
	if count then
		local fantastics = score.counts.W0 + score.counts.W1
		score.counts.W010 = clamp(count, 0, fantastics)
		score.counts.W110 = fantastics - score.counts.W010
		keep[score.date] = count
	end
end

-- -----------------------------------------------------------------------
-- add the score that was just earned

return Def.Actor{
	OnCommand=function(self)
		local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(player)
		keep[pss:GetHighScore():GetDate()] = GetExJudgmentCounts(player).W010

		local f = RageFileUtil:CreateRageFile()
		if f:Open(path, 2) then
			f:Write(JsonEncode(keep))
			f:Close()
		end
		f:destroy()
	end
}
