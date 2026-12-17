Classify = {}

local FADE = "af330e86-7335-b20c-ce70-6df8539d4597"
local GOLD = "1c3c9c74-34a1-4685-989e-410dc080be6f"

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
local fadeOn

-- stats attributes depend on the modifier list, reading a missing one throws
local function get(stat, key)
    local ok, v = pcall(function() return stat[key] end)
    if ok then return v end
end

local function tagged(item, tag)
    return Osi.IsTagged(item, tag) == 1
end

local function bases(statsId)
    local set, name = {}, statsId
    for _ = 1, 12 do
        if not name or name == "" or set[name] then break end
        set[name] = true
        local s = Ext.Stats.Get(name)
        name = s and s.Using
    end
    return set
end

local function hasBase(set, ...)
    for _, b in ipairs({ ... }) do
        if b:sub(-1) == "*" then
            local pre = b:sub(1, -2)
            for name in pairs(set) do
                if name:sub(1, #pre) == pre then return true end
            end
        elseif set[b] then
            return true
        end
    end
    return false
end

local function flags(v)
    local out = {}
    if type(v) == "string" then
        for w in v:gmatch("[^;%s]+") do out[w] = true end
    elseif v then
        for _, w in pairs(v) do out[tostring(w)] = true end
    end
    return out
end

local function useActions(tpl)
    local ok, list = pcall(function()
        local t = Ext.Template.GetTemplate(tpl)
        return t and t.OnUsePeaceActions
    end)
    return ok and list or nil
end

local function spellLevel(tpl)
    -- reading a field an action type doesn't have throws, so each one gets its own try
    for _, a in pairs(useActions(tpl) or {}) do
        local id = get(a, "Spell") or get(a, "SpellId") or get(a, "SkillID")
        local s = type(id) == "string" and id ~= "" and Ext.Stats.Get(id)
        if s then return tonumber(get(s, "Level")) end
    end
end

local function gearType(stat)
    if stat.ModifierList == "Weapon" then return "weapon" end
    local slot = get(stat, "Slot") or ""
    if slot == "Melee Offhand Weapon" or flags(get(stat, "Proficiency Group")).Shields then return "shield" end
    if slot == "Amulet" or slot == "Ring" then return "jewelry" end
    if slot == "MusicalInstrument" then return "instrument" end
    if slot:find("^Vanity") or slot == "Underwear" then return "clothes" end
    return "armor"
end

local function itemType(item, e, stat, b, tpl)
    -- some junk (the ribcage) has an empty inventory without being a container, that's
    -- still junk. Whether something is inside is checked per item, see Classify.holds
    if Osi.IsContainer(item) == 1 then return "container" end
    local list = stat and stat.ModifierList
    -- gear first: Fade's grimoire is a ring that inherits the BOOK tag
    if list == "Weapon" or list == "Armor" then
        -- Weightless' salami is a club you can eat
        if list == "Weapon" and (Osi.ItemGetSupplyValue(item) or 0) > 0 then return "camp" end
        return gearType(stat)
    end
    if tagged(item, TAG.key) then return "key" end
    if tagged(item, TAG.scroll) or b._MagicScroll then return "scroll" end
    if tagged(item, TAG.elixir) then return "elixir" end
    -- oils are coatings that inherit from _Potion
    if tagged(item, TAG.coating) then return "coating" end
    if tagged(item, TAG.potion) or b._Potion then return "potion" end
    if b._Poison then return "coating" end
    if tagged(item, TAG.arrow) or b._Arrow then return "arrow" end
    if tagged(item, TAG.grenade) or b._Grenade then return "grenade" end
    if tagged(item, TAG.alch) or tagged(item, TAG.ingredient) or b.BASE_ALCH_Ingredient or b.BASE_ALCH_Extract then
        return "ingredient"
    end
    if tagged(item, TAG.dye) or b._Dyes then return "dye" end
    -- plates and cups carry the FOOD tag too, they only count when they're worth camp supplies
    if (Osi.ItemGetSupplyValue(item) or 0) > 0 or tagged(item, TAG.camp) then return "camp" end
    if tagged(item, TAG.book) or hasBase(b, "OBJ_Book*", "BOOK_*") then return "book" end
    if tagged(item, TAG.lockpick) or hasBase(b, "OBJ_Kit_ThievesTools", "OBJ_Kit_TrapDisarm", "OBJ_Camp_Pack*") then
        return "tool"
    end

    local cat = stat and get(stat, "ObjectCategory") or ""
    if cat:find("^PreciousGem") or b.OBJ_GemGeneric then return "gem" end

    local acts = useActions(tpl)
    if acts and #acts > 0 then return "usable" end
    return "misc"
end

local function build(item, e, tpl, statsId)
    local stat = statsId and Ext.Stats.Get(statsId)
    local b = bases(statsId)
    local f = { tpl = tpl, stats = statsId }
    f.gold = b._Gold == true or tpl == GOLD
    f.type = itemType(item, e, stat, b, tpl)

    if stat and stat.ModifierList == "Weapon" then
        f.wgroup = flags(get(stat, "Proficiency Group"))
        -- BEYOND's guns are crossbows underneath, keep them out of Bows
        if hasBase(b, "WPN_Pistol*", "WPN_Musket*", "WPN_Blunderbuss*") or tostring(get(stat, "PassivesMainHand") or ""):find("Firearm") then
            f.wgroup.HandCrossbows, f.wgroup.HeavyCrossbows, f.wgroup.LightCrossbows = nil, nil, nil
            f.wgroup.Firearms = true
        end
        if f.wgroup.MartialWeapons then f.simple = "martial" elseif f.wgroup.SimpleWeapons then f.simple = "simple" end
    elseif stat and stat.ModifierList == "Armor" then
        f.slot = get(stat, "Slot")
        f.armor = get(stat, "ArmorType")
    end

    if f.type == "scroll" then
        local cat = stat and get(stat, "ObjectCategory") or ""
        f.level = tonumber(cat:match("^MagicScroll_(%d+)")) or ((cat == "MagicScroll" or cat:sub(1, 12) == "MagicScroll;") and 1) or spellLevel(tpl)
    end

    if stat then
        f.statRarity = get(stat, "Rarity")
        f.weight = tonumber(get(stat, "Weight"))
    end

    if fadeOn == nil then fadeOn = Ext.Mod.IsModLoaded(FADE) end
    if fadeOn and statsId then
        f.fade = (get(stat, "ModId") == FADE) or #(Osi.DB_FED_ItemRarity:Get(statsId, nil) or {}) > 0
    end
    return f
end

function Classify.get(item, e)
    e = e or Ext.Entity.Get(item)
    if not e then return nil end
    -- root template, so "always/never here" covers every copy and not just one placed in a level
    local tpl = uid(Osi.GetTemplate(item)) or (e.ServerItem and e.ServerItem.Template and e.ServerItem.Template.Id)
    local statsId = e.Data and e.Data.StatsId
    if not tpl then return nil end
    local key = tpl .. "|" .. tostring(statsId)
    local f = cache[key]
    if not f then
        f = build(item, e, tpl, statsId)
        cache[key] = f
    end
    return f, e
end

-- has something inside it right now
function Classify.holds(e)
    local owner = e and e.InventoryOwner
    if not owner then return false end
    for _, inv in pairs(owner.Inventories) do
        -- a game list, next() doesn't work on those
        for _ in pairs(inv.InventoryContainer and inv.InventoryContainer.Items or {}) do return true end
    end
    return false
end

-- Value.Rarity counts like the stats do. SE's ItemDataRarity enum has Unique at 1, so going
-- through it made every Rare item Uncommon and so on up
local BYNUM = { [0] = "Common", "Uncommon", "Rare", "VeryRare", "Legendary" }

function Classify.rarity(e, f)
    local r = e.Value and e.Value.Rarity
    if type(r) == "number" then r = BYNUM[r] or f.statRarity end
    r = r and tostring(r) or f.statRarity
    if not r or r == "" then return "Common" end
    return RARITY[r] or "Common"
end

function Classify.value(e)
    return e.Value and tonumber(e.Value.Value) or 0
end

-- the scripts also hand out and check plain stuff by template (healing potions, daggers, food),
-- so a template match only counts for the one-off kinds. The exact placed item always counts
local ONEOFF = { key = true, book = true, misc = true, usable = true }

-- a story item, or one the quest scripts look at
function Classify.quest(item, f)
    if Osi.IsStoryItem(item) == 1 or QUEST_ITEMS[item] then return true end
    return f ~= nil and ONEOFF[f.type] == true and QUEST_ITEMS[f.tpl] == true
end

function Classify.name(item)
    local h = Osi.GetDisplayName(item)
    return h and Ext.Loca.GetTranslatedString(h) or ""
end

local tagIds
function Classify.tagId(name)
    if not tagIds then
        tagIds = {}
        for _, g in pairs(Ext.StaticData.GetAll("Tag")) do
            local t = Ext.StaticData.Get(g, "Tag")
            if t and t.Name then tagIds[t.Name] = g end
        end
    end
    return tagIds[name]
end

function Classify.reset()
    cache = {}
    fadeOn = nil
end
