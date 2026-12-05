--!strict
--[[
	Campus Tycoon -- Serverstart

	Reihenfolge ist wichtig: erst Remotes und Daten, dann Welt, dann alles was
	auf Welt und Daten aufbaut. Jeder Service hat genau ein `start()`.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)

local DataService = require(script.DataService)
local EconomyService = require(script.EconomyService)
local Passes = require(script.Passes)
local MonetizationService = require(script.MonetizationService)
local PlotService = require(script.PlotService)
local QuestService = require(script.QuestService)
local TycoonService = require(script.TycoonService)
local RetentionService = require(script.RetentionService)
local StateService = require(script.StateService)
local LeaderboardService = require(script.LeaderboardService)

Workspace.FallenPartsDestroyHeight = -100

Net.init()

DataService.start()
Passes.start()
MonetizationService.start()
EconomyService.start()
PlotService.start()
QuestService.start()
TycoonService.start()
RetentionService.start()
StateService.start()
LeaderboardService.start()

-- Grundstueck erst vergeben, wenn der Spielstand da ist: sonst baut
-- TycoonService den Plot fuer ein Profil auf, das es noch nicht gibt.
DataService.onLoaded(function(player)
	if not PlotService.assign(player) then
		player:Kick("Alle Grundstuecke sind belegt. Bitte einem anderen Server beitreten.")
	end
end)

-- Nach dem Respawn zurueck auf den eigenen Campus statt in die Lobby.
local function followRespawns(player: Player)
	player.CharacterAdded:Connect(function(character)
		local plot = PlotService.getPlot(player)
		if not plot then
			return
		end

		local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
		if root then
			task.wait(0.1)
			root.CFrame = plot.Origin * CFrame.new(0, 6, 34)
		end
	end)
end

for _, player in Players:GetPlayers() do
	followRespawns(player)
end
Players.PlayerAdded:Connect(followRespawns)

print("[CampusTycoon] Server bereit.")
