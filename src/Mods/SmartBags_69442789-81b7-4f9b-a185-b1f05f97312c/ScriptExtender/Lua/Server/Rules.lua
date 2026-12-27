-- Bag Rules items (one per smart bag, they always go back home) and the wares flag
Rules = {
    lending = {},  -- items we're moving for a trade, the bag events leave these alone
    relabel = {},  -- lent ones that need the wares flag back once they land
    goldMoves = {},  -- characters whose gold is coming out of a bag right now
}

local TPL = Presets.RULES
local making = {}
local dying = {}

function Rules.is(itemGuid)
    return itemGuid ~= nil and uid(Osi.GetTemplate(itemGuid)) == TPL
end

-- The only place the mod deletes anything, and it only ever takes Bag Rules items.
function Rules.zap(itemGuid)
    if not itemGuid or dying[itemGuid] or not Rules.is(itemGuid) then return end
    dying[itemGuid] = true
    Osi.RequestDelete(itemGuid)
end

local function homeOf(itemGuid)
    local itemEntity = Ext.Entity.Get(itemGuid)
    return itemEntity and itemEntity.Vars.SmartBags_Home, itemEntity
end

local function isLive(bagGuid)
    return bagGuid ~= nil and Sort.known[bagGuid] and Sort.bagData(bagGuid) ~= nil
end

local function blockSale(itemGuid)
    -- 0 is what vanilla uses to block selling (Greevers' CharacterBlockedFromSelling).
    -- It sets it again on every move, so we do too. The template is also a StoryItem, which
    -- is what keeps vanilla quest items off the trade screen, in case this alone doesn't.
    Osi.SetIsTradable(itemGuid, 0)
end

local function makeRules(bagGuid)
    if making[bagGuid] then return end
    making[bagGuid] = true
    Osi.TemplateAddTo(TPL, bagGuid, 1, 0)
    -- TemplateAddedTo clears this, the timer is in case that never comes
    Ext.Timer.WaitFor(3000, function() making[bagGuid] = nil end)
end

function Rules.fix(itemGuid)
    if dying[itemGuid] then return end
    local homeGuid, itemEntity = homeOf(itemGuid)
    if not itemEntity then return end
    if not isLive(homeGuid) then
        Rules.zap(itemGuid)
        return
    end
    if uid(Osi.GetDirectInventoryOwner(itemGuid)) == homeGuid then return end
    local holder = uid(Osi.GetFirstInventoryOwnerCharacter(itemGuid))
    if holder and Osi.IsCharacter(holder) == 1 and not Sort.party[holder] then
        -- sold or handed to an npc: that one goes and the bag gets a fresh one
        Rules.zap(itemGuid)
        makeRules(homeGuid)
        return
    end
    Osi.ToInventory(itemGuid, homeGuid, 1, 0, 0)
end

local function fixLater(itemGuid)
    -- let the move finish first, and check again for one that's still flying after a throw
    Ext.Timer.WaitFor(200, function() Rules.fix(itemGuid) end)
    Ext.Timer.WaitFor(2500, function() Rules.fix(itemGuid) end)
end

function Rules.arrived(itemGuid, holder)
    local homeGuid, itemEntity = homeOf(itemGuid)
    if not itemEntity or dying[itemGuid] then return end
    if homeGuid == nil and isLive(holder) then
        making[holder] = nil
        for _, otherGuid in ipairs(Sort.itemsIn(holder)) do
            if otherGuid ~= itemGuid and Rules.is(otherGuid) and not dying[otherGuid] and homeOf(otherGuid) == holder then
                Rules.zap(itemGuid)
                return
            end
        end
        itemEntity.Vars.SmartBags_Home = holder
        blockSale(itemGuid)
    elseif homeGuid == nil then
        -- its bag stopped being smart before it got there
        Rules.zap(itemGuid)
    elseif homeGuid ~= holder then
        fixLater(itemGuid)
    else
        blockSale(itemGuid)
    end
end

function Rules.left(itemGuid, holder)
    local homeGuid, itemEntity = homeOf(itemGuid)
    if not itemEntity or dying[itemGuid] then return end
    if homeGuid == nil then
        if not isLive(holder) then return end
        homeGuid = holder
        itemEntity.Vars.SmartBags_Home = homeGuid
    end
    if holder == homeGuid then fixLater(itemGuid) end
end

-- Exactly one Bag Rules item per bag. Looks through the characters too, for strays.
function Rules.check(bags, chars)
    local found, seen = {}, {}
    local function lookIn(holder, depth)
        if seen[holder] then return end
        seen[holder] = true
        for _, itemGuid in ipairs(Sort.itemsIn(holder)) do
            if Rules.is(itemGuid) then
                local homeGuid, itemEntity = homeOf(itemGuid)
                if itemEntity and not dying[itemGuid] then
                    if homeGuid == nil and Sort.known[holder] then
                        homeGuid = holder
                        itemEntity.Vars.SmartBags_Home = homeGuid
                    end
                    if isLive(homeGuid) then
                        local rulesItems = found[homeGuid] or {}
                        found[homeGuid] = rulesItems
                        -- keep the one that's already home
                        if uid(Osi.GetDirectInventoryOwner(itemGuid)) == homeGuid then table.insert(rulesItems, 1, itemGuid) else rulesItems[#rulesItems + 1] = itemGuid end
                    else
                        Rules.zap(itemGuid)
                    end
                end
            elseif depth < 3 then
                local itemEntity = Ext.Entity.Get(itemGuid)
                if itemEntity and itemEntity.InventoryOwner then lookIn(itemGuid, depth + 1) end
            end
        end
    end
    for _, charGuid in ipairs(chars) do lookIn(charGuid, 1) end
    local checked = {}
    for _, bagGuid in ipairs(bags) do
        checked[bagGuid] = true
        lookIn(bagGuid, 2)
    end

    for homeGuid, rulesItems in pairs(found) do
        if checked[homeGuid] then
            for i = 2, #rulesItems do Rules.zap(rulesItems[i]) end
        end
        if uid(Osi.GetDirectInventoryOwner(rulesItems[1])) ~= homeGuid then Osi.ToInventory(rulesItems[1], homeGuid, 1, 0, 0) end
        blockSale(rulesItems[1])
    end
    for _, bagGuid in ipairs(bags) do
        if not found[bagGuid] and isLive(bagGuid) then makeRules(bagGuid) end
    end
end

function Rules.checkAll(chars)
    local bags = {}
    for bagGuid in pairs(Sort.known) do
        if isLive(bagGuid) then bags[#bags + 1] = bagGuid end
    end
    Rules.check(bags, chars)
end

-- Wares: ServerItem.DontAddToHotbar is the flag Sell All Wares looks at. There's no Osiris call for it.
-- SmartBags_Ware marks the ones we set, so turning a bag back off never clears the player's own.
-- same guess VolitionCabinet makes: lots of quest items aren't story items
local function isQuesty(itemGuid)
    if Classify.quest(itemGuid, Classify.get(itemGuid)) then return true end
    local idText = ((Osi.GetStatString(itemGuid) or "") .. " " .. (Osi.GetTemplate(itemGuid) or "")):lower()
    return idText:find("quest", 1, true) ~= nil
end

function Rules.ware(itemGuid, turnOn)
    local itemEntity = Ext.Entity.Get(itemGuid)
    local serverItem = itemEntity and itemEntity.ServerItem
    if not serverItem then return end
    -- nobody wants to sell their gold
    if turnOn and Classify.get(itemGuid).type == "gold" then turnOn = false end
    if turnOn then
        if Osi.IsContainer(itemGuid) == 1 or Classify.holds(itemEntity) or Rules.is(itemGuid) or isQuesty(itemGuid) then return end
        if serverItem.DontAddToHotbar and not itemEntity.Vars.SmartBags_Ware then return end
        serverItem.DontAddToHotbar = true
        itemEntity.Vars.SmartBags_Ware = true
    elseif itemEntity.Vars.SmartBags_Ware then
        serverItem.DontAddToHotbar = false
        itemEntity.Vars.SmartBags_Ware = nil
    end
end

-- any move between inventories clears DontAddToHotbar, so lent wares get it back on arrival
-- wares on exactly when it sits in a wares bag. Run after a move has fully landed, the
-- left-a-bag and got-into-a-bag events don't always come in the same order
function Rules.sync(itemGuid)
    if Rules.lending[itemGuid] or not Ext.Entity.Get(itemGuid) then return end
    local bagGuid = uid(Osi.GetDirectInventoryOwner(itemGuid))
    local bagData = bagGuid and Sort.known[bagGuid] and Sort.bagData(bagGuid)
    Rules.ware(itemGuid, bagData and bagData.wares == true)
end

function Rules.mark(itemGuid)
    local itemEntity = Ext.Entity.Get(itemGuid)
    if itemEntity and itemEntity.ServerItem then itemEntity.ServerItem.DontAddToHotbar = true end
end

function Rules.wareBag(bagGuid, turnOn)
    for _, itemGuid in ipairs(Sort.itemsIn(bagGuid)) do Rules.ware(itemGuid, turnOn) end
end

-- Nobody knows yet if Sell All Wares looks inside bags, so for a trade the wares come out
-- into the main inventory and go back afterwards. The list sits on the character, so a
-- reload in the middle of a trade still puts everything back.
function Rules.lend(charGuid)
    if not Sort.setting("enabled") or not Sort.setting("wares_lend") then return end
    local charEntity = Ext.Entity.Get(charGuid)
    if not charEntity or charEntity.Vars.SmartBags_Lent then return end
    -- a lent stack could merge into a loose one of the same kind, so those stay in the bag
    local loose = {}
    for _, itemGuid in ipairs(Sort.loose(charGuid)) do loose[uid(Osi.GetTemplate(itemGuid)) or ""] = true end
    local lent, count = {}, 0
    for _, bagInfo in ipairs(Sort.allBags(charGuid)) do
        if bagInfo.d.wares then
            for _, itemGuid in ipairs(Sort.itemsIn(bagInfo.id)) do
                local itemEntity = Ext.Entity.Get(itemGuid)
                if itemEntity and itemEntity.ServerItem and itemEntity.ServerItem.DontAddToHotbar and Osi.IsContainer(itemGuid) ~= 1 and not Classify.holds(itemEntity) and not Rules.is(itemGuid)
                    and not loose[uid(Osi.GetTemplate(itemGuid)) or ""] then
                    lent[itemGuid] = bagInfo.id
                    count = count + 1
                end
            end
        end
    end
    if count == 0 then return end
    charEntity.Vars.SmartBags_Lent = lent
    for itemGuid in pairs(lent) do
        Rules.lending[itemGuid] = true
        Rules.relabel[itemGuid] = true
        Osi.ToInventory(itemGuid, charGuid, Osi.GetStackAmount(itemGuid) or 1, 0, 0)
    end
    Osi.ShowNotification(charGuid, count == 1 and LC(charGuid, "Moved %d ware out of your bags for trading, whatever you don't sell goes back after.", count)
        or LC(charGuid, "Moved %d wares out of your bags for trading, whatever you don't sell goes back after.", count))
end

function Rules.giveBack(charGuid)
    local charEntity = Ext.Entity.Get(charGuid)
    local lent = charEntity and charEntity.Vars.SmartBags_Lent
    if not lent then return end
    charEntity.Vars.SmartBags_Lent = nil
    for itemGuid, bagGuid in pairs(lent) do
        -- sold ones belong to the trader now, and a stack that merged into another one is just gone
        if Ext.Entity.Get(itemGuid) and Sort.carrier(itemGuid) == charGuid then
            -- the bag may have stopped being wares (or smart) while these were out
            local bagData = Sort.known[bagGuid] and Sort.bagData(bagGuid)
            if not (bagData and bagData.wares) then Rules.ware(itemGuid, false) end
            Rules.relabel[itemGuid] = (bagData and bagData.wares) or nil
            if Sort.carrier(bagGuid) == charGuid and uid(Osi.GetDirectInventoryOwner(itemGuid)) ~= bagGuid and Osi.IsEquipped(itemGuid) ~= 1 then
                Rules.lending[itemGuid] = true
                Osi.ToInventory(itemGuid, bagGuid, Osi.GetStackAmount(itemGuid) or 1, 0, 0)
            end
        end
    end
    Ext.Timer.WaitFor(1500, function()
        for itemGuid in pairs(lent) do Rules.lending[itemGuid], Rules.relabel[itemGuid] = nil, nil end
    end)
end

-- Balance Offer only uses gold that's loose, so the gold in a bag comes out for the trade too
function Rules.lendGold(charGuid)
    local charEntity = Ext.Entity.Get(charGuid)
    if not Sort.setting("enabled") or not charEntity or charEntity.Vars.SmartBags_LentGold then return end
    local lent
    for _, bagInfo in ipairs(Sort.allBags(charGuid)) do
        for _, itemGuid in ipairs(Sort.itemsIn(bagInfo.id)) do
            if uid(Osi.GetTemplate(itemGuid)) == Classify.GOLD then
                local count = Osi.GetStackAmount(itemGuid) or 1
                lent = lent or {}
                lent[bagInfo.id] = (lent[bagInfo.id] or 0) + count
                Rules.lending[itemGuid] = true
                -- it melts into gold that's already loose, and then the events name that stack
                Rules.goldMoves[charGuid] = true
                Osi.ToInventory(itemGuid, charGuid, count, 0, 0)
            end
        end
    end
    if not lent then return end
    charEntity.Vars.SmartBags_LentGold = lent
    Ext.Timer.WaitFor(1000, function() Rules.goldMoves[charGuid] = nil end)
end

function Rules.goldBack(charGuid)
    local charEntity = Ext.Entity.Get(charGuid)
    local lent = charEntity and charEntity.Vars.SmartBags_LentGold
    if not lent then return end
    charEntity.Vars.SmartBags_LentGold = nil
    local stacks = {}
    for _, itemGuid in ipairs(Sort.loose(charGuid)) do
        if uid(Osi.GetTemplate(itemGuid)) == Classify.GOLD then
            Rules.lending[itemGuid] = nil
            stacks[#stacks + 1] = { id = itemGuid, left = Osi.GetStackAmount(itemGuid) or 1 }
        end
    end
    for bagGuid, count in pairs(lent) do
        for _, stack in ipairs(Sort.known[bagGuid] and Sort.carrier(bagGuid) == charGuid and stacks or {}) do
            local amount = math.min(count, stack.left)
            if amount > 0 then
                Osi.ToInventory(stack.id, bagGuid, amount, 0, 0)
                count, stack.left = count - amount, stack.left - amount
            end
        end
    end
end

function Rules.reset()
    Rules.lending, Rules.relabel, Rules.goldMoves, making, dying = {}, {}, {}, {}, {}
end
