--!nonstrict
--[[
	Campus Tycoon -- Client

	Der Client haelt keine eigene Wahrheit. Er nimmt das Zustandspaket vom
	Server entgegen und zeichnet es; jede Aktion geht als Remote zurueck.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

local Hud = require(script.Hud)
local Panels = require(script.Panels)
local Toasts = require(script.Toasts)
local OfflinePopup = require(script.OfflinePopup)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local screen = Instance.new("ScreenGui")
screen.Name = "CampusTycoon"
screen.ResetOnSpawn = false
screen.IgnoreGuiInset = true
screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screen.Parent = playerGui

local hud = Hud.create(screen)
local panels = Panels.create(screen)
local toasts = Toasts.create(screen)

local function apply(state)
	if not state then
		return
	end

	hud:update(state)
	panels.update(state)
end

Net.event(Net.Events.StateChanged).OnClientEvent:Connect(apply)

Net.event(Net.Events.Notify).OnClientEvent:Connect(function(message, kind)
	toasts.show(message, kind)
end)

Net.event(Net.Events.OfflineEarnings).OnClientEvent:Connect(function(payload)
	OfflinePopup.show(screen, payload)
end)

Net.event(Net.Events.RushHour).OnClientEvent:Connect(function(rush)
	if rush.Active then
		toasts.show(string.format("RUSH HOUR: x%d Einkommen!", rush.Multiplier), "good")
	end
end)

Net.event(Net.Events.Leaderboard).OnClientEvent:Connect(function(entries)
	panels.setLeaderboard(entries)
end)

-- Erststand holen, statt bis zum naechsten Push zu warten.
task.spawn(function()
	local ok, state = pcall(function()
		return Net.func(Net.Functions.GetState):InvokeServer()
	end)

	if ok then
		apply(state)
	end

	Net.event(Net.Events.Leaderboard):FireServer()
end)

-- Kurzer Hinweis fuer den ersten Besuch.
task.delay(2, function()
	toasts.show("Stell dich auf ein gruenes Pad, um zu bauen.", "info")
end)

print("[CampusTycoon] Client bereit.")
