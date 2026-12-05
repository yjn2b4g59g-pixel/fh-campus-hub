--!strict
--[[
	PlotService
	Legt die Grundstuecke an und verteilt sie. Ein Spieler bekommt beim
	Beitritt automatisch das erste freie Grundstueck; das Claim-Pad ist nur
	der Notnagel, falls beim Beitritt alle belegt waren.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local PlotBuilder = require(script.Parent.PlotBuilder)

export type Plot = PlotBuilder.Plot

local PlotService = {}

local plots: { Plot } = {}
local owners: { [number]: Player? } = {}   -- Plot-Index -> Spieler
local byPlayer: { [Player]: Plot } = {}
local assignedListeners: { (Player, Plot) -> () } = {}
local releasedListeners: { (Player, Plot) -> () } = {}

local function setClaimVisible(plot: Plot, visible: boolean)
	plot.ClaimPad.Transparency = visible and 0 or 1
	plot.ClaimPad.CanCollide = false
	plot.ClaimPad.CanTouch = visible

	local gui = plot.ClaimPad:FindFirstChildOfClass("BillboardGui")
	if gui then
		gui.Enabled = visible
	end
end

function PlotService.getPlot(player: Player): Plot?
	return byPlayer[player]
end

function PlotService.getOwner(plot: Plot): Player?
	return owners[plot.Index]
end

function PlotService.onAssigned(callback: (Player, Plot) -> ())
	table.insert(assignedListeners, callback)

	for player, plot in byPlayer do
		task.spawn(callback, player, plot)
	end
end

function PlotService.onReleased(callback: (Player, Plot) -> ())
	table.insert(releasedListeners, callback)
end

local function release(player: Player)
	local plot = byPlayer[player]
	if not plot then
		return
	end

	byPlayer[player] = nil
	owners[plot.Index] = nil

	for _, callback in releasedListeners do
		task.spawn(callback, player, plot)
	end

	plot.OreFolder:ClearAllChildren()
	plot.SignTitle.Text = "Freier Campus"
	plot.SignIncome.Text = "$0 / Sek."
	plot.SignRebirths.Text = "Rebirths: 0"
	plot.Base.Color = Config.Plot.BaseColor
	setClaimVisible(plot, true)
end

function PlotService.assign(player: Player): Plot?
	if byPlayer[player] then
		return byPlayer[player]
	end

	for _, plot in plots do
		if owners[plot.Index] == nil then
			owners[plot.Index] = player
			byPlayer[player] = plot

			plot.Base.Color = Config.Plot.ClaimedColor
			plot.SignTitle.Text = player.DisplayName
			setClaimVisible(plot, false)

			for _, callback in assignedListeners do
				task.spawn(callback, player, plot)
			end

			-- Direkt beim eigenen Campus einsteigen.
			task.spawn(function()
				local character = player.Character or player.CharacterAdded:Wait()
				local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
				if root then
					root.CFrame = plot.Origin * CFrame.new(0, 6, 34)
				end
			end)

			return plot
		end
	end

	return nil
end

function PlotService.start()
	local folder = Workspace:FindFirstChild("Plots")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Plots"
		folder.Parent = Workspace
	end

	-- Grundstuecke in einer Reihe, mit etwas Luft dazwischen.
	local spacing = Config.Plot.Spacing
	local offset = (Config.Plot.Count - 1) * spacing / 2

	for index = 1, Config.Plot.Count do
		local origin = CFrame.new((index - 1) * spacing - offset, 0, 0)
		local plot = PlotBuilder.build(index, origin, folder)
		setClaimVisible(plot, true)
		table.insert(plots, plot)

		-- Claim-Pad: falls beim Beitritt alles voll war, kann man spaeter
		-- selbst uebernehmen.
		plot.ClaimPad.Touched:Connect(function(hit)
			if owners[plot.Index] ~= nil then
				return
			end

			local character = hit:FindFirstAncestorOfClass("Model")
			local player = character and Players:GetPlayerFromCharacter(character)
			if player and not byPlayer[player] then
				PlotService.assign(player)
			end
		end)
	end

	-- Boden unter allem, damit niemand ins Leere laeuft.
	local width = Config.Plot.Count * spacing + 200
	local ground = Instance.new("Part")
	ground.Name = "Ground"
	ground.Anchored = true
	ground.Size = Vector3.new(width, 4, 420)
	ground.Position = Vector3.new(0, -2.5, 40)
	ground.Color = Color3.fromRGB(38, 46, 42)
	ground.Material = Enum.Material.Grass
	ground.TopSurface = Enum.SurfaceType.Smooth
	ground.Parent = Workspace

	-- Lobby-Spawn ausserhalb der Grundstuecke.
	local spawnPad = Instance.new("SpawnLocation")
	spawnPad.Name = "Lobby"
	spawnPad.Size = Vector3.new(30, 1, 30)
	spawnPad.Position = Vector3.new(0, 2, 110)
	spawnPad.Anchored = true
	spawnPad.Neutral = true
	spawnPad.Color = Color3.fromRGB(0, 92, 68)
	spawnPad.Material = Enum.Material.SmoothPlastic
	spawnPad.TopSurface = Enum.SurfaceType.Smooth
	spawnPad.Parent = Workspace

	Players.PlayerRemoving:Connect(release)
end

return PlotService
