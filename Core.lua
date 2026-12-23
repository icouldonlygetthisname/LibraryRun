local _, ns = ...

-- What each character has, and which books it should go for next.

local PREFIX = "|cff66ccffLibrary Run:|r "

function ns.Say(message)
    print(PREFIX .. message)
end

-- A plain number: not a secret value, which can't be compared or added.
function ns.Number(value)
    if issecretvalue and issecretvalue(value) then
        return false
    end
    return type(value) == "number"
end

---------------------------------------------------------------------------------------------------------------------
-- The plan. Works on a saved character record, so it answers for characters that aren't logged in too.

-- One book for one character: "handed" (in at the library), "bags", "bank", "locked" (the other faction can't take
-- it), "town" (in the other faction's town, and never needed for a reward), "later" (above the character's level)
-- or "missing" (go and get it).
function ns.BookState(char, book)
    if char.handed[book.quest] then
        return "handed"
    end
    if char.bags[book.item] then
        return "bags"
    end
    if char.bank[book.item] then
        return "bank"
    end
    if book.only and book.only ~= char.faction then
        return "locked"
    end
    local foreign = book.side and book.side ~= char.faction
    if foreign and book.town then
        return "town"
    end
    -- the other faction's low-level zones wait until the first set's own level
    if char.level < (foreign and book.set or book.level) then
        return "later"
    end
    return "missing"
end

function ns.HasBook(char, book)
    return (char.handed[book.quest] or char.bags[book.item] or char.bank[book.item]) and true or false
end

-- The highest reward this character can finish at its level, else progress towards the next one. Returns
--   handed, owned    books handed in, and those plus the ones carried or banked
--   tier             the reward aimed for, or nil when all are claimed
--   need             books still to collect for it
--   ready            the next unclaimed reward, if enough books are handed in and the level is met
--   reachable        whether the books available now are enough for tier
--   available        the books to choose from
function ns.Evaluate(char)
    local plan = { handed = 0, owned = 0, need = 0, reachable = false, available = {} }
    for _, book in ipairs(ns.BOOKS) do
        local state = ns.BookState(char, book)
        if state == "handed" then
            plan.handed = plan.handed + 1
        end
        if state == "handed" or state == "bags" or state == "bank" then
            plan.owned = plan.owned + 1
        elseif state == "missing" then
            plan.available[#plan.available + 1] = book
        end
    end
    local first
    for _, tier in ipairs(ns.TIERS) do
        if not char.claimed[tier.quest] then
            if not first then
                first = tier
                if char.level >= tier.level and plan.handed >= tier.books then
                    plan.ready = tier
                end
            end
            if char.level >= tier.level and plan.owned + #plan.available >= tier.books then
                plan.tier, plan.reachable = tier, true
            end
        end
    end
    plan.tier = plan.tier or first
    if plan.tier then
        plan.need = math.max(0, plan.tier.books - plan.owned)
    end
    return plan
end

-- The books to collect now: only as many as the reward needs. The character's own and contested ground comes before
-- the other faction's, then lower sets, then the nearest. distance(book) may return nil.
function ns.Pick(char, plan, distance)
    local ranked = {}
    for _, book in ipairs(plan.available) do
        ranked[#ranked + 1] = {
            book = book,
            foreign = book.side and book.side ~= char.faction and 1 or 0,
            distance = distance and distance(book) or 0,
        }
    end
    table.sort(ranked, function(a, b)
        if a.foreign ~= b.foreign then
            return a.foreign < b.foreign
        end
        if a.book.set ~= b.book.set then
            return a.book.set < b.book.set
        end
        if a.distance ~= b.distance then
            return a.distance < b.distance
        end
        return a.book.quest < b.book.quest
    end)
    local picks = {}
    for index = 1, math.min(plan.need, #ranked) do
        picks[index] = ranked[index].book
    end
    return picks
end

---------------------------------------------------------------------------------------------------------------------
-- The character being played

local turnedIn = {} -- quests handed in this session: the game's own flag can lag behind the event

local function QuestDone(quest)
    return turnedIn[quest] or C_QuestLog.IsQuestFlaggedCompleted(quest) or nil
end

-- Reads the character's books into its saved record.
function ns.Scan()
    local guid = UnitGUID("player")
    local char = ns.me
    if not char then
        if not guid then
            return
        end
        char = LibraryRunDB.chars[guid] or {}
        LibraryRunDB.chars[guid] = char
        ns.me = char
    end
    char.name = UnitName("player") -- includes the surname on Forever
    char.class = select(2, UnitClass("player"))
    char.faction = UnitFactionGroup("player")
    char.level = UnitLevel("player")
    char.handed, char.bags, char.bank, char.claimed = {}, {}, {}, {}
    for _, book in ipairs(ns.BOOKS) do
        if QuestDone(book.quest) then
            char.handed[book.quest] = true
        elseif C_Item.GetItemCount(book.item) > 0 then
            char.bags[book.item] = true
        elseif C_Item.GetItemCount(book.item, true) > 0 then
            char.bank[book.item] = true
        end
    end
    for _, tier in ipairs(ns.TIERS) do
        if QuestDone(tier.quest) then
            char.claimed[tier.quest] = true
        end
    end
    return char
end

-- Runs a moment after the events, once for a burst of them. Handing in the last book fires the bag update before
-- QUEST_TURNED_IN, and in between it looks as if no reward were due.
local pending = false
local function Update()
    pending = false
    if ns.Scan() then
        ns.RouteProgress()
        ns.RefreshWindow()
    end
end

local function QueueUpdate()
    if not pending then
        pending = true
        C_Timer.After(1, Update)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, arg1)
    if event == "PLAYER_LOGIN" then
        LibraryRunDB = LibraryRunDB or {}
        LibraryRunDB.chars = LibraryRunDB.chars or {}
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("QUEST_TURNED_IN")
        self:RegisterEvent("PLAYER_LEVEL_UP")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        Update()
    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.RouteAfterCombat()
    elseif event == "PLAYER_LEVEL_UP" then
        QueueUpdate() -- UnitLevel still gives the old level during the event
    else
        if event == "QUEST_TURNED_IN" and ns.Number(arg1) then
            turnedIn[arg1] = true
        end
        QueueUpdate()
    end
end)

SLASH_LIBRARYRUN1 = "/libraryrun"
SLASH_LIBRARYRUN2 = "/lrun"
SlashCmdList.LIBRARYRUN = function(input)
    local command = strtrim(input or ""):lower()
    if command == "" then
        ns.ToggleWindow()
    elseif command == "go" then
        ns.StartRoute()
    elseif command == "stop" then
        ns.StopRoute()
    else
        ns.Say("/lrun opens the book list, /lrun go starts the route, /lrun stop ends it.")
    end
end
