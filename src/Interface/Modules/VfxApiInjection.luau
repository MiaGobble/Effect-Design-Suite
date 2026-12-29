local VfxApiInjection = {}

-- Constants
local CLIENT_SCRIPT_NAME = "EDSSharedPlayEffect.client"
local SERVER_SCRIPT_NAME = "EDSSharedPlayEffect.server"
local CONTAINER_NAME = "EffectDesignerSuite"
local PACKAGES_FOLDER_NAME = "Packages"
local PESDE_FOLDER_NAME = ".pesde"
local SHARED_PACKAGE_NAMES = {"Seam", "Oklab"}

local CLIENT_SCRIPT_SOURCE = [[
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SharedFolder = ReplicatedStorage:WaitForChild("EffectDesignerSuite")
local PlayEffect = require(SharedFolder:WaitForChild("PlayEffect"))

shared.PlayEffect = function(target)
    return PlayEffect(target)
end
]]

local SERVER_SCRIPT_SOURCE = [[
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SharedFolder = ReplicatedStorage:WaitForChild("EffectDesignerSuite")
local PlayEffect = require(SharedFolder:WaitForChild("PlayEffect"))

shared.PlayEffect = function(target)
    return PlayEffect(target)
end
]]

-- Imports
local WorldSpaceAcceleration = require(script.Parent.WorldSpaceAcceleration)

local function ReplaceChild(container : Instance, name : string, template : Instance?)
    if not template then
        return nil
    end

    local Existing = container:FindFirstChild(name)
    if Existing then
        Existing:Destroy()
    end

    local Clone = template:Clone()
    Clone.Name = name
    Clone.Parent = container
    return Clone
end

-- Pesde packages link to a sibling .pesde folder, so both are copied. Only what plays at runtime is included, which leaves out Jian.
-- Older versions put Seam 1 directly in the container. It stays there, because part animations made back then still use it.
local function EnsureSharedPackages(container : Instance, packages : any)
    if container:FindFirstChild(PACKAGES_FOLDER_NAME) then
        return
    end

    local SharedPackages = Instance.new("Folder")
    SharedPackages.Name = PACKAGES_FOLDER_NAME

    local SharedSources = Instance.new("Folder")
    SharedSources.Name = PESDE_FOLDER_NAME
    SharedSources.Parent = SharedPackages

    for _, packageName in SHARED_PACKAGE_NAMES do
        packages[packageName]:Clone().Parent = SharedPackages

        for _, source in packages[PESDE_FOLDER_NAME]:GetChildren() do
            if source.Name:match("[^+]+$") == packageName:lower() then
                source:Clone().Parent = SharedSources
            end
        end
    end

    SharedPackages.Parent = container
end

function VfxApiInjection.EnsureSharedModules(binFolder : any)
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local PlaybackModules = binFolder:FindFirstChild("PlaybackModules")
    if not PlaybackModules then
        return nil
    end

    local Container = ReplicatedStorage:FindFirstChild(CONTAINER_NAME)
    if not Container then
        Container = Instance.new("Folder")
        Container.Name = CONTAINER_NAME
        Container.Parent = ReplicatedStorage
    end

    ReplaceChild(Container, "PlayEffect", PlaybackModules:FindFirstChild("PlayEffect"))
    ReplaceChild(Container, "PartAnimation", PlaybackModules:FindFirstChild("PartAnimation"))

    EnsureSharedPackages(Container, binFolder[PACKAGES_FOLDER_NAME])

    return Container
end

function VfxApiInjection.IsEnabled() : boolean
    local StarterPlayerScripts = game:GetService("StarterPlayer").StarterPlayerScripts

    return StarterPlayerScripts:FindFirstChild(CLIENT_SCRIPT_NAME) ~= nil and game:GetService("ServerScriptService"):FindFirstChild(SERVER_SCRIPT_NAME) ~= nil
end

function VfxApiInjection.Enable(binFolder : Instance)
    local StarterPlayer = game:GetService("StarterPlayer")
    local ServerScriptService = game:GetService("ServerScriptService")

    VfxApiInjection.EnsureSharedModules(binFolder)

    local SharedClientScript = StarterPlayer.StarterPlayerScripts:FindFirstChild(CLIENT_SCRIPT_NAME)
    if not SharedClientScript then
        SharedClientScript = Instance.new("LocalScript")
        SharedClientScript.Name = CLIENT_SCRIPT_NAME
        SharedClientScript.Source = CLIENT_SCRIPT_SOURCE
        SharedClientScript.Parent = StarterPlayer.StarterPlayerScripts
    end

    local SharedServerScript = ServerScriptService:FindFirstChild(SERVER_SCRIPT_NAME)
    if not SharedServerScript then
        SharedServerScript = Instance.new("Script")
        SharedServerScript.Name = SERVER_SCRIPT_NAME
        SharedServerScript.Source = SERVER_SCRIPT_SOURCE
        SharedServerScript.Parent = ServerScriptService
    end

    WorldSpaceAcceleration.EnsureScript()
end

function VfxApiInjection.Disable()
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local StarterPlayer = game:GetService("StarterPlayer")
    local ServerScriptService = game:GetService("ServerScriptService")

    local SharedClientScript = StarterPlayer.StarterPlayerScripts:FindFirstChild(CLIENT_SCRIPT_NAME)
    if SharedClientScript then
        SharedClientScript:Destroy()
    end

    local SharedServerScript = ServerScriptService:FindFirstChild(SERVER_SCRIPT_NAME)
    if SharedServerScript then
        SharedServerScript:Destroy()
    end

    local Container = ReplicatedStorage:FindFirstChild(CONTAINER_NAME)
    if Container then
        local PlayEffectModule = Container:FindFirstChild("PlayEffect")
        if PlayEffectModule then
            PlayEffectModule:Destroy()
        end

        if #Container:GetChildren() == 0 then
            Container:Destroy()
        end
    end
end

return VfxApiInjection
