local Presets = {}

-- Types
type Asset = {
    Type : string,
    FlipbookType : number?,
    TextureId : number | string,
    CategoryIndex : number,
}

-- Constants
const GAP = 12
const NAVIGATION_WIDTH = 148
const PREVIEW_WIDTH = 240
const HINT_HEIGHT = 30
const PRESETS_HINT = "Insert creates a ParticleEmitter. Replace applies to selected ParticleEmitters, Beams, and Trails."
const SAVED_EFFECTS_HINT = "Save keeps a copy of the selected effect. Insert adds it to any place you open on this computer."
const CARD_HEIGHT = 76
const MINIMUM_CARD_WIDTH = 180
const CARD_GAP = 10
const SCROLL_BAR_SPACE = 13 -- Keeps content clear of the scroll bar
const CARDS_PER_FRAME = 60
const LOAD_DELAY = 0.1 -- Lets the loading overlay show before the catalog blocks the thread

const FLIPBOOK_LAYOUTS = {
    [8] = Enum.ParticleFlipbookLayout.Grid8x8,
    [4] = Enum.ParticleFlipbookLayout.Grid4x4,
    [2] = Enum.ParticleFlipbookLayout.Grid2x2,
}

const REPLACE_CLASSES = {
    ParticleEmitter = true,
    Beam = true,
    Trail = true,
}

-- Services
const SelectionService = game:GetService("Selection")
const ContentProvider = game:GetService("ContentProvider")

-- Imports
local Interface = script.Parent.Parent
local Bin = Interface.Parent
local Modules = Interface.Modules
local States = require(Bin.Objects.States)
local Jian = require(Bin.Packages.Jian)
local Seam = require(Bin.Packages.Seam)
local AssetUtils = require(Interface.AssetUtils)
local ChangeHistory = require(Modules.ChangeHistory)
local Library = require(Modules.Library)
local LibrarySection = require(Modules.LibrarySection)
local SavedEffects = require(Modules.SavedEffects)

local function GetTexture(asset : Asset) : string
    return `rbxassetid://{asset.TextureId}`
end

local function GetGridSize(asset : Asset) : number
    return if FLIPBOOK_LAYOUTS[asset.FlipbookType] then asset.FlipbookType :: number else 1
end

local function GetTitle(asset : Asset) : string
    return string.format("%s %03d", asset.Type, asset.CategoryIndex)
end

local function GetTypeLabel(asset : Asset) : string
    local GridSize = GetGridSize(asset)

    return if GridSize > 1 then `{GridSize}x{GridSize} flipbook` else "Static"
end

local function ApplyAsset(asset : Asset, object : any)
    object.Texture = GetTexture(asset)

    if object:IsA("ParticleEmitter") then
        object.FlipbookLayout = FLIPBOOK_LAYOUTS[asset.FlipbookType] or Enum.ParticleFlipbookLayout.None
        object.FlipbookMode = Enum.ParticleFlipbookMode.Loop
        object.FlipbookFramerate = NumberRange.new(if GetGridSize(asset) > 1 then 24 else 1)
    end
end

local function InsertAsset(asset : Asset)
    ChangeHistory.Record("Insert Asset Preset", function()
        local Selected = States.RawSelection:Get()[1]
        local Target = if REPLACE_CLASSES[Selected.ClassName] then Selected.Parent else Selected

        local NewEmitter = Instance.new("ParticleEmitter")
        NewEmitter.Name = `{asset.Type}Preset`
        NewEmitter.Size = NumberSequence.new(1)
        NewEmitter.Rate = 1
        NewEmitter.Lifetime = NumberRange.new(2)
        ApplyAsset(asset, NewEmitter)
        NewEmitter.Parent = Target

        SelectionService:Set({NewEmitter})
    end)
end

local function ReplaceAssets(asset : Asset)
    ChangeHistory.Record("Replace Asset Preset", function()
        for _, selection in {States.CurrentlySelected:Get(), States.RawSelection:Get()} do
            for _, instance in selection do
                if REPLACE_CLASSES[instance.ClassName] then
                    ApplyAsset(asset, instance)
                end
            end
        end
    end)
end

-- Shows the first frame of a flipbook, or all of them one after another when isAnimated is true
local function CreatePreview(scope : any, asset : Asset, isLoaded : any, isAnimated : boolean, properties : {[any] : any}) : Frame
    local GridSize = GetGridSize(asset)
    local StartTime = os.clock()

    local Frame = scope:New("Frame", {
        BackgroundColor3 = Jian.Styles.TrackColor,
        BorderSizePixel = 0,
        ClipsDescendants = true,

        [Seam.Children] = {
            scope:Text({
                Size = UDim2.fromScale(1, 1),
                AutomaticSize = Enum.AutomaticSize.None,
                Text = "Loading",
                TextSize = 12,
                Active = false,
                Visible = scope:Not(isLoaded),
            }),

            scope:New("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromScale(1, 1),
                BackgroundTransparency = 1,
                ClipsDescendants = true,
                Visible = isLoaded,

                [Seam.Children] = {
                    scope:New("UIAspectRatioConstraint", {}),

                    scope:New("ImageLabel", {
                        Size = UDim2.fromScale(GridSize, GridSize),
                        BackgroundTransparency = 1,
                        Image = GetTexture(asset),
                        ScaleType = if GridSize > 1 then Enum.ScaleType.Stretch else Enum.ScaleType.Fit,

                        Position = if isAnimated and GridSize > 1 then scope:Rendered(function()
                            local FrameIndex = math.floor((os.clock() - StartTime) * if GridSize == 8 then 20 else 12) % GridSize ^ 2

                            return UDim2.fromScale(-(FrameIndex % GridSize), -(FrameIndex // GridSize))
                        end) else nil,
                    }),
                },
            }),
        },
    })

    return Seam.New(Frame, properties)
end

local function CreateSelectionBar(scope : any, isSelected : any, properties : {[string] : any}) : Frame
    local Bar = scope:New("Frame", {
        BackgroundColor3 = Jian.Styles.AccentColor,
        BorderSizePixel = 0,
        Visible = isSelected,
    })

    return Seam.New(Bar, properties)
end

-- Cards stretch to fill the row, so there is no empty strip next to the scroll bar
local function GetCardSize(gridWidth : number) : UDim2
    local RowWidth = gridWidth - SCROLL_BAR_SPACE
    local ColumnCount = math.max((RowWidth + CARD_GAP) // (MINIMUM_CARD_WIDTH + CARD_GAP), 1)
    local Width = (RowWidth - CARD_GAP * (ColumnCount - 1)) // ColumnCount

    return UDim2.fromOffset(math.max(Width, 0), CARD_HEIGHT)
end

local function CreateScrollPadding(scope : any) : UIPadding
    return scope:New("UIPadding", {
        PaddingRight = UDim.new(0, SCROLL_BAR_SPACE),
    })
end

local function MatchesSearch(asset : Asset, searchText : string) : boolean
    return (`{GetTitle(asset)} {asset.TextureId} {GetTypeLabel(asset)}`):lower():find(searchText:lower(), 1, true) ~= nil
end

local function CreateAssetCard(scope : any, browser : any, asset : Asset, layoutOrder : number) : TextButton
    return scope:TextButton({
        LayoutOrder = layoutOrder,
        Text = "",

        Visible = scope:Computed(function(use)
            return MatchesSearch(asset, use(browser.SearchText))
        end),

        [Seam.OnEvent "Activated"] = function()
            browser.SelectedAsset:Set(asset)
        end,

        [Seam.Children] = {
            CreatePreview(scope, asset, browser.LoadedTextures[GetTexture(asset)], false, {
                Position = UDim2.fromOffset(10, 10),
                Size = UDim2.fromOffset(56, 56),
            }),

            scope:Text({
                Position = UDim2.fromOffset(76, 18),
                Size = UDim2.new(1, -84, 0, 18),
                AutomaticSize = Enum.AutomaticSize.None,
                Text = GetTitle(asset),
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left,
            }),

            scope:Text({
                Position = UDim2.fromOffset(76, 40),
                Size = UDim2.new(1, -84, 0, 16),
                AutomaticSize = Enum.AutomaticSize.None,
                Text = GetTypeLabel(asset),
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                Active = false,
            }),

            CreateSelectionBar(scope, scope:Computed(function(use)
                return use(browser.SelectedAsset) == asset
            end), {
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.fromScale(0, 1),
                Size = UDim2.new(1, 0, 0, 2),
            }),
        },
    })
end

-- Large categories have over a thousand cards, which would freeze Studio if they were made at once
local function CreateAssetCards(scope : any, browser : any, assets : {Asset})
    scope:AddObject(task.spawn(function()
        for index, asset in assets do
            CreateAssetCard(scope, browser, asset, index).Parent = browser.Grid

            if index % CARDS_PER_FRAME == 0 then
                task.wait()
            end
        end
    end))
end

local function LoadTextures(scope : any, browser : any)
    local LoadedTextures = browser.LoadedTextures
    local Textures = {}
    local LoadedCount = 0

    for texture in LoadedTextures do
        table.insert(Textures, texture)
    end

    browser.LoadProgress:Set(0)

    scope:AddObject(task.spawn(function()
        ContentProvider:PreloadAsync(Textures, function(texture)
            -- Another category can be open by the time this one loads
            if browser.LoadedTextures ~= LoadedTextures then
                return
            end

            LoadedCount += 1
            LoadedTextures[texture]:Set(true)
            browser.LoadProgress:Set(LoadedCount / #Textures)
        end)
    end))
end

local function ShowCategory(scope : any, browser : any, category : string)
    local Assets = browser.Catalog.AssetsByCategory[category]
    local LoadedTextures = {}

    if browser.CategoryScope then
        browser.CategoryScope:Destroy()
    end

    local CategoryScope = scope:InnerScope()

    for _, asset in Assets do
        local Texture = GetTexture(asset)
        LoadedTextures[Texture] = LoadedTextures[Texture] or CategoryScope:Value(false)
    end

    browser.CategoryScope = CategoryScope
    browser.LoadedTextures = LoadedTextures
    browser.PreviewScope = nil
    browser.Category:Set(category)
    browser.SelectedAsset:Set(Assets[1])
    browser.Grid.CanvasPosition = Vector2.zero

    CreateAssetCards(CategoryScope, browser, Assets)
    LoadTextures(CategoryScope, browser)
end

local function ShowPreview(browser : any, host : Frame)
    local Asset = browser.SelectedAsset:Get()

    if browser.PreviewScope then
        browser.PreviewScope:Destroy()
    end

    browser.PreviewScope = browser.CategoryScope:InnerScope()

    CreatePreview(browser.PreviewScope, Asset, browser.LoadedTextures[GetTexture(Asset)], true, {
        Parent = host,
        Size = UDim2.fromScale(1, 1),
    })
end

local function HasSearchResults(browser : any, category : string?, searchText : string) : boolean
    if category == nil then
        return true
    end

    for _, asset in browser.Catalog.AssetsByCategory[category] do
        if MatchesSearch(asset, searchText) then
            return true
        end
    end

    return false
end

local function CreateNavigationButton(scope : any, layoutOrder : number, text : any, isSelected : any, onActivated : () -> ()) : TextButton
    return scope:TextButton({
        LayoutOrder = layoutOrder,
        Size = UDim2.new(1, 0, 0, 30),
        Text = text,

        [Seam.OnEvent "Activated"] = onActivated,

        [Seam.Children] = {
            CreateSelectionBar(scope, isSelected, {
                Size = UDim2.new(0, 3, 1, 0),
            }),
        },
    })
end

local function LoadCatalog(scope : any, browser : any)
    browser.Catalog = AssetUtils:GetAssetCatalog()

    for index, category in browser.Catalog.Categories do
        local Text = `{category} ({#browser.Catalog.AssetsByCategory[category]})`

        local IsSelected = scope:Computed(function(use)
            return use(browser.Category) == category and not use(browser.IsShowingSaved)
        end)

        CreateNavigationButton(scope, index, Text, IsSelected, function()
            browser.IsShowingSaved:Set(false)

            if browser.Category:Get() ~= category then
                ShowCategory(scope, browser, category)
            end
        end).Parent = browser.Navigation
    end

    ShowCategory(scope, browser, browser.Catalog.Categories[1])
    browser.IsLoading:Set(false)
end

local function LoadWhenOpened(scope : any, browser : any, widget : DockWidgetPluginGui)
    if widget.Enabled and not browser.HasStartedLoading then
        browser.HasStartedLoading = true
        scope:AddObject(task.delay(LOAD_DELAY, LoadCatalog, scope, browser))
    end
end

local function CreateActionButton(scope : any, browser : any, layoutOrder : number, text : string, canRun : any, callback : (asset : Asset) -> ()) : TextButton
    return scope:TextButton({
        LayoutOrder = layoutOrder,
        Size = UDim2.new(1, 0, 0, 32),
        Text = text,

        Active = scope:Computed(function(use)
            return use(browser.SelectedAsset) ~= nil and use(canRun)
        end),

        [Seam.OnEvent "Activated"] = function()
            callback(browser.SelectedAsset:Get())
        end,
    })
end

local function CreatePreviewCard(scope : any, browser : any, selection : any) : Frame
    local PreviewHost = scope:New("Frame", {
        LayoutOrder = 2,
        Size = UDim2.new(1, 0, 0, 184),
        BackgroundTransparency = 1,
    })

    scope:OnChanged(browser.SelectedAsset, function()
        ShowPreview(browser, PreviewHost)
    end)

    return scope:Card({
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 0, 0, HINT_HEIGHT),
        Size = UDim2.fromOffset(PREVIEW_WIDTH, 0),
        Visible = scope:Not(browser.IsShowingSaved),

        [Seam.Children] = {
            scope:Text({
                LayoutOrder = 1,
                TextSize = 16,
                TextXAlignment = Enum.TextXAlignment.Left,

                Text = scope:Computed(function(use)
                    local Asset = use(browser.SelectedAsset)

                    return if Asset then GetTitle(Asset) else "Select an asset preset"
                end),
            }),

            PreviewHost,

            scope:Text({
                LayoutOrder = 3,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                Active = false,

                Text = scope:Computed(function(use)
                    local Asset = use(browser.SelectedAsset)

                    return if Asset then `Texture: {Asset.TextureId}\nType: {GetTypeLabel(Asset)}` else "Texture: -\nType: -"
                end),
            }),

            CreateActionButton(scope, browser, 4, "Insert", selection.HasRawSelection, InsertAsset),
            CreateActionButton(scope, browser, 5, "Replace", selection.HasTexturedSelection, ReplaceAssets),
        },
    })
end

local function CreateSavedEffectsPage(scope : any, browser : any, selection : any) : ScrollingFrame
    return scope:ScrollingList({
        Position = UDim2.fromOffset(NAVIGATION_WIDTH + GAP, HINT_HEIGHT),
        Size = UDim2.new(1, -NAVIGATION_WIDTH - GAP, 1, -HINT_HEIGHT),
        Visible = browser.IsShowingSaved,

        [Seam.OnEvent "MouseEnter"] = Library.Refresh,

        [Seam.Children] = {
            CreateScrollPadding(scope),

            LibrarySection.CreateList(scope, {
                Kind = "Effect",
                CanSave = selection.HasEditableSelection,
                Read = SavedEffects.Read,
                Use = SavedEffects.Insert,

                GetDefaultName = function()
                    return States.RawSelection:Get()[1].Name
                end,

                CreateButton = function(buttonScope, _, properties)
                    properties.Text = "Insert"

                    return buttonScope:TextButton(properties)
                end,
            }),
        },
    })
end

function Presets.Create(scope : any, selection : any) : DockWidgetPluginGui
    local GridSize = scope:Value(Vector2.zero)

    local Browser = {
        Catalog = nil,
        HasStartedLoading = false,
        Category = scope:Value(nil),
        CategoryScope = nil,
        PreviewScope = nil,
        SelectedAsset = scope:Value(nil),
        SearchText = scope:Value(""),
        LoadedTextures = {},
        LoadProgress = scope:Value(0),
        IsLoading = scope:Value(true),
        IsShowingSaved = scope:Value(false),

        Navigation = scope:ScrollingList({
            Position = UDim2.fromOffset(0, HINT_HEIGHT),
            Size = UDim2.new(0, NAVIGATION_WIDTH, 1, -HINT_HEIGHT),
            [Seam.Children] = CreateScrollPadding(scope),
        }),

        Grid = scope:New("ScrollingFrame", {
            Position = UDim2.fromOffset(0, 48),
            Size = UDim2.new(1, 0, 1, -48),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            CanvasSize = UDim2.fromScale(0, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 5,
            ScrollBarImageColor3 = Jian.Styles.ScrollBarColor,

            [Seam.FollowProperty "AbsoluteSize"] = GridSize,

            [Seam.Children] = {
                scope:New("UIGridLayout", {
                    CellPadding = UDim2.fromOffset(CARD_GAP, CARD_GAP),
                    SortOrder = Enum.SortOrder.LayoutOrder,

                    CellSize = scope:Computed(function(use)
                        return GetCardSize(use(GridSize).X)
                    end),
                }),

                CreateScrollPadding(scope),
            },
        }),
    }

    CreateNavigationButton(scope, 0, "Saved Effects", Browser.IsShowingSaved, function()
        Browser.IsShowingSaved:Set(true)
    end).Parent = Browser.Navigation

    local Widget = scope:Widget({
        WidgetId = "EffectDesignerSuiteAssets",
        Title = "Effect Designer Suite — Presets",
        InitialEnabled = false,
        DefaultWidth = 860,
        DefaultHeight = 560,
        MinimumWidth = 650,
        MinimumHeight = 400,
    })

    scope:Background({
        Parent = Widget,
    })

    scope:New("Frame", {
        Parent = Widget,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,

        [Seam.Children] = {
            scope:Padding({}),

            scope:Text({
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left,
                Active = false,

                Text = scope:Computed(function(use)
                    return if use(Browser.IsShowingSaved) then SAVED_EFFECTS_HINT else PRESETS_HINT
                end),
            }),

            Browser.Navigation,

            scope:New("Frame", {
                Position = UDim2.fromOffset(NAVIGATION_WIDTH + GAP, HINT_HEIGHT),
                Size = UDim2.new(1, -NAVIGATION_WIDTH - PREVIEW_WIDTH - GAP * 2, 1, -HINT_HEIGHT),
                BackgroundTransparency = 1,
                Visible = scope:Not(Browser.IsShowingSaved),

                [Seam.Children] = {
                    scope:SearchBox({
                        Value = Browser.SearchText,
                        PlaceholderText = "Search this category",
                    }),

                    scope:ProgressBar({
                        Position = UDim2.fromOffset(0, 36),
                        Size = UDim2.new(1, 0, 0, 4),
                        Value = Browser.LoadProgress,

                        Visible = scope:Computed(function(use)
                            return use(Browser.LoadProgress) < 1
                        end),
                    }),

                    Browser.Grid,

                    scope:Text({
                        Position = UDim2.fromOffset(0, 60),
                        Text = "No presets match your search",
                        Active = false,

                        Visible = scope:Computed(function(use)
                            return not HasSearchResults(Browser, use(Browser.Category), use(Browser.SearchText))
                        end),
                    }),
                },
            }),

            CreatePreviewCard(scope, Browser, selection),
            CreateSavedEffectsPage(scope, Browser, selection),
        },
    })

    scope:LoadingOverlay({
        Parent = Widget,
        Text = "Loading presets...",
        Visible = Browser.IsLoading,
    })

    scope:OnChanged(Widget, function(property : string)
        if property == "Enabled" then
            LoadWhenOpened(scope, Browser, Widget)
        end
    end)

    LoadWhenOpened(scope, Browser, Widget)

    return Widget
end

return Presets
