--!strict
-- BoardService (Lobby): builds the "Top melters" board (placeholder looks) and refreshes it from the MemoryStore sorted map
-- the Game writes (LeaderboardService, LeaderboardConfig). It reads the top few every ReadSeconds. Every call is in a pcall:
-- if MemoryStore is unavailable the board says so instead of erroring.

local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardConfig = require(ReplicatedStorage.Shared.Config.LeaderboardConfig)

local BoardService = {}

local rows: { TextLabel } = {}

local function build()
	local board = Instance.new("Part")
	board.Name = "TopMeltersBoard"
	board.Anchored = true
	board.Size = LeaderboardConfig.BoardSize
	board.Position = LeaderboardConfig.BoardPosition
	board.Color = Color3.fromRGB(25, 35, 55)
	board.Material = Enum.Material.SmoothPlastic
	board.Orientation = Vector3.new(0, 180, 0) -- front face towards +z, the spawn side
	board.Parent = workspace

	local legs = Instance.new("Part")
	legs.Name = "Post"
	legs.Anchored = true
	legs.Size = Vector3.new(2, LeaderboardConfig.BoardPosition.Y - LeaderboardConfig.BoardSize.Y / 2, 2)
	legs.Position = Vector3.new(LeaderboardConfig.BoardPosition.X, legs.Size.Y / 2, LeaderboardConfig.BoardPosition.Z)
	legs.Color = Color3.fromRGB(70, 80, 100)
	legs.Parent = board

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = board

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 90)
	title.BackgroundTransparency = 1
	title.Text = "TOP MELTERS\nrecent players, blocks melted"
	title.TextColor3 = Color3.fromRGB(255, 215, 120)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 38
	title.Parent = gui

	local rowHeight = (LeaderboardConfig.BoardSize.Y * 40 - 100) / LeaderboardConfig.Entries
	for index = 1, LeaderboardConfig.Entries do
		local row = Instance.new("TextLabel")
		row.Position = UDim2.fromOffset(24, 96 + (index - 1) * rowHeight)
		row.Size = UDim2.new(1, -48, 0, rowHeight)
		row.BackgroundTransparency = 1
		row.TextColor3 = Color3.new(1, 1, 1)
		row.Font = Enum.Font.GothamMedium
		row.TextSize = 30
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.Text = ""
		row.Parent = gui
		rows[index] = row
	end
end

local function refresh()
	local ok, items = pcall(function()
		local map = MemoryStoreService:GetSortedMap(LeaderboardConfig.MapName)
		return map:GetRangeAsync(Enum.SortDirection.Descending, LeaderboardConfig.Entries)
	end)
	for index, row in rows do
		local item = if ok and type(items) == "table" then items[index] else nil
		if item then
			row.Text = `{index}.  {tostring(item.value)}  -  {math.floor(tonumber(item.sortKey) or 0)}`
		elseif index == 1 then
			row.Text = if ok then "No scores yet. Be the first!" else "Board unavailable right now"
		else
			row.Text = ""
		end
	end
end

function BoardService.Start()
	build()
	task.spawn(function()
		while true do
			refresh()
			task.wait(LeaderboardConfig.ReadSeconds)
		end
	end)
end

return BoardService
