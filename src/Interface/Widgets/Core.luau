local Core = {}

-- Constants
const WARNING_COLOR = Color3.fromRGB(255, 196, 72)
const TOOL_NAMES = {"Timeline", "Editing", "Advanced", "Presets"}

-- Imports
local Interface = script.Parent.Parent
local Bin = Interface.Parent
local Modules = Interface.Modules
local Seam = require(Bin.Packages.Seam)
local EmitUtils = require(Interface.EmitUtils)
local AnimationPanel = require(Modules.AnimationPanel)
local VersionCheck = require(Modules.VersionCheck)
local PropertyInspector = require(Modules.PropertyInspector)

local function CreateToolButtons(scope : any, tools : {[string] : DockWidgetPluginGui}) : Frame
    local Buttons = {}

    for index, name in TOOL_NAMES do
        table.insert(Buttons, scope:TextButton({
            LayoutOrder = index,
            Size = UDim2.new(1 / #TOOL_NAMES, -6, 1, 0),
            Text = name,

            [Seam.OnEvent "Activated"] = function()
                tools[name].Enabled = not tools[name].Enabled
            end,
        }))
    end

    return scope:Row({
        LayoutOrder = 3,
        Size = UDim2.new(1, 0, 0, 28),
        [Seam.Children] = Buttons,
    })
end

function Core.Create(scope : any, session : any, selection : any, tools : {[string] : DockWidgetPluginGui}) : DockWidgetPluginGui
    local UpdateWarning = scope:Value("")

    local Widget = scope:ListWidget({
        WidgetId = "EffectDesignerSuite",
        Title = "Effect Designer Suite — Core",
        InitialDockState = Enum.InitialDockState.Left,
        InitialEnabled = true,
        DefaultWidth = 380,
        DefaultHeight = 480,
        MinimumWidth = 360,
        MinimumHeight = 320,

        [Seam.Children] = {
            scope:Card({
                LayoutOrder = 1,

                Visible = scope:Computed(function(use)
                    return use(UpdateWarning) ~= ""
                end),

                [Seam.Children] = {
                    scope:Text({
                        Text = UpdateWarning,
                        TextColor3 = WARNING_COLOR,
                        TextWrapped = true,
                        TextXAlignment = Enum.TextXAlignment.Left,
                    }),
                },
            }),

            scope:Text({
                LayoutOrder = 2,
                Text = selection.SelectionSummary,
                TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left,
            }),

            CreateToolButtons(scope, tools),
            AnimationPanel.Create(scope, 4),

            PropertyInspector.Create(scope, {
                LayoutOrder = 5,
                Session = session,
                Visible = selection.HasConfigurableSelection,
            }),
        },
    })

    EmitUtils:SetWidget(Widget)
    VersionCheck.Start(UpdateWarning)

    return Widget
end

return Core
