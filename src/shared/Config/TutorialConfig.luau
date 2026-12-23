--!strict
-- The tutorial: five steps for a new player, aiming at "melting within seconds, a frozen egg in the first minute, the first
-- upgrade within two minutes" (design: Making it succeed). A step is done when a saved stat shows it, so players who already
-- played never see it, and a rejoin carries on where it stopped. TutorialService works out the current step on the server.

export type Step = {
	Id: string,
	Text: string,
	Target: string?, -- "Penguin", "Deposit", "Station" or nil: where the arrow points
}

local TutorialConfig = {}

TutorialConfig.Steps = {
	{ Id = "Melt", Text = "A frozen giant wave! Walk up to it, point at the ice and hold Melt (or the mouse button)." },
	{ Id = "Penguin", Text = "A penguin is frozen in the wave. Follow the arrow and break it free!", Target = "Penguin" },
	{ Id = "Sell", Text = "Now break more ice to fill your backpack. Then stand on the deposit to sell it all.", Target = "Deposit" },
	{ Id = "Upgrade", Text = "Buy your first upgrade in the Shop. They start at 30 Meltwater." },
	{ Id = "Hatch", Text = "The penguin left you a frozen egg! Thaw it at the Thaw Station.", Target = "Station" },
} :: { Step }

TutorialConfig.EggAfterBlocks = 60 -- a new player gets a Frozen Egg from the lone penguin, or after melting this much without it
TutorialConfig.PollSeconds = 1

return TutorialConfig
