--!strict
-- PartyController: the party panel and banners in the Lobby (placeholder looks; the art pass is milestone 8).
-- Reads the pad attributes the server publishes (HostUserId, Mode, Members, CountdownEndsAt) and shows a panel
-- while you are in a party: members, the countdown, and for the host a Mode button, Kick buttons and Start.
-- The host's buttons call the PartyAction remote; the server checks everything again.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PartyConfig = require(ReplicatedStorage.Shared.Config.PartyConfig)

local PartyController = {}

local localPlayer = Players.LocalPlayer

local BG = Color3.fromRGB(20, 30, 50)
local GREEN = Color3.fromRGB(60, 170, 100)
local RED = Color3.fromRGB(200, 70, 60)
local BLUE = Color3.fromRGB(60, 120, 200)

local function make(className: string, props: { [string]: any }, parent: Instance): any
	local inst = Instance.new(className)
	for key, value in props do
		(inst :: any)[key] = value
	end
	inst.Parent = parent
	return inst
end

local function styledButton(parent: Instance, text: string, color: Color3, size: UDim2): TextButton
	local button = make("TextButton", {
		Text = text,
		Size = size,
		BackgroundColor3 = color,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		AutoButtonColor = true,
	}, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, button)
	return button
end

local function parseIds(text: string): { number }
	local ids = {}
	for part in string.gmatch(text, "[^,]+") do
		local id = tonumber(part)
		if id then
			table.insert(ids, id)
		end
	end
	return ids
end

function PartyController.Start()
	local gui = make("ScreenGui", { Name = "Party", ResetOnSpawn = false, DisplayOrder = 1 }, localPlayer:WaitForChild("PlayerGui"))
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local action = remotes:WaitForChild("PartyAction") :: RemoteFunction
	local noticeRemote = remotes:WaitForChild("Notice") :: RemoteEvent
	local pads = workspace:WaitForChild("PartyPads")

	-- Banner ------------------------------------------------------------------
	local banner = make("TextLabel", {
		Size = UDim2.new(0.9, 0, 0, 40),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		BackgroundColor3 = BG,
		BackgroundTransparency = 0.15,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextWrapped = true,
		Visible = false,
	}, gui)
	make("UISizeConstraint", { MaxSize = Vector2.new(460, 60) }, banner)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, banner)
	local bannerId = 0
	local function showBanner(text: string)
		bannerId += 1
		local mine = bannerId
		banner.Text = text
		banner.Visible = true
		task.delay(3.5, function()
			if bannerId == mine then
				banner.Visible = false
			end
		end)
	end
	noticeRemote.OnClientEvent:Connect(function(text: unknown)
		if type(text) == "string" then
			showBanner(text)
		end
	end)

	-- Rejoin button ----------------------------------------------------------
	-- Shown while the server says (attribute RejoinPartyId) that your party's game is still running.
	local rejoin = styledButton(gui, "Rejoin your party", GREEN, UDim2.fromOffset(190, 44))
	rejoin.AnchorPoint = Vector2.new(0.5, 0)
	rejoin.Position = UDim2.new(0.5, 0, 0, 60)
	rejoin.Visible = false
	local rejoining = false
	local function updateRejoin()
		local id = localPlayer:GetAttribute("RejoinPartyId")
		rejoin.Visible = type(id) == "string" and id ~= "" and not rejoining
		local size = localPlayer:GetAttribute("RejoinSize")
		rejoin.Text = if type(size) == "number" then `Rejoin your party ({size})` else "Rejoin your party"
	end
	localPlayer:GetAttributeChangedSignal("RejoinPartyId"):Connect(updateRejoin)
	localPlayer:GetAttributeChangedSignal("RejoinSize"):Connect(updateRejoin)
	updateRejoin()
	rejoin.Activated:Connect(function()
		if rejoining then
			return
		end
		rejoining = true
		updateRejoin()
		task.spawn(function()
			local ok, message = (remotes:WaitForChild("RejoinParty") :: RemoteFunction):InvokeServer()
			if not ok and type(message) == "string" then
				showBanner(message)
			end
			task.wait(3) -- the teleport takes a moment; don't allow a double tap
			rejoining = false
			updateRejoin()
		end)
	end)

	-- Panel -------------------------------------------------------------------
	local panel = make("Frame", {
		Size = UDim2.new(0.92, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		BackgroundColor3 = BG,
		BackgroundTransparency = 0.1,
		Visible = false,
	}, gui)
	make("UISizeConstraint", { MaxSize = Vector2.new(360, 10000) }, panel)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, panel)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
	}, panel)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, panel)

	local title = make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 22),
		BackgroundTransparency = 1,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 1,
	}, panel)
	local status = make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		TextColor3 = Color3.fromRGB(150, 210, 255),
		Font = Enum.Font.Gotham,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 2,
	}, panel)
	local list = make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 3,
	}, panel)
	make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local buttons = make("Frame", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		LayoutOrder = 4,
	}, panel)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, buttons)
	local modeButton = styledButton(buttons, "Mode", BLUE, UDim2.new(0.5, -4, 1, 0))
	local startButton = styledButton(buttons, "Start now", GREEN, UDim2.new(0.5, -4, 1, 0))

	local function call(actionName: string, arg: any)
		task.spawn(function()
			local ok, message = action:InvokeServer(actionName, arg)
			if not ok and type(message) == "string" then
				showBanner(message)
			end
		end)
	end

	modeButton.Activated:Connect(function()
		local current = panel:GetAttribute("Mode")
		call("SetMode", if current == "Open" then "Friends" else "Open")
	end)
	startButton.Activated:Connect(function()
		call("Start", nil)
	end)

	-- Rendering ---------------------------------------------------------------
	local shownMembers = ""
	local shownHost = -1

	local function rebuildRows(ids: { number }, hostId: number)
		for _, child in list:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local amHost = hostId == localPlayer.UserId
		for index, id in ids do
			local row = make("Frame", {
				Size = UDim2.new(1, 0, 0, 30),
				BackgroundColor3 = Color3.fromRGB(35, 50, 80),
				LayoutOrder = index,
			}, list)
			make("UICorner", { CornerRadius = UDim.new(0, 6) }, row)
			local member = Players:GetPlayerByUserId(id)
			local name = if member then member.DisplayName else tostring(id)
			make("TextLabel", {
				Size = UDim2.new(1, -90, 1, 0),
				Position = UDim2.fromOffset(8, 0),
				BackgroundTransparency = 1,
				Text = if id == hostId then `{name} (host)` else name,
				TextColor3 = Color3.new(1, 1, 1),
				Font = Enum.Font.Gotham,
				TextSize = 15,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}, row)
			if amHost and id ~= localPlayer.UserId then
				local kick = styledButton(row, "Kick", RED, UDim2.new(0, 70, 1, -6))
				kick.Position = UDim2.new(1, -76, 0, 3)
				kick.TextSize = 14
				kick.Activated:Connect(function()
					call("Kick", id)
				end)
			end
		end
	end

	local function myPad(): BasePart?
		for _, pad in pads:GetChildren() do
			if pad:IsA("BasePart") then
				for _, id in parseIds((pad:GetAttribute("Members") :: string?) or "") do
					if id == localPlayer.UserId then
						return pad
					end
				end
			end
		end
		return nil
	end

	task.spawn(function()
		while true do
			task.wait(0.2)
			local pad = myPad()
			if not pad then
				panel.Visible = false
				shownMembers = ""
				shownHost = -1
			else
				panel.Visible = true
				local size = pad:GetAttribute("Size") :: number
				local mode = pad:GetAttribute("Mode") :: string
				local hostId = pad:GetAttribute("HostUserId") :: number
				local membersText = pad:GetAttribute("Members") :: string
				local ids = parseIds(membersText)
				local amHost = hostId == localPlayer.UserId
				panel:SetAttribute("Mode", mode)

				if membersText ~= shownMembers or hostId ~= shownHost then
					shownMembers = membersText
					shownHost = hostId
					rebuildRows(ids, hostId)
				end

				title.Text = `Party of {size}  ·  {#ids}/{size}`
				local endsAt = pad:GetAttribute("CountdownEndsAt") :: number
				local modeText = if mode == "Friends" then "Friends only" else "Open"
				if endsAt > 0 then
					status.Text = `{modeText}  ·  Launching in {math.max(math.ceil(endsAt - workspace:GetServerTimeNow()), 0)}`
				elseif amHost then
					status.Text = `{modeText}  ·  Waiting for players`
				else
					status.Text = `{modeText}  ·  Step off the pad to leave`
				end
				buttons.Visible = amHost
				modeButton.Text = if mode == "Friends" then "Friends only" else "Open"
			end
		end
	end)
end

return PartyController
