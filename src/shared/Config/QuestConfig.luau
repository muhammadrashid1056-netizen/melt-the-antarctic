--!strict
-- Daily and weekly quests. Each quest counts one saved stat (data.Stats) from the moment the quest was handed out, so no
-- extra tracking is needed. Rewards are in REWARD UNITS (EventConfig.RewardUnit: 40 units =
-- one minute of income in the player's highest zone) so quests stay worth doing in later zones.
-- Each UTC day 3 daily quests are picked from the pool, each UTC week (Monday to Sunday) 2 weekly quests.

export type Quest = {
	Id: string,
	Text: string, -- shown as "<Text> (progress / target)"
	Stat: string, -- a key of data.Stats
	Target: number, -- a count, or minutes of income when InMinutes is true
	InMinutes: boolean?, -- the target is minutes of income in the player's highest zone (when the quest was handed out)
	Units: number, -- Meltwater reward, in reward units (40 = one minute of income)
}

local QuestConfig = {}

QuestConfig.DailyCount = 3
QuestConfig.WeeklyCount = 2
QuestConfig.ClaimCooldown = 1 -- seconds between claim requests from one player

QuestConfig.Daily = {
	{ Id = "D_Melt", Text = "Melt snow and ice", Stat = "BlocksMelted", Target = 100, Units = 40 },
	{ Id = "D_Sell", Text = "Sell shards", Stat = "ShardsSold", Target = 150, Units = 40 },
	{ Id = "D_Earn", Text = "Earn Meltwater (minutes of income)", Stat = "MeltwaterEarned", Target = 8, InMinutes = true, Units = 50 },
	{ Id = "D_Event", Text = "Join an event", Stat = "EventsJoined", Target = 1, Units = 60 },
	{ Id = "D_Egg", Text = "Hatch an egg", Stat = "EggsHatched", Target = 1, Units = 50 },
} :: { Quest }

QuestConfig.Weekly = {
	{ Id = "W_Melt", Text = "Melt snow and ice", Stat = "BlocksMelted", Target = 1500, Units = 300 },
	{ Id = "W_Sell", Text = "Sell shards", Stat = "ShardsSold", Target = 2500, Units = 300 },
	{ Id = "W_Earn", Text = "Earn Meltwater (minutes of income)", Stat = "MeltwaterEarned", Target = 90, InMinutes = true, Units = 400 },
	{ Id = "W_Event", Text = "Join events", Stat = "EventsJoined", Target = 5, Units = 400 },
	{ Id = "W_Egg", Text = "Hatch eggs", Stat = "EggsHatched", Target = 5, Units = 350 },
} :: { Quest }

function QuestConfig.Find(id: string): Quest?
	for _, quest in QuestConfig.Daily do
		if quest.Id == id then
			return quest
		end
	end
	for _, quest in QuestConfig.Weekly do
		if quest.Id == id then
			return quest
		end
	end
	return nil
end

-- UTC week number (weeks start on Monday). Day 0 (1970-01-01) was a Thursday.
function QuestConfig.WeekOfDay(day: number): number
	return (day + 3) // 7
end

return QuestConfig
