--!strict
-- Shared access to the game's real money (GTA VI 1.0.2.1, VISE 0.5.2+), for the
-- dealership and later mods (real estate, hotels). Load with require("cash").
--
-- Everything goes through VISE::_ADD_CASH (sig u32,i64->i64: account pathset,
-- signed change -> the account's new balance, or -1 when refused). Confirmed
-- in-game by scripts/dealer_probe.luau (DEALERSHIP_PLAN.md, Phase 0):
--   * a change takes effect at once and the HUD / phone bank screen follow;
--   * a change of 0 reads the balance without changing it;
--   * an empty account refuses every change below 0, and a 0 read (-1).
-- Do not use ViseHelpers.get_currency_balance for money: the inventory native
-- behind it returns fixed, wrong numbers in this build.
--
-- API (amounts are whole dollars; every call is synchronous):
--   Cash.available() -> boolean
--   Cash.balance(account) -> (number?, string?)        balance, or nil + reason
--   Cash.can_afford(account, amount) -> (boolean, number?, string?)
--   Cash.spend(account, amount, reason) -> Result      never overdraws
--   Cash.add(account, amount, reason) -> Result
--   Cash.ACCOUNTS / Cash.ACCOUNT_LABELS
-- Result = { ok, balance?, reason?, to_wallet? }: `balance` is the new balance on
-- success, `reason` a short player-facing message on failure ("Not enough money", ...).
--
-- Deposits to the bank go through BuckMe (VISE 0.9.1+, VISE::_BANK_CREDIT): the
-- game's own bank transaction, which keeps to BuckMe's limit for this point in
-- the story. _ADD_CASH writes past that limit, and an over-limit account stops
-- ATMs paying out. When BuckMe is full, what doesn't fit is paid as cash on hand
-- (`to_wallet` says how much). Without the BuckMe native it's _ADD_CASH as before.
--
-- Every attempted spend and add is logged to vise.log as "cash: ...".

local Cash = {}

export type Account = "wallet" | "bank" | "stash"

export type Result = {
    ok: boolean,
    balance: number?,
    reason: string?,
    to_wallet: number?, -- a bank deposit BuckMe had no room for, paid as cash
}

Cash.ACCOUNTS = {
    wallet = 0x96F2DE61, -- PATHSET_PLAYER_CURRENCY: cash on hand
    bank = 0x545AA73A, -- PATHSET_PLAYER_CURRENCY_BANK: bank account
    stash = 0xA1768710, -- PATHSET_PLAYER_CURRENCY_STASH: safehouse stash
}

Cash.ACCOUNT_LABELS = {
    wallet = "cash",
    bank = "bank",
    stash = "stash",
}

-- One change above this is refused as a likely bug (the game's own caps are
-- not mapped yet; the bank was seen holding $2,025,000).
Cash.MAX_CHANGE = 50000000

local NATIVE = "VISE::_ADD_CASH"
local SIG = "u32,i64->i64"
local BANK_CREDIT = "VISE::_BANK_CREDIT" -- i64 amount -> i64 credited (0 full, -1 not ready)

local function log(message: string)
    vise.log("cash: " .. message)
end

local function pathset_of(account: Account): number?
    return (Cash.ACCOUNTS :: { [string]: number })[account]
end

local function valid_amount(amount: number): boolean
    return type(amount) == "number" and amount == amount and amount > 0 and amount % 1 == 0
        and amount <= Cash.MAX_CHANGE
end

function Cash.available(): boolean
    return vise.native.available() and vise.native.resolve(NATIVE) ~= nil
end

-- Raw call: (true, new_balance) or (false, nil | -1, error text).
local function change(pathset: number, delta: number): (boolean, number?, string?)
    local ok, result = pcall(vise.native.call, NATIVE, SIG, pathset, delta)
    if not ok then
        return false, nil, tostring(result)
    end
    if type(result) ~= "number" then
        return false, nil, "returned " .. tostring(result)
    end
    if result < 0 then
        return false, result, "refused"
    end
    return true, result, nil
end

-- The account's balance. An empty account refuses the read; that reads as 0.
function Cash.balance(account: Account): (number?, string?)
    local pathset = pathset_of(account)
    if pathset == nil then
        return nil, "Unknown account"
    end
    if not Cash.available() then
        return nil, "Money isn't available (needs VISE 0.5.0+)"
    end
    local ok, balance, err = change(pathset, 0)
    if ok then
        return balance, nil
    end
    if balance == -1 then
        return 0, nil
    end
    return nil, "Couldn't read the balance (" .. tostring(err) .. ")"
end

function Cash.can_afford(account: Account, amount: number): (boolean, number?, string?)
    local balance, err = Cash.balance(account)
    if balance == nil then
        return false, nil, err
    end
    return balance >= amount, balance, nil
end

function Cash.spend(account: Account, amount: number, reason: string): Result
    local pathset = pathset_of(account)
    if pathset == nil then
        return { ok = false, reason = "Unknown account" }
    end
    if not valid_amount(amount) then
        log(string.format("spend refused: bad amount %s (%s)", tostring(amount), reason))
        return { ok = false, reason = "Invalid price" }
    end
    local before, err = Cash.balance(account)
    if before == nil then
        log(string.format("spend $%d from %s refused: %s (%s)", amount, account, tostring(err), reason))
        return { ok = false, reason = err }
    end
    if before < amount then
        log(string.format("spend $%d from %s refused: balance $%d (%s)", amount, account, before, reason))
        return { ok = false, balance = before, reason = "Not enough money" }
    end
    local ok, after, why = change(pathset, -amount)
    if not ok or after == nil then
        log(string.format("spend $%d from %s FAILED: %s (%s)", amount, account, tostring(why), reason))
        return { ok = false, balance = before, reason = "The payment didn't go through" }
    end
    if after ~= before - amount then
        -- Money moved, but not by the expected amount: report it, never retry.
        log(string.format("spend $%d from %s ODD: $%d -> $%d (%s)", amount, account, before, after, reason))
    else
        log(string.format("spend $%d from %s: $%d -> $%d (%s)", amount, account, before, after, reason))
    end
    return { ok = true, balance = after }
end

function Cash.add(account: Account, amount: number, reason: string): Result
    local pathset = pathset_of(account)
    if pathset == nil then
        return { ok = false, reason = "Unknown account" }
    end
    if not valid_amount(amount) then
        log(string.format("add refused: bad amount %s (%s)", tostring(amount), reason))
        return { ok = false, reason = "Invalid amount" }
    end
    if not Cash.available() then
        return { ok = false, reason = "Money isn't available (needs VISE 0.5.0+)" }
    end
    local before = Cash.balance(account)
    if account == "bank" and vise.native.resolve(BANK_CREDIT) ~= nil then
        local okc, got = pcall(vise.native.call, BANK_CREDIT, "i64->i64", amount)
        if okc and type(got) == "number" and got >= 0 then
            local rest = amount - got
            local after = Cash.balance("bank")
            log(string.format("bank credit $%d of $%d via BuckMe: %s -> %s (%s)", got, amount,
                if before == nil then "?" else "$" .. tostring(before),
                if after == nil then "?" else "$" .. tostring(after), reason))
            if rest <= 0 then
                return { ok = true, balance = after }
            end
            -- BuckMe is full: the rest is handed over in cash.
            local okw, wallet, whyw = change(Cash.ACCOUNTS.wallet, rest)
            if okw then
                log(string.format("BuckMe full: $%d paid as cash, wallet now $%d (%s)", rest, wallet or -1, reason))
                return { ok = true, balance = after, to_wallet = rest }
            end
            log(string.format("BuckMe full and cash refused (%s): $%d to the bank directly (%s)",
                tostring(whyw), rest, reason))
            amount = rest
        else
            log(string.format("BuckMe credit unavailable (%s): bank deposit the old way (%s)",
                tostring(got), reason))
        end
    end
    local ok, after, why = change(pathset, amount)
    if not ok or after == nil then
        log(string.format("add $%d to %s FAILED: %s (%s)", amount, account, tostring(why), reason))
        return { ok = false, reason = "The deposit didn't go through" }
    end
    log(string.format("add $%d to %s: %s -> $%d (%s)", amount, account,
        if before == nil then "?" else "$" .. tostring(before), after, reason))
    return { ok = true, balance = after }
end

-- "$1,234,567"
function Cash.format(amount: number): string
    local negative = amount < 0
    local digits = tostring(math.floor(math.abs(amount)))
    local out = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1, 1) == "," then
        out = out:sub(2)
    end
    return (if negative then "-$" else "$") .. out
end

return Cash
