local LibrarySection = {}

-- Types
export type LibrarySectionProperties = {
    LayoutOrder : number?, -- Only for Create
    Title : string?, -- Only for Create
    Kind : string,
    CanSave : any,
    CanUse : any?,
    GetDefaultName : () -> string,
    Read : () -> (any, string?), -- Returns what to save, or nil and the reason it can't be saved
    Use : (data : any) -> string?, -- Returns a problem to show, if there is one
    CreateButton : (scope : any, data : any, properties : {[any] : any}) -> TextButton,
}

-- Constants
const SAVE_WIDTH = 70
const DELETE_WIDTH = 30
const GAP = 4
const UNREADABLE_TEXT = "This item can't be read anymore."

-- Imports
local Modules = script.Parent
local Bin = Modules.Parent.Parent
local States = require(Bin.Objects.States)
local Seam = require(Bin.Packages.Seam)
local Library = require(Modules.Library)

local function SaveItem(properties : LibrarySectionProperties, nameText : any, message : any)
    local TypedName = nameText:Get():match("^%s*(.-)%s*$")
    local Name = if TypedName == "" then properties.GetDefaultName() else TypedName
    local Data, Problem = properties.Read()

    if Data == nil then
        message:Set(Problem)
    elseif Library.Save(properties.Kind, Name, Data) then
        nameText:Set("")
        message:Set("")
    else
        message:Set("Could not save. It might be too large.")
    end
end

local function CreateItemRow(scope : any, properties : LibrarySectionProperties, layoutOrder : number, entry : any, message : any, onDelete : () -> ()) : Frame
    local Data = Library.Load(entry)

    local ButtonProperties = {
        LayoutOrder = 1,
        Size = UDim2.new(1, -DELETE_WIDTH - GAP, 1, 0),
        Active = if Data == nil then false else properties.CanUse,

        [Seam.OnEvent "Activated"] = function()
            message:Set(properties.Use(Data) or "")
        end,
    }

    if Data == nil then
        ButtonProperties.Text = UNREADABLE_TEXT
    end

    return scope:PropertyRow({
        LayoutOrder = layoutOrder,
        Title = entry.Name,

        [Seam.Children] = {
            if Data == nil then scope:TextButton(ButtonProperties) else properties.CreateButton(scope, Data, ButtonProperties),

            scope:TextButton({
                LayoutOrder = 2,
                Size = UDim2.new(0, DELETE_WIDTH, 1, 0),
                Text = "×",
                [Seam.OnEvent "Activated"] = onDelete,
            }),
        },
    })
end

-- The save row and saved items on their own, for places that don't need a section around them
function LibrarySection.CreateList(scope : any, properties : LibrarySectionProperties) : Frame
    local NameText = scope:Value("")
    local Message = scope:Value("")
    local IsConfirmingDelete = scope:Value(false)
    local DeletedName = scope:Value("")
    local DeletedEntry = nil

    local Entries = scope:Computed(function(use)
        local KindEntries = {}

        for _, entry in use(States.LibraryEntries) do
            if entry.Kind == properties.Kind then
                table.insert(KindEntries, entry)
            end
        end

        return KindEntries
    end)

    scope:OnChanged(States.RawSelection, function()
        Message:Set("")
    end)

    local Dialog = scope:ConfirmDialog({
        IsOpen = IsConfirmingDelete,
        Text = "You can't undo this. Effects that already use it don't change.",
        ConfirmText = "Delete",

        Title = scope:Computed(function(use)
            return `Delete {use(DeletedName)}?`
        end),

        OnConfirm = function()
            Message:Set(if Library.Delete(DeletedEntry) then "" else "Could not delete.")
        end,
    })

    local List = nil

    List = scope:New("Frame", {
        Size = UDim2.fromScale(1, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,

        [Seam.Children] = {
            scope:ListLayout({}),

            scope:Row({
                LayoutOrder = 1,
                Padding = UDim.new(0, GAP),

                [Seam.Children] = {
                    scope:TextBox({
                        LayoutOrder = 1,
                        Size = UDim2.new(1, -SAVE_WIDTH - GAP, 1, 0),
                        Value = NameText,
                        PlaceholderText = "Name",
                        ClearTextOnFocus = false,
                        ClipsDescendants = true,
                        Active = properties.CanSave,
                    }),

                    scope:TextButton({
                        LayoutOrder = 2,
                        Size = UDim2.new(0, SAVE_WIDTH, 1, 0),
                        Text = "Save",
                        Active = properties.CanSave,

                        [Seam.OnEvent "Activated"] = function()
                            SaveItem(properties, NameText, Message)
                        end,
                    }),
                },
            }),

            scope:Text({
                LayoutOrder = 2,
                TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left,
                Active = false,

                Text = scope:Computed(function(use)
                    return if use(Message) ~= "" then use(Message) else "Nothing saved yet"
                end),

                Visible = scope:Computed(function(use)
                    return use(Message) ~= "" or #use(Entries) == 0
                end),
            }),

            scope:ForPairs(Entries, function(_, index : number, entry : any, entryScope : any)
                return CreateItemRow(entryScope, properties, index + 2, entry, Message, function()
                    DeletedEntry = entry
                    DeletedName:Set(entry.Name)
                    Dialog.Parent = List:FindFirstAncestorWhichIsA("LayerCollector")
                    IsConfirmingDelete:Set(true)
                end)
            end, Library.AreEntriesEqual),
        },
    })

    return List
end

function LibrarySection.Create(scope : any, properties : LibrarySectionProperties) : Frame
    return scope:ListSection({
        LayoutOrder = properties.LayoutOrder,
        Text = properties.Title,

        [Seam.OnEvent "MouseEnter"] = Library.Refresh,
        [Seam.Children] = LibrarySection.CreateList(scope, properties),
    })
end

return LibrarySection
