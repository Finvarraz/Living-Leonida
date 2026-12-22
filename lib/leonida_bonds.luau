--!strict
-- Living Leonida: relationships and money.
--
-- Relationship levels (Acquaintance up), what calling someone costs at each
-- level, the one-off recruit fees, and paying or refunding from the bank.

local L = require("leonida_core")

local Cash = require("cash")

local Notice, log, store, Ability = L.Notice, L.log, L.store, L.Ability

type Live = L.Live
type Saved = L.Saved

-- Relationships ----------------------------------------------------------------------------
-- Each member's bond with you grows with time together (a point every 30 s at
-- your side), calls and chats in person, and drops when they go down with you.
-- Higher levels make them cheaper to bring along; family comes for free.
type BondLevel = { name: string, at: number, discount: number }
local BOND_LEVELS: { BondLevel } = L.fill(L.BOND_LEVELS, {
    { name = "Acquaintance", at = 0, discount = 0 },
    { name = "Associate", at = 40, discount = 0.10 },
    { name = "Friend", at = 120, discount = 0.20 },
    { name = "Close friend", at = 300, discount = 0.4 },
    { name = "Family", at = 600, discount = 0.8 },
})
-- What bringing someone along costs at first, from the bank. Brian, Lori and
-- Cal are Jason's own people and come for nothing.
local RECRUIT_FEE: { [string]: number } = {
    raul = 12000, andrea = 10000, karim = 5000, nicole = 7000, felipe = 7000,
    vicki = 1200, pete = 5000, drequan = 1500, mandy = 500,
    niko = 20000,
}
local BOND_TIME_S = 30
L.BOND_TIME_S = BOND_TIME_S

local BOND_CALL, BOND_CHAT, BOND_DOWN = 2, 2, -10
L.BOND_CALL = BOND_CALL
L.BOND_CHAT = BOND_CHAT
L.BOND_DOWN = BOND_DOWN

local CHAT_EVERY_S = 300
L.CHAT_EVERY_S = CHAT_EVERY_S

local function bond_level(s: Saved): (number, BondLevel)
    local index = 1
    for i, lv in BOND_LEVELS do
        if s.bond >= lv.at then index = i end
    end
    return index, BOND_LEVELS[index]
end
L.bond_level = bond_level

local function recruit_fee(l: Live): number
    if l.m.line then
        return 0
    end
    local base = RECRUIT_FEE[l.m.id] or 0
    local _, lv = bond_level(l.saved)
    return math.floor(base * (1 - lv.discount) / 50 + 0.5) * 50
end
L.recruit_fee = recruit_fee

local function add_bond(l: Live, points: number, why: string)
    local before = bond_level(l.saved)
    local rate = Ability.raul_rate(l)
    l.saved.bond = math.max(0, l.saved.bond + points)
    store(l.m, l.saved)
    local after, lv = bond_level(l.saved)
    if after ~= before then
        log(string.format("%s relationship: %s (%d, %s)", l.m.id, lv.name, l.saved.bond, why))
    end
    if after > before then
        local fee = recruit_fee(l)
        local base = RECRUIT_FEE[l.m.id] or 0
        local perk = if base == 0 or l.m.line then ""
            elseif fee == 0 then " " .. l.m.name .. " comes along for free now."
            else " Bringing " .. l.m.him .. " along now costs " .. Cash.format(fee) .. "."
        local ab = Ability.list[l.m.id]
        if ab ~= nil and ab.passive then
            if Ability.raul_rate(l) > rate then
                perk ..= string.format(" %s pays %d%% now.", ab.name, math.floor(Ability.raul_rate(l) * 100 + 0.5))
            end
        elseif ab ~= nil and after >= ab.level and before < ab.level and not l.saved.unlocked then
            perk ..= " " .. ab.name .. " costs half now."
        end
        Notice.show("You and " .. l.m.name .. " are now " .. string.lower(lv.name) .. "." .. perk, 5)
    end
end
L.add_bond = add_bond

-- The bank balance, read at most once a second while the app shows prices.
local bank_read = L.fill(L.bank_read, { at = -1.0, balance = nil :: number? })
local function bank_balance(): number?
    local now = vise.perf.now_ms() / 1000
    if now - bank_read.at > 1 then
        bank_read.at = now
        bank_read.balance = if Cash.available() then (Cash.balance("bank")) else nil
    end
    return bank_read.balance
end
L.bank_balance = bank_balance

-- Takes their fee from the bank; false (with the game's hint saying why) when
-- you can't pay it.
local function pay_fee(l: Live): boolean
    l.paid = nil
    local fee = recruit_fee(l)
    if fee <= 0 then return true end
    local result = Cash.spend("bank", fee, "crew: " .. l.m.id)
    bank_read.at = -1
    if not result.ok then
        Notice.show(string.format("%s wants %s to come along. %s.", l.m.name, Cash.format(fee),
            result.reason or "Not enough money"), 4)
        return false
    end
    l.paid = fee
    log(string.format("%s paid %s", l.m.id, Cash.format(fee)))
    return true
end
L.pay_fee = pay_fee

local function refund_fee(l: Live)
    if l.paid ~= nil and l.paid > 0 then
        Cash.add("bank", l.paid, "crew refund: " .. l.m.id)
        Ability.cut.ours += l.paid
        bank_read.at = -1
        log(string.format("%s refunded %s", l.m.id, Cash.format(l.paid)))
    end
    l.paid = nil
end
L.refund_fee = refund_fee

return L
