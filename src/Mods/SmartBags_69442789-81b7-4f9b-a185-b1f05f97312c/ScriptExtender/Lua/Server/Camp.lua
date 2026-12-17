-- Smart bags left in your camp chest sort whatever gets sent to camp, same rules as when
-- you carry them. Every player has their own chest.
Camp = { queue = {}, armed = {}, known = nil }

-- chest -> user id. Every item move in the world asks, so it's kept until a load or a new
-- player joins, the only times a chest can show up. The game empties this DB on load and
-- fills it again a moment later, so an empty answer isn't kept or the chests never show
function Camp.chests()
    if Camp.known then return Camp.known end
    local out = {}
    for _, r in ipairs(Osi.DB_Camp_UserCampChest:Get(nil, nil) or {}) do
        local g = uid(r[2])
        if g then out[g] = r[1] end
    end
    -- the chest knows its player too, and has it before the DB does. Unused chests have a
    -- negative id
    if not next(out) then
        for _, e in ipairs(Ext.Entity.GetAllEntitiesWithComponent("CampChest") or {}) do
            local user = e.CampChest.UserID
            if user and user > 0 and e.Uuid then out[e.Uuid.EntityUuid] = user end
        end
        -- not kept, the DB has the final word once it's filled
        return out
    end
    if next(out) then Camp.known = out end
    return out
end

function Camp.reset()
    Camp.known = nil
end

-- the chest a bag is in, also through a backpack or two
local function chestOf(g, chests)
    chests = chests or Camp.chests()
    local cur = g
    for _ = 1, 4 do
        local up = uid(Osi.GetDirectInventoryOwner(cur))
        if not up or Osi.IsCharacter(up) == 1 then return nil end
        if chests[up] then return up end
        cur = up
    end
end

Camp.chestOf = chestOf

local function bagsIn(chest, chests)
    local list = {}
    for g in pairs(Sort.known) do
        local d = Sort.bagData(g)
        if d and d.on and (#d.rules > 0 or next(d.take or {})) and chestOf(g, chests) == chest then
            list[#list + 1] = { id = g, d = d }
        end
    end
    table.sort(list, function(a, b) return (a.d.n or 0) < (b.d.n or 0) end)
    return list
end

-- someone in the party that player controls, for the notification
local function charOf(user)
    for c in pairs(Sort.party) do
        if Osi.GetReservedUserID(c) == user then return c end
    end
end

Camp.charOf = charOf

local function flush(chest)
    local q = Camp.queue[chest]
    Camp.queue[chest] = nil
    if not q or not Sort.setting("enabled") then return end
    local chests = Camp.chests()
    local bags = bagsIn(chest, chests)
    if #bags == 0 then return end

    local total, per = 0, {}
    for item, how in pairs(q) do
        local ok, err = pcall(function()
            local c = Sort.context(item, chest, how == "force")
            local bag = c and Sort.pick(c, bags)
            if bag then
                Osi.ToInventory(item, bag.id, Osi.GetStackAmount(item) or 1, 0, 0)
                total = total + 1
                per[bag.d.name] = (per[bag.d.name] or 0) + 1
            end
        end)
        if not ok then Ext.Utils.PrintWarning("[SmartBags] " .. tostring(err)) end
    end
    if total == 0 then return end

    local parts = {}
    for name, n in pairs(per) do parts[#parts + 1] = name .. " " .. n end
    table.sort(parts)
    local user = chests[chest]
    local char = user and charOf(user)
    if char then
        local list = table.concat(parts, ", ")
        local text = total == 1 and LU(user, "Camp chest: sorted %d item: %s", total, list)
            or LU(user, "Camp chest: sorted %d items: %s", total, list)
        Net.Toast:SendToClient({ char = char, text = text }, user)
        if Sort.setting("notify") ~= "Off" and not Sort.muted[user] then Osi.ShowNotification(char, text) end
    end
end

function Camp.add(chest, item, force)
    local q = Camp.queue[chest] or {}
    q[item] = force and "force" or q[item] or true
    Camp.queue[chest] = q
    if Camp.armed[chest] then return end
    Camp.armed[chest] = true
    -- sending a whole stack of stuff to camp comes in as one batch
    Ext.Timer.WaitFor(400, function()
        Camp.armed[chest] = nil
        flush(chest)
    end)
end

-- a smart bag just went into the chest, it gets first pick of what's lying around.
-- force is Sort my bags now, that also takes what you took out by hand
function Camp.all(chest, force)
    for _, g in ipairs(Sort.itemsIn(chest)) do
        if uid(Osi.GetDirectInventoryOwner(g)) == chest then Camp.add(chest, g, force) end
    end
end
