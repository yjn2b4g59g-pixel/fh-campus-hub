--!strict
-- Zahlenformatierung. Tycoon-Zahlen werden schnell unlesbar, deshalb ueberall
-- ueber diese eine Stelle formatieren.

local Format = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

function Format.short(value: number): string
	if value ~= value or value == math.huge then
		return "∞"
	end

	local sign = value < 0 and "-" or ""
	value = math.abs(value)

	if value < 1000 then
		return sign .. tostring(math.floor(value))
	end

	local index = math.min(math.floor(math.log(value, 1000)), #SUFFIXES - 1)
	local scaled = value / 1000 ^ index
	local text = string.format(scaled < 10 and "%.2f" or (scaled < 100 and "%.1f" or "%.0f"), scaled)

	-- Nachkommastellen, die nur Nullen sind, sehen nach Nachkommastellen aus
	-- ohne welche zu sein.
	text = text:gsub("%.?0+$", "")

	return sign .. text .. SUFFIXES[index + 1]
end

function Format.cash(value: number): string
	return "$" .. Format.short(value)
end

function Format.duration(seconds: number): string
	seconds = math.max(0, math.floor(seconds))

	local hours = math.floor(seconds / 3600)
	local minutes = math.floor(seconds % 3600 / 60)
	local secs = seconds % 60

	if hours > 0 then
		return string.format("%dh %02dm", hours, minutes)
	elseif minutes > 0 then
		return string.format("%dm %02ds", minutes, secs)
	end

	return string.format("%ds", secs)
end

function Format.clock(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
end

return Format
