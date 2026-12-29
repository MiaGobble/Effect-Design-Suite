local Advanced = {}

-- Services
const SelectionService = game:GetService("Selection")

-- Imports
local Interface = script.Parent.Parent
local Bin = Interface.Parent
local Modules = Interface.Modules
local States = require(Bin.Objects.States)
local Seam = require(Bin.Packages.Seam)
local EmitUtils = require(Interface.EmitUtils)
local VfxApiInjection = require(Modules.VfxApiInjection)
local WorldSpaceAcceleration = require(Modules.WorldSpaceAcceleration)
local ChangeHistory = require(Modules.ChangeHistory)

local function CreateIndicator(kind : string)
    ChangeHistory.Record(`Create {kind} Animation`, function()
        SelectionService:Set({EmitUtils:CreateNewAnimationIndicator(States.RawSelection:Get()[1], kind)})
    end)
end

local function InsertPlayEffect()
    ChangeHistory.Record("Insert PlayEffect Module", function()
        local Parent = States.RawSelection:Get()[1]
        local ExistingModule = Parent:FindFirstChild("PlayEffect")
        local NewModule = Bin.PlaybackModules.PlayEffect:Clone()

        VfxApiInjection.EnsureSharedModules(Bin)

        if ExistingModule then
            ExistingModule:Destroy()
        end

        NewModule.Parent = Parent
        SelectionService:Set({NewModule})
    end)
end

local function InsertTemplate()
    ChangeHistory.Record("Insert Effect Module Template", function()
        local Template = Bin.PlaybackModules.EffectModuleTemplate:Clone()
        Template.Parent = States.RawSelection:Get()[1]
        SelectionService:Set({Template})
    end)
end

local function CreateActionButton(scope : any, layoutOrder : number, text : string, tooltip : string, active : any, callback : () -> ()) : TextButton
    local Button = scope:TextButton({
        LayoutOrder = layoutOrder,
        Size = UDim2.new(1, 0, 0, 35),
        Text = text,
        Active = active,
        [Seam.OnEvent "Activated"] = callback,
    })

    scope:Tooltip({
        Target = Button,
        Text = tooltip,
    })

    return Button
end

local function GetSelectedEmitters() : {ParticleEmitter}
    local Emitters = {}

    for _, instance in States.CurrentlySelected:Get() do
        if instance:IsA("ParticleEmitter") then
            table.insert(Emitters, instance)
        end
    end

    return Emitters
end

local function IsWorldSpaceEnabled() : boolean
    local Emitters = GetSelectedEmitters()

    for _, emitter in Emitters do
        if not WorldSpaceAcceleration.IsEnabled(emitter) then
            return false
        end
    end

    return #Emitters > 0
end

local function BindWorldSpaceAcceleration(scope : any) : any
    local IsEnabled = scope:Value(IsWorldSpaceEnabled())

    scope:OnChanged(States.CurrentlySelected, function()
        IsEnabled:Set(IsWorldSpaceEnabled())
    end)

    scope:OnChanged(IsEnabled, function()
        if IsEnabled:Get() == IsWorldSpaceEnabled() then
            return
        end

        ChangeHistory.Record("Set World Space Acceleration", function()
            for _, emitter in GetSelectedEmitters() do
                WorldSpaceAcceleration.SetEnabled(emitter, IsEnabled:Get())
            end
        end)
    end)

    return IsEnabled
end

local function BindVfxApi(scope : any) : any
    local IsInjected = scope:Value(false)

    scope:OnChanged(IsInjected, function()
        ChangeHistory.Record(if IsInjected:Get() then "Enable VFX API" else "Disable VFX API", function()
            if IsInjected:Get() then
                VfxApiInjection.Enable(Bin)
            else
                VfxApiInjection.Disable()
            end
        end)
    end)

    VfxApiInjection.Disable()

    return IsInjected
end

function Advanced.Create(scope : any, selection : any) : DockWidgetPluginGui
    local HasSelection = selection.HasRawSelection
    local IsConfirmingReplace = scope:Value(false)

    local Widget = scope:ListWidget({
        WidgetId = "EffectDesignerSuiteAdvanced",
        Title = "Effect Designer Suite — Advanced",
        InitialEnabled = false,
        OverridePreviousState = false,
        DefaultWidth = 320,
        DefaultHeight = 480,
        MinimumWidth = 320,
        MinimumHeight = 320,

        [Seam.Children] = {
            scope:ListSection({
                LayoutOrder = 1,
                Text = "Animation",
                DefaultOpen = true,

                [Seam.Children] = {
                    CreateActionButton(scope, 1, "Create Bezier Animation", "Adds a bezier path animation to the selected instance.", HasSelection, function()
                        CreateIndicator("Bezier")
                    end),

                    CreateActionButton(scope, 2, "Create Tween Animation", "Adds a tween animation to the selected instance.", HasSelection, function()
                        CreateIndicator("Tween")
                    end),
                },
            }),

            scope:ListSection({
                LayoutOrder = 2,
                Text = "Programming",
                DefaultOpen = true,

                [Seam.Children] = {
                    CreateActionButton(scope, 1, "Insert PlayEffect Module", "Adds the module that plays effects from your own scripts.", HasSelection, function()
                        if States.RawSelection:Get()[1]:FindFirstChild("PlayEffect") then
                            IsConfirmingReplace:Set(true)
                        else
                            InsertPlayEffect()
                        end
                    end),

                    CreateActionButton(scope, 2, "Insert Effect Module Template", "Adds a module to write a custom effect in.", HasSelection, InsertTemplate),

                    scope:SettingRow({
                        LayoutOrder = 3,
                        Title = "Inject VFX API",
                        Description = "Adds scripts to the place that let your game play effects.",
                        Value = BindVfxApi(scope),
                    }),
                },
            }),

            scope:ListSection({
                LayoutOrder = 3,
                Text = "Behavior",
                DefaultOpen = true,

                [Seam.Children] = {
                    scope:SettingRow({
                        Title = "World space acceleration",
                        Description = "Keeps the acceleration of LockedToPart emitters in world space when their part rotates.",
                        Value = BindWorldSpaceAcceleration(scope),
                        Active = selection.HasParticleEmitterSelection,
                    }),
                },
            }),
        },
    })

    scope:ConfirmDialog({
        Parent = Widget,
        IsOpen = IsConfirmingReplace,
        Title = "Replace PlayEffect?",
        Text = "The selected instance already has a child named PlayEffect. Any changes made to it will be lost.",
        ConfirmText = "Replace",

        OnConfirm = function()
            if #States.RawSelection:Get() > 0 then
                InsertPlayEffect()
            end
        end,
    })

    return Widget
end

return Advanced
