-- Smart bags left in your camp chest sort whatever gets sent to camp, same rules as when
-- you carry them. Every player has their own chest.
Camp = { queue = {}, armed = {}, known = nil }

-- chest -> user id. Every item move in the world asks, so it's kept until a load or a new
-- player joins, the only times a chest can show up. The game empties this DB on load and
-- fills it again a moment later, so an empty answer isn't kept or the chests never show
function Camp.chests()
    if Camp.known then return Camp.known end
    local chestUsers = {}
    for _, dbRow in ipairs(Osi.DB_Camp_UserCampChest:Get(nil, nil) or {}) do
        local chestGuid = uid(dbRow[2])
        if chestGuid then chestUsers[chestGuid] = dbRow[1] end
    end
    -- the chest knows its player too, and has it before the DB does. Unused chests have a
    -- negative id
    if not next(chestUsers) then
        for _, chestEntity in ipairs(Ext.Entity.GetAllEntitiesWithComponent("CampChest") or {}) do
            local userId = chestEntity.CampChest.UserID
            if userId and userId > 0 and chestEntity.Uuid then chestUsers[chestEntity.Uuid.EntityUuid] = userId end
        end
        -- not kept, the DB has the final word once it's filled
        return chestUsers
    end
    if next(chestUsers) then Camp.known = chestUsers end
    return chestUsers
end

function Camp.reset()
    Camp.known = nil
end

-- the chest a bag is in, also through a backpack or two
local function chestOf(bagGuid, chests)
    chests = chests or Camp.chests()
    local current = bagGuid
    for _ = 1, 4 do
        local parent = uid(Osi.GetDirectInventoryOwner(current))
        if not parent or Osi.IsCharacter(parent) == 1 then return nil end
        if chests[parent] then return parent end
        current = parent
    end
end

Camp.chestOf = chestOf

local function bagsIn(chestGuid, chests)
    local bagList = {}
    for bagGuid in pairs(Sort.known) do
        local bagData = Sort.bagData(bagGuid)
        if bagData and bagData.on and (#bagData.rules > 0 or next(bagData.take or {})) and chestOf(bagGuid, chests) == chestGuid then
            bagList[#bagList + 1] = { id = bagGuid, d = bagData }
        end
    end
    table.sort(bagList, function(first, second) return (first.d.n or 0) < (second.d.n or 0) end)
    return bagList
end

-- someone in the party that player controls, for the notification
local function charOf(userId)
    for member in pairs(Sort.party) do
        if Osi.GetReservedUserID(member) == userId then return member end
    end
end

Camp.charOf = charOf

local function flush(chestGuid)
    local queue = Camp.queue[chestGuid]
    Camp.queue[chestGuid] = nil
    if not queue or not Sort.setting("enabled") then return end
    local chests = Camp.chests()
    local bags = bagsIn(chestGuid, chests)
    if #bags == 0 then return end

    local total, perBag = 0, {}
    for itemGuid, how in pairs(queue) do
        local ok, err = pcall(function()
            local context = Sort.context(itemGuid, chestGuid, how == "force")
            local bagInfo = context and Sort.pick(context, bags)
            if bagInfo then
                Osi.ToInventory(itemGuid, bagInfo.id, Osi.GetStackAmount(itemGuid) or 1, 0, 0)
                total = total + 1
                perBag[bagInfo.d.name] = (perBag[bagInfo.d.name] or 0) + 1
            end
        end)
        if not ok then Ext.Utils.PrintWarning("[SmartBags] " .. tostring(err)) end
    end
    if total == 0 then return end

    local parts = {}
    for bagName, moved in pairs(perBag) do parts[#parts + 1] = bagName .. " " .. moved end
    table.sort(parts)
    local userId = chests[chestGuid]
    local charGuid = userId and charOf(userId)
    if charGuid then
        local summary = table.concat(parts, ", ")
        local message = total == 1 and LU(userId, "Camp chest: sorted %d item: %s", total, summary)
            or LU(userId, "Camp chest: sorted %d items: %s", total, summary)
        Net.Toast:SendToClient({ char = charGuid, text = message }, userId)
        if Sort.setting("notify") ~= "Off" and not Sort.muted[userId] then Osi.ShowNotification(charGuid, message) end
    end
end

function Camp.add(chestGuid, itemGuid, force)
    local queue = Camp.queue[chestGuid] or {}
    queue[itemGuid] = force and "force" or queue[itemGuid] or true
    Camp.queue[chestGuid] = queue
    if Camp.armed[chestGuid] then return end
    Camp.armed[chestGuid] = true
    -- sending a whole stack of stuff to camp comes in as one batch
    Ext.Timer.WaitFor(400, function()
        Camp.armed[chestGuid] = nil
        flush(chestGuid)
    end)
end

-- a smart bag just went into the chest, it gets first pick of what's lying around.
-- force is Sort my bags now, that also takes what you took out by hand
function Camp.all(chestGuid, force)
    for _, itemGuid in ipairs(Sort.itemsIn(chestGuid)) do
        if uid(Osi.GetDirectInventoryOwner(itemGuid)) == chestGuid then Camp.add(chestGuid, itemGuid, force) end
    end
end
