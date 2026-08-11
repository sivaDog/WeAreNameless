WeAreNameless = {}
local WAN = WeAreNameless

local DEFAULTS = {
    enabled = true,
    anonymizeSelf = true,
    anonymizeGroupList = false,
}

-- Default until SavedVariables load on EVENT_ADD_ON_LOADED.
WAN.enabled = DEFAULTS.enabled
WAN.anonymizeSelf = DEFAULTS.anonymizeSelf
WAN.anonymizeGroupList = DEFAULTS.anonymizeGroupList

-- Saved before we overwrite the globals below, so we always have the real values to hash/fall back to.
local RealGetUnitName        = GetUnitName
local RealGetUnitDisplayName = GetUnitDisplayName
local RealGetRawUnitName     = GetRawUnitName
local RealJumpToGroupMember  = JumpToGroupMember
local RealGroupInviteByName  = GroupInviteByName
local RealIsPlayerInGroup    = IsPlayerInGroup
local RealTryGroupInviteByName = TryGroupInviteByName
local RealGroupKickByName    = GroupKickByName

-- While true, name getters return real names (GAF list rebuild, AutoInvite matching, etc.).
local suppressAnonymize = false

-- Pseudonym -> real names, filled when we anonymize a unit this session.
local fakeToRealDisplay = {}
local fakeToRealCharacter = {}

-- djb2 hash so the same account name always maps to the same pseudonym.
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

local function PlainName(name)
    if not name then return nil end
    return zo_strformat("<<1>>", name):gsub("^@", "")
end

local function RememberMapping(unitTag, fakePlain)
    if not fakePlain then return end
    local displayName = RealGetUnitDisplayName(unitTag)
    local characterName = PlainName(RealGetUnitName(unitTag))
    if displayName and displayName ~= "" then
        fakeToRealDisplay[fakePlain] = displayName
    end
    if characterName and characterName ~= "" then
        fakeToRealCharacter[fakePlain] = characterName
    end
end

local function ShouldAnonymize(unitTag)
    if suppressAnonymize then return false end
    if not WAN.enabled then return false end
    if not unitTag or not DoesUnitExist(unitTag) then return false end
    if not IsUnitPlayer(unitTag) then return false end
    -- Many addons use GetUnitName("player") as character identity (WPamA, etc.).
    -- Never rewrite the literal "player" tag; still anonymize self via groupN tags.
    if unitTag == "player" then return false end
    if AreUnitsEqual(unitTag, "player") and not WAN.anonymizeSelf then return false end
    return true
end

local function AnonymousUnitName(unitTag, accountStyle)
    if AreUnitsEqual(unitTag, "player") then
        -- GetUnitDisplayName("player") stays real (identity). Returning "You" here for
        -- groupN tags would break lookups like CrutchAlerts' GetGroupTagNumberForDisplayName
        -- which compares GetUnitDisplayName("player") to GetUnitDisplayName(groupN).
        if accountStyle then
            return RealGetUnitDisplayName(unitTag)
        end
        RememberMapping(unitTag, "You")
        return "You"
    end

    local displayName = RealGetUnitDisplayName(unitTag)
    local fake = Pseudonym(displayName)
    RememberMapping(unitTag, fake)
    return accountStyle and "@" .. fake or fake
end

local function Persist()
    if not WAN.sv then return end
    WAN.sv.enabled = WAN.enabled
    WAN.sv.anonymizeSelf = WAN.anonymizeSelf
    WAN.sv.anonymizeGroupList = WAN.anonymizeGroupList
end

function WAN.SetEnabled(enabled)
    WAN.enabled = enabled and true or false
    Persist()
    WAN.RefreshGroupList()
end

function WAN.SetAnonymizeSelf(enabled)
    WAN.anonymizeSelf = enabled and true or false
    Persist()
    WAN.RefreshGroupList()
end

function WAN.SetAnonymizeGroupList(enabled)
    WAN.anonymizeGroupList = enabled and true or false
    Persist()
    WAN.RefreshGroupList()
end

function WAN.RefreshGroupList()
    if GROUP_LIST_MANAGER and GROUP_LIST_MANAGER.RefreshData then
        GROUP_LIST_MANAGER:RefreshData()
    end
end

-- Call a function with name getters returning real names (restores flag even on error).
local function CallWithRealNames(fn, ...)
    local previous = suppressAnonymize
    suppressAnonymize = true
    local results = { pcall(fn, ...) }
    suppressAnonymize = previous
    if not results[1] then
        error(results[2], 2)
    end
    return unpack(results, 2, #results)
end

local function WrapWithRealNames(fn)
    if type(fn) ~= "function" then return fn end
    return function(...)
        return CallWithRealNames(fn, ...)
    end
end

-- These three are the only calls that group frames, the reticle/target frame, and the
-- interact prompt actually resolve to across vanilla UI, AUI, Bandits UI and Lui Extended.
function GetUnitName(unitTag)
    if ShouldAnonymize(unitTag) then
        return AnonymousUnitName(unitTag, false)
    end
    return RealGetUnitName(unitTag)
end

function GetUnitDisplayName(unitTag)
    if ShouldAnonymize(unitTag) then
        return AnonymousUnitName(unitTag, true)
    end
    return RealGetUnitDisplayName(unitTag)
end

function GetRawUnitName(unitTag)
    if ShouldAnonymize(unitTag) then
        return AnonymousUnitName(unitTag, false)
    end
    return RealGetRawUnitName(unitTag)
end

-- APIs that consume a player name (often taken from our wrapped getters) need the real name.
local function ResolveRealName(name)
    if not WAN.enabled or not name or name == "" then return name end

    local plainName = PlainName(name)
    if not plainName or plainName == "" then return name end

    if plainName == "You" then
        return RealGetUnitDisplayName("player")
    end

    local mappedDisplay = fakeToRealDisplay[plainName]
    if mappedDisplay then return mappedDisplay end

    local mappedCharacter = fakeToRealCharacter[plainName]
    if mappedCharacter then return mappedCharacter end

    for i = 1, GetGroupSize() do
        local unitTag = GetGroupUnitTagByIndex(i)
        if unitTag then
            local displayName = RealGetUnitDisplayName(unitTag)
            if displayName and Pseudonym(displayName) == plainName then
                RememberMapping(unitTag, plainName)
                return displayName
            end
            local characterName = PlainName(RealGetUnitName(unitTag))
            if characterName and characterName == plainName then
                return name
            end
        end
    end

    return name
end

function JumpToGroupMember(name)
    return RealJumpToGroupMember(ResolveRealName(name))
end

function GroupInviteByName(name)
    return RealGroupInviteByName(ResolveRealName(name))
end

function IsPlayerInGroup(name)
    return RealIsPlayerInGroup(ResolveRealName(name))
end

function TryGroupInviteByName(name, ...)
    return RealTryGroupInviteByName(ResolveRealName(name), ...)
end

function GroupKickByName(name)
    return RealGroupKickByName(ResolveRealName(name))
end

-- Group & Activity Finder member list is built via GROUP_LIST_MANAGER:BuildMasterList().
local function HookGroupListManager()
    if not GROUP_LIST_MANAGER or GROUP_LIST_MANAGER._wanBuildMasterListHooked then return end

    local original = GROUP_LIST_MANAGER.BuildMasterList
    GROUP_LIST_MANAGER.BuildMasterList = function(self)
        local shouldSuppress = WAN.enabled and not WAN.anonymizeGroupList
        local previous = suppressAnonymize
        suppressAnonymize = shouldSuppress or previous
        local ok, err = pcall(original, self)
        suppressAnonymize = previous
        if not ok then error(err, 2) end
    end
    GROUP_LIST_MANAGER._wanBuildMasterListHooked = true
end

-- AutoInvite keys group membership / invite state by GetUnitName(groupN). While those
-- functions run, return real names so invite tracking and kick logic keep working.
local function HookAutoInvite()
    if not AutoInvite then return end

    if not AutoInvite._wanMethodsHooked then
        local methodNames = {
            "IsPlayerInSameGroup",
            "checkSentInvites",
            "checkOffline",
            "kickByName",
            "kickCheck",
            "resetGroup",
            "processQueue",
            "playerLeave",
            "offlineEvent",
        }

        for _, methodName in ipairs(methodNames) do
            if type(AutoInvite[methodName]) == "function" then
                AutoInvite[methodName] = WrapWithRealNames(AutoInvite[methodName])
            end
        end
        AutoInvite._wanMethodsHooked = true
    end

    if AI_SmallGroupListing and not AI_SmallGroupListing._wanCompatibilityHooked then
        if type(AI_SmallGroupListing.BuildMasterList) == "function" then
            AI_SmallGroupListing.BuildMasterList = WrapWithRealNames(AI_SmallGroupListing.BuildMasterList)
        end
        AI_SmallGroupListing._wanCompatibilityHooked = true
    end

    if AI_SLG_Entry and not AI_SLG_Entry._wanCompatibilityHooked then
        if type(AI_SLG_Entry.Update) == "function" then
            AI_SLG_Entry.Update = WrapWithRealNames(AI_SLG_Entry.Update)
        end
        AI_SLG_Entry._wanCompatibilityHooked = true
    end
end

local function OnAddOnLoaded(_, addonName)
    if addonName == "AutoInvite" then
        HookAutoInvite()
        return
    end

    if addonName ~= "WeAreNameless" then return end

    WAN.sv = ZO_SavedVars:NewAccountWide("WeAreNamelessSavedVars", 1, nil, DEFAULTS)
    WAN.enabled = WAN.sv.enabled
    WAN.anonymizeSelf = WAN.sv.anonymizeSelf
    WAN.anonymizeGroupList = WAN.sv.anonymizeGroupList

    HookGroupListManager()
    HookAutoInvite()
    if WAN.CreateSettingsMenu then
        WAN.CreateSettingsMenu()
    end
end

EVENT_MANAGER:RegisterForEvent("WeAreNameless", EVENT_ADD_ON_LOADED, OnAddOnLoaded)

-- AutoInvite builds its UI on PLAYER_ACTIVATED; re-hook once those classes exist.
EVENT_MANAGER:RegisterForEvent("WeAreNameless", EVENT_PLAYER_ACTIVATED, function()
    HookAutoInvite()
end)

SLASH_COMMANDS["/wan"] = function(argument)
    local command = string.lower((argument or ""):match("^%s*(.-)%s*$") or "")
    if command == "settings" or command == "config" then
        if not WAN.OpenSettings or not WAN.OpenSettings() then
            d("[WeAreNameless] LibAddonMenu-2.0 is required for settings.")
        end
        return
    end

    WAN.SetEnabled(not WAN.enabled)
    d(string.format("[WeAreNameless] %s", WAN.enabled and "ON - player names are hidden" or "OFF - real names are shown"))
end
