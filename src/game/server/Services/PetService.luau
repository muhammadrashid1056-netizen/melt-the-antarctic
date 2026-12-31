--!strict
-- PetService: the pets a player owns and has equipped. (Eggs, auto-melt and merging are later tasks.)
--
-- Remotes (RemoteFunction, client to server, all return ok, why):
--   EquipPet(petId)    equips an owned, unequipped pet if a slot is free
--   UnequipPet(petId)  unequips an equipped pet
-- Replicated for the pets panel: a Folder "Pets" under the Player (one child per pet, see publish) and the
-- Player attributes PetSlots, PetCount and PetsEquipped.
-- Auto-melt: a loop every PetConfig.AutoMeltTick seconds lets the equipped pets work on their own ice (PetWork), through
-- IceService (so breaking, drops and the melt bar work exactly as for a tool), only in zones the player has unlocked.
-- Clients show the pets themselves (PetsWorldController): the attribute Work on a pet's entry is the spot it goes to, the
-- PetHit event (a batch of {ownerUserId, petId, x, y, z}) its strikes.
--
-- API for other services: Grant, GetEquipped, GetSlots. Pets are saved in data.Pets and data.EquippedPets.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DataConfig = require(ReplicatedStorage.Shared.Config.DataConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)
local PetConfig = require(ReplicatedStorage.Shared.Config.PetConfig)
local DataService = require(script.Parent.DataService)
local MonetizationService = require(script.Parent.MonetizationService)
local PetWork = require(script.Parent.PetWork)
local Remotes = require(script.Parent.Parent.Remotes)

type PlayerData = DataConfig.PlayerData
type Pet = DataConfig.Pet

local PetService = {}

local lastAction: { [Player]: number } = {}
local hitRemote: RemoteEvent
local lent: { [Player]: { Pet } } = {} -- Studio only (Debug): they work like equipped ones and are in no save

local function slotsFor(player: Player, _data: PlayerData): number
	return PetConfig.GetSlots(if MonetizationService.OwnsPass(player, "PetSlots") then MonetizationConfig.ExtraPetSlots else 0)
end

local function findPet(data: PlayerData, petId: number): Pet?
	for _, pet in data.Pets do
		if pet.Id == petId then
			return pet
		end
	end
	return nil
end

local function isEquipped(data: PlayerData, petId: number): number?
	return table.find(data.EquippedPets, petId)
end

-- Attribute strings are limited to 50 characters, so the collection is replicated as instances instead:
-- a Folder "Pets" under the Player with one child Folder per pet, named by its id, with the attributes
-- Species (string), Rarity (number), Golden (boolean) and Slot (number: 0 = not equipped, else the equip order).
local function petsFolder(player: Player): Folder
	local folder = player:FindFirstChild("Pets")
	if folder and folder:IsA("Folder") then
		return folder
	end
	local created = Instance.new("Folder")
	created.Name = "Pets"
	created.Parent = player
	return created
end

local function publish(player: Player, data: PlayerData)
	local folder = petsFolder(player)
	local wanted: { [string]: boolean } = {}
	for _, pet in data.Pets do
		local name = tostring(pet.Id)
		wanted[name] = true
		local entry = folder:FindFirstChild(name)
		if not entry then
			entry = Instance.new("Folder")
			entry.Name = name
			entry:SetAttribute("Species", pet.Species)
			entry:SetAttribute("Rarity", pet.Rarity)
			entry:SetAttribute("Golden", pet.Golden)
			entry.Parent = folder
		end
		entry:SetAttribute("Slot", table.find(data.EquippedPets, pet.Id) or 0)
	end
	for i, pet in lent[player] or {} do
		local name = tostring(pet.Id)
		wanted[name] = true
		if not folder:FindFirstChild(name) then
			local entry = Instance.new("Folder")
			entry.Name = name
			entry:SetAttribute("Species", pet.Species)
			entry:SetAttribute("Rarity", pet.Rarity)
			entry:SetAttribute("Golden", pet.Golden)
			entry:SetAttribute("Slot", #data.EquippedPets + i)
			entry.Parent = folder
		end
	end
	for _, child in folder:GetChildren() do
		if not wanted[child.Name] then
			child:Destroy()
		end
	end
	player:SetAttribute("PetSlots", slotsFor(player, data))
	player:SetAttribute("PetCount", #data.Pets)
	player:SetAttribute("PetsEquipped", #data.EquippedPets)
end

-- A save can come from an older version: drop pets that no longer exist, fix ids and the equipped list.
local function sanitize(data: PlayerData)
	local seen: { [number]: boolean } = {}
	local clean: { Pet } = {}
	local highest = 0
	for _, pet in data.Pets do
		local id = pet.Id
		local valid = type(id) == "number" and id == math.floor(id) and id >= 1 and not seen[id]
		if valid and PetConfig.IsValidRarity(pet.Species, pet.Rarity) and #clean < PetConfig.MaxOwned then
			seen[id] = true
			highest = math.max(highest, id)
			-- There is one golden form of each species; older saves may have golden ones of a lower rarity.
			local golden = pet.Golden == true
			table.insert(clean, { Id = id, Species = pet.Species, Rarity = if golden then PetConfig.Get(pet.Species).MaxRarity else pet.Rarity, Golden = golden })
		end
	end
	data.Pets = clean
	data.NextPetId = math.max(math.floor(data.NextPetId or 1), highest + 1)

	local equipped: { number } = {}
	-- The pass is not known yet when a save loads, so allow the most slots a pass owner could have.
	local slots = PetConfig.GetSlots(MonetizationConfig.ExtraPetSlots)
	for _, id in data.EquippedPets do
		if seen[id] and not table.find(equipped, id) and #equipped < slots then
			table.insert(equipped, id)
		end
	end
	data.EquippedPets = equipped
end

local function readyData(player: Player): PlayerData?
	return if DataService.IsReady(player) then DataService.GetData(player) else nil
end

local function throttled(player: Player): boolean
	local now = os.clock()
	if (lastAction[player] or 0) + PetConfig.ActionCooldown > now then
		return true
	end
	lastAction[player] = now
	return false
end

local function onEquip(player: Player, petId: unknown): (boolean, string?)
	if type(petId) ~= "number" or petId ~= math.floor(petId) then
		return false, "Unknown pet"
	end
	if throttled(player) then
		return false, "Too fast"
	end
	local data = readyData(player)
	if not data then
		return false, "Still loading"
	end
	if not findPet(data, petId) then
		return false, "You don't own that pet"
	end
	if isEquipped(data, petId) then
		return false, "Already equipped"
	end
	if #data.EquippedPets >= slotsFor(player, data) then
		return false, "No free pet slot"
	end
	table.insert(data.EquippedPets, petId)
	publish(player, data)
	return true, nil
end

local function onUnequip(player: Player, petId: unknown): (boolean, string?)
	if type(petId) ~= "number" or petId ~= math.floor(petId) then
		return false, "Unknown pet"
	end
	if throttled(player) then
		return false, "Too fast"
	end
	local data = readyData(player)
	if not data then
		return false, "Still loading"
	end
	local index = isEquipped(data, petId)
	if not index then
		return false, "That pet is not equipped"
	end
	table.remove(data.EquippedPets, index)
	publish(player, data)
	return true, nil
end

-- Merging: PetConfig.MergeCount (5) pets of the same species AND rarity, none Golden, become one of the
-- next rarity; five of the species' highest become its Golden form (PetConfig.GetMerged). Pets that are not equipped are used first; if an
-- equipped pet has to be used, the new one takes its slot. The merge is saved straight away.
local function onMerge(player: Player, speciesId: unknown, rarity: unknown): (boolean, string?, number?)
	if type(speciesId) ~= "string" or type(rarity) ~= "number" or rarity ~= math.floor(rarity) then
		return false, "Unknown pet"
	end
	if not PetConfig.Species[speciesId] or not PetConfig.IsValidRarity(speciesId, rarity) then
		return false, "Unknown pet"
	end
	if throttled(player) then
		return false, "Too fast"
	end
	local data = readyData(player)
	if not data then
		return false, "Still loading"
	end

	local matches: { Pet } = {}
	for _, pet in data.Pets do
		if pet.Species == speciesId and pet.Rarity == rarity and not pet.Golden then
			table.insert(matches, pet)
		end
	end
	local need = PetConfig.MergeCount
	if #matches < need then
		return false, `You need {need} of the same pet to merge`
	end
	-- Not equipped first, then equipped; oldest first within each.
	table.sort(matches, function(a, b)
		local ea, eb = isEquipped(data, a.Id) ~= nil, isEquipped(data, b.Id) ~= nil
		if ea ~= eb then
			return eb
		end
		return a.Id < b.Id
	end)

	local used: { [number]: boolean } = {}
	local inheritedSlot: number? = nil -- position in EquippedPets the new one takes over
	for index = 1, need do
		local id = matches[index].Id
		used[id] = true
		local slot = isEquipped(data, id)
		if slot and (inheritedSlot == nil or slot < inheritedSlot) then
			inheritedSlot = slot
		end
	end

	local kept: { Pet } = {}
	for _, pet in data.Pets do
		if not used[pet.Id] then
			table.insert(kept, pet)
		end
	end
	local newRarity, golden = PetConfig.GetMerged(speciesId, rarity)
	local merged: Pet = { Id = data.NextPetId, Species = speciesId, Rarity = newRarity, Golden = golden }
	data.NextPetId += 1
	table.insert(kept, merged)
	data.Pets = kept

	local equipped: { number } = {}
	for position, id in data.EquippedPets do
		if position == inheritedSlot then
			table.insert(equipped, merged.Id)
		elseif not used[id] then
			table.insert(equipped, id)
		end
	end
	data.EquippedPets = equipped

	publish(player, data)
	task.spawn(DataService.SaveNow, player)
	return true, nil, merged.Id
end

-- Public API ----------------------------------------------------------------

-- A creature follows the player home as a pet, once per save per species. Returns a text for the player, or nil.
function PetService.Tame(player: Player, speciesId: string): string?
	local data = readyData(player)
	if not data or data.TamedCreatures[speciesId] then
		return nil
	end
	local species = PetConfig.Get(speciesId)
	local pet, why = PetService.Grant(player, speciesId, species.MinRarity, false)
	if pet then
		data.TamedCreatures[speciesId] = true
		return `A {species.DisplayName} followed you home! Check your pets.`
	end
	return if why then `A {species.DisplayName} wanted to follow you, but: {why}` else nil
end

-- Adds a pet to the player's collection. Returns the pet, or nil and why (full, bad species or rarity).
function PetService.Grant(player: Player, speciesId: string, rarity: number, golden: boolean?): (Pet?, string?)
	local data = readyData(player)
	if not data then
		return nil, "Still loading"
	end
	if not PetConfig.IsValidRarity(speciesId, rarity) then
		return nil, "That pet can't have that rarity"
	end
	if #data.Pets >= PetConfig.MaxOwned then
		return nil, "Your pet collection is full"
	end
	local pet: Pet = { Id = data.NextPetId, Species = speciesId, Rarity = if golden then PetConfig.Get(speciesId).MaxRarity else rarity, Golden = golden == true }
	data.NextPetId += 1
	table.insert(data.Pets, pet)
	publish(player, data)
	return pet, nil
end

-- Studio only (Debug): the next look of a species as a pet that works for you: each rarity, golden, all together, then none.
local nextLook: { [Player]: number } = {}
local lentId = 1000000
function PetService.DebugLend(player: Player, species: string): string
	local data = readyData(player)
	if not RunService:IsStudio() or not data then
		return "Not now"
	end
	local all = #PetConfig.Rarities
	local before = lent[player] and lent[player][1]
	local look = if before and before.Species ~= species then 1 else ((nextLook[player] or 0) + 1) % (all + 3)
	nextLook[player] = look
	local pets: { Pet } = {}
	local function lend(rarity: number, golden: boolean)
		lentId += 1
		table.insert(pets, { Id = lentId, Species = species, Rarity = rarity, Golden = golden })
	end
	local said = "none"
	if look >= 1 and look <= all then
		lend(look, false)
		said = PetConfig.Rarities[look].Id
	elseif look == all + 1 then
		lend(all, true)
		said = "Golden"
	elseif look == all + 2 then
		for rarity = 1, all do
			lend(rarity, false)
		end
		lend(all, true)
		said = "all of them"
	end
	lent[player] = pets
	publish(player, data)
	return `{PetConfig.Get(species).DisplayName}: {said}`
end

-- Studio only (Debug RESET SAVE): removes every pet.
function PetService.DebugClear(player: Player)
	local data = DataService.GetData(player)
	if data then
		data.Pets = {}
		data.EquippedPets = {}
		publish(player, data)
	end
end

-- The pets the player has equipped, in equip order (a copy, safe to keep).
function PetService.GetEquipped(player: Player): { Pet }
	local list: { Pet } = {}
	local data = readyData(player)
	if data then
		for _, id in data.EquippedPets do
			local pet = findPet(data, id)
			if pet then
				table.insert(list, table.clone(pet))
			end
		end
		for _, pet in lent[player] or {} do
			table.insert(list, table.clone(pet))
		end
	end
	return list
end

function PetService.GetSlots(player: Player): number
	local data = readyData(player)
	return if data then slotsFor(player, data) else PetConfig.BaseSlots
end

-- Auto-melt -----------------------------------------------------------------

local function autoMeltTick()
	local events: { { any } } = {}
	for _, player in Players:GetPlayers() do
		local data = readyData(player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if data and root and root:IsA("BasePart") and player.Presence == Enum.PlayerPresence.Connected then
			local folder = petsFolder(player)
			local workers: { PetWork.Worker } = {}
			for _, pet in PetService.GetEquipped(player) do
				table.insert(workers, {
					Id = pet.Id,
					Species = pet.Species,
					Rarity = pet.Rarity,
					Golden = pet.Golden,
					Power = PetConfig.GetPower(pet.Species, pet.Rarity, pet.Golden),
					Entry = folder:FindFirstChild(tostring(pet.Id)),
				})
			end
			PetWork.Step(player, root, workers, events)
		end
	end
	if #events > 0 then
		hitRemote:FireAllClients(events)
	end
end

function PetService.Start()
	hitRemote = Remotes.Event("PetHit")
	PetWork.Start()
	Remotes.Function("EquipPet").OnServerInvoke = onEquip
	Remotes.Function("UnequipPet").OnServerInvoke = onUnequip
	Remotes.Function("MergePets").OnServerInvoke = onMerge

	DataService.OnPlayerReady(function(player, data)
		sanitize(data)
		publish(player, data)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastAction[player] = nil
		lent[player] = nil
	end)

	MonetizationService.OnPassChanged(function(player: Player, passId: string)
		local data = DataService.IsReady(player) and DataService.GetData(player)
		if passId == "PetSlots" and data then
			publish(player, data)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(PetConfig.AutoMeltTick)
			autoMeltTick()
		end
	end)
end

return PetService
