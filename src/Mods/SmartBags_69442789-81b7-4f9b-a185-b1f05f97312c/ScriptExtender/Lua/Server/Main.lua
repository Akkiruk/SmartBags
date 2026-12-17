local COMPAT = "d73e4da7-cc27-4ad1-82ce-667ff31e6184"
local MCM_ID = "755a8a72-407f-4f0d-9a33-274ac0f0b53d"

local serial = 0
local loaded = false
local compat = false

local function saveReg()
    local bags = {}
    for g in pairs(Sort.known) do bags[g] = true end
    Ext.Vars.GetModVariables(ModuleUUID).SmartBags = { bags = bags, serial = serial, settings = Sort.settings, mine = Sort.mine }
end

local function loadReg()
    local r = Ext.Vars.GetModVariables(ModuleUUID).SmartBags or {}
    Sort.known = {}
    for g in pairs(r.bags or {}) do Sort.known[g] = true end
    serial = tonumber(r.serial) or 0
    Sort.settings = type(r.settings) == "table" and r.settings or {}
    -- presets people saved from their own bags, shared by everyone in this save
    Sort.mine = type(r.mine) == "table" and r.mine or {}
end

local MAX_MINE = 30

local function mineById(id)
    for _, p in ipairs(Sort.mine or {}) do
        if p.id == id then return p end
    end
end

local function refreshParty()
    Sort.party = {}
    for _, row in pairs(Osi.DB_PartyMembers:Get(nil) or {}) do
        local c = uid(row[1])
        if c and Osi.IsSummon(c) ~= 1 then Sort.party[c] = true end
    end
    Sort.dirty()
end

local function isAvatar(char)
    return #(Osi.DB_Avatars:Get(char) or {}) > 0
end

-- A story name only gets its text on the host. Everyone else gets the handle and shows
-- "Not Found", so the host sends the text along.
local function nameList()
    local list = {}
    for g in pairs(Sort.known) do
        local e = Ext.Entity.Get(g)
        local h = e and e.DisplayName and e.DisplayName.Name.Handle.Handle
        if h and h:find("^ResStr_") then list[h] = Osi.ResolveTranslatedString(h) end
    end
    return list
end

local pushing = false
local function pushNames()
    if pushing then return end
    pushing = true
    -- a few renames in a row go out as one message
    Ext.Timer.WaitFor(300, function()
        pushing = false
        Net.Names:Broadcast(nameList())
    end)
end

-- The game doesn't save story display names, so these go back on at every load.
-- A bag with no data isn't dropped from the registry here, Vars might just not be ready yet.
local function renameAll()
    for g in pairs(Sort.known) do
        local d = Sort.bagData(g)
        if d then Osi.SetStoryDisplayName(g, d.name) end
    end
    pushNames()
end

-- Bags that weren't loaded yet at the rename above (Vars late, sitting in camp) end up with the
-- plain "Pouch" name. Their own name is still in their data, so put it back whenever we see one.
local function fixName(g)
    local d = Sort.bagData(g)
    local h = d and d.name and Osi.GetDisplayName(g)
    if not h or Osi.ResolveTranslatedString(h) == d.name then return false end
    Osi.SetStoryDisplayName(g, d.name)
    return true
end

-- resend: in co-op the other players can keep "Pouch" even when the host's bag is fine,
-- so send the name over again
local function fixNames(resend)
    local fixed = false
    for g in pairs(Sort.known) do
        if fixName(g) then
            fixed = true
        elseif resend then
            local e = Ext.Entity.Get(g)
            if e and e.DisplayName then e:Replicate("DisplayName") end
        end
    end
    if fixed then pushNames() end
end

local function say(char, text)
    Osi.ShowNotification(char, text)
    local user = Osi.GetReservedUserID(char)
    if user then Net.Toast:SendToClient({ char = char, text = text }, user) end
end

local function setBag(bag, d)
    local e = Ext.Entity.Get(bag)
    if not e then
        Ext.Utils.PrintWarning("[SmartBags] bag " .. bag .. " never showed up, left it as a plain bag")
        return false
    end
    e.Vars.SmartBags_Bag = d
    Osi.SetStoryDisplayName(bag, d.name)
    Sort.known[bag] = true
    saveReg()
    Sort.dirty()
    pushNames()
    return true
end

-- bags spawned but not set up yet, so quick casts can't get past the cap
local making = {}

local function bagCount(char)
    return #Sort.allBags(char) + (making[char] or 0)
end

-- preset is a preset id, or a whole bag setup when copying one. tpl overrides the look.
local function newBag(char, styleId, preset, name, native, tpl)
    local p = type(preset) == "table" and preset or Presets.byId[preset] or mineById(preset) or Presets.byId.empty
    tpl = tpl or (Presets.styleById[styleId] or Presets.styles[1]).tpl
    if native and p.native then tpl = Presets.native[p.native].tpl end
    local bag = uid(Osi.CreateAtObject(tpl, char, 0, 0, "", 1))
    if not bag then return nil end
    -- straight into the inventory, so even a bag that never gets set up isn't left on the floor
    Osi.ToInventory(bag, char, 1, 0, 0)
    making[char] = (making[char] or 0) + 1

    serial = serial + 1
    -- a built-in preset's name is English, the bag gets it in its owner's language once
    if not name then name = Presets.byId[p.id] == p and LC(char, p.name) or p.name end
    local d = Presets.clean({ name = name, prio = p.prio, wares = p.wares, special = p.special,
        rules = Presets.copy(p.rules), block = Presets.copy(p.block or {}),
        take = Presets.copy(p.take or {}), skip = Presets.copy(p.skip or {}) })
    d.n = serial

    local function finish()
        making[char] = math.max(0, (making[char] or 1) - 1)
        if setBag(bag, d) then Rules.check({ bag }, {}) end
    end
    if Ext.Entity.Get(bag) then
        finish()
    else
        Ext.Timer.WaitFor(200, finish)
    end
    return bag
end

local function giveStarter(char)
    if not Sort.setting("enabled") or not Sort.setting("starter_bags") then return end
    if not Sort.party[char] then return end
    if not Sort.setting("starter_companions") and not isAvatar(char) then return end
    local e = Ext.Entity.Get(char)
    if not e or e.Vars.SmartBags_Starter then return end
    e.Vars.SmartBags_Starter = true
    for _, s in ipairs(Presets.starter) do newBag(char, s.style, s.preset, nil, s.native) end
    say(char, LC(char, "Smart Bags gave %s %d bags. Use the Bag Rules inside one to change what it grabs.",
        Classify.name(char), #Presets.starter))
end

-- AddSpell sticks in the save, so this only does anything once per character
local function grant(char)
    for _, s in ipairs({ SPELLS.sort, SPELLS.summon }) do
        if Osi.HasSpell(char, s) ~= 1 then Osi.AddSpell(char, s, 0, 0) end
    end
end

-- the root template: a vanilla keychain placed in a level has its own local one
local function tplOf(g)
    local t = uid(Osi.GetTemplate(g))
    if t then return t end
    local e = Ext.Entity.Get(g)
    return e and e.ServerItem and e.ServerItem.Template and e.ServerItem.Template.Id
end

local function canSmart(g, char)
    if Sort.known[g] or Osi.IsItem(g) ~= 1 then return false end
    local e = Ext.Entity.Get(g)
    if not e or not e.InventoryOwner or Osi.IsStoryItem(g) == 1 then return false end
    local tpl = tplOf(g)
    if not tpl or Presets.noSmart[tpl] then return false end
    local ok, auto = pcall(function() return Ext.Template.GetTemplate(tpl).ContainerAutoAddOnPickup end)
    if ok and auto == true then return false end
    return Sort.carrier(g) == char
end

-- Plain containers this character carries, for "Make smart"
local function plainBags(char)
    local out = {}
    local function walk(holder, depth)
        for _, g in ipairs(Sort.itemsIn(holder)) do
            if canSmart(g, char) then out[#out + 1] = { id = g, name = Classify.name(g) } end
            local e = Ext.Entity.Get(g)
            if depth < 3 and e and e.InventoryOwner then walk(g, depth + 1) end
        end
    end
    walk(char, 1)
    return out
end

local function keptItems(char)
    local out = {}
    for _, g in ipairs(Sort.loose(char)) do
        local e = Ext.Entity.Get(g)
        if e and e.Vars.SmartBags_Kept then out[#out + 1] = e end
    end
    return out
end

local function userOf(peer)
    -- peer id to user id, same as MCM does it
    return peer - peer % 65536 + 1
end

local function isHost(user)
    local host = Osi.GetHostCharacter()
    return host ~= nil and Osi.GetReservedUserID(host) == user
end

local function open(char, bag, list)
    local user = Osi.GetReservedUserID(char)
    if user then Net.Opened:SendToClient({ char = char, bag = bag, list = list, open = true }, user) end
end

local function canEdit(user, char)
    if not char or not Sort.party[char] then return false end
    return isHost(user) or Osi.GetReservedUserID(char) == user
end

-- bags left in the camp chest belong to that chest's player
local function canEditChest(user, chest)
    local owner = chest and Camp.chests()[chest]
    return owner ~= nil and (owner == user or isHost(user))
end

local function bagFor(user, bag)
    bag = uid(bag)
    if not bag or not Sort.known[bag] then return nil, LU(user, "not a smart bag") end
    local char = Sort.carrier(bag)
    if not char then
        local chest = Camp.chestOf(bag)
        if canEditChest(user, chest) then return bag, chest end
    end
    if not canEdit(user, char) then return nil, LU(user, "that bag isn't on one of your characters") end
    return bag, char
end

local function handle(ch, fn)
    ch:SetRequestHandler(function(data, peer)
        local user = userOf(peer)
        local ok, res = pcall(fn, type(data) == "table" and data or {}, user)
        if not ok then
            Ext.Utils.PrintWarning("[SmartBags] " .. tostring(res))
            return { error = LU(user, "something went wrong, check the SE console") }
        end
        return res
    end)
end

-- a player who joins after the load asks for them
handle(Net.Names, function(data, user)
    if data.mute ~= nil then Sort.muted[user] = data.mute == true end
    fixNames(true)
    return nameList()
end)

handle(Net.List, function(data, user)
    if data.mute ~= nil then Sort.muted[user] = data.mute == true end
    fixNames(true)
    -- plain and kept only show for the picked character, and they're the slow part
    local want = uid(data.char) or uid(Osi.GetCurrentCharacter(user))
    local chars = {}
    local list = {}
    for c in pairs(Sort.party) do list[#list + 1] = c end
    table.sort(list)
    for _, c in ipairs(list) do
        if canEdit(user, c) then
            local bags = {}
            for _, b in ipairs(Sort.allBags(c)) do
                local n = 0
                for _, g in ipairs(Sort.itemsIn(b.id)) do
                    if not Rules.is(g) then n = n + 1 end
                end
                bags[#bags + 1] = { id = b.id, data = b.d, count = n, native = Presets.nativeByTpl[tplOf(b.id) or ""] }
            end
            chars[#chars + 1] = {
                id = c,
                name = Classify.name(c),
                mine = Osi.GetReservedUserID(c) == user,
                bags = bags,
                plain = c == want and plainBags(c) or nil,
                kept = c == want and Sort.setting("keep_taken_out") and #keptItems(c) or nil,
            }
        end
    end
    -- camp chests with smart bags in them show up as one more "character"
    local chests = {}
    for chest, owner in pairs(Camp.chests()) do
        if canEditChest(user, chest) then chests[#chests + 1] = chest end
    end
    table.sort(chests)
    for _, chest in ipairs(chests) do
        local bags = {}
        for _, b in ipairs(Sort.allBags(chest)) do
            local n = 0
            for _, g in ipairs(Sort.itemsIn(b.id)) do
                if not Rules.is(g) then n = n + 1 end
            end
            bags[#bags + 1] = { id = b.id, data = b.d, count = n, native = Presets.nativeByTpl[tplOf(b.id) or ""] }
        end
        if #bags > 0 then
            local owner = Camp.chests()[chest]
            local name = LU(user, "Camp chest")
            if owner ~= user then
                local c = Camp.charOf(owner)
                name = c and LU(user, "Camp chest of %s", Classify.name(c)) or name
            end
            chars[#chars + 1] = { id = chest, name = name, mine = owner == user, camp = true, bags = bags }
        end
    end
    local settings = {}
    for k in pairs(Sort.defaults) do settings[k] = Sort.setting(k) end
    return {
        chars = chars,
        mine = Sort.mine,
        current = uid(Osi.GetCurrentCharacter(user)),
        cap = Sort.cap(),
        mcm = MCM ~= nil,
        host = isHost(user),
        settings = settings,
    }
end)

handle(Net.Save, function(data, user)
    local bag, char = bagFor(user, data.bag)
    if not bag then return { error = char } end
    local d = Presets.clean(data.data)
    if not d then return { error = LU(user, "bad bag data") } end
    local old = Sort.bagData(bag)
    d.n = old and old.n or d.n
    setBag(bag, d)
    if d.wares ~= (old and old.wares == true) then Rules.wareBag(bag, d.wares) end
    return { ok = true, data = d }
end)

handle(Net.Preview, function(data, user)
    local bag, char = bagFor(user, data.bag)
    if not bag then return { error = char } end
    local d = Presets.clean(data.data)
    if not d then return { error = LU(user, "bad bag data") } end
    local old = Sort.bagData(bag)
    d.n = old and old.n or 0
    local items, rest = Sort.preview(char, bag, d)
    return { items = items, rest = rest }
end)

local function sortChar(c)
    local bags = {}
    for _, b in ipairs(Sort.allBags(c)) do bags[#bags + 1] = b.id end
    Rules.check(bags, { c })
    -- lent wares are loose right now and have to stay that way until the trade is over
    if Sort.trading[c] then return 0 end
    return Sort.now(c)
end

handle(Net.Sort, function(data, user)
    if not Sort.setting("enabled") then return { error = LU(user, "Smart Bags is switched off in the settings") } end
    local n = 0
    if data.all then
        for c in pairs(Sort.party) do
            if Osi.GetReservedUserID(c) == user then n = n + sortChar(c) end
        end
    else
        local c = uid(data.char) or uid(Osi.GetCurrentCharacter(user))
        if canEditChest(user, c) then
            -- whatever's lying loose in the chest goes through its bags, like anything sent to camp
            local loose = 0
            for _, g in ipairs(Sort.itemsIn(c)) do
                if uid(Osi.GetDirectInventoryOwner(g)) == c and not Sort.known[g] then loose = loose + 1 end
            end
            Camp.all(c, true)
            return { count = loose }
        end
        if not canEdit(user, c) then return { error = LU(user, "not your character") } end
        n = sortChar(c)
    end
    return { count = n }
end)

handle(Net.New, function(data, user)
    local c = uid(data.char) or uid(Osi.GetCurrentCharacter(user))
    if not canEdit(user, c) then return { error = LU(user, "not your character") } end
    if bagCount(c) >= Sort.cap() then
        return { error = LU(user, "%s already carries %d smart bags, that's the limit", Classify.name(c), Sort.cap()) }
    end
    local name = type(data.name) == "string" and data.name:sub(1, 64) or nil
    if not name and Presets.byId[data.preset] then name = LU(user, Presets.byId[data.preset].name) end
    local bag = newBag(c, data.style, data.preset, name, data.native == true)
    if not bag then return { error = LU(user, "couldn't spawn the bag") } end
    return { bag = bag }
end)

-- the game's own pickup filter comes with the template, so switching it means a new bag
-- that gets the old one's setup and everything inside
local function swapBag(old, new, d, holder)
    local nd, ne = Sort.bagData(new)
    if not nd then return end
    nd.n, nd.on = d.n, d.on
    ne.Vars.SmartBags_Bag = nd
    local function empty()
        for _, it in ipairs(Sort.itemsIn(old)) do
            local e = Ext.Entity.Get(it)
            if Rules.is(it) then
                Rules.zap(it)
            elseif e then
                Sort.ejected[it] = true
                Ext.Timer.WaitFor(1500, function() Sort.ejected[it] = nil end)
                -- the move drops the player's own wares mark, AddedTo puts it back
                if e.ServerItem and e.ServerItem.DontAddToHotbar and not e.Vars.SmartBags_Ware then e.Vars.SmartBags_Marked = true end
                -- a pouch can't hold the rest, that goes loose
                local to = Sort.fits({ id = new }, { item = it }) and new or Sort.carrier(new) or holder
                Osi.ToInventory(it, to, Osi.GetStackAmount(it) or 1, 0, 0)
            end
        end
    end
    empty()
    Ext.Entity.Get(old).Vars.SmartBags_Bag = nil
    Sort.known[old] = nil
    saveReg()
    Sort.dirty()
    if holder ~= Sort.carrier(new) then Osi.ToInventory(new, holder, 1, 0, 0) end
    -- now and then a stack doesn't move the first time
    local tries = 0
    local function done()
        if not Ext.Entity.Get(old) then return end
        if #Sort.itemsIn(old) == 0 then return Osi.RequestDelete(old) end
        tries = tries + 1
        if tries > 3 then
            local ok, plain = pcall(function()
                return Ext.Loca.GetTranslatedString(Ext.Template.GetTemplate(tplOf(old)).DisplayName.Handle.Handle)
            end)
            if ok and plain and plain ~= "" then Osi.SetStoryDisplayName(old, plain) end
            return
        end
        empty()
        Ext.Timer.WaitFor(1000, done)
    end
    Ext.Timer.WaitFor(1000, done)
end

-- copy a bag to someone else, or keep its setup as a preset
handle(Net.Share, function(data, user)
    if data.op == "unpreset" then
        for i, p in ipairs(Sort.mine) do
            if p.id == data.id then
                table.remove(Sort.mine, i)
                saveReg()
                return { ok = true, text = LU(user, "Deleted the preset %s", p.name) }
            end
        end
        return { error = LU(user, "that preset is already gone") }
    end
    local bag, char = bagFor(user, data.bag)
    if not bag then return { error = char } end
    local d = Sort.bagData(bag)
    if not d then return { error = LU(user, "not a smart bag") } end

    if data.op == "copy" then
        local to = uid(data.to)
        if not canEdit(user, to) then return { error = LU(user, "not your character") } end
        if bagCount(to) >= Sort.cap() then
            return { error = LU(user, "%s already carries %d smart bags, that's the limit", Classify.name(to), Sort.cap()) }
        end
        if not newBag(to, nil, d, d.name, false, tplOf(bag)) then return { error = LU(user, "couldn't spawn the bag") } end
        return { ok = true, text = LU(user, "Gave %s a copy of %s", Classify.name(to), d.name) }
    end

    if data.op == "native" then
        if Osi.IsCharacter(char) ~= 1 then return { error = LU(user, "take the bag out of the camp chest first") } end
        local kind = Presets.native[data.kind] and data.kind or nil
        if Presets.nativeByTpl[tplOf(bag) or ""] == kind then return { ok = true, bag = bag } end
        local tpl = kind and Presets.native[kind].tpl or Presets.styles[1].tpl
        local holder = uid(Osi.GetDirectInventoryOwner(bag)) or char
        local new = newBag(char, nil, d, d.name, false, tpl)
        if not new then return { error = LU(user, "couldn't spawn the bag") } end
        Ext.Timer.WaitFor(500, function() swapBag(bag, new, d, holder) end)
        return { ok = true, bag = new }
    end

    if data.op == "preset" then
        local name = type(data.name) == "string" and data.name:gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 64) or ""
        if name == "" then name = d.name end
        local p = Presets.clean(d)
        p.name, p.n, p.on, p.id = name, nil, nil, "mine:" .. name
        for i, old in ipairs(Sort.mine) do
            if old.id == p.id then
                Sort.mine[i] = p
                saveReg()
                return { ok = true, text = LU(user, "Updated the preset %s", name) }
            end
        end
        if #Sort.mine >= MAX_MINE then return { error = LU(user, "that's %d saved presets already, delete one first", MAX_MINE) } end
        table.insert(Sort.mine, p)
        saveReg()
        return { ok = true, text = LU(user, "Saved %s as a preset", name) }
    end
    return { error = LU(user, "unknown request") }
end)

handle(Net.Smart, function(data, user)
    local g = uid(data.bag)
    if not g then return { error = LU(user, "no bag") } end
    if data.on then
        local c = Sort.carrier(g)
        if not canEdit(user, c) then return { error = LU(user, "not your character") } end
        if not canSmart(g, c) then return { error = LU(user, "that container can't be a smart bag") } end
        if bagCount(c) >= Sort.cap() then return { error = LU(user, "Too many smart bags on that character") } end
        serial = serial + 1
        local d = Presets.clean({ name = Classify.name(g), prio = 0, rules = {} })
        d.n = serial
        setBag(g, d)
        Rules.check({ g }, {})
        return { ok = true, bag = g }
    end
    local bag, char = bagFor(user, g)
    if not bag then return { error = char } end
    for _, it in ipairs(Sort.itemsIn(bag)) do
        if Rules.is(it) then Rules.zap(it) end
    end
    Rules.wareBag(bag, false)
    Ext.Entity.Get(bag).Vars.SmartBags_Bag = nil
    -- there's no call to clear a story name, so put the template's own name back
    local ok, plain = pcall(function()
        return Ext.Loca.GetTranslatedString(Ext.Template.GetTemplate(tplOf(bag)).DisplayName.Handle.Handle)
    end)
    if ok and type(plain) == "string" and plain ~= "" then
        Osi.SetStoryDisplayName(bag, plain)
        local h = Ext.Entity.Get(bag).DisplayName.Name.Handle.Handle
        if h:find("^ResStr_") then Net.Names:Broadcast({ [h] = plain }) end
    end
    Sort.known[bag] = nil
    saveReg()
    Sort.dirty()
    if not data.delete then return { ok = true } end
    -- everything comes out first, as if taken out by hand, or pickup sorting puts it straight back
    for _, it in ipairs(Sort.itemsIn(bag)) do
        local e = Ext.Entity.Get(it)
        if e then
            e.Vars.SmartBags_Kept = true
            Osi.ToInventory(it, char, Osi.GetStackAmount(it) or 1, 0, 0)
        end
    end
    Ext.Timer.WaitFor(1000, function()
        if not Ext.Entity.Get(bag) then return end
        if #Sort.itemsIn(bag) > 0 then
            if Osi.IsCharacter(char) == 1 then
                Osi.ShowNotification(char, LC(char, "Couldn't empty that bag, it's a normal bag now instead"))
            end
            return
        end
        Osi.RequestDelete(bag)
    end)
    return { ok = true, deleted = true }
end)

handle(Net.Kept, function(data, user)
    local c = uid(data.char) or uid(Osi.GetCurrentCharacter(user))
    if not canEdit(user, c) then return { error = LU(user, "not your character") } end
    local kept = keptItems(c)
    if data.clear then
        for _, e in ipairs(kept) do e.Vars.SmartBags_Kept = nil end
        return { count = 0 }
    end
    return { count = #kept }
end)

handle(Net.Settings, function(data, user)
    if not isHost(user) then return { error = LU(user, "only the host can change settings") } end
    if MCM then return { error = LU(user, "MCM is loaded, change them there") } end
    local s = {}
    for k, def in pairs(Sort.defaults) do
        local v = type(data.settings) == "table" and data.settings[k]
        if type(def) == "boolean" and type(v) == "boolean" then
            s[k] = v
        elseif k == "bag_cap" and tonumber(v) then
            s[k] = math.max(1, math.min(Presets.MAX_CAP, math.floor(tonumber(v))))
        elseif k == "notify" and (v == "Off" or v == "Summary") then
            s[k] = v
        end
    end
    Sort.settings = s
    saveReg()
    return { ok = true }
end)

local function summon(char)
    if not Sort.setting("enabled") then return say(char, LC(char, "Smart Bags is switched off.")) end
    local cap = Sort.cap()
    if bagCount(char) >= cap then
        -- a notification, not a message box: those block the game until someone clicks them away
        say(char, LC(char, "%s already carries %d smart bags, that's the limit. Stop sorting into one in the Smart Bags window or leave one in camp.", Classify.name(char), cap))
        return
    end
    local taken = {}
    for _, b in ipairs(Sort.allBags(char)) do taken[b.d.name] = true end
    local name, i = LC(char, "New Bag"), 1
    while taken[name] do
        i = i + 1
        name = LC(char, "New Bag %d", i)
    end
    if newBag(char, "pouch", "empty", name) then
        say(char, LC(char, "%s added. Use the Bag Rules inside it to set it up.", name))
    end
end

-- bags whose registry entry got lost still have their rules on them
local function findBags()
    local found = false
    local function walk(holder, depth)
        for _, g in ipairs(Sort.itemsIn(holder)) do
            local e = Ext.Entity.Get(g)
            if e and e.InventoryOwner then
                if not Sort.known[g] and e.Vars.SmartBags_Bag then
                    Sort.known[g] = true
                    found = true
                end
                if depth < 3 then walk(g, depth + 1) end
            end
        end
    end
    for c in pairs(Sort.party) do walk(c, 1) end
    for chest in pairs(Camp.chests()) do walk(chest, 1) end
    if found then saveReg() end
end

-- a junk bag nobody touched gets the better rules, a changed one is left alone
local function upgradeJunk()
    local new = Presets.byId.junk
    for g in pairs(Sort.known) do
        local d, e = Sort.bagData(g)
        if d and e and Presets.oldJunk(d) then
            d.rules, d.block = Presets.copy(new.rules), Presets.copy(new.block)
            e.Vars.SmartBags_Bag = d
            Sort.dirty()
        elseif d and e and Presets.oldBlock(d) then
            d.block = Presets.copy(new.block)
            e.Vars.SmartBags_Bag = d
            Sort.dirty()
        end
    end
end

local function started(level)
    -- a trade cut off by a reload never sends TradeEnds
    Sort.trading, Sort.held, Sort.queue, Sort.armed, Sort.tally = {}, {}, {}, {}, {}
    loadReg()
    Camp.reset()
    compat = Ext.Mod.IsModLoaded(COMPAT)
    Classify.reset()
    refreshParty()
    Rules.reset()
    findBags()
    renameAll()
    Ext.Timer.WaitFor(3000, function() fixNames(true) end)
    pcall(upgradeJunk)
    loaded = true
    if not MCM and Ext.Mod.IsModLoaded(MCM_ID) then
        Ext.Utils.PrintWarning("[SmartBags] MCM loads after Smart Bags, so its Smart Bags settings won't apply. Move MCM above it.")
    end
    -- wares lent out for a trade that got cut off by the reload
    for c in pairs(Sort.party) do Rules.giveBack(c) end
    if level:find("^SYS_CC") then return end
    local chars = {}
    for c in pairs(Sort.party) do
        chars[#chars + 1] = c
        grant(c)
        giveStarter(c)
    end
    Rules.checkAll(chars)
    -- in case the game doesn't save the wares flag
    for g in pairs(Sort.known) do
        local d = Sort.bagData(g)
        if d and d.wares then Rules.wareBag(g, true) end
    end
end

Ext.Osiris.RegisterListener("LevelGameplayStarted", 2, "after", function(level, editor) started(level) end)

-- a Lua reset from the console wipes everything above, and no level start follows it
Ext.Events.ResetCompleted:Subscribe(function()
    -- in the main menu there's no story to ask
    local ok, host = pcall(Osi.GetHostCharacter)
    if ok and host then started(Osi.GetRegion(host) or "") end
end)

-- the chest DB is cleared on load and refilled one player at a time, in co-op that can be long
-- after the load when a friend joins late, so drop what we know each time a chest comes in
local chestCheck = false
Ext.Osiris.RegisterListener("UserCampChestChanged", 2, "after", function(user, chest)
    Camp.reset()
    if not loaded or chestCheck then return end
    chestCheck = true
    Ext.Timer.WaitFor(1000, function()
        chestCheck = false
        findBags()
        fixNames(true)
    end)
end)

Ext.Osiris.RegisterListener("CharacterJoinedParty", 1, "after", function(char)
    if not loaded then return end
    Camp.reset()
    refreshParty()
    local c = uid(char)
    if Sort.party[c] then grant(c) end
    giveStarter(c)
end)

Ext.Osiris.RegisterListener("CharacterLeftParty", 1, "after", function(char)
    if loaded then refreshParty() end
end)

-- items that just left a smart bag, in case MovedFromTo doesn't fire for a drag out
local justOut = {}

Ext.Osiris.RegisterListener("AddedTo", 3, "after", function(obj, holder, addType)
    obj, holder = uid(obj), uid(holder)
    if not obj then return end
    -- a plain backpack with smart bags inside changed hands
    if not Sort.known[obj] and Osi.IsContainer(obj) == 1 then Sort.dirty() end
    local chest = holder and Camp.chests()[holder] ~= nil
    if Sort.known[obj] then
        Sort.dirty()
        if fixName(obj) then pushNames() end
        if chest and Sort.setting("enabled") then Camp.all(holder) end
        return
    end
    local out = justOut[obj]
    justOut[obj] = nil
    if Rules.lending[obj] then
        -- a sold one lands on the trader, that one keeps no flag
        if Rules.relabel[obj] and (Sort.party[holder] or Sort.known[holder]) then Rules.mark(obj) end
        return
    end
    if Sort.known[holder] then
        local e = Ext.Entity.Get(obj)
        if e and e.Vars.SmartBags_Marked then
            e.Vars.SmartBags_Marked = nil
            Rules.mark(obj)
        end
        local d = Sort.bagData(holder)
        if d and d.wares then Rules.ware(obj, true) end
        return
    end
    if chest then
        -- taken out of a bag by hand and dropped in the chest, leave it be
        if out then
            local e = Ext.Entity.Get(obj)
            if e then e.Vars.SmartBags_Kept = true end
        elseif Sort.setting("enabled") and Sort.setting("sort_on_pickup") then
            Camp.add(holder, obj)
        end
        return
    end
    if not Sort.party[holder] then return end
    if out then
        local e = Ext.Entity.Get(obj)
        if e then e.Vars.SmartBags_Kept = true end
        return
    end
    if not Sort.setting("enabled") or not Sort.setting("sort_on_pickup") then return end
    if Sort.trading[holder] then
        Sort.held[holder] = Sort.held[holder] or {}
        Sort.held[holder][obj] = true
        return
    end
    if #Sort.bagsOf(holder) > 0 then Sort.add(holder, obj) end
end)

Ext.Osiris.RegisterListener("RemovedFrom", 2, "after", function(obj, holder)
    obj, holder = uid(obj), uid(holder)
    if Sort.known[obj] then Sort.dirty() end
    if Sort.known[holder] and not Rules.lending[obj] and not Rules.is(obj) and not Sort.ejected[obj] then
        justOut[obj] = true
        -- if it went off to a trader or the floor, buying it back later shouldn't count
        Ext.Timer.WaitFor(1000, function() justOut[obj] = nil end)
        Ext.Timer.WaitFor(100, function() Rules.sync(obj) end)
    end
end)

Ext.Osiris.RegisterListener("TemplateAddedTo", 4, "after", function(tpl, obj, holder, addType)
    if uid(tpl) == Presets.RULES then Rules.arrived(uid(obj), uid(holder)) end
end)

Ext.Osiris.RegisterListener("TemplateRemovedFrom", 3, "after", function(tpl, obj, holder)
    if uid(tpl) == Presets.RULES then Rules.left(uid(obj), uid(holder)) end
end)

Ext.Osiris.RegisterListener("MovedFromTo", 4, "after", function(obj, from, to, isTrade)
    obj, from, to = uid(obj), uid(from), uid(to)
    if Rules.lending[obj] or not (Sort.known[from] or Sort.known[to]) then return end
    local e = obj and Ext.Entity.Get(obj)
    if not e then return end
    if Sort.known[from] and Sort.party[to] and not Sort.ejected[obj] then
        -- taken out of a smart bag by hand, leave it loose from now on
        e.Vars.SmartBags_Kept = true
    elseif Sort.known[to] and e.Vars.SmartBags_Kept then
        e.Vars.SmartBags_Kept = nil
    end
end)

Ext.Osiris.RegisterListener("RequestTrade", 4, "after", function(char, trader, mode, filter)
    local c = uid(char)
    if Sort.party[c] then
        Sort.trading[c] = true
        Rules.lend(c)
    end
end)

Ext.Osiris.RegisterListener("TradeEnds", 2, "after", function(char, trader)
    local c = uid(char)
    Sort.trading[c] = nil
    Rules.giveBack(c)
    local held = Sort.held[c]
    Sort.held[c] = nil
    if held and Sort.party[c] then
        for item in pairs(held) do Sort.add(c, item) end
    end
end)

-- the cast doesn't say which Bag Rules item it came from, UseStarted does
local usedRules = {}

Ext.Osiris.RegisterListener("UseStarted", 2, "after", function(char, item)
    local g, c = uid(item), uid(char)
    if Sort.known[g] then
        local user = Osi.GetReservedUserID(c)
        if user then Net.Opened:SendToClient({ bag = g, char = c }, user) end
    elseif Rules.is(g) then
        usedRules[c] = true
        Ext.Timer.WaitFor(3000, function() usedRules[c] = nil end)
        local e = Ext.Entity.Get(g)
        local home = e and e.Vars.SmartBags_Home
        local user = Osi.GetReservedUserID(c)
        if user then
            Net.Opened:SendToClient({ char = Sort.carrier(home or g) or Camp.chestOf(home or g) or c, bag = home, open = true }, user)
        end
    end
end)

Ext.Osiris.RegisterListener("CastedSpell", 5, "after", function(caster, spell, spellType, element, action)
    if spell ~= SPELLS.sort and spell ~= SPELLS.summon and spell ~= SPELLS.rules then return end
    local c = uid(caster)
    if not loaded or not Sort.party[c] then return end
    if spell == SPELLS.sort then
        if not Sort.setting("enabled") then
            say(c, LC(c, "Smart Bags is switched off."))
        elseif sortChar(c) == 0 then
            local why = LC(c, "Nothing loose to sort.")
            if Sort.trading[c] then
                why = LC(c, "Sorting waits until you're done trading.")
            elseif #Sort.allBags(c) == 0 then
                why = LC(c, "No smart bags yet. Cast Summon Bag to make one.")
            elseif #Sort.bagsOf(c) == 0 then
                why = LC(c, "None of your bags have rules yet. Use the Bag Rules inside one.")
            end
            say(c, why)
        end
        open(c, nil, true)
    elseif spell == SPELLS.summon then
        summon(c)
    elseif not usedRules[c] then
        open(c, nil, true)
    end
end)

Ext.Osiris.RegisterListener("Died", 1, "after", function(boss)
    if not compat then return end
    if #(Osi.DB_ModpackCompat_MinibossLoot:Get(boss, nil) or {}) == 0 then return end
    local g = uid(boss)
    -- the patch rolls the drop on Died too, give it a moment
    Ext.Timer.WaitFor(1000, function()
        for _, item in ipairs(Sort.itemsIn(g)) do
            local e = Ext.Entity.Get(item)
            if e then e.Vars.SmartBags_Boss = true end
        end
    end)
end)
