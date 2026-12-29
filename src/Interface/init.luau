local Interface = {}

-- Imports
local Modules = script.Modules
local Widgets = script.Widgets
local SelectionQueries = require(Modules.SelectionQueries)
local EditorSession = require(Modules.EditorSession)
local Core = require(Widgets.Core)
local Editing = require(Widgets.Editing)
local Advanced = require(Widgets.Advanced)
local Presets = require(Widgets.Presets)
local ColorPicker = require(Widgets.ColorPicker)
local CurveEditor = require(Widgets.CurveEditor)
local ColorSequence = require(Widgets.ColorSequence)

function Interface:Init(scope : any) : {[string] : DockWidgetPluginGui}
    local Selection = SelectionQueries.Create(scope)
    local Session = EditorSession.Create(scope)

    ColorPicker.Create(scope, Session)
    CurveEditor.Create(scope, Session)
    ColorSequence.Create(scope, Session, Selection)

    return {
        Core = Core.Create(scope, Session, Selection),
        Editing = Editing.Create(scope),
        Advanced = Advanced.Create(scope, Selection),
        Presets = Presets.Create(scope, Selection),
    }
end

return Interface
