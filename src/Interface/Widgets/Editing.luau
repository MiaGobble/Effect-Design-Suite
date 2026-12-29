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

local function CreateResizePage(scope : any) : {any}
    local Multiplier = scope:Value(1)

    return {
        scope:Slider({
            LayoutOrder = 1,
            Title = "Multiplier",
            Min = 0.5,
            Max = 2,
            Step = 0.1,
            Value = Multiplier,
            AllowOutOfRangeText = true,
            Active = States.IsEmittable,
        }),

        scope:TextButton({
            LayoutOrder = 2,
            Size = UDim2.new(1, 0, 0, 35),
            Text = "Apply Resize",
            Active = States.IsEmittable,

            [Seam.OnEvent "Activated"] = function()
                EffectOps.ApplyResizeMultiplier(Multiplier:Get(), States.CurrentlySelected:Get())
            end,
        }),
    }
end

local function CreateMathPage(scope : any) : {any}
    local Property = scope:Value("Size")
    local Amount = scope:Value(3)
    local Buttons = {}

    for index, operation in MATH_OPERATIONS do
        table.insert(Buttons, scope:TextButton({
            LayoutOrder = index,
            Size = UDim2.new(0.25, -6, 1, 0),
            Text = operation,
            Active = States.IsEmittable,

            [Seam.OnEvent "Activated"] = function()
                EffectOps.ApplyMathOperation(Amount:Get(), Property:Get(), operation:lower(), States.CurrentlySelected:Get())
            end,
        }))
    end

    return {
        scope:PropertyRow({
            LayoutOrder = 1,
            Title = "Property",
            Active = States.IsEmittable,

            [Seam.Children] = {
                scope:Dropdown({
                    Size = UDim2.fromScale(1, 1),
                    Options = MATH_PROPERTIES,
                    Value = Property,
                    Active = States.IsEmittable,
                }),
            },
        }),

        scope:Slider({
            LayoutOrder = 2,
            Title = "Amount",
            Min = -10,
            Max = 10,
            Step = 0.1,
            Value = Amount,
            AllowOutOfRangeText = true,
            Active = States.IsEmittable,
        }),

        scope:Row({
            LayoutOrder = 3,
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

function Editing.Create(scope : any) : DockWidgetPluginGui
    return (scope:ListWidget({
        WidgetId = "EffectDesignerSuiteEditing",
        Title = "Effect Designer Suite — Editing",
        InitialEnabled = false,
        OverridePreviousState = false,
        DefaultWidth = 320,
        DefaultHeight = 480,
        MinimumWidth = 320,
        MinimumHeight = 320,

        [Seam.Children] = {
            scope:Tabs({
                Tabs = {
                    {
                        Title = "Resize",
                        Children = CreateResizePage(scope),
                    },
                    {
                        Title = "Math",
                        Children = CreateMathPage(scope),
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
