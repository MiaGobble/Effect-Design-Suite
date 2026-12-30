local Interface = {}

-- Imports
local Modules = script.Modules
local Widgets = script.Widgets
local SelectionQueries = require(Modules.SelectionQueries)
local EditorSession = require(Modules.EditorSession)
local Library = require(Modules.Library)
local Core = require(Widgets.Core)
local Editing = require(Widgets.Editing)
local Advanced = require(Widgets.Advanced)
local Presets = require(Widgets.Presets)
local Timeline = require(Widgets.Timeline)
local ViewportBar = require(Widgets.ViewportBar)
local ColorPicker = require(Widgets.ColorPicker)
local CurveEditor = require(Widgets.CurveEditor)
local ColorSequence = require(Widgets.ColorSequence)

function Interface:Init(scope : any) : {[string] : DockWidgetPluginGui}
    local Selection = SelectionQueries.Create(scope)
    local Session = EditorSession.Create(scope)

    Library.Refresh()
    ColorPicker.Create(scope, Session)
    CurveEditor.Create(scope, Session)
    ColorSequence.Create(scope, Session, Selection)

    local Tools = {
        Editing = Editing.Create(scope, Selection),
        Advanced = Advanced.Create(scope, Selection),
        Presets = Presets.Create(scope, Selection),
        Timeline = Timeline.Create(scope),
    }

    local CoreWidget = Core.Create(scope, Session, Selection, Tools)
    ViewportBar.Create(scope, Selection, CoreWidget)

    return {
        Core = CoreWidget,
        Editing = Tools.Editing,
        Advanced = Tools.Advanced,
        Presets = Tools.Presets,
    }
end

return Interface
