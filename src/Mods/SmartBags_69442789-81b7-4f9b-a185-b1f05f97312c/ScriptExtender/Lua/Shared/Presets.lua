Presets = {}

-- third one is the plural, for the rule sentences in the window
Presets.types = {
    -- not a kind: no kind limit at all, so the other conditions do the picking
    { "any", N("Anything"), N("Anything") },
    { "potion", N("Potion"), N("Potions") }, { "elixir", N("Elixir"), N("Elixirs") }, { "scroll", N("Scroll"), N("Scrolls") },
    { "arrow", N("Arrow"), N("Arrows") }, { "coating", N("Weapon coating"), N("Weapon coatings") },
    { "grenade", N("Grenade / throwable"), N("Grenades and throwables") },
    { "ingredient", N("Alchemy ingredient"), N("Alchemy ingredients") }, { "camp", N("Camp supplies / food"), N("Camp supplies and food") },
    { "gem", N("Gem"), N("Gems") }, { "gold", N("Gold"), N("Gold") }, { "book", N("Book / note"), N("Books and notes") }, { "key", N("Key"), N("Keys") }, { "dye", N("Dye"), N("Dyes") },
    { "tool", N("Tools / kits"), N("Tools and kits") }, { "weapon", N("Weapon"), N("Weapons") }, { "shield", N("Shield"), N("Shields") },
    { "armor", N("Armor"), N("Armor") }, { "clothes", N("Camp clothes / underwear"), N("Camp clothes and underwear") },
    { "jewelry", N("Ring / amulet"), N("Rings and amulets") }, { "instrument", N("Instrument"), N("Instruments") },
    { "usable", N("Other usable item"), N("Other usable items") }, { "misc", N("Junk / other loot"), N("Junk and other loot") },
}

-- Firearms isn't a real proficiency group, Classify makes it up for BEYOND's guns
Presets.wgroups = {
    { "any", N("Any weapon"), N("Weapons") },
    { "Longswords", N("Longswords") }, { "Shortswords", N("Shortswords") }, { "Greatswords", N("Greatswords") },
    { "Scimitars", N("Scimitars") }, { "Rapiers", N("Rapiers") }, { "Daggers", N("Daggers") }, { "Sickles", N("Sickles") },
    { "Shortbows", N("Shortbows") }, { "Longbows", N("Longbows") }, { "LightCrossbows", N("Light Crossbows") },
    { "HeavyCrossbows", N("Heavy Crossbows") }, { "HandCrossbows", N("Hand Crossbows") }, { "Firearms", N("Firearms") },
    { "Javelins", N("Javelins") }, { "Darts", N("Darts") }, { "Slings", N("Slings") }, { "Clubs", N("Clubs") },
    { "Greatclubs", N("Greatclubs") }, { "Maces", N("Maces") }, { "Morningstars", N("Morningstars") }, { "Flails", N("Flails") },
    { "Warhammers", N("Warhammers") }, { "LightHammers", N("Light Hammers") }, { "Mauls", N("Mauls") },
    { "Handaxes", N("Handaxes") }, { "Battleaxes", N("Battleaxes") }, { "Greataxes", N("Greataxes") },
    { "Warpicks", N("Warpicks") }, { "Spears", N("Spears") }, { "Pikes", N("Pikes") }, { "Halberds", N("Halberds") },
    { "Glaives", N("Glaives") }, { "Tridents", N("Tridents") }, { "Quarterstaffs", N("Quarterstaffs") },
}

Presets.slots = {
    { "Helmet", N("Helmet") }, { "Breast", N("Body armor") }, { "Cloak", N("Cloak") }, { "Gloves", N("Gloves") },
    { "Boots", N("Boots") }, { "Amulet", N("Amulet") }, { "Ring", N("Ring") }, { "Melee Offhand Weapon", N("Shield / offhand") },
    { "MusicalInstrument", N("Instrument") }, { "VanityBody", N("Camp clothes") }, { "VanityBoots", N("Camp shoes") },
    { "Underwear", N("Underwear") },
}

Presets.armors = {
    { "any", N("Any armor"), N("Armor") },
    { "Cloth", N("Cloth") }, { "Padded", N("Padded") }, { "Leather", N("Leather") }, { "StuddedLeather", N("Studded Leather") },
    { "Hide", N("Hide") }, { "ChainShirt", N("Chain Shirt") }, { "ScaleMail", N("Scale Mail") }, { "BreastPlate", N("Breast Plate") },
    { "HalfPlate", N("Half Plate") }, { "RingMail", N("Ring Mail") }, { "ChainMail", N("Chain Mail") }, { "Splint", N("Splint") },
    { "Plate", N("Plate") },
}

Presets.rarities = {
    { "Common", N("Common (white)") }, { "Uncommon", N("Uncommon (green)") }, { "Rare", N("Rare (blue)") },
    { "VeryRare", N("Very rare (purple)") }, { "Legendary", N("Legendary (gold)") },
}

-- say is how the window's rule sentences put it. A range has one for each shape it can take,
-- "any" being the wide open one.
Presets.fields = {
    { id = "type", label = N("Kind of item"), kind = "set", opts = Presets.types,
        tip = N("Gold only goes in a bag with Gold ticked here. Ticking Anything isn't enough.") },
    { id = "wgroup", label = N("Weapon kind"), kind = "set", opts = Presets.wgroups, say = N("that are %s") },
    { id = "simple", label = N("Simple or martial"), kind = "pick", opts = { { "simple", N("Simple") }, { "martial", N("Martial") } },
        phrase = { simple = N("(simple only)"), martial = N("(martial only)") },
        tip = N("Simple weapons are the basic ones anyone can use, like clubs and daggers. Martial ones need training, like longswords.") },
    { id = "slot", label = N("Worn on"), kind = "set", opts = Presets.slots, say = N("worn as %s") },
    { id = "armor", label = N("Armor kind"), kind = "set", opts = Presets.armors, say = N("of type %s") },
    { id = "rarity", label = N("Rarity"), kind = "set", opts = Presets.rarities, say = N("that are %s"),
        tip = N("The color of the item's name.") },
    { id = "level", label = N("Spell level"), kind = "range", lo = 0, hi = 9,
        say = { is = N("of spell level %s"), from = N("of spell level %s to %s"), min = N("of spell level %s or more"),
            max = N("up to spell level %s"), any = N("of any spell level") },
        tip = N("Only scrolls have one. Cantrips are 0.") },
    { id = "value", label = N("Worth (gold each)"), kind = "range", lo = 0, hi = 1000000,
        say = { is = N("worth %s gold"), from = N("worth %s to %s gold"), min = N("worth %s gold or more"),
            max = N("worth up to %s gold"), any = N("of any value") },
        tip = N("Gold value of one item, not the whole stack.") },
    { id = "weight", label = N("Weight (kg each)"), kind = "range", lo = 0, hi = 1000, float = true,
        say = { is = N("weighing %s kg"), from = N("weighing %s to %s kg"), min = N("weighing %s kg or more"),
            max = N("weighing up to %s kg"), any = N("of any weight") } },
    { id = "name", label = N("Name contains"), kind = "text" },
    { id = "quest", label = N("Needed for a quest"), kind = "pick",
        opts = { { "yes", N("Needed for a quest") }, { "no", N("Not needed for a quest") } },
        phrase = { yes = N("that a quest needs"), no = N("that no quest needs") },
        tip = N("Story items with the orange border, and anything a quest script looks at, like letters you can show someone. Story items only ever go into a bag that asks for these.") },
    { id = "wares", label = N("Marked as wares"), kind = "pick",
        opts = { { "yes", N("Marked as wares") }, { "no", N("Not marked as wares") } },
        phrase = { yes = N("you marked as wares"), no = N("you didn't mark as wares") },
        tip = N("The coin you put on items with Mark as Wares in the inventory. A wares bag's own label doesn't count.") },
    { id = "tags", label = N("Has game tag"), kind = "tags", say = N("tagged %s"),
        tip = N("Game tags are hidden labels on items, like POTION or SCROLL. Only needed when nothing else fits.") },
    { id = "notags", label = N("Doesn't have game tag"), kind = "tags", say = N("not tagged %s") },
}

Presets.fieldById = {}
for _, field in ipairs(Presets.fields) do
    Presets.fieldById[field.id] = field
    if field.opts then
        field.ok = {}
        for _, option in ipairs(field.opts) do field.ok[option[1]] = option[2] end
    end
end

-- all of these are vanilla containers with an empty inventory and no auto-add filter
Presets.styles = {
    { id = "pouch", label = N("Pouch"), tpl = "2e40240b-77d3-400b-bd6a-caff66a85833" },
    { id = "oldpouch", label = N("Old pouch"), tpl = "ae7390dd-0663-4ae7-bef0-5c7e09173cb2" },
    { id = "bag", label = N("Bag"), tpl = "3e6aac21-333b-4812-a554-376c2d157ba9" },
    { id = "backpack", label = N("Backpack"), tpl = "47805d79-88f1-4933-86eb-f78f67cbc33f" },
    { id = "backpack2", label = N("Backpack 2"), tpl = "56427fbf-a074-45eb-9e98-81ef6e377a2c" },
}
Presets.styleById, Presets.styleByTpl = {}, {}
for _, style in ipairs(Presets.styles) do
    Presets.styleById[style.id] = style
    Presets.styleByTpl[style.tpl] = style.id
end

-- Our own templates (RootTemplates/_merged.lsf). Saves point at these, never change the ids.
Presets.RULES = "77f98c37-afe8-4c00-83d8-fa8438fb486f"

-- bags with the engine's own pickup filter, which is fixed per template
-- tags is the template's ContainerContentFilterCondition, anything else bounces off the bag
Presets.native = {
    potions = { tpl = "27b9e128-d488-42bf-8fdb-54fa8d515991", grabs = N("potions and elixirs"), tags = { "POTION", "ALCH_SOLUTION_ELIXIR" } },
    scrolls = { tpl = "15ae72f1-75bc-4eea-ae61-dbd393df5a15", grabs = N("scrolls"), tags = { "SCROLL" } },
    ammo = { tpl = "aa7f8a8a-03b6-416d-8a59-0115667137bb", grabs = N("arrows"), tags = { "ARROW" } },
    throwables = { tpl = "908f64e9-b139-4d43-badf-46430f45da38", grabs = N("grenades and explosives"),
        tags = { "GRENADE", "EXPLOSIVES", "ALCH_SOLUTION_GRENADE" } },
    coatings = { tpl = "c55a4c1f-4ba4-4122-b0ea-85349a5dbb3c", grabs = N("weapon coatings"), tags = { "COATING", "ALCH_SOLUTION_COATING" } },
}
Presets.nativeByTpl = {}
for kind, native in pairs(Presets.native) do Presets.nativeByTpl[native.tpl] = kind end

-- keychain, alchemy pouch, camp supply sack: the engine fills these itself
Presets.noSmart = {
    ["ee329627-dbee-405f-b9a6-b260de9ad34c"] = true,
    ["b7543ff4-5010-4c01-9bcd-4da1047aebfc"] = true,
    ["efcb70b7-868b-4214-968a-e23f6ad586bc"] = true,
}

local function setOf(text)
    local result = {}
    for word in text:gmatch("[^,]+") do result[word] = true end
    return result
end

local function weapons(id, name, groups)
    return { id = id, name = name, prio = 60, rules = { { type = setOf("weapon"), wgroup = setOf(groups) } } }
end

local gear = { type = setOf("weapon,shield,armor,jewelry"), rarity = setOf("Common") }
local gems = { type = setOf("gem") }
local loot = { type = setOf("misc"), value = { min = 50 } }

Presets.list = {
    { id = "potions", name = N("Potions & Elixirs"), prio = 50, native = "potions", rules = { { type = setOf("potion,elixir") } } },
    { id = "scrolls", name = N("Scrolls"), prio = 50, native = "scrolls", rules = { { type = setOf("scroll") } } },
    { id = "lowscrolls", name = N("Low Scrolls (up to 3)"), prio = 55, rules = { { type = setOf("scroll"), level = { min = 0, max = 3 } } } },
    { id = "highscrolls", name = N("High Scrolls (4+)"), prio = 55, rules = { { type = setOf("scroll"), level = { min = 4, max = 9 } } } },
    { id = "ammo", name = N("Ammo"), prio = 55, native = "ammo", rules = { { type = setOf("arrow") } } },
    { id = "throwables", name = N("Throwables"), prio = 55, native = "throwables", rules = { { type = setOf("grenade") } } },
    { id = "coatings", name = N("Coatings"), prio = 55, native = "coatings", rules = { { type = setOf("coating") } } },
    { id = "ammomix", name = N("Ammo & Throwables"), prio = 50, rules = { { type = setOf("arrow,coating,grenade") } } },
    { id = "camp", name = N("Camp Supplies"), prio = 50, rules = { { type = setOf("camp") } },
        tip = N("The vanilla camp supply sack grabs these first if you carry one.") },
    { id = "alchemy", name = N("Alchemy"), prio = 50, rules = { { type = setOf("ingredient") } },
        tip = N("The vanilla alchemy pouch grabs these first. Only useful if you don't carry one.") },
    { id = "valuables", name = N("Valuables"), prio = 40, rules = { gems, loot } },
    { id = "gold", name = N("Gold"), prio = 50, rules = { { type = setOf("gold") } },
        tip = N("Puts your gold in this bag. You can still pay with it, traders count what's in your bags too.") },
    { id = "bookskeys", name = N("Books & Keys"), prio = 50, rules = { { type = setOf("book,key") } },
        tip = N("The vanilla keychain still grabs keys first if you carry one.") },
    { id = "dyes", name = N("Dyes"), prio = 50, rules = { { type = setOf("dye") } } },
    { id = "tools", name = N("Tools"), prio = 50, rules = { { type = setOf("tool") } } },
    { id = "commongear", name = N("Common Gear"), prio = 30, rules = { gear } },
    -- Loot is only what no quest asks for, and the things people keep for later (moulds for the
    -- forge, infernal iron for the armour, torches, bombs) stay out by name.
    { id = "junk", name = N("Junk to Sell"), prio = 10, wares = true,
        rules = { { type = setOf("weapon,shield,armor,jewelry"), rarity = setOf("Common"), quest = "no" },
            { type = setOf("gem"), quest = "no" },
            { type = setOf("misc"), value = { min = 50 }, quest = "no" },
            { type = setOf("misc"), rarity = setOf("Common"), quest = "no" },
            { type = setOf("camp,ingredient,misc"), name = "rotten" },
            { wares = "yes" } },
        -- words that are in the stats names too (WPN_Torch, OBJ_InfernalPlate, ..._Mold), so they work in every language
        block = { { name = "Torch" }, { name = "Infernal" }, { name = "Mold" }, { name = "Resonance" },
            { name = "Runepowder" }, { name = "Barrel" } },
        tip = N("Common gear, gems, plates and cups and the like, rotten food, and anything you marked as wares, ready for Sell All Wares at a trader.") },
    weapons("swords", N("Swords"), "Longswords,Shortswords,Greatswords,Scimitars,Rapiers"),
    weapons("axes", N("Axes"), "Handaxes,Battleaxes,Greataxes"),
    weapons("maces", N("Maces & Hammers"), "Clubs,Greatclubs,Maces,Morningstars,Flails,LightHammers,Warhammers,Mauls"),
    weapons("bows", N("Bows & Crossbows"), "Shortbows,Longbows,LightCrossbows,HeavyCrossbows,HandCrossbows"),
    weapons("daggers", N("Daggers & Sickles"), "Daggers,Sickles"),
    weapons("polearms", N("Polearms & Staves"), "Spears,Pikes,Halberds,Glaives,Tridents,Quarterstaffs"),
    weapons("thrown", N("Javelins, Darts & Slings"), "Javelins,Darts,Slings"),
    weapons("picks", N("War Picks"), "Warpicks"),
    weapons("firearms", N("Firearms"), "Firearms"),
    { id = "shields", name = N("Shields"), prio = 60, rules = { { type = setOf("shield") } } },
    { id = "heavyarmor", name = N("Heavy Armor"), prio = 60, rules = { { type = setOf("armor"), armor = setOf("RingMail,ChainMail,Splint,Plate") } } },
    { id = "jewelry", name = N("Rings & Amulets"), prio = 50, rules = { { type = setOf("jewelry") } } },
    { id = "clothes", name = N("Camp Clothes"), prio = 50, rules = { { type = setOf("clothes") } } },
    { id = "questnotes", name = N("Important Notes"), prio = 80, rules = { { type = setOf("book"), quest = "yes" } },
        tip = N("Letters, journals and notes a quest looks at, story ones included. Set to win, so a junk bag never gets them.") },
    { id = "empty", name = N("Empty"), prio = 0, rules = {} },
}
Presets.byId = {}
for _, preset in ipairs(Presets.list) do Presets.byId[preset.id] = preset end

-- Junk to Sell up to 1.0.7. A bag that still has exactly this gets the new one.
local OLD_JUNK = { gear, gems, loot }

local function canonical(rules)
    local lines = {}
    for _, rule in ipairs(rules or {}) do
        local keys = {}
        for key in pairs(rule) do keys[#keys + 1] = key end
        table.sort(keys)
        local parts = {}
        for _, key in ipairs(keys) do
            local ruleValue = rule[key]
            if type(ruleValue) == "table" and (ruleValue.min or ruleValue.max) then
                ruleValue = tostring(ruleValue.min) .. ".." .. tostring(ruleValue.max)
            elseif type(ruleValue) == "table" then
                local words = {}
                for word in pairs(ruleValue) do words[#words + 1] = word end
                table.sort(words)
                ruleValue = table.concat(words, ",")
            end
            parts[#parts + 1] = key .. "=" .. tostring(ruleValue)
        end
        lines[#lines + 1] = table.concat(parts, ";")
    end
    return table.concat(lines, "|")
end

-- the 1.0.8 block list, by English names only
local OLD_BLOCK = { { name = "Torch" }, { name = "Infernal Iron" }, { name = "Mould" }, { name = "Resonance Stone" },
    { name = "Runepowder" }, { name = "Barrel" } }

function Presets.oldBlock(bagData)
    return canonical(bagData.block) == canonical(OLD_BLOCK)
end

function Presets.oldJunk(bagData)
    return canonical(bagData.rules) == canonical(OLD_JUNK) and not next(bagData.block or {}) and not next(bagData.skip or {}) and not next(bagData.take or {})
end

-- plain vanilla bags on purpose: a built-in one is our template, and it would vanish with
-- everything in it if the pak ever went missing from a load
Presets.starter = {
    { preset = "potions", style = "pouch" },
    { preset = "scrolls", style = "oldpouch" },
    { preset = "ammomix", style = "bag" },
    { preset = "valuables", style = "backpack" },
}

Presets.MAX_RULES = 12
Presets.MAX_FIELDS = 20
Presets.MAX_SKIP = 64
Presets.CAP = 12
Presets.MAX_CAP = 40

local GUID = "^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"
Presets.GUID = GUID

local function cleanText(rawValue)
    if type(rawValue) ~= "string" then return nil end
    rawValue = rawValue:gsub("[%c]", ""):sub(1, 64)
    return rawValue ~= "" and rawValue or nil
end

local function cleanNumber(rawValue, lowest, highest, float)
    rawValue = tonumber(rawValue)
    if not rawValue or rawValue ~= rawValue then return nil end
    -- 2 and 2.0 print differently, and sameBag compares what's printed
    rawValue = float and rawValue + 0.0 or math.floor(rawValue)
    return math.max(lowest, math.min(highest, rawValue))
end

local function cleanField(field, rawValue)
    if field.kind == "set" or field.kind == "tags" then
        if type(rawValue) ~= "table" then return nil end
        local result, count = {}, 0
        for rawKey, on in pairs(rawValue) do
            -- json arrays come back as lists, sets as maps
            local key = type(rawKey) == "number" and on or rawKey
            if (on == true or type(rawKey) == "number") and type(key) == "string" and count < 40 then
                if field.ok and field.ok[key] or (field.kind == "tags" and key:match("^[%w_]+$") and #key <= 64) then
                    result[key] = true
                    count = count + 1
                end
            end
        end
        return count > 0 and result or nil
    elseif field.kind == "pick" then
        return field.ok[rawValue] and rawValue or nil
    elseif field.kind == "range" then
        if type(rawValue) ~= "table" then return nil end
        local lowest, highest = cleanNumber(rawValue.min, field.lo, field.hi, field.float), cleanNumber(rawValue.max, field.lo, field.hi, field.float)
        if lowest and highest and lowest > highest then lowest, highest = highest, lowest end
        if not lowest and not highest then return nil end
        return { min = lowest, max = highest }
    elseif field.kind == "text" then
        return cleanText(rawValue)
    end
end

-- Anything coming from a client goes through here before it touches a bag.
function Presets.clean(rawData)
    if type(rawData) ~= "table" then return nil end
    local result = {
        v = 1,
        name = cleanText(rawData.name) or "Smart bag",
        on = rawData.on ~= false,
        prio = cleanNumber(rawData.prio, 0, 100) or 50,
        special = rawData.special == true,
        wares = rawData.wares == true,
        n = tonumber(rawData.n),
        rules = {},
        block = {},
        skip = {},
        take = {},
    }
    -- true once the player typed the name, false while it's one we gave it. Older bags have neither
    if type(rawData.named) == "boolean" then result.named = rawData.named end
    -- block is the same kind of rule list, for what the bag never takes
    for _, key in ipairs({ "rules", "block" }) do
        for _, rawRule in ipairs(type(rawData[key]) == "table" and rawData[key] or {}) do
            if #result[key] >= Presets.MAX_RULES then break end
            local rule, kept = {}, 0
            if type(rawRule) == "table" then
                for fieldId, value in pairs(rawRule) do
                    local field = Presets.fieldById[fieldId]
                    if field and kept < Presets.MAX_FIELDS then
                        local cleaned = cleanField(field, value)
                        if cleaned ~= nil then
                            rule[fieldId] = cleaned
                            kept = kept + 1
                        end
                    end
                end
            end
            -- an empty rule would match everything, so it's dropped
            if kept > 0 then result[key][#result[key] + 1] = rule end
        end
    end
    for _, key in ipairs({ "skip", "take" }) do
        local kept = 0
        for templateId, name in pairs(type(rawData[key]) == "table" and rawData[key] or {}) do
            if type(templateId) == "string" and templateId:match(GUID) and kept < Presets.MAX_SKIP then
                result[key][templateId] = cleanText(name) or templateId
                kept = kept + 1
            end
        end
    end
    return result
end

-- same name and same rules, whatever it looks like. Both need to be cleaned first
function Presets.sameBag(bagData, other)
    for _, key in ipairs({ "name", "prio", "wares", "special" }) do
        if bagData[key] ~= other[key] then return false end
    end
    return canonical(bagData.rules) == canonical(other.rules) and canonical(bagData.block) == canonical(other.block)
        and canonical({ bagData.take, bagData.skip }) == canonical({ other.take, other.skip })
end

function Presets.copy(source)
    if type(source) ~= "table" then return source end
    local result = {}
    for key, child in pairs(source) do result[key] = Presets.copy(child) end
    return result
end

local function pickedNames(field, fieldValue, plural)
    local nameList = {}
    if field.opts then
        for _, option in ipairs(field.opts) do
            if fieldValue[option[1]] then
                local english = plural and option[3] or option[2]
                local translated = L(english)
                -- "Potions or elixirs", a translation keeps the case it was given
                if plural and #nameList > 0 and translated == english then translated = english:lower() end
                nameList[#nameList + 1] = translated
            end
        end
    else
        for name in pairs(fieldValue) do nameList[#nameList + 1] = name end
        table.sort(nameList)
    end
    return nameList
end

local function joinNames(nameList)
    if #nameList > 5 then
        return L("%s or %d more", table.concat(nameList, ", ", 1, 3), #nameList - 3)
    elseif #nameList > 1 then
        return L("%s or %s", table.concat(nameList, ", ", 1, #nameList - 1), nameList[#nameList])
    end
    return nameList[1] or ""
end

local function rangeText(field, fieldValue)
    local low, high = fieldValue.min, fieldValue.max
    if low and low <= field.lo then low = nil end
    if high and high >= field.hi then high = nil end
    local lowText, highText = low and ("%g"):format(low), high and ("%g"):format(high)
    if low and high then
        if low == high then return L(field.say.is, lowText) end
        return L(field.say.from, lowText, highText)
    end
    if low then return L(field.say.min, lowText) end
    if high then return L(field.say.max, highText) end
    return L(field.say.any)
end

-- button text for a set or tag picker
function Presets.fieldText(field, fieldValue)
    local nameList = pickedNames(field, fieldValue)
    return #nameList > 0 and joinNames(nameList) or L("Pick...")
end

-- one rule as a sentence, "Weapons that are Longswords or Rapiers"
function Presets.ruleText(rule)
    local types = rule.type and not rule.type.any and pickedNames(Presets.fieldById.type, rule.type, true) or {}
    local bits, bare = {}, {}
    for _, field in ipairs(Presets.fields) do
        local fieldValue = rule[field.id]
        if fieldValue ~= nil and field.id ~= "type" then
            local text
            if field.kind == "set" and fieldValue.any then
                -- Any weapon reads like a kind of item: "Weapons that are Rare"
                local english = field.opts[1][3]
                local translated = L(english)
                types[#types + 1] = (#types > 0 and translated == english) and translated:lower() or translated
            elseif field.kind == "set" or field.kind == "tags" then
                local nameList = pickedNames(field, fieldValue)
                if #nameList > 0 then
                    text = L(field.say, joinNames(nameList))
                    if field.say == "that are %s" then bare[#bits + 1] = joinNames(nameList) end
                end
            elseif field.kind == "pick" then
                local phrase = field.phrase and field.phrase[fieldValue]
                text = phrase and L(phrase) or L("(%s only)", (field.ok[fieldValue] or fieldValue):lower())
            elseif field.kind == "range" then
                text = rangeText(field, fieldValue)
            elseif fieldValue ~= "" then
                text = L('with "%s" in the name', fieldValue)
            end
            bits[#bits + 1] = text
        end
    end
    local what = joinNames(types)
    if what == "" then
        if #bits == 0 then
            return rule.type and rule.type.any and L("Anything at all") or L("(nothing picked yet, so this rule does nothing)")
        end
        what = L("Anything")
        -- "Anything Common (white)", not "Anything that are Common (white)"
        bits[1] = bare[1] or bits[1]
    end
    return what .. (#bits > 0 and (" " .. table.concat(bits, ", ")) or "")
end
