--!strict
-- Kleine Hilfe fuer Toast-Meldungen an den Client. Eigenes Modul, damit
-- Services sich nicht gegenseitig requiren muessen, nur um "Hey" zu sagen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Net)

export type Kind = "info" | "good" | "warn"

local Notify = {}

function Notify.send(player: Player, message: string, kind: Kind?)
	Net.event(Net.Events.Notify):FireClient(player, message, kind or "info")
end

function Notify.broadcast(message: string, kind: Kind?)
	Net.event(Net.Events.Notify):FireAllClients(message, kind or "info")
end

return Notify
