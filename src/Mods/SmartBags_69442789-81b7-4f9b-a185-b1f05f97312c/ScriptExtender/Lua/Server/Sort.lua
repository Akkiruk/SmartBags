Sort = {
    known = {},   -- every smart bag guid we've made or been told about
    party = {},
    trading = {},
    held = {},
    queue = {},
    armed = {},
    tally = {},
    muted = {},
    ejected = {},
    settings = {},  -- per save, only used when MCM isn't loaded
    mine = {},      -- presets saved from bags, per save
}

local BATCH = 40
local FADE = "af330e86-7335-b20c-ce70-6df8539d4597"

local bagCache = {}

function Sort.dirty()
    bagCache = {}
end

Sort.defaults = {
    enabled = true, sort_on_pickup = true, notify = "Summary",
    starter_bags = true, starter_companions = true, bag_cap = Presets.CAP, wares_lend = true,
    keep_taken_out = true,
}

function Sort.setting(id)
    local v
    if MCM then v = MCM.Get(id) end
    if v == nil then v = Sort.settings[id] end
    if v == nil then v = Sort.defaults[id] end
    return v
end

function Sort.cap()
    return math.max(1, math.min(Presets.MAX_CAP, tonumber(Sort.setting("bag_cap")) or Presets.CAP))
end

function Sort.bagData(g)
    local e = g and Ext.Entity.Get(g)
    return e and e.Vars.SmartBags_Bag, e
end

function Sort.carrier(g)
    local cur = g
    for _ = 1, 4 do
        local up = uid(Osi.GetDirectInventoryOwner(cur))
        if not up then return nil end
        if Osi.IsCharacter(up) == 1 then return up end
        cur = up
    end
end

function Sort.itemsIn(g)
    local out = {}
    local e = Ext.Entity.Get(g)
    local owner = e and e.InventoryOwner
    if not owner then return out end
    for _, inv in pairs(owner.Inventories) do
        local items = inv.InventoryContainer and inv.InventoryContainer.Items
        for _, slot in pairs(items or {}) do
            local it = slot.Item
            local id = it and it.Uuid and it.Uuid.EntityUuid
            if id then out[#out + 1] = id end
        end
    end
    return out
end

function Sort.loose(char)
    local out = {}
    for _, g in ipairs(Sort.itemsIn(char)) do
        if uid(Osi.GetDirectInventoryOwner(g)) == char and Osi.IsEquipped(g) ~= 1 then out[#out + 1] = g end
    end
    return out
end

-- char can also be a camp chest
function Sort.allBags(char)
    local list = {}
    local chest = Camp.chests()[char] ~= nil
    for g in pairs(Sort.known) do
        local d = Sort.bagData(g)
        if d and (Sort.carrier(g) == char or chest and Camp.chestOf(g) == char) then list[#list + 1] = { id = g, d = d } end
    end
    table.sort(list, function(a, b) return (a.d.n or 0) < (b.d.n or 0) end)
    return list
end

local function bagsOf(char)
    local list = bagCache[char]
    if not list then
        list = {}
        for _, b in ipairs(Sort.allBags(char)) do
            if b.d.on and (#b.d.rules > 0 or next(b.d.take or {})) then list[#list + 1] = b end
        end
        bagCache[char] = list
    end
    return list
end
Sort.bagsOf = bagsOf

local function inRange(r, v)
    if v == nil then return false end
    return (not r.min or v >= r.min) and (not r.max or v <= r.max)
end

local function anyOf(want, have)
    if not have then return false end
    for k in pairs(want) do
        if have[k] then return true end
    end
    return false
end

local function anyTag(item, names)
    for name in pairs(names) do
        local g = Classify.tagId(name)
        if g and Osi.IsTagged(item, g) == 1 then return true end
    end
    return false
end

-- ctx caches the per-item lookups so a bag with 12 rules doesn't redo them
local function match(r, c)
    local f = c.f
    -- story items go where a rule asks for quest items. Notes and keys also go to a bag that names
    -- their kind, the vanilla keychain takes story keys too and doors still open
    if c.story and r.quest ~= "yes" and not ((f.type == "book" or f.type == "key") and r.type and r.type[f.type]) then return false end
    if r.quest then
        if c.quest == nil then c.quest = Classify.quest(c.item, f) end
        if c.quest ~= (r.quest == "yes") then return false end
    end
    if r.type and not r.type.any and not r.type[f.type] then return false end
    if r.wgroup and not (r.wgroup.any and f.type == "weapon" or anyOf(r.wgroup, f.wgroup)) then return false end
    if r.simple and r.simple ~= f.simple then return false end
    if r.slot and not r.slot[f.slot or ""] then return false end
    if r.armor and not (r.armor.any and f.type == "armor" or r.armor[f.armor or ""]) then return false end
    if r.rarity then
        c.rarity = c.rarity or Classify.rarity(c.e, f)
        if not r.rarity[c.rarity] then return false end
    end
    if r.level and not inRange(r.level, f.level) then return false end
    if r.value then
        c.value = c.value or Classify.value(c.e)
        if not inRange(r.value, c.value) then return false end
    end
    if r.weight and not inRange(r.weight, f.weight or 0) then return false end
    if r.name then
        -- names come out in the host's language, so the stats name (always English) counts too. Then
        -- the presets' English words and an English player's rules work whatever the host plays in
        if not c.name then c.name = (Classify.name(c.item) .. " " .. (f.stats or "")):lower() end
        if not c.name:find(r.name:lower(), 1, true) then return false end
    end
    if r.wares then
        -- the flag a wares bag puts on its own items isn't the player's doing
        local si = c.e.ServerItem
        local marked = si and si.DontAddToHotbar == true and not c.e.Vars.SmartBags_Ware
        if marked ~= (r.wares == "yes") then return false end
    end
    if r.tags and not anyTag(c.item, r.tags) then return false end
    if r.notags and anyTag(c.item, r.notags) then return false end
    return true
end

-- the window only shows Low / Normal / High, so bags on the same one go by the more exact rule
local function tier(p)
    p = p or 50
    return p < 40 and 1 or p >= 60 and 3 or 2
end

local function size(r)
    local n = 0
    for _ in pairs(r) do n = n + 1 end
    return n
end

local function special(c)
    if c.special == nil then
        c.special = c.f.fade == true or c.e.Vars.SmartBags_Boss == true
    end
    return c.special
end

local function blocked(d, c)
    for _, r in ipairs(d.block or {}) do
        if match(r, c) then return true end
    end
    return false
end

-- "always put here" beats every rule, then "never takes", otherwise ties go to the more
-- specific rule, then the older bag
-- the game's own pouches refuse anything their filter doesn't let in, a move there just bounces
local function fits(b, c)
    if b.native == nil then b.native = Presets.nativeByTpl[uid(Osi.GetTemplate(b.id)) or ""] or false end
    if not b.native then return true end
    for _, name in ipairs(Presets.native[b.native].tags) do
        local g = Classify.tagId(name)
        if g and Osi.IsTagged(c.item, g) == 1 then return true end
    end
    return false
end
Sort.fits = fits

function Sort.pick(c, bags)
    for _, b in ipairs(bags) do
        if b.d.take and b.d.take[c.f.tpl] and fits(b, c) then return b end
    end
    local best, bestSize
    for _, b in ipairs(bags) do
        local d = b.d
        -- a bag that sells its stuff never gets story items, a junk bag's "common books" took quest notes
        if not d.skip[c.f.tpl] and (d.special or not special(c)) and not blocked(d, c) and fits(b, c)
            and not (c.story and d.wares) then
            for _, r in ipairs(d.rules) do
                if match(r, c) then
                    local s = size(r)
                    local t, bt = tier(d.prio), best and tier(best.d.prio)
                    local better = not best or t > bt
                        or (t == bt and (s > bestSize or (s == bestSize and (d.prio > best.d.prio
                            or (d.prio == best.d.prio and (d.n or 0) < (best.d.n or 0))))))
                    if better then best, bestSize = b, s end
                end
            end
        end
    end
    return best
end

-- checked at move time, so mods that equip on pickup have already done it.
-- force is Sort Inventory / Sort now: those also take the items you pulled out by hand.
-- from is the smart bag it's sitting in, for a re-sort after the rules changed
local WEAR = { weapon = true, armor = true, shield = true, jewelry = true, clothes = true, instrument = true }
local STORY_SKIP = {
    ["3301071e-be9c-4473-92c0-4eb1c51b66e3"] = true, -- Mysterious Artefact
    ["04838ed0-5989-4dc3-a9f8-f76402371a8f"] = true, -- Moonlantern with the pixie
}

function Sort.context(item, char, force, from)
    if Sort.known[item] or Rules.lending[item] or Osi.IsItem(item) ~= 1 then return nil end
    if uid(Osi.GetDirectInventoryOwner(item)) ~= (from or char) then return nil end
    if Osi.IsEquipped(item) == 1 then return nil end
    local f, e = Classify.get(item)
    -- story items only go to bags that ask for quest items or their kind, see match. Gear is left
    -- alone so it can still be equipped, and so is the artefact, it's used too often to bury
    local story = Osi.IsStoryItem(item) == 1
    if story and (not f or WEAR[f.type] or STORY_SKIP[f.tpl]) then return nil end
    -- gold in a bag may not count at traders or in dialogue checks
    if not f or f.gold or f.tpl == Presets.RULES or f.type == "container" or Classify.holds(e) then return nil end
    if e.Vars.SmartBags_Kept and not force and Sort.setting("keep_taken_out") then return nil end
    if Osi.IsTagged(item, Classify.TRANSMOG) == 1 then return nil end
    -- summoned and conjured stuff (pact weapons and the like) vanishes on its own and must never be sold
    if e.IsSummon or e.SummonLifetime or Osi.IsTagged(item, "be460271-537a-4443-a9b5-6c6c6a005ab3") == 1 then return nil end
    return { item = item, e = e, f = f, story = story }
end

local function move(c, bag, char)
    -- the bag may be sitting in a plain backpack that got moved, dropped or sold
    if Sort.carrier(bag.id) ~= char then
        Sort.dirty()
        return false
    end
    if c.f.fade and Ext.Mod.IsModLoaded(FADE) then
        -- Fade only marks items as done when they leave a character, and that can land after our AddedTo
        Osi.DB_FED_ItemAlreadyRandomized(c.item)
    end
    c.e.Vars.SmartBags_Kept = nil
    -- the game drops the wares mark on every move, the player's own goes back on when it lands
    local si = c.e.ServerItem
    if si and si.DontAddToHotbar and not c.e.Vars.SmartBags_Ware then c.e.Vars.SmartBags_Marked = true end
    local amount = Osi.GetStackAmount(c.item)
    Osi.ToInventory(c.item, bag.id, amount or 1, 0, 0)
    return true
end

function Sort.userOf(char)
    return Osi.GetReservedUserID(char)
end

local function report(char)
    local t = Sort.tally[char]
    Sort.tally[char] = nil
    if not t then return end
    local user = Sort.userOf(char)
    if t.total == 0 then
        -- only Sort Inventory says so, a pickup that stays loose is normal
        if t.loud and user then
            local text = LU(user, "Nothing to move, everything's already in the right bag.")
            Net.Toast:SendToClient({ char = char, text = text }, user)
            Osi.ShowNotification(char, text)
        end
        return
    end
    local parts = {}
    for name, n in pairs(t.bags) do parts[#parts + 1] = name .. " " .. n end
    table.sort(parts)
    local list = table.concat(parts, ", ")
    local text = t.total == 1 and LU(user, "Sorted %d item: %s", t.total, list) or LU(user, "Sorted %d items: %s", t.total, list)
    if user then
        Net.Toast:SendToClient({ char = char, text = text }, user)
        if Sort.setting("notify") ~= "Off" and not Sort.muted[user] then Osi.ShowNotification(char, text) end
    end
end

local function flush(char)
    local q = Sort.queue[char]
    Sort.queue[char] = nil
    if not q or not Sort.setting("enabled") then return end

    local bags = bagsOf(char)
    local t = Sort.tally[char] or { total = 0, bags = {} }
    Sort.tally[char] = t
    local done, rest = 0, nil
    for item, how in pairs(q) do
        if done >= BATCH then
            rest = rest or {}
            rest[item] = how
        else
            done = done + 1
            -- some item fields are still unproven, one bad item shouldn't drop the batch
            local ok, err = pcall(function()
                local from = how ~= true and how ~= "force" and how or nil
                local c = #bags > 0 and Sort.context(item, char, how ~= true, from)
                local bag = c and Sort.pick(c, bags)
                if bag and bag.id ~= from and move(c, bag, char) then
                    t.total = t.total + 1
                    t.bags[bag.d.name] = (t.bags[bag.d.name] or 0) + 1
                elseif c and from and not bag then
                    -- its bag doesn't take it anymore and no other bag does either. Not taken out by hand
                    Sort.ejected[item] = true
                    Ext.Timer.WaitFor(1500, function() Sort.ejected[item] = nil end)
                    Osi.ToInventory(item, char, Osi.GetStackAmount(item) or 1, 0, 0)
                    t.total = t.total + 1
                    local back = LC(char, "back in your inventory")
                    t.bags[back] = (t.bags[back] or 0) + 1
                end
            end)
            if not ok then Ext.Utils.PrintWarning("[SmartBags] " .. tostring(err)) end
        end
    end

    if rest then
        Sort.queue[char] = rest
        Sort.arm(char, 50)
    else
        report(char)
    end
end

function Sort.arm(char, ms)
    if Sort.armed[char] then return end
    Sort.armed[char] = true
    Ext.Timer.WaitFor(ms or 400, function()
        Sort.armed[char] = nil
        flush(char)
    end)
end

function Sort.add(char, item)
    local q = Sort.queue[char] or {}
    q[item] = q[item] or true
    Sort.queue[char] = q
    Sort.arm(char)
end

function Sort.now(char)
    local n = 0
    if #bagsOf(char) == 0 then return 0 end
    local q = Sort.queue[char] or {}
    Sort.queue[char] = q
    for _, g in ipairs(Sort.loose(char)) do
        q[g] = "force"
        n = n + 1
    end
    -- stuff already in a sorting bag gets checked again: it moves if another bag wins it now,
    -- and comes back out if no bag takes it anymore. Bags that are off or have no rules are
    -- hand-packed, those stay as they are
    for _, b in ipairs(bagsOf(char)) do
        for _, g in ipairs(Sort.itemsIn(b.id)) do
            if not q[g] then
                q[g] = b.id
                n = n + 1
            end
        end
    end
    if n > 0 then
        Sort.tally[char] = Sort.tally[char] or { total = 0, bags = {} }
        Sort.tally[char].loud = true
        Sort.arm(char, 0)
    end
    return n
end

-- "other" is set when a higher bag would grab it first
function Sort.preview(char, bagId, draft)
    local others = {}
    for _, b in ipairs(bagsOf(char)) do
        if b.id ~= bagId then others[#others + 1] = b end
    end
    local me = { id = bagId, d = draft }
    local out, rest = {}, {}
    -- loose stuff first, then what's in the other bags and would come over
    local list = {}
    for _, g in ipairs(Sort.loose(char)) do list[#list + 1] = { g } end
    for _, b in ipairs(others) do
        for _, g in ipairs(Sort.itemsIn(b.id)) do list[#list + 1] = { g, b.id } end
    end
    for _, x in ipairs(list) do
        if #out >= 60 then break end
        local g = x[1]
        local c = Sort.context(g, char, true, x[2])
        local mine = c and Sort.pick(c, { me })
        if x[2] and not mine then c = nil end
        if c and not mine and #rest < 40 then
            -- the rest of the loose items, for "always put here"
            rest[#rest + 1] = { id = g, tpl = c.f.tpl, name = Classify.name(g), n = Osi.GetStackAmount(g) or 1 }
        elseif mine then
            local winner = Sort.pick(c, others)
            local lost = winner and Sort.pick(c, { me, winner }) == winner
            out[#out + 1] = {
                id = g,
                tpl = c.f.tpl,
                name = Classify.name(g),
                n = Osi.GetStackAmount(g) or 1,
                other = lost and winner.d.name or nil,
            }
        end
    end
    return out, rest
end
