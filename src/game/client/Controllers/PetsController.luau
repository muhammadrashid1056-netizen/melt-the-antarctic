--!strict
-- PetsController: the pets panel (placeholder looks; the art pass is milestone 8).
--   A "Pets" button on the left edge, under the deposit buttons, opens a list of every pet you own with
--   Equip / Unequip buttons. Equipped pets are listed first. The server decides (slots, ownership).
-- Reads the player attributes Pets, EquippedPets, PetSlots and PetCount; calls EquipPet and UnequipPet.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PetConfig = require(ReplicatedStorage.Shared.Config.PetConfig)
local NotificationController = require(script.Parent.NotificationController)

local HudLayout = require(script.Parent.HudLayout)

local PetsController = {}

local player = Players.LocalPlayer

local BG = Color3.fromRGB(20, 30, 50)
local ROW = Color3.fromRGB(35, 50, 80)
local GREEN = Color3.fromRGB(60, 170, 100)
local GREY = Color3.fromRGB(80, 90, 105)
local RED = Color3.fromRGB(200, 70, 60)

type OwnedPet = { Id: number, Species: string, Rarity: number, Golden: boolean }

local function make(className: string, props: { [string]: any }, parent: Instance): any
	local inst = Instance.new(className)
	for key, value in props do
		(inst :: any)[key] = value
	end
	inst.Parent = parent
	return inst
end

local function button(parent: Instance, text: string, color: Color3): TextButton
	local b = make("TextButton", {
		Text = text,
		BackgroundColor3 = color,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
	}, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
	return b
end

-- Reads the "Pets" folder the server keeps under the Player (see PetService.publish).
local function readOwned(): ({ OwnedPet }, { [number]: number })
	local list: { OwnedPet } = {}
	local slotOf: { [number]: number } = {}
	local folder = player:FindFirstChild("Pets")
	if folder then
		for _, entry in folder:GetChildren() do
			local id = tonumber(entry.Name)
			local species = entry:GetAttribute("Species")
			local rarity = entry:GetAttribute("Rarity")
			if id and type(species) == "string" and PetConfig.Species[species] and type(rarity) == "number" then
				table.insert(list, { Id = id, Species = species, Rarity = rarity, Golden = entry:GetAttribute("Golden") == true })
				local slot = entry:GetAttribute("Slot")
				if type(slot) == "number" and slot > 0 then
					slotOf[id] = slot
				end
			end
		end
	end
	return list, slotOf
end

local function mergeCall(species: string, rarity: number)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MergePets") :: RemoteFunction
		local ok, why = remote:InvokeServer(species, rarity)
		if ok then
			local newRarity, golden = PetConfig.GetMerged(species, rarity)
			local info = PetConfig.GetRarity(newRarity)
			NotificationController.Show(`Merged: {if golden then "Golden" elseif info then info.Id else ""} {PetConfig.Get(species).DisplayName}!`)
		elseif type(why) == "string" then
			NotificationController.Show(why)
		end
	end)
end

local function call(remoteName: string, petId: number)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(remoteName) :: RemoteFunction
		local ok, why = remote:InvokeServer(petId)
		if not ok and type(why) == "string" then
			NotificationController.Show(why)
		end
	end)
end

function PetsController.Start()
	local gui = make("ScreenGui", { Name = "Pets", ResetOnSpawn = false, DisplayOrder = 1 }, player:WaitForChild("PlayerGui"))

	local open = button(gui, "Pets", Color3.fromRGB(120, 90, 190))
	open.Name = "OpenPets"
	HudLayout.Dock(open, 2)

	local panel = make("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.92, 0.92),
		BackgroundColor3 = BG,
		Visible = false,
	}, gui)
	make("UISizeConstraint", { MaxSize = Vector2.new(460, 440) }, panel)
	make("UICorner", { CornerRadius = UDim.new(0, 12) }, panel)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 12),
		PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
	}, panel)

	make("TextLabel", {
		Text = "Pets",
		Size = UDim2.new(1, -60, 0, 28),
		BackgroundTransparency = 1,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, panel)
	local summary = make("TextLabel", {
		Size = UDim2.new(1, -60, 0, 20),
		Position = UDim2.fromOffset(0, 30),
		BackgroundTransparency = 1,
		TextColor3 = Color3.fromRGB(150, 210, 255),
		Font = Enum.Font.Gotham,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, panel)
	local close = button(panel, "X", RED)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.fromScale(1, 0)
	close.Size = UDim2.fromOffset(44, 40)
	close.TextSize = 18

	local list = make("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 60),
		Size = UDim2.new(1, 0, 1, -60),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, panel)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local empty = make("TextLabel", {
		Text = "No pets yet. Thaw eggs at a Thaw Station to get pets. Merge 5 of the same pet into a rarer one, up to Golden.",
		Size = UDim2.new(1, 0, 0, 60),
		BackgroundTransparency = 1,
		TextColor3 = Color3.fromRGB(170, 180, 195),
		Font = Enum.Font.Gotham,
		TextSize = 16,
		TextWrapped = true,
		Visible = false,
	}, panel)
	empty.Position = UDim2.fromOffset(0, 70)

	local function render()
		for _, child in list:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local owned, slotOf = readOwned()
		local equippedCount = 0
		for _ in slotOf do
			equippedCount += 1
		end
		local slots = (player:GetAttribute("PetSlots") :: number?) or PetConfig.BaseSlots
		summary.Text = `Equipped {equippedCount}/{slots}  ·  Owned {#owned}`
		empty.Visible = #owned == 0

		-- Groups of the same species and rarity (not Golden) that have enough to merge.
		local groups: { [string]: { Species: string, Rarity: number, Count: number } } = {}
		for _, pet in owned do
			if not pet.Golden then
				local key = `{pet.Species}:{pet.Rarity}`
				local group = groups[key]
				if group then
					group.Count += 1
				else
					groups[key] = { Species = pet.Species, Rarity = pet.Rarity, Count = 1 }
				end
			end
		end
		local mergeable = {}
		for _, group in groups do
			if group.Count >= PetConfig.MergeCount then
				table.insert(mergeable, group)
			end
		end
		table.sort(mergeable, function(a, b)
			if a.Rarity ~= b.Rarity then
				return a.Rarity > b.Rarity
			end
			return a.Species < b.Species
		end)
		for index, group in mergeable do
			local species = PetConfig.Get(group.Species)
			local rarity = PetConfig.GetRarity(group.Rarity)
			local newRarity, golden = PetConfig.GetMerged(group.Species, group.Rarity)
			local nextRarity = PetConfig.GetRarity(newRarity)
			local row = make("Frame", { Size = UDim2.new(1, -8, 0, 56), BackgroundColor3 = Color3.fromRGB(70, 60, 30), LayoutOrder = index - 1000 }, list)
			make("UICorner", { CornerRadius = UDim.new(0, 8) }, row)
			make("TextLabel", {
				Text = `Merge {PetConfig.MergeCount} {species.DisplayName} ({if rarity then rarity.Id else "?"})`,
				Position = UDim2.fromOffset(12, 4),
				Size = UDim2.new(1, -120, 0, 24),
				BackgroundTransparency = 1,
				TextColor3 = Color3.fromRGB(255, 210, 80),
				Font = Enum.Font.GothamBold,
				TextSize = 15,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}, row)
			make("TextLabel", {
				Text = `You have {group.Count}. Makes 1 {if golden then "Golden" elseif nextRarity then nextRarity.Id else "?"}, melts {string.format("%.1f", PetConfig.GetPower(group.Species, newRarity, golden))} HP/s`,
				Position = UDim2.fromOffset(12, 28),
				Size = UDim2.new(1, -120, 0, 22),
				BackgroundTransparency = 1,
				TextColor3 = Color3.fromRGB(230, 220, 170),
				Font = Enum.Font.Gotham,
				TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}, row)
			local mergeButton = button(row, "Merge", Color3.fromRGB(200, 150, 40))
			mergeButton.AnchorPoint = Vector2.new(1, 0.5)
			mergeButton.Position = UDim2.new(1, -8, 0.5, 0)
			mergeButton.Size = UDim2.fromOffset(88, 38)
			mergeButton.Activated:Connect(function()
				mergeCall(group.Species, group.Rarity)
			end)
		end

		table.sort(owned, function(a, b)
			local ea, eb = slotOf[a.Id] ~= nil, slotOf[b.Id] ~= nil
			if ea ~= eb then
				return ea
			end
			if a.Golden ~= b.Golden then
				return a.Golden
			end
			if a.Rarity ~= b.Rarity then
				return a.Rarity > b.Rarity
			end
			return a.Id < b.Id
		end)

		for index, pet in owned do
			local species = PetConfig.Get(pet.Species)
			local rarity = PetConfig.GetRarity(pet.Rarity)
			local isOn = slotOf[pet.Id] ~= nil
			local row = make("Frame", { Size = UDim2.new(1, -8, 0, 56), BackgroundColor3 = ROW, LayoutOrder = index }, list)
			make("UICorner", { CornerRadius = UDim.new(0, 8) }, row)
			make("Frame", {
				Size = UDim2.fromOffset(8, 56),
				BackgroundColor3 = if pet.Golden then PetConfig.GoldenColor elseif rarity then rarity.Color else GREY,
				BorderSizePixel = 0,
			}, row)
			make("TextLabel", {
				Text = `{if pet.Golden then "Golden " else ""}{species.DisplayName}`,
				Position = UDim2.fromOffset(16, 4),
				Size = UDim2.new(1, -120, 0, 24),
				BackgroundTransparency = 1,
				TextColor3 = if pet.Golden then PetConfig.GoldenColor else Color3.new(1, 1, 1),
				Font = Enum.Font.GothamBold,
				TextSize = 16,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}, row)
			local power = PetConfig.GetPower(pet.Species, pet.Rarity, pet.Golden)
			make("TextLabel", {
				Text = `{if pet.Golden then "Golden" elseif rarity then rarity.Id else "?"}  ·  melts {string.format("%.1f", power)} HP/s`,
				Position = UDim2.fromOffset(16, 28),
				Size = UDim2.new(1, -120, 0, 22),
				BackgroundTransparency = 1,
				TextColor3 = if pet.Golden then PetConfig.GoldenColor elseif rarity then rarity.Color else Color3.new(1, 1, 1),
				Font = Enum.Font.Gotham,
				TextSize = 14,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, row)
			local action = button(row, if isOn then "Unequip" else "Equip", if isOn then GREY else GREEN)
			action.AnchorPoint = Vector2.new(1, 0.5)
			action.Position = UDim2.new(1, -8, 0.5, 0)
			action.Size = UDim2.fromOffset(88, 38)
			action.Activated:Connect(function()
				call(if isOn then "UnequipPet" else "EquipPet", pet.Id)
			end)
		end
	end

	local pending = false
	local function requestRender()
		if pending or not panel.Visible then
			return
		end
		pending = true
		task.defer(function()
			pending = false
			render()
		end)
	end
	player:GetAttributeChangedSignal("PetSlots"):Connect(requestRender)
	player:GetAttributeChangedSignal("PetCount"):Connect(requestRender)
	player:GetAttributeChangedSignal("PetsEquipped"):Connect(requestRender)
	-- A pet's equip state is its Slot attribute, so refresh when the folder or any pet changes.
	local function watchFolder(folder: Instance)
		folder.ChildAdded:Connect(function(entry)
			entry.AttributeChanged:Connect(requestRender)
			requestRender()
		end)
		folder.ChildRemoved:Connect(requestRender)
		for _, entry in folder:GetChildren() do
			entry.AttributeChanged:Connect(requestRender)
		end
	end
	local existing = player:FindFirstChild("Pets")
	if existing then
		watchFolder(existing)
	end
	player.ChildAdded:Connect(function(child)
		if child.Name == "Pets" then
			watchFolder(child)
			requestRender()
		end
	end)

	open.Activated:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			render()
		end
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
end

return PetsController
