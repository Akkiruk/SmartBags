Sort = {
    known = {},   -- every smart bag guid we've made or been told about
    party = {},
    trading = {},
    held = {},
    talks = {},  -- conversations with a trader
    goldDue = {},  -- characters who got gold during a trade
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
    keep_taken_out = true, sort_kept = true,
}

function Sort.setting(id)
    local value
    if MCM then value = MCM.Get(id) end
    if value == nil then value = Sort.settings[id] end
    if value == nil then value = Sort.defaults[id] end
    return value
end

function Sort.cap()
    return math.max(1, math.min(Presets.MAX_CAP, tonumber(Sort.setting("bag_cap")) or Presets.CAP))
end

function Sort.bagData(bagGuid)
    local bagEntity = bagGuid and Ext.Entity.Get(bagGuid)
    return bagEntity and bagEntity.Vars.SmartBags_Bag, bagEntity
end

function Sort.carrier(itemGuid)
    local current = itemGuid
    for _ = 1, 4 do
        local parent = uid(Osi.GetDirectInventoryOwner(current))
        if not parent then return nil end
        if Osi.IsCharacter(parent) == 1 then return parent end
        current = parent
    end
end

function Sort.itemsIn(holder)
    local result = {}
    local entity = Ext.Entity.Get(holder)
    local owner = entity and entity.InventoryOwner
    if not owner then return result end
    for _, inventory in pairs(owner.Inventories) do
        local items = inventory.InventoryContainer and inventory.InventoryContainer.Items
        for _, slot in pairs(items or {}) do
            local itemEntity = slot.Item
            local guid = itemEntity and itemEntity.Uuid and itemEntity.Uuid.EntityUuid
            if guid then result[#result + 1] = guid end
        end
    end
    return result
end

function Sort.loose(charGuid)
    local result = {}
    for _, itemGuid in ipairs(Sort.itemsIn(charGuid)) do
        if uid(Osi.GetDirectInventoryOwner(itemGuid)) == charGuid and Osi.IsEquipped(itemGuid) ~= 1 then result[#result + 1] = itemGuid end
    end
    return result
end

-- charGuid can also be a camp chest
function Sort.allBags(charGuid)
    local bagList = {}
    local isChest = Camp.chests()[charGuid] ~= nil
    for bagGuid in pairs(Sort.known) do
        local bagData = Sort.bagData(bagGuid)
        if bagData and (Sort.carrier(bagGuid) == charGuid or isChest and Camp.chestOf(bagGuid) == charGuid) then bagList[#bagList + 1] = { id = bagGuid, d = bagData } end
    end
    table.sort(bagList, function(first, second) return (first.d.n or 0) < (second.d.n or 0) end)
    return bagList
end

local function bagsOf(charGuid)
    local bagList = bagCache[charGuid]
    if not bagList then
        bagList = {}
        for _, bagInfo in ipairs(Sort.allBags(charGuid)) do
            if bagInfo.d.on and (#bagInfo.d.rules > 0 or next(bagInfo.d.take or {})) then bagList[#bagList + 1] = bagInfo end
        end
        bagCache[charGuid] = bagList
    end
    return bagList
end
Sort.bagsOf = bagsOf

local function inRange(range, value)
    if value == nil then return false end
    return (not range.min or value >= range.min) and (not range.max or value <= range.max)
end

local function anyOf(want, have)
    if not have then return false end
    for key in pairs(want) do
        if have[key] then return true end
    end
    return false
end

local function anyTag(itemGuid, tagNames)
    for tagName in pairs(tagNames) do
        local tagGuid = Classify.tagId(tagName)
        if tagGuid and Osi.IsTagged(itemGuid, tagGuid) == 1 then return true end
    end
    return false
end

-- context caches the per-item lookups so a bag with 12 rules doesn't redo them
local function isMatch(rule, context)
    local itemInfo = context.f
    -- story items go where a rule asks for quest items. Notes and keys also go to a bag that names
    -- their kind, the vanilla keychain takes story keys too and doors still open
    if context.story and rule.quest ~= "yes" and not ((itemInfo.type == "book" or itemInfo.type == "key") and rule.type and rule.type[itemInfo.type]) then return false end
    if itemInfo.type == "container" and not rule.name then return false end
    -- "anything cheap" would swallow your whole purse, so Gold has to be picked as the kind
    if itemInfo.type == "gold" and not (rule.type and rule.type.gold) then return false end
    if rule.quest then
        if context.quest == nil then context.quest = Classify.quest(context.item, itemInfo) end
        if context.quest ~= (rule.quest == "yes") then return false end
    end
    if rule.type and not rule.type.any and not rule.type[itemInfo.type] then return false end
    if rule.wgroup and not (rule.wgroup.any and itemInfo.type == "weapon" or anyOf(rule.wgroup, itemInfo.wgroup)) then return false end
    if rule.simple and rule.simple ~= itemInfo.simple then return false end
    if rule.slot and not rule.slot[itemInfo.slot or ""] then return false end
    if rule.armor and not (rule.armor.any and itemInfo.type == "armor" or rule.armor[itemInfo.armor or ""]) then return false end
    if rule.rarity then
        context.rarity = context.rarity or Classify.rarity(context.e, itemInfo)
        if not rule.rarity[context.rarity] then return false end
    end
    if rule.level and not inRange(rule.level, itemInfo.level) then return false end
    if rule.value then
        context.value = context.value or Classify.value(context.e)
        if not inRange(rule.value, context.value) then return false end
    end
    if rule.weight and not inRange(rule.weight, itemInfo.weight or 0) then return false end
    if rule.name then
        -- names come out in the host's language, so the stats name (always English) counts too. Then
        -- the presets' English words and an English player's rules work whatever the host plays in
        if not context.name then context.name = (Classify.name(context.item) .. " " .. (itemInfo.stats or "")):lower() end
        if not context.name:find(rule.name:lower(), 1, true) then return false end
    end
    if rule.wares then
        -- the flag a wares bag puts on its own items isn't the player's doing
        local serverItem = context.e.ServerItem
        local marked = serverItem and serverItem.DontAddToHotbar == true and not context.e.Vars.SmartBags_Ware
        if marked ~= (rule.wares == "yes") then return false end
    end
    if rule.tags and not anyTag(context.item, rule.tags) then return false end
    if rule.notags and anyTag(context.item, rule.notags) then return false end
    return true
end

-- the window only shows Low / Normal / High, so bags on the same one go by the more exact rule
local function tierOf(prio)
    prio = prio or 50
    return prio < 40 and 1 or prio >= 60 and 3 or 2
end

local function ruleSize(rule)
    local count = 0
    for _ in pairs(rule) do count = count + 1 end
    return count
end

local function isSpecial(context)
    if context.special == nil then
        context.special = context.f.fade == true or context.f.type ~= "gold" and context.e.Vars.SmartBags_Boss == true
    end
    return context.special
end

local function isBlocked(data, context)
    for _, rule in ipairs(data.block or {}) do
        if isMatch(rule, context) then return true end
    end
    return false
end

-- "always put here" beats every rule, then "never takes", otherwise ties go to the more
-- specific rule, then the older bag
-- the game's own pouches refuse anything their filter doesn't let in, a move there just bounces
local function fits(bagInfo, context)
    if bagInfo.native == nil then bagInfo.native = Presets.nativeByTpl[uid(Osi.GetTemplate(bagInfo.id)) or ""] or false end
    if not bagInfo.native then return true end
    for _, tagName in ipairs(Presets.native[bagInfo.native].tags) do
        local tagGuid = Classify.tagId(tagName)
        if tagGuid and Osi.IsTagged(context.item, tagGuid) == 1 then return true end
    end
    return false
end
Sort.fits = fits

function Sort.pick(context, bags)
    for _, bagInfo in ipairs(bags) do
        if bagInfo.d.take and bagInfo.d.take[context.f.tpl] and fits(bagInfo, context) then return bagInfo end
    end
    local best, bestSize
    for _, bagInfo in ipairs(bags) do
        local bagData = bagInfo.d
        -- a bag that sells its stuff never gets story items, a junk bag's "common books" took quest notes
        if not bagData.skip[context.f.tpl] and (bagData.special or not isSpecial(context)) and not isBlocked(bagData, context) and fits(bagInfo, context)
            and not (context.story and bagData.wares) then
            for _, rule in ipairs(bagData.rules) do
                if isMatch(rule, context) then
                    local ruleCount = ruleSize(rule)
                    local bagTier, bestTier = tierOf(bagData.prio), best and tierOf(best.d.prio)
                    local better = not best or bagTier > bestTier
                        or (bagTier == bestTier and (ruleCount > bestSize or (ruleCount == bestSize and (bagData.prio > best.d.prio
                            or (bagData.prio == best.d.prio and (bagData.n or 0) < (best.d.n or 0))))))
                    if better then best, bestSize = bagInfo, ruleCount end
                end
            end
        end
    end
    return best
end

-- checked at move time, so mods that equip on pickup have already done it.
-- force is Sort Inventory / Sort now: those also take the items you pulled out by hand, unless sort_kept is off.
-- from is the smart bag it's sitting in, for a re-sort after the rules changed
local WEAR = { weapon = true, armor = true, shield = true, jewelry = true, clothes = true, instrument = true }
local STORY_SKIP = {
    ["3301071e-be9c-4473-92c0-4eb1c51b66e3"] = true, -- Mysterious Artefact
    ["04838ed0-5989-4dc3-a9f8-f76402371a8f"] = true, -- Moonlantern with the pixie
}

-- taken out by hand stays out for the one who took it, for anyone else it's a fresh pickup.
-- A camp chest leaves all of those alone. Before 1.0.28 the mark was just true
function Sort.isKept(itemEntity, holder)
    local keptBy = itemEntity.Vars.SmartBags_Kept
    return keptBy == true or keptBy == holder or keptBy ~= nil and Camp.chests()[holder] ~= nil
end

function Sort.context(itemGuid, charGuid, force, from)
    if Sort.known[itemGuid] or Rules.lending[itemGuid] or Osi.IsItem(itemGuid) ~= 1 then return nil end
    if uid(Osi.GetDirectInventoryOwner(itemGuid)) ~= (from or charGuid) then return nil end
    if Osi.IsEquipped(itemGuid) == 1 then return nil end
    local itemInfo, itemEntity = Classify.get(itemGuid)
    -- story items only go to bags that ask for quest items or their kind, see isMatch. Gear is left
    -- alone so it can still be equipped, and so is the artefact, it's used too often to bury
    local isStory = Osi.IsStoryItem(itemGuid) == 1
    if isStory and (not itemInfo or WEAR[itemInfo.type] or STORY_SKIP[itemInfo.tpl]) then return nil end
    -- gold and empty containers (crates people climb with) only go where a rule names them, see isMatch
    if not itemInfo or itemInfo.tpl == Presets.RULES or Classify.holds(itemEntity) then return nil end
    if Sort.isKept(itemEntity, charGuid) and Sort.setting("keep_taken_out") and not (force and Sort.setting("sort_kept")) then return nil end
    if Osi.IsTagged(itemGuid, Classify.TRANSMOG) == 1 then return nil end
    -- True Transmog swaps gear for a fresh copy of itself, that copy isn't new loot
    local transmog = Mods.TrueTransmog and Mods.TrueTransmog.Make
    if transmog and transmog.isRecent and transmog.isRecent(itemGuid) then return nil end
    -- summoned and conjured stuff (pact weapons and the like) vanishes on its own and must never be sold
    if itemEntity.IsSummon or itemEntity.SummonLifetime or Osi.IsTagged(itemGuid, "be460271-537a-4443-a9b5-6c6c6a005ab3") == 1 then return nil end
    return { item = itemGuid, e = itemEntity, f = itemInfo, story = isStory }
end

local function moveItem(context, bagInfo, charGuid)
    -- the bag may be sitting in a plain backpack that got moved, dropped or sold
    if Sort.carrier(bagInfo.id) ~= charGuid then
        Sort.dirty()
        return false
    end
    if context.f.fade and Ext.Mod.IsModLoaded(FADE) then
        -- Fade only marks items as done when they leave a character, and that can land after our AddedTo
        -- 1.0.0.26 doesn't have this list anymore
        pcall(function() Osi.DB_FED_ItemAlreadyRandomized(context.item) end)
    end
    context.e.Vars.SmartBags_Kept = nil
    -- the game drops the wares mark on every move, the player's own goes back on when it lands
    local serverItem = context.e.ServerItem
    if serverItem and serverItem.DontAddToHotbar and not context.e.Vars.SmartBags_Ware then context.e.Vars.SmartBags_Marked = true end
    local amount = Osi.GetStackAmount(context.item)
    Osi.ToInventory(context.item, bagInfo.id, amount or 1, 0, 0)
    return true
end

function Sort.userOf(charGuid)
    return Osi.GetReservedUserID(charGuid)
end

local function report(charGuid)
    local tally = Sort.tally[charGuid]
    Sort.tally[charGuid] = nil
    if not tally then return end
    local userId = Sort.userOf(charGuid)
    if tally.total == 0 then
        -- only Sort Inventory says so, a pickup that stays loose is normal
        if tally.loud and userId then
            local message = LU(userId, "Nothing to move, everything's already in the right bag.")
            Net.Toast:SendToClient({ char = charGuid, text = message }, userId)
            Osi.ShowNotification(charGuid, message)
        end
        return
    end
    local parts = {}
    for bagName, moved in pairs(tally.bags) do parts[#parts + 1] = bagName .. " " .. moved end
    table.sort(parts)
    local summary = table.concat(parts, ", ")
    local message = tally.total == 1 and LU(userId, "Sorted %d item: %s", tally.total, summary) or LU(userId, "Sorted %d items: %s", tally.total, summary)
    if userId then
        Net.Toast:SendToClient({ char = charGuid, text = message }, userId)
        if Sort.setting("notify") ~= "Off" and not Sort.muted[userId] then Osi.ShowNotification(charGuid, message) end
    end
end

local function flush(charGuid)
    local queue = Sort.queue[charGuid]
    Sort.queue[charGuid] = nil
    if not queue or not Sort.setting("enabled") then return end

    local bags = bagsOf(charGuid)
    local tally = Sort.tally[charGuid] or { total = 0, bags = {} }
    Sort.tally[charGuid] = tally
    local done, rest = 0, nil
    for itemGuid, how in pairs(queue) do
        if done >= BATCH then
            rest = rest or {}
            rest[itemGuid] = how
        else
            done = done + 1
            -- some item fields are still unproven, one bad item shouldn't drop the batch
            local ok, err = pcall(function()
                local from = how ~= true and how ~= "force" and how or nil
                local context = #bags > 0 and Sort.context(itemGuid, charGuid, how ~= true, from)
                local bagInfo = context and Sort.pick(context, bags)
                if bagInfo and bagInfo.id ~= from and moveItem(context, bagInfo, charGuid) then
                    tally.total = tally.total + 1
                    tally.bags[bagInfo.d.name] = (tally.bags[bagInfo.d.name] or 0) + 1
                elseif context and from and not bagInfo and context.f.type ~= "gold" then
                    -- its bag doesn't take it anymore and no other bag does either. Not taken out by hand.
                    -- Gold stays, people kept it in a bag by hand before a rule could
                    Sort.ejected[itemGuid] = true
                    Ext.Timer.WaitFor(1500, function() Sort.ejected[itemGuid] = nil end)
                    Osi.ToInventory(itemGuid, charGuid, Osi.GetStackAmount(itemGuid) or 1, 0, 0)
                    tally.total = tally.total + 1
                    local back = LC(charGuid, "back in your inventory")
                    tally.bags[back] = (tally.bags[back] or 0) + 1
                end
            end)
            if not ok then Ext.Utils.PrintWarning("[SmartBags] " .. tostring(err)) end
        end
    end

    if rest then
        Sort.queue[charGuid] = rest
        Sort.arm(charGuid, 50)
    else
        report(charGuid)
    end
end

function Sort.arm(charGuid, delay)
    if Sort.armed[charGuid] then return end
    Sort.armed[charGuid] = true
    Ext.Timer.WaitFor(delay or 400, function()
        Sort.armed[charGuid] = nil
        flush(charGuid)
    end)
end

function Sort.add(charGuid, itemGuid)
    local queue = Sort.queue[charGuid] or {}
    queue[itemGuid] = queue[itemGuid] or true
    Sort.queue[charGuid] = queue
    Sort.arm(charGuid)
end

-- new gold melts into the stack that's already loose, so that one goes along, even when it was
-- taken out by hand a while ago
function Sort.gold(charGuid)
    local charEntity = Ext.Entity.Get(charGuid)
    if Sort.trading[charGuid] or charEntity and charEntity.Vars.SmartBags_LentGold then
        Sort.goldDue[charGuid] = true
        return
    end
    if not Sort.setting("enabled") or not Sort.setting("sort_on_pickup") or #bagsOf(charGuid) == 0 then return end
    for _, itemGuid in ipairs(Sort.loose(charGuid)) do
        local itemInfo, itemEntity = Classify.get(itemGuid)
        if itemInfo and itemInfo.type == "gold" then
            itemEntity.Vars.SmartBags_Kept = nil
            Sort.add(charGuid, itemGuid)
        end
    end
end

function Sort.now(charGuid)
    local count = 0
    if #bagsOf(charGuid) == 0 then return 0 end
    local queue = Sort.queue[charGuid] or {}
    Sort.queue[charGuid] = queue
    for _, itemGuid in ipairs(Sort.loose(charGuid)) do
        queue[itemGuid] = "force"
        count = count + 1
    end
    -- stuff already in a sorting bag gets checked again: it moves if another bag wins it now,
    -- and comes back out if no bag takes it anymore. Bags that are off or have no rules are
    -- hand-packed, those stay as they are
    for _, bagInfo in ipairs(bagsOf(charGuid)) do
        for _, itemGuid in ipairs(Sort.itemsIn(bagInfo.id)) do
            if not queue[itemGuid] then
                queue[itemGuid] = bagInfo.id
                count = count + 1
            end
        end
    end
    if count > 0 then
        Sort.tally[charGuid] = Sort.tally[charGuid] or { total = 0, bags = {} }
        Sort.tally[charGuid].loud = true
        Sort.arm(charGuid, 0)
    end
    return count
end

-- "other" is set when a higher bag would grab it first
function Sort.preview(charGuid, bagId, draft)
    local others = {}
    for _, bagInfo in ipairs(bagsOf(charGuid)) do
        if bagInfo.id ~= bagId then others[#others + 1] = bagInfo end
    end
    local thisBag = { id = bagId, d = draft }
    local items, rest = {}, {}
    -- loose stuff first, then what's in the other bags and would come over
    local candidates = {}
    for _, itemGuid in ipairs(Sort.loose(charGuid)) do candidates[#candidates + 1] = { itemGuid } end
    for _, bagInfo in ipairs(others) do
        for _, itemGuid in ipairs(Sort.itemsIn(bagInfo.id)) do candidates[#candidates + 1] = { itemGuid, bagInfo.id } end
    end
    for _, entry in ipairs(candidates) do
        if #items >= 60 then break end
        local itemGuid = entry[1]
        local context = Sort.context(itemGuid, charGuid, true, entry[2])
        local picked = context and Sort.pick(context, { thisBag })
        if entry[2] and not picked then context = nil end
        if context and not picked and #rest < 40 then
            -- the rest of the loose items, for "always put here"
            rest[#rest + 1] = { id = itemGuid, tpl = context.f.tpl, name = Classify.name(itemGuid), n = Osi.GetStackAmount(itemGuid) or 1 }
        elseif picked then
            local winner = Sort.pick(context, others)
            local lost = winner and Sort.pick(context, { thisBag, winner }) == winner
            items[#items + 1] = {
                id = itemGuid,
                tpl = context.f.tpl,
                name = Classify.name(itemGuid),
                n = Osi.GetStackAmount(itemGuid) or 1,
                other = lost and winner.d.name or nil,
            }
        end
    end
    return items, rest
end
