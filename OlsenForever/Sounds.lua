-- Alert sounds the modules can play and offer in a dropdown.
OlsenForever = OlsenForever or {} -- the recorder loads first and creates it

local BUILTIN = {
    { "Map Ping", SOUNDKIT.MAP_PING or 3175 },
    { "Raid Warning", SOUNDKIT.RAID_WARNING },
    { "Ready Check", SOUNDKIT.READY_CHECK },
    { "Alarm Clock", SOUNDKIT.ALARM_CLOCK_WARNING_3 },
    { "Whisper", SOUNDKIT.TELL_MESSAGE },
    { "Weapon Oil", 3084 }, -- the game's own sound for applying a wizard or mana oil
}

-- Sounds shared by other addons (BigWigs, EllesmereUI, ...), if any.
local function SharedMedia()
    return LibStub("LibSharedMedia-3.0", true)
end

-- Plays `fallback`, a built-in sound, when the addon the chosen sound came from is gone.
function OlsenForever.PlaySound(name, fallback)
    for _, s in ipairs(BUILTIN) do
        if s[1] == name and s[2] then
            PlaySound(s[2], "Master")
            return
        end
    end
    local lsm = SharedMedia()
    local path = lsm and lsm:Fetch("sound", name, true)
    if path then
        PlaySoundFile(path, "Master")
    elseif fallback then
        OlsenForever.PlaySound(fallback)
    end
end

-- For row:AddMenu: picks the sound in db[key], and plays it when chosen.
function OlsenForever.SoundMenu(db, key)
    local function IsSelected(name) return db[key] == name end
    local function Select(name)
        db[key] = name
        OlsenForever.PlaySound(name)
    end
    return function(root)
        root:SetScrollMode(300)
        local listed = {}
        for _, s in ipairs(BUILTIN) do
            if s[2] then
                listed[s[1]] = true
                root:CreateRadio(s[1], IsSelected, Select, s[1])
            end
        end
        local lsm = SharedMedia()
        for _, name in ipairs(lsm and lsm:List("sound") or {}) do
            if name ~= "None" and not listed[name] then
                root:CreateRadio(name, IsSelected, Select, name)
            end
        end
    end
end
