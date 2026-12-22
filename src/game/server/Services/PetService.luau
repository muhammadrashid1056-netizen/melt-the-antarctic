--!strict
-- PetService: the pets a player owns and has equipped. (Eggs, auto-melt and merging are later tasks.)
--
-- Remotes (RemoteFunction, client to server, all return ok, why):
--   EquipPet(petId)    equips an owned, unequipped pet if a slot is free
--   UnequipPet(petId)  unequips an equipped pet
-- Replicated for the pets panel: a Folder "Pets" under the Player (one child per pet, see publish) and the
-- Player attributes PetSlots, PetCount and PetsEquipped.
-- API for other services: Grant, GetEquipped, GetSlots. Pets are saved in data.Pets and data.EquippedPets.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(ReplicatedStorage.Shared.Config.DataConfig)
local PetConfig = require(ReplicatedStorage.Shared.Config.PetConfig)
local DataService = require(script.Parent.DataService)
local Remotes = require(script.Parent.Parent.Remotes)

type PlayerData = DataConfig.PlayerData
type Pet = DataConfig.Pet

local PetService = {}

local lastAction: { [Player]: number } = {}

local function slotsFor(_data: PlayerData): number
	return PetConfig.GetSlots(0) -- slot upgrades and the game pass add to this later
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
	for _, child in folder:GetChildren() do
		if not wanted[child.Name] then
			child:Destroy()
		end
	end
	player:SetAttribute("PetSlots", slotsFor(data))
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
			table.insert(clean, { Id = id, Species = pet.Species, Rarity = pet.Rarity, Golden = pet.Golden == true })
		end
	end
	data.Pets = clean
	data.NextPetId = math.max(math.floor(data.NextPetId or 1), highest + 1)

	local equipped: { number } = {}
	local slots = slotsFor(data)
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
	if #data.EquippedPets >= slotsFor(data) then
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

-- Public API ----------------------------------------------------------------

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
	local pet: Pet = { Id = data.NextPetId, Species = speciesId, Rarity = rarity, Golden = golden == true }
	data.NextPetId += 1
	table.insert(data.Pets, pet)
	publish(player, data)
	return pet, nil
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
	end
	return list
end

function PetService.GetSlots(player: Player): number
	local data = readyData(player)
	return if data then slotsFor(data) else PetConfig.BaseSlots
end

function PetService.Start()
	Remotes.Function("EquipPet").OnServerInvoke = onEquip
	Remotes.Function("UnequipPet").OnServerInvoke = onUnequip

	DataService.OnPlayerReady(function(player, data)
		sanitize(data)
		publish(player, data)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastAction[player] = nil
	end)
end

return PetService
