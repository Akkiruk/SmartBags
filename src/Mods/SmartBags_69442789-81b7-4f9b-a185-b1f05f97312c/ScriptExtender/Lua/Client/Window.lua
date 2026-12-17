local CFG = "SmartBags/client.json"

local S = {
    chars = {},
    char = nil,
    bag = nil,
    draft = nil,
    draftOf = nil,
    dirty = false,
    edit = nil,  -- index of the rule that's open for changing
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
    local ok, cfg = pcall(Ext.Json.Parse, raw or "")
    if ok and type(cfg) == "table" then
        for k, v in pairs(S.cfg) do
            if type(cfg[k]) == type(v) then S.cfg[k] = cfg[k] end
        end
    end
end

local function saveCfg()
    Ext.IO.SaveFile(CFG, Ext.Json.Stringify(S.cfg))
end

local function clear(g)
    for _, c in ipairs(g.Children) do c:Destroy() end
end

-- grey help text that wraps at the pane edge instead of running off it
local function note(parent, text)
    local t = parent:AddText(text)
    t.TextWrapPos = 0
    t:SetColor("Text", GREY)
    return t
end

local function tip(w, text)
    local t = w:Tooltip():AddText(text)
    t.TextWrapPos = 420
    return w
end

local function curChar()
    for _, c in ipairs(S.chars) do
        if c.id == S.char then return c end
    end
end

local function curBag()
    local c = curChar()
    for _, b in ipairs(c and c.bags or {}) do
        if b.id == S.bag then return b end
    end
end

local function setStatus(text)
    S.status = text or ""
    for _, p in ipairs(panels) do p.status.Label = S.status end
end

local shown = 0
local function showSaved(text)
    shown = shown + 1
    local mine = shown
    for _, p in ipairs(panels) do
        p.saved.Label = text
        p.saved:SetColor("Text", text == L("Not saved") and RED or GREEN)
    end
    if text ~= L("Saved") then return end
    Ext.Timer.WaitFor(3000, function()
        if mine ~= shown then return end
        for _, p in ipairs(panels) do p.saved.Label = "" end
    end)
end

local render, refresh, fillPreview, presetPicker

-- the built-in presets plus the ones people saved from their own bags
local function allPresets()
    local list = {}
    for _, p in ipairs(Presets.list) do list[#list + 1] = p end
    for _, p in ipairs(S.server.mine or {}) do
        local q = Presets.copy(p)
        q.mine, q.label = true, p.name
        q.name = L("Saved: %s", p.name)
        list[#list + 1] = q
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
        local l = pending
        pending = nil
        render(l)
    end)
end

local function repaint()
    Ext.Timer.WaitFor(1, function()
        for _, p in ipairs(panels) do
            if p.pv then fillPreview(p) end
        end
    end)
end

local function ask(ch, data, cb)
    Net[ch]:RequestToServer(data, function(r)
        r = type(r) == "table" and r or {}
        if r.error then setStatus(L("Error: %s", (tostring(r.error):gsub("^%l", string.upper)))) end
        if cb then cb(r) end
    end)
end

local function runPreview()
    local bag, d = curBag(), S.draft
    if not bag or not d then return end
    ask("Preview", { bag = bag.id, data = d }, function(r)
        if not r.items then return end
        S.preview, S.rest = r.items, r.rest or {}
        for _, p in ipairs(panels) do
            if p.pv then fillPreview(p) end
        end
    end)
end

local token = 0

local function save(cb)
    local bag, d = curBag(), S.draft
    if not (S.dirty and bag and d) then
        if cb then cb() end
        return
    end
    local mine = token
    showSaved(L("Saving..."))
    ask("Save", { bag = bag.id, data = d }, function(r)
        if r.ok then
            -- typed more while it was on the way, the next save picks that up
            if mine == token then S.dirty = false end
            bag.data = r.data
            showSaved(L("Saved"))
            redraw(true)
        else
            showSaved(L("Not saved"))
        end
        if cb then cb() end
    end)
end

-- edits save themselves once you stop for a moment, and right away when you switch or close
local function changed()
    S.dirty = true
    token = token + 1
    local mine = token
    Ext.Timer.WaitFor(600, function()
        if mine ~= token then return end
        save()
        if S.cfg.live then runPreview() end
    end)
end

function refresh(pick)
    ask("List", { mute = S.cfg.mute, char = S.char }, function(r)
        if not r.chars then return end
        S.chars = r.chars
        S.server = { cap = r.cap, mcm = r.mcm, host = r.host, settings = r.settings or {}, mine = r.mine or {} }
        if pick then S.bag = pick end
        if not curChar() then
            S.char = nil
            for _, c in ipairs(S.chars) do
                if c.id == r.current then S.char = c.id end
            end
            S.char = S.char or (S.chars[1] and S.chars[1].id)
        end
        local c = curChar()
        if not curBag() then S.bag = c and c.bags[1] and c.bags[1].id end
        local b = curBag()
        -- the server drops rules with nothing picked yet, so an open rule keeps the local draft
        if not b then
            S.draft, S.draftOf, S.edit = nil, nil, nil
        elseif S.draftOf ~= b.id or not (S.dirty or S.edit) then
            if S.draftOf ~= b.id then S.edit = nil end
            S.draft, S.draftOf, S.dirty = Presets.copy(b.data), b.id, false
            S.preview, S.rest = nil, nil
        end
        redraw()
        if S.cfg.live then runPreview() end
    end)
end

local function allTags()
    if not tagNames then
        tagNames = {}
        for _, g in pairs(Ext.StaticData.GetAll("Tag")) do
            local t = Ext.StaticData.Get(g, "Tag")
            if t and t.Name and t.Name ~= "" then tagNames[#tagNames + 1] = t.Name end
        end
        table.sort(tagNames)
    end
    return tagNames
end

local function same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do
        if not same(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

local function setPicker(parent, id, f, value, after)
    -- the short lists are ticked right there in the rule, a popup you first have to find lost people
    if f.kind == "set" then
        local function relabel()
            changed()
            if after then after() end
        end
        local cols = #f.opts > 6 and 3 or #f.opts
        local grid = parent:AddTable("grid" .. id, cols)
        local row
        local boxes = {}
        for i, o in ipairs(f.opts) do
            if (i - 1) % cols == 0 then row = grid:AddRow() end
            local cb = row:AddCell():AddCheckbox(L(o[2]) .. "##" .. id .. o[1], value[o[1]] == true)
            boxes[o[1]] = cb
            cb.OnChange = function(w)
                value[o[1]] = w.Checked or nil
                -- Anything and a real kind don't mix, picking one clears the other
                if w.Checked and o[1] == "any" then
                    for k, b in pairs(boxes) do
                        if k ~= "any" then value[k], b.Checked = nil, false end
                    end
                elseif w.Checked and value.any then
                    value.any, boxes.any.Checked = nil, false
                end
                relabel()
            end
        end
        return
    end

    local btn = parent:AddButton(Presets.fieldText(f, value) .. "##" .. id)
    local pop = parent:AddPopup("pop" .. id)
    btn.OnClick = function() pop:Open() end
    local function relabel()
        btn.Label = Presets.fieldText(f, value) .. "##" .. id
        changed()
        if after then after() end
    end

    -- tags: there are hundreds, so search first
    local search = pop:AddInputText(L("Search") .. "##" .. id, "")
    local hits = pop:AddGroup("hits" .. id)
    local function fill()
        clear(hits)
        local q = search.Text:lower()
        local n = 0
        for name in pairs(value) do
            local cb = hits:AddCheckbox(name .. "##" .. id .. "on" .. name, true)
            cb.OnChange = function(w) value[name] = w.Checked or nil; relabel() end
        end
        if #q < 2 then
            hits:AddText(L("Type at least 2 letters"))
            return
        end
        for _, name in ipairs(allTags()) do
            if n >= 40 then
                hits:AddText(L("...more, keep typing"))
                break
            end
            if not value[name] and name:lower():find(q, 1, true) then
                local cb = hits:AddCheckbox(name .. "##" .. id .. name, false)
                cb.OnChange = function(w) value[name] = w.Checked or nil; relabel() end
                n = n + 1
            end
        end
    end
    search.OnChange = fill
    fill()
end

-- the value part of one condition row, it sits in its own table cell
local function fieldWidget(parent, id, rule, f, after)
    local v = rule[f.id]
    local function bump()
        changed()
        if after then after() end
    end
    if f.kind == "set" or f.kind == "tags" then
        setPicker(parent, id, f, v, after)
    elseif f.kind == "pick" then
        local combo = parent:AddCombo("##" .. id)
        combo.ItemWidth = 160
        local names, sel = {}, 0
        for i, o in ipairs(f.opts) do
            names[i] = L(o[2])
            if o[1] == v then sel = i - 1 end
        end
        combo.Options = names
        combo.SelectedIndex = sel
        combo.OnChange = function(w)
            rule[f.id] = f.opts[w.SelectedIndex + 1][1]
            bump()
        end
    elseif f.kind == "range" then
        for i, k in ipairs({ "min", "max" }) do
            local word = parent:AddText(k == "min" and L("from") or L("to"))
            word.SameLine = i > 1
            local start = v[k] or (k == "min" and f.lo or f.hi)
            local w = f.float and parent:AddInputScalar("##" .. id .. k, start) or parent:AddInputInt("##" .. id .. k, start)
            w.SameLine = true
            w.ItemWidth = 90
            w.OnChange = function(x)
                v[k] = x.Value[1]
                bump()
            end
        end
    else
        local t = parent:AddInputText("##" .. id, v or "")
        t.ItemWidth = 220
        t.OnChange = function(w)
            rule[f.id] = w.Text
            bump()
        end
    end
end

local function newValue(f)
    if f.kind == "set" or f.kind == "tags" then return {} end
    if f.kind == "pick" then return f.opts[1][1] end
    if f.kind == "range" then return { min = f.lo, max = f.hi } end
    return ""
end

-- a section that stays open or shut across redraws, which collapsing headers don't
local function fold(R, key, label, default)
    S.fold = S.fold or {}
    local open = S.fold[key]
    if open == nil then open = default and true or false end
    local b = R:AddButton((open and "- " or "+ ") .. label .. "##fold" .. key)
    b.OnClick = function()
        S.fold[key] = not open
        redraw()
    end
    return open
end

local function ruleEditor(R, i, rule, line)
    local function retext() line.Label = Presets.ruleText(rule) end
    local t = R:AddTable("cond" .. i, 3)
    t:AddColumn("What", "WidthFixed", 170)
    t:AddColumn("Value", "WidthStretch")
    t:AddColumn("Remove", "WidthFixed", 30)
    for _, f in ipairs(Presets.fields) do
        if rule[f.id] ~= nil then
            local id = "r" .. i .. f.id
            local row = t:AddRow()
            local label = row:AddCell():AddText(L(f.label))
            if f.tip then tip(label, L(f.tip)) end
            fieldWidget(row:AddCell(), id, rule, f, retext)
            local x = row:AddCell():AddButton("x##x" .. id)
            tip(x, L("Take this condition off"))
            x.OnClick = function()
                rule[f.id] = nil
                changed()
                redraw()
            end
        end
    end

    local free, labels = {}, {}
    for _, f in ipairs(Presets.fields) do
        if rule[f.id] == nil then
            free[#free + 1] = f
            labels[#labels + 1] = L(f.label)
        end
    end
    if #free > 0 then
        tip(R:AddText(L("Add a condition:")), L("An item has to fit everything in a rule for it to count."))
        local pick = R:AddCombo("##add" .. i)
        pick.SameLine = true
        pick.ItemWidth = 200
        pick.Options = labels
        pick.SelectedIndex = 0
        local add = R:AddButton(L("Add") .. "##add" .. i)
        add.SameLine = true
        add.OnClick = function()
            local f = free[pick.SelectedIndex + 1]
            rule[f.id] = newValue(f)
            changed()
            redraw()
        end
    end
    local done = R:AddButton(L("Done") .. "##done" .. i)
    done.OnClick = function()
        S.edit = nil
        redraw()
    end
    R:AddDummy(0, 6)
end

-- take ("always goes here") and skip ("never goes here") look the same
local function itemList(G, d, key, title)
    d[key] = d[key] or {}
    if not next(d[key]) then return end
    G:AddText(title)
    for tpl, label in pairs(d[key]) do
        G:AddBulletText(type(label) == "string" and label or tpl)
        local undo = G:AddButton(L("Undo") .. "##" .. key .. tpl)
        undo.SameLine = true
        undo.OnClick = function()
            d[key][tpl] = nil
            changed()
            repaint()
        end
    end
end

function fillPreview(p)
    local G, d = p.pv, S.draft
    clear(G)
    if not d then return end
    if not S.preview then
        note(G, S.cfg.live and L("Looking through your inventory...") or L("Press Check again to see what would go here."))
    elseif #S.preview == 0 then
        note(G, L("Nothing you're carrying loose fits this bag right now."))
    end
    for i, it in ipairs(S.preview or {}) do
        local line = it.name .. (it.n > 1 and (" x" .. it.n) or "")
        if it.other then line = line .. "  " .. L("(%s gets it first)", it.other) end
        G:AddBulletText(line)
        local never = G:AddButton(L("Never put here") .. "##nv" .. i)
        never.SameLine = true
        tip(never, L("Keeps this item out of this bag from now on. Counts for every copy of it."))
        never.OnClick = function()
            d.skip = d.skip or {}
            d.skip[it.tpl] = it.name
            if d.take then d.take[it.tpl] = nil end
            changed()
            repaint()
        end
    end
    local bag = curBag()
    if bag and bag.native and next(d.skip or {}) then
        note(G, L("The game still drops %s in here when you pick them up. Never put here only stops sorting.",
            L(Presets.native[bag.native].grabs)))
    end
    itemList(G, d, "take", L("Always goes here:"))
    itemList(G, d, "skip", L("Never goes here:"))

    if S.rest and #S.rest > 0 then
        local head = G:AddCollapsingHeader(L("Other loose items you could add (%d)##rest", #S.rest))
        for i, it in ipairs(S.rest) do
            head:AddBulletText(it.name .. (it.n > 1 and (" x" .. it.n) or ""))
            local always = head:AddButton(L("Always put here") .. "##al" .. i)
            always.SameLine = true
            tip(always, L("This item goes in this bag from now on, whatever the rules say. Counts for every copy of it."))
            always.OnClick = function()
                d.take = d.take or {}
                d.take[it.tpl] = it.name
                if d.skip then d.skip[it.tpl] = nil end
                changed()
                repaint()
            end
        end
    end
end

-- the rules a bag takes and the ones it blocks are drawn the same way. S.edit is "rules3", "block1"...
local function ruleList(R, d, key, addLabel, addTip)
    local list = d[key]
    for i, rule in ipairs(list) do
        local id = key .. i
        local line = R:AddBulletText(Presets.ruleText(rule))
        local ed = R:AddButton((S.edit == id and L("Close") or L("Change")) .. "##ed" .. id)
        ed.SameLine = true
        ed.OnClick = function()
            S.edit = S.edit ~= id and id or nil
            redraw()
        end
        local del = R:AddButton(L("Remove") .. "##del" .. id)
        del.SameLine = true
        del.OnClick = function()
            table.remove(list, i)
            S.edit = nil
            changed()
            redraw()
        end
        if S.edit == id then ruleEditor(R, id, rule, line) end
    end
    if #list < Presets.MAX_RULES then
        local add = R:AddButton(addLabel .. "##add" .. key)
        tip(add, addTip)
        add.OnClick = function()
            -- nothing to save until something gets picked
            list[#list + 1] = { type = {} }
            S.edit = key .. #list
            redraw()
        end
    end
end

local function matchPreset(d)
    for i, pr in ipairs(allPresets()) do
        if same(d.rules or {}, pr.rules) then return i end
    end
end

local function moreOptions(R, d, bag)
    if not fold(R, "more", L("More options"), false) then return end
    local more = R

    local wares = more:AddCheckbox(L("Sell this bag's items with Sell All Wares"), d.wares == true)
    wares.OnChange = function(w) d.wares = w.Checked; changed() end
    tip(wares, L("At a trader, the Sell All Wares button sells everything in this bag. Take an item out first to keep it."))

    local cur = (d.prio or 50) < 40 and 1 or (d.prio or 50) >= 60 and 3 or 2
    local q = more:AddText(L("This bag wins over other bags:"))
    tip(q, L("When two bags could both take an item, the one set higher gets it. If they're set the same, the bag with the more exact rule wins."))
    local radios = {}
    for i, l in ipairs(PRIO) do
        local r = more:AddRadioButton(L(l[1]) .. "##prio" .. i, i == cur)
        r.SameLine = true
        r.OnChange = function()
            for j, o in ipairs(radios) do o.Active = j == i end
            d.prio = l[2]
            changed()
        end
        radios[i] = r
    end

    local special = more:AddCheckbox(L("Also take special finds"), d.special == true)
    special.OnChange = function(w) d.special = w.Checked; changed() end
    tip(special, L("Special finds are class gear from Fade's mod and boss drops. Normally they stay loose so you notice them."))

    local paused = more:AddCheckbox(L("Pause this bag"), d.on == false)
    paused.OnChange = function(w) d.on = not w.Checked; changed() end
    tip(paused, L("A paused bag keeps its items and rules but takes nothing new."))

    local kinds = { false, "potions", "scrolls", "ammo", "throwables", "coatings" }
    local names, at = { L("Nothing") }, 0
    for i = 2, #kinds do
        names[i] = L(Presets.native[kinds[i]].grabs)
        if bag.native == kinds[i] then at = i - 1 end
    end
    local fl = more:AddText(L("The game also fills it on pickup with:"))
    tip(fl, L("The game puts these in by itself, like its own pouches, and then it holds nothing else. Changing it swaps in a new bag with the same rules and contents, whatever doesn't fit goes to your inventory. A normal bag gets the plain look."))
    local pick = more:AddCombo("##native")
    pick.ItemWidth = 200
    pick.Options = names
    pick.SelectedIndex = at
    local swap = more:AddButton(L("Change##native"))
    swap.SameLine = true
    swap.Disabled = true
    pick.OnChange = function(w) swap.Disabled = w.SelectedIndex == at end
    swap.OnClick = function()
        save(function()
            ask("Share", { op = "native", bag = bag.id, kind = kinds[pick.SelectedIndex + 1] or nil }, function(r)
                if r.ok then
                    setStatus(L("Swapped the bag, everything's moved over"))
                    Ext.Timer.WaitFor(1500, function() refresh(r.bag) end)
                end
            end)
        end)
    end
end

local function manage(R, d, bag)
    if not fold(R, "manage", L("Share, stop or delete"), false) then return end
    local more = R
    local others = {}
    for _, c in ipairs(S.chars) do
        if c.id ~= S.char and not c.camp then others[#others + 1] = c end
    end
    if #others > 0 then
        local names = {}
        for i, c in ipairs(others) do names[i] = c.name end
        local who = more:AddCombo("##copyto")
        who.ItemWidth = 200
        who.Options = names
        who.SelectedIndex = 0
        local give = more:AddButton(L("Give them a copy"))
        give.SameLine = true
        tip(give, L("Makes them a new bag with this bag's name, rules, never takes and settings. Nothing inside it gets copied."))
        give.OnClick = function()
            local to = others[who.SelectedIndex + 1]
            save(function()
                ask("Share", { op = "copy", bag = bag.id, to = to.id }, function(r)
                    if r.ok then
                        setStatus(r.text)
                        Ext.Timer.WaitFor(300, function() refresh() end)
                    end
                end)
            end)
        end
    end
    local pname = more:AddInputText("##presetname", d.name or "")
    pname.ItemWidth = 200
    pname.Hint = L("Preset name")
    local keep = more:AddButton(L("Save as a preset"))
    keep.SameLine = true
    tip(keep, L("Everyone in this save can then pick it when setting up a bag or under + New bag. Same name again updates it."))
    keep.OnClick = function()
        save(function()
            ask("Share", { op = "preset", bag = bag.id, name = pname.Text }, function(r)
                if r.ok then
                    setStatus(r.text)
                    refresh()
                end
            end)
        end)
    end
    more:AddDummy(0, 6)

    -- two clicks, it throws away the rules and the Bag Rules item
    local stop = more:AddButton(L("Stop sorting into this bag##stop"))
    tip(stop, bag.native and L("Makes it a normal pouch again for good. The items stay in it, the rules and its Bag Rules item go.")
        or L("Makes it a normal bag again. The items stay in it, the rules and its Bag Rules item go."))
    local sure = false
    stop.OnClick = function()
        if not sure then
            sure = true
            stop.Label = L("Click again to stop sorting into it##stop")
            return
        end
        ask("Smart", { bag = bag.id, on = false }, function(r)
            if r.ok then
                S.bag, S.dirty = nil, false
                setStatus(L("That bag is a normal bag again"))
                refresh()
            end
        end)
    end

    local del = more:AddButton(L("Delete this bag##delbag"))
    del.SameLine = true
    tip(del, L("Everything in it goes to your inventory first, then the bag is gone. Sort Inventory puts those away again."))
    local sureDel = false
    del.OnClick = function()
        if not sureDel then
            sureDel = true
            del.Label = L("Click again to delete it##delbag")
            return
        end
        ask("Smart", { bag = bag.id, on = false, delete = true }, function(r)
            if r.ok then
                S.bag, S.dirty = nil, false
                setStatus(L("Deleted that bag, its items are in your inventory"))
                Ext.Timer.WaitFor(1200, refresh)
            end
        end)
    end
end

local function editor(R, p)
    local d = S.draft
    local bag = curBag()
    p.pv = nil
    if not d or not bag then
        if curChar() then note(R, L("Pick a bag on the left, or make one with + New bag.")) end
        return
    end

    R:AddText(L("Bag name"))
    local name = R:AddInputText("##bagname", d.name or "")
    name.SameLine = true
    name.ItemWidth = 300
    name.OnChange = function(w) d.name = w.Text; changed() end

    d.rules = d.rules or {}
    d.block = d.block or {}

    local takes = R:AddSeparatorText(L("What goes in this bag"))
    if bag.native then
        tip(takes, L("Built-in pouch: the game itself puts %s in here when you pick them up, and it can't hold anything else. Your rules can narrow it down, not widen it.",
            L(Presets.native[bag.native].grabs)))
    end
    -- a fresh bag: the presets are the whole page, one click and it's set up
    if #d.rules == 0 and not S.edit then
        note(R, L("Click one and you're done. You can change it after."))
        presetPicker(R, d)
        R:AddDummy(0, 4)
        local own = R:AddButton(L("Or make your own rule"))
        tip(own, L("Each rule is one kind of item this bag takes, like \"Potions\" or \"Weapons that are Longswords\". An item only needs to fit one rule."))
        own.OnClick = function()
            d.rules[1] = { type = {} }
            S.edit = "rules1"
            redraw()
        end
        R:AddDummy(0, 6)
        moreOptions(R, d, bag)
        manage(R, d, bag)
        return
    end
    ruleList(R, d, "rules", L("+ Add a rule"),
        L("Each rule is one kind of item this bag takes, like \"Potions\" or \"Weapons that are Longswords\". An item only needs to fit one rule."))

    R:AddDummy(0, 6)
    if fold(R, "presets", L("Start over from a preset"), false) then presetPicker(R, d) end

    local editingBlock = S.edit and S.edit:find("^block")
    if fold(R, "block", #d.block > 0 and L("Never takes (%d)", #d.block) or L("Never takes"), editingBlock) then
        if #d.block == 0 then note(R, L("Keeps things out even when a rule above fits, like \"Anything Legendary\".")) end
        ruleList(R, d, "block", L("+ Add a block"),
            L("Works like a rule, but anything it fits stays out. Always put here still wins for single items."))
    end

    if fold(R, "preview", S.preview and L("Preview (%d)", #S.preview) or L("Preview"), true) then
        local again = R:AddButton(L("Check again"))
        tip(again, L("Loose items on this character, plus anything in their other bags that would move here."))
        again.OnClick = runPreview
        p.pv = R:AddGroup("preview")
        fillPreview(p)
    end

    R:AddDummy(0, 6)
    moreOptions(R, d, bag)
    manage(R, d, bag)
end

-- a name nobody picked yet: the defaults, in English or in this player's language
local function untouched(name)
    if name == "" or name == "Smart bag" or name == L("Smart bag") or name == "New Bag" or name == L("New Bag")
        or name:match("^New Bag %d*$") then
        return true
    end
    local pat = L("New Bag %d"):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%d", "%%d+")
    return name:match("^" .. pat .. "$") ~= nil
end

-- what a preset's button says when you hover it
local function presetTip(pr)
    if pr.tip then return L(pr.tip) end
    local lines = {}
    for _, r in ipairs(pr.rules) do lines[#lines + 1] = Presets.ruleText(r) end
    return table.concat(lines, "\n")
end

-- one button per preset, a few to a row. onPick gets the preset.
local function presetButtons(G, key, list, onPick, label)
    local cols = 3
    local grid = G:AddTable("presets" .. key, cols)
    local row
    for i, pr in ipairs(list) do
        if (i - 1) % cols == 0 then row = grid:AddRow() end
        local b = row:AddCell():AddButton((label and label(pr) or L(pr.name)) .. "##" .. key .. i)
        local t = presetTip(pr)
        if t ~= "" then tip(b, t) end
        b.OnClick = function() onPick(pr, b) end
    end
end

function presetPicker(R, d)
    local builtIn, mine = {}, {}
    for _, pr in ipairs(allPresets()) do
        if pr.mine then mine[#mine + 1] = pr elseif pr.id ~= "empty" then builtIn[#builtIn + 1] = pr end
    end
    -- with rules already there it takes a second click, so nobody wipes a bag by accident
    local armed, armedLabel
    local function pick(pr, b)
        if #d.rules > 0 and not same(d.rules, pr.rules) and armed ~= b then
            if armed then armed.Label = armedLabel end
            armed, armedLabel = b, b.Label
            b.Label = L("Replace the rules? Click again") .. "##" .. b.Label:match("##(.*)$")
            return
        end
        d.rules = Presets.copy(pr.rules)
        d.prio = pr.prio
        d.wares = pr.wares == true
        d.block = Presets.copy(pr.block or {})
        d.special = pr.special == true
        -- a saved preset brings its whole setup along
        if pr.mine then
            d.take = Presets.copy(pr.take or {})
            d.skip = Presets.copy(pr.skip or {})
        end
        -- a name that was only ever a preset's follows the new preset too
        local named = not d.name or untouched(d.name)
        for _, q in ipairs(allPresets()) do
            if d.name == (q.label or L(q.name)) then named = true end
        end
        if named then d.name = pr.label or L(pr.name) end
        S.edit = nil
        S.fold.presets = false
        changed()
        redraw()
    end
    presetButtons(R, "use", builtIn, pick)
    if #mine == 0 then return end

    R:AddText(L("Saved by you:"))
    for i, pr in ipairs(mine) do
        local b = R:AddButton(pr.label .. "##mine" .. i)
        if i > 1 then b.SameLine = true end
        b.OnClick = function() pick(pr, b) end
    end
    local names = {}
    for i, pr in ipairs(mine) do names[i] = pr.label end
    local which = R:AddCombo("##delwhich")
    which.ItemWidth = 200
    which.Options = names
    which.SelectedIndex = 0
    local del = R:AddButton(L("Delete preset##delpreset"))
    del.SameLine = true
    local sureDel = false
    which.OnChange = function()
        sureDel = false
        del.Label = L("Delete preset##delpreset")
    end
    del.OnClick = function()
        if not sureDel then
            sureDel = true
            del.Label = L("Click again to delete it##delpreset")
            return
        end
        ask("Share", { op = "unpreset", id = mine[which.SelectedIndex + 1].id }, function(r)
            if r.ok then
                setStatus(r.text)
                refresh()
            end
        end)
    end
end

local function hostSettings(H)
    local cfg = S.server
    if cfg.mcm or not cfg.host then return end
    H:AddSeparatorText(L("Host settings"))
    note(H, L("Only the host sees these. They count for everyone in the game."))
    local s = Presets.copy(cfg.settings or {})
    for _, row in ipairs({
        { "enabled", L("Smart Bags is on") },
        { "sort_on_pickup", L("Sort things as soon as they're picked up") },
        { "starter_bags", L("Give new characters starter bags") },
        { "starter_companions", L("Starter bags for companions too") },
        { "keep_taken_out", L("Leave things you take out of a bag loose"),
            L("Off means they get sorted again when picked up, like anything else. Sort now always sorts them.") },
        { "wares_lend", L("Take wares out of bags while trading"),
            L("So Sell All Wares can see them. Whatever you don't sell goes back in the bag after.") },
    }) do
        local cb = H:AddCheckbox(row[2], s[row[1]] == true)
        cb.OnChange = function(w) s[row[1]] = w.Checked end
        if row[3] then tip(cb, row[3]) end
    end
    local msgs = H:AddCheckbox(L("Sort messages"), s.notify ~= "Off")
    msgs.OnChange = function(w) s.notify = w.Checked and "Summary" or "Off" end
    local cap = H:AddSliderInt(L("Bags per character"), tonumber(s.bag_cap) or Presets.CAP, 1, Presets.MAX_CAP)
    cap.ItemWidth = 200
    cap.OnChange = function(w) s.bag_cap = w.Value[1] end
    local apply = H:AddButton(L("Save host settings"))
    apply.OnClick = function()
        ask("Settings", { settings = s }, function(r)
            if r.ok then
                setStatus(L("Host settings saved"))
                refresh()
            end
        end)
    end
end

local popups = 0
local function newBag(G, c, cap)
    local full = #c.bags >= cap
    local btn = G:AddButton(L("+ New bag"))
    btn.Disabled = full
    if full then
        note(G, L("That's the most one character can carry (%d). Stop sorting into one or delete one under Share, stop or delete to make room.", cap))
        return
    end
    -- a fresh id each time, or the rebuilt list keeps the popup open after a bag is made
    popups = popups + 1
    local pop = G:AddPopup("newbag" .. popups)
    btn.OnClick = function() pop:Open() end
    -- the game's popup background is see-through, the window text showed through and the tick box vanished
    pop:SetColor("PopupBg", { 0.12, 0.1, 0.09, 0.98 })
    pop:SetColor("FrameBg", { 0.32, 0.28, 0.24, 1 })

    local styleNames = {}
    for i, s in ipairs(Presets.styles) do styleNames[i] = L(s.label) end
    pop:AddText(L("Look:"))
    local style = pop:AddCombo("##newstyle")
    style.SameLine = true
    style.ItemWidth = 160
    style.Options = styleNames
    style.SelectedIndex = 0
    local native = pop:AddCheckbox(L("Let the game fill it on pickup"), false)
    tip(native, L("Only for Potions & Elixirs, Scrolls, Ammo, Throwables and Coatings. Uses its own look and only exists while Smart Bags is installed. You can switch it under More options later."))
    native.OnChange = function(w) style.Visible = not w.Checked end
    pop:AddSeparatorText(L("What should it hold? Click one."))

    local list = {}
    for _, p in ipairs(allPresets()) do
        if p.id ~= "empty" then list[#list + 1] = p end
    end
    list[#list + 1] = Presets.byId.empty
    presetButtons(pop, "new", list, function(p)
        local req = { char = c.id, style = Presets.styles[style.SelectedIndex + 1].id, preset = p.id,
            native = p.native ~= nil and native.Checked }
        -- "New Bag" so picking a preset afterwards also names it
        if p.id == "empty" then req.name = L("New Bag") end
        ask("New", req, function(r)
            if not r.bag then return end
            setStatus(p.id == "empty" and L("Made a new bag, now pick what goes in it")
                or L("Made a %s bag", p.label or L(p.name)))
            -- the server may finish the bag a moment later
            Ext.Timer.WaitFor(300, function()
                save(function() refresh(r.bag) end)
            end)
        end)
    end, function(p)
        if p.id == "empty" then return L("Empty, I'll set it up") end
        return p.mine and p.label or L(p.name)
    end)

    local own = c.plain or {}
    if #own == 0 then return end
    pop:AddSeparator()
    pop:AddText(L("Or use a bag you already carry:"))
    local names = {}
    for i, p in ipairs(own) do names[i] = p.name end
    local which = pop:AddCombo("##plain")
    which.ItemWidth = 240
    which.Options = names
    which.SelectedIndex = 0
    local smart = pop:AddButton(L("Turn into a smart bag"))
    smart.OnClick = function()
        local p = own[which.SelectedIndex + 1]
        ask("Smart", { bag = p.id, on = true }, function(r)
            if r.ok then save(function() refresh(r.bag) end) end
        end)
    end
end

local function bagList(G)
    local c = curChar()
    if not c then
        note(G, L("No characters you can edit."))
        return
    end

    local cap = S.server.cap or Presets.CAP
    if c.camp then
        G:AddSeparatorText(L("Bags in the camp chest"))
    else
        G:AddSeparatorText(L("Bags (%d of %d)", #c.bags, cap))
    end
    for _, b in ipairs(c.bags) do
        local n = b.count or 0
        local count = n == 1 and L("%d item", n) or L("%d items", n)
        if b.data.on == false then count = L("%s, paused", count) end
        local row = G:AddSelectable(string.format("%s (%s)##bag%s", b.data.name, count, b.id))
        row.Selected = b.id == S.bag
        row.OnClick = function()
            if b.id == S.bag then return redraw(true) end
            save(function()
                S.bag, S.preview, S.rest = b.id, nil, nil
                refresh(b.id)
            end)
        end
    end
    if c.camp then return end
    if #c.bags == 0 then note(G, L("No smart bags yet. Make one here, or cast Summon Bag.")) end
    G:AddDummy(0, 6)
    newBag(G, c, cap)

    local kept = c.kept or 0
    if kept > 0 then
        G:AddDummy(0, 10)
        note(G, kept == 1 and L("%d item you took out by hand stays out when you pick things up.", kept)
            or L("%d items you took out by hand stay out when you pick things up.", kept))
        local forget = G:AddButton(L("Let them sort again"))
        forget.OnClick = function()
            ask("Kept", { char = c.id, clear = true }, function() refresh() end)
        end
    end
end

function render(leftOnly)
    for _, p in ipairs(panels) do
        local names, sel = {}, 0
        for i, c in ipairs(S.chars) do
            names[i] = c.mine and c.name or L("%s (not yours)", c.name)
            if c.id == S.char then sel = i - 1 end
        end
        p.chars.Options = names
        p.chars.SelectedIndex = sel
        p.chars.Visible = #S.chars > 1
        p.status.Label = S.status
        clear(p.left)
        bagList(p.left)
        if not leftOnly then
            clear(p.right)
            editor(p.right, p)
            clear(p.host)
            hostSettings(p.host)
        end
    end
end

local function sortReply(r)
    if r.count then setStatus(r.count == 0 and L("Nothing to sort") or L("Checking %d items...", r.count)) end
    Ext.Timer.WaitFor(1500, function() refresh() end)
end

local function addPanel(parent)
    local p = {}
    local sort = parent:AddButton(L("Sort my bags now"))
    tip(sort, L("Puts loose items from this character's inventory into the right bags."))
    sort.OnClick = function() save(function() ask("Sort", { char = S.char }, sortReply) end) end
    p.chars = parent:AddCombo(L("Character"))
    p.chars.SameLine = true
    p.chars.ItemWidth = 200
    p.chars.Visible = false
    p.chars.OnChange = function(w)
        local c = S.chars[w.SelectedIndex + 1]
        if c and c.id ~= S.char then
            save(function()
                S.char, S.bag, S.preview, S.rest = c.id, nil, nil, nil
                refresh()
            end)
        end
    end
    p.saved = parent:AddText("")
    p.saved.SameLine = true
    p.status = parent:AddText(S.status)
    p.status.TextWrapPos = 0

    -- shown until it's dismissed, then it's gone for good on this PC
    if S.cfg.intro then
        local how = parent:AddGroup("intro")
        how:AddSeparatorText(L("How it works"))
        how:AddBulletText(L("Each bag on the left has a list of what goes in it."))
        how:AddBulletText(L("Anything you pick up drops into the right bag by itself. Sort my bags now does what's already loose."))
        how:AddBulletText(L("Click a bag to change what it takes, or make another one with + New bag."))
        how:AddBulletText(L("Something you take out by hand stays out until you sort again."))
        local ok = how:AddButton(L("Got it"))
        ok.OnClick = function()
            S.cfg.intro = false
            saveCfg()
            for _, q in ipairs(panels) do
                if q.intro then q.intro.Visible = false end
            end
        end
        how:AddDummy(0, 4)
        p.intro = how
    end

    local set = parent:AddCollapsingHeader(L("Settings"))
    local mute = set:AddCheckbox(L("Show a message after sorting"), not S.cfg.mute)
    mute.OnChange = function(w)
        S.cfg.mute = not w.Checked
        saveCfg()
        refresh()
    end
    local list = set:AddCheckbox(L("Open this window when I cast Sort Inventory"), S.cfg.sortList)
    list.OnChange = function(w)
        S.cfg.sortList = w.Checked
        saveCfg()
    end
    local live = set:AddCheckbox(L("Update the preview while I edit"), S.cfg.live)
    tip(live, L("Turn off if the window feels slow with a very full inventory. Check again still works."))
    live.OnChange = function(w)
        S.cfg.live = w.Checked
        saveCfg()
        if w.Checked then runPreview() end
    end
    local all = set:AddButton(L("Sort all my characters"))
    all.OnClick = function() save(function() ask("Sort", { all = true }, sortReply) end) end
    local re = set:AddButton(L("Reload"))
    re.SameLine = true
    tip(re, L("Reads the bags from the game again."))
    re.OnClick = function() save(function() refresh() end) end
    p.host = set:AddGroup("host")
    parent:AddDummy(0, 4)

    local t = parent:AddTable("SmartBagsLayout", 2)
    t:AddColumn("Bags", "WidthFixed", 320)
    t:AddColumn("Edit", "WidthStretch")
    local row = t:AddRow()
    p.left = row:AddCell():AddChildWindow("SmartBagsList")
    p.right = row:AddCell():AddChildWindow("SmartBagsEditor")
    panels[#panels + 1] = p
    return p
end

local win

local function show(pick)
    if not win then
        win = Lang.font(Ext.IMGUI.NewWindow("Smart Bags"))
        win.Closeable = true
        -- 900x620 looked tiny at 1440p, so start at a share of the screen; players can still resize it
        local vp = Ext.IMGUI.GetViewportSize()
        local w, h = math.max(900, vp[1] * 0.55), math.max(620, vp[2] * 0.65)
        -- runs once per session (win is only made once), so a resize sticks until the next load
        win:SetSize({ math.min(w, vp[1] * 0.95), math.min(h, vp[2] * 0.9) }, "Always")
        win.OnClose = function() save() end
        addPanel(win)
    end
    win.Open = true
    win.Visible = true
    refresh(pick)
end

local function toggle()
    if win and win.Open then
        save()
        win.Open = false
        win.Visible = false
    else
        show()
    end
end

if not MCM and Ext.Mod.IsModLoaded("755a8a72-407f-4f0d-9a33-274ac0f0b53d") then
    Ext.Utils.PrintWarning("[SmartBags] MCM loads after Smart Bags, so there's no Bags tab. Move MCM above it.")
end

-- MCM is optional. If it's there we also live in its Bags tab and use its keybind.
if MCM then
    MCM.InsertModMenuTab("Bags", function(tab)
        addPanel(tab)
        if ready then refresh() else redraw() end
    end)

    MCM.Keybinding.SetCallback("open_window", toggle)
    -- MCM can't stop the key reaching the game, and plain B opens Illithid Powers
    Ext.Events.KeyInput:Subscribe(function(e)
        if tostring(e.Key) ~= "B" then return end
        local ctrl, shift = false, false
        for _, m in pairs(e.Modifiers or {}) do
            m = tostring(m)
            if m:find("Ctrl") then ctrl = true end
            if m:find("Shift") then shift = true end
        end
        if ctrl and shift then pcall(function() e:PreventAction() end) end
    end)

    MCM.EventButton.RegisterCallback("sort_now", function()
        ask("Sort", { all = true }, function(r)
            if r.error then
                MCM.EventButton.ShowFeedback("sort_now", r.error, "error")
            else
                MCM.EventButton.ShowFeedback("sort_now", L("Checking %d items", r.count or 0), "success")
            end
        end)
    end)

    MCM.EventButton.RegisterCallback("new_bag", function()
        ask("New", { style = "pouch", preset = "empty", name = L("New Bag") }, function(r)
            if r.error then
                MCM.EventButton.ShowFeedback("new_bag", r.error, "error")
            else
                MCM.EventButton.ShowFeedback("new_bag", L("Added a New Bag, set it up with its Bag Rules"), "success")
                Ext.Timer.WaitFor(300, function() refresh() end)
            end
        end)
    end)
else
    Ext.Events.KeyInput:Subscribe(function(e)
        if e.Event ~= "KeyDown" or e.Repeat then return end
        if tostring(e.Key) ~= "B" then return end
        local ctrl, shift = false, false
        for _, m in pairs(e.Modifiers or {}) do
            m = tostring(m)
            if m == "LCtrl" or m == "RCtrl" then ctrl = true end
            if m == "LShift" or m == "RShift" then shift = true end
        end
        if ctrl and shift then
            toggle()
            -- B on its own opens Illithid Powers
            pcall(function() e:PreventAction() end)
        end
    end)
end

-- Escape closes the window, and the game doesn't also open its menu. On with or without MCM.
Ext.Events.KeyInput:Subscribe(function(e)
    if e.Event ~= "KeyDown" or e.Repeat or tostring(e.Key) ~= "ESCAPE" then return end
    if win and win.Open then
        save()
        win.Open = false
        pcall(function() e:PreventAction() end)
    end
end)

Net.Toast:SetHandler(function(data)
    if type(data) == "table" and data.text then setStatus(data.text) end
end)

-- from the server: a bag was opened, a Bag Rules item was used, or Sort Inventory was cast
Net.Opened:SetHandler(function(data)
    if type(data) ~= "table" then return end
    local up = win and win.Open
    if data.open then
        if data.list and not data.bag and not S.cfg.sortList then return end
    elseif not up or not data.bag then
        -- opening a bag only follows along when the window is already up
        return
    end
    save(function()
        if data.char and data.char ~= S.char then S.char, S.bag = data.char, nil end
        if data.bag and data.bag ~= S.bag then S.bag, S.preview, S.rest = data.bag, nil, nil end
        if up then refresh(data.bag) else show(data.bag) end
    end)
end)

local function names(list)
    if type(list) ~= "table" then return end
    for h, text in pairs(list) do
        if type(h) == "string" and h:find("^ResStr_") and type(text) == "string" then Ext.Loca.UpdateTranslatedString(h, text) end
    end
end
Net.Names:SetHandler(names)

Ext.Events.GameStateChanged:Subscribe(function(e)
    local to = tostring(e.ToState)
    if to == "Running" then
        ready = true
        Net.Names:RequestToServer({ mute = S.cfg.mute }, names)
        -- MCM only builds the tab once, so after loading another save it'd still show the old one
        if #panels > 0 then refresh() end
    elseif to == "Menu" or to == "UnloadSession" or to == "LoadSession" then
        ready = false
        S.chars, S.char, S.bag, S.draft, S.draftOf, S.dirty, S.edit = {}, nil, nil, nil, nil, false, nil
    end
end)

-- SE queues clicks for IMGUI from the start and only plays them once something exists there.
-- without MCM our window was the first thing, so world clicks from before it opened landed in it
Ext.IMGUI.EnableDemo(false)
