-- Arithmetic on whole numbers held as decimal digit strings ("1796225876").
--
-- This engine's Lua numbers round like a 32-bit float (24-bit mantissa), so a unix
-- time (~1.8e9) only survives as a number in 128s steps. Times are therefore kept as
-- digit text, and every step here works one digit at a time so no intermediate value
-- gets anywhere near 2^24.
--
-- Not merged into the `helpers` facade (its short names would collide); require it.
local digits = {}

-- Canonical digit text (no sign, no leading zeros, "0" for zero), or nil.
function digits.Normalize(text)
    if type(text) ~= "string" then
        return nil
    end
    local body = text:match("^%s*(%d+)%s*$")
    if body == nil then
        return nil
    end
    body = body:gsub("^0+", "")
    if body == "" then
        return "0"
    end
    return body
end

-- Digit text for a whole number >= 0, or nil for nil/NaN/inf/negative input. A number
-- past 2^24 has already been rounded by the engine; this cannot bring digits back.
function digits.FromNumber(value)
    if type(value) ~= "number" or value ~= value or value == math.huge or value < 0 then
        return nil
    end
    return string.format("%.0f", math.floor(value))
end

-- -1, 0 or 1 for a < b, a == b, a > b. nil when either is not digit text.
function digits.Compare(a, b)
    a, b = digits.Normalize(a), digits.Normalize(b)
    if a == nil or b == nil then
        return nil
    end
    if #a ~= #b then
        return #a < #b and -1 or 1
    end
    if a == b then
        return 0
    end
    return a < b and -1 or 1
end

-- a + b as digit text.
function digits.Add(a, b)
    a, b = digits.Normalize(a), digits.Normalize(b)
    if a == nil or b == nil then
        return nil
    end
    local out = {}
    local carry = 0
    local i, j = #a, #b
    while i >= 1 or j >= 1 or carry > 0 do
        local da = i >= 1 and (a:byte(i) - 48) or 0
        local db = j >= 1 and (b:byte(j) - 48) or 0
        local sum = da + db + carry
        carry = sum >= 10 and 1 or 0
        out[#out + 1] = string.char(48 + (sum % 10))
        i, j = i - 1, j - 1
    end
    return digits.Normalize(string.reverse(table.concat(out)))
end

-- a - b as digit text, or nil when b > a (or either is not digit text).
function digits.Sub(a, b)
    local order = digits.Compare(a, b)
    if order == nil or order < 0 then
        return nil
    end
    a, b = digits.Normalize(a), digits.Normalize(b)
    local out = {}
    local borrow = 0
    local j = #b
    for i = #a, 1, -1 do
        local da = (a:byte(i) - 48) - borrow
        local db = j >= 1 and (b:byte(j) - 48) or 0
        if da < db then
            da = da + 10
            borrow = 1
        else
            borrow = 0
        end
        out[#out + 1] = string.char(48 + (da - db))
        j = j - 1
    end
    return digits.Normalize(string.reverse(table.concat(out)))
end

-- a * k for a small whole k (0 <= k <= 1e6), as digit text.
function digits.MulSmall(a, k)
    a = digits.Normalize(a)
    k = tonumber(k)
    if a == nil or k == nil or k < 0 or k > 1000000 or k % 1 ~= 0 then
        return nil
    end
    local out = {}
    local carry = 0
    for i = #a, 1, -1 do
        local product = (a:byte(i) - 48) * k + carry
        out[#out + 1] = string.char(48 + (product % 10))
        carry = math.floor(product / 10)
    end
    while carry > 0 do
        out[#out + 1] = string.char(48 + (carry % 10))
        carry = math.floor(carry / 10)
    end
    return digits.Normalize(string.reverse(table.concat(out)))
end

-- Long division by a small whole k (1 <= k <= 1e6): quotient text, remainder number.
function digits.DivSmall(a, k)
    a = digits.Normalize(a)
    k = tonumber(k)
    if a == nil or k == nil or k < 1 or k > 1000000 or k % 1 ~= 0 then
        return nil, nil
    end
    local out = {}
    local remainder = 0
    for i = 1, #a do
        remainder = remainder * 10 + (a:byte(i) - 48)
        local q = math.floor(remainder / k)
        out[#out + 1] = string.char(48 + q)
        remainder = remainder - q * k
    end
    return digits.Normalize(table.concat(out)), remainder
end

-- a + n for a whole number n of either sign (|n| small enough to be exact), as digit
-- text. nil when the result would be negative.
function digits.AddInt(a, n)
    n = tonumber(n)
    if n == nil or n ~= n or n == math.huge or n == -math.huge then
        return nil
    end
    n = math.floor(n + 0.5)
    if n >= 0 then
        return digits.Add(a, digits.FromNumber(n))
    end
    return digits.Sub(a, digits.FromNumber(-n))
end

-- a - b as a number. Exact while |a - b| < 2^24 (about 194 days in seconds).
function digits.Difference(a, b)
    local order = digits.Compare(a, b)
    if order == nil then
        return nil
    end
    if order >= 0 then
        return tonumber(digits.Sub(a, b))
    end
    return -tonumber(digits.Sub(b, a))
end

return digits
