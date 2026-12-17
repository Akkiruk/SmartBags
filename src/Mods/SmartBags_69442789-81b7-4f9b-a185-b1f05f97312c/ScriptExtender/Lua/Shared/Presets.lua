Presets = {}

-- third one is the plural, for the rule sentences in the window
Presets.types = {
    -- not a kind: no kind limit at all, so the other conditions do the picking
    { "any", N("Anything"), N("Anything") },
    { "potion", N("Potion"), N("Potions") }, { "elixir", N("Elixir"), N("Elixirs") }, { "scroll", N("Scroll"), N("Scrolls") },
    { "arrow", N("Arrow"), N("Arrows") }, { "coating", N("Weapon coating"), N("Weapon coatings") },
    { "grenade", N("Grenade / throwable"), N("Grenades and throwables") },
    { "ingredient", N("Alchemy ingredient"), N("Alchemy ingredients") }, { "camp", N("Camp supplies / food"), N("Camp supplies and food") },
    { "gem", N("Gem"), N("Gems") }, { "book", N("Book / note"), N("Books and notes") }, { "key", N("Key"), N("Keys") }, { "dye", N("Dye"), N("Dyes") },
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
    { id = "type", label = N("Kind of item"), kind = "set", opts = Presets.types },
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
for _, f in ipairs(Presets.fields) do
    Presets.fieldById[f.id] = f
    if f.opts then
        f.ok = {}
        for _, o in ipairs(f.opts) do f.ok[o[1]] = o[2] end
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
Presets.styleById = {}
for _, s in ipairs(Presets.styles) do Presets.styleById[s.id] = s end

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
for kind, n in pairs(Presets.native) do Presets.nativeByTpl[n.tpl] = kind end

-- keychain, alchemy pouch, camp supply sack: the engine fills these itself
Presets.noSmart = {
    ["ee329627-dbee-405f-b9a6-b260de9ad34c"] = true,
    ["b7543ff4-5010-4c01-9bcd-4da1047aebfc"] = true,
    ["efcb70b7-868b-4214-968a-e23f6ad586bc"] = true,
}

local function set(str)
    local s = {}
    for w in str:gmatch("[^,]+") do s[w] = true end
    return s
end

local function weapons(id, name, groups)
    return { id = id, name = name, prio = 60, rules = { { type = set("weapon"), wgroup = set(groups) } } }
end

local gear = { type = set("weapon,shield,armor,jewelry"), rarity = set("Common") }
local gems = { type = set("gem") }
local loot = { type = set("misc"), value = { min = 50 } }

Presets.list = {
    { id = "potions", name = N("Potions & Elixirs"), prio = 50, native = "potions", rules = { { type = set("potion,elixir") } } },
    { id = "scrolls", name = N("Scrolls"), prio = 50, native = "scrolls", rules = { { type = set("scroll") } } },
    { id = "lowscrolls", name = N("Low Scrolls (up to 3)"), prio = 55, rules = { { type = set("scroll"), level = { min = 0, max = 3 } } } },
    { id = "highscrolls", name = N("High Scrolls (4+)"), prio = 55, rules = { { type = set("scroll"), level = { min = 4, max = 9 } } } },
    { id = "ammo", name = N("Ammo"), prio = 55, native = "ammo", rules = { { type = set("arrow") } } },
    { id = "throwables", name = N("Throwables"), prio = 55, native = "throwables", rules = { { type = set("grenade") } } },
    { id = "coatings", name = N("Coatings"), prio = 55, native = "coatings", rules = { { type = set("coating") } } },
    { id = "ammomix", name = N("Ammo & Throwables"), prio = 50, rules = { { type = set("arrow,coating,grenade") } } },
    { id = "camp", name = N("Camp Supplies"), prio = 50, rules = { { type = set("camp") } },
        tip = N("The vanilla camp supply sack grabs these first if you carry one.") },
    { id = "alchemy", name = N("Alchemy"), prio = 50, rules = { { type = set("ingredient") } },
        tip = N("The vanilla alchemy pouch grabs these first. Only useful if you don't carry one.") },
    { id = "valuables", name = N("Valuables"), prio = 40, rules = { gems, loot } },
    { id = "bookskeys", name = N("Books & Keys"), prio = 50, rules = { { type = set("book,key") } },
        tip = N("The vanilla keychain still grabs keys first if you carry one.") },
    { id = "dyes", name = N("Dyes"), prio = 50, rules = { { type = set("dye") } } },
    { id = "tools", name = N("Tools"), prio = 50, rules = { { type = set("tool") } } },
    { id = "commongear", name = N("Common Gear"), prio = 30, rules = { gear } },
    -- Loot is only what no quest asks for, and the things people keep for later (moulds for the
    -- forge, infernal iron for the armour, torches, bombs) stay out by name.
    { id = "junk", name = N("Junk to Sell"), prio = 10, wares = true,
        rules = { { type = set("weapon,shield,armor,jewelry"), rarity = set("Common"), quest = "no" },
            { type = set("gem"), quest = "no" },
            { type = set("misc"), value = { min = 50 }, quest = "no" },
            { type = set("misc"), rarity = set("Common"), quest = "no" },
            { type = set("camp,ingredient,misc"), name = "rotten" },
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
    { id = "shields", name = N("Shields"), prio = 60, rules = { { type = set("shield") } } },
    { id = "heavyarmor", name = N("Heavy Armor"), prio = 60, rules = { { type = set("armor"), armor = set("RingMail,ChainMail,Splint,Plate") } } },
    { id = "jewelry", name = N("Rings & Amulets"), prio = 50, rules = { { type = set("jewelry") } } },
    { id = "clothes", name = N("Camp Clothes"), prio = 50, rules = { { type = set("clothes") } } },
    { id = "questnotes", name = N("Important Notes"), prio = 80, rules = { { type = set("book"), quest = "yes" } },
        tip = N("Letters, journals and notes a quest looks at, story ones included. Set to win, so a junk bag never gets them.") },
    { id = "empty", name = N("Empty"), prio = 0, rules = {} },
}
Presets.byId = {}
for _, p in ipairs(Presets.list) do Presets.byId[p.id] = p end

-- Junk to Sell up to 1.0.7. A bag that still has exactly this gets the new one.
local OLD_JUNK = { gear, gems, loot }

local function canon(rules)
    local out = {}
    for _, r in ipairs(rules or {}) do
        local keys = {}
        for k in pairs(r) do keys[#keys + 1] = k end
        table.sort(keys)
        local parts = {}
        for _, k in ipairs(keys) do
            local v = r[k]
            if type(v) == "table" and (v.min or v.max) then
                v = tostring(v.min) .. ".." .. tostring(v.max)
            elseif type(v) == "table" then
                local s = {}
                for w in pairs(v) do s[#s + 1] = w end
                table.sort(s)
                v = table.concat(s, ",")
            end
            parts[#parts + 1] = k .. "=" .. tostring(v)
        end
        out[#out + 1] = table.concat(parts, ";")
    end
    return table.concat(out, "|")
end

-- the 1.0.8 block list, by English names only
local OLD_BLOCK = { { name = "Torch" }, { name = "Infernal Iron" }, { name = "Mould" }, { name = "Resonance Stone" },
    { name = "Runepowder" }, { name = "Barrel" } }

function Presets.oldBlock(d)
    return canon(d.block) == canon(OLD_BLOCK)
end

function Presets.oldJunk(d)
    return canon(d.rules) == canon(OLD_JUNK) and not next(d.block or {}) and not next(d.skip or {}) and not next(d.take or {})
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

local function str(s)
    if type(s) ~= "string" then return nil end
    s = s:gsub("[%c]", ""):sub(1, 64)
    return s ~= "" and s or nil
end

local function num(v, lo, hi, float)
    v = tonumber(v)
    if not v or v ~= v then return nil end
    if not float then v = math.floor(v) end
    return math.max(lo, math.min(hi, v))
end

local function cleanField(f, v)
    if f.kind == "set" or f.kind == "tags" then
        if type(v) ~= "table" then return nil end
        local out, n = {}, 0
        for k, on in pairs(v) do
            -- json arrays come back as lists, sets as maps
            local key = type(k) == "number" and on or k
            if (on == true or type(k) == "number") and type(key) == "string" and n < 40 then
                if f.ok and f.ok[key] or (f.kind == "tags" and key:match("^[%w_]+$") and #key <= 64) then
                    out[key] = true
                    n = n + 1
                end
            end
        end
        return n > 0 and out or nil
    elseif f.kind == "pick" then
        return f.ok[v] and v or nil
    elseif f.kind == "range" then
        if type(v) ~= "table" then return nil end
        local lo, hi = num(v.min, f.lo, f.hi, f.float), num(v.max, f.lo, f.hi, f.float)
        if lo and hi and lo > hi then lo, hi = hi, lo end
        if not lo and not hi then return nil end
        return { min = lo, max = hi }
    elseif f.kind == "text" then
        return str(v)
    end
end

-- Anything coming from a client goes through here before it touches a bag.
function Presets.clean(d)
    if type(d) ~= "table" then return nil end
    local out = {
        v = 1,
        name = str(d.name) or "Smart bag",
        on = d.on ~= false,
        prio = num(d.prio, 0, 100) or 50,
        special = d.special == true,
        wares = d.wares == true,
        n = tonumber(d.n),
        rules = {},
        block = {},
        skip = {},
        take = {},
    }
    -- block is the same kind of rule list, for what the bag never takes
    for _, key in ipairs({ "rules", "block" }) do
        for _, r in ipairs(type(d[key]) == "table" and d[key] or {}) do
            if #out[key] >= Presets.MAX_RULES then break end
            local rule, n = {}, 0
            if type(r) == "table" then
                for k, v in pairs(r) do
                    local f = Presets.fieldById[k]
                    if f and n < Presets.MAX_FIELDS then
                        local val = cleanField(f, v)
                        if val ~= nil then
                            rule[k] = val
                            n = n + 1
                        end
                    end
                end
            end
            -- an empty rule would match everything, so it's dropped
            if n > 0 then out[key][#out[key] + 1] = rule end
        end
    end
    for _, key in ipairs({ "skip", "take" }) do
        local n = 0
        for k, v in pairs(type(d[key]) == "table" and d[key] or {}) do
            if type(k) == "string" and k:match(GUID) and n < Presets.MAX_SKIP then
                out[key][k] = str(v) or k
                n = n + 1
            end
        end
    end
    return out
end

function Presets.copy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = Presets.copy(v) end
    return c
end

local function picked(f, v, plural)
    local names = {}
    if f.opts then
        for _, o in ipairs(f.opts) do
            if v[o[1]] then
                local s = plural and o[3] or o[2]
                local t = L(s)
                -- "Potions or elixirs", a translation keeps the case it was given
                if plural and #names > 0 and t == s then t = s:lower() end
                names[#names + 1] = t
            end
        end
    else
        for k in pairs(v) do names[#names + 1] = k end
        table.sort(names)
    end
    return names
end

local function list(names)
    if #names > 5 then
        return L("%s or %d more", table.concat(names, ", ", 1, 3), #names - 3)
    elseif #names > 1 then
        return L("%s or %s", table.concat(names, ", ", 1, #names - 1), names[#names])
    end
    return names[1] or ""
end

local function range(f, v)
    local lo, hi = v.min, v.max
    if lo and lo <= f.lo then lo = nil end
    if hi and hi >= f.hi then hi = nil end
    local a, b = lo and ("%g"):format(lo), hi and ("%g"):format(hi)
    if lo and hi then
        if lo == hi then return L(f.say.is, a) end
        return L(f.say.from, a, b)
    end
    if lo then return L(f.say.min, a) end
    if hi then return L(f.say.max, b) end
    return L(f.say.any)
end

-- button text for a set or tag picker
function Presets.fieldText(f, v)
    local names = picked(f, v)
    return #names > 0 and list(names) or L("Pick...")
end

-- one rule as a sentence, "Weapons that are Longswords or Rapiers"
function Presets.ruleText(r)
    local types = r.type and not r.type.any and picked(Presets.fieldById.type, r.type, true) or {}
    local bits, bare = {}, {}
    for _, f in ipairs(Presets.fields) do
        local v = r[f.id]
        if v ~= nil and f.id ~= "type" then
            local s
            if f.kind == "set" and v.any then
                -- Any weapon reads like a kind of item: "Weapons that are Rare"
                local s0 = f.opts[1][3]
                local t = L(s0)
                types[#types + 1] = (#types > 0 and t == s0) and t:lower() or t
            elseif f.kind == "set" or f.kind == "tags" then
                local names = picked(f, v)
                if #names > 0 then
                    s = L(f.say, list(names))
                    if f.say == "that are %s" then bare[#bits + 1] = list(names) end
                end
            elseif f.kind == "pick" then
                local p = f.phrase and f.phrase[v]
                s = p and L(p) or L("(%s only)", (f.ok[v] or v):lower())
            elseif f.kind == "range" then
                s = range(f, v)
            elseif v ~= "" then
                s = L('with "%s" in the name', v)
            end
            bits[#bits + 1] = s
        end
    end
    local what = list(types)
    if what == "" then
        if #bits == 0 then
            return r.type and r.type.any and L("Anything at all") or L("(nothing picked yet, so this rule does nothing)")
        end
        what = L("Anything")
        -- "Anything Common (white)", not "Anything that are Common (white)"
        bits[1] = bare[1] or bits[1]
    end
    return what .. (#bits > 0 and (" " .. table.concat(bits, ", ")) or "")
end
