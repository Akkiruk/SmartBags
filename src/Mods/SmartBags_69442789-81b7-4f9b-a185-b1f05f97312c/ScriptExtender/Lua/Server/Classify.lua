Classify = {}

local FADE = "af330e86-7335-b20c-ce70-6df8539d4597"
Classify.GOLD = "1c3c9c74-34a1-4685-989e-410dc080be6f"

local TAG = {
    key = "9851fa99-5538-432a-8e77-c90929a88974",
    scroll = "dd86c045-0370-4ec9-b7c5-b0b160706f09",
    elixir = "71031c9c-eb3e-49b3-bf38-20ce078eff15",
    potion = "56c99a77-8f6a-4584-8e41-2a3b9f6b5261",
    coating = "354041e2-72d7-422d-ae75-aa0ac22d5ebd",
    arrow = "fa8afea4-4742-4467-bdef-69851bd15878",
    grenade = "fe0d86c3-a562-430e-a633-d8bf9bb27284",
    alch = "64b824e7-50c5-475a-98c2-52026e372d77",
    ingredient = "18aef887-d7c7-46b9-9443-e3bb4af14ac9",
    dye = "d8ef5332-ed2f-42cb-817d-bd2164673223",
    camp = "14e17bf7-a466-404a-b097-29642492a2b2",
    food = "c86e0114-a5ab-48f6-b497-de321ebff577",
    book = "8a8e253a-c081-45a1-9fa2-91b6901dc568",
    lockpick = "1013e720-9b0f-4783-8686-9b5506840088",
}
Classify.TRANSMOG = "f4a99f6c-34e9-4958-9ce7-3b4d01e61e07"

local RARITY = { Common = "Common", Uncommon = "Uncommon", Rare = "Rare", VeryRare = "VeryRare", Epic = "VeryRare",
    Legendary = "Legendary", Unique = "Legendary", Divine = "Legendary", Sentinel = "Common" }

local cache = {}
local fadeOn, hasRarityList

-- stats attributes depend on the modifier list, reading a missing one throws
local function readStat(stat, fieldName)
    local ok, fieldValue = pcall(function() return stat[fieldName] end)
    if ok then return fieldValue end
end

local function hasTag(itemGuid, tagGuid)
    return Osi.IsTagged(itemGuid, tagGuid) == 1
end

local function statBases(statsId)
    local set, statName = {}, statsId
    for _ = 1, 12 do
        if not statName or statName == "" or set[statName] then break end
        set[statName] = true
        local statEntry = Ext.Stats.Get(statName)
        statName = statEntry and statEntry.Using
    end
    return set
end

local function hasBase(set, ...)
    for _, base in ipairs({ ... }) do
        if base:sub(-1) == "*" then
            local prefix = base:sub(1, -2)
            for statName in pairs(set) do
                if statName:sub(1, #prefix) == prefix then return true end
            end
        elseif set[base] then
            return true
        end
    end
    return false
end

local function flagSet(flags)
    local result = {}
    if type(flags) == "string" then
        for flagName in flags:gmatch("[^;%s]+") do result[flagName] = true end
    elseif flags then
        for _, flagName in pairs(flags) do result[tostring(flagName)] = true end
    end
    return result
end

local function useActions(templateId)
    local ok, actionList = pcall(function()
        local template = Ext.Template.GetTemplate(templateId)
        return template and template.OnUsePeaceActions
    end)
    return ok and actionList or nil
end

local function spellLevel(templateId)
    -- reading a field an action type doesn't have throws, so each one gets its own try
    for _, action in pairs(useActions(templateId) or {}) do
        local spellId = readStat(action, "Spell") or readStat(action, "SpellId") or readStat(action, "SkillID")
        local statEntry = type(spellId) == "string" and spellId ~= "" and Ext.Stats.Get(spellId)
        if statEntry then return tonumber(readStat(statEntry, "Level")) end
    end
end

local function gearType(statEntry)
    if statEntry.ModifierList == "Weapon" then return "weapon" end
    local slot = readStat(statEntry, "Slot") or ""
    if slot == "Melee Offhand Weapon" or flagSet(readStat(statEntry, "Proficiency Group")).Shields then return "shield" end
    if slot == "Amulet" or slot == "Ring" then return "jewelry" end
    if slot == "MusicalInstrument" then return "instrument" end
    if slot:find("^Vanity") or slot == "Underwear" then return "clothes" end
    return "armor"
end

local function itemType(itemGuid, itemEntity, statEntry, bases, templateId)
    -- some junk (the ribcage) has an empty inventory without being a container, that's
    -- still junk. Whether something is inside is checked per item, see Classify.holds
    if Osi.IsContainer(itemGuid) == 1 then return "container" end
    if bases._Gold or templateId == Classify.GOLD then return "gold" end
    local modList = statEntry and statEntry.ModifierList
    -- gear first: Fade's grimoire is a ring that inherits the BOOK tag
    if modList == "Weapon" or modList == "Armor" then
        -- Weightless' salami is a club you can eat
        if modList == "Weapon" and (Osi.ItemGetSupplyValue(itemGuid) or 0) > 0 then return "camp" end
        return gearType(statEntry)
    end
    if hasTag(itemGuid, TAG.key) then return "key" end
    if hasTag(itemGuid, TAG.scroll) or bases._MagicScroll then return "scroll" end
    if hasTag(itemGuid, TAG.elixir) then return "elixir" end
    -- oils are coatings that inherit from _Potion
    if hasTag(itemGuid, TAG.coating) then return "coating" end
    if hasTag(itemGuid, TAG.potion) or bases._Potion then return "potion" end
    if bases._Poison then return "coating" end
    if hasTag(itemGuid, TAG.arrow) or bases._Arrow then return "arrow" end
    if hasTag(itemGuid, TAG.grenade) or bases._Grenade then return "grenade" end
    if hasTag(itemGuid, TAG.alch) or hasTag(itemGuid, TAG.ingredient) or bases.BASE_ALCH_Ingredient or bases.BASE_ALCH_Extract then
        return "ingredient"
    end
    if hasTag(itemGuid, TAG.dye) or bases._Dyes then return "dye" end
    -- plates and cups carry the FOOD tag too, they only count when they're worth camp supplies
    if (Osi.ItemGetSupplyValue(itemGuid) or 0) > 0 or hasTag(itemGuid, TAG.camp) then return "camp" end
    if hasTag(itemGuid, TAG.book) or hasBase(bases, "OBJ_Book*", "BOOK_*") then return "book" end
    if hasTag(itemGuid, TAG.lockpick) or hasBase(bases, "OBJ_Kit_ThievesTools", "OBJ_Kit_TrapDisarm", "OBJ_Camp_Pack*") then
        return "tool"
    end

    local category = statEntry and readStat(statEntry, "ObjectCategory") or ""
    if category:find("^PreciousGem") or bases.OBJ_GemGeneric then return "gem" end

    local actions = useActions(templateId)
    if actions and #actions > 0 then return "usable" end
    return "misc"
end

local function buildInfo(itemGuid, itemEntity, templateId, statsId)
    local statEntry = statsId and Ext.Stats.Get(statsId)
    local bases = statBases(statsId)
    local itemInfo = { tpl = templateId, stats = statsId }
    itemInfo.type = itemType(itemGuid, itemEntity, statEntry, bases, templateId)

    if statEntry and statEntry.ModifierList == "Weapon" then
        itemInfo.wgroup = flagSet(readStat(statEntry, "Proficiency Group"))
        -- BEYOND's guns are crossbows underneath, keep them out of Bows
        if hasBase(bases, "WPN_Pistol*", "WPN_Musket*", "WPN_Blunderbuss*") or tostring(readStat(statEntry, "PassivesMainHand") or ""):find("Firearm") then
            itemInfo.wgroup.HandCrossbows, itemInfo.wgroup.HeavyCrossbows, itemInfo.wgroup.LightCrossbows = nil, nil, nil
            itemInfo.wgroup.Firearms = true
        end
        if itemInfo.wgroup.MartialWeapons then itemInfo.simple = "martial" elseif itemInfo.wgroup.SimpleWeapons then itemInfo.simple = "simple" end
    elseif statEntry and statEntry.ModifierList == "Armor" then
        itemInfo.slot = readStat(statEntry, "Slot")
        itemInfo.armor = readStat(statEntry, "ArmorType")
    end

    if itemInfo.type == "scroll" then
        local category = statEntry and readStat(statEntry, "ObjectCategory") or ""
        itemInfo.level = tonumber(category:match("^MagicScroll_(%d+)")) or ((category == "MagicScroll" or category:sub(1, 12) == "MagicScroll;") and 1) or spellLevel(templateId)
    end

    if statEntry then
        itemInfo.statRarity = readStat(statEntry, "Rarity")
        itemInfo.weight = tonumber(readStat(statEntry, "Weight"))
    end

    if fadeOn == nil then
        fadeOn = Ext.Mod.IsModLoaded(FADE)
        -- gone since Fade 1.0.0.26. A missing list isn't always nil, sometimes only reading it throws
        hasRarityList = fadeOn and pcall(function() return Osi.DB_FED_ItemRarity:Get("", nil) end)
    end
    if fadeOn and statsId then
        itemInfo.fade = readStat(statEntry, "ModId") == FADE or (hasRarityList and #Osi.DB_FED_ItemRarity:Get(statsId, nil) > 0)
    end
    return itemInfo
end

function Classify.get(itemGuid, itemEntity)
    itemEntity = itemEntity or Ext.Entity.Get(itemGuid)
    if not itemEntity then return nil end
    -- root template, so "always/never here" covers every copy and not just one placed in a level
    local templateId = uid(Osi.GetTemplate(itemGuid)) or (itemEntity.ServerItem and itemEntity.ServerItem.Template and itemEntity.ServerItem.Template.Id)
    local statsId = itemEntity.Data and itemEntity.Data.StatsId
    if not templateId then return nil end
    local cacheKey = templateId .. "|" .. tostring(statsId)
    local itemInfo = cache[cacheKey]
    if not itemInfo then
        itemInfo = buildInfo(itemGuid, itemEntity, templateId, statsId)
        cache[cacheKey] = itemInfo
    end
    return itemInfo, itemEntity
end

-- has something inside it right now
function Classify.holds(itemEntity)
    local owner = itemEntity and itemEntity.InventoryOwner
    if not owner then return false end
    for _, inventory in pairs(owner.Inventories) do
        -- a game list, next() doesn't work on those
        for _ in pairs(inventory.InventoryContainer and inventory.InventoryContainer.Items or {}) do return true end
    end
    return false
end

-- Value.Rarity counts like the stats do. SE's ItemDataRarity enum has Unique at 1, so going
-- through it made every Rare item Uncommon and so on up
local BYNUM = { [0] = "Common", "Uncommon", "Rare", "VeryRare", "Legendary" }

function Classify.rarity(itemEntity, itemInfo)
    local rarity = itemEntity.Value and itemEntity.Value.Rarity
    if type(rarity) == "number" then rarity = BYNUM[rarity] or itemInfo.statRarity end
    rarity = rarity and tostring(rarity) or itemInfo.statRarity
    if not rarity or rarity == "" then return "Common" end
    return RARITY[rarity] or "Common"
end

function Classify.value(itemEntity)
    return itemEntity.Value and tonumber(itemEntity.Value.Value) or 0
end

-- the scripts also hand out and check plain stuff by template (healing potions, daggers, food),
-- so a template match only counts for the one-off kinds. The exact placed item always counts
local ONEOFF = { key = true, book = true, misc = true, usable = true }

-- a story item, or one the quest scripts look at
function Classify.quest(itemGuid, itemInfo)
    if Osi.IsStoryItem(itemGuid) == 1 or QUEST_ITEMS[itemGuid] then return true end
    return itemInfo ~= nil and ONEOFF[itemInfo.type] == true and QUEST_ITEMS[itemInfo.tpl] == true
end

function Classify.name(itemGuid)
    local handle = Osi.GetDisplayName(itemGuid)
    return handle and Ext.Loca.GetTranslatedString(handle) or ""
end

local tagIds
function Classify.tagId(tagName)
    if not tagIds then
        tagIds = {}
        for _, tagGuid in pairs(Ext.StaticData.GetAll("Tag")) do
            local tagData = Ext.StaticData.Get(tagGuid, "Tag")
            if tagData and tagData.Name then tagIds[tagData.Name] = tagGuid end
        end
    end
    return tagIds[tagName]
end

function Classify.reset()
    cache = {}
    fadeOn = nil
end
