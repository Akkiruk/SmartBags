-- These names end up in saves. Never rename them.
local serverOnly = { Server = true, Client = false, Persistent = true }

Ext.Vars.RegisterUserVariable("SmartBags_Bag", serverOnly)
Ext.Vars.RegisterUserVariable("SmartBags_Kept", serverOnly)
Ext.Vars.RegisterUserVariable("SmartBags_Boss", serverOnly)
Ext.Vars.RegisterUserVariable("SmartBags_Starter", serverOnly)
Ext.Vars.RegisterUserVariable("SmartBags_Home", serverOnly)  -- on a Bag Rules item: its bag
Ext.Vars.RegisterUserVariable("SmartBags_Ware", serverOnly)  -- we set the wares flag, not the player
Ext.Vars.RegisterUserVariable("SmartBags_Lent", serverOnly)  -- on a character mid-trade: item -> wares bag
Ext.Vars.RegisterUserVariable("SmartBags_LentGold", serverOnly)  -- same, bag -> how much
Ext.Vars.RegisterUserVariable("SmartBags_Marked", serverOnly)  -- the player's wares mark, while we move it
Ext.Vars.RegisterModVariable(ModuleUUID, "SmartBags", serverOnly)

Net = {}
for _, name in ipairs({ "List", "Save", "Preview", "Sort", "New", "Smart", "Kept", "Toast", "Opened", "Settings", "Names", "Share", "Lang" }) do
    Net[name] = Ext.Net.CreateChannel(ModuleUUID, "SmartBags_" .. name)
end
Lang.hello(Net.Lang)

function uid(value)
    if type(value) ~= "string" or #value < 36 then return nil end
    local guid = value:sub(-36)
    if guid ~= "00000000-0000-0000-0000-000000000000" then return guid end
end

SPELLS = { sort = "SmartBags_SortInventory", summon = "SmartBags_SummonBag", rules = "SmartBags_RulesOpen" }
