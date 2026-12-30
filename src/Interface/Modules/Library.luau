local Library = {}

-- Types
export type Entry = {
    Id : string,
    Kind : string,
    Name : string,
}

-- Constants
const INDEX_KEY = "EffectDesignerSuiteLibrary"
const ITEM_KEY_PREFIX = "EffectDesignerSuiteLibraryItem_"

-- Services
const EncodingService = game:GetService("EncodingService")
const HttpService = game:GetService("HttpService")
const SerializationService = game:GetService("SerializationService")

-- Imports
local Bin = script.Parent.Parent.Parent
local States = require(Bin.Objects.States)

-- Variables
local Plugin = script:FindFirstAncestorWhichIsA("Plugin") :: Plugin

-- Quotes and backslashes can corrupt the settings file, so everything is saved as Base64
local function Encode(value : any) : string
    return buffer.tostring(EncodingService:Base64Encode(SerializationService:SerializeValue(value)))
end

local function Decode(text : any) : any
    if typeof(text) ~= "string" then
        return nil
    end

    local Success, Value = pcall(function()
        return SerializationService:DeserializeValue(EncodingService:Base64Decode(buffer.fromstring(text)))
    end)

    return if Success then Value else nil
end

local function TrySave(key : string, value : any) : boolean
    local Success, Text = pcall(Encode, value)

    if not Success then
        return false
    end

    Plugin:SetSetting(key, Text)

    return Plugin:GetSetting(key) == Text
end

-- Settings can read as nil while another Studio window writes them, so that keeps the entries already loaded
local function ReadEntries() : {Entry}
    return Decode(Plugin:GetSetting(INDEX_KEY)) or States.LibraryEntries:Get()
end

local function TrySaveEntries(entries : {Entry}) : boolean
    local IsSaved = TrySave(INDEX_KEY, entries)

    if IsSaved then
        States.LibraryEntries:Set(entries)
    end

    return IsSaved
end

local function GetUniqueName(entries : {Entry}, kind : string, name : string) : string
    local TakenNames = {}
    local UniqueName = name
    local Suffix = 2

    for _, entry in entries do
        if entry.Kind == kind then
            TakenNames[entry.Name] = true
        end
    end

    while TakenNames[UniqueName] do
        UniqueName = `{name} {Suffix}`
        Suffix += 1
    end

    return UniqueName
end

function Library.AreEntriesEqual(left : Entry, right : Entry) : boolean
    return left.Id == right.Id
end

-- Shows what another Studio window saved
function Library.Refresh()
    local Entries = ReadEntries()
    local LoadedEntries = States.LibraryEntries:Get()

    if #Entries ~= #LoadedEntries then
        States.LibraryEntries:Set(Entries)
        return
    end

    for index, entry in Entries do
        if not Library.AreEntriesEqual(entry, LoadedEntries[index]) then
            States.LibraryEntries:Set(Entries)
            return
        end
    end
end

function Library.Save(kind : string, name : string, data : any) : boolean
    local Entries = table.clone(ReadEntries())
    local Id = HttpService:GenerateGUID(false)

    table.insert(Entries, {
        Id = Id,
        Kind = kind,
        Name = GetUniqueName(Entries, kind, name),
    })

    -- The item goes first, so the list never has an entry without one
    return TrySave(ITEM_KEY_PREFIX .. Id, data) and TrySaveEntries(Entries)
end

function Library.Load(entry : Entry) : any
    return Decode(Plugin:GetSetting(ITEM_KEY_PREFIX .. entry.Id))
end

function Library.Delete(entry : Entry) : boolean
    local Entries = {}

    for _, otherEntry in ReadEntries() do
        if not Library.AreEntriesEqual(entry, otherEntry) then
            table.insert(Entries, otherEntry)
        end
    end

    if not TrySaveEntries(Entries) then
        return false
    end

    Plugin:SetSetting(ITEM_KEY_PREFIX .. entry.Id, nil)

    return true
end

return Library
