local CFG = "SmartBags/client.json"
-- json too, but modpack makers ship every .json in this folder and these bags are personal
local BAG_FILE = "SmartBags/my_bags.txt"

local state = {
    chars = {},
    char = nil,
    bag = nil,
    draft = nil,
    draftOf = nil,
    dirty = false,
    edit = nil,  -- index of the rule that's open for changing
    making = nil,  -- the new bag being set up
    fold = {},
    preview = nil,
    rest = nil,
    status = "",
    server = {},
    cfg = { mute = false, live = true, sortList = true, intro = true },
}
local panels = {}
local ready = false
local tagNames

local GREY = { 0.72, 0.72, 0.72, 1 }
local GREEN = { 0.55, 0.85, 0.55, 1 }
local RED = { 0.95, 0.45, 0.4, 1 }

-- what Low / Normal / High write into prio. Presets use values in between, those stay
-- as they are until someone clicks one of the three.
local PRIO = { { N("Low"), 20 }, { N("Normal"), 50 }, { N("High"), 80 } }

do
    local raw = Ext.IO.LoadFile(CFG)
    local ok, saved = pcall(Ext.Json.Parse, raw or "")
    if ok and type(saved) == "table" then
        for settingKey, settingValue in pairs(state.cfg) do
            if type(saved[settingKey]) == type(settingValue) then state.cfg[settingKey] = saved[settingKey] end
        end
    end
end

local function saveCfg()
    Ext.IO.SaveFile(CFG, Ext.Json.Stringify(state.cfg))
end

local function clearChildren(group)
    for _, child in ipairs(group.Children) do child:Destroy() end
end

-- grey help text that wraps at the pane edge instead of running off it
local function addNote(parent, message)
    local label = parent:AddText(message)
    label.TextWrapPos = 0
    label:SetColor("Text", GREY)
    return label
end

local function addTooltip(widget, message)
    local label = widget:Tooltip():AddText(message)
    label.TextWrapPos = 420
    return widget
end

local function currentChar()
    for _, charInfo in ipairs(state.chars) do
        if charInfo.id == state.char then return charInfo end
    end
end

local function currentBag()
    local charInfo = currentChar()
    for _, bagInfo in ipairs(charInfo and charInfo.bags or {}) do
        if bagInfo.id == state.bag then return bagInfo end
    end
end

local function setStatus(message)
    state.status = message or ""
    for _, tabPanel in ipairs(panels) do tabPanel.status.Label = state.status end
end

local shown = 0
local function showSaved(message)
    shown = shown + 1
    local myToken = shown
    for _, tabPanel in ipairs(panels) do
        tabPanel.saved.Label = message
        tabPanel.saved:SetColor("Text", message == L("Not saved") and RED or GREEN)
    end
    if message ~= L("Saved") then return end
    Ext.Timer.WaitFor(3000, function()
        if myToken ~= shown then return end
        for _, tabPanel in ipairs(panels) do tabPanel.saved.Label = "" end
    end)
end

local render, refresh, fillPreview, presetPicker, newBagForm

-- the built-in presets plus the ones people saved from their own bags
local function allPresets()
    local list = {}
    for _, preset in ipairs(Presets.list) do list[#list + 1] = preset end
    for _, preset in ipairs(state.server.mine or {}) do
        local copy = Presets.copy(preset)
        copy.mine, copy.label = true, preset.name
        copy.name = L("Saved: %s", preset.name)
        list[#list + 1] = copy
    end
    return list
end
local pending

-- rebuilding destroys the button that was clicked, so do it next tick.
-- leftOnly keeps the right side alone, so a name box you're typing in keeps focus.
local function redraw(leftOnly)
    if pending ~= nil then
        pending = pending and leftOnly == true
        return
    end
    pending = leftOnly == true
    Ext.Timer.WaitFor(1, function()
        local onlyLeft = pending
        pending = nil
        render(onlyLeft)
    end)
end

local function repaint()
    Ext.Timer.WaitFor(1, function()
        for _, tabPanel in ipairs(panels) do
            if tabPanel.pv then fillPreview(tabPanel) end
        end
    end)
end

local function askServer(channel, payload, callback)
    Net[channel]:RequestToServer(payload, function(response)
        response = type(response) == "table" and response or {}
        if response.error then setStatus(L("Error: %s", (tostring(response.error):gsub("^%l", string.upper)))) end
        if callback then callback(response) end
    end)
end

local function runPreview()
    local bagInfo, bagDraft = currentBag(), state.draft
    if not bagInfo or not bagDraft then return end
    askServer("Preview", { bag = bagInfo.id, data = bagDraft }, function(response)
        if not response.items then return end
        state.preview, state.rest = response.items, response.rest or {}
        for _, tabPanel in ipairs(panels) do
            if tabPanel.pv then fillPreview(tabPanel) end
        end
    end)
end

local token = 0

local function saveDraft(callback)
    local bagInfo, bagDraft = currentBag(), state.draft
    if not (state.dirty and bagInfo and bagDraft) then
        if callback then callback() end
        return
    end
    local myToken = token
    showSaved(L("Saving..."))
    askServer("Save", { bag = bagInfo.id, data = bagDraft }, function(response)
        if response.ok then
            -- typed more while it was on the way, the next save picks that up
            if myToken == token then state.dirty = false end
            bagInfo.data = response.data
            showSaved(L("Saved"))
            redraw(true)
        else
            showSaved(L("Not saved"))
        end
        if callback then callback() end
    end)
end

-- edits save themselves once you stop for a moment, and right away when you switch or close
local function markChanged()
    state.dirty = true
    token = token + 1
    local myToken = token
    Ext.Timer.WaitFor(600, function()
        if myToken ~= token then return end
        saveDraft()
        if state.cfg.live then runPreview() end
    end)
end

function refresh(pickBag, tries)
    askServer("List", { mute = state.cfg.mute, char = state.char }, function(response)
        if not response.chars then return end
        state.chars = response.chars
        state.server = { cap = response.cap, mcm = response.mcm, host = response.host, settings = response.settings or {}, mine = response.mine or {} }
        if pickBag then state.bag = pickBag end
        if not currentChar() then
            state.char = nil
            for _, charInfo in ipairs(state.chars) do
                if charInfo.id == response.current then state.char = charInfo.id end
            end
            state.char = state.char or (state.chars[1] and state.chars[1].id)
        end
        local charInfo = currentChar()
        -- a new bag can take a moment to land in the inventory. Don't show another one until then,
        -- or the next edit goes to that one
        if tries and tries > 0 and pickBag and not currentBag() then
            Ext.Timer.WaitFor(300, function() refresh(pickBag, tries - 1) end)
            return
        end
        if not currentBag() then state.bag = charInfo and charInfo.bags[1] and charInfo.bags[1].id end
        local bagInfo = currentBag()
        -- the server drops rules with nothing picked yet, so an open rule keeps the local draft
        if not bagInfo then
            state.draft, state.draftOf, state.edit = nil, nil, nil
        elseif state.draftOf ~= bagInfo.id or not (state.dirty or state.edit) then
            if state.draftOf ~= bagInfo.id then state.edit = nil end
            state.draft, state.draftOf, state.dirty = Presets.copy(bagInfo.data), bagInfo.id, false
            state.preview, state.rest = nil, nil
        end
        redraw()
        if state.cfg.live then runPreview() end
    end)
end

local function allTags()
    if not tagNames then
        tagNames = {}
        for _, tagGuid in pairs(Ext.StaticData.GetAll("Tag")) do
            local tag = Ext.StaticData.Get(tagGuid, "Tag")
            if tag and tag.Name and tag.Name ~= "" then tagNames[#tagNames + 1] = tag.Name end
        end
        table.sort(tagNames)
    end
    return tagNames
end

local function isSame(left, right)
    if type(left) ~= "table" or type(right) ~= "table" then return left == right end
    for key, value in pairs(left) do
        if not isSame(value, right[key]) then return false end
    end
    for key in pairs(right) do
        if left[key] == nil then return false end
    end
    return true
end

local function setPicker(parent, widgetId, field, fieldValue, after)
    -- the short lists are ticked right there in the rule, a popup you first have to find lost people
    if field.kind == "set" then
        local function relabel()
            markChanged()
            if after then after() end
        end
        local cols = #field.opts > 6 and 3 or #field.opts
        local grid = parent:AddTable("grid" .. widgetId, cols)
        local tableRow
        local boxes = {}
        for i, option in ipairs(field.opts) do
            if (i - 1) % cols == 0 then tableRow = grid:AddRow() end
            local checkbox = tableRow:AddCell():AddCheckbox(L(option[2]) .. "##" .. widgetId .. option[1], fieldValue[option[1]] == true)
            boxes[option[1]] = checkbox
            checkbox.OnChange = function(widget)
                fieldValue[option[1]] = widget.Checked or nil
                -- Anything and a real kind don't mix, picking one clears the other
                if widget.Checked and option[1] == "any" then
                    for otherKey, other in pairs(boxes) do
                        if otherKey ~= "any" then fieldValue[otherKey], other.Checked = nil, false end
                    end
                elseif widget.Checked and fieldValue.any then
                    fieldValue.any, boxes.any.Checked = nil, false
                end
                relabel()
            end
        end
        return
    end

    local button = parent:AddButton(Presets.fieldText(field, fieldValue) .. "##" .. widgetId)
    local popup = parent:AddPopup("pop" .. widgetId)
    button.OnClick = function() popup:Open() end
    local function relabel()
        button.Label = Presets.fieldText(field, fieldValue) .. "##" .. widgetId
        markChanged()
        if after then after() end
    end

    -- tags: there are hundreds, so search first
    local search = popup:AddInputText(L("Search") .. "##" .. widgetId, "")
    local hits = popup:AddGroup("hits" .. widgetId)
    local function fillHits()
        clearChildren(hits)
        local query = search.Text:lower()
        local hitCount = 0
        for tagName in pairs(fieldValue) do
            local checkbox = hits:AddCheckbox(tagName .. "##" .. widgetId .. "on" .. tagName, true)
            checkbox.OnChange = function(widget) fieldValue[tagName] = widget.Checked or nil; relabel() end
        end
        if #query < 2 then
            hits:AddText(L("Type at least 2 letters"))
            return
        end
        for _, tagName in ipairs(allTags()) do
            if hitCount >= 40 then
                hits:AddText(L("...more, keep typing"))
                break
            end
            if not fieldValue[tagName] and tagName:lower():find(query, 1, true) then
                local checkbox = hits:AddCheckbox(tagName .. "##" .. widgetId .. tagName, false)
                checkbox.OnChange = function(widget) fieldValue[tagName] = widget.Checked or nil; relabel() end
                hitCount = hitCount + 1
            end
        end
    end
    search.OnChange = fillHits
    fillHits()
end

-- the value part of one condition row, it sits in its own table cell
local function fieldWidget(parent, widgetId, rule, field, after)
    local fieldValue = rule[field.id]
    local function bump()
        markChanged()
        if after then after() end
    end
    if field.kind == "set" or field.kind == "tags" then
        setPicker(parent, widgetId, field, fieldValue, after)
    elseif field.kind == "pick" then
        local combo = parent:AddCombo("##" .. widgetId)
        combo.ItemWidth = 160
        local choices, selected = {}, 0
        for i, option in ipairs(field.opts) do
            choices[i] = L(option[2])
            if option[1] == fieldValue then selected = i - 1 end
        end
        combo.Options = choices
        combo.SelectedIndex = selected
        combo.OnChange = function(widget)
            rule[field.id] = field.opts[widget.SelectedIndex + 1][1]
            bump()
        end
    elseif field.kind == "range" then
        for i, bound in ipairs({ "min", "max" }) do
            local word = parent:AddText(bound == "min" and L("from") or L("to"))
            word.SameLine = i > 1
            local start = fieldValue[bound] or (bound == "min" and field.lo or field.hi)
            local input = field.float and parent:AddInputScalar("##" .. widgetId .. bound, start) or parent:AddInputInt("##" .. widgetId .. bound, start)
            input.SameLine = true
            input.ItemWidth = 90
            input.OnChange = function(widget)
                fieldValue[bound] = widget.Value[1]
                bump()
            end
        end
    else
        local input = parent:AddInputText("##" .. widgetId, fieldValue or "")
        input.ItemWidth = 220
        input.OnChange = function(widget)
            rule[field.id] = widget.Text
            bump()
        end
    end
end

local function newValue(field)
    if field.kind == "set" or field.kind == "tags" then return {} end
    if field.kind == "pick" then return field.opts[1][1] end
    if field.kind == "range" then return { min = field.lo, max = field.hi } end
    return ""
end

-- a section that stays open or shut across redraws, which collapsing headers don't
local function foldHeader(editPane, headerId, label, default)
    state.fold = state.fold or {}
    local open = state.fold[headerId]
    if open == nil then open = default and true or false end
    local button = editPane:AddButton((open and "- " or "+ ") .. label .. "##fold" .. headerId)
    button.OnClick = function()
        state.fold[headerId] = not open
        redraw()
    end
    return open
end

local function ruleEditor(editPane, ruleId, rule, ruleLine)
    local function retext() ruleLine.Label = Presets.ruleText(rule) end
    local grid = editPane:AddTable("cond" .. ruleId, 3)
    grid:AddColumn("What", "WidthFixed", 170)
    grid:AddColumn("Value", "WidthStretch")
    grid:AddColumn("Remove", "WidthFixed", 30)
    for _, field in ipairs(Presets.fields) do
        if rule[field.id] ~= nil then
            local widgetId = "r" .. ruleId .. field.id
            local tableRow = grid:AddRow()
            local label = tableRow:AddCell():AddText(L(field.label))
            if field.tip then addTooltip(label, L(field.tip)) end
            fieldWidget(tableRow:AddCell(), widgetId, rule, field, retext)
            local remove = tableRow:AddCell():AddButton("x##x" .. widgetId)
            addTooltip(remove, L("Take this condition off"))
            remove.OnClick = function()
                rule[field.id] = nil
                markChanged()
                redraw()
            end
        end
    end

    local free, labels = {}, {}
    for _, field in ipairs(Presets.fields) do
        if rule[field.id] == nil then
            free[#free + 1] = field
            labels[#labels + 1] = L(field.label)
        end
    end
    if #free > 0 then
        addTooltip(editPane:AddText(L("Add a condition:")), L("An item has to fit everything in a rule for it to count."))
        local picker = editPane:AddCombo("##add" .. ruleId)
        picker.SameLine = true
        picker.ItemWidth = 200
        picker.Options = labels
        picker.SelectedIndex = 0
        local addButton = editPane:AddButton(L("Add") .. "##add" .. ruleId)
        addButton.SameLine = true
        addButton.OnClick = function()
            local field = free[picker.SelectedIndex + 1]
            rule[field.id] = newValue(field)
            markChanged()
            redraw()
        end
    end
    local done = editPane:AddButton(L("Done") .. "##done" .. ruleId)
    done.OnClick = function()
        state.edit = nil
        redraw()
    end
    editPane:AddDummy(0, 6)
end

-- take ("always goes here") and skip ("never goes here") look the same
local function itemList(group, bagDraft, listKey, title)
    bagDraft[listKey] = bagDraft[listKey] or {}
    if not next(bagDraft[listKey]) then return end
    group:AddText(title)
    for templateId, label in pairs(bagDraft[listKey]) do
        group:AddBulletText(type(label) == "string" and label or templateId)
        local undo = group:AddButton(L("Undo") .. "##" .. listKey .. templateId)
        undo.SameLine = true
        undo.OnClick = function()
            bagDraft[listKey][templateId] = nil
            markChanged()
            repaint()
        end
    end
end

function fillPreview(tabPanel)
    local group, bagDraft = tabPanel.pv, state.draft
    clearChildren(group)
    if not bagDraft then return end
    if not state.preview then
        addNote(group, state.cfg.live and L("Looking through your inventory...") or L("Press Check again to see what would go here."))
    elseif #state.preview == 0 then
        addNote(group, L("Nothing you're carrying loose fits this bag right now."))
    end
    for i, entry in ipairs(state.preview or {}) do
        local ruleLine = entry.name .. (entry.n > 1 and (" x" .. entry.n) or "")
        if entry.other then ruleLine = ruleLine .. "  " .. L("(%s gets it first)", entry.other) end
        group:AddBulletText(ruleLine)
        local never = group:AddButton(L("Never put here") .. "##nv" .. i)
        never.SameLine = true
        addTooltip(never, L("Keeps this item out of this bag from now on. Counts for every copy of it."))
        never.OnClick = function()
            bagDraft.skip = bagDraft.skip or {}
            bagDraft.skip[entry.tpl] = entry.name
            if bagDraft.take then bagDraft.take[entry.tpl] = nil end
            markChanged()
            repaint()
        end
    end
    local bagInfo = currentBag()
    if bagInfo and bagInfo.native and next(bagDraft.skip or {}) then
        addNote(group, L("The game still drops %s in here when you pick them up. Never put here only stops sorting.",
            L(Presets.native[bagInfo.native].grabs)))
    end
    itemList(group, bagDraft, "take", L("Always goes here:"))
    itemList(group, bagDraft, "skip", L("Never goes here:"))

    if state.rest and #state.rest > 0 then
        local head = group:AddCollapsingHeader(L("Other loose items you could add (%d)##rest", #state.rest))
        for i, entry in ipairs(state.rest) do
            head:AddBulletText(entry.name .. (entry.n > 1 and (" x" .. entry.n) or ""))
            local always = head:AddButton(L("Always put here") .. "##al" .. i)
            always.SameLine = true
            addTooltip(always, L("This item goes in this bag from now on, whatever the rules say. Counts for every copy of it."))
            always.OnClick = function()
                bagDraft.take = bagDraft.take or {}
                bagDraft.take[entry.tpl] = entry.name
                if bagDraft.skip then bagDraft.skip[entry.tpl] = nil end
                markChanged()
                repaint()
            end
        end
    end
end

-- the rules a bag takes and the ones it blocks are drawn the same way. state.edit is "rules3", "block1"...
local function ruleList(editPane, bagDraft, listKey, addLabel, addTip)
    local entries = bagDraft[listKey]
    for i, rule in ipairs(entries) do
        local widgetId = listKey .. i
        local ruleLine = editPane:AddBulletText(Presets.ruleText(rule))
        local edit = editPane:AddButton((state.edit == widgetId and L("Close") or L("Change")) .. "##ed" .. widgetId)
        edit.SameLine = true
        edit.OnClick = function()
            state.edit = state.edit ~= widgetId and widgetId or nil
            redraw()
        end
        local removeButton = editPane:AddButton(L("Remove") .. "##del" .. widgetId)
        removeButton.SameLine = true
        removeButton.OnClick = function()
            table.remove(entries, i)
            state.edit = nil
            markChanged()
            redraw()
        end
        if state.edit == widgetId then ruleEditor(editPane, widgetId, rule, ruleLine) end
    end
    if #entries < Presets.MAX_RULES then
        local addButton = editPane:AddButton(addLabel .. "##add" .. listKey)
        addTooltip(addButton, addTip)
        addButton.OnClick = function()
            -- nothing to save until something gets picked
            entries[#entries + 1] = { type = {} }
            state.edit = listKey .. #entries
            redraw()
        end
    end
end

local function matchPreset(bagDraft)
    for i, preset in ipairs(allPresets()) do
        if isSame(bagDraft.rules or {}, preset.rules) then return i end
    end
end

local function moreOptions(editPane, bagDraft, bagInfo)
    if not foldHeader(editPane, "more", L("More options"), false) then return end
    local more = editPane

    local wares = more:AddCheckbox(L("Sell this bag's items with Sell All Wares"), bagDraft.wares == true)
    wares.OnChange = function(widget) bagDraft.wares = widget.Checked; markChanged() end
    addTooltip(wares, L("At a trader, the Sell All Wares button sells everything in this bag. Take an item out first to keep it."))

    local current = (bagDraft.prio or 50) < 40 and 1 or (bagDraft.prio or 50) >= 60 and 3 or 2
    local question = more:AddText(L("This bag wins over other bags:"))
    addTooltip(question, L("When two bags could both take an item, the one set higher gets it. If they're set the same, the bag with the more exact rule wins."))
    local radios = {}
    for i, level in ipairs(PRIO) do
        local radio = more:AddRadioButton(L(level[1]) .. "##prio" .. i, i == current)
        radio.SameLine = true
        radio.OnChange = function()
            for j, other in ipairs(radios) do other.Active = j == i end
            bagDraft.prio = level[2]
            markChanged()
        end
        radios[i] = radio
    end

    local special = more:AddCheckbox(L("Also take special finds"), bagDraft.special == true)
    special.OnChange = function(widget) bagDraft.special = widget.Checked; markChanged() end
    addTooltip(special, L("Special finds are class gear from Fade's mod and boss drops. Normally they stay loose so you notice them."))

    local paused = more:AddCheckbox(L("Pause this bag"), bagDraft.on == false)
    paused.OnChange = function(widget) bagDraft.on = not widget.Checked; markChanged() end
    addTooltip(paused, L("A paused bag keeps its items and rules but takes nothing new."))

    local kinds = { false, "potions", "scrolls", "ammo", "throwables", "coatings" }
    local choices, at = { L("Nothing") }, 0
    for i = 2, #kinds do
        choices[i] = L(Presets.native[kinds[i]].grabs)
        if bagInfo.native == kinds[i] then at = i - 1 end
    end
    local fillLabel = more:AddText(L("The game also fills it on pickup with:"))
    addTooltip(fillLabel, L("The game puts these in by itself, like its own pouches, and then it holds nothing else. Changing it swaps in a new bag with the same rules and contents, whatever doesn't fit goes to your inventory. A normal bag gets the plain look."))
    local picker = more:AddCombo("##native")
    picker.ItemWidth = 200
    picker.Options = choices
    picker.SelectedIndex = at
    local swap = more:AddButton(L("Change##native"))
    swap.SameLine = true
    swap.Disabled = true
    picker.OnChange = function(widget) swap.Disabled = widget.SelectedIndex == at end
    swap.OnClick = function()
        saveDraft(function()
            askServer("Share", { op = "native", bag = bagInfo.id, kind = kinds[picker.SelectedIndex + 1] or nil }, function(response)
                if response.ok then
                    setStatus(L("Swapped the bag, everything's moved over"))
                    Ext.Timer.WaitFor(1500, function() refresh(response.bag) end)
                end
            end)
        end)
    end
end

local function manageBag(editPane, bagDraft, bagInfo)
    if not foldHeader(editPane, "manage", L("Share, stop or delete"), false) then return end
    local more = editPane
    local others = {}
    for _, charInfo in ipairs(state.chars) do
        if charInfo.id ~= state.char and not charInfo.camp then others[#others + 1] = charInfo end
    end
    if #others > 0 then
        local choices = {}
        for i, charInfo in ipairs(others) do choices[i] = charInfo.name end
        local who = more:AddCombo("##copyto")
        who.ItemWidth = 200
        who.Options = choices
        who.SelectedIndex = 0
        local give = more:AddButton(L("Give them a copy"))
        give.SameLine = true
        addTooltip(give, L("Makes them a new bag with this bag's name, rules, never takes and settings. Nothing inside it gets copied."))
        give.OnClick = function()
            local target = others[who.SelectedIndex + 1]
            saveDraft(function()
                askServer("Share", { op = "copy", bag = bagInfo.id, to = target.id }, function(response)
                    if response.ok then
                        setStatus(response.text)
                        Ext.Timer.WaitFor(800, function() refresh() end)
                    end
                end)
            end)
        end
    end
    local presetName = more:AddInputText("##presetname", bagDraft.name or "")
    presetName.ItemWidth = 200
    presetName.Hint = L("Preset name")
    local keep = more:AddButton(L("Save as a preset"))
    keep.SameLine = true
    addTooltip(keep, L("Everyone in this save can then pick it when setting up a bag or under + New bag. Same name again updates it."))
    keep.OnClick = function()
        saveDraft(function()
            askServer("Share", { op = "preset", bag = bagInfo.id, name = presetName.Text }, function(response)
                if response.ok then
                    setStatus(response.text)
                    refresh()
                end
            end)
        end)
    end
    more:AddDummy(0, 6)

    -- two clicks, it throws away the rules and the Bag Rules item
    local stop = more:AddButton(L("Stop sorting into this bag##stop"))
    addTooltip(stop, bagInfo.native and L("Makes it a normal pouch again for good. The items stay in it, the rules and its Bag Rules item go.")
        or L("Makes it a normal bag again. The items stay in it, the rules and its Bag Rules item go."))
    local sure = false
    stop.OnClick = function()
        if not sure then
            sure = true
            stop.Label = L("Click again to stop sorting into it##stop")
            return
        end
        askServer("Smart", { bag = bagInfo.id, on = false }, function(response)
            if response.ok then
                state.bag, state.dirty = nil, false
                setStatus(L("That bag is a normal bag again"))
                refresh()
            end
        end)
    end

    local removeButton = more:AddButton(L("Delete this bag##delbag"))
    removeButton.SameLine = true
    addTooltip(removeButton, L("Everything in it goes to your inventory first, then the bag is gone. Sort Inventory puts those away again."))
    local sureDel = false
    removeButton.OnClick = function()
        if not sureDel then
            sureDel = true
            removeButton.Label = L("Click again to delete it##delbag")
            return
        end
        askServer("Smart", { bag = bagInfo.id, on = false, delete = true }, function(response)
            if response.ok then
                state.bag, state.dirty = nil, false
                setStatus(L("Deleted that bag, its items are in your inventory"))
                Ext.Timer.WaitFor(1200, refresh)
            end
        end)
    end
end

local function drawEditor(editPane, tabPanel)
    local bagDraft = state.draft
    local bagInfo = currentBag()
    tabPanel.pv = nil
    if state.making then return newBagForm(editPane) end
    if not bagDraft or not bagInfo then
        if currentChar() then addNote(editPane, L("Pick a bag on the left, or make one with + New bag.")) end
        return
    end

    editPane:AddText(L("Bag name"))
    local nameInput = editPane:AddInputText("##bagname", bagDraft.name or "")
    nameInput.SameLine = true
    nameInput.ItemWidth = 300
    nameInput.OnChange = function(widget)
        bagDraft.name, bagDraft.named = widget.Text, widget.Text ~= ""
        markChanged()
    end

    bagDraft.rules = bagDraft.rules or {}
    bagDraft.block = bagDraft.block or {}

    local takes = editPane:AddSeparatorText(L("What goes in this bag"))
    if bagInfo.native then
        addTooltip(takes, L("Built-in pouch: the game itself puts %s in here when you pick them up, and it can't hold anything else. Your rules can narrow it down, not widen it.",
            L(Presets.native[bagInfo.native].grabs)))
    end
    -- a fresh bag: the presets are the whole page, one click and it's set up
    if #bagDraft.rules == 0 and not state.edit then
        addNote(editPane, L("Click one and you're done. You can change it after."))
        presetPicker(editPane, bagDraft)
        editPane:AddDummy(0, 4)
        local ownButton = editPane:AddButton(L("Or make your own rule"))
        addTooltip(ownButton, L("Each rule is one kind of item this bag takes, like \"Potions\" or \"Weapons that are Longswords\". An item only needs to fit one rule."))
        ownButton.OnClick = function()
            bagDraft.rules[1] = { type = {} }
            state.edit = "rules1"
            redraw()
        end
        editPane:AddDummy(0, 6)
        moreOptions(editPane, bagDraft, bagInfo)
        manageBag(editPane, bagDraft, bagInfo)
        return
    end
    ruleList(editPane, bagDraft, "rules", L("+ Add a rule"),
        L("Each rule is one kind of item this bag takes, like \"Potions\" or \"Weapons that are Longswords\". An item only needs to fit one rule."))

    editPane:AddDummy(0, 6)
    if foldHeader(editPane, "presets", L("Start over from a preset"), false) then presetPicker(editPane, bagDraft) end

    local editingBlock = state.edit and state.edit:find("^block")
    if foldHeader(editPane, "block", #bagDraft.block > 0 and L("Never takes (%d)", #bagDraft.block) or L("Never takes"), editingBlock) then
        if #bagDraft.block == 0 then addNote(editPane, L("Keeps things out even when a rule above fits, like \"Anything Legendary\".")) end
        ruleList(editPane, bagDraft, "block", L("+ Add a block"),
            L("Works like a rule, but anything it fits stays out. Always put here still wins for single items."))
    end

    if foldHeader(editPane, "preview", state.preview and L("Preview (%d)", #state.preview) or L("Preview"), true) then
        local again = editPane:AddButton(L("Check again"))
        addTooltip(again, L("Loose items on this character, plus anything in their other bags that would move here."))
        again.OnClick = runPreview
        tabPanel.pv = editPane:AddGroup("preview")
        fillPreview(tabPanel)
    end

    editPane:AddDummy(0, 6)
    moreOptions(editPane, bagDraft, bagInfo)
    manageBag(editPane, bagDraft, bagInfo)
end

-- what a preset's button says when you hover it
local function presetTip(preset)
    if preset.tip then return L(preset.tip) end
    local lines = {}
    for _, rule in ipairs(preset.rules) do lines[#lines + 1] = Presets.ruleText(rule) end
    return table.concat(lines, "\n")
end

-- one button per preset, a few to a row. onPick gets the preset.
local function presetButtons(group, gridKey, list, onPick)
    local cols = 3
    local grid = group:AddTable("presets" .. gridKey, cols)
    local tableRow
    for i, preset in ipairs(list) do
        if (i - 1) % cols == 0 then tableRow = grid:AddRow() end
        local button = tableRow:AddCell():AddButton(L(preset.name) .. "##" .. gridKey .. i)
        local tipText = presetTip(preset)
        if tipText ~= "" then addTooltip(button, tipText) end
        button.OnClick = function() onPick(preset, button) end
    end
end

function presetPicker(editPane, bagDraft)
    local builtIn, myPresets = {}, {}
    for _, preset in ipairs(allPresets()) do
        if preset.mine then myPresets[#myPresets + 1] = preset elseif preset.id ~= "empty" then builtIn[#builtIn + 1] = preset end
    end
    -- with rules already there it takes a second click, so nobody wipes a bag by accident
    local armed, armedLabel
    local function pickPreset(preset, button)
        if #bagDraft.rules > 0 and not isSame(bagDraft.rules, preset.rules) and armed ~= button then
            if armed then armed.Label = armedLabel end
            armed, armedLabel = button, button.Label
            button.Label = L("Replace the rules? Click again") .. "##" .. button.Label:match("##(.*)$")
            return
        end
        bagDraft.rules = Presets.copy(preset.rules)
        bagDraft.prio = preset.prio
        bagDraft.wares = preset.wares == true
        bagDraft.block = Presets.copy(preset.block or {})
        bagDraft.special = preset.special == true
        -- a saved preset brings its whole setup along
        if preset.mine then
            bagDraft.take = Presets.copy(preset.take or {})
            bagDraft.skip = Presets.copy(preset.skip or {})
        end
        -- nil is a bag from before 1.0.25: could be the player's own name, so that stays
        if bagDraft.named == false then bagDraft.name = preset.label or L(preset.name) end
        state.edit = nil
        state.fold.presets = false
        markChanged()
        redraw()
    end
    presetButtons(editPane, "use", builtIn, pickPreset)
    if #myPresets == 0 then return end

    editPane:AddText(L("Saved by you:"))
    for i, preset in ipairs(myPresets) do
        local button = editPane:AddButton(preset.label .. "##mine" .. i)
        if i > 1 then button.SameLine = true end
        button.OnClick = function() pickPreset(preset, button) end
    end
    local choices = {}
    for i, preset in ipairs(myPresets) do choices[i] = preset.label end
    local which = editPane:AddCombo("##delwhich")
    which.ItemWidth = 200
    which.Options = choices
    which.SelectedIndex = 0
    local removeButton = editPane:AddButton(L("Delete preset##delpreset"))
    removeButton.SameLine = true
    local sureDel = false
    which.OnChange = function()
        sureDel = false
        removeButton.Label = L("Delete preset##delpreset")
    end
    removeButton.OnClick = function()
        if not sureDel then
            sureDel = true
            removeButton.Label = L("Click again to delete it##delpreset")
            return
        end
        askServer("Share", { op = "unpreset", id = myPresets[which.SelectedIndex + 1].id }, function(response)
            if response.ok then
                setStatus(response.text)
                refresh()
            end
        end)
    end
end

local function hostSettings(group)
    local server = state.server
    if server.mcm or not server.host then return end
    group:AddSeparatorText(L("Host settings"))
    addNote(group, L("Only the host sees these. They count for everyone in the game."))
    local settings = Presets.copy(server.settings or {})
    for _, tableRow in ipairs({
        { "enabled", L("Smart Bags is on") },
        { "sort_on_pickup", L("Sort things as soon as they're picked up") },
        { "starter_bags", L("Give new characters starter bags") },
        { "starter_companions", L("Starter bags for companions too") },
        { "keep_taken_out", L("Leave things you take out of a bag loose"),
            L("Off means they get sorted again when picked up, like anything else.") },
        { "sort_kept", L("Sort now puts those away too"),
            L("Turn this off to keep a torch or a potion loose even when you press Sort now.") },
        { "wares_lend", L("Take wares out of bags while trading"),
            L("So Sell All Wares can see them. Whatever you don't sell goes back in the bag after.") },
    }) do
        local checkbox = group:AddCheckbox(tableRow[2], settings[tableRow[1]] == true)
        checkbox.OnChange = function(widget) settings[tableRow[1]] = widget.Checked end
        if tableRow[3] then addTooltip(checkbox, tableRow[3]) end
    end
    local messages = group:AddCheckbox(L("Sort messages"), settings.notify ~= "Off")
    messages.OnChange = function(widget) settings.notify = widget.Checked and "Summary" or "Off" end
    local bagCap = group:AddSliderInt(L("Bags per character"), tonumber(settings.bag_cap) or Presets.CAP, 1, Presets.MAX_CAP)
    bagCap.ItemWidth = 200
    bagCap.OnChange = function(widget) settings.bag_cap = widget.Value[1] end
    local apply = group:AddButton(L("Save host settings"))
    apply.OnClick = function()
        askServer("Settings", { settings = settings }, function(response)
            if response.ok then
                setStatus(L("Host settings saved"))
                refresh()
            end
        end)
    end
end

-- nothing exists until Create bag, so what's picked so far sits in state.making
local function startNew()
    saveDraft()
    local charInfo = currentChar()
    -- a camp chest can't get a new bag, go back to whoever is being played
    if charInfo and charInfo.camp then
        state.char, state.bag = nil, nil
        refresh()
    end
    state.making = { style = 1, preset = "empty", native = false }
    redraw()
end

function newBagForm(editPane)
    local making, charInfo = state.making, currentChar()
    if not charInfo then return end
    editPane:AddSeparatorText(L("New Bag"))
    local bagCap = state.server.cap or Presets.CAP
    if #charInfo.bags >= bagCap then
        addNote(editPane, L("That's the most one character can carry (%d). Stop sorting into one or delete one under Share, stop or delete to make room.", bagCap))
        return
    end

    local list, choices, picked = { Presets.byId.empty }, { L("Empty, I'll set it up") }, 1
    for _, preset in ipairs(allPresets()) do
        if preset.id ~= "empty" then
            list[#list + 1] = preset
            choices[#list] = preset.label or L(preset.name)
            if preset.id == making.preset then picked = #list end
        end
    end
    local preset = list[picked]
    local native = making.native and preset.native ~= nil

    editPane:AddText(L("What should it hold?"))
    local holds = editPane:AddCombo("##newholds")
    holds.ItemWidth = 300
    holds.Options = choices
    holds.SelectedIndex = picked - 1
    holds.OnChange = function(widget)
        making.preset = list[widget.SelectedIndex + 1].id
        redraw()
    end
    if #preset.rules > 0 then addNote(editPane, presetTip(preset)) end
    if preset.native then
        local fill = editPane:AddCheckbox(L("Let the game fill it on pickup"), native)
        addTooltip(fill, L("Only for Potions & Elixirs, Scrolls, Ammo, Throwables and Coatings. Uses its own look and only exists while Smart Bags is installed. You can switch it under More options later."))
        fill.OnChange = function(widget)
            making.native = widget.Checked
            redraw()
        end
    end

    if not native then
        local styleNames = {}
        for i, style in ipairs(Presets.styles) do styleNames[i] = L(style.label) end
        editPane:AddText(L("Look:"))
        local look = editPane:AddCombo("##newstyle")
        look.ItemWidth = 300
        look.Options = styleNames
        look.SelectedIndex = making.style - 1
        look.OnChange = function(widget) making.style = widget.SelectedIndex + 1 end
    end

    -- "New Bag" for an empty one, so picking a preset afterwards also names it
    local ownName = picked == 1 and L("New Bag") or choices[picked]
    editPane:AddText(L("Bag name"))
    local nameInput = editPane:AddInputText("##newname", making.name or ownName)
    nameInput.ItemWidth = 300
    nameInput.OnChange = function(widget) making.name = widget.Text ~= "" and widget.Text or nil end

    editPane:AddDummy(0, 6)
    local create = editPane:AddButton(L("Create bag"))
    create.OnClick = function()
        if state.making ~= making then return end
        state.making = nil
        askServer("New", { char = charInfo.id, style = Presets.styles[making.style].id, preset = preset.id, native = native,
            name = making.name or ownName, named = making.name ~= nil }, function(response)
            if not response.bag then
                state.making = making
                return redraw()
            end
            setStatus(picked == 1 and L("Made a new bag, now pick what goes in it") or L("Made a %s bag", choices[picked]))
            -- it takes a moment to land
            Ext.Timer.WaitFor(500, function() refresh(response.bag, 10) end)
        end)
    end
    local cancel = editPane:AddButton(L("Cancel"))
    cancel.SameLine = true
    cancel.OnClick = function()
        state.making = nil
        redraw()
    end

    local plainBags = charInfo.plain or {}
    if #plainBags == 0 then return end
    editPane:AddDummy(0, 6)
    editPane:AddSeparator()
    editPane:AddText(L("Or use a bag you already carry:"))
    local plainNames = {}
    for i, plain in ipairs(plainBags) do plainNames[i] = plain.name end
    local which = editPane:AddCombo("##plain")
    which.ItemWidth = 300
    which.Options = plainNames
    which.SelectedIndex = 0
    local smart = editPane:AddButton(L("Turn into a smart bag"))
    smart.OnClick = function()
        askServer("Smart", { bag = plainBags[which.SelectedIndex + 1].id, on = true }, function(response)
            if not response.ok then return end
            state.making = nil
            refresh(response.bag)
        end)
    end
end

-- one entry per character: { name, bags }
local function savedSets()
    local ok, saved = pcall(Ext.Json.Parse, Ext.IO.LoadFile(BAG_FILE) or "")
    return ok and type(saved) == "table" and saved.sets or {}
end

-- oldest first
local function bagSet(charInfo)
    local list = {}
    for _, bagInfo in ipairs(charInfo.bags) do
        local entry = Presets.clean(bagInfo.data)
        entry.n, entry.style, entry.native = bagInfo.data.n or 0, bagInfo.style, bagInfo.native
        list[#list + 1] = entry
    end
    table.sort(list, function(first, second) return first.n < second.n end)
    for _, entry in ipairs(list) do entry.n = nil end
    return { name = charInfo.name, bags = list }
end

local function loadBags(charInfo, bags)
    if state.loading then return end
    local counts = { added = 0, there = 0, full = 0 }
    -- one at a time, all of them together could be too big for a net message
    local function loadNext(i)
        local entry = bags[i]
        if entry then
            askServer("Share", { op = "load", to = charInfo.id, data = entry, style = entry.style, native = entry.native }, function(response)
                if response.result then
                    counts[response.result] = counts[response.result] + 1
                    return loadNext(i + 1)
                end
                state.loading = nil
                refresh()
            end)
            return
        end
        local lines = {}
        if counts.there == #bags then
            lines[1] = L("You already have every saved bag (%d), so nothing was added.", #bags)
        else
            if counts.added == 1 then
                lines[1] = L("Added 1 bag to %s.", charInfo.name)
            elseif counts.added > 1 then
                lines[1] = L("Added %d bags to %s.", counts.added, charInfo.name)
            end
            if counts.there > 0 then lines[#lines + 1] = L("You already had %d of the saved bags.", counts.there) end
            if counts.full > 0 then
                lines[#lines + 1] = L("%d of them didn't fit, because %s can't carry more smart bags. Pick another character and click Load my bags again.",
                    counts.full, charInfo.name)
            end
        end
        state.loading, state.fileText = nil, table.concat(lines, " ")
        -- the last ones take a moment to land
        Ext.Timer.WaitFor(800, function() refresh() end)
    end
    state.loading = true
    redraw(true)
    saveDraft(function() loadNext(1) end)
end

local function setNames(sets)
    local names = {}
    for i, set in ipairs(sets) do names[i] = string.format("%s (%d)", set.name, #set.bags) end
    return names
end

local function savedText(sets)
    if #sets == 0 then return L("Nothing saved yet.") end
    return L("Saved on this PC: %s", table.concat(setNames(sets), ", "))
end

local function bagFile(group, charInfo)
    group:AddDummy(0, 10)
    group:AddSeparator()
    addNote(group, L("Want these bags in another campaign? Save them here, then open this window in the other campaign and load them. Names, rules and looks come along, the items inside stay here."))
    local sets = savedSets()
    local saveButton = group:AddButton(L("Save my bags"))
    addTooltip(saveButton, L("Saves the bags of %s to a file on this PC. The bags themselves don't change.", charInfo.name))
    saveButton.Disabled = state.loading or #charInfo.bags == 0
    local picker
    if #sets > 1 then
        picker = group:AddCombo("##savedsets")
        picker.Options = setNames(sets)
        picker.SelectedIndex = 0
        for i, set in ipairs(sets) do if set.name == charInfo.name then picker.SelectedIndex = i - 1 end end
        addTooltip(picker, L("Whose bags to load"))
    end
    local loadButton = group:AddButton(L("Load my bags"))
    addTooltip(loadButton, L("Gives %s new bags with the saved names, rules and looks. The bags you already have don't change.", charInfo.name))
    loadButton.Disabled = state.loading or #sets == 0
    loadButton.OnClick = function() loadBags(charInfo, sets[picker and picker.SelectedIndex + 1 or 1].bags) end

    local info = addNote(group, state.fileText or savedText(sets))
    if state.fileText then info:SetColor("Text", GREEN) end
    -- easy to click by mistake in the new campaign, that would wipe what you came to load
    local place = #sets + 1
    for i, set in ipairs(sets) do if set.name == charInfo.name then place = i end end
    local sure = place > #sets
    saveButton.OnClick = function()
        if not sure then
            sure = true
            info.Label = L("Click Save my bags again to replace what's saved for %s.", charInfo.name)
            info:SetColor("Text", RED)
            return
        end
        saveDraft(function()
            sets[place] = bagSet(currentChar() or charInfo)
            Ext.IO.SaveFile(BAG_FILE, Ext.Json.Stringify({ v = 1, sets = sets }))
            state.fileText = savedText(sets) .. ". " .. L("Now load your other campaign, open this window there and click Load my bags.")
            redraw(true)
        end)
    end
end

local function bagList(group)
    local charInfo = currentChar()
    if not charInfo then
        addNote(group, L("No characters you can edit."))
        return
    end

    local bagCap = state.server.cap or Presets.CAP
    if charInfo.camp then
        group:AddSeparatorText(L("Bags in the camp chest"))
    else
        group:AddSeparatorText(L("Bags (%d of %d)", #charInfo.bags, bagCap))
    end
    for _, bagInfo in ipairs(charInfo.bags) do
        local itemCount = bagInfo.count or 0
        local countText = itemCount == 1 and L("%d item", itemCount) or L("%d items", itemCount)
        if bagInfo.data.on == false then countText = L("%s, paused", countText) end
        local tableRow = group:AddSelectable(string.format("%s (%s)##bag%s", bagInfo.data.name, countText, bagInfo.id))
        tableRow.Selected = bagInfo.id == state.bag and not state.making
        tableRow.OnClick = function()
            local wasMaking = state.making ~= nil
            state.making = nil
            if bagInfo.id == state.bag then return redraw(not wasMaking) end
            saveDraft(function()
                state.bag, state.preview, state.rest = bagInfo.id, nil, nil
                refresh(bagInfo.id)
            end)
        end
    end
    if charInfo.camp then return end
    if #charInfo.bags == 0 then addNote(group, L("No smart bags yet. Make one here, or cast Summon Bag.")) end
    group:AddDummy(0, 6)
    local full = #charInfo.bags >= bagCap
    local button = group:AddButton(L("+ New bag"))
    button.Disabled = full
    button.OnClick = startNew
    if full then
        addNote(group, L("That's the most one character can carry (%d). Stop sorting into one or delete one under Share, stop or delete to make room.", bagCap))
    end

    local kept = charInfo.kept or 0
    if kept > 0 then
        group:AddDummy(0, 10)
        addNote(group, kept == 1 and L("%d item you took out by hand stays out when you pick things up.", kept)
            or L("%d items you took out by hand stay out when you pick things up.", kept))
        local forget = group:AddButton(L("Let them sort again"))
        forget.OnClick = function()
            askServer("Kept", { char = charInfo.id, clear = true }, function() refresh() end)
        end
    end
    bagFile(group, charInfo)
end

function render(leftOnly)
    for _, tabPanel in ipairs(panels) do
        local choices, selected = {}, 0
        for i, charInfo in ipairs(state.chars) do
            choices[i] = charInfo.mine and charInfo.name or L("%s (not yours)", charInfo.name)
            if charInfo.id == state.char then selected = i - 1 end
        end
        tabPanel.chars.Options = choices
        tabPanel.chars.SelectedIndex = selected
        tabPanel.chars.Visible = #state.chars > 1
        tabPanel.status.Label = state.status
        clearChildren(tabPanel.left)
        bagList(tabPanel.left)
        if not leftOnly then
            clearChildren(tabPanel.right)
            drawEditor(tabPanel.right, tabPanel)
            clearChildren(tabPanel.host)
            hostSettings(tabPanel.host)
        end
    end
end

local function sortReply(response)
    if response.count then setStatus(response.count == 0 and L("Nothing to sort") or L("Checking %d items...", response.count)) end
    Ext.Timer.WaitFor(1500, function() refresh() end)
end

local function addPanel(parent)
    local tabPanel = {}
    local sort = parent:AddButton(L("Sort my bags now"))
    addTooltip(sort, L("Puts loose items from this character's inventory into the right bags."))
    sort.OnClick = function() saveDraft(function() askServer("Sort", { char = state.char }, sortReply) end) end
    tabPanel.chars = parent:AddCombo(L("Character"))
    tabPanel.chars.SameLine = true
    tabPanel.chars.ItemWidth = 200
    tabPanel.chars.Visible = false
    tabPanel.chars.OnChange = function(widget)
        local charInfo = state.chars[widget.SelectedIndex + 1]
        if charInfo and charInfo.id ~= state.char then
            saveDraft(function()
                state.char, state.bag, state.preview, state.rest, state.making = charInfo.id, nil, nil, nil, nil
                refresh()
            end)
        end
    end
    tabPanel.saved = parent:AddText("")
    tabPanel.saved.SameLine = true
    tabPanel.status = parent:AddText(state.status)
    tabPanel.status.TextWrapPos = 0

    -- shown until it's dismissed, then it's gone for good on this PC
    if state.cfg.intro then
        local how = parent:AddGroup("intro")
        how:AddSeparatorText(L("How it works"))
        how:AddBulletText(L("Each bag on the left has a list of what goes in it."))
        how:AddBulletText(L("Anything you pick up drops into the right bag by itself. Sort my bags now does what's already loose."))
        how:AddBulletText(L("Click a bag to change what it takes, or make another one with + New bag."))
        how:AddBulletText(L("Something you take out by hand stays out until you sort again."))
        local ok = how:AddButton(L("Got it"))
        ok.OnClick = function()
            state.cfg.intro = false
            saveCfg()
            for _, other in ipairs(panels) do
                if other.intro then other.intro.Visible = false end
            end
        end
        how:AddDummy(0, 4)
        tabPanel.intro = how
    end

    local header = parent:AddCollapsingHeader(L("Settings"))
    local mute = header:AddCheckbox(L("Show a message after sorting"), not state.cfg.mute)
    mute.OnChange = function(widget)
        state.cfg.mute = not widget.Checked
        saveCfg()
        refresh()
    end
    local openOnSort = header:AddCheckbox(L("Open this window when I cast Sort Inventory"), state.cfg.sortList)
    openOnSort.OnChange = function(widget)
        state.cfg.sortList = widget.Checked
        saveCfg()
    end
    local live = header:AddCheckbox(L("Update the preview while I edit"), state.cfg.live)
    addTooltip(live, L("Turn off if the window feels slow with a very full inventory. Check again still works."))
    live.OnChange = function(widget)
        state.cfg.live = widget.Checked
        saveCfg()
        if widget.Checked then runPreview() end
    end
    local sortAll = header:AddButton(L("Sort all my characters"))
    sortAll.OnClick = function() saveDraft(function() askServer("Sort", { all = true }, sortReply) end) end
    local reload = header:AddButton(L("Reload"))
    reload.SameLine = true
    addTooltip(reload, L("Reads the bags from the game again."))
    reload.OnClick = function() saveDraft(function() refresh() end) end
    tabPanel.host = header:AddGroup("host")
    parent:AddDummy(0, 4)

    local layout = parent:AddTable("SmartBagsLayout", 2)
    layout:AddColumn("Bags", "WidthFixed", 320)
    layout:AddColumn("Edit", "WidthStretch")
    local tableRow = layout:AddRow()
    tabPanel.left = tableRow:AddCell():AddChildWindow("SmartBagsList")
    tabPanel.right = tableRow:AddCell():AddChildWindow("SmartBagsEditor")
    panels[#panels + 1] = tabPanel
    return tabPanel
end

local window

local function showWindow(pickBag)
    if not window then
        window = Lang.font(Ext.IMGUI.NewWindow("Smart Bags"))
        window.Closeable = true
        -- 900x620 looked tiny at 1440p, so start at a share of the screen; players can still resize it
        local viewport = Ext.IMGUI.GetViewportSize()
        local width, height = math.max(900, viewport[1] * 0.55), math.max(620, viewport[2] * 0.65)
        -- runs once per session (window is only made once), so a resize sticks until the next load
        window:SetSize({ math.min(width, viewport[1] * 0.95), math.min(height, viewport[2] * 0.9) }, "Always")
        window.OnClose = function()
            state.making = nil
            saveDraft()
        end
        addPanel(window)
    end
    window.Open = true
    window.Visible = true
    refresh(pickBag)
end

local function toggleWindow()
    if window and window.Open then
        state.making = nil
        saveDraft()
        window.Open = false
        window.Visible = false
    else
        showWindow()
    end
end

if not MCM and Ext.Mod.IsModLoaded("755a8a72-407f-4f0d-9a33-274ac0f0b53d") then
    Ext.Utils.PrintWarning("[SmartBags] MCM loads after Smart Bags, so there's no Bags tab. Move MCM above it.")
end

-- MCM is optional. If it's there we also live in its Bags tab and use its keybind.
if MCM then
    MCM.InsertModMenuTab(Ext.Loca.GetTranslatedString("h9a01c98ag065fg4d3bgb876g05ac708803d2", "Bags"), function(tab)
        addPanel(tab)
        if ready then refresh() else redraw() end
    end)

    MCM.Keybinding.SetCallback("open_window", toggleWindow)
    -- MCM can't stop the key reaching the game, and plain B opens Illithid Powers
    Ext.Events.KeyInput:Subscribe(function(keyEvent)
        if tostring(keyEvent.Key) ~= "B" then return end
        local ctrl, shift = false, false
        for _, modifier in pairs(keyEvent.Modifiers or {}) do
            modifier = tostring(modifier)
            if modifier:find("Ctrl") then ctrl = true end
            if modifier:find("Shift") then shift = true end
        end
        if ctrl and shift then pcall(function() keyEvent:PreventAction() end) end
    end)

    MCM.EventButton.RegisterCallback("sort_now", function()
        askServer("Sort", { all = true }, function(response)
            if response.error then
                MCM.EventButton.ShowFeedback("sort_now", response.error, "error")
            else
                MCM.EventButton.ShowFeedback("sort_now", L("Checking %d items", response.count or 0), "success")
            end
        end)
    end)

    MCM.EventButton.RegisterCallback("new_bag", function()
        showWindow()
        startNew()
    end)
else
    Ext.Events.KeyInput:Subscribe(function(keyEvent)
        if keyEvent.Event ~= "KeyDown" or keyEvent.Repeat then return end
        if tostring(keyEvent.Key) ~= "B" then return end
        local ctrl, shift = false, false
        for _, modifier in pairs(keyEvent.Modifiers or {}) do
            modifier = tostring(modifier)
            if modifier == "LCtrl" or modifier == "RCtrl" then ctrl = true end
            if modifier == "LShift" or modifier == "RShift" then shift = true end
        end
        if ctrl and shift then
            toggleWindow()
            -- B on its own opens Illithid Powers
            pcall(function() keyEvent:PreventAction() end)
        end
    end)
end

-- Escape closes the window, and the game doesn't also open its menu. On with or without MCM.
-- MCM closes its own, but the new bag form in the Bags tab has to go too
Ext.Events.KeyInput:Subscribe(function(keyEvent)
    if keyEvent.Event ~= "KeyDown" or keyEvent.Repeat or tostring(keyEvent.Key) ~= "ESCAPE" then return end
    if state.making then
        state.making = nil
        redraw()
    end
    if window and window.Open then
        saveDraft()
        window.Open = false
        pcall(function() keyEvent:PreventAction() end)
    end
end)

Net.Toast:SetHandler(function(message)
    if type(message) == "table" and message.text then setStatus(message.text) end
end)

-- from the server: a bag was opened, a Bag Rules item was used, or Sort Inventory was cast
Net.Opened:SetHandler(function(message)
    if type(message) ~= "table" then return end
    local isUp = window and window.Open
    if message.open then
        if message.list and not message.bag and not state.cfg.sortList then return end
    elseif not isUp or not message.bag then
        -- opening a bag only follows along when the window is already up
        return
    end
    if message.open then state.making = nil end
    saveDraft(function()
        if message.char and message.char ~= state.char then state.char, state.bag = message.char, nil end
        if message.bag and message.bag ~= state.bag then state.bag, state.preview, state.rest = message.bag, nil, nil end
        if message.making then startNew() end
        if isUp then refresh(message.bag) else showWindow(message.bag) end
    end)
end)

local function setNames(nameList)
    if type(nameList) ~= "table" then return end
    for handle, translated in pairs(nameList) do
        if type(handle) == "string" and handle:find("^ResStr_") and type(translated) == "string" then Ext.Loca.UpdateTranslatedString(handle, translated) end
    end
end
Net.Names:SetHandler(setNames)

Ext.Events.GameStateChanged:Subscribe(function(stateEvent)
    local toState = tostring(stateEvent.ToState)
    if toState == "Running" then
        ready = true
        Net.Names:RequestToServer({ mute = state.cfg.mute }, setNames)
        -- MCM only builds the tab once, so after loading another save it'd still show the old one
        if #panels > 0 then refresh() end
    elseif toState == "Menu" or toState == "UnloadSession" or toState == "LoadSession" then
        ready = false
        state.chars, state.char, state.bag, state.draft, state.draftOf, state.dirty, state.edit, state.making = {}, nil, nil, nil, nil, false, nil, nil
        state.loading, state.fileText = nil, nil
    end
end)

-- SE queues clicks for IMGUI from the start and only plays them once something exists there.
-- without MCM our window was the first thing, so world clicks from before it opened landed in it
Ext.IMGUI.EnableDemo(false)
