WeAreNameless = {}
local WAN = WeAreNameless

WAN.enabled = true

-- Saved before we overwrite the globals below, so we always have the real values to hash/fall back to.
local RealGetUnitName        = GetUnitName
local RealGetUnitDisplayName = GetUnitDisplayName
local RealGetRawUnitName     = GetRawUnitName

-- djb2 hash so the same account name always maps to the same pseudonym, without saving any state.
local function HashToIndex(str, mod)
    local hash = 5381
    for i = 1, #str do
        hash = (hash * 33 + string.byte(str, i)) % 2147483647
    end
    return hash % mod
end

local function Pseudonym(accountName)
    return string.format("Player%03d", HashToIndex(accountName, 1000))
end

local function ShouldAnonymize(unitTag)
    if not WAN.enabled then return false end
    if not unitTag or not DoesUnitExist(unitTag) then return false end
    if not IsUnitPlayer(unitTag) then return false end
    if AreUnitsEqual(unitTag, "player") then return false end
    return true
end

-- These three are the only calls that group frames, the reticle/target frame, and the
-- interact prompt actually resolve to across vanilla UI, AUI, Bandits UI and Lui Extended
-- (verified by reading their source - see eso-dev/_research/notes/name-anonymization-research.md).
function GetUnitName(unitTag)
    if ShouldAnonymize(unitTag) then
        return Pseudonym(RealGetUnitDisplayName(unitTag))
    end
    return RealGetUnitName(unitTag)
end

function GetUnitDisplayName(unitTag)
    if ShouldAnonymize(unitTag) then
        return "@" .. Pseudonym(RealGetUnitDisplayName(unitTag))
    end
    return RealGetUnitDisplayName(unitTag)
end

function GetRawUnitName(unitTag)
    if ShouldAnonymize(unitTag) then
        return Pseudonym(RealGetUnitDisplayName(unitTag))
    end
    return RealGetRawUnitName(unitTag)
end

SLASH_COMMANDS["/wan"] = function()
    WAN.enabled = not WAN.enabled
    d(string.format("[WeAreNameless] %s", WAN.enabled and "ON - other players' names are hidden" or "OFF - real names are shown"))
end
