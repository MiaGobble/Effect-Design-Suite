local Editing = {}

-- Constants
const MATH_OPERATIONS = {"Add", "Subtract", "Multiply", "Divide"}

const MATH_PROPERTIES = {
    "Size",
    "Transparency",
    "Squash",
    "Speed",
    "Lifetime",
    "Rate",
    "Rotation",
    "RotSpeed",
    "Drag",
    "Brightness",
    "LightEmission",
    "LightInfluence",
    "ZOffset",
    "TimeScale",
    "VelocityInheritance",
    "FlipbookFramerate",
}

-- Imports
local Interface = script.Parent.Parent
local Bin = Interface.Parent
local States = require(Bin.Objects.States)
local Seam = require(Bin.Packages.Seam)
local EmitUtils = require(Interface.EmitUtils)
local EffectOps = require(Interface.Modules.EffectOps)
local EffectScaling = require(Interface.Modules.EffectScaling)

local function CreateTargetText(scope : any, selection : any, count : any, noun : string, emptyText : string) : TextLabel
    return scope:Text({
        LayoutOrder = 1,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        Active = false,

        Text = scope:Computed(function(use)
            return if use(count) > 0 then `Applies to {selection.FormatCount(use(count), noun)}` else emptyText
        end),
    })
end

local function CreateMultiplierControls(scope : any, selection : any, layoutOrder : number, title : string, applyText : string, apply : (multiplier : number, instances : {Instance}) -> ()) : {any}
    local Multiplier = scope:Value(1)

    return {
        scope:Slider({
            LayoutOrder = layoutOrder,
            Title = title,
            Min = 0.5,
            Max = 2,
            Step = 0.1,
            Value = Multiplier,
            AllowOutOfRangeText = true,
            Active = selection.HasRawSelection,
        }),

        scope:TextButton({
            LayoutOrder = layoutOrder + 1,
            Size = UDim2.new(1, 0, 0, 35),
            Text = applyText,
            Active = selection.HasRawSelection,

            [Seam.OnEvent "Activated"] = function()
                apply(Multiplier:Get(), States.RawSelection:Get())
            end,
        }),
    }
end

local function CreateScalePage(scope : any, selection : any) : {any}
    return {
        scope:Text({
            LayoutOrder = 1,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            Active = false,

            Text = scope:Computed(function(use)
                local Count = use(selection.RawSelectionCount)

                return if Count > 0 then `Applies to {selection.FormatCount(Count, "selected instance")} and everything inside, including parts` else "Select an effect to scale."
            end),
        }),

        CreateMultiplierControls(scope, selection, 2, "Size", "Apply Size", EffectScaling.ApplySize),
        CreateMultiplierControls(scope, selection, 4, "Speed", "Apply Speed", EffectScaling.ApplySpeed),
    }
end

local function CreateMathPage(scope : any, selection : any) : {any}
    local Property = scope:Value("Size")
    local Amount = scope:Value(3)
    local Buttons = {}

    for index, operation in MATH_OPERATIONS do
        table.insert(Buttons, scope:TextButton({
            LayoutOrder = index,
            Size = UDim2.new(0.25, -6, 1, 0),
            Text = operation,
            Active = selection.HasParticleEmitterSelection,

            [Seam.OnEvent "Activated"] = function()
                EffectOps.ApplyMathOperation(Amount:Get(), Property:Get(), operation:lower(), States.CurrentlySelected:Get())
            end,
        }))
    end

    return {
        CreateTargetText(scope, selection, selection.ParticleEmitterCount, "ParticleEmitter", "Select a ParticleEmitter to change."),

        scope:PropertyRow({
            LayoutOrder = 2,
            Title = "Property",
            Active = selection.HasParticleEmitterSelection,

            [Seam.Children] = {
                scope:Dropdown({
                    Size = UDim2.fromScale(1, 1),
                    Options = MATH_PROPERTIES,
                    Value = Property,
                    Active = selection.HasParticleEmitterSelection,
                }),
            },
        }),

        scope:Slider({
            LayoutOrder = 3,
            Title = "Amount",
            Min = -10,
            Max = 10,
            Step = 0.1,
            Value = Amount,
            AllowOutOfRangeText = true,
            Active = selection.HasParticleEmitterSelection,
        }),

        scope:Row({
            LayoutOrder = 4,
            [Seam.Children] = Buttons,
        }),
    }
end

local function CreatePathsPage(scope : any) : {any}
    local IsPreviewingPaths = scope:Value(false)

    scope:OnChanged(IsPreviewingPaths, function()
        EmitUtils:SetPathPreviewEnabled(IsPreviewingPaths:Get())
    end)

    -- Clears a preview that was saved with the place
    EmitUtils:SetPathPreviewEnabled(false)

    scope:AddObject(function()
        EmitUtils:SetPathPreviewEnabled(false)
    end)

    return {
        scope:SettingRow({
            Title = "Preview paths",
            Description = "Shows the path of the selected animations in the viewport.",
            Value = IsPreviewingPaths,
        }),
    }
end

function Editing.Create(scope : any, selection : any) : DockWidgetPluginGui
    return (scope:ListWidget({
        WidgetId = "EffectDesignerSuiteEditing",
        Title = "Effect Designer Suite — Editing",
        InitialEnabled = false,
        DefaultWidth = 320,
        DefaultHeight = 480,
        MinimumWidth = 320,
        MinimumHeight = 320,

        [Seam.Children] = {
            scope:Tabs({
                Tabs = {
                    {
                        Title = "Scale",
                        Children = CreateScalePage(scope, selection),
                    },
                    {
                        Title = "Math",
                        Children = CreateMathPage(scope, selection),
                    },
                    {
                        Title = "Paths",
                        Children = CreatePathsPage(scope),
                    },
                },
            }),
        },
    }))
end

return Editing
