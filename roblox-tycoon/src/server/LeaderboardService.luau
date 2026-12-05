--!strict
--[[
	LeaderboardService
	Globale Bestenliste ueber einen OrderedDataStore, angezeigt auf einer
	Tafel in der Lobby und im HUD.

	Gewertet wird "Networth" (verdientes Geld plus Rebirths), nicht der
	aktuelle Kontostand -- sonst faellt man durch einen Rebirth aus der Liste.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Net = require(ReplicatedStorage.Shared.Net)
local EconomyService = require(script.Parent.EconomyService)

local LeaderboardService = {}

local store = DataStoreService:GetOrderedDataStore(Config.Data.LeaderboardStore)
local cached: { { Name: string, Value: number } } = {}
local nameCache: { [number]: string } = {}
local boardLabel: TextLabel? = nil

local function buildBoard()
	local board = Instance.new("Part")
	board.Name = "Leaderboard"
	board.Anchored = true
	board.Size = Vector3.new(24, 30, 1)
	board.Position = Vector3.new(0, 17, 132)
	board.Color = Color3.fromRGB(16, 18, 22)
	board.Material = Enum.Material.SmoothPlastic
	board.Parent = Workspace

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.PixelsPerStud = 28
	gui.MaxDistance = 400
	gui.Adornee = board
	gui.Parent = board

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 0.09)
	title.Font = Enum.Font.GothamBold
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.Text = "TOP CAMPUS"
	title.Parent = gui

	local list = Instance.new("TextLabel")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromScale(0.04, 0.1)
	list.Size = UDim2.fromScale(0.92, 0.88)
	list.Font = Enum.Font.Code
	list.TextXAlignment = Enum.TextXAlignment.Left
	list.TextYAlignment = Enum.TextYAlignment.Top
	list.TextScaled = false
	list.TextSize = 26
	list.TextColor3 = Color3.fromRGB(190, 255, 220)
	list.Text = "Wird geladen ..."
	list.Parent = gui

	boardLabel = list
end

local function render()
	if not boardLabel then
		return
	end

	if #cached == 0 then
		boardLabel.Text = "Noch keine Eintraege."
		return
	end

	local lines = {}
	for index, entry in cached do
		table.insert(lines, string.format("%2d. %-16s %s", index, entry.Name:sub(1, 16), Format.short(entry.Value)))
	end

	boardLabel.Text = table.concat(lines, "\n")
end

local function publish()
	for _, player in Players:GetPlayers() do
		local value = EconomyService.networth(player)
		if value > 0 then
			pcall(function()
				store:SetAsync(tostring(player.UserId), math.clamp(value, 0, 2 ^ 53))
			end)
		end
	end
end

local function fetch()
	local ok, pages = pcall(function()
		return store:GetSortedAsync(false, Config.Data.LeaderboardSize)
	end)

	if not ok or not pages then
		return
	end

	local entries = {}
	for _, item in (pages :: DataStorePages):GetCurrentPage() do
		local userId = tonumber(item.key)
		local name = "Spieler " .. tostring(item.key)

		if userId then
			-- Namen aendern sich selten; ohne Cache waeren das 25 Web-Calls
			-- bei jedem Aktualisieren.
			local cachedName = nameCache[userId]
			if not cachedName then
				local success, resolved = pcall(function()
					return Players:GetNameFromUserIdAsync(userId)
				end)
				if success then
					cachedName = resolved
					nameCache[userId] = resolved
				end
			end
			name = cachedName or name
		end

		table.insert(entries, { Name = name, Value = item.value })
	end

	cached = entries
	render()

	Net.event(Net.Events.Leaderboard):FireAllClients(cached)
end

function LeaderboardService.start()
	buildBoard()

	if RunService:IsStudio() then
		-- Im Studio hat der OrderedDataStore meist keine Daten; Tafel bleibt
		-- stehen statt jede Minute eine Warnung zu werfen.
		render()
	end

	task.spawn(function()
		while true do
			publish()
			fetch()
			task.wait(Config.Data.LeaderboardRefreshSeconds)
		end
	end)

	Net.event(Net.Events.Leaderboard).OnServerEvent:Connect(function(player)
		Net.event(Net.Events.Leaderboard):FireClient(player, cached)
	end)
end

return LeaderboardService
