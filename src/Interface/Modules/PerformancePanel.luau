local PerformancePanel = {}

-- Constants
const MAXIMUM_LISTED = 8

-- Services
const SelectionService = game:GetService("Selection")

-- Imports
local Modules = script.Parent
local Bin = Modules.Parent.Parent
local States = require(Bin.Objects.States)
local Seam = require(Bin.Packages.Seam)
local EffectTiming = require(Modules.EffectTiming)
local ParticleEstimates = require(Modules.ParticleEstimates)

-- An emitter is in the selection twice when it is selected together with something it is inside of
local function GetSelectedEmitters() : {ParticleEmitter}
    local Emitters = {}

    for _, instance in States.CurrentlySelected:Get() do
        if instance:IsA("ParticleEmitter") and not table.find(Emitters, instance) then
            table.insert(Emitters, instance)
        end
    end

    return Emitters
end

-- Several properties can change at once, like in an undo, so the report updates once afterwards
local function QueueUpdate(binding : any)
    if binding.IsUpdateQueued then
        return
    end

    binding.IsUpdateQueued = true

    task.defer(function()
        binding.IsUpdateQueued = false
        binding.Report:Set(ParticleEstimates.GetReport(GetSelectedEmitters()))
    end)
end

local function BindReport(scope : any) : any
    local SelectionScope = nil

    local Binding = {
        Report = scope:Value(ParticleEstimates.GetReport({})),
        IsUpdateQueued = false,
    }

    scope:OnChanged(States.CurrentlySelected, function()
        if SelectionScope then
            SelectionScope:Destroy()
        end

        SelectionScope = scope:InnerScope()

        for _, emitter in GetSelectedEmitters() do
            EffectTiming.Observe(SelectionScope, emitter, function()
                QueueUpdate(Binding)
            end)
        end

        QueueUpdate(Binding)
    end)

    return Binding.Report
end

local function GetTitle(report : ParticleEstimates.Report, formatCount : (count : number, noun : string) -> string) : string
    if #report.Estimates == 0 then
        return "Performance: no particles"
    end

    return `Performance: {if report.IsHeavy then "heavy, " else ""}about {formatCount(report.Total, "particle")}`
end

local function GetWarnings(report : ParticleEstimates.Report, formatCount : (count : number, noun : string) -> string) : string
    local Warnings = {}

    if report.IsHeavy then
        table.insert(Warnings, "This effect is heavy. Lower the rate, lifetime, or emit count of the heaviest emitters.")
    end

    if report.AboveMaximumRate > 0 then
        table.insert(Warnings, `Rate is above {ParticleEstimates.MAXIMUM_RATE} on {formatCount(report.AboveMaximumRate, "emitter")}. Roblox emits at most {ParticleEstimates.MAXIMUM_RATE} per second, or {ParticleEstimates.MAXIMUM_MOBILE_RATE} on mobile.`)
    end

    if report.AboveMobileRate > 0 then
        table.insert(Warnings, `Rate is above {ParticleEstimates.MAXIMUM_MOBILE_RATE} on {formatCount(report.AboveMobileRate, "emitter")}. Mobile devices emit at most {ParticleEstimates.MAXIMUM_MOBILE_RATE} per second.`)
    end

    return table.concat(Warnings, "\n")
end

local function GetEstimateList(report : ParticleEstimates.Report, formatCount : (count : number, noun : string) -> string) : string
    local Lines = {}

    for index, estimate in report.Estimates do
        if index > MAXIMUM_LISTED then
            table.insert(Lines, `And {formatCount(#report.Estimates - MAXIMUM_LISTED, "more emitter")}`)
            break
        end

        table.insert(Lines, `{estimate.Emitter.Name}: {estimate.Count}{if estimate.IsHeavy then " (heavy)" else ""}`)
    end

    return table.concat(Lines, "\n")
end

local function CreateText(scope : any, layoutOrder : number, text : any, properties : {[string] : any}) : TextLabel
    local Label = scope:Text({
        LayoutOrder = layoutOrder,
        Text = text,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,

        Visible = scope:Computed(function(use)
            return use(text) ~= ""
        end),
    })

    return Seam.New(Label, properties)
end

function PerformancePanel.Create(scope : any, layoutOrder : number, selection : any, warningColor : Color3) : Frame
    local Report = BindReport(scope)

    return scope:ListSection({
        LayoutOrder = layoutOrder,
        Visible = selection.HasEditableSelection,

        Text = scope:Computed(function(use)
            return GetTitle(use(Report), selection.FormatCount)
        end),

        [Seam.Children] = {
            -- Buttons that move or appear while the section resizes stop taking clicks, so the only one stays at the top
            scope:TextButton({
                LayoutOrder = 1,
                Size = UDim2.new(1, 0, 0, 30),
                Text = "Select Heaviest Emitter",

                Active = scope:Computed(function(use)
                    return #use(Report).Estimates > 1
                end),

                [Seam.OnEvent "Activated"] = function()
                    SelectionService:Set({Report:Get().Estimates[1].Emitter})
                end,
            }),

            CreateText(scope, 2, scope:Computed(function(use)
                return GetWarnings(use(Report), selection.FormatCount)
            end), {
                TextColor3 = warningColor,
            }),

            CreateText(scope, 3, scope:Computed(function(use)
                return GetEstimateList(use(Report), selection.FormatCount)
            end), {
                LineHeight = 1.3,
            }),

            scope:Text({
                LayoutOrder = 4,
                Text = "The most particles alive at once: rate × lifetime, plus the emit count.",
                TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left,
                Active = false,
            }),
        },
    })
end

return PerformancePanel
