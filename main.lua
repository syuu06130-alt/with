-- Add rate limiting protection
local RATE_LIMIT_DELAY = 2 -- seconds between requests

-- Add caching to reduce HTTP calls
local CACHE_DURATION = 300 -- 5 minutes

-- Improved ScriptLoader with better error handling and caching
function ScriptLoader.new()
    local self = setmetatable({}, ScriptLoader)
    self.CurrentGameId = tostring(game.PlaceId) -- Convert to string for consistent comparison
    self.LastRequestTime = 0
    self.Cache = {
        GameList = nil,
        LastCacheTime = 0
    }
    table.insert(getgenv().ScriptLoaderInstances, self)
    return self
end

function ScriptLoader:RateLimitCheck()
    local currentTime = tick()
    if currentTime - self.LastRequestTime < RATE_LIMIT_DELAY then
        warn("[ScriptLoader] Rate limit hit, please wait")
        return false
    end
    self.LastRequestTime = currentTime
    return true
end

function ScriptLoader:LoadGameList(): {[string]: GameConfig}
    -- Check cache first
    if self.Cache.GameList and tick() - self.Cache.LastCacheTime < CACHE_DURATION then
        return self.Cache.GameList
    end
    
    if not self:RateLimitCheck() then
        return self.Cache.GameList or {}
    end
    
    local success, result = pcall(function()
        local raw = game:HttpGet(CONFIG_URL, true) -- Add caching parameter
        return HttpService:JSONDecode(raw)
    end)
    
    if success and typeof(result) == "table" then
        -- Clean up the table
        local cleaned = {}
        for gameName, cfg in pairs(result) do
            if type(cfg) == "table" and cfg.PlaceIds then
                cleaned[gameName] = {
                    ScriptId = cfg.ScriptId,
                    AllowHookMethod = cfg.AllowHookMethod or false,
                    PlaceIds = cfg.PlaceIds
                }
            end
        end
        
        self.Cache.GameList = cleaned
        self.Cache.LastCacheTime = tick()
        return cleaned
    else
        warn("[ScriptLoader] Failed to load game list: " .. tostring(result))
    end
    
    return {}
end

function ScriptLoader:GetGameConfig(): GameConfig?
    local gameIdStr = tostring(self.CurrentGameId)
    
    for _, cfg in pairs(self.GameList) do
        if type(cfg) == "table" and cfg.PlaceIds then
            for _, id in ipairs(cfg.PlaceIds) do
                if tostring(id) == gameIdStr then
                    return {
                        ScriptId = cfg.ScriptId,
                        AllowHookMethod = cfg.AllowHookMethod or false
                    }
                end
            end
        end
    end
    return nil
end

function ScriptLoader:ValidateGame(): (boolean, GameConfig?)
    local config = self:GetGameConfig()
    
    if not config then
        warn("[ScriptLoader] Game " .. self.CurrentGameId .. " not supported")
        self:Kick("This game is not supported by the script")
        return false, nil
    end
    
    if config.AllowHookMethod and not self:CheckHookSupport() then
        warn("[ScriptLoader] Executor doesn't support hook methods")
        self:Kick("Your executor does not support the required features for this game")
        return false, nil
    end
    
    return true, config
end

-- Add a debug mode option
function ScriptLoader:SetDebugMode(enabled: boolean)
    self.DebugMode = enabled
end

function ScriptLoader:Log(message: string)
    if self.DebugMode then
        print("[ScriptLoader] " .. message)
    end
end

function ScriptLoader:Execute(): ()
    self:Log("Starting script loader...")
    
    local valid, config = self:ValidateGame()
    if not valid or not config then 
        return 
    end
    
    self:Log("Loading script for game: " .. self.CurrentGameId)
    
    if not self:RateLimitCheck() then
        task.wait(RATE_LIMIT_DELAY)
    end
    
    local loaderUrl = CDN_URL .. config.ScriptId
    local success, scriptContent = pcall(function()
        return game:HttpGet(loaderUrl, true)
    end)

    if not success then
        warn("[ScriptLoader] Failed to load script from CDN: " .. tostring(scriptContent))
        self:Kick("Failed to load script. Please try again later.")
        return
    end
    
    if not scriptContent or scriptContent == "" then
        self:Kick("Received empty script from server")
        return
    end
    
    self:Log("Executing script...")
    
    local executeSuccess, err = pcall(function()
        local fn, loadErr = loadstring(scriptContent)
        if not fn then
            error("Failed to compile script: " .. tostring(loadErr))
        end
        return fn()
    end)
    
    if not executeSuccess then
        warn("[ScriptLoader] Script execution failed: " .. tostring(err))
        self:Kick("Script execution failed. This may be a temporary issue.")
    else
        self:Log("Script executed successfully")
    end
end

-- Add cleanup method
function ScriptLoader:Destroy()
    for i, instance in ipairs(getgenv().ScriptLoaderInstances) do
        if instance == self then
            table.remove(getgenv().ScriptLoaderInstances, i)
            break
        end
    end
    setmetatable(self, nil)
end

-- Usage remains the same
local loader = ScriptLoader.new()
loader:SetDebugMode(true) -- Optional debug mode
loader:Execute()
