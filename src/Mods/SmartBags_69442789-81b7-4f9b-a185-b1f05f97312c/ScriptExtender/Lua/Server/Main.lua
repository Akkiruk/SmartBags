local COMPAT = "d73e4da7-cc27-4ad1-82ce-667ff31e6184"
local MCM_ID = "755a8a72-407f-4f0d-9a33-274ac0f0b53d"

local serial = 0
local loaded = false
local compat = false

local function saveReg()
    local bags = {}
    for bagGuid in pairs(Sort.known) do bags[bagGuid] = true end
    Ext.Vars.GetModVariables(ModuleUUID).SmartBags = { bags = bags, serial = serial, settings = Sort.settings, mine = Sort.mine }
end

local function loadReg()
    local saved = Ext.Vars.GetModVariables(ModuleUUID).SmartBags or {}
    Sort.known = {}
    for bagGuid in pairs(saved.bags or {}) do Sort.known[bagGuid] = true end
    serial = tonumber(saved.serial) or 0
    Sort.settings = type(saved.settings) == "table" and saved.settings or {}
    -- presets people saved from their own bags, shared by everyone in this save
    Sort.mine = type(saved.mine) == "table" and saved.mine or {}
end

local MAX_MINE = 30

local function mineById(id)
    for _, preset in ipairs(Sort.mine or {}) do
        if preset.id == id then return preset end
    end
end

-- summons and people who only tag along (Us on the nautiloid) are in the party list too
local function isGuest(charGuid)
    return Osi.IsSummon(charGuid) == 1 or Osi.IsPartyFollower(charGuid) == 1
end

local function refreshParty()
    Sort.party = {}
    for _, row in pairs(Osi.DB_PartyMembers:Get(nil) or {}) do
        local member = uid(row[1])
        if member and not isGuest(member) then Sort.party[member] = true end
    end
    Sort.dirty()
end

local function isAvatar(charGuid)
    return #(Osi.DB_Avatars:Get(charGuid) or {}) > 0
end

-- A story name only gets its text on the host. Everyone else gets the handle and shows
-- "Not Found", so the host sends the text along.
local function nameList()
    local list = {}
    for bagGuid in pairs(Sort.known) do
        local bagEntity = Ext.Entity.Get(bagGuid)
        local handle = bagEntity and bagEntity.DisplayName and bagEntity.DisplayName.Name.Handle.Handle
        if handle and handle:find("^ResStr_") then list[handle] = Osi.ResolveTranslatedString(handle) end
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
    for bagGuid in pairs(Sort.known) do
        local bagData = Sort.bagData(bagGuid)
        if bagData then Osi.SetStoryDisplayName(bagGuid, bagData.name) end
    end
    pushNames()
end

-- Bags that weren't loaded yet at the rename above (Vars late, sitting in camp) end up with the
-- plain "Pouch" name. Their own name is still in their data, so put it back whenever we see one.
local function fixName(bagGuid)
    local bagData = Sort.bagData(bagGuid)
    local handle = bagData and bagData.name and Osi.GetDisplayName(bagGuid)
    if not handle or Osi.ResolveTranslatedString(handle) == bagData.name then return false end
    Osi.SetStoryDisplayName(bagGuid, bagData.name)
    return true
end

-- resend: in co-op the other players can keep "Pouch" even when the host's bag is fine,
-- so send the name over again
local function fixNames(resend)
    local fixed = false
    for bagGuid in pairs(Sort.known) do
        if fixName(bagGuid) then
            fixed = true
        elseif resend then
            local bagEntity = Ext.Entity.Get(bagGuid)
            if bagEntity and bagEntity.DisplayName then bagEntity:Replicate("DisplayName") end
        end
    end
    if fixed then pushNames() end
end

local function say(charGuid, message)
    Osi.ShowNotification(charGuid, message)
    local userId = Osi.GetReservedUserID(charGuid)
    if userId then Net.Toast:SendToClient({ char = charGuid, text = message }, userId) end
end

local function setBag(bagGuid, bagData)
    local bagEntity = Ext.Entity.Get(bagGuid)
    if not bagEntity then
        Ext.Utils.PrintWarning("[SmartBags] bag " .. bagGuid .. " never showed up, left it as a plain bag")
        return false
    end
    bagEntity.Vars.SmartBags_Bag = bagData
    Osi.SetStoryDisplayName(bagGuid, bagData.name)
    Sort.known[bagGuid] = true
    saveReg()
    Sort.dirty()
    pushNames()
    return true
end

-- bags spawned but not set up yet, so quick casts can't get past the cap
local making = {}

local function bagCount(charGuid)
    return #Sort.allBags(charGuid) + (making[charGuid] or 0)
end

-- preset is a preset id, or a whole bag setup when copying one. templateId overrides the look.
local function newBag(charGuid, styleId, preset, bagName, native, templateId, named)
    local source = type(preset) == "table" and preset or Presets.byId[preset] or mineById(preset) or Presets.byId.empty
    templateId = templateId or (Presets.styleById[styleId] or Presets.styles[1]).tpl
    if native and source.native then templateId = Presets.native[source.native].tpl end
    local bagGuid = uid(Osi.CreateAtObject(templateId, charGuid, 0, 0, "", 1))
    if not bagGuid then return nil end
    making[charGuid] = (making[charGuid] or 0) + 1

    serial = serial + 1
    -- a built-in preset's name is English, the bag gets it in its owner's language once
    if not bagName then bagName = Presets.byId[source.id] == source and LC(charGuid, source.name) or source.name end
    local bagData = Presets.clean({ name = bagName, on = source.on, prio = source.prio, wares = source.wares, special = source.special,
        rules = Presets.copy(source.rules), block = Presets.copy(source.block or {}),
        take = Presets.copy(source.take or {}), skip = Presets.copy(source.skip or {}) })
    bagData.n = serial
    if type(preset) == "table" then bagData.named = source.named else bagData.named = named == true end

    -- the inventory decides if something is a container when it first shows up there, and a brand new bag
    -- isn't one yet. Nothing could be dropped on it until you reloaded, so it waits on the floor for a moment
    Ext.Timer.WaitFor(300, function()
        making[charGuid] = math.max(0, (making[charGuid] or 1) - 1)
        Osi.ToInventory(bagGuid, charGuid, 1, 0, 0)
        if setBag(bagGuid, bagData) then Rules.check({ bagGuid }, {}) end
    end)
    return bagGuid
end

local function giveStarter(charGuid)
    if not Sort.setting("enabled") or not Sort.setting("starter_bags") then return end
    if not Sort.party[charGuid] then return end
    if not Sort.setting("starter_companions") and not isAvatar(charGuid) then return end
    local charEntity = Ext.Entity.Get(charGuid)
    if not charEntity or charEntity.Vars.SmartBags_Starter then return end
    charEntity.Vars.SmartBags_Starter = true
    for _, starter in ipairs(Presets.starter) do newBag(charGuid, starter.style, starter.preset, nil, starter.native) end
    say(charGuid, LC(charGuid, "Smart Bags gave %s %d bags. Use the Bag Rules inside one to change what it grabs.",
        Classify.name(charGuid), #Presets.starter))
end

-- AddSpell sticks in the save, so this only does anything once per character
local function grantSpells(charGuid)
    for _, spellName in ipairs({ SPELLS.sort, SPELLS.summon }) do
        if Osi.HasSpell(charGuid, spellName) ~= 1 then Osi.AddSpell(charGuid, spellName, 0, 0) end
    end
end

-- followers got them before 1.0.31
local function dropSpells(charGuid)
    for _, spellName in ipairs({ SPELLS.sort, SPELLS.summon }) do
        if Osi.HasSpell(charGuid, spellName) == 1 then Osi.RemoveSpell(charGuid, spellName, 1) end
    end
end

-- the root template: a vanilla keychain placed in a level has its own local one
local function templateOf(itemGuid)
    local templateId = uid(Osi.GetTemplate(itemGuid))
    if templateId then return templateId end
    local itemEntity = Ext.Entity.Get(itemGuid)
    return itemEntity and itemEntity.ServerItem and itemEntity.ServerItem.Template and itemEntity.ServerItem.Template.Id
end

local function canSmart(itemGuid, charGuid)
    if Sort.known[itemGuid] or Osi.IsItem(itemGuid) ~= 1 then return false end
    local itemEntity = Ext.Entity.Get(itemGuid)
    if not itemEntity or not itemEntity.InventoryOwner or Osi.IsStoryItem(itemGuid) == 1 then return false end
    local templateId = templateOf(itemGuid)
    if not templateId or Presets.noSmart[templateId] then return false end
    local ok, autoAdd = pcall(function() return Ext.Template.GetTemplate(templateId).ContainerAutoAddOnPickup end)
    if ok and autoAdd == true then return false end
    return Sort.carrier(itemGuid) == charGuid
end

-- Plain containers this character carries, for "Make smart"
local function plainBags(charGuid)
    local result = {}
    local function walk(holder, depth)
        for _, itemGuid in ipairs(Sort.itemsIn(holder)) do
            if canSmart(itemGuid, charGuid) then result[#result + 1] = { id = itemGuid, name = Classify.name(itemGuid) } end
            local itemEntity = Ext.Entity.Get(itemGuid)
            if depth < 3 and itemEntity and itemEntity.InventoryOwner then walk(itemGuid, depth + 1) end
        end
    end
    walk(charGuid, 1)
    return result
end

local function keptItems(charGuid)
    local result = {}
    for _, itemGuid in ipairs(Sort.loose(charGuid)) do
        local itemEntity = Ext.Entity.Get(itemGuid)
        if itemEntity and Sort.isKept(itemEntity, charGuid) then result[#result + 1] = itemEntity end
    end
    return result
end

local function userOf(peerId)
    -- peer id to user id, same as MCM does it
    return peerId - peerId % 65536 + 1
end

local function isHost(userId)
    local host = Osi.GetHostCharacter()
    return host ~= nil and Osi.GetReservedUserID(host) == userId
end

local function openWindow(charGuid, bagGuid, listOnly)
    local userId = Osi.GetReservedUserID(charGuid)
    if userId then Net.Opened:SendToClient({ char = charGuid, bag = bagGuid, list = listOnly, open = true }, userId) end
end

local function canEdit(userId, charGuid)
    if not charGuid or not Sort.party[charGuid] then return false end
    return isHost(userId) or Osi.GetReservedUserID(charGuid) == userId
end

-- bags left in the camp chest belong to that chest's player
local function canEditChest(userId, chestGuid)
    local ownerId = chestGuid and Camp.chests()[chestGuid]
    return ownerId ~= nil and (ownerId == userId or isHost(userId))
end

local function bagFor(userId, bagGuid)
    bagGuid = uid(bagGuid)
    if not bagGuid or not Sort.known[bagGuid] then return nil, LU(userId, "not a smart bag") end
    local charGuid = Sort.carrier(bagGuid)
    if not charGuid then
        local chestGuid = Camp.chestOf(bagGuid)
        if canEditChest(userId, chestGuid) then return bagGuid, chestGuid end
    end
    if not canEdit(userId, charGuid) then return nil, LU(userId, "that bag isn't on one of your characters") end
    return bagGuid, charGuid
end

local function onRequest(channel, handler)
    channel:SetRequestHandler(function(request, peerId)
        local userId = userOf(peerId)
        local ok, result = pcall(handler, type(request) == "table" and request or {}, userId)
        if not ok then
            Ext.Utils.PrintWarning("[SmartBags] " .. tostring(result))
            return { error = LU(userId, "something went wrong, check the SE console") }
        end
        return result
    end)
end

-- a player who joins after the load asks for them
onRequest(Net.Names, function(request, userId)
    if request.mute ~= nil then Sort.muted[userId] = request.mute == true end
    fixNames(true)
    return nameList()
end)

local function bagRows(holder)
    local rows = {}
    for _, bagInfo in ipairs(Sort.allBags(holder)) do
        local count = 0
        for _, itemGuid in ipairs(Sort.itemsIn(bagInfo.id)) do
            if not Rules.is(itemGuid) then count = count + 1 end
        end
        local templateId = templateOf(bagInfo.id) or ""
        rows[#rows + 1] = { id = bagInfo.id, data = bagInfo.d, count = count,
            native = Presets.nativeByTpl[templateId], style = Presets.styleByTpl[templateId] }
    end
    return rows
end

onRequest(Net.List, function(request, userId)
    if request.mute ~= nil then Sort.muted[userId] = request.mute == true end
    fixNames(true)
    -- plain and kept only show for the picked character, and they're the slow part
    local wanted = uid(request.char) or uid(Osi.GetCurrentCharacter(userId))
    local chars = {}
    local members = {}
    for member in pairs(Sort.party) do members[#members + 1] = member end
    table.sort(members)
    for _, charGuid in ipairs(members) do
        if canEdit(userId, charGuid) then
            chars[#chars + 1] = {
                id = charGuid,
                name = Classify.name(charGuid),
                mine = Osi.GetReservedUserID(charGuid) == userId,
                bags = bagRows(charGuid),
                plain = charGuid == wanted and plainBags(charGuid) or nil,
                kept = charGuid == wanted and Sort.setting("keep_taken_out") and #keptItems(charGuid) or nil,
            }
        end
    end
    -- camp chests with smart bags in them show up as one more "character"
    local chests = {}
    for chestGuid, ownerId in pairs(Camp.chests()) do
        if canEditChest(userId, chestGuid) then chests[#chests + 1] = chestGuid end
    end
    table.sort(chests)
    for _, chestGuid in ipairs(chests) do
        local bags = bagRows(chestGuid)
        if #bags > 0 then
            local ownerId = Camp.chests()[chestGuid]
            local chestName = LU(userId, "Camp chest")
            if ownerId ~= userId then
                local ownerChar = Camp.charOf(ownerId)
                chestName = ownerChar and LU(userId, "Camp chest of %s", Classify.name(ownerChar)) or chestName
            end
            chars[#chars + 1] = { id = chestGuid, name = chestName, mine = ownerId == userId, camp = true, bags = bags }
        end
    end
    local settings = {}
    for settingKey in pairs(Sort.defaults) do settings[settingKey] = Sort.setting(settingKey) end
    return {
        chars = chars,
        mine = Sort.mine,
        current = uid(Osi.GetCurrentCharacter(userId)),
        cap = Sort.cap(),
        mcm = MCM ~= nil,
        host = isHost(userId),
        settings = settings,
    }
end)

onRequest(Net.Save, function(request, userId)
    local bagGuid, charGuid = bagFor(userId, request.bag)
    if not bagGuid then return { error = charGuid } end
    local newData = Presets.clean(request.data)
    if not newData then return { error = LU(userId, "bad bag data") } end
    local oldData = Sort.bagData(bagGuid)
    newData.n = oldData and oldData.n or newData.n
    setBag(bagGuid, newData)
    if newData.wares ~= (oldData and oldData.wares == true) then Rules.wareBag(bagGuid, newData.wares) end
    return { ok = true, data = newData }
end)

onRequest(Net.Preview, function(request, userId)
    local bagGuid, charGuid = bagFor(userId, request.bag)
    if not bagGuid then return { error = charGuid } end
    local draft = Presets.clean(request.data)
    if not draft then return { error = LU(userId, "bad bag data") } end
    local oldData = Sort.bagData(bagGuid)
    draft.n = oldData and oldData.n or 0
    local items, rest = Sort.preview(charGuid, bagGuid, draft)
    return { items = items, rest = rest }
end)

local function sortChar(charGuid)
    local bags = {}
    for _, bagInfo in ipairs(Sort.allBags(charGuid)) do bags[#bags + 1] = bagInfo.id end
    Rules.check(bags, { charGuid })
    -- lent wares are loose right now and have to stay that way until the trade is over
    if Sort.trading[charGuid] then return 0 end
    return Sort.now(charGuid)
end

onRequest(Net.Sort, function(request, userId)
    if not Sort.setting("enabled") then return { error = LU(userId, "Smart Bags is switched off in the settings") } end
    local count = 0
    if request.all then
        for member in pairs(Sort.party) do
            if Osi.GetReservedUserID(member) == userId then count = count + sortChar(member) end
        end
    else
        local charGuid = uid(request.char) or uid(Osi.GetCurrentCharacter(userId))
        if canEditChest(userId, charGuid) then
            -- whatever's lying loose in the chest goes through its bags, like anything sent to camp
            local loose = 0
            for _, itemGuid in ipairs(Sort.itemsIn(charGuid)) do
                if uid(Osi.GetDirectInventoryOwner(itemGuid)) == charGuid and not Sort.known[itemGuid] then loose = loose + 1 end
            end
            Camp.all(charGuid, true)
            return { count = loose }
        end
        if not canEdit(userId, charGuid) then return { error = LU(userId, "not your character") } end
        count = sortChar(charGuid)
    end
    return { count = count }
end)

onRequest(Net.New, function(request, userId)
    local charGuid = uid(request.char) or uid(Osi.GetCurrentCharacter(userId))
    if not canEdit(userId, charGuid) then return { error = LU(userId, "not your character") } end
    if bagCount(charGuid) >= Sort.cap() then
        return { error = LU(userId, "%s already carries %d smart bags, that's the limit", Classify.name(charGuid), Sort.cap()) }
    end
    local bagName = type(request.name) == "string" and request.name:sub(1, 64) or nil
    if not bagName and Presets.byId[request.preset] then bagName = LU(userId, Presets.byId[request.preset].name) end
    local bagGuid = newBag(charGuid, request.style, request.preset, bagName, request.native == true, nil, request.named == true)
    if not bagGuid then return { error = LU(userId, "couldn't spawn the bag") } end
    return { bag = bagGuid }
end)

-- the game's own pickup filter comes with the template, so switching it means a new bag
-- that gets the old one's setup and everything inside
local function swapBag(oldGuid, newGuid, bagData, holder)
    local newData, newEntity = Sort.bagData(newGuid)
    if not newData then return end
    newData.n, newData.on = bagData.n, bagData.on
    newEntity.Vars.SmartBags_Bag = newData
    local function emptyOld()
        for _, itemGuid in ipairs(Sort.itemsIn(oldGuid)) do
            local itemEntity = Ext.Entity.Get(itemGuid)
            if Rules.is(itemGuid) then
                Rules.zap(itemGuid)
            elseif itemEntity then
                Sort.ejected[itemGuid] = true
                Ext.Timer.WaitFor(1500, function() Sort.ejected[itemGuid] = nil end)
                -- the move drops the player's own wares mark, AddedTo puts it back
                if itemEntity.ServerItem and itemEntity.ServerItem.DontAddToHotbar and not itemEntity.Vars.SmartBags_Ware then itemEntity.Vars.SmartBags_Marked = true end
                -- a pouch can't hold the rest, that goes loose
                local targetGuid = Sort.fits({ id = newGuid }, { item = itemGuid }) and newGuid or Sort.carrier(newGuid) or holder
                Osi.ToInventory(itemGuid, targetGuid, Osi.GetStackAmount(itemGuid) or 1, 0, 0)
            end
        end
    end
    emptyOld()
    Ext.Entity.Get(oldGuid).Vars.SmartBags_Bag = nil
    Sort.known[oldGuid] = nil
    saveReg()
    Sort.dirty()
    if holder ~= Sort.carrier(newGuid) then Osi.ToInventory(newGuid, holder, 1, 0, 0) end
    -- now and then a stack doesn't move the first time
    local tries = 0
    local function retry()
        if not Ext.Entity.Get(oldGuid) then return end
        if #Sort.itemsIn(oldGuid) == 0 then return Osi.RequestDelete(oldGuid) end
        tries = tries + 1
        if tries > 3 then
            local ok, plainName = pcall(function()
                return Ext.Loca.GetTranslatedString(Ext.Template.GetTemplate(templateOf(oldGuid)).DisplayName.Handle.Handle)
            end)
            if ok and plainName and plainName ~= "" then Osi.SetStoryDisplayName(oldGuid, plainName) end
            return
        end
        emptyOld()
        Ext.Timer.WaitFor(1000, retry)
    end
    Ext.Timer.WaitFor(1000, retry)
end

local function hasBag(holder, bagData)
    for _, bagInfo in ipairs(Sort.allBags(holder)) do
        if Presets.sameBag(Presets.clean(bagInfo.d), bagData) then return true end
    end
    return false
end

-- copy a bag to someone else, make one from a player's file, or keep its setup as a preset
onRequest(Net.Share, function(request, userId)
    if request.op == "load" then
        local targetGuid, bagData = uid(request.to), Presets.clean(request.data)
        if not canEdit(userId, targetGuid) then return { error = LU(userId, "not your character") } end
        if not bagData then return { error = LU(userId, "bad bag data") } end
        if hasBag(targetGuid, bagData) then return { result = "there" } end
        if bagCount(targetGuid) >= Sort.cap() then return { result = "full" } end
        -- only our own looks, or a made up file could spawn any item in the game
        local native = Presets.native[request.native]
        if not newBag(targetGuid, request.style, bagData, bagData.name, false, native and native.tpl) then
            return { error = LU(userId, "couldn't spawn the bag") }
        end
        return { result = "added" }
    end
    if request.op == "unpreset" then
        for i, preset in ipairs(Sort.mine) do
            if preset.id == request.id then
                table.remove(Sort.mine, i)
                saveReg()
                return { ok = true, text = LU(userId, "Deleted the preset %s", preset.name) }
            end
        end
        return { error = LU(userId, "that preset is already gone") }
    end
    local bagGuid, charGuid = bagFor(userId, request.bag)
    if not bagGuid then return { error = charGuid } end
    local bagData = Sort.bagData(bagGuid)
    if not bagData then return { error = LU(userId, "not a smart bag") } end

    if request.op == "copy" then
        local targetGuid = uid(request.to)
        if not canEdit(userId, targetGuid) then return { error = LU(userId, "not your character") } end
        if bagCount(targetGuid) >= Sort.cap() then
            return { error = LU(userId, "%s already carries %d smart bags, that's the limit", Classify.name(targetGuid), Sort.cap()) }
        end
        if not newBag(targetGuid, nil, bagData, bagData.name, false, templateOf(bagGuid)) then return { error = LU(userId, "couldn't spawn the bag") } end
        return { ok = true, text = LU(userId, "Gave %s a copy of %s", Classify.name(targetGuid), bagData.name) }
    end

    if request.op == "native" then
        if Osi.IsCharacter(charGuid) ~= 1 then return { error = LU(userId, "take the bag out of the camp chest first") } end
        local kind = Presets.native[request.kind] and request.kind or nil
        if Presets.nativeByTpl[templateOf(bagGuid) or ""] == kind then return { ok = true, bag = bagGuid } end
        local templateId = kind and Presets.native[kind].tpl or Presets.styles[1].tpl
        local holder = uid(Osi.GetDirectInventoryOwner(bagGuid)) or charGuid
        local newGuid = newBag(charGuid, nil, bagData, bagData.name, false, templateId)
        if not newGuid then return { error = LU(userId, "couldn't spawn the bag") } end
        Ext.Timer.WaitFor(800, function() swapBag(bagGuid, newGuid, bagData, holder) end)
        return { ok = true, bag = newGuid }
    end

    if request.op == "preset" then
        local presetName = type(request.name) == "string" and request.name:gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 64) or ""
        if presetName == "" then presetName = bagData.name end
        local preset = Presets.clean(bagData)
        preset.name, preset.n, preset.on, preset.named, preset.id = presetName, nil, nil, nil, "mine:" .. presetName
        for i, existing in ipairs(Sort.mine) do
            if existing.id == preset.id then
                Sort.mine[i] = preset
                saveReg()
                return { ok = true, text = LU(userId, "Updated the preset %s", presetName) }
            end
        end
        if #Sort.mine >= MAX_MINE then return { error = LU(userId, "that's %d saved presets already, delete one first", MAX_MINE) } end
        table.insert(Sort.mine, preset)
        saveReg()
        return { ok = true, text = LU(userId, "Saved %s as a preset", presetName) }
    end
    return { error = LU(userId, "unknown request") }
end)

onRequest(Net.Smart, function(request, userId)
    local pickedGuid = uid(request.bag)
    if not pickedGuid then return { error = LU(userId, "no bag") } end
    if request.on then
        local carrier = Sort.carrier(pickedGuid)
        if not canEdit(userId, carrier) then return { error = LU(userId, "not your character") } end
        if not canSmart(pickedGuid, carrier) then return { error = LU(userId, "that container can't be a smart bag") } end
        if bagCount(carrier) >= Sort.cap() then return { error = LU(userId, "Too many smart bags on that character") } end
        serial = serial + 1
        local bagName, named = Classify.name(pickedGuid), nil
        -- a plain pouch or backpack takes the preset's name later, a Bag of Holding keeps its own
        for _, style in ipairs(Presets.styles) do
            local plainName = Ext.Loca.GetTranslatedString(Ext.Template.GetTemplate(style.tpl).DisplayName.Handle.Handle)
            if bagName == plainName then named = false end
        end
        local newData = Presets.clean({ name = bagName, prio = 0, rules = {}, named = named })
        newData.n = serial
        setBag(pickedGuid, newData)
        Rules.check({ pickedGuid }, {})
        return { ok = true, bag = pickedGuid }
    end
    local bagGuid, charGuid = bagFor(userId, pickedGuid)
    if not bagGuid then return { error = charGuid } end
    for _, itemGuid in ipairs(Sort.itemsIn(bagGuid)) do
        if Rules.is(itemGuid) then Rules.zap(itemGuid) end
    end
    Rules.wareBag(bagGuid, false)
    Ext.Entity.Get(bagGuid).Vars.SmartBags_Bag = nil
    -- there's no call to clear a story name, so put the template's own name back
    local ok, plainName = pcall(function()
        return Ext.Loca.GetTranslatedString(Ext.Template.GetTemplate(templateOf(bagGuid)).DisplayName.Handle.Handle)
    end)
    if ok and type(plainName) == "string" and plainName ~= "" then
        Osi.SetStoryDisplayName(bagGuid, plainName)
        -- the new name lands a tick later, and every bag with the same name shares one handle. Reading it
        -- straight away got the old one, so all bags called Scrolls turned into Old Pouch
        Ext.Timer.WaitFor(300, function()
            local bagEntity = Ext.Entity.Get(bagGuid)
            local handle = bagEntity and bagEntity.DisplayName.Name.Handle.Handle
            if handle and handle:find("^ResStr_") then Net.Names:Broadcast({ [handle] = Osi.ResolveTranslatedString(handle) }) end
        end)
    end
    Sort.known[bagGuid] = nil
    saveReg()
    Sort.dirty()
    if not request.delete then return { ok = true } end
    -- everything comes out first, as if taken out by hand, or pickup sorting puts it straight back
    for _, itemGuid in ipairs(Sort.itemsIn(bagGuid)) do
        local itemEntity = Ext.Entity.Get(itemGuid)
        if itemEntity then
            itemEntity.Vars.SmartBags_Kept = charGuid
            Osi.ToInventory(itemGuid, charGuid, Osi.GetStackAmount(itemGuid) or 1, 0, 0)
        end
    end
    Ext.Timer.WaitFor(1000, function()
        if not Ext.Entity.Get(bagGuid) then return end
        if #Sort.itemsIn(bagGuid) > 0 then
            if Osi.IsCharacter(charGuid) == 1 then
                Osi.ShowNotification(charGuid, LC(charGuid, "Couldn't empty that bag, it's a normal bag now instead"))
            end
            return
        end
        Osi.RequestDelete(bagGuid)
    end)
    return { ok = true, deleted = true }
end)

onRequest(Net.Kept, function(request, userId)
    local charGuid = uid(request.char) or uid(Osi.GetCurrentCharacter(userId))
    if not canEdit(userId, charGuid) then return { error = LU(userId, "not your character") } end
    local kept = keptItems(charGuid)
    if request.clear then
        for _, itemEntity in ipairs(kept) do itemEntity.Vars.SmartBags_Kept = nil end
        return { count = 0 }
    end
    return { count = #kept }
end)

onRequest(Net.Settings, function(request, userId)
    if not isHost(userId) then return { error = LU(userId, "only the host can change settings") } end
    if MCM then return { error = LU(userId, "MCM is loaded, change them there") } end
    local settings = {}
    for settingKey, default in pairs(Sort.defaults) do
        local value = type(request.settings) == "table" and request.settings[settingKey]
        if type(default) == "boolean" and type(value) == "boolean" then
            settings[settingKey] = value
        elseif settingKey == "bag_cap" and tonumber(value) then
            settings[settingKey] = math.max(1, math.min(Presets.MAX_CAP, math.floor(tonumber(value))))
        elseif settingKey == "notify" and (value == "Off" or value == "Summary") then
            settings[settingKey] = value
        end
    end
    Sort.settings = settings
    saveReg()
    return { ok = true }
end)

local function summonBag(charGuid)
    if not Sort.setting("enabled") then return say(charGuid, LC(charGuid, "Smart Bags is switched off.")) end
    local userId = Osi.GetReservedUserID(charGuid)
    if userId then Net.Opened:SendToClient({ char = charGuid, open = true, making = true }, userId) end
end

-- bags whose registry entry got lost still have their rules on them
local function findBags()
    local found = false
    local function walk(holder, depth)
        for _, itemGuid in ipairs(Sort.itemsIn(holder)) do
            local itemEntity = Ext.Entity.Get(itemGuid)
            if itemEntity and itemEntity.InventoryOwner then
                if not Sort.known[itemGuid] and itemEntity.Vars.SmartBags_Bag then
                    Sort.known[itemGuid] = true
                    found = true
                end
                if depth < 3 then walk(itemGuid, depth + 1) end
            end
        end
    end
    for member in pairs(Sort.party) do walk(member, 1) end
    for chestGuid in pairs(Camp.chests()) do walk(chestGuid, 1) end
    if found then saveReg() end
end

-- a junk bag nobody touched gets the better rules, a changed one is left alone
local function upgradeJunk()
    local junk = Presets.byId.junk
    for bagGuid in pairs(Sort.known) do
        local bagData, bagEntity = Sort.bagData(bagGuid)
        if bagData and bagEntity and Presets.oldJunk(bagData) then
            bagData.rules, bagData.block = Presets.copy(junk.rules), Presets.copy(junk.block)
            bagEntity.Vars.SmartBags_Bag = bagData
            Sort.dirty()
        elseif bagData and bagEntity and Presets.oldBlock(bagData) then
            bagData.block = Presets.copy(junk.block)
            bagEntity.Vars.SmartBags_Bag = bagData
            Sort.dirty()
        end
    end
end

-- How big the stacks in smart bags are. A split only shows up as one of them shrinking and a brand new
-- item landing on the character, nothing says the two belong together
local stackSizes = {}
local splitOff = {}

local function countStacks()
    stackSizes, splitOff = {}, {}
    for bagGuid in pairs(Sort.known) do
        for _, itemGuid in ipairs(Sort.itemsIn(bagGuid)) do stackSizes[itemGuid] = Osi.GetStackAmount(itemGuid) end
    end
end

Ext.Entity.OnChange("InventoryStack", function(itemEntity)
    local itemGuid = itemEntity.Uuid and itemEntity.Uuid.EntityUuid
    local before = itemGuid and stackSizes[itemGuid]
    if not before then return end
    local bagGuid = uid(Osi.GetDirectInventoryOwner(itemGuid))
    if not Sort.known[bagGuid] then
        stackSizes[itemGuid] = nil
        return
    end
    local amount = Osi.GetStackAmount(itemGuid) or before
    stackSizes[itemGuid] = amount
    if amount < before and not Rules.lending[itemGuid] then
        splitOff[Osi.GetTemplate(itemGuid)] = { count = before - amount, from = Sort.carrier(bagGuid) or true, at = Ext.Utils.MonotonicTime() }
    end
end)

local function splitFrom(itemGuid)
    local templateId = Osi.GetTemplate(itemGuid)
    local split = templateId and splitOff[templateId]
    if not split or Ext.Utils.MonotonicTime() - split.at > 500 or Osi.GetStackAmount(itemGuid) ~= split.count then return nil end
    splitOff[templateId] = nil
    return split.from
end

local function onStarted(level)
    -- a trade cut off by a reload never sends TradeEnds
    Sort.trading, Sort.talks, Sort.held, Sort.goldDue, Sort.queue, Sort.armed, Sort.tally = {}, {}, {}, {}, {}, {}, {}
    loadReg()
    Camp.reset()
    compat = Ext.Mod.IsModLoaded(COMPAT)
    Classify.reset()
    refreshParty()
    Rules.reset()
    findBags()
    countStacks()
    renameAll()
    Ext.Timer.WaitFor(3000, function() fixNames(true) end)
    pcall(upgradeJunk)
    loaded = true
    if not MCM and Ext.Mod.IsModLoaded(MCM_ID) then
        Ext.Utils.PrintWarning("[SmartBags] MCM loads after Smart Bags, so its Smart Bags settings won't apply. Move MCM above it.")
    end
    -- wares and gold lent out for a trade that got cut off by the reload
    for member in pairs(Sort.party) do
        Rules.giveBack(member)
        Rules.goldBack(member)
    end
    if level:find("^SYS_CC") then return end
    for _, row in pairs(Osi.DB_PartyMembers:Get(nil) or {}) do
        local member = uid(row[1])
        if member and isGuest(member) then dropSpells(member) end
    end
    local chars = {}
    for member in pairs(Sort.party) do
        chars[#chars + 1] = member
        grantSpells(member)
        giveStarter(member)
    end
    Rules.checkAll(chars)
    -- in case the game doesn't save the wares flag
    for bagGuid in pairs(Sort.known) do
        local bagData = Sort.bagData(bagGuid)
        if bagData and bagData.wares then Rules.wareBag(bagGuid, true) end
    end
end

Ext.Osiris.RegisterListener("LevelGameplayStarted", 2, "after", function(level, isEditor) onStarted(level) end)

-- a Lua reset from the console wipes everything above, and no level start follows it
Ext.Events.ResetCompleted:Subscribe(function()
    -- in the main menu there's no story to ask
    local ok, hostChar = pcall(Osi.GetHostCharacter)
    if ok and hostChar then onStarted(Osi.GetRegion(hostChar) or "") end
end)

-- the chest DB is cleared on load and refilled one player at a time, in co-op that can be long
-- after the load when a friend joins late, so drop what we know each time a chest comes in
local chestCheck = false
Ext.Osiris.RegisterListener("UserCampChestChanged", 2, "after", function(userId, chestGuid)
    Camp.reset()
    if not loaded or chestCheck then return end
    chestCheck = true
    Ext.Timer.WaitFor(1000, function()
        chestCheck = false
        findBags()
        fixNames(true)
    end)
end)

Ext.Osiris.RegisterListener("CharacterJoinedParty", 1, "after", function(character)
    if not loaded then return end
    Camp.reset()
    refreshParty()
    local charGuid = uid(character)
    if Sort.party[charGuid] then grantSpells(charGuid) else dropSpells(charGuid) end
    giveStarter(charGuid)
end)

Ext.Osiris.RegisterListener("CharacterLeftParty", 1, "after", function(character)
    if loaded then refreshParty() end
end)

-- items that just left a smart bag, in case MovedFromTo doesn't fire for a drag out. The value is
-- who carries that bag, or true for one in a camp chest or on the ground
local justOut = {}
-- the same for gold, only AddedTo doesn't clear this one
local goldOut = {}

Ext.Osiris.RegisterListener("AddedTo", 3, "after", function(itemGuid, holder, addType)
    itemGuid, holder = uid(itemGuid), uid(holder)
    if not itemGuid then return end
    -- a plain backpack with smart bags inside changed hands
    if not Sort.known[itemGuid] and Osi.IsContainer(itemGuid) == 1 then Sort.dirty() end
    local isChest = holder and Camp.chests()[holder] ~= nil
    if Sort.known[itemGuid] then
        Sort.dirty()
        if fixName(itemGuid) then pushNames() end
        if isChest and Sort.setting("enabled") then Camp.all(holder) end
        return
    end
    local wasOut = justOut[itemGuid]
    justOut[itemGuid] = nil
    if not wasOut and not Sort.known[holder] then
        wasOut = splitFrom(itemGuid)
        if wasOut then
            goldOut[itemGuid] = wasOut
            Ext.Timer.WaitFor(1000, function() goldOut[itemGuid] = nil end)
        end
    end
    if Rules.lending[itemGuid] then
        -- a sold one lands on the trader, that one keeps no flag
        if Rules.relabel[itemGuid] and (Sort.party[holder] or Sort.known[holder]) then Rules.mark(itemGuid) end
        return
    end
    if Sort.known[holder] then
        stackSizes[itemGuid] = Osi.GetStackAmount(itemGuid)
        local itemEntity = Ext.Entity.Get(itemGuid)
        if itemEntity then
            itemEntity.Vars.SmartBags_Kept = nil
            if itemEntity.Vars.SmartBags_Marked then
                itemEntity.Vars.SmartBags_Marked = nil
                Rules.mark(itemGuid)
            end
        end
        local bagData = Sort.bagData(holder)
        if bagData and bagData.wares then Rules.ware(itemGuid, true) end
        return
    end
    if isChest then
        -- taken out of a bag by hand and dropped in the chest, leave it be
        if wasOut then
            local itemEntity = Ext.Entity.Get(itemGuid)
            if itemEntity then itemEntity.Vars.SmartBags_Kept = wasOut == true and holder or wasOut end
        elseif Sort.setting("enabled") and Sort.setting("sort_on_pickup") then
            Camp.add(holder, itemGuid)
        end
        return
    end
    if not Sort.party[holder] then return end
    if wasOut == true or wasOut == holder then
        local itemEntity = Ext.Entity.Get(itemGuid)
        if itemEntity then itemEntity.Vars.SmartBags_Kept = holder end
        return
    end
    if not Sort.setting("enabled") or not Sort.setting("sort_on_pickup") then return end
    if Sort.trading[holder] then
        Sort.held[holder] = Sort.held[holder] or {}
        Sort.held[holder][itemGuid] = true
        return
    end
    if #Sort.bagsOf(holder) > 0 then Sort.add(holder, itemGuid) end
end)

Ext.Osiris.RegisterListener("RemovedFrom", 2, "after", function(itemGuid, holder)
    itemGuid, holder = uid(itemGuid), uid(holder)
    if Sort.known[itemGuid] then Sort.dirty() end
    if Sort.known[holder] and not Rules.lending[itemGuid] and not Rules.is(itemGuid) and not Sort.ejected[itemGuid] then
        local carrier = Sort.carrier(holder) or true
        justOut[itemGuid], goldOut[itemGuid] = carrier, carrier
        -- if it went off to a trader or the floor, buying it back later shouldn't count
        Ext.Timer.WaitFor(1000, function() justOut[itemGuid], goldOut[itemGuid] = nil, nil end)
        Ext.Timer.WaitFor(100, function() Rules.sync(itemGuid) end)
    elseif Sort.party[holder] then
        -- an old mark doesn't say whose it is, now we know
        local itemEntity = Ext.Entity.Get(itemGuid)
        if itemEntity and itemEntity.Vars.SmartBags_Kept == true then itemEntity.Vars.SmartBags_Kept = holder end
    end
end)

Ext.Osiris.RegisterListener("TemplateAddedTo", 4, "after", function(template, itemGuid, holder, addType)
    template, itemGuid, holder = uid(template), uid(itemGuid), uid(holder)
    if template == Presets.RULES then
        Rules.arrived(itemGuid, holder)
    elseif template == Classify.GOLD and Sort.party[holder] and not Rules.goldMoves[holder] then
        -- RemovedFrom can come in after this, and gold you just dragged out of a bag stays out.
        -- Not at a trader, there it could be the change from paying out of the bag
        Ext.Timer.WaitFor(200, function()
            if Sort.trading[holder] or goldOut[itemGuid] ~= true and goldOut[itemGuid] ~= holder then Sort.gold(holder) end
        end)
    end
end)

Ext.Osiris.RegisterListener("TemplateRemovedFrom", 3, "after", function(template, itemGuid, holder)
    if uid(template) == Presets.RULES then Rules.left(uid(itemGuid), uid(holder)) end
end)

Ext.Osiris.RegisterListener("MovedFromTo", 4, "after", function(itemGuid, source, target, isTrade)
    itemGuid, source, target = uid(itemGuid), uid(source), uid(target)
    if Rules.lending[itemGuid] or Sort.ejected[itemGuid] or not Sort.known[source] or not Sort.party[target] then return end
    -- taken out of a smart bag by hand, leave it loose from now on, unless it went straight to someone else
    local itemEntity = Ext.Entity.Get(itemGuid)
    if itemEntity and (Sort.carrier(source) or target) == target then itemEntity.Vars.SmartBags_Kept = target end
end)

-- a trader takes gold from everyone the player brought along
local function lendGold(charGuid)
    local userId = Osi.GetReservedUserID(charGuid)
    for member in pairs(Sort.party) do
        if Osi.GetReservedUserID(member) == userId then Rules.lendGold(member) end
    end
end

local function returnGold()
    if next(Sort.trading) or next(Sort.talks) then return end
    for member in pairs(Sort.party) do
        Rules.goldBack(member)
        if Sort.goldDue[member] then
            Sort.goldDue[member] = nil
            Sort.gold(member)
        end
    end
end

-- the trade window only sees gold that was loose before it opened, RequestTrade is too late for that
Ext.Osiris.RegisterListener("DialogStarted", 2, "after", function(dialog, instance)
    local charGuid = uid(Osi.DialogGetInvolvedPlayer(instance, 1))
    if not charGuid or not Sort.party[charGuid] then return end
    for i = 1, Osi.DialogGetNumberOfInvolvedNPCs(instance) or 0 do
        local npc = uid(Osi.DialogGetInvolvedNPC(instance, i))
        if npc and Osi.IsCharacter(npc) == 1 and Osi.CanTrade(npc) == 1 then
            Sort.talks[instance] = true
            return lendGold(charGuid)
        end
    end
end)

Ext.Osiris.RegisterListener("DialogEnded", 2, "after", function(dialog, instance)
    if not Sort.talks[instance] then return end
    Sort.talks[instance] = nil
    -- the trade can start right after the talk
    Ext.Timer.WaitFor(3000, returnGold)
end)

Ext.Osiris.RegisterListener("RequestTrade", 4, "after", function(character, trader, tradeMode, itemFilter)
    local charGuid = uid(character)
    if Sort.party[charGuid] then
        Sort.trading[charGuid] = true
        Rules.lend(charGuid)
        lendGold(charGuid)
    end
end)

Ext.Osiris.RegisterListener("TradeEnds", 2, "after", function(character, trader)
    local charGuid = uid(character)
    Sort.trading[charGuid] = nil
    Rules.giveBack(charGuid)
    local held = Sort.held[charGuid]
    Sort.held[charGuid] = nil
    if held and Sort.party[charGuid] then
        for itemGuid in pairs(held) do Sort.add(charGuid, itemGuid) end
    end
    returnGold()
end)

-- the cast doesn't say which Bag Rules item it came from, UseStarted does
local usedRules = {}

Ext.Osiris.RegisterListener("UseStarted", 2, "after", function(character, usedItem)
    local itemGuid, charGuid = uid(usedItem), uid(character)
    if Sort.known[itemGuid] then
        local userId = Osi.GetReservedUserID(charGuid)
        if userId then Net.Opened:SendToClient({ bag = itemGuid, char = charGuid }, userId) end
    elseif Rules.is(itemGuid) then
        usedRules[charGuid] = true
        Ext.Timer.WaitFor(3000, function() usedRules[charGuid] = nil end)
        local itemEntity = Ext.Entity.Get(itemGuid)
        local homeGuid = itemEntity and itemEntity.Vars.SmartBags_Home
        local userId = Osi.GetReservedUserID(charGuid)
        if userId then
            Net.Opened:SendToClient({ char = Sort.carrier(homeGuid or itemGuid) or Camp.chestOf(homeGuid or itemGuid) or charGuid, bag = homeGuid, open = true }, userId)
        end
    end
end)

Ext.Osiris.RegisterListener("CastedSpell", 5, "after", function(caster, spellName, spellType, element, action)
    if spellName ~= SPELLS.sort and spellName ~= SPELLS.summon and spellName ~= SPELLS.rules then return end
    local charGuid = uid(caster)
    if not loaded or not Sort.party[charGuid] then return end
    if spellName == SPELLS.sort then
        if not Sort.setting("enabled") then
            say(charGuid, LC(charGuid, "Smart Bags is switched off."))
        elseif sortChar(charGuid) == 0 then
            local reason = LC(charGuid, "Nothing loose to sort.")
            if Sort.trading[charGuid] then
                reason = LC(charGuid, "Sorting waits until you're done trading.")
            elseif #Sort.allBags(charGuid) == 0 then
                reason = LC(charGuid, "No smart bags yet. Cast Summon Bag to make one.")
            elseif #Sort.bagsOf(charGuid) == 0 then
                reason = LC(charGuid, "None of your bags have rules yet. Use the Bag Rules inside one.")
            end
            say(charGuid, reason)
        end
        openWindow(charGuid, nil, true)
    elseif spellName == SPELLS.summon then
        summonBag(charGuid)
    elseif not usedRules[charGuid] then
        openWindow(charGuid, nil, true)
    end
end)

Ext.Osiris.RegisterListener("Died", 1, "after", function(boss)
    if not compat then return end
    if #(Osi.DB_ModpackCompat_MinibossLoot:Get(boss, nil) or {}) == 0 then return end
    local bossGuid = uid(boss)
    -- the patch rolls the drop on Died too, give it a moment
    Ext.Timer.WaitFor(1000, function()
        for _, itemGuid in ipairs(Sort.itemsIn(bossGuid)) do
            local itemEntity = Ext.Entity.Get(itemGuid)
            if itemEntity then itemEntity.Vars.SmartBags_Boss = true end
        end
    end)
end)
