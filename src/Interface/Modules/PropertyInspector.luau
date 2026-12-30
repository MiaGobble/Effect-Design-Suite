local PropertyInspector = {}

-- Types
type RowInfo = {
    Scope : any,
    Session : any,
    Instance : any,
    Property : string,
    Title : string,
    LayoutOrder : number,
    SearchText : any,
    HoveredTitle : any,
}

-- Constants
const ROW_HEIGHT = 32
const EDITOR_HEIGHT = 26
const EDITOR_SIZE = UDim2.new(1, 0, 0, EDITOR_HEIGHT)
const TITLE_SCALE = 0.38
const TITLE_GAP = 22 -- Leaves space for the drag handle of a number
const BUTTONS_WIDTH = 50
const BUTTON_SIZE = UDim2.fromOffset(20, 20)
const DRAG_HANDLE_WIDTH = 17
const TEXT_PADDING = 10
const DRAG_HANDLE = "↔"
const ROTATION_TOLERANCE = 1e-4
const COPY_IMAGE = "rbxassetid://103287906385313"
const PASTE_IMAGE = "rbxassetid://89773130507890"

-- Imports
local Interface = script.Parent.Parent
local Bin = Interface.Parent
local States = require(Bin.Objects.States)
local Jian = require(Bin.Packages.Jian)
local Seam = require(Bin.Packages.Seam)
local PropertyMaps = require(script.Parent.PropertyMaps)
local PropertyValues = require(script.Parent.PropertyValues)
local EditorSession = require(script.Parent.EditorSession)
local SelectionQueries = require(script.Parent.SelectionQueries)
local ChangeHistory = require(script.Parent.ChangeHistory)
local EffectLooks = require(script.Parent.EffectLooks)

local function ReadProperty(instance : any, property : string) : any
    local Success, Value = pcall(function()
        return instance[property]
    end)

    return if Success then Value else nil
end

-- getValue gets each target, so an edit can keep the part of the value it doesn't change
local function EditProperty(title : string, property : string, getValue : (target : Instance) -> any)
    ChangeHistory.RecordEdit(`Set {title}`, function()
        for _, target in SelectionQueries.GetPropertyEditTargets() do
            pcall(function()
                target[property] = getValue(target)
            end)
        end
    end)
end

local function GetPosition(cframe : CFrame) : Vector3
    return cframe.Position
end

local function GetRotation(orientation : Vector3) : CFrame
    return PropertyValues.CFrameFromPositionAndOrientation(Vector3.zero, orientation)
end

local function WithPosition(cframe : CFrame, position : Vector3) : CFrame
    return cframe.Rotation + position
end

local function WithOrientation(cframe : CFrame, orientation : Vector3) : CFrame
    return GetRotation(orientation) + cframe.Position
end

-- One rotation has many orientations, so the shown one stays while it still matches
local function GetOrientation(cframe : CFrame, shownOrientation : Vector3?) : Vector3
    if shownOrientation and GetRotation(shownOrientation):FuzzyEq(cframe.Rotation, ROTATION_TOLERANCE) then
        return shownOrientation
    end

    return PropertyValues.GetCFrameOrientationDegrees(cframe)
end

local CFRAME_PARTS = {
    Position = {
        Get = GetPosition,
        With = WithPosition,
    },

    Orientation = {
        Get = GetOrientation,
        With = WithOrientation,
    },
}

-- Keeps a state and a property equal. The property is read back after an edit, because the engine can clamp or refuse a value.
local function BindProperty(row : RowInfo, read : (shownValue : any) -> any, write : (value : any) -> ()) : any
    local State = row.Scope:Value(read(nil))

    row.Scope:AddObject(row.Instance:GetPropertyChangedSignal(row.Property):Connect(function()
        State:Set(read(State:Get()))
    end))

    row.Scope:OnChanged(State, function()
        if State:Get() == read(State:Get()) then
            return
        end

        write(State:Get())
        State:Set(read(State:Get()))
    end)

    return State
end

local function BindValue(row : RowInfo) : any
    return BindProperty(row, function()
        return ReadProperty(row.Instance, row.Property)
    end, function(value)
        EditProperty(row.Title, row.Property, function()
            return value
        end)
    end)
end

local function BindSequence(row : RowInfo, read : () -> any) : any
    local State = row.Scope:Value(read())

    row.Scope:OnChanged(row.Instance, function(property : string)
        if property == row.Property then
            State:Set(read())
        end
    end)

    row.Scope:AddObject(row.Instance.AttributeChanged:Connect(function()
        State:Set(read())
    end))

    return State
end

local function CreateColorSequenceEditor(row : RowInfo) : GuiObject
    return row.Scope:SequencePreview({
        Size = EDITOR_SIZE,

        Value = BindSequence(row, function()
            if SelectionQueries.HasColorSequence(row.Instance) then
                return row.Instance.Color
            end

            return Jian.ColorPoints.ToColorSequence(EditorSession.ReadColorPoints(row.Instance))
        end),

        [Seam.OnEvent "Activated"] = row.Session.OpenColorSequenceEditor,
    })
end

local function CreateCurveEditor(row : RowInfo) : GuiObject
    return row.Scope:SequencePreview({
        Size = EDITOR_SIZE,

        Value = BindSequence(row, function()
            local Value = ReadProperty(row.Instance, row.Property)

            if typeof(Value) == "NumberSequence" then
                return Value
            end

            return Jian.CurvePoints.ToNumberSequence(EditorSession.ReadCurve(row.Instance, row.Property))
        end),

        [Seam.OnEvent "Activated"] = function()
            row.Session.OpenCurveEditor(row.Property)
        end,
    })
end

local function CreateNumberEditor(row : RowInfo) : GuiObject
    return row.Scope:NumberInput({
        -- The handle hangs over the left edge, so the box lines up with the other editors
        Size = EDITOR_SIZE + UDim2.fromOffset(DRAG_HANDLE_WIDTH, 0),
        Title = DRAG_HANDLE,
        Value = BindValue(row),
    })
end

local function CreateVectorEditor(row : RowInfo) : GuiObject
    return row.Scope:VectorInput({
        Size = EDITOR_SIZE,
        Value = BindValue(row),
    })
end

local function CreateBooleanEditor(row : RowInfo) : GuiObject
    return row.Scope:Checkbox({
        Size = UDim2.new(1, 0, 0, 20),
        Value = BindValue(row),
    })
end

local function CreateEnumEditor(row : RowInfo, value : EnumItem) : GuiObject
    return row.Scope:Dropdown({
        Size = EDITOR_SIZE,
        Options = PropertyValues.GetEnumItemNames(value),

        Value = BindProperty(row, function()
            return ReadProperty(row.Instance, row.Property).Name
        end, function(name)
            EditProperty(row.Title, row.Property, function()
                return value.EnumType[name]
            end)
        end),
    })
end

local function CreateInstanceEditor(row : RowInfo) : GuiObject
    local IsPicking = row.Scope:Value(false)

    row.Scope:OnChanged(IsPicking, function()
        States.IsPickingInstance:Set(IsPicking:Get())
    end)

    return row.Scope:InstancePicker({
        Size = EDITOR_SIZE,
        Value = BindValue(row),
        ClassName = PropertyMaps.GetInstancePropertyClass(row.Instance, row.Property),
        IsPicking = IsPicking,
    })
end

local function CreateTextEditor(row : RowInfo) : GuiObject
    local IsFocused = false

    local Text = BindProperty(row, function(shownText)
        -- Text that is still being typed isn't a value yet
        return if IsFocused then shownText else PropertyValues.Format(ReadProperty(row.Instance, row.Property))
    end, function(text)
        local Value = PropertyValues.Parse(ReadProperty(row.Instance, row.Property), text)

        if Value ~= nil then
            EditProperty(row.Title, row.Property, function()
                return Value
            end)
        end
    end)

    return row.Scope:TextBox({
        Size = EDITOR_SIZE,
        Value = Text,
        PlaceholderText = row.Property,
        ClearTextOnFocus = false,
        ClipsDescendants = true,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = Enum.TextXAlignment.Left,

        [Seam.OnEvent "Focused"] = function()
            IsFocused = true
        end,

        [Seam.OnEvent "FocusLost"] = function()
            local TypedText = Text:Get()

            -- The state already holds the typed text, so it goes back to the old text first to count as a change
            IsFocused = false
            Text:Set(PropertyValues.Format(ReadProperty(row.Instance, row.Property)))
            Text:Set(TypedText)
        end,

        [Seam.Children] = {
            row.Scope:New("UIPadding", {
                PaddingLeft = UDim.new(0, TEXT_PADDING),
                PaddingRight = UDim.new(0, TEXT_PADDING),
            }),
        },
    })
end

local VALUE_EDITORS = {
    number = CreateNumberEditor,
    Vector2 = CreateVectorEditor,
    Vector3 = CreateVectorEditor,
    NumberRange = CreateVectorEditor,
    boolean = CreateBooleanEditor,
    EnumItem = CreateEnumEditor,
}

local function GetEditorCreator(instance : Instance, property : string, value : any) : (row : RowInfo, value : any) -> GuiObject
    if typeof(value) == "ColorSequence" or PropertyMaps.IsColorSequenceProperty(instance, property) then
        return CreateColorSequenceEditor
    end

    if typeof(value) == "NumberSequence" or PropertyMaps.IsCurveProperty(instance, property) then
        return CreateCurveEditor
    end

    if PropertyMaps.GetInstancePropertyClass(instance, property) then
        return CreateInstanceEditor
    end

    return VALUE_EDITORS[typeof(value)] or CreateTextEditor
end

local function MatchesSearch(title : string, searchText : string) : boolean
    return title:lower():find(searchText:lower(), 1, true) ~= nil
end

local function CanPasteValue(row : RowInfo, value : any, copiedValue : any) : boolean
    local ClassName = PropertyMaps.GetInstancePropertyClass(row.Instance, row.Property)

    if ClassName then
        return typeof(copiedValue) == "Instance" and copiedValue:IsA(ClassName)
    end

    if typeof(value) == "EnumItem" then
        return typeof(copiedValue) == "EnumItem" and copiedValue.EnumType == value.EnumType
    end

    return copiedValue ~= nil and typeof(copiedValue) == typeof(value)
end

local function CanPasteVector(copiedValue : any) : boolean
    return typeof(copiedValue) == "Vector3" or typeof(copiedValue) == "CFrame"
end

local function CreateClipboardButtons(row : RowInfo, copy : () -> any, canPaste : (value : any) -> boolean, paste : (value : any) -> ()) : Frame
    local Scope = row.Scope

    return Scope:Row({
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, BUTTONS_WIDTH, 1, 0),
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        Padding = UDim.new(0, 4),

        Visible = Scope:Computed(function(use)
            return use(row.HoveredTitle) == row.Title
        end),

        [Seam.Children] = {
            Scope:IconButton({
                LayoutOrder = 1,
                Size = BUTTON_SIZE,
                Image = COPY_IMAGE,
                Tooltip = "Copy",

                [Seam.OnEvent "Activated"] = function()
                    row.Session.Clipboard:Set({Value = copy()})
                end,
            }),

            Scope:IconButton({
                LayoutOrder = 2,
                Size = BUTTON_SIZE,
                Image = PASTE_IMAGE,
                Tooltip = "Paste",

                Active = Scope:Computed(function(use)
                    return canPaste(use(row.Session.Clipboard).Value)
                end),

                [Seam.OnEvent "Activated"] = function()
                    paste(row.Session.Clipboard:Get().Value)
                end,
            }),
        },
    })
end

local function CreateRow(row : RowInfo, editor : GuiObject, clipboardButtons : Frame) : Frame
    local Scope = row.Scope

    editor.AnchorPoint = Vector2.new(1, 0.5)
    editor.Position = UDim2.fromScale(1, 0.5)

    return Scope:New("Frame", {
        LayoutOrder = row.LayoutOrder,
        Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
        BackgroundTransparency = 1,

        Visible = Scope:Computed(function(use)
            return MatchesSearch(row.Title, use(row.SearchText))
        end),

        [Seam.OnEvent "MouseEnter"] = function()
            row.HoveredTitle:Set(row.Title)
        end,

        -- The mouse can enter the next row before it leaves this one
        [Seam.OnEvent "MouseLeave"] = function()
            if row.HoveredTitle:Get() == row.Title then
                row.HoveredTitle:Set("")
            end
        end,

        [Seam.Children] = {
            Scope:Text({
                Size = UDim2.new(TITLE_SCALE, -TITLE_GAP, 1, 0),
                AutomaticSize = Enum.AutomaticSize.None,
                Text = row.Title,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left,

                TextColor3 = Scope:Computed(function(use)
                    return if use(row.HoveredTitle) == row.Title then Jian.Styles.TextColor else Jian.Styles.TextColorMuted
                end),
            }),

            Scope:New("Frame", {
                Position = UDim2.fromScale(TITLE_SCALE, 0),
                Size = UDim2.new(1 - TITLE_SCALE, -BUTTONS_WIDTH, 1, 0),
                BackgroundTransparency = 1,
                [Seam.Children] = editor,
            }),

            clipboardButtons,
        },
    })
end

local function CreateValueRow(row : RowInfo, value : any) : Frame
    local Editor = GetEditorCreator(row.Instance, row.Property, value)(row, value)

    return CreateRow(row, Editor, CreateClipboardButtons(row, function()
        return ReadProperty(row.Instance, row.Property)
    end, function(copiedValue)
        return CanPasteValue(row, value, copiedValue)
    end, function(copiedValue)
        EditProperty(row.Title, row.Property, function()
            return copiedValue
        end)
    end))
end

local function EditCFrame(row : RowInfo, part : {[string] : any}, value : Vector3)
    EditProperty(row.Title, row.Property, function(target)
        return part.With(target[row.Property], value)
    end)
end

local function CreateCFrameRow(row : RowInfo, partName : string) : Frame
    local Part = CFRAME_PARTS[partName]

    local Vector = BindProperty(row, function(shownValue)
        return Part.Get(row.Instance[row.Property], shownValue)
    end, function(value)
        EditCFrame(row, Part, value)
    end)

    local Editor = row.Scope:VectorInput({
        Size = EDITOR_SIZE,
        Value = Vector,
    })

    return CreateRow(row, Editor, CreateClipboardButtons(row, function()
        return Vector:Get()
    end, CanPasteVector, function(copiedValue)
        EditCFrame(row, Part, if typeof(copiedValue) == "CFrame" then Part.Get(copiedValue) else copiedValue)
    end))
end

-- Also returns the titles, which the search uses to know if any row is left
local function CreateRows(scope : any, session : any, instance : any, searchText : any) : ({Frame}, {string})
    local Rows = {}
    local Titles = {}
    local HoveredTitle = scope:Value("")

    for index, property in PropertyMaps.GetInspectorProperties(instance) do
        local Value = ReadProperty(instance, property)

        local Row = {
            Scope = scope,
            Session = session,
            Instance = instance,
            Property = property,
            Title = property,
            LayoutOrder = index * 2,
            SearchText = searchText,
            HoveredTitle = HoveredTitle,
        }

        if typeof(Value) ~= "CFrame" then
            table.insert(Rows, CreateValueRow(Row, Value))
            table.insert(Titles, Row.Title)
            continue
        end

        for order, partName in {"Position", "Orientation"} do
            local PartRow = table.clone(Row)
            PartRow.Title = if property == "CFrame" then partName else `{property} {partName}`
            PartRow.LayoutOrder += order - 1

            table.insert(Rows, CreateCFrameRow(PartRow, partName))
            table.insert(Titles, PartRow.Title)
        end
    end

    return Rows, Titles
end

local function CreateLookButtons(scope : any, clipboard : any) : Frame
    return scope:Row({
        LayoutOrder = 2,

        [Seam.Children] = {
            scope:TextButton({
                LayoutOrder = 1,
                Size = UDim2.new(0.5, -4, 1, 0),
                Text = "Copy All",

                Active = scope:Computed(function(use)
                    return EffectLooks.CanCopy(use(States.RawSelection)[1])
                end),

                [Seam.OnEvent "Activated"] = function()
                    clipboard:Set({Look = EffectLooks.Read(States.RawSelection:Get()[1])})
                end,
            }),

            scope:TextButton({
                LayoutOrder = 2,
                Size = UDim2.new(0.5, -4, 1, 0),
                Text = "Paste All",

                Active = scope:Computed(function(use)
                    local Inspected = use(States.RawSelection)[1]
                    local Look = use(clipboard).Look

                    return Inspected ~= nil and Look ~= nil and Look.ClassName == Inspected.ClassName
                end),

                [Seam.OnEvent "Activated"] = function()
                    EffectLooks.Apply(clipboard:Get().Look, SelectionQueries.GetPropertyEditTargets())
                end,
            }),
        },
    })
end

function PropertyInspector.Create(scope : any, properties : {[any] : any}) : Frame
    local SearchText = scope:Value("")
    local RowTitles = scope:Value({})
    local InspectorScope = nil

    local RowList = scope:New("Frame", {
        LayoutOrder = 3,
        Size = UDim2.fromScale(1, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,

        [Seam.Children] = {
            scope:ListLayout({
                Padding = UDim.new(0, 0),
            }),
        },
    })

    scope:OnChanged(States.RawSelection, function()
        if InspectorScope then
            InspectorScope:Destroy()
        end

        InspectorScope = scope:InnerScope()

        local Inspected = SelectionQueries.GetInspectedInstance()

        if Inspected == nil then
            return
        end

        local Rows, Titles = CreateRows(InspectorScope, properties.Session, Inspected, SearchText)
        RowTitles:Set(Titles)

        for _, row in Rows do
            row.Parent = RowList
        end
    end)

    return scope:ListSection({
        LayoutOrder = properties.LayoutOrder,
        Text = "Properties",
        DefaultOpen = true,
        Visible = properties.Visible,

        [Seam.Children] = {
            scope:SearchBox({
                LayoutOrder = 1,
                Value = SearchText,
                PlaceholderText = "Search properties",
            }),

            CreateLookButtons(scope, properties.Session.Clipboard),
            RowList,

            scope:Text({
                LayoutOrder = 4,
                Text = "No properties match your search",
                Active = false,

                Visible = scope:Computed(function(use)
                    for _, title in use(RowTitles) do
                        if MatchesSearch(title, use(SearchText)) then
                            return false
                        end
                    end

                    return true
                end),
            }),
        },
    })
end

return PropertyInspector
