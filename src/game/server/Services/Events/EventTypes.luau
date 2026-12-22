--!strict
-- Types shared by EventService and the event modules (a separate module so they don't require each other).

export type Context = {
	EventId: string,
	ZoneId: number,
	Seconds: number, -- the party-scaled duration
	EndsAt: number, -- workspace:GetServerTimeNow()
	PartySize: number,
	GetPlayers: () -> { Player }, -- everyone loaded in
	SetSpot: (position: Vector3?) -> (), -- where the event is, for the client marker (nil removes it)
	Finish: (result: string, text: string?) -> (), -- "Won", "Failed" or "Ended"; ends the event now
	Notice: (player: Player, text: string) -> (),
	GiveMeltwater: (player: Player, blocks: number) -> number, -- blocks worth of this zone; returns Meltwater given
	GiveShards: (player: Player, count: number) -> number, -- this zone's shard, as many as fit in the backpack
	GiveEgg: (player: Player, count: number) -> number, -- this zone's egg
	AddBoost: (target: Player | string, kind: string, multiplier: number, seconds: number, label: string?) -> (),
	RemoveBoosts: () -> (), -- ends this event's boosts now (boosts otherwise run out on their own, even after the event)
}

export type Implementation = {
	CanStart: ((zoneId: number) -> boolean)?, -- false = the scheduler does not roll it now (e.g. nobody to rob)
	Start: (ctx: Context) -> (),
	Stop: (ctx: Context, result: string) -> (),
}

return {}
