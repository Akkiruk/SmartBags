-- Bag Rules items (one per smart bag, they always go back home) and the wares flag
Rules = {
    lending = {},  -- items we're moving for a trade, the bag events leave these alone
    relabel = {},  -- lent ones that need the wares flag back once they land
}

local TPL = Presets.RULES
local making = {}
local dying = {}

function Rules.is(g)
    return g ~= nil and uid(Osi.GetTemplate(g)) == TPL
end

-- The only place the mod deletes anything, and it only ever takes Bag Rules items.
function Rules.zap(g)
    if not g or dying[g] or not Rules.is(g) then return end
    dying[g] = true
    Osi.RequestDelete(g)
end

local function homeOf(g)
    local e = Ext.Entity.Get(g)
    return e and e.Vars.SmartBags_Home, e
end

local function live(bag)
    return bag ~= nil and Sort.known[bag] and Sort.bagData(bag) ~= nil
end

local function seal(g)
    -- 0 is what vanilla uses to block selling (Greevers' CharacterBlockedFromSelling).
    -- It sets it again on every move, so we do too. The template is also a StoryItem, which
    -- is what keeps vanilla quest items off the trade screen, in case this alone doesn't.
    Osi.SetIsTradable(g, 0)
end

local function make(bag)
    if making[bag] then return end
    making[bag] = true
    Osi.TemplateAddTo(TPL, bag, 1, 0)
    -- TemplateAddedTo clears this, the timer is in case that never comes
    Ext.Timer.WaitFor(3000, function() making[bag] = nil end)
end

function Rules.fix(g)
    if dying[g] then return end
    local home, e = homeOf(g)
    if not e then return end
    if not live(home) then
        Rules.zap(g)
        return
    end
    if uid(Osi.GetDirectInventoryOwner(g)) == home then return end
    local top = uid(Osi.GetFirstInventoryOwnerCharacter(g))
    if top and Osi.IsCharacter(top) == 1 and not Sort.party[top] then
        -- sold or handed to an npc: that one goes and the bag gets a fresh one
        Rules.zap(g)
        make(home)
        return
    end
    Osi.ToInventory(g, home, 1, 0, 0)
end

local function later(g)
    -- let the move finish first, and check again for one that's still flying after a throw
    Ext.Timer.WaitFor(200, function() Rules.fix(g) end)
    Ext.Timer.WaitFor(2500, function() Rules.fix(g) end)
end

function Rules.arrived(g, holder)
    local home, e = homeOf(g)
    if not e or dying[g] then return end
    if home == nil and live(holder) then
        making[holder] = nil
        for _, other in ipairs(Sort.itemsIn(holder)) do
            if other ~= g and Rules.is(other) and not dying[other] and homeOf(other) == holder then
                Rules.zap(g)
                return
            end
        end
        e.Vars.SmartBags_Home = holder
        seal(g)
    elseif home == nil then
        -- its bag stopped being smart before it got there
        Rules.zap(g)
    elseif home ~= holder then
        later(g)
    else
        seal(g)
    end
end

function Rules.left(g, holder)
    local home, e = homeOf(g)
    if not e or dying[g] then return end
    if home == nil then
        if not live(holder) then return end
        home = holder
        e.Vars.SmartBags_Home = home
    end
    if holder == home then later(g) end
end

-- Exactly one Bag Rules item per bag. Looks through the characters too, for strays.
function Rules.check(bags, chars)
    local found, seen = {}, {}
    local function look(holder, depth)
        if seen[holder] then return end
        seen[holder] = true
        for _, g in ipairs(Sort.itemsIn(holder)) do
            if Rules.is(g) then
                local home, e = homeOf(g)
                if e and not dying[g] then
                    if home == nil and Sort.known[holder] then
                        home = holder
                        e.Vars.SmartBags_Home = home
                    end
                    if live(home) then
                        local l = found[home] or {}
                        found[home] = l
                        -- keep the one that's already home
                        if uid(Osi.GetDirectInventoryOwner(g)) == home then table.insert(l, 1, g) else l[#l + 1] = g end
                    else
                        Rules.zap(g)
                    end
                end
            elseif depth < 3 then
                local e = Ext.Entity.Get(g)
                if e and e.InventoryOwner then look(g, depth + 1) end
            end
        end
    end
    for _, c in ipairs(chars) do look(c, 1) end
    local mine = {}
    for _, b in ipairs(bags) do
        mine[b] = true
        look(b, 2)
    end

    for home, l in pairs(found) do
        if mine[home] then
            for i = 2, #l do Rules.zap(l[i]) end
        end
        if uid(Osi.GetDirectInventoryOwner(l[1])) ~= home then Osi.ToInventory(l[1], home, 1, 0, 0) end
        seal(l[1])
    end
    for _, b in ipairs(bags) do
        if not found[b] and live(b) then make(b) end
    end
end

function Rules.checkAll(chars)
    local bags = {}
    for g in pairs(Sort.known) do
        if live(g) then bags[#bags + 1] = g end
    end
    Rules.check(bags, chars)
end

-- Wares: ServerItem.DontAddToHotbar is the flag Sell All Wares looks at. There's no Osiris call for it.
-- SmartBags_Ware marks the ones we set, so turning a bag back off never clears the player's own.
-- same guess VolitionCabinet makes: lots of quest items aren't story items
local function questy(g)
    if Classify.quest(g, Classify.get(g)) then return true end
    local s = ((Osi.GetStatString(g) or "") .. " " .. (Osi.GetTemplate(g) or "")):lower()
    return s:find("quest", 1, true) ~= nil
end

function Rules.ware(g, on)
    local e = Ext.Entity.Get(g)
    local si = e and e.ServerItem
    if not si then return end
    if on then
        if Osi.IsContainer(g) == 1 or Classify.holds(e) or Rules.is(g) or questy(g) then return end
        if si.DontAddToHotbar and not e.Vars.SmartBags_Ware then return end
        si.DontAddToHotbar = true
        e.Vars.SmartBags_Ware = true
    elseif e.Vars.SmartBags_Ware then
        si.DontAddToHotbar = false
        e.Vars.SmartBags_Ware = nil
    end
end

-- any move between inventories clears DontAddToHotbar, so lent wares get it back on arrival
-- wares on exactly when it sits in a wares bag. Run after a move has fully landed, the
-- left-a-bag and got-into-a-bag events don't always come in the same order
function Rules.sync(g)
    if Rules.lending[g] or not Ext.Entity.Get(g) then return end
    local bag = uid(Osi.GetDirectInventoryOwner(g))
    local d = bag and Sort.known[bag] and Sort.bagData(bag)
    Rules.ware(g, d and d.wares == true)
end

function Rules.mark(g)
    local e = Ext.Entity.Get(g)
    if e and e.ServerItem then e.ServerItem.DontAddToHotbar = true end
end

function Rules.wareBag(bag, on)
    for _, g in ipairs(Sort.itemsIn(bag)) do Rules.ware(g, on) end
end

-- Nobody knows yet if Sell All Wares looks inside bags, so for a trade the wares come out
-- into the main inventory and go back afterwards. The list sits on the character, so a
-- reload in the middle of a trade still puts everything back.
function Rules.lend(char)
    if not Sort.setting("enabled") or not Sort.setting("wares_lend") then return end
    local e = Ext.Entity.Get(char)
    if not e or e.Vars.SmartBags_Lent then return end
    -- a lent stack could merge into a loose one of the same kind, so those stay in the bag
    local loose = {}
    for _, g in ipairs(Sort.loose(char)) do loose[uid(Osi.GetTemplate(g)) or ""] = true end
    local lent, n = {}, 0
    for _, b in ipairs(Sort.allBags(char)) do
        if b.d.wares then
            for _, g in ipairs(Sort.itemsIn(b.id)) do
                local ie = Ext.Entity.Get(g)
                if ie and ie.ServerItem and ie.ServerItem.DontAddToHotbar and Osi.IsContainer(g) ~= 1 and not Classify.holds(ie) and not Rules.is(g)
                    and not loose[uid(Osi.GetTemplate(g)) or ""] then
                    lent[g] = b.id
                    n = n + 1
                end
            end
        end
    end
    if n == 0 then return end
    e.Vars.SmartBags_Lent = lent
    for g in pairs(lent) do
        Rules.lending[g] = true
        Rules.relabel[g] = true
        Osi.ToInventory(g, char, Osi.GetStackAmount(g) or 1, 0, 0)
    end
    Osi.ShowNotification(char, n == 1 and LC(char, "Moved %d ware out of your bags for trading, whatever you don't sell goes back after.", n)
        or LC(char, "Moved %d wares out of your bags for trading, whatever you don't sell goes back after.", n))
end

function Rules.giveBack(char)
    local e = Ext.Entity.Get(char)
    local lent = e and e.Vars.SmartBags_Lent
    if not lent then return end
    e.Vars.SmartBags_Lent = nil
    for g, bag in pairs(lent) do
        -- sold ones belong to the trader now, and a stack that merged into another one is just gone
        if Ext.Entity.Get(g) and Sort.carrier(g) == char then
            -- the bag may have stopped being wares (or smart) while these were out
            local d = Sort.known[bag] and Sort.bagData(bag)
            if not (d and d.wares) then Rules.ware(g, false) end
            Rules.relabel[g] = (d and d.wares) or nil
            if Sort.carrier(bag) == char and uid(Osi.GetDirectInventoryOwner(g)) ~= bag and Osi.IsEquipped(g) ~= 1 then
                Rules.lending[g] = true
                Osi.ToInventory(g, bag, Osi.GetStackAmount(g) or 1, 0, 0)
            end
        end
    end
    Ext.Timer.WaitFor(1500, function()
        for g in pairs(lent) do Rules.lending[g], Rules.relabel[g] = nil, nil end
    end)
end

function Rules.reset()
    Rules.lending, Rules.relabel, making, dying = {}, {}, {}, {}
end
