local ColorPickerWidget = {}

-- Imports
local Interface = script.Parent.Parent
local Packages = Interface.Parent.Packages
local Jian = require(Packages.Jian)
local Seam = require(Packages.Seam)

function ColorPickerWidget.Create(scope : any, session : any)
    session.ColorPickerWidget = scope:ListWidget({
        WidgetId = "EffectDesignerSuiteColorPicker",
        Title = "Color Picker",
        InitialEnabled = false,
        OverridePreviousState = false,
        DefaultWidth = 260,
        DefaultHeight = 270,
        MinimumWidth = 220,
        MinimumHeight = 265,

        [Seam.Children] = {
            scope:Text({
                LayoutOrder = 1,
                TextXAlignment = Enum.TextXAlignment.Left,
                Active = false,

                Text = scope:Computed(function(use)
                    local Index = use(session.ActiveColorPointIndex)
                    local Point = if Index then use(session.ColorSequencePoints)[Index] else nil

                    return if Point then string.format("Point at %.3f", Point.Time) else "Select a color point"
                end),
            }),

            scope:ColorPicker({
                LayoutOrder = 2,
                Value = session.ColorPickerValue,

                Active = scope:Computed(function(use)
                    return use(session.ActiveColorPointIndex) ~= nil
                end),
            }),
        },
    })

    scope:OnChanged(session.ColorPickerValue, function()
        local Color = session.ColorPickerValue:Get()
        local Index = session.ActiveColorPointIndex:Get()
        local Point = if Index then session.ColorSequencePoints:Get()[Index] else nil

        -- Opening the picker also sets its color, which isn't an edit
        if Point == nil or Jian.ColorPoints.ToColor3(Point) == Color then
            return
        end

        local Points = table.clone(session.ColorSequencePoints:Get())
        Points[Index] = Jian.ColorPoints.FromColor3(Color, Point.Time)
        session.ColorSequencePoints:Set(Points)
    end)
end

return ColorPickerWidget
