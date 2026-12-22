--!strict
-- PartyService: the party pads in the Lobby. The server owns all party state.
--
-- A player steps onto a pad (one pad for each size 1 to 8) and becomes its host if it is empty. Others step
-- on until it is full. Stepping off leaves the party. The host chooses Open or Friends only, can kick members
-- (a kicked player can't rejoin that pad until it empties) and can start early. A full pad launches after
-- PartyConfig.FullCountdown seconds. The launch itself (teleport) is added by milestone 4's teleport task:
-- it registers with PartyService.OnLaunch. Until then a launch just returns everyone to the spawn.
--
-- Roblox Party grouping: when a player who joined through Roblox's own Party feature takes a pad, the rest of
-- their Roblox party (same Player.PartyId, in this server) is moved onto the same pad as far as it has room.
-- Roblox party members also skip the Friends only check for their own party's host.
--
-- Pad state is replicated as attributes on the pad part (Size, HostUserId, Mode, Members, CountdownEndsAt),
-- which the client reads. Players use the PartyAction remote (host only), and Notice sends banners.
-- Remote: PartyAction(action, arg) -> ok, message   RemoteFunction
--   "SetMode" arg = "Open" or "Friends"; "Kick" arg = a member's UserId; "Start" arg = nil.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local PartyConfig = require(ReplicatedStorage.Shared.Config.PartyConfig)
local Remotes = require(script.Parent.Parent.Remotes)

local PartyService = {}

type Pad = {
	Size: number,
	Part: BasePart,
	Sign: TextLabel,
	Host: Player?,
	Members: { Player },
	Mode: string,
	Kicked: { [number]: boolean },
	CountdownEnd: number?, -- os.clock() time
}

export type LaunchInfo = { Size: number, Host: Player, Members: { Player }, Mode: string }

local pads: { [number]: Pad } = {}
local padOf: { [Player]: Pad } = {} -- the pad a player is a member of
local lastAction: { [Player]: number } = {}
local lastNotice: { [Player]: number } = {}
local joining: { [Player]: boolean } = {}
local launchHandlers: { (LaunchInfo) -> () } = {}
local noticeRemote: RemoteEvent

-- Helpers -------------------------------------------------------------------

local function notice(player: Player, text: string)
	local now = os.clock()
	if (lastNotice[player] or 0) + PartyConfig.NoticeCooldown > now then
		return
	end
	lastNotice[player] = now
	noticeRemote:FireClient(player, text)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function isOnPad(player: Player, pad: Pad): boolean
	local root = rootOf(player)
	if not root then
		return false
	end
	local offset = root.Position - pad.Part.Position
	local flat = Vector3.new(offset.X, 0, offset.Z).Magnitude
	return flat <= PartyConfig.PadRadius and offset.Y >= -2 and offset.Y <= PartyConfig.PadHeight
end

local function sendOffPad(player: Player, pad: Pad)
	local root = rootOf(player)
	if root then
		-- Towards the spawn, just outside the pad.
		local target = pad.Part.Position + Vector3.new(0, 3.5, -(PartyConfig.PadRadius + 6))
		root.CFrame = CFrame.new(target)
	end
end

local function memberIds(pad: Pad): string
	local ids = {}
	for _, member in pad.Members do
		table.insert(ids, tostring(member.UserId))
	end
	return table.concat(ids, ",")
end

local function publish(pad: Pad)
	local part = pad.Part
	part:SetAttribute("HostUserId", if pad.Host then pad.Host.UserId else 0)
	part:SetAttribute("Mode", pad.Mode)
	part:SetAttribute("Members", memberIds(pad))
	local endsAt = 0
	if pad.CountdownEnd then
		endsAt = workspace:GetServerTimeNow() + math.max(pad.CountdownEnd - os.clock(), 0)
	end
	part:SetAttribute("CountdownEndsAt", endsAt)

	if pad.Host then
		pad.Sign.Text = `Party of {pad.Size}\n{#pad.Members}/{pad.Size} · {pad.Mode}\nHost: {pad.Host.DisplayName}`
	else
		pad.Sign.Text = `Party of {pad.Size}\nStep on to start a party`
	end
end

local function resetPad(pad: Pad)
	pad.Host = nil
	pad.Members = {}
	pad.Mode = PartyConfig.DefaultMode
	pad.Kicked = {}
	pad.CountdownEnd = nil
	publish(pad)
end

-- Starts or cancels the full-pad countdown after any membership change.
local function updateCountdown(pad: Pad)
	if #pad.Members >= pad.Size and #pad.Members > 0 then
		if not pad.CountdownEnd then
			pad.CountdownEnd = os.clock() + PartyConfig.FullCountdown
		end
	else
		pad.CountdownEnd = nil
	end
end

local function removeMember(player: Player, pad: Pad)
	local index = table.find(pad.Members, player)
	if not index then
		return
	end
	table.remove(pad.Members, index)
	padOf[player] = nil
	if pad.Host == player then
		pad.Host = pad.Members[1] -- the next member who joined takes over
	end
	if #pad.Members == 0 then
		resetPad(pad)
		return
	end
	updateCountdown(pad)
	publish(pad)
end

local function launch(pad: Pad)
	local host = pad.Host
	if not host or #pad.Members == 0 then
		return
	end
	local info: LaunchInfo = { Size = pad.Size, Host = host, Members = table.clone(pad.Members), Mode = pad.Mode }
	local members = info.Members
	resetPad(pad)
	for _, member in members do
		padOf[member] = nil
		sendOffPad(member, pad)
	end
	if #launchHandlers == 0 then
		print(`[PartyService] Launch of a party of {#members} on the pad of {info.Size} (no teleport handler yet)`)
		return
	end
	for _, handler in launchHandlers do
		task.spawn(handler, info)
	end
end

local function canJoin(player: Player, pad: Pad): (boolean, string?)
	if pad.Kicked[player.UserId] then
		return false, "The host removed you from this pad"
	end
	if #pad.Members >= pad.Size then
		return false, "This party is full"
	end
	local host = pad.Host
	local sameRobloxParty = host ~= nil and host.PartyId ~= "" and player.PartyId == host.PartyId
	if host and pad.Mode == "Friends" and not sameRobloxParty then
		local ok, isFriend = pcall(function()
			return player:IsFriendsWith(host.UserId)
		end)
		if not ok or not isFriend then
			return false, `Only friends of {host.DisplayName} can join`
		end
	end
	return true, nil
end

-- Moves the rest of a Roblox party onto the pad the first of them took, as far as there is room.
local function bringRobloxParty(first: Player, pad: Pad)
	local partyId = first.PartyId -- server only; "" when not in a Roblox party
	if partyId == "" then
		return
	end
	local ok, others = pcall(function()
		return SocialService:GetPlayersByPartyId(partyId)
	end)
	if not ok or type(others) ~= "table" then
		return
	end
	local left = 0
	local placed = 0
	for _, other in others do
		if other ~= first and other:IsDescendantOf(Players) and not padOf[other] then
			if pad.Kicked[other.UserId] or #pad.Members >= pad.Size then
				left += 1
			else
				table.insert(pad.Members, other)
				padOf[other] = pad
				placed += 1
				-- Put them on the pad, spread round the middle, so the next pad check keeps them in.
				local root = rootOf(other)
				if root then
					local angle = placed * 2.4
					root.CFrame = CFrame.new(pad.Part.Position + Vector3.new(math.cos(angle) * 3, 3.5, math.sin(angle) * 3))
				end
				notice(other, `Your Roblox party joined a party of {pad.Size}`)
			end
		end
	end
	if left > 0 then
		notice(first, `The pad is full: {left} from your Roblox party could not join`)
	end
end

local function tryJoin(player: Player, pad: Pad)
	if joining[player] then
		return
	end
	joining[player] = true
	local ok, why = canJoin(player, pad) -- may yield (friends check)
	joining[player] = nil
	-- Things may have changed while the friends check ran.
	if padOf[player] or not isOnPad(player, pad) or not player:IsDescendantOf(Players) then
		return
	end
	if ok then
		ok, why = canJoin(player, pad)
	end
	if not ok then
		if why then
			notice(player, why)
		end
		return
	end
	table.insert(pad.Members, player)
	padOf[player] = pad
	if not pad.Host then
		pad.Host = player
	end
	bringRobloxParty(player, pad)
	updateCountdown(pad)
	publish(pad)
end

-- Remote --------------------------------------------------------------------

local function onAction(player: Player, action: unknown, arg: unknown): (boolean, string?)
	local now = os.clock()
	if (lastAction[player] or 0) + PartyConfig.ActionCooldown > now then
		return false, "Slow down"
	end
	lastAction[player] = now

	local pad = padOf[player]
	if not pad then
		return false, "You are not in a party"
	end
	if pad.Host ~= player then
		return false, "Only the host can do that"
	end

	if action == "SetMode" then
		if type(arg) ~= "string" or not table.find(PartyConfig.Modes, arg) then
			return false, "Unknown mode"
		end
		pad.Mode = arg
		publish(pad)
		return true, nil
	elseif action == "Kick" then
		if type(arg) ~= "number" or arg ~= arg then
			return false, "Unknown player"
		end
		local target: Player? = nil
		for _, member in pad.Members do
			if member.UserId == arg then
				target = member
			end
		end
		if not target then
			return false, "That player is not in your party"
		end
		if target == player then
			return false, "You can't kick yourself"
		end
		pad.Kicked[target.UserId] = true
		removeMember(target, pad)
		sendOffPad(target, pad)
		notice(target, "The host removed you from the party")
		return true, nil
	elseif action == "Start" then
		launch(pad)
		return true, nil
	end
	return false, "Unknown action"
end

-- Pads ----------------------------------------------------------------------

local function buildPad(size: number): Pad
	local part = Instance.new("Part")
	part.Name = `Pad{size}`
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(1, PartyConfig.PadRadius * 2, PartyConfig.PadRadius * 2)
	part.CFrame = CFrame.new(PartyConfig.GetPadPosition(size)) * CFrame.Angles(0, 0, math.pi / 2)
	part.Anchored = true
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(70, 160, 255)
	part.TopSurface = Enum.SurfaceType.Smooth
	part:SetAttribute("Size", size)

	local gui = Instance.new("BillboardGui")
	gui.Name = "Sign"
	gui.Size = UDim2.fromOffset(220, 80)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 7, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 120
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(20, 30, 50)
	label.BackgroundTransparency = 0.25
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 16
	label.TextWrapped = true
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = label

	local pad: Pad = {
		Size = size,
		Part = part,
		Sign = label,
		Host = nil,
		Members = {},
		Mode = PartyConfig.DefaultMode,
		Kicked = {},
		CountdownEnd = nil,
	}
	publish(pad)
	return pad
end

local function tick()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		if player.Presence == Enum.PlayerPresence.Connected then
			local current = padOf[player]
			if current then
				if not isOnPad(player, current) then
					removeMember(player, current)
				end
			else
				for _, pad in pads do
					if isOnPad(player, pad) then
						task.spawn(tryJoin, player, pad)
						break
					end
				end
			end
		end
	end
	for _, pad in pads do
		if pad.CountdownEnd and now >= pad.CountdownEnd then
			launch(pad)
		end
	end
end

-- Public API ----------------------------------------------------------------

-- Registers a function that runs when a party launches (the teleport task uses this).
function PartyService.OnLaunch(handler: (LaunchInfo) -> ())
	table.insert(launchHandlers, handler)
end

-- The pad a player is in, as its size, or nil.
function PartyService.GetPartySize(player: Player): number?
	local pad = padOf[player]
	return if pad then pad.Size else nil
end

function PartyService.Start()
	noticeRemote = Remotes.Event("Notice")
	Remotes.Function("PartyAction").OnServerInvoke = onAction

	local folder = Instance.new("Folder")
	folder.Name = "PartyPads"
	for size = PartyConfig.MinPadSize, PartyConfig.MaxPadSize do
		local pad = buildPad(size)
		pads[size] = pad
		pad.Part.Parent = folder
	end
	folder.Parent = workspace

	Players.PlayerRemoving:Connect(function(player)
		local pad = padOf[player]
		if pad then
			removeMember(player, pad)
		end
		lastAction[player] = nil
		lastNotice[player] = nil
		joining[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(PartyConfig.PadTick)
			tick()
		end
	end)
end

return PartyService
