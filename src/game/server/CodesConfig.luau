--!strict
-- The redeem codes. Kept in the SERVER folder on purpose (not src/shared): clients never receive this file, so nobody can read
-- unreleased codes out of the game. Each code is typed in the Codes panel, works once per player, and ignores case.
-- Rewards: Units = Meltwater in reward units of the player's highest zone (40 = a minute of income), Boost = a timed
-- boost, Egg = found eggs of the player's highest zone. ExpiresAt = os.time() value after which it stops working (optional).
-- To make a new code: add a line, save, and publish. Remove old ones when a promotion ends.

export type Code = {
	Units: number?,
	Boost: { Kind: string, Multiplier: number, Seconds: number }?,
	Eggs: number?,
	ExpiresAt: number?,
}

local CodesConfig = {}

CodesConfig.MaxLength = 24
CodesConfig.AttemptCooldown = 2 -- seconds between attempts from one player
CodesConfig.MaxWrongPerWindow = 6 -- this many wrong codes in WrongWindow seconds locks the box for LockSeconds
CodesConfig.WrongWindow = 60
CodesConfig.LockSeconds = 60

-- Keys are UPPERCASE, letters and digits only.
CodesConfig.Codes = {
	WELCOME = { Units = 120 },
	ICEBREAKER = { Boost = { Kind = "MeltPower", Multiplier = 2, Seconds = 600 } },
	FROSTEGG = { Eggs = 1 },
} :: { [string]: Code }

return CodesConfig
