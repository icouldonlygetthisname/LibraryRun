-- Run from the addon folder: lua tests/run.lua
local ns = {}
local function Noop() end
local frame = setmetatable({}, { __index = function() return Noop end })
CreateFrame = function() return frame end
SlashCmdList = {}
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
InCombatLockdown = function() return false end
GetTime, debugprofilestop = os.clock, function() return os.clock() * 1000 end
geterrorhandler = function() return error end
for _, file in ipairs({ "Data.lua", "Core.lua", "Route.lua", "Window.lua" }) do
    assert(loadfile(file))("LibraryRun", ns)
end

local function Char(faction, level)
    return { name = "T", faction = faction, level = level, handed = {}, bags = {}, bank = {}, claimed = {} }
end
local function Equal(got, want, what)
    if got ~= want then
        error(("%s: got %s, want %s"):format(what, tostring(got), tostring(want)), 2)
    end
end

-- Every level's reward is reachable from that level's books alone, on both sides, without the other faction's towns.
for _, faction in ipairs({ "Alliance", "Horde" }) do
    for level, books in pairs({ [20] = 10, [35] = 20, [45] = 25, [60] = 35 }) do
        local char = Char(faction, level)
        local plan = ns.Evaluate(char)
        local what = faction .. " " .. level
        Equal(plan.reachable, true, what .. " reachable")
        Equal(plan.tier.books, books, what .. " tier")
        local picks = ns.Pick(char, plan)
        Equal(#picks, books, what .. " picks")
        for _, book in ipairs(picks) do
            assert(book.set <= level, what .. ": above level")
            assert(not book.only or book.only == faction, what .. ": locked book")
            assert(not (book.town and book.side ~= faction), what .. ": enemy town")
        end
        print(what, #plan.available .. " available", books .. " needed")
    end
end

-- Low level: only what suits the level, still short of the reward.
local low = Char("Alliance", 12)
local plan = ns.Evaluate(low)
Equal(plan.reachable, false, "level 12 reachable")
for _, book in ipairs(ns.Pick(low, plan)) do
    assert(book.level <= 12 and book.side ~= "Horde")
end

-- Ten handed in and unclaimed: the reward is ready. Claimed: the next one is planned.
local done = Char("Alliance", 20)
for index, book in ipairs(ns.Pick(done, ns.Evaluate(done))) do
    done.handed[book.quest] = true
    Equal(index <= 10, true, "ten picks")
end
Equal(ns.Evaluate(done).ready.books, 10, "ready")
Equal(ns.Evaluate(done).need, 0, "need when ready")
done.claimed[78150] = true
Equal(ns.Evaluate(done).ready, nil, "claimed")
Equal(ns.Evaluate(done).tier.books, 20, "next tier")
Equal(ns.Evaluate(done).reachable, false, "20 books at level 20")

-- Bagged and banked books count.
local bag = Char("Horde", 35)
bag.bags[ns.BOOKS[1].item] = true -- an enemy-town book still counts once you have it
Equal(ns.Evaluate(bag).need, 19, "bag counts")

-- The order ends at the library and beats a poor first guess.
local at = { [0] = 0, 10, -11, 30, -40 }
local cost = {}
for from = 0, 4 do
    cost[from] = {}
    for to = 1, 4 do cost[from][to] = math.abs(at[from] - at[to]) end
end
local order, total = ns.Order(cost, 3, 4)
Equal(table.concat(order, ","), "1,3,2", "order")
Equal(total, 100, "total")
Equal(#ns.Order(cost, 0, 4), 0, "library only")
print("all tests passed")
