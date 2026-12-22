--!strict
-- Daily login streak and playtime gifts. Meltwater amounts are in REWARD UNITS (EventConfig.RewardUnit: 40 units = one minute
-- of the player's zone income), so a gift stays worth the same however far the player has got.
-- Days are UTC days. Claim once per day; a streak goes up by one for each consecutive day and restarts after a missed day.

export type Gift = {
	Units: number, -- Meltwater in reward units
	BoostKind: string?, -- also starts a boost (BoostService), if set
	BoostMultiplier: number?,
	BoostSeconds: number?,
}

local DailyRewardConfig = {}

-- Day 1 to 7 of the streak; after day 7 it starts again at day 1 (the streak number keeps counting).
DailyRewardConfig.Days = {
	{ Units = 40 },
	{ Units = 60 },
	{ Units = 80 },
	{ Units = 100 },
	{ Units = 120 },
	{ Units = 160 },
	{ Units = 240, BoostKind = "MeltPower", BoostMultiplier = 2, BoostSeconds = 900 },
} :: { Gift }

DailyRewardConfig.VipMultiplier = 2 -- the VIP pass doubles the daily gift's Meltwater

-- Playtime gifts: minutes played in this visit (not saved; a new visit starts again), each claimed once per visit.
DailyRewardConfig.Playtime = {
	{ Minutes = 5, Units = 20 },
	{ Minutes = 10, Units = 30 },
	{ Minutes = 15, Units = 40 },
	{ Minutes = 20, Units = 50 },
	{ Minutes = 30, Units = 80 },
} :: { { Minutes: number, Units: number } }

DailyRewardConfig.ClaimCooldown = 1 -- seconds between claim requests from one player

function DailyRewardConfig.DayOfStreak(streak: number): number
	return (math.max(streak, 1) - 1) % #DailyRewardConfig.Days + 1
end

return DailyRewardConfig
