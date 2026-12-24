--!strict
-- The tutorial: a few steps for a new player, aiming at "melting within seconds, a frozen egg in the first minute, the first
-- upgrade within two minutes" (design: Making it succeed). A step is done when a saved stat shows it, so players who already
-- played never see it, and a rejoin carries on where it stopped. TutorialService works out the current step on the server.

export type Step = {
	Id: string,
	Text: string,
	Saving: string?, -- shown instead of Text while the player can't afford the cheapest upgrade; %d = Meltwater so far
	Target: string?, -- "Penguin", "Deposit", "Station", "Ship" or nil: where the arrow points
}

local TutorialConfig = {}

TutorialConfig.Steps = {
	{ Id = "Melt", Text = "A frozen giant wave! Walk up to it, point at the ice and hold Melt (or the mouse button)." },
	{ Id = "Penguin", Text = "A penguin is frozen in the wave. Follow the arrow and break it free!", Target = "Penguin" },
	{ Id = "Sell", Text = "Break ice and collect the crystals. Then stand on the deposit to sell them.", Target = "Deposit" },
	{ Id = "Upgrade", Text = "You can afford an upgrade! Open the Shop and buy one.", Saving = "Upgrades start at 30 Meltwater. You have %d. Break more ice and sell the crystals." },
	{ Id = "Hatch", Text = "The penguin left you a frozen egg! Thaw it at the Thaw Station.", Target = "Station" },
	{ Id = "Ship", Text = "See the ship stuck in the wave? Break the ice under it and look out below!", Target = "Ship" },
	{ Id = "Clear", Text = "Destroy 90% of the wave to open the way to the Frozen Forest. The bar at the top shows how far you are." },
} :: { Step }

TutorialConfig.FullText = "Your backpack is full. Stand on the deposit to sell your crystals." -- goes before any step
TutorialConfig.EggAfterBlocks = 40 -- a new player gets a Frozen Egg from the lone penguin, or after melting this much without it
TutorialConfig.CheapestUpgrade = 30 -- UpgradeConfig: the lowest BaseCost
TutorialConfig.PollSeconds = 1

return TutorialConfig
