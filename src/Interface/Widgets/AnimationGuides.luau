local AnimationGuides = {}

-- Constants
const CURVE_STEPS = 40
const PATH_COLOR = Color3.fromRGB(70, 180, 255)
const PATH_THICKNESS = 5
const CONTROL_COLOR = Color3.fromRGB(255, 190, 75)
const CONTROL_THICKNESS = 2 -- Studio does not draw a thickness of 1
const LABEL_HEIGHT = 20
const LABEL_GAP = 10
const DOT_SIZE = 8
const PLAY_END_MARGIN = 0.1

-- Services
const CoreGui = game:GetService("CoreGui")
const RunService = game:GetService("RunService")
const SelectionService = game:GetService("Selection")

-- Imports
local Interface = script.Parent.Parent
local Bin = Interface.Parent
local States = require(Bin.Objects.States)
local Jian = require(Bin.Packages.Jian)
local Seam = require(Bin.Packages.Seam)
local Bezier = require(Bin.PlaybackModules.PlayEffect.Bezier)
local AnimationIndicators = require(Interface.Modules.AnimationIndicators)

local function GetCurve(positions : {Vector3}) : {Vector3}
    local Curve = Bezier.new(unpack(positions))
    local CurvePositions = {}

    for step = 0, CURVE_STEPS do
        table.insert(CurvePositions, Curve:CalculatePositionAt(step / CURVE_STEPS))
    end

    return CurvePositions
end

local function DrawPath(wireframe : WireframeHandleAdornment, positions : {Vector3})
    wireframe:Clear()

    if #positions > 2 then
        wireframe.Color3 = CONTROL_COLOR
        wireframe.Thickness = CONTROL_THICKNESS
        wireframe:AddPath(positions, false)
    end

    wireframe.Color3 = PATH_COLOR
    wireframe.Thickness = PATH_THICKNESS
    wireframe:AddPath(if #positions > 2 then GetCurve(positions) else positions, false)
end

local function HaveMoved(positions : {Vector3}, lastPositions : {Vector3}) : boolean
    for index, position in positions do
        if position ~= lastPositions[index] then
            return true
        end
    end

    return false
end

-- The points are inside an animated part, so they move along with it while it plays
local function IsHostPlaying(indicator : StringValue) : boolean
    return indicator.Parent ~= nil and indicator.Parent:IsA("BasePart") and os.clock() < States.EmitEndTime:Get() + PLAY_END_MARGIN
end

local function CreateLabel(scope : any, point : AnimationIndicators.Point, isHostPlaying : any) : BillboardGui
    local IsSelected = scope:Computed(function(use)
        return table.find(use(States.RawSelection), point.Object) ~= nil
    end)

    local Color = scope:Computed(function(use)
        return if use(IsSelected) then Jian.Styles.AccentColor else Jian.Styles.CardColor
    end)

    return scope:New("BillboardGui", {
        Name = point.Title,
        Adornee = point.Object,
        Size = UDim2.fromOffset(100, (LABEL_HEIGHT + LABEL_GAP) * 2),
        AlwaysOnTop = true,
        Active = true,

        Enabled = scope:Computed(function(use)
            return not use(isHostPlaying)
        end),

        [Seam.Children] = {
            scope:New("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(DOT_SIZE, DOT_SIZE),
                BackgroundColor3 = if point.IsMidpoint then CONTROL_COLOR else PATH_COLOR,

                [Seam.Children] = {
                    scope:New("UICorner", {
                        CornerRadius = UDim.new(1, 0),
                    }),
                },
            }),

            scope:TextButton({
                AnchorPoint = Vector2.new(0.5, 0),
                Position = UDim2.fromScale(0.5, 0),
                Size = UDim2.fromOffset(0, LABEL_HEIGHT),
                AutomaticSize = Enum.AutomaticSize.X,
                BackgroundColor3 = Color,
                Text = point.Title,

                [Seam.OnEvent "Activated"] = function()
                    SelectionService:Set({point.Object})
                end,

                [Seam.Children] = {
                    scope:New("UIPadding", {
                        PaddingLeft = UDim.new(0, 8),
                        PaddingRight = UDim.new(0, 8),
                    }),
                },
            }),
        },
    })
end

local function CreateGuide(scope : any, path : any) : Folder
    local IsPlaying = scope:Value(false)
    local Labels = {}
    local LastPositions = {}

    local Wireframe = scope:New("WireframeHandleAdornment", {
        Adornee = workspace.Terrain,
        AlwaysOnTop = true,
    })

    if path.IsEditable then
        for _, point in path.Points do
            table.insert(Labels, CreateLabel(scope, point, IsPlaying))
        end
    end

    scope:AddObject(RunService.Heartbeat:Connect(function()
        IsPlaying:Set(IsHostPlaying(path.Indicator))

        if IsPlaying:Get() and #LastPositions > 0 then
            return
        end

        local Positions = AnimationIndicators.GetPositions(path.Points)

        if HaveMoved(Positions, LastPositions) then
            LastPositions = Positions
            DrawPath(Wireframe, Positions)
        end
    end))

    return scope:New("Folder", {
        Name = "AnimationGuide",

        [Seam.Children] = {
            Wireframe,
            Labels,
        },
    })
end

function AnimationGuides.Create(scope : any, animations : any) : Folder
    local VisiblePaths = scope:Computed(function(use)
        return if use(States.IsCoreOpen) and use(States.IsShowingAnimationPath) then use(animations.Paths) else {}
    end)

    return scope:New("Folder", {
        Name = "EffectDesignerSuiteAnimationGuides",
        Archivable = false,
        Parent = CoreGui,

        [Seam.Children] = {
            scope:ForPairs(VisiblePaths, function(_, _, path : any, pathScope : any)
                return CreateGuide(pathScope, path)
            end),
        },
    })
end

return AnimationGuides
