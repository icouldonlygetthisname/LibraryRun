local _, ns = ...

-- The window: every character's progress on top, then the chosen character's books by territory.

local WIDTH, HEIGHT, ROW = 560, 560, 18

local GROUPS = {
    { title = "Alliance territory", side = "Alliance", color = "ff4d9eff" },
    { title = "Horde territory", side = "Horde", color = "ffff4a3d" },
    { title = "Contested and neutral", color = "ffffd100" },
}

local STATES = {
    route = { "Collect now", 1, 0.82, 0 },
    missing = { "Spare", 0.9, 0.9, 0.9 },
    later = { "Level %d", 0.55, 0.55, 0.55 },
    town = { "Enemy town, not needed", 0.55, 0.4, 0.4 },
    bags = { "In bags", 0.4, 0.8, 1 },
    bank = { "In bank", 0.4, 0.8, 1 },
    handed = { "Handed in", 0.3, 0.85, 0.3 },
}

local window
local viewing -- the character whose books are listed

local function Goal(plan)
    if plan.ready then
        return ("|cff55dd55%s ready at the library|r"):format(plan.ready.reward)
    elseif not plan.tier then
        return "|cff55dd55all rewards claimed|r"
    elseif plan.need == 0 then
        return ("hand in for the %s"):format(plan.tier.reward)
    end
    local text = ("%d more for the %s (%d books)"):format(plan.need, plan.tier.reward, plan.tier.books)
    if not plan.reachable then
        text = text .. (", %d available at this level"):format(#plan.available)
    end
    return text
end

local function Row(index)
    local row = window.rows[index]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, window.content)
    row:SetSize(WIDTH - 50, ROW)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW)
    row.left = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.left:SetPoint("LEFT", 6, 0)
    row.left:SetWidth(300)
    row.left:SetJustifyH("LEFT")
    row.left:SetWordWrap(false)
    row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.right:SetPoint("LEFT", row.left, "RIGHT", 6, 0)
    row.right:SetPoint("RIGHT", -4, 0)
    row.right:SetJustifyH("LEFT")
    row.right:SetWordWrap(false)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)
    row:SetScript("OnEnter", function(self)
        local book = self.book
        if not book then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(book.name, 1, 0.82, 0)
        GameTooltip:AddLine(("%s%s %.1f, %.1f"):format(book.place and book.place .. ", " or "", book.zone, book.x, book.y), 1, 1, 1)
        if book.note then
            GameTooltip:AddLine(book.note, 0.8, 0.8, 0.8, true)
        end
        if self.go then
            GameTooltip:AddLine("Click to go there", 0.4, 0.8, 1)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(self)
        if self.char then
            viewing = self.char
            ns.RefreshWindow()
        elseif self.go then
            ns.GoToBook(self.book)
        end
    end)
    window.rows[index] = row
    return row
end

local function ClassColored(char)
    local color = char.class and RAID_CLASS_COLORS[char.class]
    return color and color:WrapTextInColorCode(char.name) or char.name
end

function ns.RefreshWindow()
    if not (window and window:IsShown() and ns.me) then
        return
    end
    viewing = viewing or ns.me
    local used = 0
    local function Add(left, right, book, char, go)
        used = used + 1
        local row = Row(used)
        row.left:SetText(left)
        row.right:SetText(right or "")
        row.left:SetTextColor(1, 1, 1)
        row.right:SetTextColor(1, 1, 1)
        row.book, row.char, row.go = book, char, go
        row:EnableMouse(book ~= nil or char ~= nil)
        row:Show()
        return row
    end

    Add("|cffffd100Characters|r", "|cff999999each appears after you log it in once|r")
    local chars = {}
    for _, char in pairs(LibraryRunDB.chars) do
        chars[#chars + 1] = char
    end
    table.sort(chars, function(a, b)
        if a.level ~= b.level then
            return a.level > b.level
        end
        return a.name < b.name
    end)
    for _, char in ipairs(chars) do
        local plan = ns.Evaluate(char)
        Add(("%s%s |cff999999%d|r  %d/%d handed in"):format(char == viewing and "|cffffd100>|r " or "   ",
            ClassColored(char), char.level, plan.handed, ns.TIERS[#ns.TIERS].books), Goal(plan), nil, char)
    end

    local plan = ns.Evaluate(viewing)
    local wanted = {}
    for _, book in ipairs(ns.Pick(viewing, plan)) do
        wanted[book] = true
    end
    for _, group in ipairs(GROUPS) do
        Add("")
        Add(("|c%s%s|r"):format(group.color, group.title))
        for _, book in ipairs(ns.BOOKS) do
            local state = ns.BookState(viewing, book)
            if book.side == group.side and state ~= "locked" then
                local shown = STATES[wanted[book] and "route" or state]
                local level = book.side and book.side ~= viewing.faction and book.set or book.level
                local go = viewing == ns.me and (state == "missing" or state == "later" or state == "town")
                local row = Add("   " .. book.name, shown[1]:format(level) .. "  |cff888888" .. book.zone .. "|r", book, nil, go)
                row.left:SetTextColor(shown[2], shown[3], shown[4])
                row.right:SetTextColor(shown[2], shown[3], shown[4])
            end
        end
    end
    for index = used + 1, #window.rows do
        window.rows[index]:Hide()
    end
    window.content:SetHeight(used * ROW)
    window.route:SetText(ns.RouteRunning() and "Stop route" or "Start route")
end

local function Create()
    window = CreateFrame("Frame", "LibraryRunWindow", UIParent, "BasicFrameTemplateWithInset")
    window.rows = {}
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:Hide()
    tinsert(UISpecialFrames, "LibraryRunWindow") -- Escape closes it

    local title = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("Library Run")

    local scroll = CreateFrame("ScrollFrame", nil, window, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -30)
    scroll:SetPoint("BOTTOMRIGHT", -32, 40)
    window.content = CreateFrame("Frame", nil, scroll)
    window.content:SetSize(WIDTH - 50, 1)
    scroll:SetScrollChild(window.content)

    window.route = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    window.route:SetSize(130, 24)
    window.route:SetPoint("BOTTOM", 0, 9)
    window.route:SetScript("OnClick", function()
        if ns.RouteRunning() then
            ns.StopRoute()
        else
            ns.StartRoute()
        end
    end)
    window:SetScript("OnShow", ns.RefreshWindow)
end

function ns.ToggleWindow()
    if not window then
        Create()
    end
    if not window:IsShown() then
        viewing = ns.me
        ns.Scan()
    end
    window:SetShown(not window:IsShown())
end
