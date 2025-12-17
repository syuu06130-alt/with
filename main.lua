-- you can too use my module loader :)
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer

getgenv().ScriptLoaderInstances = getgenv().ScriptLoaderInstances or {}
if #getgenv().ScriptLoaderInstances > 0 then return end

local syu_hub = {}
syu_hub.__index = syu_hub

local CDN_URL = "https://srv9.xyz/list/"
local CONFIG_URL = "https://srv9.xyz/config/games.json"

type GameConfig = {
    ScriptId: string,
    AllowHookMethod: boolean
}

function syu_hub.new()
    local self = setmetatable({}, syu_hub)
    self.CurrentGameId = game.PlaceId
    self.GameList = self:LoadGameList()
    table.insert(getgenv().ScriptLoaderInstances, self)
    return self
end

function syu_hub:LoadGameList(): {[string]: GameConfig}
    local success, result = pcall(function()
        local raw = game:HttpGet(CONFIG_URL)
        return HttpService:JSONDecode(raw)
    end)
    if success and typeof(result) == "table" then
        return result
    end
    return {}
end

function syu_hub:CheckHookSupport(): boolean
    return hookmetamethod ~= nil
end

function syu_hub:GetGameConfig(): GameConfig?
    for _, cfg in pairs(self.GameList) do
        if type(cfg) == "table" then
            local ids = cfg.PlaceIds
            if typeof(ids) == "table" then
                for _, id in ipairs(ids) do
                    if tonumber(id) == self.CurrentGameId then
                        local clean = {}
                        for k, v in pairs(cfg) do
                            if k ~= "_comment" then
                                clean[k] = v
                            end
                        end
                        return clean
                    end
                end
            end
        end
    end
    return nil
end

function syu_hub:Kick(reason: string): ()
    LocalPlayer:Kick(reason)
end

function syu_hub:ValidateGame(): (boolean, GameConfig?)
    local config = self:GetGameConfig()
    if not config then
        self:Kick("This game is not supported by the script")
        return false, nil
    end
    if config.AllowHookMethod and not self:CheckHookSupport() then
        self:Kick("Your executor does not support the script for this game")
        return false, nil
    end
    return true, config
end

function syu_hub:Execute(): ()
    local valid, config = self:ValidateGame()
    if not valid or not config then return end

    local loaderUrl = CDN_URL .. config.ScriptId
    local success, scriptContent = pcall(function()
        return game:HttpGet(loaderUrl)
    end)

    if not success then
        self:Kick("Failed to load script from CDN")
        return
    end

    local executeSuccess, err = pcall(function()
        loadstring(scriptContent)()
    end)
end

local loader = syu_hub.new()
loader:Execute()
