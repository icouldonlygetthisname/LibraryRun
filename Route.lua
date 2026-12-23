local _, ns = ...

-- Orders the picked books into the quickest round with Shortest Path Forever's travel times, ends it at the library when
-- that earns a reward, and follows it as one Shortest Path route.

local OWNER = "Library Run"
local RUN_SPEED = 7 -- yards a second on foot, for a leg Shortest Path cannot estimate
local OTHER_CONTINENT = 900 -- seconds charged for a leg to another continent with no estimate
local FRAME_BUDGET = 5 -- milliseconds of estimates per frame
local MAX_WAIT = 60 -- seconds to wait for Shortest Path before estimating legs by distance

local Say, Number = ns.Say, ns.Number

---------------------------------------------------------------------------------------------------------------------
-- Positions. A place is { map, x, y } in map fractions, plus continent, wx, wy where the game can convert it.

local function Place(map, x, y)
    local place = { map = map, x = x, y = y }
    local continent, position = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y))
    if Number(continent) and position then
        local wx, wy = position:GetXY()
        if Number(wx) and Number(wy) then
            place.continent, place.wx, place.wy = continent, wx, wy
        end
    end
    return place
end

-- Where the player stands, or nil inside an instance or wherever the game won't say.
local function PlayerPlace()
    local map = C_Map.GetBestMapForUnit("player")
    if not Number(map) then
        return nil
    end
    ---@cast map number
    local position = C_Map.GetPlayerMapPosition(map, "player")
    if not position then
        return nil
    end
    local x, y = position:GetXY()
    if not (Number(x) and Number(y)) then
        return nil
    end
    local place = Place(map, x, y)
    place.player = true
    return place
end

local function StraightSeconds(from, to)
    if not (from.continent and to.continent) then
        return OTHER_CONTINENT * 2
    end
    if from.continent ~= to.continent then
        return OTHER_CONTINENT
    end
    local dx, dy = from.wx - to.wx, from.wy - to.wy
    return math.sqrt(dx * dx + dy * dy) / RUN_SPEED
end

---------------------------------------------------------------------------------------------------------------------
-- Ordering

local function SPF()
    local spf = rawget(_G, "ShortestPathForever")
    return type(spf) == "table" and type(spf.API) == "table" and spf.API or nil
end

-- A leg's time from Shortest Path, waiting a frame at a time while it loads or the player fights, or by distance.
local function Seconds(api, from, to)
    local started = GetTime()
    while api and type(api.Estimate) == "function" do
        local ok, seconds, reason
        if from.player then
            ok, seconds, reason = pcall(api.Estimate, "player", nil, nil, to.map, to.x, to.y)
        else
            ok, seconds, reason = pcall(api.Estimate, from.map, from.x, from.y, to.map, to.x, to.y)
        end
        if ok and Number(seconds) then
            return seconds, true
        end
        if not (ok and (reason == "loading" or reason == "combat") and GetTime() - started < MAX_WAIT) then
            break
        end
        coroutine.yield(true)
    end
    return StraightSeconds(from, to), false
end

local function PathCost(cost, order, last)
    local total, previous = 0, 0
    for _, stop in ipairs(order) do
        total = total + cost[previous][stop]
        previous = stop
    end
    if last then
        total = total + cost[previous][last]
    end
    return total
end

-- The order to visit stops 1..count from 0, ending at stop last if given. Nearest first, then improved by reversing
-- stretches and moving single stops while either helps. Legs are not symmetric (a boat one way can be quicker than the
-- other), so every change is judged on the whole path.
function ns.Order(cost, count, last)
    local order, used, at = {}, {}, 0
    for _ = 1, count do
        local best
        for stop = 1, count do
            if not used[stop] and (not best or cost[at][stop] < cost[at][best]) then
                best = stop
            end
        end
        used[best] = true
        order[#order + 1] = best
        at = best
    end
    local current = PathCost(cost, order, last)
    for _ = 1, 50 do
        local improved = false
        for from = 1, count do
            for to = 1, count do
                if from < to then
                    local trial = {}
                    for index = 1, count do
                        trial[index] = index >= from and index <= to and order[from + to - index] or order[index]
                    end
                    local total = PathCost(cost, trial, last)
                    if total < current - 0.5 then
                        order, current, improved = trial, total, true
                    end
                end
                if from ~= to then
                    local stop = table.remove(order, from)
                    table.insert(order, to, stop)
                    local total = PathCost(cost, order, last)
                    if total < current - 0.5 then
                        current, improved = total, true
                    else
                        table.remove(order, to)
                        table.insert(order, from, stop)
                    end
                end
            end
        end
        if not improved then
            break
        end
    end
    return order, current
end

---------------------------------------------------------------------------------------------------------------------
-- The running route

local planning -- the coroutine working out the order
local active -- the stops still to visit; the library, if it is one, is always last
local waiting -- the route is sent to Shortest Path when combat ends

local function BookStop(book)
    local stop = Place(book.map, book.x / 100, book.y / 100)
    stop.book = book
    stop.title = book.name
    stop.tooltip = (book.place and book.place .. ", " or "") .. book.zone .. (book.note and "\n" .. book.note or "")
    return stop
end

local function LibraryStop(char)
    local library = ns.LIBRARY[char.faction]
    if not library then
        return nil
    end
    local stop = Place(library.map, library.x / 100, library.y / 100)
    stop.library = true
    stop.title = library.npc
    stop.tooltip = "Hand in your library books and pick up your reward."
    return stop
end

local function End(message)
    active, waiting = nil, nil
    if message then
        Say(message)
    end
    ns.RefreshWindow()
end

-- Sends the stops still to visit to Shortest Path, or holds them until combat ends. Held stops: Shortest Path stays on
-- each one until its book is in the bags, and RouteProgress below moves the route on.
local function Navigate()
    local api = SPF()
    if not (api and active) then
        return
    end
    if InCombatLockdown() then
        waiting = true
        return
    end
    waiting = nil
    local stops = {}
    for index, stop in ipairs(active) do
        stops[index] = {
            map = stop.map,
            x = stop.x,
            y = stop.y,
            title = stop.title,
            tooltip = stop.tooltip,
            kind = stop.library and "turnin" or nil,
            hold = true,
        }
    end
    local ok, accepted = pcall(api.NavigateRoute, OWNER, stops)
    if not (ok and accepted) then
        End("Shortest Path couldn't start the route. Check that journeys are on in /path, and try again after landing or leaving an instance.")
    end
end

function ns.RouteAfterCombat()
    if waiting then
        Navigate()
    end
end

function ns.RouteRunning()
    return active ~= nil or planning ~= nil
end

-- The books or bags changed: collected books leave the route, in any order. The library is done when no book is left in
-- the bags and no reward is waiting.
function ns.RouteProgress()
    if not active then
        return
    end
    local api, char = SPF(), ns.me
    if api and not waiting then
        local current, why = api.CurrentStop(OWNER)
        if not current and why ~= "loading" then
            End() -- the player ended it in /path, or another guide took the arrow
            return
        end
    end
    local changed = false
    for index = #active, 1, -1 do
        local book = active[index].book
        if book and ns.HasBook(char, book) then
            table.remove(active, index)
            changed = true
            local plan = ns.Evaluate(char)
            Say(("got %s. %d of %d books%s."):format(book.name, plan.owned, plan.tier and plan.tier.books or #ns.BOOKS,
                plan.tier and " for the " .. plan.tier.reward or ""))
        end
    end
    if #active == 1 and active[1].library and not next(char.bags) and not ns.Evaluate(char).ready then
        table.remove(active, 1)
        changed = true
    end
    if not changed then
        return
    end
    if #active == 0 then
        if api then
            api.Cancel(OWNER)
        end
        End("route finished.")
        return
    end
    Navigate()
end

function ns.StopRoute()
    local running = ns.RouteRunning()
    planning = nil
    local api = SPF()
    if api then
        api.Cancel(OWNER)
    end
    End(running and "route stopped." or "no route is running.")
end

local function Minutes(seconds)
    return ("about %d min"):format(math.max(1, math.floor(seconds / 60 + 0.5)))
end

local function Plan(char, here)
    local plan = ns.Evaluate(char)
    local picks = ns.Pick(char, plan, function(book)
        return StraightSeconds(here, Place(book.map, book.x / 100, book.y / 100))
    end)
    local stops = {}
    for index, book in ipairs(picks) do
        stops[index] = BookStop(book)
    end
    local count = #stops

    -- The library is worth the trip only when it earns a reward.
    local earns = plan.ready or (plan.reachable and plan.owned + count >= plan.tier.books)
    local library = earns and LibraryStop(char)
    if library then
        stops[count + 1] = library
    end
    if #stops == 0 then
        if not plan.tier then
            Say("every library reward is claimed on this character.")
        else
            Say(("nothing to collect at level %d. %d of %d books for the %s (level %d)."):format(
                char.level, plan.owned, plan.tier.books, plan.tier.reward, plan.tier.level))
        end
        return
    end
    if next(char.bank) then
        Say("some of your books are in the bank. Take them out before you go to the library.")
    end
    if count > 0 then
        Say(("planning a route for %d %s…"):format(count, count == 1 and "book" or "books"))
    end

    local api = SPF()
    local cost, estimated = {}, true
    for from = 0, count do
        cost[from] = {}
        for to = 1, #stops do
            if from ~= to then
                local seconds, known = Seconds(api, from == 0 and here or stops[from], stops[to])
                cost[from][to] = seconds
                estimated = estimated and known
                coroutine.yield(false)
            end
        end
    end
    local order, total = ns.Order(cost, count, library and count + 1 or nil)
    if library then
        order[#order + 1] = count + 1
    end

    active = {}
    for position, index in ipairs(order) do
        active[position] = stops[index]
        local book = stops[index].book
        Say(("%d. %s (%s)"):format(position, stops[index].title, book and book.zone or ns.LIBRARY[char.faction].zone))
    end
    Say(("%s of travel%s."):format(Minutes(total), estimated and "" or ", partly guessed from straight-line distance"))
    if not api then
        End("Shortest Path Forever isn't loaded, so there's no arrow. Follow the list above.")
        return
    end
    if InCombatLockdown() then
        Say("the route starts when combat ends.")
    end
    waiting = true -- books picked up while planning leave first, without asking Shortest Path about a route it hasn't got
    ns.RouteProgress()
    if active then
        Navigate()
    end
    ns.RefreshWindow()
end

-- Runs the plan a few milliseconds a frame, so estimating many legs never freezes the game.
local pump = CreateFrame("Frame")
pump:Hide()
pump:SetScript("OnUpdate", function(self)
    local stopAt = debugprofilestop() + FRAME_BUDGET
    repeat
        if not planning then
            self:Hide()
            return
        end
        local thread = planning
        local ok, wait = coroutine.resume(thread)
        if not ok or coroutine.status(thread) == "dead" then
            planning = nil
            self:Hide()
            if not ok then
                Say("planning failed. The error is in BugSack.")
                geterrorhandler()(wait)
            end
            ns.RefreshWindow()
            return
        end
    until wait or debugprofilestop() >= stopAt
end)

function ns.StartRoute()
    if planning then
        Say("still planning the route.")
        return
    end
    local char = ns.Scan()
    local here = PlayerPlace()
    if not (char and here) then
        Say("your position isn't available here. Try again outside, off a flight.")
        return
    end
    active, waiting = nil, nil
    planning = coroutine.create(function()
        Plan(char, here)
    end)
    pump:Show()
    ns.RefreshWindow()
end

-- Straight to one book, whatever the plan says.
function ns.GoToBook(book)
    if not SPF() then
        Say(("%s: %s %.1f, %.1f"):format(book.name, book.zone, book.x, book.y))
        return
    end
    planning = nil
    active = { BookStop(book) }
    Navigate()
    ns.RefreshWindow()
end
