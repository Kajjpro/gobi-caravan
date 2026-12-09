-- Gobi Caravan: client entry point.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")

local ctx = {
	Config = require(Shared:WaitForChild("Config")),
	Util = require(Shared:WaitForChild("Util")),
	Remotes = require(Shared:WaitForChild("Remotes")),
	Prophecy = require(Shared:WaitForChild("Prophecy")),
	State = ReplicatedStorage:WaitForChild("GameState"),
	UI = require(script:WaitForChild("UI")),
}

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
end)

local gui = Instance.new("ScreenGui")
gui.Name = "GobiHUD"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")
ctx.gui = gui

-- Any open modal (shop, armory, cutscene...) registers a function here; combat and aiming stand down while one is open.
ctx.uiBlockers = {}
ctx.uiBlocking = function()
	for _, fn in pairs(ctx.uiBlockers) do
		if fn() then
			return true
		end
	end
	return false
end

local modules = { "Audio", "HUD", "Panels", "Cinematic", "Smooth", "Guide", "Events", "Scares", "House", "Dread", "Effects", "Tips", "Input", "Prompts", "Voice", "MonsterFX", "Combat", "BaseUI", "WaveHUD", "QuestUI", "SkyCycle", "Grade", "WormFX", "Ambience", "LootFX", "Footprints" }
for _, name in ipairs(modules) do
	local mod = require(script:WaitForChild(name))
	local ok, err = pcall(mod.init, ctx)
	if not ok then
		warn("[Gobi Caravan] failed to load " .. name .. ": " .. tostring(err))
	end
end
