--!strict
-- CurrencyService: the only place Meltwater changes. Keeps the Meltwater player attribute
-- (replicated, read by the HUD) in step with the save.

local DataService = require(script.Parent.DataService)

local CurrencyService = {}

local function publish(player: Player, amount: number)
	player:SetAttribute("Meltwater", amount)
end

function CurrencyService.Get(player: Player): number
	local data = DataService.GetData(player)
	return if data then data.Meltwater else 0
end

-- Adds earned Meltwater (also counted in Stats.MeltwaterEarned). Returns the new balance.
function CurrencyService.Add(player: Player, amount: number): number
	local data = DataService.GetData(player)
	if not data or amount <= 0 then
		return CurrencyService.Get(player)
	end
	local whole = math.floor(amount)
	data.Meltwater += whole
	data.Stats.MeltwaterEarned += whole
	publish(player, data.Meltwater)
	return data.Meltwater
end

-- Takes Meltwater if the player has enough. Returns true if it was spent.
function CurrencyService.Spend(player: Player, amount: number): boolean
	local data = DataService.GetData(player)
	if not data or amount < 0 or data.Meltwater < amount then
		return false
	end
	data.Meltwater -= amount
	publish(player, data.Meltwater)
	return true
end

function CurrencyService.Start()
	DataService.OnPlayerReady(function(player, data)
		publish(player, data.Meltwater)
	end)
end

return CurrencyService
