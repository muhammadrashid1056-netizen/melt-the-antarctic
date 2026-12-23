--!strict
-- The tutorial: four steps for a new player, aiming at "melting within seconds, a frozen egg in the first minute, the first
-- upgrade within two minutes" (design: Making it succeed). A step is done when a saved stat shows it, so players who already
-- played never see it, and a rejoin carries on where it stopped. TutorialService works out the current step on the server.

export type Step = {
	Id: string,
	Text: string,
	Target: string?, -- "Deposit", "Station" or nil: where the arrow points
}

local TutorialConfig = {}

TutorialConfig.Steps = {
	{ Id = "Melt", Text = "Point at the snow and hold Melt (or the mouse button) to melt it!" },
	{ Id = "Sell", Text = "Shards fly into your backpack. Stand on the deposit to sell them.", Target = "Deposit" },
	{ Id = "Upgrade", Text = "Open the Shop and buy your first upgrade." },
	{ Id = "Hatch", Text = "You found a frozen egg! Thaw it at the Thaw Station.", Target = "Station" },
} :: { Step }

TutorialConfig.EggAfterBlocks = 8 -- a new player is guaranteed a found Frozen Egg when this many blocks are melted
TutorialConfig.PollSeconds = 1

return TutorialConfig
