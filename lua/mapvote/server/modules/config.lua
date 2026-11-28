MapVote.defaultConfigFilename = "mapvote/config.json"

function MapVote.GetConfig()
    return MapVote.config
end

function MapVote.MergeConfig( conf )
    for k, v in pairs( conf ) do
        local hasField = MapVote.configSchema:HasField( k )
        local valid, reason = MapVote.configSchema:ValidateField( k, v )
        if not hasField then
            print( "MapVote MergeConfig config has extra field: " .. k )
        elseif not valid then
            print( "MapVote MergeConfig config is invalid: " .. reason )
            return reason
        else
            MapVote.config[k] = v
        end
    end
end

function MapVote.SetConfig( conf )
    local valid, reason = MapVote.configSchema:Validate( conf )
    if not valid then
        print( "MapVote SetConfig config is invalid: " .. reason )
        return reason
    end
    MapVote.config = conf
    return nil
end

local function migrateConfigTable( cfg )
    local didMigrate = false
    if cfg.MapPrefixes then
        if not cfg.MapPatterns then
            cfg.MapPatterns = {}
            for _, prefix in ipairs( cfg.MapPrefixes ) do
                table.insert( cfg.MapPatterns, prefix .. "*" )
            end
        end
        didMigrate = true
        cfg.MapPrefixes = nil
    end

    return didMigrate
end

function MapVote.LoadConfigFromFile( filename )
    local fileData = file.Read( filename, "DATA" )
    if not fileData then
        print( "MapVote config is invalid: " .. filename .. " does not exist" )
        return
    end
    local cfg = util.JSONToTable( fileData )
    if not cfg then
        print( "MapVote config is invalid: " .. filename .. " is not a valid JSON file" )
        return
    end

    local needsResave = migrateConfigTable( cfg )

    local err = MapVote.MergeConfig( cfg )
    if err then
        return err
    end

    if needsResave then
        MapVote.SaveConfigToFile( filename )
    end
end

MapVote.defaultLuaConfigPath = "mapvote/configs/default.lua"
MapVote.overrideLuaConfigPath = "mapvote/configs/override.lua"

-- load a lua config, returning its inner config table
function MapVote.GetLuaConfig( path )
    local cfg = include( path )
    if type( cfg ) ~= "table" or type( cfg.config ) ~= "table" then
        print( "MapVote config is invalid: " .. path .. " must return a table with a config table" )
        return
    end

    return cfg.config
end

function MapVote.LoadDefaultLuaConfig()
    local defaultConfig = MapVote.GetLuaConfig( MapVote.defaultLuaConfigPath )
    if not defaultConfig then
        error( "MapVote default config is missing or malformed" )
    end

    local defaultConfigErr = MapVote.SetConfig( defaultConfig )
    if defaultConfigErr then
        error( "MapVote default config is invalid: " .. defaultConfigErr )
    end
end

-- override.lua is optional and takes priority over every other config source
function MapVote.LoadOverrideLuaConfig()
    if not file.Exists( MapVote.overrideLuaConfigPath, "LUA" ) then return end

    local overrideConfig = MapVote.GetLuaConfig( MapVote.overrideLuaConfigPath )
    if not overrideConfig then return end

    local err = MapVote.MergeConfig( overrideConfig )
    if err then
        print( "MapVote config is invalid: " .. MapVote.overrideLuaConfigPath .. " - " .. err )
    end
end

function MapVote.SaveConfigToFile( filename )
    file.Write( filename, util.TableToJSON( MapVote.GetConfig(), true ) )
end

---@return boolean @Did an old config get migrated to default config path
function MapVote.MigrateOldConfigs()
    if file.Exists( "mapvote/config.txt", "DATA" ) and not file.Exists( MapVote.defaultConfigFilename, "DATA" ) then -- original config
        file.Rename( "mapvote/config.txt", MapVote.defaultConfigFilename )
        return true
    end
    return false
end

function MapVote.LoadConfig()
    MapVote.LoadDefaultLuaConfig()

    if file.Exists( MapVote.defaultConfigFilename, "DATA" ) then
        local err = MapVote.LoadConfigFromFile( MapVote.defaultConfigFilename )
        if err then
            print( "MapVote config is invalid: " .. err )
        end
    else
        if MapVote.MigrateOldConfigs() then
            return MapVote.LoadConfig()
        end
        -- saved before the override is applied so its values don't get baked into config.json
        MapVote.SaveConfigToFile( MapVote.defaultConfigFilename )
    end

    MapVote.LoadOverrideLuaConfig()

    print( "MapVote config loaded" )
end

if not file.Exists( "mapvote", "DATA" ) then file.CreateDir( "mapvote" ) end

MapVote.LoadConfig()
