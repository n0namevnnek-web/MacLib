--[[
!! OUTDATED REPOSITORY !! Please use the new repository:
https://github.com/biggaboy212/Maclib/tree/main
]]

local MacLib = {}

--// Services
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local ContentProvider = game:GetService("ContentProvider")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local Stats = game:GetService("Stats")
local SoundService = game:GetService("SoundService")

--// Variables
local isStudio = RunService:IsStudio()
local LocalPlayer = Players.LocalPlayer

local windowState
local acrylicBlur
local hasGlobalSetting

local tabs = {}
local currentTabInstance = nil
local tabIndex = 0

local assets = {
	interFont = "rbxassetid://12187365364",
	userInfoBlurred = "rbxassetid://18824089198",
	toggleBackground = "rbxassetid://18772190202",
	togglerHead = "rbxassetid://18772309008",
	buttonImage = "rbxassetid://10709791437",
	searchIcon = "rbxassetid://86737463322606"
}

--// Modern icon system
-- Accepts Lucide names ("house" or "lucide:house"), rbxassetid strings,
-- numeric asset ids and custom icon descriptors. Lucide is loaded lazily so
-- scripts that only use image assets keep the original startup speed.
MacLib.Icons = {}
MacLib.IconProvider = nil
MacLib.LucideSource = "https://raw.githubusercontent.com/deividcomsono/lucide-roblox-direct/refs/heads/main/source.lua"
MacLib.UISounds = {
	Enabled = true,
	Volume = 0.16,
	Click = "rbxassetid://6895079853",
	Open = "rbxassetid://6895079853",
	Select = "rbxassetid://6895079853",
}

function MacLib:SetUISounds(settings)
	if type(settings) ~= "table" then return end
	for key, value in pairs(settings) do
		if self.UISounds[key] ~= nil then self.UISounds[key] = value end
	end
end

function MacLib:PlayUISound(kind)
	local settings = self.UISounds
	if not settings.Enabled then return end
	local soundId = settings[kind or "Click"] or settings.Click
	if not soundId or soundId == "" then return end
	task.spawn(function()
		local sound = Instance.new("Sound")
		sound.Name = "MacLibUI" .. tostring(kind or "Click")
		sound.SoundId = tostring(soundId):match("^rbxassetid://") and tostring(soundId) or ("rbxassetid://" .. tostring(soundId))
		sound.Volume = tonumber(settings.Volume) or 0.16
		sound.Parent = SoundService
		sound.Ended:Once(function() sound:Destroy() end)
		sound:Play()
		task.delay(3, function() if sound.Parent then sound:Destroy() end end)
	end)
end

function MacLib:SetIconProvider(provider)
	self.IconProvider = provider
end

function MacLib:RegisterIcon(name, icon)
	if type(name) == "string" and name ~= "" then
		self.Icons[string.lower(name)] = icon
	end
	return icon
end

local function loadLucideProvider()
	if MacLib.IconProvider then return MacLib.IconProvider end
	local ok, provider = pcall(function()
		return loadstring(game:HttpGet(MacLib.LucideSource))()
	end)
	if ok and type(provider) == "table" then
		MacLib.IconProvider = provider
	end
	return MacLib.IconProvider
end

function MacLib:ResolveIcon(icon)
	if icon == nil or icon == "" then return nil end
	if type(icon) == "table" then return icon end
	if type(icon) == "number" then
		return { Url = "rbxassetid://" .. tostring(icon) }
	end
	if type(icon) ~= "string" then return nil end

	local direct = icon:match("^rbxassetid://") or icon:match("^rbxasset://")
		or icon:match("^https?://") or icon:match("^rbxthumb://")
	if direct then return { Url = icon } end

	local name = string.lower(icon:gsub("^lucide:", ""))
	local registered = self.Icons[name]
	if registered then return self:ResolveIcon(registered) end

	local provider = loadLucideProvider()
	if provider and type(provider.GetAsset) == "function" then
		local ok, resolved = pcall(provider.GetAsset, name)
		if ok and resolved then return resolved end
	end
	return nil
end

function MacLib:ApplyIcon(imageObject, icon, color)
	if not imageObject then return false end
	local data = self:ResolveIcon(icon)
	if not data then
		imageObject.Visible = false
		return false
	end
	imageObject.Visible = true
	imageObject.Image = data.Url or data.Image or ""
	imageObject.ImageRectOffset = data.ImageRectOffset or Vector2.zero
	imageObject.ImageRectSize = data.ImageRectSize or Vector2.zero
	if color then imageObject.ImageColor3 = color end
	return true
end

--// Functions
local function Tween(instance, tweeninfo, propertytable)
	return TweenService:Create(instance, tweeninfo, propertytable)
end

--// Library Functions
function MacLib:Window(Settings)
	local WindowFunctions = {}
	WindowFunctions.Settings = Settings
	local searchRegistry = {}
	local windowTabs = {}
	local tabSwitcherButtons = {}
	local autoSelectTabs = Settings.AutoSelect ~= false
	local animationsEnabled = Settings.Animations ~= false
	local confirmCloseEnabled = Settings.ConfirmClose ~= false
	local cleanupCallbacks = {}
	local activityRegistry = {}
	local windowStartedAt = os.clock()
	if type(Settings.Sounds) == "table" then MacLib:SetUISounds(Settings.Sounds) end
	currentTabInstance = nil
	tabIndex = 0

	--// Shared accent color (search highlight, input focus, etc.). registerAccent is
	--// kept as an extension point for controls that want to live-update with SetAccent.
	local accentColor = Settings.Accent or Color3.fromRGB(120, 150, 255)
	local accentConsumers = {}
	local function registerAccent(applyFn)
		table.insert(accentConsumers, applyFn)
		applyFn(accentColor)
	end

	function WindowFunctions:SetAccent(color)
		accentColor = color
		for _, applyFn in ipairs(accentConsumers) do
			applyFn(color)
		end
	end
	function WindowFunctions:GetAccent()
		return accentColor
	end

	function WindowFunctions:RegisterCleanup(callback)
		if type(callback) == "function" then table.insert(cleanupCallbacks, callback) end
		return callback
	end

	function WindowFunctions:SetActivity(name, enabled, detail)
		name = tostring(name or "Activity")
		if enabled == false then
			activityRegistry[name] = nil
		else
			local current = activityRegistry[name]
			activityRegistry[name] = {
				Name = name,
				Detail = tostring(detail or (current and current.Detail) or "Running"),
				StartedAt = current and current.StartedAt or os.clock(),
			}
		end
	end

	function WindowFunctions:GetActivities()
		local result = {}
		for _, activity in pairs(activityRegistry) do table.insert(result, activity) end
		table.sort(result, function(a, b) return a.StartedAt < b.StartedAt end)
		return result
	end

	-- builds a centered, breathing, accent-colored line inside a 2px-tall container
	local function buildAnimatedDividerLine(parent)
		-- A plain, understated macOS-style hairline separator: a thin full-width line at
		-- low opacity. Deliberately unobtrusive (no accent gradient, no taper) so it reads
		-- as a quiet divider rather than a focal element.
		local line = Instance.new("Frame")
		line.Name = "Line"
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Position = UDim2.fromScale(0.5, 0.5)
		line.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		line.BackgroundTransparency = 0.9
		line.BorderSizePixel = 0
		line.Size = UDim2.new(1, 0, 0, 1)
		line.Parent = parent

		return line
	end
	if Settings.AcrylicBlur ~= nil then
		acrylicBlur = Settings.AcrylicBlur
	else
		acrylicBlur = true
	end

	local macLib = Instance.new("ScreenGui")
	macLib.Name = "MacLib"
	macLib.ResetOnSpawn = false
	macLib.DisplayOrder = 100
	macLib.IgnoreGuiInset = true
	macLib.ScreenInsets = Enum.ScreenInsets.None
	macLib.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	macLib.Parent = (isStudio and LocalPlayer.PlayerGui) or game:GetService("CoreGui")

	local notifications = Instance.new("Frame")
	notifications.Name = "Notifications"
	notifications.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	notifications.BackgroundTransparency = 1
	notifications.BorderColor3 = Color3.fromRGB(0, 0, 0)
	notifications.BorderSizePixel = 0
	notifications.Size = UDim2.fromScale(1, 1)
	notifications.Parent = macLib
	notifications.ZIndex = 2

	local notificationsUIListLayout = Instance.new("UIListLayout")
	notificationsUIListLayout.Name = "NotificationsUIListLayout"
	notificationsUIListLayout.Padding = UDim.new(0, 10)
	notificationsUIListLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	notificationsUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	notificationsUIListLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	notificationsUIListLayout.Parent = notifications

	local notificationsUIPadding = Instance.new("UIPadding")
	notificationsUIPadding.Name = "NotificationsUIPadding"
	notificationsUIPadding.PaddingBottom = UDim.new(0, 10)
	notificationsUIPadding.PaddingLeft = UDim.new(0, 10)
	notificationsUIPadding.PaddingRight = UDim.new(0, 10)
	notificationsUIPadding.PaddingTop = UDim.new(0, 10)
	notificationsUIPadding.Parent = notifications

	local base = Instance.new("Frame")
	base.Name = "Base"
	base.AnchorPoint = Vector2.new(0.5, 0.5)
	base.BackgroundColor3 = Settings.BackgroundColor or Color3.fromRGB(15, 15, 15)
	local configuredBackgroundTransparency = tonumber(Settings.BackgroundTransparency)
	if configuredBackgroundTransparency == nil then
		configuredBackgroundTransparency = Settings.Transparent and 0.12 or (Settings.AcrylicBlur and 0.05 or 0)
	end
	configuredBackgroundTransparency = math.clamp(configuredBackgroundTransparency, 0, 0.95)
	base.BackgroundTransparency = configuredBackgroundTransparency
	base.BorderColor3 = Color3.fromRGB(0, 0, 0)
	base.BorderSizePixel = 0
	base.Position = UDim2.fromScale(0.5, 0.5)
	base.Size = Settings.Size or UDim2.fromOffset(868, 650)

	local baseUIScale = Instance.new("UIScale")
	baseUIScale.Name = "BaseUIScale"
	baseUIScale.Parent = base

	-- macOS-style "genie": the window scales in/out with a spring-like ease
	local openUIScale = Instance.new("UIScale")
	openUIScale.Name = "OpenUIScale"
	openUIScale.Parent = base

	local function playWindowOpen()
		base.Visible = true
		if not animationsEnabled then
			openUIScale.Scale = 1
			return
		end
		openUIScale.Scale = 0.85
		Tween(openUIScale, TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1
		}):Play()
	end
	local function playWindowClose()
		if not animationsEnabled then
			openUIScale.Scale = 0.85
			base.Visible = false
			return
		end
		local closeTween = Tween(openUIScale, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Scale = 0.85
		})
		closeTween.Completed:Connect(function()
			if not windowState then
				base.Visible = false
			end
		end)
		closeTween:Play()
	end

	local baseUICorner = Instance.new("UICorner")
	baseUICorner.Name = "BaseUICorner"
	baseUICorner.CornerRadius = UDim.new(0, 4)
	baseUICorner.Parent = base

	local baseUIStroke = Instance.new("UIStroke")
	baseUIStroke.Name = "BaseUIStroke"
	baseUIStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	baseUIStroke.Color = Color3.fromRGB(255, 255, 255)
	baseUIStroke.Transparency = 0.9
	baseUIStroke.Parent = base

	local sidebar = Instance.new("Frame")
	sidebar.Name = "Sidebar"
	sidebar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	sidebar.BackgroundTransparency = 1
	sidebar.BorderColor3 = Color3.fromRGB(0, 0, 0)
	sidebar.BorderSizePixel = 0
	sidebar.Position = UDim2.fromScale(-3.52e-08, 4.69e-08)
	sidebar.Size = UDim2.fromScale(0.325, 1)

	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.AnchorPoint = Vector2.new(1, 0)
	divider.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	divider.BackgroundTransparency = 0.9
	divider.BorderColor3 = Color3.fromRGB(0, 0, 0)
	divider.BorderSizePixel = 0
	divider.Position = UDim2.fromScale(1, 0)
	divider.Size = UDim2.new(0, 1, 1, 0)
	divider.Parent = sidebar

	local windowControls = Instance.new("Frame")
	windowControls.Name = "WindowControls"
	windowControls.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	windowControls.BackgroundTransparency = 1
	windowControls.BorderColor3 = Color3.fromRGB(0, 0, 0)
	windowControls.BorderSizePixel = 0
	windowControls.Size = UDim2.new(1, 0, 0, 31)

	local controls = Instance.new("Frame")
	controls.Name = "Controls"
	controls.BackgroundColor3 = Color3.fromRGB(119, 174, 94)
	controls.BackgroundTransparency = 1
	controls.BorderColor3 = Color3.fromRGB(0, 0, 0)
	controls.BorderSizePixel = 0
	controls.Size = UDim2.fromScale(1, 1)

	local uIListLayout = Instance.new("UIListLayout")
	uIListLayout.Name = "UIListLayout"
	uIListLayout.Padding = UDim.new(0, 9)
	uIListLayout.FillDirection = Enum.FillDirection.Horizontal
	uIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	uIListLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	uIListLayout.Parent = controls

	local uIPadding = Instance.new("UIPadding")
	uIPadding.Name = "UIPadding"
	uIPadding.PaddingLeft = UDim.new(0, 11)
	uIPadding.Parent = controls
	
	local windowControlSettings = {
		sizes = { enabled = UDim2.fromOffset(12, 12), disabled = UDim2.fromOffset(10, 10) },
		transparencies = { enabled = 0, disabled = 1 },
		strokeTransparency = 0.9,
	}

	local stroke = Instance.new("UIStroke")
	stroke.Name = "BaseUIStroke"
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Transparency = windowControlSettings.strokeTransparency

	local exit = Instance.new("TextButton")
	exit.Name = "Exit"
	exit.FontFace = Font.new("rbxasset://fonts/families/SourceSansPro.json")
	exit.Text = ""
	exit.TextColor3 = Color3.fromRGB(0, 0, 0)
	exit.TextSize = 14
	exit.AutoButtonColor = false
	exit.BackgroundColor3 = Color3.fromRGB(250, 93, 86)
	exit.BorderColor3 = Color3.fromRGB(0, 0, 0)
	exit.BorderSizePixel = 0

	local uICorner = Instance.new("UICorner")
	uICorner.Name = "UICorner"
	uICorner.CornerRadius = UDim.new(1, 0)
	uICorner.Parent = exit

	exit.Parent = controls

	local minimize = Instance.new("TextButton")
	minimize.Name = "Minimize"
	minimize.FontFace = Font.new("rbxasset://fonts/families/SourceSansPro.json")
	minimize.Text = ""
	minimize.TextColor3 = Color3.fromRGB(0, 0, 0)
	minimize.TextSize = 14
	minimize.AutoButtonColor = false
	minimize.BackgroundColor3 = Color3.fromRGB(252, 190, 57)
	minimize.BorderColor3 = Color3.fromRGB(0, 0, 0)
	minimize.BorderSizePixel = 0
	minimize.LayoutOrder = 1
	
	local uICorner1 = Instance.new("UICorner")
	uICorner1.Name = "UICorner"
	uICorner1.CornerRadius = UDim.new(1, 0)
	uICorner1.Parent = minimize
	
	minimize.Parent = controls

	local maximize = Instance.new("TextButton")
	maximize.Name = "Maximize"
	maximize.FontFace = Font.new("rbxasset://fonts/families/SourceSansPro.json")
	maximize.Text = ""
	maximize.TextColor3 = Color3.fromRGB(0, 0, 0)
	maximize.TextSize = 14
	maximize.AutoButtonColor = false
	maximize.BackgroundColor3 = Color3.fromRGB(119, 174, 94)
	maximize.BorderColor3 = Color3.fromRGB(0, 0, 0)
	maximize.BorderSizePixel = 0
	maximize.LayoutOrder = 1

	local uICorner2 = Instance.new("UICorner")
	uICorner2.Name = "UICorner"
	uICorner2.CornerRadius = UDim.new(1, 0)
	uICorner2.Parent = maximize

	maximize.Parent = controls
	
	local function applyState(button, enabled)
		local size = enabled and windowControlSettings.sizes.enabled or windowControlSettings.sizes.disabled
		local transparency = enabled and windowControlSettings.transparencies.enabled or windowControlSettings.transparencies.disabled

		button.Size = size
		button.BackgroundTransparency = transparency
		button.Active = enabled
		button.Interactable = enabled

		for _, child in ipairs(button:GetChildren()) do
			if child:IsA("UIStroke") then
				child.Transparency = transparency
			end
		end
		if not enabled then
			stroke:Clone().Parent = button
		end
	end

	applyState(maximize, false)
	
	local controlsList = {exit, minimize}
	for _, button in pairs(controlsList) do
		local buttonName = button.Name
		local isEnabled = true

		if Settings.DisabledWindowControls and table.find(Settings.DisabledWindowControls, buttonName) then
			isEnabled = false
		end

		applyState(button, isEnabled)
	end

	controls.Parent = windowControls

	local divider1 = Instance.new("Frame")
	divider1.Name = "Divider"
	divider1.AnchorPoint = Vector2.new(0, 1)
	divider1.BackgroundTransparency = 1
	divider1.BorderColor3 = Color3.fromRGB(0, 0, 0)
	divider1.BorderSizePixel = 0
	divider1.Position = UDim2.fromScale(0, 1)
	divider1.Size = UDim2.new(1, 0, 0, 2)
	divider1.Parent = windowControls
	buildAnimatedDividerLine(divider1)

	windowControls.Parent = sidebar

	local information = Instance.new("Frame")
	information.Name = "Information"
	information.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	information.BackgroundTransparency = 1
	information.BorderColor3 = Color3.fromRGB(0, 0, 0)
	information.BorderSizePixel = 0
	information.Position = UDim2.fromOffset(0, 31)
	information.Size = UDim2.new(1, 0, 0, 60)

	local divider2 = Instance.new("Frame")
	divider2.Name = "Divider"
	divider2.AnchorPoint = Vector2.new(0.5, 1)
	divider2.BackgroundTransparency = 1
	divider2.BorderSizePixel = 0
	divider2.Position = UDim2.new(0.5, 0, 1, 0)
	divider2.Size = UDim2.new(1, -20, 0, 2)
	divider2.Parent = information
	buildAnimatedDividerLine(divider2)

	local informationHolder = Instance.new("Frame")
	informationHolder.Name = "InformationHolder"
	informationHolder.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	informationHolder.BackgroundTransparency = 1
	informationHolder.BorderColor3 = Color3.fromRGB(0, 0, 0)
	informationHolder.BorderSizePixel = 0
	informationHolder.Size = UDim2.fromScale(1, 1)

	local informationHolderUIPadding = Instance.new("UIPadding")
	informationHolderUIPadding.Name = "InformationHolderUIPadding"
	informationHolderUIPadding.PaddingBottom = UDim.new(0, 10)
	informationHolderUIPadding.PaddingLeft = UDim.new(0, 23)
	informationHolderUIPadding.PaddingRight = UDim.new(0, 22)
	informationHolderUIPadding.PaddingTop = UDim.new(0, 10)
	informationHolderUIPadding.Parent = informationHolder

	local globalSettingsButton = Instance.new("ImageButton")
	globalSettingsButton.Name = "GlobalSettingsButton"
	globalSettingsButton.Image = "rbxassetid://18767849817"
	globalSettingsButton.ImageTransparency = 0.4
	globalSettingsButton.AnchorPoint = Vector2.new(1, 0.5)
	globalSettingsButton.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	globalSettingsButton.BackgroundTransparency = 1
	globalSettingsButton.BorderColor3 = Color3.fromRGB(0, 0, 0)
	globalSettingsButton.BorderSizePixel = 0
	globalSettingsButton.Position = UDim2.fromScale(1, 0.5)
	globalSettingsButton.Size = UDim2.fromOffset(15, 15)
	globalSettingsButton.Parent = informationHolder

	local function ChangeGlobalSettingsButtonState(State)
		if State == "Default" then
			Tween(globalSettingsButton, TweenInfo.new(0.2, Enum.EasingStyle.Sine), {
				ImageTransparency = 0.4
			}):Play()
		elseif State == "Hover" then
			Tween(globalSettingsButton, TweenInfo.new(0.2, Enum.EasingStyle.Sine), {
				ImageTransparency = 0.2
			}):Play()
		end
	end

	globalSettingsButton.MouseEnter:Connect(function()
		ChangeGlobalSettingsButtonState("Hover")
	end)
	globalSettingsButton.MouseLeave:Connect(function()
		ChangeGlobalSettingsButtonState("Default")
	end)

	-- Optional window logo shown before the title. CreateWindow already accepts
	-- `Icon`; render it here as well instead of limiting it to tabs/launchers.
	local headerIconSource = Settings.HeaderLogo or Settings.Icon
	local hasHeaderIcon = headerIconSource ~= nil and tostring(headerIconSource) ~= ""
	local headerIconSize = math.clamp(tonumber(Settings.HeaderLogoSize) or 58, 20, 58)
	local headerIconOffset = hasHeaderIcon and (headerIconSize + 8) or 0
	informationHolder.ClipsDescendants = false
	local headerIconGhost = Instance.new("ImageLabel")
	headerIconGhost.Name = "HeaderIconGhost"
	headerIconGhost.AnchorPoint = Vector2.new(0, 0.5)
	headerIconGhost.BackgroundTransparency = 1
	headerIconGhost.BorderSizePixel = 0
	headerIconGhost.Position = UDim2.new(0, -math.floor((headerIconSize + 14) / 6), 0.5, -math.floor((headerIconSize + 14) / 6))
	headerIconGhost.Rotation = -7
	headerIconGhost.Size = UDim2.fromOffset(headerIconSize + 14, headerIconSize + 14)
	headerIconGhost.ScaleType = Enum.ScaleType.Fit
	headerIconGhost.ImageTransparency = 0.82
	headerIconGhost.Visible = hasHeaderIcon
	headerIconGhost.ZIndex = 2
	headerIconGhost.Parent = informationHolder
	local headerIcon = Instance.new("ImageLabel")
	headerIcon.Name = "HeaderIcon"
	headerIcon.AnchorPoint = Vector2.new(0, 0.5)
	headerIcon.BackgroundTransparency = 1
	headerIcon.BorderSizePixel = 0
	headerIcon.Position = UDim2.new(0, 0, 0.5, -math.floor(headerIconSize * 0.1))
	headerIcon.Size = UDim2.fromOffset(headerIconSize, headerIconSize)
	headerIcon.ScaleType = Enum.ScaleType.Fit
	headerIcon.Visible = hasHeaderIcon
	headerIcon.ZIndex = 3
	headerIcon.Parent = informationHolder
	if hasHeaderIcon then
		MacLib:ApplyIcon(headerIconGhost, headerIconSource, Color3.fromRGB(205, 208, 216))
		MacLib:ApplyIcon(headerIcon, headerIconSource, Settings.IconColor or Color3.fromRGB(248, 248, 250))
	end

	local titleFrame = Instance.new("Frame")
	titleFrame.Name = "TitleFrame"
	titleFrame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	titleFrame.BackgroundTransparency = 1
	titleFrame.BorderColor3 = Color3.fromRGB(0, 0, 0)
	titleFrame.BorderSizePixel = 0
	titleFrame.Position = UDim2.fromOffset(headerIconOffset, 0)
	titleFrame.Size = UDim2.new(1, -headerIconOffset, 1, 0)

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.FontFace = Font.new(
		assets.interFont,
		Enum.FontWeight.SemiBold,
		Enum.FontStyle.Normal
	)
	title.Text = Settings.Title
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.RichText = true
	title.TextSize = 20
	title.TextTransparency = 0.2
	title.TextTruncate = Enum.TextTruncate.None
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextYAlignment = Enum.TextYAlignment.Top
	title.AutomaticSize = Enum.AutomaticSize.Y
	title.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	title.BackgroundTransparency = 1
	title.BorderColor3 = Color3.fromRGB(0, 0, 0)
	title.BorderSizePixel = 0
	title.Size = UDim2.new(1, -20, 0, 0)
	title.Parent = titleFrame

	local subtitle = Instance.new("TextLabel")
	subtitle.Name = "Subtitle"
	subtitle.FontFace = Font.new(
		assets.interFont,
		Enum.FontWeight.Medium,
		Enum.FontStyle.Normal
	)
	subtitle.RichText = true
	subtitle.Text = Settings.Subtitle
	subtitle.RichText = true
	subtitle.TextColor3 = Color3.fromRGB(255, 255, 255)
	subtitle.TextSize = 12
	subtitle.TextTransparency = 0.7
	subtitle.TextTruncate = Enum.TextTruncate.SplitWord
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextYAlignment = Enum.TextYAlignment.Top
	subtitle.AutomaticSize = Enum.AutomaticSize.Y
	subtitle.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	subtitle.BackgroundTransparency = 1
	subtitle.BorderColor3 = Color3.fromRGB(0, 0, 0)
	subtitle.BorderSizePixel = 0
	subtitle.LayoutOrder = 1
	subtitle.Size = UDim2.new(1, -20, 0, 0)
	subtitle.Parent = titleFrame

	local titleFrameUIListLayout = Instance.new("UIListLayout")
	titleFrameUIListLayout.Name = "TitleFrameUIListLayout"
	titleFrameUIListLayout.Padding = UDim.new(0, 5)
	titleFrameUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	titleFrameUIListLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	titleFrameUIListLayout.Parent = titleFrame

	titleFrame.Parent = informationHolder

	informationHolder.Parent = information

	information.Parent = sidebar

	local sidebarGroup = Instance.new("Frame")
	sidebarGroup.Name = "SidebarGroup"
	sidebarGroup.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	sidebarGroup.BackgroundTransparency = 1
	sidebarGroup.BorderColor3 = Color3.fromRGB(0, 0, 0)
	sidebarGroup.BorderSizePixel = 0
	sidebarGroup.Position = UDim2.fromOffset(0, 91)
	sidebarGroup.Size = UDim2.new(1, 0, 1, -91)

	local userInfo = Instance.new("Frame")
	userInfo.Name = "UserInfo"
	userInfo.AnchorPoint = Vector2.new(0, 1)
	userInfo.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	userInfo.BackgroundTransparency = 1
	userInfo.BorderColor3 = Color3.fromRGB(0, 0, 0)
	userInfo.BorderSizePixel = 0
	userInfo.Position = UDim2.fromScale(0, 1)
	userInfo.Size = UDim2.new(1, 0, 0, 107)

	local informationGroup = Instance.new("Frame")
	informationGroup.Name = "InformationGroup"
	informationGroup.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	informationGroup.BackgroundTransparency = 1
	informationGroup.BorderColor3 = Color3.fromRGB(0, 0, 0)
	informationGroup.BorderSizePixel = 0
	informationGroup.Size = UDim2.fromScale(1, 1)

	local informationGroupUIPadding = Instance.new("UIPadding")
	informationGroupUIPadding.Name = "InformationGroupUIPadding"
	informationGroupUIPadding.PaddingBottom = UDim.new(0, 17)
	informationGroupUIPadding.PaddingLeft = UDim.new(0, 25)
	informationGroupUIPadding.Parent = informationGroup

	local informationGroupUIListLayout = Instance.new("UIListLayout")
	informationGroupUIListLayout.Name = "InformationGroupUIListLayout"
	informationGroupUIListLayout.FillDirection = Enum.FillDirection.Horizontal
	informationGroupUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	informationGroupUIListLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	informationGroupUIListLayout.Parent = informationGroup

	local userId = LocalPlayer.UserId
	local thumbType = Enum.ThumbnailType.AvatarBust
	local thumbSize = Enum.ThumbnailSize.Size48x48
	local headshotImage, isReady = Players:GetUserThumbnailAsync(userId, thumbType, thumbSize)

	local headshot = Instance.new("ImageLabel")
	headshot.Name = "Headshot"
	headshot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	headshot.BackgroundTransparency = 1
	headshot.BorderColor3 = Color3.fromRGB(0, 0, 0)
	headshot.BorderSizePixel = 0
	headshot.Size = UDim2.fromOffset(32, 32)
	headshot.Image = (isReady and headshotImage) or "rbxassetid://0"

	local uICorner3 = Instance.new("UICorner")
	uICorner3.Name = "UICorner"
	uICorner3.CornerRadius = UDim.new(1, 0)
	uICorner3.Parent = headshot

	local baseUIStroke2 = Instance.new("UIStroke")
	baseUIStroke2.Name = "BaseUIStroke"
	baseUIStroke2.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	baseUIStroke2.Color = Color3.fromRGB(255, 255, 255)
	baseUIStroke2.Transparency = 0.9
	baseUIStroke2.Parent = headshot

	headshot.Parent = informationGroup

	local userAndDisplayFrame = Instance.new("Frame")
	userAndDisplayFrame.Name = "UserAndDisplayFrame"
	userAndDisplayFrame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	userAndDisplayFrame.BackgroundTransparency = 1
	userAndDisplayFrame.BorderColor3 = Color3.fromRGB(0, 0, 0)
	userAndDisplayFrame.BorderSizePixel = 0
	userAndDisplayFrame.LayoutOrder = 1
	userAndDisplayFrame.Size = UDim2.new(1, -42, 0, 32)

	local displayName = Instance.new("TextLabel")
	displayName.Name = "DisplayName"
	displayName.FontFace = Font.new(
		assets.interFont,
		Enum.FontWeight.SemiBold,
		Enum.FontStyle.Normal
	)
	displayName.Text = LocalPlayer.DisplayName
	displayName.TextColor3 = Color3.fromRGB(255, 255, 255)
	displayName.TextSize = 13
	displayName.TextTransparency = 0.2
	displayName.TextTruncate = Enum.TextTruncate.SplitWord
	displayName.TextXAlignment = Enum.TextXAlignment.Left
	displayName.TextYAlignment = Enum.TextYAlignment.Top
	displayName.AutomaticSize = Enum.AutomaticSize.XY
	displayName.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	displayName.BackgroundTransparency = 1
	displayName.BorderColor3 = Color3.fromRGB(0, 0, 0)
	displayName.BorderSizePixel = 0
	displayName.Parent = userAndDisplayFrame
	displayName.Size = UDim2.fromScale(1,0)

	local userAndDisplayFrameUIPadding = Instance.new("UIPadding")
	userAndDisplayFrameUIPadding.Name = "UserAndDisplayFrameUIPadding"
	userAndDisplayFrameUIPadding.PaddingLeft = UDim.new(0, 8)
	userAndDisplayFrameUIPadding.PaddingTop = UDim.new(0, 3)
	userAndDisplayFrameUIPadding.Parent = userAndDisplayFrame

	local userAndDisplayFrameUIListLayout = Instance.new("UIListLayout")
	userAndDisplayFrameUIListLayout.Name = "UserAndDisplayFrameUIListLayout"
	userAndDisplayFrameUIListLayout.Padding = UDim.new(0, 1)
	userAndDisplayFrameUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	userAndDisplayFrameUIListLayout.Parent = userAndDisplayFrame

	local username = Instance.new("TextLabel")
	username.Name = "Username"
	username.FontFace = Font.new(
		assets.interFont,
		Enum.FontWeight.SemiBold,
		Enum.FontStyle.Normal
	)
	username.Text = "@"..LocalPlayer.Name
	username.TextColor3 = Color3.fromRGB(255, 255, 255)
	username.TextSize = 12
	username.TextTransparency = 0.8
	username.TextTruncate = Enum.TextTruncate.SplitWord
	username.TextXAlignment = Enum.TextXAlignment.Left
	username.TextYAlignment = Enum.TextYAlignment.Top
	username.AutomaticSize = Enum.AutomaticSize.XY
	username.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	username.BackgroundTransparency = 1
	username.BorderColor3 = Color3.fromRGB(0, 0, 0)
	username.BorderSizePixel = 0
	username.LayoutOrder = 1
	username.Parent = userAndDisplayFrame
	username.Size = UDim2.fromScale(1,0)

	userAndDisplayFrame.Parent = informationGroup

	informationGroup.Parent = userInfo

	-- Compact tag rail beside the window title. Its position follows the rendered
	-- title width so short titles do not leave a gap and longer titles are not cut.
	local tagRail = Instance.new("ScrollingFrame")
	tagRail.Name = "TagRail"
	tagRail.Active = true
	tagRail.AutomaticCanvasSize = Enum.AutomaticSize.X
	tagRail.BackgroundTransparency = 1
	tagRail.BorderSizePixel = 0
	tagRail.BottomImage = ""
	tagRail.TopImage = ""
	tagRail.ScrollBarThickness = 0
	tagRail.CanvasSize = UDim2.new()
	tagRail.AnchorPoint = Vector2.new(0, 0)
	tagRail.Position = UDim2.fromOffset(96, 1)
	tagRail.Size = UDim2.fromOffset(76, 27)
	tagRail.ScrollingDirection = Enum.ScrollingDirection.X
	tagRail.Parent = informationHolder
	titleFrame.Size = UDim2.new(1, -headerIconOffset, 1, 0)

	local function updateHeaderTagLayout()
		-- The holder has 23px left and 22px right padding. Keep another 21px on
		-- the right for the bell and globe/settings buttons.
		local contentWidth = math.max(0, informationHolder.AbsoluteSize.X - 45)
		local wantedX = math.max(0, headerIconOffset + math.ceil(title.TextBounds.X) + 11)
		local narrowHeader = wantedX + 62 + 21 > contentWidth
		if narrowHeader then
			-- Mobile/narrow sidebar: give the tag its own row instead of moving it
			-- backwards over the title.
			information.Size = UDim2.new(1, 0, 0, 84)
			sidebarGroup.Position = UDim2.fromOffset(0, 115)
			sidebarGroup.Size = UDim2.new(1, 0, 1, -115)
			titleFrame.Size = UDim2.new(1, -headerIconOffset, 0, 42)
			headerIcon.Position = UDim2.fromOffset(0, math.max(0, 42 - headerIconSize) / 2)
			tagRail.Position = UDim2.fromOffset(0, 44)
			tagRail.Size = UDim2.fromOffset(math.min(86, math.max(64, contentWidth - 21)), 24)
		else
			information.Size = UDim2.new(1, 0, 0, 60)
			sidebarGroup.Position = UDim2.fromOffset(0, 91)
			sidebarGroup.Size = UDim2.new(1, 0, 1, -91)
			titleFrame.Size = UDim2.new(1, -headerIconOffset, 1, 0)
			headerIcon.Position = UDim2.new(0, 0, 0.5, -math.floor(headerIconSize * 0.1))
			local width = math.clamp(contentWidth - wantedX - 21, 62, 84)
			tagRail.Position = UDim2.fromOffset(wantedX, 2)
			tagRail.Size = UDim2.fromOffset(width + 2, 24)
		end
	end
	title:GetPropertyChangedSignal("TextBounds"):Connect(updateHeaderTagLayout)
	informationHolder:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateHeaderTagLayout)
	task.defer(updateHeaderTagLayout)

	local tagRailLayout = Instance.new("UIListLayout")
	tagRailLayout.FillDirection = Enum.FillDirection.Horizontal
	tagRailLayout.Padding = UDim.new(0, 6)
	tagRailLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tagRailLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tagRailLayout.Parent = tagRail
	local tagRailPadding = Instance.new("UIPadding")
	tagRailPadding.PaddingLeft = UDim.new(0, 1)
	tagRailPadding.PaddingRight = UDim.new(0, 3)
	tagRailPadding.Parent = tagRail

	tagRail.InputChanged:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseWheel then return end
		local maxX = math.max(0, tagRail.AbsoluteCanvasSize.X - tagRail.AbsoluteWindowSize.X)
		tagRail.CanvasPosition = Vector2.new(
			math.clamp(tagRail.CanvasPosition.X - input.Position.Z * 34, 0, maxX),
			0
		)
	end)

	function WindowFunctions:Tag(TagSettings)
		TagSettings = TagSettings or {}
		local TagFunctions = {}
		local color = TagSettings.Color or accentColor

		local pill = Instance.new("TextButton")
		pill.Name = "Tag"
		pill.Text = ""
		pill.AutoButtonColor = false
		pill.AutomaticSize = Enum.AutomaticSize.X
		pill.BackgroundColor3 = color
		pill.BackgroundTransparency = TagSettings.BackgroundTransparency or 0.9
		pill.BorderSizePixel = 0
		pill.Size = UDim2.fromOffset(0, 21)
		pill.Parent = tagRail

		local corner = Instance.new("UICorner")
		corner.CornerRadius = TagSettings.CornerRadius or UDim.new(0, tonumber(TagSettings.Radius) or 4)
		corner.Parent = pill

		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = color
		stroke.Transparency = TagSettings.StrokeTransparency or 0.68
		stroke.Thickness = 1
		stroke.Parent = pill

		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 7)
		padding.PaddingRight = UDim.new(0, 7)
		padding.Parent = pill

		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.Padding = UDim.new(0, 4)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.Parent = pill

		local icon = Instance.new("ImageLabel")
		icon.Name = "Icon"
		icon.BackgroundTransparency = 1
		icon.Size = UDim2.fromOffset(11, 11)
		icon.ImageTransparency = 0.08
		icon.Visible = TagSettings.Icon ~= nil
		icon.Parent = pill
		if TagSettings.Icon then MacLib:ApplyIcon(icon, TagSettings.Icon, TagSettings.IconColor or color) end

		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.AutomaticSize = Enum.AutomaticSize.X
		title.BackgroundTransparency = 1
		title.FontFace = Font.new(assets.interFont, Enum.FontWeight.SemiBold, Enum.FontStyle.Normal)
		title.Size = UDim2.fromOffset(0, 14)
		title.Text = tostring(TagSettings.Title or "TAG")
		title.TextColor3 = Color3.fromRGB(245, 245, 245)
		title.TextSize = 10
		title.TextTransparency = 0.08
		title.Parent = pill

		pill.MouseEnter:Connect(function()
			Tween(pill, TweenInfo.new(0.16, Enum.EasingStyle.Sine), { BackgroundTransparency = 0.82 }):Play()
			Tween(stroke, TweenInfo.new(0.16, Enum.EasingStyle.Sine), { Transparency = 0.42 }):Play()
		end)
		pill.MouseLeave:Connect(function()
			Tween(pill, TweenInfo.new(0.16, Enum.EasingStyle.Sine), { BackgroundTransparency = TagSettings.BackgroundTransparency or 0.9 }):Play()
			Tween(stroke, TweenInfo.new(0.16, Enum.EasingStyle.Sine), { Transparency = TagSettings.StrokeTransparency or 0.68 }):Play()
		end)
		pill.MouseButton1Click:Connect(function()
			if TagSettings.Callback then task.spawn(TagSettings.Callback, TagFunctions) end
		end)

		function TagFunctions:SetTitle(value) title.Text = tostring(value or "") end
		function TagFunctions:SetIcon(value, iconColor)
			icon.Visible = value ~= nil and value ~= ""
			return MacLib:ApplyIcon(icon, value, iconColor or color)
		end
		function TagFunctions:SetColor(value)
			color = value
			pill.BackgroundColor3 = value
			stroke.Color = value
                        if TagSettings.Icon then icon.ImageColor3 = TagSettings.IconColor or Color3.fromRGB(255, 255, 255) end
		end
		function TagFunctions:SetVisible(value) pill.Visible = value == true end
		function TagFunctions:Destroy() pill:Destroy() end
		TagFunctions.Instance = pill
		return TagFunctions
	end

	for _, tagSettings in ipairs(Settings.Tags or {}) do
		WindowFunctions:Tag(tagSettings)
	end

	-- Optional floating mascot. Kept as a compatibility API for examples and
	-- older hub setups; it is never created unless AddMascot is called.
	function WindowFunctions:AddMascot(MascotSettings)
		MascotSettings = MascotSettings or {}
		local MascotFunctions = {}
		local mascot = Instance.new("ImageButton")
		mascot.Name = "MacLibMascot"
		mascot.AutoButtonColor = false
		mascot.BackgroundTransparency = 1
		mascot.AnchorPoint = Vector2.new(0.5, 0.5)
		mascot.Position = MascotSettings.Position or UDim2.new(1, -72, 1, -84)
		local size = tonumber(MascotSettings.Size) or 58
		mascot.Size = UDim2.fromOffset(size, size)
		mascot.ScaleType = Enum.ScaleType.Fit
		mascot.ZIndex = 245
		mascot.Parent = macLib
		MacLib:ApplyIcon(mascot, MascotSettings.Image or MascotSettings.Icon or "sparkles", MascotSettings.Color or Color3.fromRGB(255, 255, 255))

		local scale = Instance.new("UIScale")
		scale.Parent = mascot
		local basePosition = mascot.Position
		local bob = Tween(mascot, TweenInfo.new(1.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
			Position = basePosition + UDim2.fromOffset(0, -7),
		})
		if MascotSettings.Bobbing ~= false then bob:Play() end

		mascot.MouseEnter:Connect(function()
			Tween(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.08 }):Play()
		end)
		mascot.MouseLeave:Connect(function()
			Tween(scale, TweenInfo.new(0.15, Enum.EasingStyle.Sine), { Scale = 1 }):Play()
		end)
		mascot.MouseButton1Click:Connect(function()
			playUISound("Click", 1.12, 0.17, 0.04)
			if MascotSettings.Callback then task.spawn(MascotSettings.Callback, MascotFunctions) end
		end)

		local draggingMascot, dragStart, startPosition
		mascot.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				draggingMascot = true
				dragStart = input.Position
				startPosition = mascot.Position
			end
		end)
		mascot.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				draggingMascot = false
			end
		end)
		UserInputService.InputChanged:Connect(function(input)
			if draggingMascot and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				local delta = input.Position - dragStart
				mascot.Position = startPosition + UDim2.fromOffset(delta.X, delta.Y)
			end
		end)

		function MascotFunctions:SetImage(value, color)
			return MacLib:ApplyIcon(mascot, value, color or Color3.fromRGB(255, 255, 255))
		end
		function MascotFunctions:SetVisible(value) mascot.Visible = value == true end
		function MascotFunctions:SetPosition(value)
			bob:Cancel()
			mascot.Position = value
			basePosition = value
		end
		function MascotFunctions:Destroy()
			bob:Cancel()
			mascot:Destroy()
		end
		MascotFunctions.Instance = mascot
		return MascotFunctions
	end

	local userInfoUIPadding = Instance.new("UIPadding")
	userInfoUIPadding.Name = "UserInfoUIPadding"
	userInfoUIPadding.PaddingLeft = UDim.new(0, 10)
	userInfoUIPadding.PaddingRight = UDim.new(0, 10)
	userInfoUIPadding.Parent = userInfo

	userInfo.Parent = sidebarGroup

	-- animated divider separating the tab list from the user info
	local sidebarDivider = Instance.new("Frame")
	sidebarDivider.Name = "SidebarDivider"
	sidebarDivider.AnchorPoint = Vector2.new(0.5, 1)
	sidebarDivider.BackgroundTransparency = 1
	sidebarDivider.BorderSizePixel = 0
	sidebarDivider.Position = UDim2.new(0.5, 0, 1, -107)
	sidebarDivider.Size = UDim2.new(1, -20, 0, 2)
	sidebarDivider.Parent = sidebarGroup

	buildAnimatedDividerLine(sidebarDivider)

	local sidebarGroupUIPadding = Instance.new("UIPadding")
	sidebarGroupUIPadding.Name = "SidebarGroupUIPadding"
	sidebarGroupUIPadding.PaddingLeft = UDim.new(0, 10)
	sidebarGroupUIPadding.PaddingRight = UDim.new(0, 10)
	sidebarGroupUIPadding.PaddingTop = UDim.new(0, 31)
	sidebarGroupUIPadding.Parent = sidebarGroup

	local tabSwitchers = Instance.new("Frame")
	tabSwitchers.Name = "TabSwitchers"
	tabSwitchers.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	tabSwitchers.BackgroundTransparency = 1
	tabSwitchers.BorderColor3 = Color3.fromRGB(0, 0, 0)
	tabSwitchers.BorderSizePixel = 0
	tabSwitchers.Size = UDim2.new(1, 0, 1, -107)

	local tabSwitchersScrollingFrame = Instance.new("ScrollingFrame")
	tabSwitchersScrollingFrame.Name = "TabSwitchersScrollingFrame"
	tabSwitchersScrollingFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	tabSwitchersScrollingFrame.BottomImage = ""
	tabSwitchersScrollingFrame.CanvasSize = UDim2.new()
	tabSwitchersScrollingFrame.ScrollBarImageTransparency = 0.8
	tabSwitchersScrollingFrame.ScrollBarThickness = 1
	tabSwitchersScrollingFrame.TopImage = ""
	tabSwitchersScrollingFrame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	tabSwitchersScrollingFrame.BackgroundTransparency = 1
	tabSwitchersScrollingFrame.BorderColor3 = Color3.fromRGB(0, 0, 0)
	tabSwitchersScrollingFrame.BorderSizePixel = 0
	tabSwitchersScrollingFrame.Size = UDim2.fromScale(1, 1)

	local tabSwitchersScrollingFrameUIListLayout = Instance.new("UIListLayout")
	tabSwitchersScrollingFrameUIListLayout.Name = "TabSwitchersScrollingFrameUIListLayout"
	tabSwitchersScrollingFrameUIListLayout.Padding = UDim.new(0, 17)
	tabSwitchersScrollingFrameUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabSwitchersScrollingFrameUIListLayout.Parent = tabSwitchersScrollingFrame

	local tabSwitchersScrollingFrameUIPadding = Instance.new("UIPadding")
	tabSwitchersScrollingFrameUIPadding.Name = "TabSwitchersScrollingFrameUIPadding"
	tabSwitchersScrollingFrameUIPadding.PaddingTop = UDim.new(0, 2)
	tabSwitchersScrollingFrameUIPadding.Parent = tabSwitchersScrollingFrame

	tabSwitchersScrollingFrame.Parent = tabSwitchers

	tabSwitchers.Parent = sidebarGroup

	sidebarGroup.Parent = sidebar

	sidebar.Parent = base

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.AnchorPoint = Vector2.new(1, 0)
	content.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	content.BackgroundTransparency = 1
	content.BorderColor3 = Color3.fromRGB(0, 0, 0)
	content.BorderSizePixel = 0
	content.Position = UDim2.fromScale(1, 4.69e-08)
	content.Size = UDim2.fromScale(0.675, 1)

	local topbar = Instance.new("Frame")
	topbar.Name = "Topbar"
	topbar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	topbar.BackgroundTransparency = 1
	topbar.BorderColor3 = Color3.fromRGB(0, 0, 0)
	topbar.BorderSizePixel = 0
	topbar.Size = UDim2.new(1, 0, 0, 63)

	local divider4 = Instance.new("Frame")
	divider4.Name = "Divider"
	divider4.AnchorPoint = Vector2.new(0, 1)
	divider4.BackgroundTransparency = 1
	divider4.BorderColor3 = Color3.fromRGB(0, 0, 0)
	divider4.BorderSizePixel = 0
	divider4.Position = UDim2.fromScale(0, 1)
	divider4.Size = UDim2.new(1, 0, 0, 2)
	divider4.Parent = topbar
	buildAnimatedDividerLine(divider4)

	local elements = Instance.new("Frame")
	elements.Name = "Elements"
	elements.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	elements.BackgroundTransparency = 1
	elements.BorderColor3 = Color3.fromRGB(0, 0, 0)
	elements.BorderSizePixel = 0
	elements.Size = UDim2.fromScale(1, 1)

	local uIPadding2 = Instance.new("UIPadding")
	uIPadding2.Name = "UIPadding"
	uIPadding2.PaddingLeft = UDim.new(0, 20)
	uIPadding2.PaddingRight = UDim.new(0, 20)
	uIPadding2.Parent = elements

	local dragging_ = false
	local dragInput
	local dragStart
	local startPos

	local function update(input)
		local delta = input.Position - dragStart
		local newOffX = startPos.X.Offset + delta.X
		local newOffY = startPos.Y.Offset + delta.Y

		-- QoL: clamp so the window can never be dragged off-screen
		local camera = workspace.CurrentCamera
		if camera then
			local viewport = camera.ViewportSize
			local absSize = base.AbsoluteSize
			local halfW, halfH = absSize.X / 2, absSize.Y / 2
			if absSize.X <= viewport.X then
				local centerX = viewport.X * startPos.X.Scale + newOffX
				newOffX = math.clamp(centerX, halfW, viewport.X - halfW) - viewport.X * startPos.X.Scale
			end
			if absSize.Y <= viewport.Y then
				local centerY = viewport.Y * startPos.Y.Scale + newOffY
				newOffY = math.clamp(centerY, halfH, viewport.Y - halfH) - viewport.Y * startPos.Y.Scale
			end
		end

		base.Position = UDim2.new(startPos.X.Scale, newOffX, startPos.Y.Scale, newOffY)
	end

	local function onDragStart(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging_ = true
			dragStart = input.Position
			startPos = base.Position

			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging_ = false
				end
			end)
		end
	end

	local function onDragUpdate(input)
		if dragging_ and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			dragInput = input
		end
	end

	if not Settings.DragStyle or Settings.DragStyle == 1 then
		topbar.Active = true

		topbar.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				onDragStart(input)
			end
		end)

		UserInputService.InputChanged:Connect(onDragUpdate)

		UserInputService.InputChanged:Connect(function(input)
			if input == dragInput and dragging_ then
				update(input)
			end
		end)

		topbar.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging_ = false
			end
		end)
	elseif Settings.DragStyle == 2 then
		base.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				onDragStart(input)
			end
		end)

		base.InputChanged:Connect(onDragUpdate)

		UserInputService.InputChanged:Connect(function(input)
			if input == dragInput and dragging_ then
				update(input)
			end
		end)

		base.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging_ = false
			end
		end)
	end

	local currentTab = Instance.new("TextLabel")
	currentTab.Name = "CurrentTab"
	currentTab.FontFace = Font.new(
		assets.interFont,
		Enum.FontWeight.SemiBold,
		Enum.FontStyle.Normal
	)
	currentTab.RichText = true
	currentTab.Text = "Tab"
	currentTab.RichText = true
	currentTab.TextColor3 = Color3.fromRGB(255, 255, 255)
	currentTab.TextSize = 15
	currentTab.TextTransparency = 0.5
	currentTab.TextTruncate = Enum.TextTruncate.SplitWord
	currentTab.TextXAlignment = Enum.TextXAlignment.Left
	currentTab.TextYAlignment = Enum.TextYAlignment.Top
	currentTab.AnchorPoint = Vector2.new(0, 0.5)
	currentTab.AutomaticSize = Enum.AutomaticSize.Y
	currentTab.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	currentTab.BackgroundTransparency = 1
	currentTab.BorderColor3 = Color3.fromRGB(0, 0, 0)
	currentTab.BorderSizePixel = 0
	currentTab.Position = UDim2.fromScale(0, 0.5)
	currentTab.Size = UDim2.new(1, -240, 0, 0)
	currentTab.Parent = elements

	elements.Parent = topbar

	topbar.Parent = content

	content.Parent = base

	--// Global header search
	local function flashHighlight(inst)
		if not inst then return end
		local existing = inst:FindFirstChild("SearchHighlight")
		if existing then existing:Destroy() end

		local glow = Instance.new("UIStroke")
		glow.Name = "SearchHighlight"
		glow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		glow.Color = accentColor
		glow.Thickness = 0
		glow.Transparency = 0
		glow.Parent = inst

		-- pop in with a subtle overshoot
		Tween(glow, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Thickness = 2 }):Play()

		task.spawn(function()
			for _ = 1, 2 do
				Tween(glow, TweenInfo.new(0.32, Enum.EasingStyle.Sine), { Transparency = 0.6 }):Play()
				task.wait(0.32)
				if not glow.Parent then return end
				Tween(glow, TweenInfo.new(0.32, Enum.EasingStyle.Sine), { Transparency = 0 }):Play()
				task.wait(0.32)
				if not glow.Parent then return end
			end
			local fade = Tween(glow, TweenInfo.new(0.4, Enum.EasingStyle.Sine), { Transparency = 1, Thickness = 0 })
			fade.Completed:Connect(function()
				glow:Destroy()
			end)
			fade:Play()
		end)
	end

	local searchBar = Instance.new("Frame")
	searchBar.Name = "SearchBar"
	searchBar.Active = true
	searchBar.AnchorPoint = Vector2.new(1, 0.5)
	searchBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	searchBar.BackgroundTransparency = 0.95
	searchBar.BorderSizePixel = 0
	searchBar.Position = UDim2.fromScale(1, 0.5)
	searchBar.Size = UDim2.fromOffset(210, 30)
	searchBar.Parent = elements

	local searchBarCorner = Instance.new("UICorner")
	searchBarCorner.CornerRadius = UDim.new(0, 4)
	searchBarCorner.Parent = searchBar

	local searchBarStroke = Instance.new("UIStroke")
	searchBarStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	searchBarStroke.Color = Color3.fromRGB(255, 255, 255)
	searchBarStroke.Transparency = 0.9
	searchBarStroke.Parent = searchBar

	local searchBarIcon = Instance.new("ImageLabel")
	searchBarIcon.Name = "SearchBarIcon"
	searchBarIcon.Image = assets.searchIcon
	searchBarIcon.ImageColor3 = Color3.fromRGB(180, 180, 180)
	searchBarIcon.AnchorPoint = Vector2.new(0, 0.5)
	searchBarIcon.BackgroundTransparency = 1
	searchBarIcon.BorderSizePixel = 0
	searchBarIcon.Position = UDim2.new(0, 10, 0.5, 0)
	searchBarIcon.Size = UDim2.fromOffset(12, 12)
	searchBarIcon.Parent = searchBar

	local searchInput = Instance.new("TextBox")
	searchInput.Name = "SearchInput"
	searchInput.CursorPosition = -1
	searchInput.FontFace = Font.new(assets.interFont, Enum.FontWeight.Medium, Enum.FontStyle.Normal)
	searchInput.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
	searchInput.PlaceholderText = "Search..."
	searchInput.Text = ""
	searchInput.TextColor3 = Color3.fromRGB(220, 220, 220)
	searchInput.TextSize = 13
	searchInput.TextXAlignment = Enum.TextXAlignment.Left
	searchInput.BackgroundTransparency = 1
	searchInput.BorderSizePixel = 0
	searchInput.Position = UDim2.new(0, 30, 0, 0)
	searchInput.Size = UDim2.new(1, -56, 1, 0)
	searchInput.Parent = searchBar

	-- QOL: clear (✕) button that only appears while the search box has text
	local searchClear = Instance.new("TextButton")
	searchClear.Name = "SearchClear"
	searchClear.FontFace = Font.new(assets.interFont, Enum.FontWeight.Medium, Enum.FontStyle.Normal)
	searchClear.Text = "✕"
	searchClear.TextColor3 = Color3.fromRGB(200, 200, 200)
	searchClear.TextSize = 12
	searchClear.TextTransparency = 0.35
	searchClear.AutoButtonColor = false
	searchClear.AnchorPoint = Vector2.new(1, 0.5)
	searchClear.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	searchClear.BackgroundTransparency = 1
	searchClear.BorderSizePixel = 0
	searchClear.Position = UDim2.new(1, -8, 0.5, 0)
	searchClear.Size = UDim2.fromOffset(16, 16)
	searchClear.Visible = false
	searchClear.Parent = searchBar

	local searchClearCorner = Instance.new("UICorner")
	searchClearCorner.CornerRadius = UDim.new(1, 0)
	searchClearCorner.Parent = searchClear

	searchClear.MouseEnter:Connect(function()
		Tween(searchClear, TweenInfo.new(0.15, Enum.EasingStyle.Sine), {
			TextTransparency = 0, BackgroundTransparency = 0.9
		}):Play()
	end)
	searchClear.MouseLeave:Connect(function()
		Tween(searchClear, TweenInfo.new(0.15, Enum.EasingStyle.Sine), {
			TextTransparency = 0.35, BackgroundTransparency = 1
		}):Play()
	end)
	searchClear.MouseButton1Click:Connect(function()
		searchInput.Text = ""
		searchInput:CaptureFocus()
	end)
	searchInput:GetPropertyChangedSignal("Text"):Connect(function()
		searchClear.Visible = searchInput.Text ~= ""
	end)

	local resultsPanel = Instance.new("Frame")
	resultsPanel.Name = "SearchResults"
	resultsPanel.AnchorPoint = Vector2.new(1, 0)
	resultsPanel.AutomaticSize = Enum.AutomaticSize.Y
	resultsPanel.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	resultsPanel.BorderSizePixel = 0
	resultsPanel.Position = UDim2.new(1, -20, 0, 60)
	resultsPanel.Size = UDim2.fromOffset(280, 0)
	resultsPanel.Visible = false
	resultsPanel.ZIndex = 5
	resultsPanel.Parent = content

	local resultsPanelCorner = Instance.new("UICorner")
	resultsPanelCorner.CornerRadius = UDim.new(0, 4)
	resultsPanelCorner.Parent = resultsPanel

	local resultsPanelStroke = Instance.new("UIStroke")
	resultsPanelStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	resultsPanelStroke.Color = Color3.fromRGB(255, 255, 255)
	resultsPanelStroke.Transparency = 0.9
	resultsPanelStroke.Parent = resultsPanel

	local resultsPanelLayout = Instance.new("UIListLayout")
	resultsPanelLayout.Padding = UDim.new(0, 2)
	resultsPanelLayout.SortOrder = Enum.SortOrder.LayoutOrder
	resultsPanelLayout.Parent = resultsPanel

	local resultsPanelPadding = Instance.new("UIPadding")
	resultsPanelPadding.PaddingTop = UDim.new(0, 6)
	resultsPanelPadding.PaddingBottom = UDim.new(0, 6)
	resultsPanelPadding.PaddingLeft = UDim.new(0, 6)
	resultsPanelPadding.PaddingRight = UDim.new(0, 6)
	resultsPanelPadding.Parent = resultsPanel

	local function navigateTo(entry)
		resultsPanel.Visible = false
		searchInput.Text = ""
		task.spawn(function()
			if entry.Select then entry.Select() end
			task.wait()
			local scroller, inst = entry.Scroller, entry.Instance
			if scroller and inst and inst.Parent then
				local targetY = (inst.AbsolutePosition.Y - scroller.AbsolutePosition.Y) + scroller.CanvasPosition.Y - 20
				scroller.CanvasPosition = Vector2.new(0, math.max(0, targetY))
			end
			flashHighlight(inst)
		end)
	end

	local function renderResults()
		for _, child in ipairs(resultsPanel:GetChildren()) do
			if child:IsA("TextButton") then child:Destroy() end
		end

		local term = searchInput.Text:lower()
		if term == "" then
			resultsPanel.Visible = false
			return
		end

		local matches = {}
		for _, entry in ipairs(searchRegistry) do
			if entry.Name and string.find(entry.Name:lower(), term, 1, true) then
				table.insert(matches, entry)
				if #matches >= 6 then break end
			end
		end

		if #matches == 0 then
			resultsPanel.Visible = false
			return
		end

		for index, entry in ipairs(matches) do
			local result = Instance.new("TextButton")
			result.Name = "Result"
			result.AutoButtonColor = false
			result.Text = ""
			result.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			result.BackgroundTransparency = 1
			result.BorderSizePixel = 0
			result.LayoutOrder = index
			result.Size = UDim2.new(1, 0, 0, 36)
			result.ZIndex = 6
			result.Parent = resultsPanel

			local resultCorner = Instance.new("UICorner")
			resultCorner.CornerRadius = UDim.new(0, 3)
			resultCorner.Parent = result

			local resultName = Instance.new("TextLabel")
			resultName.FontFace = Font.new(assets.interFont, Enum.FontWeight.Medium, Enum.FontStyle.Normal)
			resultName.Text = entry.Name
			resultName.TextColor3 = Color3.fromRGB(230, 230, 230)
			resultName.TextSize = 13
			resultName.TextXAlignment = Enum.TextXAlignment.Left
			resultName.TextTruncate = Enum.TextTruncate.AtEnd
			resultName.BackgroundTransparency = 1
			resultName.Position = UDim2.new(0, 10, 0, 4)
			resultName.Size = UDim2.new(1, -20, 0, 16)
			resultName.ZIndex = 6
			resultName.Parent = result

			local resultMeta = Instance.new("TextLabel")
			resultMeta.FontFace = Font.new(assets.interFont, Enum.FontWeight.Medium, Enum.FontStyle.Normal)
			resultMeta.Text = entry.Type .. "  •  " .. (entry.TabName or "")
			resultMeta.TextColor3 = Color3.fromRGB(150, 150, 150)
			resultMeta.TextSize = 11
			resultMeta.TextXAlignment = Enum.TextXAlignment.Left
			resultMeta.TextTruncate = Enum.TextTruncate.AtEnd
			resultMeta.BackgroundTransparency = 1
			resultMeta.Position = UDim2.new(0, 10, 0, 19)
			resultMeta.Size = UDim2.new(1, -20, 0, 13)
			resultMeta.ZIndex = 6
			resultMeta.Parent = result

			result.MouseEnter:Connect(function()
				Tween(result, TweenInfo.new(0.15, Enum.EasingStyle.Sine), { BackgroundTransparency = 0.92 }):Play()
			end)
			result.MouseLeave:Connect(function()
				Tween(result, TweenInfo.new(0.15, Enum.EasingStyle.Sine), { BackgroundTransparency = 1 }):Play()
			end)
			result.MouseButton1Click:Connect(function()
				navigateTo(entry)
			end)
		end

		resultsPanel.Visible = true
	end

	searchInput:GetPropertyChangedSignal("Text"):Connect(renderResults)
	searchInput.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			local term = searchInput.Text:lower()
			if term ~= "" then
				for _, entry in ipairs(searchRegistry) do
					if entry.Name and string.find(entry.Name:lower(), term, 1, true) then
						navigateTo(entry)
						break
					end
				end
			end
		end
	end)

	local globalSettings = Instance.new("Frame")
	globalSettings.Name = "GlobalSettings"
	globalSettings.AutomaticSize = Enum.AutomaticSize.XY
	globalSettings.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
	globalSettings.BorderColor3 = Color3.fromRGB(0, 0, 0)
	globalSettings.BorderSizePixel = 0
	globalSettings.Position = UDim2.fromScale(0.298, 0.104)

	local globalSettingsUIStroke = Instance.new("UIStroke")
	globalSettingsUIStroke.Name = "GlobalSettingsUIStroke"
	globalSettingsUIStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	globalSettingsUIStroke.Color = Color3.fromRGB(255, 255, 255)
	globalSettingsUIStroke.Transparency = 0.9
	globalSettingsUIStroke.Parent = globalSettings

	local globalSettingsUICorner = Instance.new("UICorner")
	globalSettingsUICorner.Name = "GlobalSettingsUICorner"
	globalSettingsUICorner.CornerRadius = UDim.new(0, 4)
	globalSettingsUICorner.Parent = globalSettings

	local globalSettingsUIPadding = Instance.new("UIPadding")
	globalSettingsUIPadding.Name = "GlobalSettingsUIPadding"
	globalSettingsUIPadding.PaddingBottom = UDim.new(0, 10)
	globalSettingsUIPadding.PaddingTop = UDim.new(0, 10)
	globalSettingsUIPadding.Parent = globalSettings

	local globalSettingsUIListLayout = Instance.new("UIListLayout")
	globalSettingsUIListLayout.Name = "GlobalSettingsUIListLayout"
	globalSettingsUIListLayout.Padding = UDim.new(0, 5)
	globalSettingsUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	globalSettingsUIListLayout.Parent = globalSettings

	local globalSettingsUIScale = Instance.new("UIScale")
	globalSettingsUIScale.Name = "GlobalSettingsUIScale"
	globalSettingsUIScale.Scale = 1e-07
	globalSettingsUIScale.Parent = globalSettings
	globalSettings.Parent = base
	base.Parent = macLib

	-- Compact resize grip with a larger invisible touch target.
	local resizeEnabled = Settings.Resizable ~= false
	local resizeMin = typeof(Settings.MinSize) == "Vector2" and Settings.MinSize or Vector2.new(520, 360)
	local resizeMax = typeof(Settings.MaxSize) == "Vector2" and Settings.MaxSize or Vector2.new(1200, 820)
	local resizeHandle = Instance.new("TextButton")
	resizeHandle.Name = "ResizeHandle"
	resizeHandle.Text = ""
	resizeHandle.AutoButtonColor = false
	resizeHandle.BackgroundTransparency = 1
	resizeHandle.AnchorPoint = Vector2.new(1, 1)
	resizeHandle.Position = UDim2.new(1, -4, 1, -4)
	resizeHandle.Size = UDim2.fromOffset(48, 24)
	resizeHandle.ZIndex = 250
	resizeHandle.Visible = resizeEnabled
	resizeHandle.Parent = base

	local resizeBar = Instance.new("Frame")
	resizeBar.Name = "Bar"
	resizeBar.AnchorPoint = Vector2.new(1, 1)
	resizeBar.Position = UDim2.new(1, -3, 1, -3)
	resizeBar.Size = UDim2.fromOffset(28, 3)
	resizeBar.BackgroundColor3 = Color3.fromRGB(245, 246, 249)
	resizeBar.BackgroundTransparency = 0.18
	resizeBar.BorderSizePixel = 0
	resizeBar.ZIndex = 251
	resizeBar.Parent = resizeHandle
	local resizeBarCorner = Instance.new("UICorner")
	resizeBarCorner.CornerRadius = UDim.new(1, 0)
	resizeBarCorner.Parent = resizeBar

	local resizing = false
	local resizeInput
	local resizeStart
	local resizeStartSize
	resizeHandle.InputBegan:Connect(function(input)
		if not resizeEnabled then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			resizing = true
			resizeInput = input
			resizeStart = input.Position
			resizeStartSize = base.AbsoluteSize
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then resizing = false end
			end)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not resizing then return end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then return end
		if resizeInput and resizeInput.UserInputType == Enum.UserInputType.Touch and input ~= resizeInput then return end
		local delta = input.Position - resizeStart
		local width = math.clamp(resizeStartSize.X + delta.X, resizeMin.X, resizeMax.X)
		local height = math.clamp(resizeStartSize.Y + delta.Y, resizeMin.Y, resizeMax.Y)
		base.Size = UDim2.fromOffset(width, height)
	end)

	-- Shared hover tooltip (one per window). Parented to the ScreenGui (which ignores
	-- the Gui inset) so it lives in raw screen space and the window's UIScale never
	-- distorts it. Any control given a `Tooltip = "..."` setting shows it on hover.
	local tooltip = Instance.new("TextLabel")
	tooltip.Name = "Tooltip"
	tooltip.FontFace = Font.new(assets.interFont, Enum.FontWeight.Medium, Enum.FontStyle.Normal)
	tooltip.Text = ""
	tooltip.TextColor3 = Color3.fromRGB(235, 235, 235)
	tooltip.TextSize = 12
	tooltip.AutomaticSize = Enum.AutomaticSize.Y
	tooltip.BackgroundColor3 = Color3.fromRGB(20, 21, 25)
	tooltip.BorderSizePixel = 0
	tooltip.AnchorPoint = Vector2.new(0.5, 1)
	tooltip.Size = UDim2.fromOffset(270, 0)
	tooltip.TextWrapped = true
	tooltip.TextXAlignment = Enum.TextXAlignment.Left
	tooltip.Visible = false
	tooltip.ZIndex = 10000
	tooltip.Parent = macLib

	local tooltipCorner = Instance.new("UICorner")
	tooltipCorner.CornerRadius = UDim.new(0, 6)
	tooltipCorner.Parent = tooltip

	local tooltipStroke = Instance.new("UIStroke")
	tooltipStroke.Color = Color3.fromRGB(210, 216, 228)
	tooltipStroke.Transparency = 0.82
	tooltipStroke.Parent = tooltip

	local tooltipScale = Instance.new("UIScale")
	tooltipScale.Scale = 1
	tooltipScale.Parent = tooltip

	local tooltipPad = Instance.new("UIPadding")
	tooltipPad.PaddingTop = UDim.new(0, 5)
	tooltipPad.PaddingBottom = UDim.new(0, 5)
	tooltipPad.PaddingLeft = UDim.new(0, 9)
	tooltipPad.PaddingRight = UDim.new(0, 9)
	tooltipPad.Parent = tooltip

	local tooltipTarget
	local tooltipPositionConnection
	local function placeTooltip(inputPosition)
		if not tooltipTarget or not tooltipTarget.Parent then return end
		local camera = workspace.CurrentCamera
		local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
		local point = inputPosition or UserInputService:GetMouseLocation()
		local width = 270
		local x = math.clamp(point.X + 14, 8, math.max(8, viewport.X - width - 8))
		local estimatedHeight = math.max(34, tooltip.AbsoluteSize.Y)
		local y = point.Y + 18
		if y + estimatedHeight > viewport.Y - 8 then y = point.Y - estimatedHeight - 12 end
		tooltip.AnchorPoint = Vector2.zero
		tooltip.Position = UDim2.fromOffset(x, math.max(8, y))
	end

	local function hideTooltip(target)
		if target and tooltipTarget ~= target then return end
		tooltipTarget = nil
		tooltip.Visible = false
	end

	local function attachTooltip(target, text)
		if type(text) ~= "string" or text == "" then return end
		target.MouseEnter:Connect(function()
			tooltipTarget = target
			tooltip.Text = text
			tooltip.Visible = true
			placeTooltip()
			tooltipScale.Scale = 0.94
			tooltip.TextTransparency = 1
			tooltip.BackgroundTransparency = 1
			tooltipStroke.Transparency = 1
			Tween(tooltip, TweenInfo.new(0.14, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				TextTransparency = 0, BackgroundTransparency = 0.14
			}):Play()
			Tween(tooltipStroke, TweenInfo.new(0.14, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Transparency = 0.82 }):Play()
			Tween(tooltipScale, TweenInfo.new(0.14, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end)
		target.MouseLeave:Connect(function()
			hideTooltip(target)
		end)
	end

	tooltipPositionConnection = UserInputService.InputChanged:Connect(function(input)
		if tooltipTarget and input.UserInputType == Enum.UserInputType.MouseMovement then
			placeTooltip(input.Position)
		end
	end)

	function WindowFunctions:UpdateTitle(NewTitle)
		title.Text = NewTitle
	end

	function WindowFunctions:UpdateSubtitle(NewSubtitle)
		subtitle.Text = NewSubtitle
	end

	local hovering
	local toggled = globalSettingsUIScale.Scale == 1 and true or false
	local function toggle()
		if not toggled then
			local intween = Tween(globalSettingsUIScale, TweenInfo.new(0.2, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out), {
				Scale = 1
			})
			intween:Play()
			intween.Completed:Wait()
			toggled = true
		elseif toggled then
			local outtween = Tween(globalSettingsUIScale, TweenInfo.new(0.2, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out), {
				Scale = 0
			})
			outtween:Play()
			outtween.Completed:Wait()
			toggled = false
		end
	end
	globalSettingsButton.MouseButton1Click:Connect(function()
		if not hasGlobalSetting then return end
		toggle()
	end)
	globalSettings.MouseEnter:Connect(function()
		hovering = true
	end)
	globalSettings.MouseLeave:Connect(function()
		hovering = false
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 and toggled and not hovering then
			toggle()
		end
	end)

	local BlurTarget = base

	local HS = game:GetService('HttpService')
	local camera = workspace.CurrentCamera
	local MTREL = "Glass"
	local binds = {}
	local wedgeguid = HS:GenerateGUID(true)

	local DepthOfField

	for _,v in pairs(game:GetService("Lighting"):GetChildren()) do
		if not v:IsA("DepthOfFieldEffect") and v:HasTag(".") then
			DepthOfField = Instance.new('DepthOfFieldEffect', game:GetService('Lighting'))
			DepthOfField.FarIntensity = 0
			DepthOfField.FocusDistance = 51.6
			DepthOfField.InFocusRadius = 50
			DepthOfField.NearIntensity = 1
			DepthOfField.Name = HS:GenerateGUID(true)
			DepthOfField:AddTag(".")
		elseif v:IsA("DepthOfFieldEffect") and v:HasTag(".") then
			DepthOfField = v
		end
	end

	if not DepthOfField then
		DepthOfField = Instance.new('DepthOfFieldEffect', game:GetService('Lighting'))
		DepthOfField.FarIntensity = 0
		DepthOfField.FocusDistance = 51.6
		DepthOfField.InFocusRadius = 50
		DepthOfField.NearIntensity = 1
		DepthOfField.Name = HS:GenerateGUID(true)
		DepthOfField:AddTag(".")
	end

	local frame = Instance.new('Frame')
	frame.Parent = BlurTarget
	frame.Size = UDim2.new(0.97, 0, 0.97, 0)
	frame.Position = UDim2.new(0.5, 0, 0.5, 0)
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.BackgroundTransparency = 1
	frame.Name = HS:GenerateGUID(true)

	do
		local function IsNotNaN(x)
			return x == x
		end
		local continue = IsNotNaN(camera:ScreenPointToRay(0,0).Origin.x)
		while not continue do
			RunService.RenderStepped:wait()
			continue = IsNotNaN(camera:ScreenPointToRay(0,0).Origin.x)
		end
	end

	local DrawQuad; do
		local acos, max, pi, sqrt = math.acos, math.max, math.pi, math.sqrt
		local sz = 0.2

		local function DrawTriangle(v1, v2, v3, p0, p1)
			local s1 = (v1 - v2).magnitude
			local s2 = (v2 - v3).magnitude
			local s3 = (v3 - v1).magnitude
			local smax = max(s1, s2, s3)
			local A, B, C
			if s1 == smax then
				A, B, C = v1, v2, v3
			elseif s2 == smax then
				A, B, C = v2, v3, v1
			elseif s3 == smax then
				A, B, C = v3, v1, v2
			end

			local para = ( (B-A).x*(C-A).x + (B-A).y*(C-A).y + (B-A).z*(C-A).z ) / (A-B).magnitude
			local perp = sqrt((C-A).magnitude^2 - para*para)
			local dif_para = (A - B).magnitude - para

			local st = CFrame.new(B, A)
			local za = CFrame.Angles(pi/2,0,0)

			local cf0 = st

			local Top_Look = (cf0 * za).lookVector
			local Mid_Point = A + CFrame.new(A, B).lookVector * para
			local Needed_Look = CFrame.new(Mid_Point, C).lookVector
			local dot = Top_Look.x*Needed_Look.x + Top_Look.y*Needed_Look.y + Top_Look.z*Needed_Look.z

			local ac = CFrame.Angles(0, 0, acos(dot))

			cf0 = cf0 * ac
			if ((cf0 * za).lookVector - Needed_Look).magnitude > 0.01 then
				cf0 = cf0 * CFrame.Angles(0, 0, -2*acos(dot))
			end
			cf0 = cf0 * CFrame.new(0, perp/2, -(dif_para + para/2))

			local cf1 = st * ac * CFrame.Angles(0, pi, 0)
			if ((cf1 * za).lookVector - Needed_Look).magnitude > 0.01 then
				cf1 = cf1 * CFrame.Angles(0, 0, 2*acos(dot))
			end
			cf1 = cf1 * CFrame.new(0, perp/2, dif_para/2)

			if not p0 then
				p0 = Instance.new('Part')
				p0.FormFactor = 'Custom'
				p0.TopSurface = 0
				p0.BottomSurface = 0
				p0.Anchored = true
				p0.CanCollide = false
				p0.CastShadow = false
				p0.Material = MTREL
				p0.Size = Vector3.new(sz, sz, sz)
				p0.Name = HS:GenerateGUID(true)
				local mesh = Instance.new('SpecialMesh', p0)
				mesh.MeshType = 2
				mesh.Name = wedgeguid
			end
			p0[wedgeguid].Scale = Vector3.new(0, perp/sz, para/sz)
			p0.CFrame = cf0

			if not p1 then
				p1 = p0:clone()
			end
			p1[wedgeguid].Scale = Vector3.new(0, perp/sz, dif_para/sz)
			p1.CFrame = cf1

			return p0, p1
		end

		function DrawQuad(v1, v2, v3, v4, parts)
			parts[1], parts[2] = DrawTriangle(v1, v2, v3, parts[1], parts[2])
			parts[3], parts[4] = DrawTriangle(v3, v2, v4, parts[3], parts[4])
		end
	end

	if binds[frame] then
		return binds[frame].parts
	end

	local parts = {}

	local parents = {}
	do
		local function add(child)
			if child:IsA'GuiObject' then
				parents[#parents + 1] = child
				add(child.Parent)
			end
		end
		add(frame)
	end

	local function IsVisible(instance)
		while instance do
			if instance:IsA("GuiObject") then
				if not instance.Visible then
					return false
				end
			elseif instance:IsA("ScreenGui") then
				if not instance.Enabled then
					return false
				end
				break
			end
			instance = instance.Parent
		end
		return true
	end

	local function UpdateOrientation(fetchProps)
		if not IsVisible(frame) or not acrylicBlur then
			for _, pt in pairs(parts) do
				pt.Parent = nil
				DepthOfField.Enabled = false
			end
			return
		end
		DepthOfField.Enabled = true
		local properties = {
			Transparency = 0.98;
			BrickColor = BrickColor.new('Institutional white');
		}
		local zIndex = 1 - 0.05*frame.ZIndex

		local tl, br = frame.AbsolutePosition, frame.AbsolutePosition + frame.AbsoluteSize
		local tr, bl = Vector2.new(br.x, tl.y), Vector2.new(tl.x, br.y)
		do
			local rot = 0;
			for _, v in ipairs(parents) do
				rot = rot + v.Rotation
			end
			if rot ~= 0 and rot%180 ~= 0 then
				local mid = tl:lerp(br, 0.5)
				local s, c = math.sin(math.rad(rot)), math.cos(math.rad(rot))
				local vec = tl
				tl = Vector2.new(c*(tl.x - mid.x) - s*(tl.y - mid.y), s*(tl.x - mid.x) + c*(tl.y - mid.y)) + mid
				tr = Vector2.new(c*(tr.x - mid.x) - s*(tr.y - mid.y), s*(tr.x - mid.x) + c*(tr.y - mid.y)) + mid
				bl = Vector2.new(c*(bl.x - mid.x) - s*(bl.y - mid.y), s*(bl.x - mid.x) + c*(bl.y - mid.y)) + mid
				br = Vector2.new(c*(br.x - mid.x) - s*(br.y - mid.y), s*(br.x - mid.x) + c*(br.y - mid.y)) + mid
			end
		end
		DrawQuad(
			camera:ScreenPointToRay(tl.x, tl.y, zIndex).Origin, 
			camera:ScreenPointToRay(tr.x, tr.y, zIndex).Origin, 
			camera:ScreenPointToRay(bl.x, bl.y, zIndex).Origin, 
			camera:ScreenPointToRay(br.x, br.y, zIndex).Origin, 
			parts
		)
		if fetchProps then
			for _, pt in pairs(parts) do
				pt.Parent = camera
			end
			for propName, propValue in pairs(properties) do
				for _, pt in pairs(parts) do
					pt[propName] = propValue
				end
			end
		end
	end

	UpdateOrientation(true)

	RunService.RenderStepped:connect(UpdateOrientation)

	function WindowFunctions:GlobalSetting(Settings)
		hasGlobalSetting = true
		local GlobalSettingFunctions = {}
		local globalSetting = Instance.new("TextButton")
		globalSetting.Name = "GlobalSetting"
		globalSetting.FontFace = Font.new("rbxasset://fonts/families/SourceSansPro.json")
		globalSetting.Text = ""
		globalSetting.TextColor3 = Color3.fromRGB(0, 0, 0)
		globalSetting.TextSize = 14
		globalSetting.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		globalSetting.BackgroundTransparency = 1
		globalSetting.BorderColor3 = Color3.fromRGB(0, 0, 0)
		globalSetting.BorderSizePixel = 0
		globalSetting.Size = UDim2.fromOffset(200, 30)

		local globalSettingToggleUIPadding = Instance.new("UIPadding")
		globalSettingToggleUIPadding.Name = "GlobalSettingToggleUIPadding"
		globalSettingToggleUIPadding.PaddingLeft = UDim.new(0, 15)
		globalSettingToggleUIPadding.Parent = globalSetting

		local settingName = Instance.new("TextLabel")
		settingName.Name = "SettingName"
		settingName.FontFace = Font.new(
			assets.interFont,
			Enum.FontWeight.Medium,
			Enum.FontStyle.Normal
		)
		settingName.Text = Settings.Name
		settingName.RichText = true
		settingName.TextColor3 = Color3.fromRGB(255, 255, 255)
		settingName.TextSize = 13
		settingName.TextTransparency = 0.5
		settingName.TextTruncate = Enum.TextTruncate.SplitWord
		settingName.TextXAlignment = Enum.TextXAlignment.Left
		settingName.TextYAlignment = Enum.TextYAlignment.Top
		settingName.AnchorPoint = Vector2.new(0, 0.5)
		settingName.AutomaticSize = Enum.AutomaticSize.Y
		settingName.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		settingName.BackgroundTransparency = 1
		settingName.BorderColor3 = Color3.fromRGB(0, 0, 0)
		settingName.BorderSizePixel = 0
		settingName.Position = UDim2.fromScale(1.3e-07, 0.5)
		settingName.Size = UDim2.new(1,-40,0,0)
		settingName.Parent = globalSetting

		local globalSettingToggleUIListLayout = Instance.new("UIListLayout")
		globalSettingToggleUIListLayout.Name = "GlobalSettingToggleUIListLayout"
		globalSettingToggleUIListLayout.Padding = UDim.new(0, 10)
		globalSettingToggleUIListLayout.FillDirection = Enum.FillDirection.Horizontal
		globalSettingToggleUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
		globalSettingToggleUIListLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		globalSettingToggleUIListLayout.Parent = globalSetting

		local checkmark = Instance.new("TextLabel")
		checkmark.Name = "Checkmark"
		checkmark.FontFace = Font.new(
			assets.interFont,
			Enum.FontWeight.Medium,
			Enum.FontStyle.Normal
		)
		checkmark.Text = "✓"
		checkmark.TextColor3 = Color3.fromRGB(255, 255, 255)
		checkmark.TextSize = 13
		checkmark.TextTransparency = 1
		checkmark.TextXAlignment = Enum.TextXAlignment.Left
		checkmark.TextYAlignment = Enum.TextYAlignment.Top
		checkmark.AnchorPoint = Vector2.new(0, 0.5)
		checkmark.AutomaticSize = Enum.AutomaticSize.Y
		checkmark.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		checkmark.BackgroundTransparency = 1
		checkmark.BorderColor3 = Color3.fromRGB(0, 0, 0)
		checkmark.BorderSizePixel = 0
		checkmark.LayoutOrder = -1
		checkmark.Position = UDim2.fromScale(1.3e-07, 0.5)
		checkmark.Size = UDim2.fromOffset(-10, 0)
		checkmark.Parent = globalSetting

		globalSetting.Parent = globalSettings

		local tweensettings = {
			duration = 0.2,
			easingStyle = Enum.EasingStyle.Quint,
			transparencyIn = 0.2,
			transparencyOut = 0.5,
			checkSizeIncrease = 12,
			checkSizeDecrease = -globalSettingToggleUIListLayout.Padding.Offset,
			waitTime = 1
		}

		local tweens = {
			checkIn = Tween(checkmark, TweenInfo.new(tweensettings.duration, tweensettings.easingStyle), {
				Size = UDim2.new(checkmark.Size.X.Scale, tweensettings.checkSizeIncrease, checkmark.Size.Y.Scale, checkmark.Size.Y.Offset)
			}),
			checkOut = Tween(checkmark, TweenInfo.new(tweensettings.duration, tweensettings.easingStyle),{
				Size = UDim2.new(checkmark.Size.X.Scale, tweensettings.checkSizeDecrease, checkmark.Size.Y.Scale, checkmark.Size.Y.Offset)
			}),
			nameIn = Tween(settingName, TweenInfo.new(tweensettings.duration, tweensettings.easingStyle),{
				TextTransparency = tweensettings.transparencyIn
			}),
			nameOut = Tween(settingName, TweenInfo.new(tweensettings.duration, tweensettings.easingStyle),{
				TextTransparency = tweensettings.transparencyOut
			})
		}

		local function Toggle(State)
			if not State then
				tweens.checkOut:Play()
				tweens.nameOut:Play()
				checkmark:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
					if checkmark.AbsoluteSize.X <= 0 then
						checkmark.TextTransparency = 1
					end
				end)
			else
				tweens.checkIn:Play()
				tweens.nameIn:Play()
				checkmark:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
					if checkmark.AbsoluteSize.X > 0 then
						checkmark.TextTransparency = 0
					end
				end)
			end
		end

		local toggled = Settings.Default
		Toggle(toggled)

		globalSetting.MouseButton1Click:Connect(function()
			toggled = not toggled
			Toggle(toggled)

			task.spawn(function()
				if Settings.Callback then
					Settings.Callback(toggled)
				end
			end)
		end)

		function GlobalSettingFunctions:UpdateName(NewName)
			settingName.Text = NewName
		end

		function GlobalSettingFunctions:UpdateState(NewState)
			Toggle(NewState)
			toggled = NewState
			task.spawn(function()
				if Settings.Callback then
					Settings.Callback(toggled)
				end
			end)
		end

		return GlobalSettingFunctions
	end

	function WindowFunctions:TabGroup()
		local SectionFunctions = {}

		local tabGroup = Instance.new("Frame")
		tabGroup.Name = "Section"
		tabGroup.AutomaticSize = Enum.AutomaticSize.Y
		tabGroup.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		tabGroup.BackgroundTransparency = 1
		tabGroup.BorderColor3 = Color3.fromRGB(0, 0, 0)
		tabGroup.BorderSizePixel = 0
		tabGroup.Size = UDim2.fromScale(1, 0)

		local divider3 = Instance.new("Frame")
		divider3.Name = "Divider"
		divider3.AnchorPoint = Vector2.new(0.5, 1)
		divider3.BackgroundTransparency = 1
		divider3.BorderColor3 = Color3.fromRGB(0, 0, 0)
		divider3.BorderSizePixel = 0
		divider3.Position = UDim2.fromScale(0.5, 1)
		divider3.Size = UDim2.new(1, -21, 0, 2)
		divider3.Parent = tabGroup
		buildAnimatedDividerLine(divider3)

		local sectionTabSwitchers = Instance.new("Frame")
		sectionTabSwitchers.Name = "SectionTabSwitchers"
		sectionTabSwitchers.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		sectionTabSwitchers.BackgroundTransparency = 1
		sectionTabSwitchers.BorderColor3 = Color3.fromRGB(0, 0, 0)
		sectionTabSwitchers.BorderSizePixel = 0
		sectionTabSwitchers.Size = UDim2.fromScale(1, 1)

		local uIListLayout1 = Instance.new("UIListLayout")
		uIListLayout1.Name = "UIListLayout"
		uIListLayout1.Padding = UDim.new(0, 15)
		uIListLayout1.HorizontalAlignment = Enum.HorizontalAlignment.Center
		uIListLayout1.SortOrder = Enum.SortOrder.LayoutOrder
		uIListLayout1.Parent = sectionTabSwitchers

		local uIPadding1 = Instance.new("UIPadding")
		uIPadding1.Name = "UIPadding"
		uIPadding1.PaddingBottom = UDim.new(0, 15)
		uIPadding1.Parent = sectionTabSwitchers

		sectionTabSwitchers.Parent = tabGroup
		tabGroup.Parent = tabSwitchersScrollingFrame

		function SectionFunctions:Tab(Settings)
			local TabFunctions = {}
			local tabName = Settings.Name
			local tabSwitcher = Instance.new("TextButton")
			tabSwitcher.Name = "TabSwitcher"
			tabSwitcher.FontFace = Font.new("rbxasset://fonts/families/SourceSansPro.json")
			tabSwitcher.Text = ""
			tabSwitcher.TextColor3 = Color3.fromRGB(0, 0, 0)
			tabSwitcher.TextSize = 14
			tabSwitcher.AutoButtonColor = false
			tabSwitcher.AnchorPoint = Vector2.new(0.5, 0)
			tabSwitcher.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			tabSwitcher.BackgroundTransparency = 1
			tabSwitcher.BorderColor3 = Color3.fromRGB(0, 0, 0)
			tabSwitcher.BorderSizePixel = 0
			tabSwitcher.Position = UDim2.fromScale(0.5, 0)
			tabSwitcher.Size = UDim2.new(1, -21, 0, 40)

			tabIndex += 1
			tabSwitcher.LayoutOrder = tabIndex

			local tabSwitcherUICorner = Instance.new("UICorner")
			tabSwitcherUICorner.Name = "TabSwitcherUICorner"
			tabSwitcherUICorner.CornerRadius = UDim.new(0, 4)
				tabSwitcherUICorner.Parent = tabSwitcher

			local tabSwitcherUIStroke = Instance.new("UIStroke")
			tabSwitcherUIStroke.Name = "TabSwitcherUIStroke"
			tabSwitcherUIStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			tabSwitcherUIStroke.Color = Color3.fromRGB(255, 255, 255)
			tabSwitcherUIStroke.Transparency = 1
			tabSwitcherUIStroke.Parent = tabSwitcher

			local tabSwitcherUIListLayout = Instance.new("UIListLayout")
			tabSwitcherUIListLayout.Name = "TabSwitcherUIListLayout"
			tabSwitcherUIListLayout.Padding = UDim.new(0, 9)
			tabSwitcherUIListLayout.FillDirection = Enum.FillDirection.Horizontal
			tabSwitcherUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
			tabSwitcherUIListLayout.VerticalAlignment = Enum.VerticalAlignment.Center
			tabSwitcherUIListLayout.Parent = tabSwitcher

			local tabIcon = Settings.Icon or Settings.Image
			if tabIcon then
				local tabImage = Instance.new("ImageLabel")
				tabImage.Name = "TabImage"
				tabImage.Image = ""
				tabImage.ImageTransparency = 0.4
				tabImage.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
				tabImage.BackgroundTransparency = 1
				tabImage.BorderColor3 = Color3.fromRGB(0, 0, 0)
				tabImage.BorderSizePixel = 0
				tabImage.Size = UDim2.fromOffset(16, 16)
				tabImage.Parent = tabSwitcher
				MacLib:ApplyIcon(tabImage, tabIcon, Settings.IconColor or Color3.fromRGB(255, 255, 255))
			end

			local tabSwitcherName = Instance.new("TextLabel")
			tabSwitcherName.Name = "TabSwitcherName"
			tabSwitcherName.FontFace = Font.new(
				assets.interFont,
				Enum.FontWeight.SemiBold,
				Enum.FontStyle.Normal
			)
			tabSwitcherName.Text = Settings.Name
			tabSwitcherName.RichText = true
			tabSwitcherName.TextColor3 = Color3.fromRGB(255, 255, 255)
			tabSwitcherName.TextSize = 16
			tabSwitcherName.TextTransparency = 0.4
			tabSwitcherName.TextTruncate = Enum.TextTruncate.SplitWord
			tabSwitcherName.TextXAlignment = Enum.TextXAlignment.Left
			tabSwitcherName.TextYAlignment = Enum.TextYAlignment.Top
			tabSwitcherName.AutomaticSize = Enum.AutomaticSize.Y
			tabSwitcherName.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			tabSwitcherName.BackgroundTransparency = 1
			tabSwitcherName.BorderColor3 = Color3.fromRGB(0, 0, 0)
			tabSwitcherName.BorderSizePixel = 0
			tabSwitcherName.Size = UDim2.fromScale(1, 0)
			tabSwitcherName.Parent = tabSwitcher
			tabSwitcherName.LayoutOrder = 1

			local tabSwitcherUIPadding = Instance.new("UIPadding")
			tabSwitcherUIPadding.Name = "TabSwitcherUIPadding"
			tabSwitcherUIPadding.PaddingLeft = UDim.new(0, 24)
			tabSwitcherUIPadding.PaddingRight = UDim.new(0, 35)
			tabSwitcherUIPadding.PaddingTop = UDim.new(0, 1)
			tabSwitcherUIPadding.Parent = tabSwitcher

			tabSwitcher.Parent = sectionTabSwitchers
			table.insert(tabSwitcherButtons, tabSwitcher)

			local elements1 = Instance.new("Frame")
			elements1.Name = "Elements"
			elements1.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			elements1.BackgroundTransparency = 1
			elements1.BorderColor3 = Color3.fromRGB(0, 0, 0)
			elements1.BorderSizePixel = 0
			elements1.Position = UDim2.fromOffset(0, 63)
			elements1.Size = UDim2.new(1, 0, 1, -63)

			local elementsUIPadding = Instance.new("UIPadding")
			elementsUIPadding.Name = "ElementsUIPadding"
			elementsUIPadding.PaddingRight = UDim.new(0, 5)
			elementsUIPadding.PaddingTop = UDim.new(0, 10)
			elementsUIPadding.Parent = elements1

			local elementsScrolling = Instance.new("ScrollingFrame")
			elementsScrolling.Name = "ElementsScrolling"
			elementsScrolling.AutomaticCanvasSize = Enum.AutomaticSize.Y
			elementsScrolling.BottomImage = ""
			elementsScrolling.CanvasSize = UDim2.new()
			elementsScrolling.ScrollBarImageTransparency = 0.5
			elementsScrolling.ScrollBarThickness = 1
			elementsScrolling.TopImage = ""
			elementsScrolling.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			elementsScrolling.BackgroundTransparency = 1
			elementsScrolling.BorderColor3 = Color3.fromRGB(0, 0, 0)
			elementsScrolling.BorderSizePixel = 0
			elementsScrolling.Size = UDim2.fromScale(1, 1)

			local elementsScrollingUIPadding = Instance.new("UIPadding")
			elementsScrollingUIPadding.Name = "ElementsScrollingUIPadding"
			elementsScrollingUIPadding.PaddingBottom = UDim.new(0, 15)
			elementsScrollingUIPadding.PaddingLeft = UDim.new(0, 11)
			elementsScrollingUIPadding.PaddingRight = UDim.new(0, 3)
			elementsScrollingUIPadding.PaddingTop = UDim.new(0, 5)
			elementsScrollingUIPadding.Parent = elementsScrolling

			local elementsScrollingUIListLayout = Instance.new("UIListLayout")
			elementsScrollingUIListLayout.Name = "ElementsScrollingUIListLayout"
			elementsScrollingUIListLayout.Padding = UDim.new(0, 15)
			elementsScrollingUIListLayout.FillDirection = Enum.FillDirection.Horizontal
			elementsScrollingUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
			elementsScrollingUIListLayout.Parent = elementsScrolling

			local left = Instance.new("Frame")
			left.Name = "Left"
			left.AutomaticSize = Enum.AutomaticSize.Y
			left.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
			left.BackgroundTransparency = 1
			left.BorderColor3 = Color3.fromRGB(0, 0, 0)
			left.BorderSizePixel = 0
			left.Position = UDim2.fromScale(0.512, 0)
			left.Size = UDim2.new(0.5, -10, 0, 0)

			local leftUIListLayout = Instance.new("UIListLayout")
			leftUIListLayout.Name = "LeftUIListLayout"
			leftUIListLayout.Padding = UDim.new(0, 15)
			leftUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
			leftUIListLayout.Parent = left

			left.Parent = elementsScrolling

			local right = Instance.new("Frame")
			right.Name = "Right"
			right.AutomaticSize = Enum.AutomaticSize.Y
			right.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
			right.BackgroundTransparency = 1
			right.BorderColor3 = Color3.fromRGB(0, 0, 0)
			right.BorderSizePixel = 0
			right.LayoutOrder = 1
			right.Position = UDim2.fromScale(0.512, 0)
			right.Size = UDim2.new(0.5, -10, 0, 0)

			local rightUIListLayout = Instance.new("UIListLayout")
			rightUIListLayout.Name = "RightUIListLayout"
			rightUIListLayout.Padding = UDim.new(0, 15)
			rightUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
			rightUIListLayout.Parent = right

			right.Parent = elementsScrolling

			elementsScrolling.Parent = elements1

			local suppressSearchable = false
			local function addSearchable(name, ctype, instance)
				if suppressSearchable then return end
				if not name then return end
				table.insert(searchRegistry, {
					Name = name,
					Type = ctype,
					TabName = tabName,
					Instance = instance,
					Scroller = elementsScrolling,
					Select = function()
						TabFunctions:Select()
					end,
				})
			end

			function TabFunctions:Section(Settings, parentOverride)
				local SectionFunctions = {}
				local section
				if parentOverride then
					section = parentOverride
				else
					section = Instance.new("Frame")
					section.Name = "Section"
					section.AutomaticSize = Enum.AutomaticSize.Y
					section.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					section.BackgroundTransparency = 0.95
					section.BorderColor3 = Color3.fromRGB(0, 0, 0)
					section.BorderSizePixel = 0
					section.Position = UDim2.fromScale(0, 6.78e-08)
					section.Size = UDim2.fromScale(1, 0)
					section.Parent = Settings.Side == "Left" and left or right

					local sectionUICorner = Instance.new("UICorner")
					sectionUICorner.Name = "SectionUICorner"
					sectionUICorner.CornerRadius = UDim.new(0, 4)
					sectionUICorner.Parent = section

					local sectionUIStroke = Instance.new("UIStroke")
					sectionUIStroke.Name = "SectionUIStroke"
					sectionUIStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					sectionUIStroke.Color = Color3.fromRGB(255, 255, 255)
					sectionUIStroke.Transparency = 0.95
					sectionUIStroke.Parent = section

					local sectionUIListLayout = Instance.new("UIListLayout")
					sectionUIListLayout.Name = "SectionUIListLayout"
					sectionUIListLayout.Padding = UDim.new(0, 12)
					sectionUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
					sectionUIListLayout.Parent = section

					local sectionUIPadding = Instance.new("UIPadding")
					sectionUIPadding.Name = "SectionUIPadding"
					sectionUIPadding.PaddingBottom = UDim.new(0, 20)
					sectionUIPadding.PaddingLeft = UDim.new(0, 20)
					sectionUIPadding.PaddingRight = UDim.new(0, 20)
					sectionUIPadding.PaddingTop = UDim.new(0, 20)
					sectionUIPadding.Parent = section
				end

				function SectionFunctions:Button(Settings)
					local ButtonFunctions = {}
					local button = Instance.new("Frame")
					button.Name = "Button"
					button.AutomaticSize = Enum.AutomaticSize.Y
					button.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					button.BackgroundTransparency = 1
					button.BorderColor3 = Color3.fromRGB(0, 0, 0)
					button.BorderSizePixel = 0
					button.Size = UDim2.new(1, 0, 0, 38)
					button.Parent = section
					addSearchable(Settings.Name, "Button", button)

					local buttonUICorner = Instance.new("UICorner")
					buttonUICorner.Name = "ButtonUICorner"
					buttonUICorner.CornerRadius = UDim.new(0, 4)
					buttonUICorner.Parent = button

					local buttonInteract = Instance.new("TextButton")
					buttonInteract.Name = "ButtonInteract"
					buttonInteract.FontFace = Font.new(
						assets.interFont,
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					buttonInteract.RichText = true
					buttonInteract.TextColor3 = Color3.fromRGB(255, 255, 255)
					buttonInteract.TextSize = 13
					buttonInteract.TextTransparency = 0.5
					buttonInteract.TextTruncate = Enum.TextTruncate.AtEnd
					buttonInteract.TextXAlignment = Enum.TextXAlignment.Left
					buttonInteract.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					buttonInteract.BackgroundTransparency = 1
					buttonInteract.BorderColor3 = Color3.fromRGB(0, 0, 0)
					buttonInteract.BorderSizePixel = 0
					buttonInteract.Size = UDim2.fromScale(1, 1)
					buttonInteract.Parent = button
					buttonInteract.Text = Settings.Name

					local buttonLeadingIcon
					if Settings.Icon then
						buttonLeadingIcon = Instance.new("ImageLabel")
						buttonLeadingIcon.Name = "LeadingIcon"
						buttonLeadingIcon.AnchorPoint = Vector2.new(0, 0.5)
						buttonLeadingIcon.Position = UDim2.new(0, 2, 0.5, 0)
						buttonLeadingIcon.Size = UDim2.fromOffset(15, 15)
						buttonLeadingIcon.BackgroundTransparency = 1
						buttonLeadingIcon.ImageTransparency = 0.35
						buttonLeadingIcon.Parent = button
						MacLib:ApplyIcon(buttonLeadingIcon, Settings.Icon, Settings.IconColor or Color3.fromRGB(255, 255, 255))
						buttonInteract.Position = UDim2.fromOffset(24, 0)
						buttonInteract.Size = UDim2.new(1, -44, 1, 0)
					end

					local buttonImage = Instance.new("ImageLabel")
					buttonImage.Name = "ButtonImage"
					buttonImage.Image = assets.buttonImage
					buttonImage.ImageTransparency = 0.5
					buttonImage.AnchorPoint = Vector2.new(1, 0.5)
					buttonImage.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					buttonImage.BackgroundTransparency = 1
					buttonImage.BorderColor3 = Color3.fromRGB(0, 0, 0)
					buttonImage.BorderSizePixel = 0
					buttonImage.Position = UDim2.fromScale(1, 0.5)
					buttonImage.Size = UDim2.fromOffset(15, 15)
					buttonImage.Parent = button

					local TweenSettings = {
						DefaultTransparency = 0.5,
						HoverTransparency = 0.1,

						EasingStyle = Enum.EasingStyle.Sine
					}

					local function ChangeState(State)
						if State == "Idle" then
							Tween(button, TweenInfo.new(0.2, TweenSettings.EasingStyle), {
								BackgroundTransparency = 1
							}):Play()
							Tween(buttonInteract, TweenInfo.new(0.2, TweenSettings.EasingStyle), {
								TextTransparency = TweenSettings.DefaultTransparency
							}):Play()
							Tween(buttonImage, TweenInfo.new(0.2, TweenSettings.EasingStyle), {
								ImageTransparency = TweenSettings.DefaultTransparency,
								Position = UDim2.fromScale(1, 0.5)
							}):Play()
						elseif State == "Hover" then
							Tween(button, TweenInfo.new(0.2, TweenSettings.EasingStyle), {
								BackgroundTransparency = 0.9
							}):Play()
							Tween(buttonInteract, TweenInfo.new(0.2, TweenSettings.EasingStyle), {
								TextTransparency = TweenSettings.HoverTransparency
							}):Play()
							Tween(buttonImage, TweenInfo.new(0.2, TweenSettings.EasingStyle), {
								ImageTransparency = TweenSettings.HoverTransparency,
								Position = UDim2.new(1, -4, 0.5, 0)
							}):Play()
						end
					end

					local function Callback()
						MacLib:PlayUISound("Click")
						if Settings.Callback then
							Settings.Callback()
						end
					end

					buttonInteract.MouseEnter:Connect(function()
						ChangeState("Hover")
					end)
					buttonInteract.MouseLeave:Connect(function()
						ChangeState("Idle")
					end)
					attachTooltip(button, Settings.Tooltip)

					buttonInteract.MouseButton1Click:Connect(Callback)
					function ButtonFunctions:UpdateName(Name)
						buttonInteract.Text = Name
					end
					function ButtonFunctions:SetIcon(Icon, Color)
						if not buttonLeadingIcon then
							buttonLeadingIcon = Instance.new("ImageLabel")
							buttonLeadingIcon.Name = "LeadingIcon"
							buttonLeadingIcon.AnchorPoint = Vector2.new(0, 0.5)
							buttonLeadingIcon.Position = UDim2.new(0, 2, 0.5, 0)
							buttonLeadingIcon.Size = UDim2.fromOffset(15, 15)
							buttonLeadingIcon.BackgroundTransparency = 1
							buttonLeadingIcon.ImageTransparency = 0.35
							buttonLeadingIcon.Parent = button
							buttonInteract.Position = UDim2.fromOffset(24, 0)
							buttonInteract.Size = UDim2.new(1, -44, 1, 0)
						end
						return MacLib:ApplyIcon(buttonLeadingIcon, Icon, Color or Color3.fromRGB(255, 255, 255))
					end
					function ButtonFunctions:SetVisibility(State)
						button.Visible = State
					end
					return ButtonFunctions
				end

				function SectionFunctions:Toggle(Settings)
					local ToggleFunctions = {}
					local toggle = Instance.new("Frame")
					toggle.Name = "Toggle"
					toggle.AutomaticSize = Enum.AutomaticSize.Y
					toggle.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					toggle.BackgroundTransparency = 1
					toggle.BorderColor3 = Color3.fromRGB(0, 0, 0)
					toggle.BorderSizePixel = 0
					toggle.Size = UDim2.new(1, 0, 0, 38)
					toggle.Parent = section
					addSearchable(Settings.Name, "Toggle", toggle)

					local toggleName = Instance.new("TextLabel")
					toggleName.Name = "ToggleName"
					toggleName.FontFace = Font.new(
						assets.interFont,
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					toggleName.Text = Settings.Name
					toggleName.RichText = true
					toggleName.TextColor3 = Color3.fromRGB(255, 255, 255)
					toggleName.TextSize = 13
					toggleName.TextTransparency = 0.5
					toggleName.TextTruncate = Enum.TextTruncate.AtEnd
					toggleName.TextXAlignment = Enum.TextXAlignment.Left
					toggleName.TextYAlignment = Enum.TextYAlignment.Top
					toggleName.AnchorPoint = Vector2.new(0, 0.5)
					toggleName.AutomaticSize = Enum.AutomaticSize.Y
					toggleName.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					toggleName.BackgroundTransparency = 1
					toggleName.BorderColor3 = Color3.fromRGB(0, 0, 0)
					toggleName.BorderSizePixel = 0
					toggleName.Position = UDim2.fromScale(0, 0.5)
					toggleName.Size = UDim2.new(1, -50, 0, 0)
					toggleName.Parent = toggle

					local toggle1 = Instance.new("ImageButton")
					toggle1.Name = "Toggle"
					toggle1.Image = ""
					toggle1.ImageColor3 = Color3.fromRGB(255, 255, 255)
					toggle1.AutoButtonColor = false
					toggle1.AnchorPoint = Vector2.new(1, 0.5)
					toggle1.BackgroundColor3 = Color3.fromRGB(61, 61, 61)
					toggle1.BackgroundTransparency = 0
					toggle1.BorderColor3 = Color3.fromRGB(0, 0, 0)
					toggle1.BorderSizePixel = 0
					toggle1.Position = UDim2.fromScale(1, 0.5)
					toggle1.Size = UDim2.fromOffset(46, 24)
					local toggleCorner = Instance.new("UICorner")
					toggleCorner.CornerRadius = UDim.new(1, 0)
					toggleCorner.Parent = toggle1

					local toggleUIPadding = Instance.new("UIPadding")
					toggleUIPadding.Name = "ToggleUIPadding"
					toggleUIPadding.PaddingBottom = UDim.new(0, 2)
					toggleUIPadding.PaddingLeft = UDim.new(0, 1)
					toggleUIPadding.PaddingRight = UDim.new(0, 2)
					toggleUIPadding.PaddingTop = UDim.new(0, 2)
					toggleUIPadding.Parent = toggle1

					local togglerHead = Instance.new("ImageLabel")
					togglerHead.Name = "TogglerHead"
					togglerHead.Image = "rbxassetid://18772309008"
					togglerHead.ImageColor3 = Color3.fromRGB(91, 91, 91)
					togglerHead.AnchorPoint = Vector2.new(1, 0.5)
					togglerHead.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					togglerHead.BackgroundTransparency = 1
					togglerHead.BorderColor3 = Color3.fromRGB(0, 0, 0)
					togglerHead.BorderSizePixel = 0
					togglerHead.Position = UDim2.fromScale(0.5, 0.5)
					togglerHead.Size = UDim2.fromOffset(17, 17)
					togglerHead.ZIndex = 2
					togglerHead.Parent = toggle1

					toggle1.Parent = toggle

					local toggleRowInteract = Instance.new("TextButton")
					toggleRowInteract.Name = "RowInteract"
					toggleRowInteract.Text = ""
					toggleRowInteract.AutoButtonColor = false
					toggleRowInteract.BackgroundTransparency = 1
					toggleRowInteract.BorderSizePixel = 0
					toggleRowInteract.Size = UDim2.fromScale(1, 1)
					toggleRowInteract.ZIndex = 0
					toggleRowInteract.Parent = toggle

					-- Row hover feedback (toggles had none): a soft rounded fill plus the
					-- label brightening, mirroring the Button row so hovers feel consistent.
					local toggleRowCorner = Instance.new("UICorner")
					toggleRowCorner.CornerRadius = UDim.new(0, 4)
					toggleRowCorner.Parent = toggle

					toggle.MouseEnter:Connect(function()
						Tween(toggle, TweenInfo.new(0.2, Enum.EasingStyle.Sine), { BackgroundTransparency = 0.94 }):Play()
						Tween(toggleName, TweenInfo.new(0.2, Enum.EasingStyle.Sine), { TextTransparency = 0.25 }):Play()
					end)
					toggle.MouseLeave:Connect(function()
						Tween(toggle, TweenInfo.new(0.2, Enum.EasingStyle.Sine), { BackgroundTransparency = 1 }):Play()
						Tween(toggleName, TweenInfo.new(0.2, Enum.EasingStyle.Sine), { TextTransparency = 0.5 }):Play()
					end)
					attachTooltip(toggle, Settings.Tooltip)

					if type(Settings.Submenu) == "function" and type(Settings.SideMenu) ~= "function" then
						-- shrink the label so it doesn't overlap the gear
						toggleName.Size = UDim2.new(1, -88, 0, 0)

						local gear = Instance.new("ImageButton")
						gear.Name = "SubmenuGear"
						gear.AnchorPoint = Vector2.new(1, 0.5)
						gear.Position = UDim2.new(1, -50, 0.5, 0)
						gear.Size = UDim2.fromOffset(22, 22)
						gear.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
						gear.BackgroundTransparency = 1
						gear.BorderSizePixel = 0
						gear.AutoButtonColor = false
						gear.Image = "rbxassetid://10734950309"
						gear.ImageColor3 = Color3.fromRGB(255, 255, 255)
						gear.ImageTransparency = 0.35
						gear.Parent = toggle

						local gearScale = Instance.new("UIScale")
						gearScale.Scale = 1
						gearScale.Parent = gear

						gear.MouseEnter:Connect(function()
							Tween(gear, TweenInfo.new(0.18, Enum.EasingStyle.Sine), {
								ImageTransparency = 0.0
							}):Play()
							Tween(gearScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
								Scale = 1.12
							}):Play()
						end)
						gear.MouseLeave:Connect(function()
							Tween(gear, TweenInfo.new(0.18, Enum.EasingStyle.Sine), {
								ImageTransparency = 0.35
							}):Play()
							Tween(gearScale, TweenInfo.new(0.18, Enum.EasingStyle.Sine), {
								Scale = 1
							}):Play()
						end)

						-- full-screen click-outside catcher
						local submenuOverlay = Instance.new("TextButton")
						submenuOverlay.Name = "SubmenuOverlay"
						submenuOverlay.Size = UDim2.fromScale(1, 1)
						submenuOverlay.BackgroundTransparency = 1
						submenuOverlay.BorderSizePixel = 0
						submenuOverlay.Text = ""
						submenuOverlay.AutoButtonColor = false
						submenuOverlay.Visible = false
						submenuOverlay.ZIndex = 50
						submenuOverlay.Parent = base

						local submenuCanvas = Instance.new("CanvasGroup")
						submenuCanvas.Name = "SubmenuCanvas"
						submenuCanvas.Size = UDim2.fromScale(1, 1)
						submenuCanvas.BackgroundTransparency = 1
						submenuCanvas.BorderSizePixel = 0
						submenuCanvas.GroupTransparency = 1
						submenuCanvas.ZIndex = 51
						submenuCanvas.Parent = submenuOverlay

						local scrim = Instance.new("Frame")
						scrim.Name = "SubmenuScrim"
						scrim.Size = UDim2.fromScale(1, 1)
						scrim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
						scrim.BackgroundTransparency = 0.45
						scrim.BorderSizePixel = 0
						scrim.ZIndex = 0
						scrim.Parent = submenuCanvas

						-- soft drop shadow, kept in sync with the panel's size/position
						local submenuShadow = Instance.new("ImageLabel")
						submenuShadow.Name = "SubmenuShadow"
						submenuShadow.AnchorPoint = Vector2.new(0.5, 0.5)
						submenuShadow.BackgroundTransparency = 1
						submenuShadow.Image = "rbxassetid://6014261993"
						submenuShadow.ImageColor3 = Color3.fromRGB(0, 0, 0)
						submenuShadow.ImageTransparency = 0.35
						submenuShadow.ScaleType = Enum.ScaleType.Slice
						submenuShadow.SliceCenter = Rect.new(49, 49, 450, 450)
						submenuShadow.ZIndex = 1
						submenuShadow.Parent = submenuCanvas

						local submenuPanel = Instance.new("Frame")
						submenuPanel.Name = "SubmenuPanel"
						submenuPanel.AnchorPoint = Vector2.new(1, 0.5)
						submenuPanel.Position = UDim2.fromScale(0.5, 0.5)
						submenuPanel.AutomaticSize = Enum.AutomaticSize.Y
						submenuPanel.Size = UDim2.fromOffset(280, 0)
						submenuPanel.BackgroundColor3 = Color3.fromRGB(24, 24, 27)
						submenuPanel.BorderSizePixel = 0
						submenuPanel.Active = true
						submenuPanel.ZIndex = 2
						submenuPanel.Parent = submenuCanvas

						local submenuCorner = Instance.new("UICorner")
						submenuCorner.CornerRadius = UDim.new(0, 8)
						submenuCorner.Parent = submenuPanel

						local submenuStroke = Instance.new("UIStroke")
						submenuStroke.Color = Color3.fromRGB(255, 255, 255)
						submenuStroke.Transparency = 0.86
						submenuStroke.Parent = submenuPanel

						local submenuList = Instance.new("UIListLayout")
						submenuList.FillDirection = Enum.FillDirection.Vertical
						submenuList.Padding = UDim.new(0, 10)
						submenuList.SortOrder = Enum.SortOrder.LayoutOrder
						submenuList.Parent = submenuPanel

						local submenuPad = Instance.new("UIPadding")
						submenuPad.PaddingTop = UDim.new(0, 13)
						submenuPad.PaddingBottom = UDim.new(0, 15)
						submenuPad.PaddingLeft = UDim.new(0, 16)
						submenuPad.PaddingRight = UDim.new(0, 16)
						submenuPad.Parent = submenuPanel

						-- header: title + reusable divider, visually distinct from the controls below
						local submenuTitle = Instance.new("TextLabel")
						submenuTitle.Name = "SubmenuTitle"
						submenuTitle.FontFace = Font.new(assets.interFont, Enum.FontWeight.SemiBold, Enum.FontStyle.Normal)
						submenuTitle.Text = Settings.Name or "Options"
						submenuTitle.RichText = true
						submenuTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
						submenuTitle.TextSize = 14
						submenuTitle.TextTransparency = 0.1
						submenuTitle.TextXAlignment = Enum.TextXAlignment.Left
						submenuTitle.TextYAlignment = Enum.TextYAlignment.Center
						submenuTitle.BackgroundTransparency = 1
						submenuTitle.BorderSizePixel = 0
						submenuTitle.AutomaticSize = Enum.AutomaticSize.Y
						submenuTitle.Size = UDim2.new(1, 0, 0, 16)
						submenuTitle.LayoutOrder = -3
						submenuTitle.ZIndex = 2
						submenuTitle.Parent = submenuPanel

						local submenuHeaderDivider = Instance.new("Frame")
						submenuHeaderDivider.Name = "SubmenuHeaderDivider"
						submenuHeaderDivider.BackgroundTransparency = 1
						submenuHeaderDivider.BorderSizePixel = 0
						submenuHeaderDivider.Size = UDim2.new(1, 0, 0, 2)
						submenuHeaderDivider.LayoutOrder = -2
						submenuHeaderDivider.ZIndex = 2
						submenuHeaderDivider.Parent = submenuPanel
						buildAnimatedDividerLine(submenuHeaderDivider)

						local submenuScale = Instance.new("UIScale")
						submenuScale.Scale = 0.85
						submenuScale.Parent = submenuPanel

						-- keep the shadow matched to the panel as it sizes/positions
						local function syncShadow()
							local cp = submenuCanvas.AbsolutePosition
							local ps = submenuPanel.AbsoluteSize
							local pp = submenuPanel.AbsolutePosition
							submenuShadow.Size = UDim2.fromOffset(ps.X + 60, ps.Y + 60)
							submenuShadow.Position = UDim2.fromOffset(
								pp.X - cp.X + ps.X / 2,
								pp.Y - cp.Y + ps.Y / 2
							)
						end
						submenuPanel:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncShadow)
						submenuPanel:GetPropertyChangedSignal("AbsolutePosition"):Connect(syncShadow)

						-- populate once, suppressing search registration for hidden controls
						suppressSearchable = true
						local sub = TabFunctions:Section({}, submenuPanel)
						Settings.Submenu(sub)
						suppressSearchable = false

						local function openSubmenu()
							submenuOverlay.Visible = true

							-- anchor the panel next to its gear, clamped inside the window
							local canvasPos = submenuCanvas.AbsolutePosition
							local canvasSize = submenuCanvas.AbsoluteSize
							local gp = gear.AbsolutePosition
							local gs = gear.AbsoluteSize
							local panelW = submenuPanel.AbsoluteSize.X
							if panelW <= 1 then panelW = 280 end
							local panelH = submenuPanel.AbsoluteSize.Y
							if panelH <= 1 then panelH = 200 end
							local margin = 12

							-- default: panel sits to the LEFT of the gear, vertically centered on it
							local x = (gp.X - canvasPos.X) - 12
							local y = (gp.Y - canvasPos.Y) + gs.Y / 2
							-- not enough room on the left? flip to the right of the gear
							if x - panelW < margin then
								x = (gp.X - canvasPos.X) + gs.X + 12 + panelW
							end
							-- horizontal clamp (panel spans [x - panelW, x] with AnchorPoint 1,0.5)
							if x > canvasSize.X - margin then x = canvasSize.X - margin end
							if x - panelW < margin then x = panelW + margin end
							-- vertical clamp (panel spans [y - panelH/2, y + panelH/2])
							local half = panelH / 2
							if y - half < margin then y = half + margin end
							if y + half > canvasSize.Y - margin then y = canvasSize.Y - half - margin end

							submenuPanel.Position = UDim2.fromOffset(x, y)
							syncShadow()

							submenuScale.Scale = 0.85
							submenuCanvas.GroupTransparency = 1
							Tween(submenuCanvas, TweenInfo.new(0.18, Enum.EasingStyle.Sine), { GroupTransparency = 0 }):Play()
							Tween(submenuScale, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
						end
						local function closeSubmenu()
							Tween(submenuScale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.9 }):Play()
							local fade = Tween(submenuCanvas, TweenInfo.new(0.16, Enum.EasingStyle.Sine), { GroupTransparency = 1 })
							fade.Completed:Connect(function() submenuOverlay.Visible = false end)
							fade:Play()
						end

						gear.MouseButton1Click:Connect(openSubmenu)
						submenuOverlay.MouseButton1Click:Connect(closeSubmenu)
					end

					-- SideMenu: a drawer that slides out of the window's right edge.
					-- Opt-in like Submenu; if both are provided, SideMenu takes precedence.
					if type(Settings.SideMenu) == "function" then
						if type(Settings.Submenu) == "function" then
							warn("[Maclib] Toggle '" .. tostring(Settings.Name) .. "' has both Submenu and SideMenu; using SideMenu.")
						end

						-- shrink the label so it doesn't overlap the gear
						toggleName.Size = UDim2.new(1, -88, 0, 0)

						local drawerWidth = 260

						local gear = Instance.new("ImageButton")
						gear.Name = "SideMenuGear"
						gear.AnchorPoint = Vector2.new(1, 0.5)
						gear.Position = UDim2.new(1, -50, 0.5, 0)
						gear.Size = UDim2.fromOffset(22, 22)
						gear.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
						gear.BackgroundTransparency = 1
						gear.BorderSizePixel = 0
						gear.AutoButtonColor = false
						gear.Image = "rbxassetid://10734950309"
						gear.ImageColor3 = Color3.fromRGB(255, 255, 255)
						gear.ImageTransparency = 0.35
						gear.Parent = toggle

						local gearScale = Instance.new("UIScale")
						gearScale.Scale = 1
						gearScale.Parent = gear

						gear.MouseEnter:Connect(function()
							Tween(gear, TweenInfo.new(0.18, Enum.EasingStyle.Sine), { ImageTransparency = 0.0 }):Play()
							Tween(gearScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.12 }):Play()
						end)
						gear.MouseLeave:Connect(function()
							Tween(gear, TweenInfo.new(0.18, Enum.EasingStyle.Sine), { ImageTransparency = 0.35 }):Play()
							Tween(gearScale, TweenInfo.new(0.18, Enum.EasingStyle.Sine), { Scale = 1 }):Play()
						end)

						-- full-screen click-outside catcher (covers the window)
						local sideOverlay = Instance.new("TextButton")
						sideOverlay.Name = "SideMenuOverlay"
						sideOverlay.Size = UDim2.fromScale(1, 1)
						sideOverlay.BackgroundTransparency = 1
						sideOverlay.BorderSizePixel = 0
						sideOverlay.Text = ""
						sideOverlay.AutoButtonColor = false
						sideOverlay.Visible = false
						sideOverlay.ZIndex = 50
						sideOverlay.Parent = base

						-- The drawer literally slides OUT of the window's edge into the space
						-- beside it. Developers pick the side via Settings.SideMenuSide
						-- ("Left" or "Right"; defaults to "Left"). The CanvasGroup is the clip +
						-- fade region: its window-side edge is pinned to the matching window edge
						-- and it is made taller/wider than the panel so it only ever clips on the
						-- window side. That gives the "emerging from behind the edge" reveal while
						-- leaving the panel's outer rounded corners and stroke intact (the source
						-- of the earlier iffy edges).
						local sideRight = type(Settings.SideMenuSide) == "string"
							and string.lower(Settings.SideMenuSide) == "right"
						local overhang = 8 -- panel's window-side edge tucks this far past the window edge so its
						                    -- window-side corners clip flush instead of showing a rounded gap

						local sideCanvas = Instance.new("CanvasGroup")
						sideCanvas.Name = "SideMenuCanvas"
						sideCanvas.Size = UDim2.new(0, drawerWidth + 80, 1, 0) -- roomy on the off-window sides; clips only on the window side
						sideCanvas.BackgroundTransparency = 1
						sideCanvas.BorderSizePixel = 0
						sideCanvas.GroupTransparency = 1
						sideCanvas.ZIndex = 51
						sideCanvas.Parent = sideOverlay

						local closedPos, openPos
						local drawerPanel = Instance.new("Frame")
						drawerPanel.Name = "SideMenuPanel"
						if sideRight then
							-- canvas left edge sits on the window's right edge; drawer slides out to the right
							sideCanvas.AnchorPoint = Vector2.new(0, 0.5)
							sideCanvas.Position = UDim2.new(1, 0, 0.5, 0)
							drawerPanel.AnchorPoint = Vector2.new(0, 0.5)
							closedPos = UDim2.new(0, -(drawerWidth + 24), 0.5, 0) -- tucked behind the edge
							openPos = UDim2.new(0, -overhang, 0.5, 0)            -- slid out beside the window
						else
							-- canvas right edge sits on the window's left edge; drawer slides out to the left
							sideCanvas.AnchorPoint = Vector2.new(1, 0.5)
							sideCanvas.Position = UDim2.new(0, 0, 0.5, 0)
							drawerPanel.AnchorPoint = Vector2.new(1, 0.5)
							closedPos = UDim2.new(1, drawerWidth + 24, 0.5, 0) -- tucked behind the edge
							openPos = UDim2.new(1, overhang, 0.5, 0)           -- slid out beside the window
						end
						drawerPanel.Position = closedPos -- starts tucked behind the window edge
						drawerPanel.Size = UDim2.new(0, drawerWidth + overhang, 0.92, 0)
						drawerPanel.BackgroundColor3 = Color3.fromRGB(24, 24, 27)
						drawerPanel.BorderSizePixel = 0
						drawerPanel.Active = true
						drawerPanel.ZIndex = 2
						drawerPanel.Parent = sideCanvas

						local drawerCorner = Instance.new("UICorner")
						drawerCorner.CornerRadius = UDim.new(0, 8)
						drawerCorner.Parent = drawerPanel

						local drawerStroke = Instance.new("UIStroke")
						drawerStroke.Color = Color3.fromRGB(255, 255, 255)
						drawerStroke.Transparency = 0.86
						drawerStroke.Parent = drawerPanel

						-- content insets so text/scrollbar clear the clipped window-side overhang
						local headerX = sideRight and (16 + overhang) or 16 -- title/divider left inset
						local scrollX = sideRight and overhang or 0          -- scroll body left inset

						-- fixed header: title + reusable divider (insets account for the window-side overhang)
						local drawerTitle = Instance.new("TextLabel")
						drawerTitle.Name = "SideMenuTitle"
						drawerTitle.FontFace = Font.new(assets.interFont, Enum.FontWeight.SemiBold, Enum.FontStyle.Normal)
						drawerTitle.Text = Settings.Name or "Options"
						drawerTitle.RichText = true
						drawerTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
						drawerTitle.TextSize = 14
						drawerTitle.TextTransparency = 0.1
						drawerTitle.TextXAlignment = Enum.TextXAlignment.Left
						drawerTitle.TextYAlignment = Enum.TextYAlignment.Center
						drawerTitle.BackgroundTransparency = 1
						drawerTitle.BorderSizePixel = 0
						drawerTitle.Position = UDim2.new(0, headerX, 0, 14)
						drawerTitle.Size = UDim2.new(1, -40, 0, 16)
						drawerTitle.ZIndex = 3
						drawerTitle.Parent = drawerPanel

						local drawerHeaderDivider = Instance.new("Frame")
						drawerHeaderDivider.Name = "SideMenuHeaderDivider"
						drawerHeaderDivider.BackgroundTransparency = 1
						drawerHeaderDivider.BorderSizePixel = 0
						drawerHeaderDivider.Position = UDim2.new(0, headerX, 0, 38)
						drawerHeaderDivider.Size = UDim2.new(1, -40, 0, 2)
						drawerHeaderDivider.ZIndex = 3
						drawerHeaderDivider.Parent = drawerPanel
						buildAnimatedDividerLine(drawerHeaderDivider)

						-- scrolling body holds the populated controls (a drawer can be tall).
						-- Inset by the overhang on the window side so the scrollbar/content stay visible.
						local drawerScroll = Instance.new("ScrollingFrame")
						drawerScroll.Name = "SideMenuScroll"
						drawerScroll.Active = true
						drawerScroll.BackgroundTransparency = 1
						drawerScroll.BorderSizePixel = 0
						drawerScroll.Position = UDim2.new(0, scrollX, 0, 48)
						drawerScroll.Size = UDim2.new(1, -overhang, 1, -48)
						drawerScroll.CanvasSize = UDim2.new()
						drawerScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
						drawerScroll.ScrollBarThickness = 3
						drawerScroll.ScrollBarImageColor3 = Color3.fromRGB(120, 120, 120)
						drawerScroll.ScrollingDirection = Enum.ScrollingDirection.Y
						drawerScroll.ZIndex = 2
						drawerScroll.Parent = drawerPanel

						local drawerList = Instance.new("UIListLayout")
						drawerList.FillDirection = Enum.FillDirection.Vertical
						drawerList.Padding = UDim.new(0, 10)
						drawerList.SortOrder = Enum.SortOrder.LayoutOrder
						drawerList.Parent = drawerScroll

						local drawerPad = Instance.new("UIPadding")
						drawerPad.PaddingTop = UDim.new(0, 12)
						drawerPad.PaddingBottom = UDim.new(0, 16)
						drawerPad.PaddingLeft = UDim.new(0, 16)
						drawerPad.PaddingRight = UDim.new(0, 16)
						drawerPad.Parent = drawerScroll

						-- populate once, suppressing search registration for hidden controls
						suppressSearchable = true
						local side = TabFunctions:Section({}, drawerScroll)
						Settings.SideMenu(side)
						suppressSearchable = false

						local sideOpen = false
						local function openSideMenu()
							sideOpen = true
							sideOverlay.Visible = true
							drawerPanel.Position = closedPos
							sideCanvas.GroupTransparency = 1
							Tween(sideCanvas, TweenInfo.new(0.2, Enum.EasingStyle.Sine), { GroupTransparency = 0 }):Play()
							Tween(drawerPanel, TweenInfo.new(0.34, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
								Position = openPos
							}):Play()
						end
						local function closeSideMenu()
							if not sideOpen then return end
							sideOpen = false
							Tween(drawerPanel, TweenInfo.new(0.26, Enum.EasingStyle.Quart, Enum.EasingDirection.In), {
								Position = closedPos
							}):Play()
							local fade = Tween(sideCanvas, TweenInfo.new(0.24, Enum.EasingStyle.Sine), { GroupTransparency = 1 })
							fade.Completed:Connect(function()
								if not sideOpen then sideOverlay.Visible = false end
							end)
							fade:Play()
						end

						gear.MouseButton1Click:Connect(function()
							if sideOpen then closeSideMenu() else openSideMenu() end
						end)
						sideOverlay.MouseButton1Click:Connect(closeSideMenu)
					end

					local TweenSettings = {
						Info = TweenInfo.new(0.2, Enum.EasingStyle.Sine),

						EnabledColors = {Toggle = Color3.fromRGB(87, 86, 86), ToggleHead = Color3.fromRGB(255, 255, 255)},
						DisabledColors = {Toggle = Color3.fromRGB(61, 61, 61), ToggleHead = Color3.fromRGB(91, 91, 91)},

						EnabledPosition = UDim2.new(1, 0, 0.5, 0),
						DisabledPosition = UDim2.new(0.5, 0, 0.5, 0),
					}

					local function ToggleState(State)
						if State then
							Tween(toggle1, TweenSettings.Info, {
								BackgroundColor3 = TweenSettings.EnabledColors.Toggle
							}):Play()

							Tween(togglerHead, TweenSettings.Info, {
								ImageColor3 = TweenSettings.EnabledColors.ToggleHead
							}):Play()

							Tween(togglerHead, TweenSettings.Info, {
								Position = TweenSettings.EnabledPosition
							}):Play()
						else
							Tween(toggle1, TweenSettings.Info, {
								BackgroundColor3 = TweenSettings.DisabledColors.Toggle
							}):Play()

							Tween(togglerHead, TweenSettings.Info, {
								ImageColor3 = TweenSettings.DisabledColors.ToggleHead
							}):Play()

							Tween(togglerHead, TweenSettings.Info, {
								Position = TweenSettings.DisabledPosition
							}):Play()
						end
						
						ToggleFunctions.State = State
					end

					local togglebool = Settings.Default
					ToggleState(togglebool)

					local function Toggle()
						togglebool = not togglebool
						ToggleState(togglebool)
						if Settings.Callback then
							Settings.Callback(togglebool)
						end
					end

					toggle1.MouseButton1Click:Connect(Toggle)
					toggleRowInteract.MouseButton1Click:Connect(Toggle)

					function ToggleFunctions:Toggle()
						Toggle()
					end
					function ToggleFunctions:UpdateState(State)
						togglebool = State
						ToggleState(togglebool)
						if Settings.Callback then
							Settings.Callback(togglebool)
						end
					end
					function ToggleFunctions:GetState()
						return togglebool
					end
					function ToggleFunctions:UpdateName(Name)
						toggleName.Text = Name
					end
					function ToggleFunctions:SetVisibility(State)
						toggle.Visible = State
					end
					return ToggleFunctions
				end

				function SectionFunctions:Slider(Settings)
					Settings = Settings or {}
					Settings.Minimum = tonumber(Settings.Minimum or Settings.Min) or 0
					Settings.Maximum = tonumber(Settings.Maximum or Settings.Max) or 100
					if Settings.Maximum < Settings.Minimum then
						Settings.Minimum, Settings.Maximum = Settings.Maximum, Settings.Minimum
					end
					Settings.Default = tonumber(Settings.Default or Settings.Value) or Settings.Minimum
					Settings.Default = math.clamp(Settings.Default, Settings.Minimum, Settings.Maximum)
					Settings.DisplayMethod = Settings.DisplayMethod or "Value"
					local SliderFunctions = {}
					local slider = Instance.new("Frame")
					slider.Name = "Slider"
					slider.AutomaticSize = Enum.AutomaticSize.Y
					slider.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					slider.BackgroundTransparency = 1
					slider.BorderColor3 = Color3.fromRGB(0, 0, 0)
					slider.BorderSizePixel = 0
					slider.Size = UDim2.new(1, 0, 0, 38)
					slider.Parent = section
					addSearchable(Settings.Name, "Slider", slider)

					local sliderUIListLayout = Instance.new("UIListLayout")
					sliderUIListLayout.Name = "SliderUIListLayout"
					sliderUIListLayout.Padding = UDim.new(0, 6)
					sliderUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
					sliderUIListLayout.Parent = slider

					local sliderUIPadding = Instance.new("UIPadding")
					sliderUIPadding.Name = "SliderUIPadding"
					sliderUIPadding.PaddingTop = UDim.new(0, 3)
					sliderUIPadding.Parent = slider

					local sliderName = Instance.new("TextLabel")
					sliderName.Name = "SliderName"
					sliderName.FontFace = Font.new(
						assets.interFont,
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					sliderName.Text = Settings.Name
					sliderName.RichText = true
					sliderName.TextColor3 = Color3.fromRGB(255, 255, 255)
					sliderName.TextSize = 13
					sliderName.TextTransparency = 0.5
					sliderName.TextTruncate = Enum.TextTruncate.AtEnd
					sliderName.TextXAlignment = Enum.TextXAlignment.Left
					sliderName.TextYAlignment = Enum.TextYAlignment.Top
					sliderName.AnchorPoint = Vector2.new(0, 0)
					sliderName.AutomaticSize = Enum.AutomaticSize.XY
					sliderName.LayoutOrder = 0
					sliderName.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					sliderName.BackgroundTransparency = 1
					sliderName.BorderColor3 = Color3.fromRGB(0, 0, 0)
					sliderName.BorderSizePixel = 0
					sliderName.Position = UDim2.fromScale(0, 0)
					sliderName.Parent = slider

					local sliderElements = Instance.new("Frame")
					sliderElements.Name = "SliderElements"
					sliderElements.AnchorPoint = Vector2.new(0, 0)
					sliderElements.LayoutOrder = 1
					sliderElements.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					sliderElements.BackgroundTransparency = 1
					sliderElements.BorderColor3 = Color3.fromRGB(0, 0, 0)
					sliderElements.BorderSizePixel = 0
					sliderElements.Position = UDim2.fromScale(0, 0)
					sliderElements.Size = UDim2.new(1, 0, 0, 21)

					local sliderValue = Instance.new("TextBox")
					sliderValue.Name = "SliderValue"
					sliderValue.FontFace = Font.new(
						assets.interFont,
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					sliderValue.Text = "100%"
					sliderValue.TextColor3 = Color3.fromRGB(255, 255, 255)
					sliderValue.TextSize = 12
					sliderValue.TextTransparency = 0.4
					sliderValue.TextTruncate = Enum.TextTruncate.AtEnd
					sliderValue.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					sliderValue.BackgroundTransparency = 0.95
					sliderValue.BorderColor3 = Color3.fromRGB(0, 0, 0)
					sliderValue.BorderSizePixel = 0
					sliderValue.LayoutOrder = 1
					sliderValue.Position = UDim2.fromScale(-0.0789, 0.171)
					sliderValue.Size = UDim2.fromOffset(41, 21)

					local sliderValueUICorner = Instance.new("UICorner")
					sliderValueUICorner.Name = "SliderValueUICorner"
					sliderValueUICorner.CornerRadius = UDim.new(0, 3)
					sliderValueUICorner.Parent = sliderValue

					local sliderValueUIStroke = Instance.new("UIStroke")
					sliderValueUIStroke.Name = "SliderValueUIStroke"
					sliderValueUIStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					sliderValueUIStroke.Color = Color3.fromRGB(255, 255, 255)
					sliderValueUIStroke.Transparency = 0.9
					sliderValueUIStroke.Parent = sliderValue

					local sliderValueUIPadding = Instance.new("UIPadding")
					sliderValueUIPadding.Name = "SliderValueUIPadding"
					sliderValueUIPadding.PaddingLeft = UDim.new(0, 2)
					sliderValueUIPadding.PaddingRight = UDim.new(0, 2)
					sliderValueUIPadding.Parent = sliderValue

					sliderValue.Parent = sliderElements

					local sliderElementsUIListLayout = Instance.new("UIListLayout")
					sliderElementsUIListLayout.Name = "SliderElementsUIListLayout"
					sliderElementsUIListLayout.Padding = UDim.new(0, 20)
					sliderElementsUIListLayout.FillDirection = Enum.FillDirection.Horizontal
					sliderElementsUIListLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
					sliderElementsUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
					sliderElementsUIListLayout.VerticalAlignment = Enum.VerticalAlignment.Center
					sliderElementsUIListLayout.Parent = sliderElements

					local sliderBar = Instance.new("ImageLabel")
					sliderBar.Name = "SliderBar"
					sliderBar.Image = "rbxassetid://18772615246"
					sliderBar.ImageColor3 = Color3.fromRGB(87, 86, 86)
					sliderBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					sliderBar.BackgroundTransparency = 1
					sliderBar.BorderColor3 = Color3.fromRGB(0, 0, 0)
					sliderBar.BorderSizePixel = 0
					sliderBar.Position = UDim2.fromScale(0.219, 0.457)
					sliderBar.Size = UDim2.fromOffset(123, 3)

					local sliderHead = Instance.new("ImageButton")
					sliderHead.Name = "SliderHead"
					sliderHead.Image = "rbxassetid://18772834246"
					sliderHead.AnchorPoint = Vector2.new(0.5, 0.5)
					sliderHead.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					sliderHead.BackgroundTransparency = 1
					sliderHead.BorderColor3 = Color3.fromRGB(0, 0, 0)
					sliderHead.BorderSizePixel = 0
					sliderHead.Position = UDim2.fromScale(1, 0.5)
					sliderHead.Size = UDim2.fromOffset(12, 12)
					sliderHead.Parent = sliderBar

					sliderBar.Parent = sliderElements

					local sliderElementsUIPadding = Instance.new("UIPadding")
					sliderElementsUIPadding.Name = "SliderElementsUIPadding"
					sliderElementsUIPadding.PaddingTop = UDim.new(0, 0)
					sliderElementsUIPadding.Parent = sliderElements

					sliderElements.Parent = slider

					local dragging = false

					local DisplayMethods = {
						Hundredths = function(sliderValue)
							return string.format("%.2f", sliderValue)
						end,
						Tenths = function(sliderValue)
							return string.format("%.1f", sliderValue)
						end,
						Round = function(sliderValue)
							return tostring(math.round(sliderValue))
						end,
						Degrees = function(sliderValue)
							return tostring(math.round(sliderValue)) .. "°"
						end,
						Percent = function(sliderValue)
							local range = Settings.Maximum - Settings.Minimum
							local percentage = range == 0 and 0 or (sliderValue - Settings.Minimum) / range * 100
							return tostring(math.round(percentage)) .. "%"
						end,
						Value = function(sliderValue)
							return tostring(sliderValue)
						end
					}

					-- DisplayMethod used to be mandatory. Keep old values working while
					-- defaulting safely for examples and compatibility wrappers.
					local function FormatSliderValue(value)
						local formatter = DisplayMethods[tostring(Settings.DisplayMethod or "Value")] or DisplayMethods.Value
						if type(formatter) ~= "function" then return tostring(value) end
						local ok, result = pcall(formatter, value)
						return ok and tostring(result) or tostring(value)
					end
					local finalValue

					local function SetValue(val, ignorecallback)
						local posXScale
						local minimum = tonumber(Settings.Minimum) or 0
						local maximum = tonumber(Settings.Maximum) or 100
						if maximum < minimum then minimum, maximum = maximum, minimum end
						local range = maximum - minimum

						if typeof(val) == "Instance" then
							local input = val
							local width = math.max(sliderBar.AbsoluteSize.X, 1)
							posXScale = math.clamp((input.Position.X - sliderBar.AbsolutePosition.X) / width, 0, 1)
						else
							local value = math.clamp(tonumber(val) or minimum, minimum, maximum)
							posXScale = range == 0 and 0 or math.clamp((value - minimum) / range, 0, 1)
						end

						local pos = UDim2.new(posXScale, 0, 0.5, 0)
						sliderHead.Position = pos

						finalValue = posXScale * range + minimum
						sliderValue.Text = FormatSliderValue(finalValue)

						if not ignorecallback then
							task.spawn(function()
								if Settings.Callback then
									Settings.Callback(finalValue)
								end
							end)
						end
						
						SliderFunctions.Value = finalValue
					end

					SetValue(Settings.Default ~= nil and Settings.Default or Settings.Minimum or 0, true)

					sliderHead.InputBegan:Connect(function(input)
						if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
							dragging = true
							SetValue(input)
						end
					end)

					sliderHead.InputEnded:Connect(function(input)
						if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
							dragging = false
						end
					end)

					sliderValue.FocusLost:Connect(function(enterPressed)
						local inputText = sliderValue.Text
						local value, isPercent = inputText:match("^(%-?%d+%.?%d*)(%%?)$")

						if value then
							value = tonumber(value)
							isPercent = isPercent == "%"

							if isPercent then
								value = Settings.Minimum + (value / 100) * (Settings.Maximum - Settings.Minimum)
							end

							local newValue = math.clamp(value, Settings.Minimum, Settings.Maximum)
							SetValue(newValue)
						else
							sliderValue.Text = FormatSliderValue(finalValue or Settings.Default or Settings.Minimum or 0)
						end
					end)

					UserInputService.InputChanged:Connect(function(input)
						if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
							SetValue(input)
						end
					end)

					local function updateSliderBarSize()
						local padding = sliderElementsUIListLayout.Padding.Offset
						local sliderValueWidth = sliderValue.AbsoluteSize.X
						local totalWidth = sliderElements.AbsoluteSize.X

						local newBarWidth = totalWidth - (padding + sliderValueWidth)
						sliderBar.Size = UDim2.new(sliderBar.Size.X.Scale, newBarWidth, sliderBar.Size.Y.Scale, sliderBar.Size.Y.Offset)
					end

					updateSliderBarSize()

					sliderName:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateSliderBarSize)
					section:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateSliderBarSize)

					function SliderFunctions:UpdateName(Name)
						sliderName.Text = tostring(Name or "")
					end
					function SliderFunctions:SetVisibility(State)
						slider.Visible = State
					end
					function SliderFunctions:UpdateValue(Value)
						SetValue(Value)
					end
					function SliderFunctions:GetValue()
						return finalValue
					end
					attachTooltip(slider, Settings.Tooltip)
					return SliderFunctions
				end

				function SectionFunctions:Input(Settings)
					local InputFunctions = {}
					local input = Instance.new("Frame")
					input.Name = "Input"
					input.AutomaticSize = Enum.AutomaticSize.Y
					input.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					input.BackgroundTransparency = 1
					input.BorderColor3 = Color3.fromRGB(0, 0, 0)
					input.BorderSizePixel = 0
					input.Size = UDim2.new(1, 0, 0, 38)
					input.Parent = section
					addSearchable(Settings.Name, "Input", input)

					local inputUIListLayout = Instance.new("UIListLayout")
					inputUIListLayout.Name = "InputUIListLayout"
					inputUIListLayout.Padding = UDim.new(0, 6)
					inputUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
					inputUIListLayout.Parent = input

					local inputUIPadding = Instance.new("UIPadding")
					inputUIPadding.Name = "InputUIPadding"
					inputUIPadding.PaddingTop = UDim.new(0, 2)
					inputUIPadding.Parent = input

					local inputName = Instance.new("TextLabel")
					inputName.Name = "InputName"
					inputName.FontFace = Font.new(
						assets.interFont,
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					inputName.Text = Settings.Name
					inputName.RichText = true
					inputName.TextColor3 = Color3.fromRGB(255, 255, 255)
					inputName.TextSize = 13
					inputName.TextTransparency = 0.5
					inputName.TextTruncate = Enum.TextTruncate.AtEnd
					inputName.TextXAlignment = Enum.TextXAlignment.Left
					inputName.TextYAlignment = Enum.TextYAlignment.Top
					inputName.AnchorPoint = Vector2.new(0, 0)
					inputName.AutomaticSize = Enum.AutomaticSize.XY
					inputName.LayoutOrder = 0
					inputName.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					inputName.BackgroundTransparency = 1
					inputName.BorderColor3 = Color3.fromRGB(0, 0, 0)
					inputName.BorderSizePixel = 0
					inputName.Position = UDim2.fromScale(0, 0)
					inputName.Parent = input

					local inputBox = Instance.new("TextBox")
					inputBox.Name = "InputBox"
					inputBox.FontFace = Font.new(
						assets.interFont,
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					inputBox.Text = ""
					inputBox.TextColor3 = Color3.fromRGB(255, 255, 255)
					inputBox.TextSize = 14
					inputBox.TextTransparency = 0.2
					inputBox.TextXAlignment = Enum.TextXAlignment.Left
					inputBox.AnchorPoint = Vector2.new(0, 0)
					inputBox.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					inputBox.BackgroundTransparency = 0.95
					inputBox.BorderColor3 = Color3.fromRGB(0, 0, 0)
					inputBox.BorderSizePixel = 0
					inputBox.ClipsDescendants = true
					inputBox.LayoutOrder = 1
					inputBox.Position = UDim2.fromScale(0, 0)
					inputBox.Size = UDim2.new(1, 0, 0, 36)

					local inputBoxUICorner = Instance.new("UICorner")
					inputBoxUICorner.Name = "InputBoxUICorner"
					inputBoxUICorner.CornerRadius = UDim.new(0, 3)
					inputBoxUICorner.Parent = inputBox

					local inputBoxUIStroke = Instance.new("UIStroke")
					inputBoxUIStroke.Name = "InputBoxUIStroke"
					inputBoxUIStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					inputBoxUIStroke.Color = Color3.fromRGB(255, 255, 255)
					inputBoxUIStroke.Transparency = 0.9
					inputBoxUIStroke.Parent = inputBox

					local inputBoxUIPadding = Instance.new("UIPadding")
					inputBoxUIPadding.Name = "InputBoxUIPadding"
					inputBoxUIPadding.PaddingLeft = UDim.new(0, 10)
					inputBoxUIPadding.PaddingRight = UDim.new(0, 10)
					inputBoxUIPadding.Parent = inputBox

					inputBox.Parent = input

					local Input = input
					local InputBox = inputBox
					local InputName = inputName

					local CharacterSubs = {
						All = function(value)
							return value
						end,
						Numeric = function(value)
							return value:match("^%-?%d*$") and value or value:gsub("[^%d-]", ""):gsub("(%-)", function(match, pos, original)
								if pos == 1 then
									return match
								else
									return ""
								end
							end)
						end,
						Alphabetic = function(value)
							return value:gsub("[^a-zA-Z ]", "")
						end,
					}

					local AcceptedCharacters = CharacterSubs[Settings.AcceptedCharacters] or CharacterSubs.All

					-- accent focus glow
					InputBox.Focused:Connect(function()
						Tween(inputBoxUIStroke, TweenInfo.new(0.18, Enum.EasingStyle.Sine), {
							Color = accentColor,
							Transparency = 0.25
						}):Play()
					end)

					InputBox.FocusLost:Connect(function()
						Tween(inputBoxUIStroke, TweenInfo.new(0.18, Enum.EasingStyle.Sine), {
							Color = Color3.fromRGB(255, 255, 255),
							Transparency = 0.9
						}):Play()
						local inputText = InputBox.Text
						local filteredText = AcceptedCharacters(inputText)
						InputBox.Text = filteredText
						task.spawn(function()
							if Settings.Callback then
								Settings.Callback(filteredText)
							end
						end)
					end)
					InputBox.Text = Settings.Default or ""
					InputBox.PlaceholderText = Settings.Placeholder or ""

					InputBox:GetPropertyChangedSignal("Text"):Connect(function()
						InputBox.Text = AcceptedCharacters(InputBox.Text)
						if Settings.onChanged then
							Settings.onChanged(InputBox.Text)
						end
						InputFunctions.Text = InputBox.Text
					end)

					function InputFunctions:UpdateName(Name)
						inputName.Text = Name
					end
					function InputFunctions:SetVisibility(State)
						input.Visible = State
					end
					function InputFunctions:GetInput()
						return InputBox.Text
					end
					function InputFunctions:UpdatePlaceholder(Placeholder)
						inputBox.PlaceholderText = Placeholder
					end
					function InputFunctions:UpdateText(Text)
						inputBox.Text = Text
					end
					attachTooltip(input, Settings.Tooltip)
					return InputFunctions
				end

				function SectionFunctions:Keybind(Settings)
					local KeybindFunctions = {}
					local keybind = Instance.new("Frame")
					keybind.Name = "Keybind"
					keybind.AutomaticSize = Enum.AutomaticSize.Y
					keybind.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					keybind.BackgroundTransparency = 1
					keybind.BorderColor3 = Color3.fromRGB(0, 0, 0)
					keybind.BorderSizePixel = 0
					keybind.Size = UDim2.new(1, 0, 0, 38)
					keybind.Parent = section
					addSearchable(Settings.Name, "Keybind", keybind)

					local keybindName = Instance.new("TextLabel")
					keybindName.Name = "KeybindName"
					keybindName.FontFace = Font.new(
						assets.interFont,
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					keybindName.Text = Settings.Name
					keybindName.RichText = true
					keybindName.TextColor3 = Color3.fromRGB(255, 255, 255)
					keybindName.TextSize = 13
					keybindName.TextTransparency = 0.5
					keybindName.TextTruncate = Enum.TextTruncate.AtEnd
					keybindName.TextXAlignment = Enum.TextXAlignment.Left
					keybindName.TextYAlignment = Enum.TextYAlignment.Top
					keybindName.AnchorPoint = Vector2.new(0, 0.5)
					keybindName.AutomaticSize = Enum.AutomaticSize.XY
					keybindName.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					keybindName.BackgroundTransparency = 1
					keybindName.BorderColor3 = Color3.fromRGB(0, 0, 0)
					keybindName.BorderSizePixel = 0
					keybindName.Position = UDim2.fromScale(0, 0.5)
					keybindName.Parent = keybind

					local binderBox = Instance.new("TextBox")
					binderBox.Name = "BinderBox"
					binderBox.CursorPosition = -1
					binderBox.FontFace = Font.new(
						assets.interFont,
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					binderBox.PlaceholderText = "..."
					binderBox.Text = ""
					binderBox.TextColor3 = Color3.fromRGB(255, 255, 255)
					binderBox.TextSize = 12
					binderBox.TextTransparency = 0.4
					binderBox.AnchorPoint = Vector2.new(1, 0.5)
					binderBox.AutomaticSize = Enum.AutomaticSize.X
					binderBox.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					binderBox.BackgroundTransparency = 0.95
					binderBox.BorderColor3 = Color3.fromRGB(0, 0, 0)
					binderBox.BorderSizePixel = 0
					binderBox.ClipsDescendants = true
					binderBox.LayoutOrder = 1
					binderBox.Position = UDim2.fromScale(1, 0.5)
					binderBox.Size = UDim2.fromOffset(21, 21)

					local binderBoxUICorner = Instance.new("UICorner")
					binderBoxUICorner.Name = "BinderBoxUICorner"
					binderBoxUICorner.CornerRadius = UDim.new(0, 3)
					binderBoxUICorner.Parent = binderBox

					local binderBoxUIStroke = Instance.new("UIStroke")
					binderBoxUIStroke.Name = "BinderBoxUIStroke"
					binderBoxUIStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					binderBoxUIStroke.Color = Color3.fromRGB(255, 255, 255)
					binderBoxUIStroke.Transparency = 0.9
					binderBoxUIStroke.Parent = binderBox

					local binderBoxUIPadding = Instance.new("UIPadding")
					binderBoxUIPadding.Name = "BinderBoxUIPadding"
					binderBoxUIPadding.PaddingLeft = UDim.new(0, 5)
					binderBoxUIPadding.PaddingRight = UDim.new(0, 5)
					binderBoxUIPadding.Parent = binderBox

					local binderBoxUISizeConstraint = Instance.new("UISizeConstraint")
					binderBoxUISizeConstraint.Name = "BinderBoxUISizeConstraint"
					binderBoxUISizeConstraint.Parent = binderBox

					binderBox.Parent = keybind

					local focused
					local binded = Settings.Default
					if binded then
						binderBox.Text = binded.Name
					end

					binderBox.Focused:Connect(function()
						focused = true
					end)
					binderBox.FocusLost:Connect(function()
						focused = false
					end)
				
					UserInputService.InputEnded:Connect(function(inp)
						if macLib ~= nil then
							if focused and inp.KeyCode.Name ~= "Unknown" then
								binded = inp.KeyCode
								KeybindFunctions.Bind = binded
								binderBox.Text = inp.KeyCode.Name
								binderBox:ReleaseFocus()
								if Settings.onBinded then
									Settings.onBinded(binded)
								end
							elseif inp.KeyCode == binded then
								if Settings.Callback then
									Settings.Callback(binded)
								end
							end
						end
					end)
					function KeybindFunctions:Bind(Key)
						binded = Key
						binderBox.Text = Key.Name
					end
					function KeybindFunctions:Unbind()
						binded = nil
						binderBox.Text = ""
					end
					function KeybindFunctions:GetBind()
						return binded
					end
					function KeybindFunctions:UpdateName(Name)
						keybindName = Name
					end
					function KeybindFunctions:SetVisibility(State)
						keybind.Visible = State
					end
					attachTooltip(keybind, Settings.Tooltip)
					return KeybindFunctions
				end

				function SectionFunctions:Dropdown(Settings)
					local DropdownFunctions = {}
					local Selected = {}
					local OptionObjs = {}

					local dropdown = Instance.new("Frame")
					dropdown.Name = "Dropdown"
					dropdown.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					dropdown.BackgroundTransparency = 0.985
					dropdown.BorderColor3 = Color3.fromRGB(0, 0, 0)
					dropdown.BorderSizePixel = 0
					dropdown.Size = UDim2.new(1, 0, 0, 38)
					dropdown.Parent = section
					addSearchable(Settings.Name, "Dropdown", dropdown)
					dropdown.ClipsDescendants = true
					
					local dropdownUIPadding = Instance.new("UIPadding")
					dropdownUIPadding.Name = "DropdownUIPadding"
					dropdownUIPadding.PaddingLeft = UDim.new(0, 15)
					dropdownUIPadding.PaddingRight = UDim.new(0, 15)
					dropdownUIPadding.Parent = dropdown

					local interact = Instance.new("TextButton")
					interact.Name = "Interact"
					interact.FontFace = Font.new("rbxasset://fonts/families/SourceSansPro.json")
					interact.Text = ""
					interact.TextColor3 = Color3.fromRGB(0, 0, 0)
					interact.TextSize = 14
					interact.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					interact.BackgroundTransparency = 1
					interact.BorderColor3 = Color3.fromRGB(0, 0, 0)
					interact.BorderSizePixel = 0
					interact.Size = UDim2.new(1, 0, 0, 38)
					interact.Parent = dropdown

					local dropdownName = Instance.new("TextLabel")
					dropdownName.Name = "DropdownName"
					dropdownName.FontFace = Font.new(
						assets.interFont,
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					dropdownName.Text = Settings.Name
					dropdownName.RichText = true
					dropdownName.TextColor3 = Color3.fromRGB(255, 255, 255)
					dropdownName.TextSize = 13
					dropdownName.TextTransparency = 0.5
					dropdownName.TextTruncate = Enum.TextTruncate.SplitWord
					dropdownName.TextXAlignment = Enum.TextXAlignment.Left
					dropdownName.AutomaticSize = Enum.AutomaticSize.Y
					dropdownName.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					dropdownName.BackgroundTransparency = 1
					dropdownName.BorderColor3 = Color3.fromRGB(0, 0, 0)
					dropdownName.BorderSizePixel = 0
					dropdownName.Size = UDim2.new(1, -20, 0, 38)
					dropdownName.Parent = dropdown

					local dropdownUIStroke = Instance.new("UIStroke")
					dropdownUIStroke.Name = "DropdownUIStroke"
					dropdownUIStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					dropdownUIStroke.Color = Color3.fromRGB(255, 255, 255)
					dropdownUIStroke.Transparency = 0.95
					dropdownUIStroke.Parent = dropdown

					local dropdownUICorner = Instance.new("UICorner")
					dropdownUICorner.Name = "DropdownUICorner"
					dropdownUICorner.CornerRadius = UDim.new(0, 4)
					dropdownUICorner.Parent = dropdown

					local dropdownImage = Instance.new("ImageLabel")
					dropdownImage.Name = "DropdownImage"
					dropdownImage.Image = "rbxassetid://18865373378"
					dropdownImage.ImageTransparency = 0.5
					dropdownImage.AnchorPoint = Vector2.new(1, 0)
					dropdownImage.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					dropdownImage.BackgroundTransparency = 1
					dropdownImage.BorderColor3 = Color3.fromRGB(0, 0, 0)
					dropdownImage.BorderSizePixel = 0
					dropdownImage.Position = UDim2.new(1, 0, 0, 12)
					dropdownImage.Size = UDim2.fromOffset(14, 14)
					dropdownImage.Parent = dropdown

					local dropdownFrame = Instance.new("Frame")
					dropdownFrame.Name = "DropdownFrame"
					dropdownFrame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					dropdownFrame.BackgroundTransparency = 1
					dropdownFrame.BorderColor3 = Color3.fromRGB(0, 0, 0)
					dropdownFrame.BorderSizePixel = 0
					dropdownFrame.ClipsDescendants = true
					dropdownFrame.Size = UDim2.fromScale(1, 1)
					dropdownFrame.Visible = false
					dropdownFrame.AutomaticSize = Enum.AutomaticSize.Y

					local dropdownFrameUIPadding = Instance.new("UIPadding")
					dropdownFrameUIPadding.Name = "DropdownFrameUIPadding"
					dropdownFrameUIPadding.PaddingTop = UDim.new(0, 38)
					dropdownFrameUIPadding.PaddingBottom = UDim.new(0, 10)
					dropdownFrameUIPadding.Parent = dropdownFrame

					local dropdownFrameUIListLayout = Instance.new("UIListLayout")
					dropdownFrameUIListLayout.Name = "DropdownFrameUIListLayout"
					dropdownFrameUIListLayout.Padding = UDim.new(0, 5)
					dropdownFrameUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
					dropdownFrameUIListLayout.Parent = dropdownFrame
					
					local search = Instance.new("Frame")
					search.Name = "Search"
					search.BackgroundColor3 = Color3.fromRGB(18, 19, 23)
					search.BackgroundTransparency = 0.18
					search.BorderColor3 = Color3.fromRGB(0, 0, 0)
					search.BorderSizePixel = 0
					search.LayoutOrder = -1
					search.Size = UDim2.new(1, 0, 0, 36)
					search.Parent = dropdownFrame
					-- Search is part of every dropdown, including controls created
					-- directly through the native API instead of the compat wrapper.
					search.Visible = true

					local sectionUICorner = Instance.new("UICorner")
					sectionUICorner.Name = "SectionUICorner"
					sectionUICorner.CornerRadius = UDim.new(0, 8)
					sectionUICorner.Parent = search

					local searchStroke = Instance.new("UIStroke")
					searchStroke.Name = "SearchStroke"
					searchStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					searchStroke.Color = Color3.fromRGB(255, 255, 255)
					searchStroke.Transparency = 0.84
					searchStroke.Thickness = 1
					searchStroke.Parent = search

					local searchIcon = Instance.new("ImageLabel")
					searchIcon.Name = "SearchIcon"
					searchIcon.Image = assets.searchIcon
					searchIcon.ImageColor3 = Color3.fromRGB(235, 237, 242)
					searchIcon.ImageTransparency = 0.38
					searchIcon.AnchorPoint = Vector2.new(0, 0.5)
					searchIcon.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					searchIcon.BackgroundTransparency = 1
					searchIcon.BorderColor3 = Color3.fromRGB(0, 0, 0)
					searchIcon.BorderSizePixel = 0
					searchIcon.Position = UDim2.fromScale(0, 0.5)
					searchIcon.Size = UDim2.fromOffset(14, 14)
					searchIcon.Parent = search

					local uIPadding = Instance.new("UIPadding")
					uIPadding.Name = "UIPadding"
					uIPadding.PaddingLeft = UDim.new(0, 12)
					uIPadding.PaddingRight = UDim.new(0, 12)
					uIPadding.Parent = search

					local searchBox = Instance.new("TextBox")
					searchBox.Name = "SearchBox"
					searchBox.CursorPosition = -1
					searchBox.FontFace = Font.new(
						assets.interFont,
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					searchBox.ClearTextOnFocus = false
					searchBox.PlaceholderColor3 = Color3.fromRGB(155, 158, 168)
					searchBox.PlaceholderText = "Search options..."
					searchBox.Text = ""
					searchBox.TextColor3 = Color3.fromRGB(238, 240, 245)
					searchBox.TextSize = 13
					searchBox.TextXAlignment = Enum.TextXAlignment.Left
					searchBox.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					searchBox.BackgroundTransparency = 1
					searchBox.BorderColor3 = Color3.fromRGB(0, 0, 0)
					searchBox.BorderSizePixel = 0
					searchBox.Size = UDim2.fromScale(1, 1)
					
					local function CalculateDropdownSize()
						local totalHeight = 0
						local visibleChildrenCount = 0
						local padding = dropdownFrameUIPadding.PaddingTop.Offset + dropdownFrameUIPadding.PaddingBottom.Offset

						for _, v in pairs(dropdownFrame:GetChildren()) do
							if not v:IsA("UIComponent") and v.Visible then
								totalHeight += v.AbsoluteSize.Y
								visibleChildrenCount += 1
							end
						end

						local spacing = dropdownFrameUIListLayout.Padding.Offset * (visibleChildrenCount - 1)

						return totalHeight + spacing + padding
					end

					local function findOption()
						local searchTerm = searchBox.Text:lower()

						for _, v in pairs(OptionObjs) do
							local optionText = v.NameLabel.Text:lower()
							local isVisible = string.find(optionText, searchTerm) ~= nil

							if v.Button.Visible ~= isVisible then
								v.Button.Visible = isVisible
							end
						end

						dropdown.Size = UDim2.new(1, 0, 0, CalculateDropdownSize())
					end

					searchBox:GetPropertyChangedSignal("Text"):Connect(findOption)

					local uIPadding1 = Instance.new("UIPadding")
					uIPadding1.Name = "UIPadding"
					uIPadding1.PaddingLeft = UDim.new(0, 24)
					uIPadding1.Parent = searchBox

					searchBox.Parent = search

					searchBox.Focused:Connect(function()
						Tween(searchStroke, TweenInfo.new(0.15, Enum.EasingStyle.Quad), {
							Transparency = 0.58,
						}):Play()
					end)
					searchBox.FocusLost:Connect(function()
						Tween(searchStroke, TweenInfo.new(0.15, Enum.EasingStyle.Quad), {
							Transparency = 0.84,
						}):Play()
					end)
					
					local tweensettings = {
						duration = 0.2,
						easingStyle = Enum.EasingStyle.Quint,
						transparencyIn = 0.2,
						transparencyOut = 0.5,
						checkSizeIncrease = 12,
						checkSizeDecrease = -13,
						waitTime = 1
					}
					
					local function Toggle(optionName, State)
						local option = OptionObjs[optionName]

						if not option then return end

						local checkmark = option.Checkmark
						local optionNameLabel = option.NameLabel

						if State then
							if Settings.Multi then
								if not table.find(Selected, optionName) then
									table.insert(Selected, optionName)
									DropdownFunctions.Value = Selected
								end
							else
								for name, opt in pairs(OptionObjs) do
									if name ~= optionName then
										Tween(opt.Checkmark, TweenInfo.new(tweensettings.duration, tweensettings.easingStyle), {
											Size = UDim2.new(opt.Checkmark.Size.X.Scale, tweensettings.checkSizeDecrease, opt.Checkmark.Size.Y.Scale, opt.Checkmark.Size.Y.Offset)
										}):Play()
										Tween(opt.NameLabel, TweenInfo.new(tweensettings.duration, tweensettings.easingStyle), {
											TextTransparency = tweensettings.transparencyOut
										}):Play()
										opt.Checkmark.TextTransparency = 1
									end
								end
								Selected = {optionName}
								DropdownFunctions.Value = Selected[1]
							end
							Tween(checkmark, TweenInfo.new(tweensettings.duration, tweensettings.easingStyle), {
								Size = UDim2.new(checkmark.Size.X.Scale, tweensettings.checkSizeIncrease, checkmark.Size.Y.Scale, checkmark.Size.Y.Offset)
							}):Play()
							Tween(optionNameLabel, TweenInfo.new(tweensettings.duration, tweensettings.easingStyle), {
								TextTransparency = tweensettings.transparencyIn
							}):Play()
							checkmark.TextTransparency = 0
						else
							if Settings.Multi then
								local idx = table.find(Selected, optionName)
								if idx then
									table.remove(Selected, idx)
								end
							else
								Selected = {}
							end
							Tween(checkmark, TweenInfo.new(tweensettings.duration, tweensettings.easingStyle), {
								Size = UDim2.new(checkmark.Size.X.Scale, tweensettings.checkSizeDecrease, checkmark.Size.Y.Scale, checkmark.Size.Y.Offset)
							}):Play()
							Tween(optionNameLabel, TweenInfo.new(tweensettings.duration, tweensettings.easingStyle), {
								TextTransparency = tweensettings.transparencyOut
							}):Play()
							checkmark.TextTransparency = 1
						end

						if Settings.Required and #Selected == 0 and not State then
							return
						end

						if #Selected > 0 then
							dropdownName.Text = Settings.Name .. " • " .. table.concat(Selected, ", ")
						else
							dropdownName.Text = Settings.Name
						end
					end

					local dropped = false
					local db = false
					
					local function ToggleDropdown()
						if db then return end
						db = true
						local defaultDropdownSize = 38
						local isDropdownOpen = not dropped
						MacLib:PlayUISound(isDropdownOpen and "Open" or "Click")
						local targetSize = isDropdownOpen and UDim2.new(1, 0, 0, CalculateDropdownSize()) or UDim2.new(1, 0, 0, defaultDropdownSize)

						local tween = Tween(dropdown, TweenInfo.new(0.2, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out), {
							Size = targetSize
						})

						tween:Play()

						if isDropdownOpen then
							dropdownFrame.Visible = true
							tween.Completed:Connect(function()
								db = false
							end)
						else
							tween.Completed:Connect(function()
								dropdownFrame.Visible = false
								db = false
							end)
						end

						dropped = isDropdownOpen
					end

					interact.MouseButton1Click:Connect(ToggleDropdown)
					
					local function addOption(i, v)
						local option = Instance.new("TextButton")
						option.Name = "Option"
						option.FontFace = Font.new("rbxasset://fonts/families/SourceSansPro.json")
						option.Text = ""
						option.TextColor3 = Color3.fromRGB(0, 0, 0)
						option.TextSize = 14
						option.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
						option.BackgroundTransparency = 1
						option.BorderColor3 = Color3.fromRGB(0, 0, 0)
						option.BorderSizePixel = 0
						option.Size = UDim2.new(1, 0, 0, 30)

						local optionUIPadding = Instance.new("UIPadding")
						optionUIPadding.Name = "OptionUIPadding"
						optionUIPadding.PaddingLeft = UDim.new(0, 15)
						optionUIPadding.Parent = option

						local optionName = Instance.new("TextLabel")
						optionName.Name = "OptionName"
						optionName.FontFace = Font.new(
							assets.interFont,
							Enum.FontWeight.Medium,
							Enum.FontStyle.Normal
						)
						optionName.Text = v
						optionName.RichText = true
						optionName.TextColor3 = Color3.fromRGB(255, 255, 255)
						optionName.TextSize = 13
						optionName.TextTransparency = 0.5
						optionName.TextTruncate = Enum.TextTruncate.AtEnd
						optionName.TextXAlignment = Enum.TextXAlignment.Left
						optionName.TextYAlignment = Enum.TextYAlignment.Top
						optionName.AnchorPoint = Vector2.new(0, 0.5)
						optionName.AutomaticSize = Enum.AutomaticSize.XY
						optionName.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
						optionName.BackgroundTransparency = 1
						optionName.BorderColor3 = Color3.fromRGB(0, 0, 0)
						optionName.BorderSizePixel = 0
						optionName.Position = UDim2.fromScale(1.3e-07, 0.5)
						optionName.LayoutOrder = 1
						optionName.Parent = option

						local optionIcon
						local optionIcons = Settings.OptionIcons or Settings.Icons
						local iconValue = type(optionIcons) == "table" and (optionIcons[v] or optionIcons[i]) or nil
						if iconValue then
							optionIcon = Instance.new("ImageLabel")
							optionIcon.Name = "OptionIcon"
							optionIcon.BackgroundTransparency = 1
							optionIcon.ImageTransparency = 0.18
							optionIcon.LayoutOrder = 0
							optionIcon.Size = UDim2.fromOffset(18, 18)
							optionIcon.Parent = option
							MacLib:ApplyIcon(optionIcon, iconValue, Settings.OptionIconColor or Color3.fromRGB(235, 237, 242))
						end

						local optionUIListLayout = Instance.new("UIListLayout")
						optionUIListLayout.Name = "OptionUIListLayout"
						optionUIListLayout.Padding = UDim.new(0, 10)
						optionUIListLayout.FillDirection = Enum.FillDirection.Horizontal
						optionUIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
						optionUIListLayout.VerticalAlignment = Enum.VerticalAlignment.Center
						optionUIListLayout.Parent = option

						local checkmark = Instance.new("TextLabel")
						checkmark.Name = "Checkmark"
						checkmark.FontFace = Font.new(
							assets.interFont,
							Enum.FontWeight.Medium,
							Enum.FontStyle.Normal
						)
						checkmark.Text = "✓"
						checkmark.TextColor3 = Color3.fromRGB(255, 255, 255)
						checkmark.TextSize = 13
						checkmark.TextTransparency = 1
						checkmark.TextXAlignment = Enum.TextXAlignment.Left
						checkmark.TextYAlignment = Enum.TextYAlignment.Top
						checkmark.AnchorPoint = Vector2.new(0, 0.5)
						checkmark.AutomaticSize = Enum.AutomaticSize.Y
						checkmark.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
						checkmark.BackgroundTransparency = 1
						checkmark.BorderColor3 = Color3.fromRGB(0, 0, 0)
						checkmark.BorderSizePixel = 0
						checkmark.LayoutOrder = -1
						checkmark.Position = UDim2.fromScale(1.3e-07, 0.5)
						checkmark.Size = UDim2.fromOffset(-10, 0)
						checkmark.Parent = option

						option.Parent = dropdownFrame

						dropdownFrame.Parent = dropdown
						OptionObjs[v] = {
							Index = i,
							Button = option,
							NameLabel = optionName,
							Checkmark = checkmark,
							Icon = optionIcon
						}

						local tweensettings = {
							duration = 0.2,
							easingStyle = Enum.EasingStyle.Quint,
							transparencyIn = 0.2,
							transparencyOut = 0.5,
							checkSizeIncrease = 12,
							checkSizeDecrease = -optionUIListLayout.Padding.Offset,
							waitTime = 1
						}
						local tweens = {
							checkIn = Tween(checkmark, TweenInfo.new(tweensettings.duration, tweensettings.easingStyle), {
								Size = UDim2.new(checkmark.Size.X.Scale, tweensettings.checkSizeIncrease, checkmark.Size.Y.Scale, checkmark.Size.Y.Offset)
							}),
							checkOut = Tween(checkmark, TweenInfo.new(tweensettings.duration, tweensettings.easingStyle),{
								Size = UDim2.new(checkmark.Size.X.Scale, tweensettings.checkSizeDecrease, checkmark.Size.Y.Scale, checkmark.Size.Y.Offset)
							}),
							nameIn = Tween(optionName, TweenInfo.new(tweensettings.duration, tweensettings.easingStyle),{
								TextTransparency = tweensettings.transparencyIn
							}),
							nameOut = Tween(optionName, TweenInfo.new(tweensettings.duration, tweensettings.easingStyle),{
								TextTransparency = tweensettings.transparencyOut
							})
						}

						local isSelected = false
						if Settings.Default then
							if Settings.Multi then
								isSelected = table.find(Settings.Default, v) and true or false
							else
								isSelected = (Settings.Default == i) and true or false
							end
						end
						Toggle(v, isSelected)

						local option = OptionObjs[v].Button

						option.MouseButton1Click:Connect(function()
							MacLib:PlayUISound("Select")
							local isSelected = table.find(Selected, v) and true or false
							local newSelected = not isSelected

							if Settings.Required and not newSelected and #Selected <= 1 then
								return
							end

							Toggle(v, newSelected)

							task.spawn(function()
								if Settings.Multi then
									local Return = {}
									for _, opt in ipairs(Selected) do
										Return[opt] = true
									end
									if Settings.Callback then
										Settings.Callback(Return)
									end

								else
									if newSelected and Settings.Callback then
										Settings.Callback(Selected[1] or nil)
									end
								end
							end)
						end)
						
						if dropped then
							dropdown.Size = UDim2.new(1, 0, 0, CalculateDropdownSize())
						end
					end

					for i, v in pairs(Settings.Options) do
						addOption(i, v)
					end
					
					function DropdownFunctions:UpdateName(New)
						dropdownName.Text = New
					end
					function DropdownFunctions:SetVisibility(State)
						dropdown.Visible = State
					end
					function DropdownFunctions:UpdateSelection(newSelection)
						if type(newSelection) == "number" then
							for option, data in pairs(OptionObjs) do
								local isSelected = data.Index == newSelection
								Toggle(option, isSelected)
							end
						elseif type(newSelection) == "table" then
							for option, data in pairs(OptionObjs) do
								local isSelected = table.find(newSelection, option) ~= nil
								Toggle(option, isSelected)
							end
						end
					end
					function DropdownFunctions:InsertOptions(newOptions)
						Settings.Options = newOptions
						for i, v in pairs(newOptions) do
							addOption(i, v)
						end
					end
					function DropdownFunctions:ClearOptions()
						for _, optionData in pairs(OptionObjs) do
							optionData.Button:Destroy()
						end
						OptionObjs = {}
						Selected = {}
						
						if dropped then
							dropdown.Size = UDim2.new(1, 0, 0, CalculateDropdownSize())
						end
					end
					function DropdownFunctions:GetOptions()
						local optionsStatus = {}

						for option, data in pairs(OptionObjs) do
							local isSelected = table.find(Selected, option) and true or false
							optionsStatus[option] = isSelected
						end

						return optionsStatus
					end
					
					function DropdownFunctions:RemoveOptions(remove)
						for _, optionName in ipairs(remove) do
							local optionData = OptionObjs[optionName]

							if optionData then
								for i = #Selected, 1, -1 do
									if Selected[i] == optionName then
										table.remove(Selected, i)
									end
								end

								optionData.Button:Destroy()

								OptionObjs[optionName] = nil
							end
						end
						
						if dropped then
							dropdown.Size = UDim2.new(1, 0, 0, CalculateDropdownSize())
						end
					end
					function DropdownFunctions:IsOption(optionName)
						return OptionObjs[optionName] ~= nil
					end

					attachTooltip(dropdown, Settings.Tooltip)
					return DropdownFunctions
				end
				
				function SectionFunctions:Colorpicker(Settings)
					local ColorpickerFunctions = {}
					
					local isAlpha = Settings.Alpha and true or false
					ColorpickerFunctions.Color = Settings.Default
					ColorpickerFunctions.Alpha = isAlpha and Settings.Alpha
					
					local colorpicker = Instance.new("Frame")
					colorpicker.Name = "Colorpicker"
					colorpicker.AutomaticSize = Enum.AutomaticSize.Y
					colorpicker.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					colorpicker.BackgroundTransparency = 1
					colorpicker.BorderColor3 = Color3.fromRGB(0, 0, 0)
					colorpicker.BorderSizePixel = 0
					colorpicker.Size = UDim2.new(1, 0, 0, 38)
					colorpicker.Parent = section
					addSearchable(Settings.Name, "Colorpicker", colorpicker)

					local colorpickerName = Instance.new("TextLabel")
					colorpickerName.Name = "KeybindName"
					colorpickerName.FontFace = Font.new(
						"rbxassetid://12187365364",
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					colorpickerName.Text = Settings.Name
					colorpickerName.TextColor3 = Color3.fromRGB(255, 255, 255)
					colorpickerName.TextSize = 13
					colorpickerName.TextTransparency = 0.5
					colorpickerName.RichText = true
					colorpickerName.TextTruncate = Enum.TextTruncate.AtEnd
					colorpickerName.TextXAlignment = Enum.TextXAlignment.Left
					colorpickerName.TextYAlignment = Enum.TextYAlignment.Top
					colorpickerName.AnchorPoint = Vector2.new(0, 0.5)
					colorpickerName.AutomaticSize = Enum.AutomaticSize.XY
					colorpickerName.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					colorpickerName.BackgroundTransparency = 1
					colorpickerName.BorderColor3 = Color3.fromRGB(0, 0, 0)
					colorpickerName.BorderSizePixel = 0
					colorpickerName.Position = UDim2.fromScale(0, 0.5)
					colorpickerName.Parent = colorpicker

					local colorCbg = Instance.new("ImageLabel")
					colorCbg.Name = "NewColor"
					colorCbg.Image = "rbxassetid://121484455191370"
					colorCbg.ScaleType = Enum.ScaleType.Tile
					colorCbg.TileSize = UDim2.fromOffset(500, 500)
					colorCbg.AnchorPoint = Vector2.new(1, 0.5)
					colorCbg.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					colorCbg.BackgroundTransparency = 1
					colorCbg.BorderColor3 = Color3.fromRGB(0, 0, 0)
					colorCbg.BorderSizePixel = 0
					colorCbg.Position = UDim2.fromScale(1, 0.5)
					colorCbg.Size = UDim2.fromOffset(21, 21)

					local colorC = Instance.new("Frame")
					colorC.Name = "Color"
					colorC.AnchorPoint = Vector2.new(0.5, 0.5)
					colorC.BackgroundColor3 = ColorpickerFunctions.Color
					colorC.BorderSizePixel = 0
					colorC.Position = UDim2.fromScale(0.5, 0.5)
					colorC.Size = UDim2.fromScale(1, 1)
					colorC.BackgroundTransparency = ColorpickerFunctions.Alpha or 0

					local uICorner = Instance.new("UICorner")
					uICorner.Name = "UICorner"
					uICorner.CornerRadius = UDim.new(0, 4)
					uICorner.Parent = colorC

					local interact = Instance.new("TextButton")
					interact.Name = "Interact"
					interact.FontFace = Font.new("rbxasset://fonts/families/SourceSansPro.json")
					interact.Text = ""
					interact.TextColor3 = Color3.fromRGB(0, 0, 0)
					interact.TextSize = 14
					interact.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					interact.BackgroundTransparency = 1
					interact.BorderColor3 = Color3.fromRGB(0, 0, 0)
					interact.BorderSizePixel = 0
					interact.Size = UDim2.fromScale(1, 1)
					interact.Parent = colorC

					colorC.Parent = colorCbg

					local uICorner1 = Instance.new("UICorner")
					uICorner1.Name = "UICorner"
					uICorner1.CornerRadius = UDim.new(0, 4)
					uICorner1.Parent = colorCbg

					colorCbg.Parent = colorpicker

					local colorPicker = Instance.new("Frame")
					colorPicker.Name = "ColorPicker"
					colorPicker.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					colorPicker.BackgroundTransparency = 0.5
					colorPicker.BorderColor3 = Color3.fromRGB(0, 0, 0)
					colorPicker.BorderSizePixel = 0
					colorPicker.Size = UDim2.fromScale(1, 1)
					colorPicker.Visible = false
					
					local baseUICorner = Instance.new("UICorner")
					baseUICorner.Name = "BaseUICorner"
					baseUICorner.CornerRadius = UDim.new(0, 4)
					baseUICorner.Parent = colorPicker

					local prompt = Instance.new("Frame")
					prompt.Name = "Prompt"
					prompt.AnchorPoint = Vector2.new(0.5, 0.5)
					prompt.AutomaticSize = Enum.AutomaticSize.Y
					prompt.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
					prompt.BorderColor3 = Color3.fromRGB(0, 0, 0)
					prompt.BorderSizePixel = 0
					prompt.Position = UDim2.fromScale(0.5, 0.5)
					prompt.Size = UDim2.fromOffset(420, 0)

					local globalSettingsUIStroke = Instance.new("UIStroke")
					globalSettingsUIStroke.Name = "GlobalSettingsUIStroke"
					globalSettingsUIStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					globalSettingsUIStroke.Color = Color3.fromRGB(255, 255, 255)
					globalSettingsUIStroke.Transparency = 0.9
					globalSettingsUIStroke.Parent = prompt

					local globalSettingsUICorner = Instance.new("UICorner")
					globalSettingsUICorner.Name = "GlobalSettingsUICorner"
					globalSettingsUICorner.CornerRadius = UDim.new(0, 4)
					globalSettingsUICorner.Parent = prompt

					local uIListLayout = Instance.new("UIListLayout")
					uIListLayout.Name = "UIListLayout"
					uIListLayout.Padding = UDim.new(0, 10)
					uIListLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
					uIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
					uIListLayout.Parent = prompt

					local colorOptions = Instance.new("Frame")
					colorOptions.Name = "ColorOptions"
					colorOptions.AutomaticSize = Enum.AutomaticSize.XY
					colorOptions.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					colorOptions.BackgroundTransparency = 1
					colorOptions.BorderColor3 = Color3.fromRGB(0, 0, 0)
					colorOptions.BorderSizePixel = 0
					colorOptions.LayoutOrder = 1
					colorOptions.Size = UDim2.fromScale(1, 0)

					local value = Instance.new("TextButton")
					value.Name = "Value"
					value.FontFace = Font.new("rbxasset://fonts/families/SourceSansPro.json")
					value.Text = ""
					value.TextColor3 = Color3.fromRGB(0, 0, 0)
					value.TextSize = 14
					value.AutoButtonColor = false
					value.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					value.BorderColor3 = Color3.fromRGB(0, 0, 0)
					value.BorderSizePixel = 0
					value.LayoutOrder = 1
					value.Position = UDim2.fromScale(0.092, 0.886)
					value.Size = UDim2.new(1, 0, 0, 15)

					local uIGradient = Instance.new("UIGradient")
					uIGradient.Name = "UIGradient"
					uIGradient.Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
						ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 0, 0)),
					})
					uIGradient.Parent = value

					local slide = Instance.new("Frame")
					slide.Name = "Slide"
					slide.AnchorPoint = Vector2.new(0, 0.5)
					slide.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					slide.BorderColor3 = Color3.fromRGB(27, 42, 53)
					slide.BorderSizePixel = 0
					slide.Position = UDim2.fromScale(0, 0.5)
					slide.Size = UDim2.new(0, 13, 1, 8)

					local uICorner = Instance.new("UICorner")
					uICorner.Name = "UICorner"
					uICorner.CornerRadius = UDim.new(1, 0)
					uICorner.Parent = slide

					local uIStroke = Instance.new("UIStroke")
					uIStroke.Name = "UIStroke"
					uIStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					uIStroke.Transparency = 0.5
					uIStroke.Parent = slide

					slide.Parent = value

					local uICorner1 = Instance.new("UICorner")
					uICorner1.Name = "UICorner"
					uICorner1.CornerRadius = UDim.new(0, 4)
					uICorner1.Parent = value

					local uIStroke1 = Instance.new("UIStroke")
					uIStroke1.Name = "UIStroke"
					uIStroke1.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					uIStroke1.Color = Color3.fromRGB(255, 255, 255)
					uIStroke1.Transparency = 0.9

					local uIGradient1 = Instance.new("UIGradient")
					uIGradient1.Name = "UIGradient"
					uIGradient1.Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
						ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 0, 0)),
					})
					uIGradient1.Rotation = 180
					uIGradient1.Parent = uIStroke1

					uIStroke1.Parent = value

					value.Parent = colorOptions

					local uIListLayout1 = Instance.new("UIListLayout")
					uIListLayout1.Name = "UIListLayout"
					uIListLayout1.Padding = UDim.new(0, 25)
					uIListLayout1.SortOrder = Enum.SortOrder.LayoutOrder
					uIListLayout1.Parent = colorOptions

					local wheel = Instance.new("Frame")
					wheel.Name = "Wheel"
					wheel.AutomaticSize = Enum.AutomaticSize.Y
					wheel.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					wheel.BackgroundTransparency = 1
					wheel.BorderColor3 = Color3.fromRGB(0, 0, 0)
					wheel.BorderSizePixel = 0
					wheel.Size = UDim2.new(1, 0, 0, 100)

					local wheel1 = Instance.new("ImageButton")
					wheel1.Name = "Wheel"
					wheel1.Image = "rbxassetid://2849458409"
					wheel1.AutoButtonColor = false
					wheel1.Active = false
					wheel1.BackgroundColor3 = Color3.fromRGB(248, 248, 248)
					wheel1.BackgroundTransparency = 1
					wheel1.BorderColor3 = Color3.fromRGB(27, 42, 53)
					wheel1.Selectable = false
					wheel1.Size = UDim2.fromOffset(220, 220)
					wheel1.SizeConstraint = Enum.SizeConstraint.RelativeYY
		
					local target = Instance.new("ImageLabel")
					target.Name = "Target"
					target.Image = "rbxassetid://73265255323268"
					target.ImageColor3 = Color3.fromRGB(0, 0, 0)
					target.AnchorPoint = Vector2.new(0.5, 0.5)
					target.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					target.BackgroundTransparency = 1
					target.BorderColor3 = Color3.fromRGB(27, 42, 53)
					target.Position = UDim2.fromScale(0.5, 0.5)
					target.Size = UDim2.fromOffset(22, 22)
					target.SizeConstraint = Enum.SizeConstraint.RelativeYY
					target.Parent = wheel1

					wheel1.Parent = wheel

					local inputs = Instance.new("Frame")
					inputs.Name = "Inputs"
					inputs.AnchorPoint = Vector2.new(1, 0.5)
					inputs.AutomaticSize = Enum.AutomaticSize.XY
					inputs.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					inputs.BackgroundTransparency = 1
					inputs.BorderColor3 = Color3.fromRGB(0, 0, 0)
					inputs.BorderSizePixel = 0
					inputs.LayoutOrder = 1
					inputs.Position = UDim2.fromScale(1, 0.5)

					local uIListLayout2 = Instance.new("UIListLayout")
					uIListLayout2.Name = "UIListLayout"
					uIListLayout2.Padding = UDim.new(0, 5)
					uIListLayout2.SortOrder = Enum.SortOrder.LayoutOrder
					uIListLayout2.Parent = inputs

					local red = Instance.new("Frame")
					red.Name = "Red"
					red.AutomaticSize = Enum.AutomaticSize.XY
					red.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					red.BackgroundTransparency = 1
					red.BorderColor3 = Color3.fromRGB(0, 0, 0)
					red.BorderSizePixel = 0
					red.LayoutOrder = 1
					red.Size = UDim2.fromOffset(0, 38)

					local inputName = Instance.new("TextLabel")
					inputName.Name = "InputName"
					inputName.FontFace = Font.new(
						"rbxassetid://12187365364",
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					inputName.Text = "Red"
					inputName.TextColor3 = Color3.fromRGB(255, 255, 255)
					inputName.TextSize = 13
					inputName.TextTransparency = 0.5
					inputName.TextTruncate = Enum.TextTruncate.AtEnd
					inputName.TextXAlignment = Enum.TextXAlignment.Left
					inputName.TextYAlignment = Enum.TextYAlignment.Top
					inputName.AnchorPoint = Vector2.new(0, 0.5)
					inputName.AutomaticSize = Enum.AutomaticSize.XY
					inputName.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					inputName.BackgroundTransparency = 1
					inputName.BorderColor3 = Color3.fromRGB(0, 0, 0)
					inputName.BorderSizePixel = 0
					inputName.LayoutOrder = 2
					inputName.Position = UDim2.fromScale(0, 0.5)
					inputName.Parent = red

					local uIListLayout3 = Instance.new("UIListLayout")
					uIListLayout3.Name = "UIListLayout"
					uIListLayout3.Padding = UDim.new(0, 15)
					uIListLayout3.FillDirection = Enum.FillDirection.Horizontal
					uIListLayout3.SortOrder = Enum.SortOrder.LayoutOrder
					uIListLayout3.VerticalAlignment = Enum.VerticalAlignment.Center
					uIListLayout3.Parent = red

					local inputBox = Instance.new("TextBox")
					inputBox.Name = "InputBox"
					inputBox.ClearTextOnFocus = false
					inputBox.CursorPosition = -1
					inputBox.FontFace = Font.new(
						"rbxassetid://12187365364",
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					inputBox.Text = "255"
					inputBox.TextColor3 = Color3.fromRGB(255, 255, 255)
					inputBox.TextSize = 12
					inputBox.TextTransparency = 0.4
					inputBox.TextXAlignment = Enum.TextXAlignment.Left
					inputBox.AnchorPoint = Vector2.new(1, 0.5)
					inputBox.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					inputBox.BackgroundTransparency = 0.95
					inputBox.BorderColor3 = Color3.fromRGB(0, 0, 0)
					inputBox.BorderSizePixel = 0
					inputBox.ClipsDescendants = true
					inputBox.LayoutOrder = 1
					inputBox.Position = UDim2.fromScale(1, 0.5)
					inputBox.Size = UDim2.fromOffset(75, 25)

					local inputBoxUICorner = Instance.new("UICorner")
					inputBoxUICorner.Name = "InputBoxUICorner"
					inputBoxUICorner.CornerRadius = UDim.new(0, 3)
					inputBoxUICorner.Parent = inputBox

					local inputBoxUIStroke = Instance.new("UIStroke")
					inputBoxUIStroke.Name = "InputBoxUIStroke"
					inputBoxUIStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					inputBoxUIStroke.Color = Color3.fromRGB(255, 255, 255)
					inputBoxUIStroke.Transparency = 0.9
					inputBoxUIStroke.Parent = inputBox

					local inputBoxUISizeConstraint = Instance.new("UISizeConstraint")
					inputBoxUISizeConstraint.Name = "InputBoxUISizeConstraint"
					inputBoxUISizeConstraint.Parent = inputBox

					local inputBoxUIPadding = Instance.new("UIPadding")
					inputBoxUIPadding.Name = "InputBoxUIPadding"
					inputBoxUIPadding.PaddingLeft = UDim.new(0, 8)
					inputBoxUIPadding.PaddingRight = UDim.new(0, 10)
					inputBoxUIPadding.Parent = inputBox

					inputBox.Parent = red

					red.Parent = inputs

					local green = Instance.new("Frame")
					green.Name = "Green"
					green.AutomaticSize = Enum.AutomaticSize.XY
					green.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					green.BackgroundTransparency = 1
					green.BorderColor3 = Color3.fromRGB(0, 0, 0)
					green.BorderSizePixel = 0
					green.LayoutOrder = 2
					green.Size = UDim2.fromOffset(0, 38)

					local inputName1 = Instance.new("TextLabel")
					inputName1.Name = "InputName"
					inputName1.FontFace = Font.new(
						"rbxassetid://12187365364",
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					inputName1.Text = "Green"
					inputName1.TextColor3 = Color3.fromRGB(255, 255, 255)
					inputName1.TextSize = 13
					inputName1.TextTransparency = 0.5
					inputName1.TextTruncate = Enum.TextTruncate.AtEnd
					inputName1.TextXAlignment = Enum.TextXAlignment.Left
					inputName1.TextYAlignment = Enum.TextYAlignment.Top
					inputName1.AnchorPoint = Vector2.new(0, 0.5)
					inputName1.AutomaticSize = Enum.AutomaticSize.XY
					inputName1.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					inputName1.BackgroundTransparency = 1
					inputName1.BorderColor3 = Color3.fromRGB(0, 0, 0)
					inputName1.BorderSizePixel = 0
					inputName1.LayoutOrder = 2
					inputName1.Position = UDim2.fromScale(0, 0.5)
					inputName1.Parent = green

					local uIListLayout4 = Instance.new("UIListLayout")
					uIListLayout4.Name = "UIListLayout"
					uIListLayout4.Padding = UDim.new(0, 15)
					uIListLayout4.FillDirection = Enum.FillDirection.Horizontal
					uIListLayout4.SortOrder = Enum.SortOrder.LayoutOrder
					uIListLayout4.VerticalAlignment = Enum.VerticalAlignment.Center
					uIListLayout4.Parent = green

					local inputBox1 = Instance.new("TextBox")
					inputBox1.Name = "InputBox"
					inputBox1.ClearTextOnFocus = false
					inputBox1.FontFace = Font.new(
						"rbxassetid://12187365364",
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					inputBox1.Text = "255"
					inputBox1.TextColor3 = Color3.fromRGB(255, 255, 255)
					inputBox1.TextSize = 12
					inputBox1.TextTransparency = 0.4
					inputBox1.TextXAlignment = Enum.TextXAlignment.Left
					inputBox1.AnchorPoint = Vector2.new(1, 0.5)
					inputBox1.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					inputBox1.BackgroundTransparency = 0.95
					inputBox1.BorderColor3 = Color3.fromRGB(0, 0, 0)
					inputBox1.BorderSizePixel = 0
					inputBox1.ClipsDescendants = true
					inputBox1.LayoutOrder = 1
					inputBox1.Position = UDim2.fromScale(1, 0.5)
					inputBox1.Size = UDim2.fromOffset(75, 25)

					local inputBoxUICorner1 = Instance.new("UICorner")
					inputBoxUICorner1.Name = "InputBoxUICorner"
					inputBoxUICorner1.CornerRadius = UDim.new(0, 3)
					inputBoxUICorner1.Parent = inputBox1

					local inputBoxUIStroke1 = Instance.new("UIStroke")
					inputBoxUIStroke1.Name = "InputBoxUIStroke"
					inputBoxUIStroke1.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					inputBoxUIStroke1.Color = Color3.fromRGB(255, 255, 255)
					inputBoxUIStroke1.Transparency = 0.9
					inputBoxUIStroke1.Parent = inputBox1

					local inputBoxUISizeConstraint1 = Instance.new("UISizeConstraint")
					inputBoxUISizeConstraint1.Name = "InputBoxUISizeConstraint"
					inputBoxUISizeConstraint1.Parent = inputBox1

					local inputBoxUIPadding1 = Instance.new("UIPadding")
					inputBoxUIPadding1.Name = "InputBoxUIPadding"
					inputBoxUIPadding1.PaddingLeft = UDim.new(0, 8)
					inputBoxUIPadding1.PaddingRight = UDim.new(0, 10)
					inputBoxUIPadding1.Parent = inputBox1

					inputBox1.Parent = green

					green.Parent = inputs

					local blue = Instance.new("Frame")
					blue.Name = "Blue"
					blue.AutomaticSize = Enum.AutomaticSize.XY
					blue.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					blue.BackgroundTransparency = 1
					blue.BorderColor3 = Color3.fromRGB(0, 0, 0)
					blue.BorderSizePixel = 0
					blue.LayoutOrder = 3
					blue.Size = UDim2.fromOffset(0, 38)

					local inputName2 = Instance.new("TextLabel")
					inputName2.Name = "InputName"
					inputName2.FontFace = Font.new(
						"rbxassetid://12187365364",
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					inputName2.Text = "Blue"
					inputName2.TextColor3 = Color3.fromRGB(255, 255, 255)
					inputName2.TextSize = 13
					inputName2.TextTransparency = 0.5
					inputName2.TextTruncate = Enum.TextTruncate.AtEnd
					inputName2.TextXAlignment = Enum.TextXAlignment.Left
					inputName2.TextYAlignment = Enum.TextYAlignment.Top
					inputName2.AnchorPoint = Vector2.new(0, 0.5)
					inputName2.AutomaticSize = Enum.AutomaticSize.XY
					inputName2.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					inputName2.BackgroundTransparency = 1
					inputName2.BorderColor3 = Color3.fromRGB(0, 0, 0)
					inputName2.BorderSizePixel = 0
					inputName2.LayoutOrder = 2
					inputName2.Position = UDim2.fromScale(0, 0.5)
					inputName2.Parent = blue

					local uIListLayout5 = Instance.new("UIListLayout")
					uIListLayout5.Name = "UIListLayout"
					uIListLayout5.Padding = UDim.new(0, 15)
					uIListLayout5.FillDirection = Enum.FillDirection.Horizontal
					uIListLayout5.SortOrder = Enum.SortOrder.LayoutOrder
					uIListLayout5.VerticalAlignment = Enum.VerticalAlignment.Center
					uIListLayout5.Parent = blue

					local inputBox2 = Instance.new("TextBox")
					inputBox2.Name = "InputBox"
					inputBox2.ClearTextOnFocus = false
					inputBox2.FontFace = Font.new(
						"rbxassetid://12187365364",
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					inputBox2.Text = "255"
					inputBox2.TextColor3 = Color3.fromRGB(255, 255, 255)
					inputBox2.TextSize = 12
					inputBox2.TextTransparency = 0.4
					inputBox2.TextXAlignment = Enum.TextXAlignment.Left
					inputBox2.AnchorPoint = Vector2.new(1, 0.5)
					inputBox2.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					inputBox2.BackgroundTransparency = 0.95
					inputBox2.BorderColor3 = Color3.fromRGB(0, 0, 0)
					inputBox2.BorderSizePixel = 0
					inputBox2.ClipsDescendants = true
					inputBox2.LayoutOrder = 1
					inputBox2.Position = UDim2.fromScale(1, 0.5)
					inputBox2.Size = UDim2.fromOffset(75, 25)

					local inputBoxUICorner2 = Instance.new("UICorner")
					inputBoxUICorner2.Name = "InputBoxUICorner"
					inputBoxUICorner2.CornerRadius = UDim.new(0, 3)
					inputBoxUICorner2.Parent = inputBox2

					local inputBoxUIStroke2 = Instance.new("UIStroke")
					inputBoxUIStroke2.Name = "InputBoxUIStroke"
					inputBoxUIStroke2.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					inputBoxUIStroke2.Color = Color3.fromRGB(255, 255, 255)
					inputBoxUIStroke2.Transparency = 0.9
					inputBoxUIStroke2.Parent = inputBox2

					local inputBoxUISizeConstraint2 = Instance.new("UISizeConstraint")
					inputBoxUISizeConstraint2.Name = "InputBoxUISizeConstraint"
					inputBoxUISizeConstraint2.Parent = inputBox2

					local inputBoxUIPadding2 = Instance.new("UIPadding")
					inputBoxUIPadding2.Name = "InputBoxUIPadding"
					inputBoxUIPadding2.PaddingLeft = UDim.new(0, 8)
					inputBoxUIPadding2.PaddingRight = UDim.new(0, 10)
					inputBoxUIPadding2.Parent = inputBox2

					inputBox2.Parent = blue

					blue.Parent = inputs

					local alpha = Instance.new("Frame")
					alpha.Name = "Alpha"
					alpha.AutomaticSize = Enum.AutomaticSize.XY
					alpha.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					alpha.BackgroundTransparency = 1
					alpha.BorderColor3 = Color3.fromRGB(0, 0, 0)
					alpha.BorderSizePixel = 0
					alpha.LayoutOrder = 4
					alpha.Size = UDim2.fromOffset(0, 38)
					alpha.Visible = isAlpha

					local inputName3 = Instance.new("TextLabel")
					inputName3.Name = "InputName"
					inputName3.FontFace = Font.new(
						"rbxassetid://12187365364",
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					inputName3.Text = "Alpha"
					inputName3.TextColor3 = Color3.fromRGB(255, 255, 255)
					inputName3.TextSize = 13
					inputName3.TextTransparency = 0.5
					inputName3.TextTruncate = Enum.TextTruncate.AtEnd
					inputName3.TextXAlignment = Enum.TextXAlignment.Left
					inputName3.TextYAlignment = Enum.TextYAlignment.Top
					inputName3.AnchorPoint = Vector2.new(0, 0.5)
					inputName3.AutomaticSize = Enum.AutomaticSize.XY
					inputName3.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					inputName3.BackgroundTransparency = 1
					inputName3.BorderColor3 = Color3.fromRGB(0, 0, 0)
					inputName3.BorderSizePixel = 0
					inputName3.LayoutOrder = 2
					inputName3.Position = UDim2.fromScale(0, 0.5)
					inputName3.Parent = alpha

					local uIListLayout6 = Instance.new("UIListLayout")
					uIListLayout6.Name = "UIListLayout"
					uIListLayout6.Padding = UDim.new(0, 15)
					uIListLayout6.FillDirection = Enum.FillDirection.Horizontal
					uIListLayout6.SortOrder = Enum.SortOrder.LayoutOrder
					uIListLayout6.VerticalAlignment = Enum.VerticalAlignment.Center
					uIListLayout6.Parent = alpha

					local inputBox3 = Instance.new("TextBox")
					inputBox3.Name = "InputBox"
					inputBox3.ClearTextOnFocus = false
					inputBox3.FontFace = Font.new(
						"rbxassetid://12187365364",
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					inputBox3.Text = "0"
					inputBox3.TextColor3 = Color3.fromRGB(255, 255, 255)
					inputBox3.TextSize = 12
					inputBox3.TextTransparency = 0.4
					inputBox3.TextXAlignment = Enum.TextXAlignment.Left
					inputBox3.AnchorPoint = Vector2.new(1, 0.5)
					inputBox3.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					inputBox3.BackgroundTransparency = 0.95
					inputBox3.BorderColor3 = Color3.fromRGB(0, 0, 0)
					inputBox3.BorderSizePixel = 0
					inputBox3.ClipsDescendants = true
					inputBox3.LayoutOrder = 1
					inputBox3.Position = UDim2.fromScale(1, 0.5)
					inputBox3.Size = UDim2.fromOffset(75, 25)

					local inputBoxUICorner3 = Instance.new("UICorner")
					inputBoxUICorner3.Name = "InputBoxUICorner"
					inputBoxUICorner3.CornerRadius = UDim.new(0, 3)
					inputBoxUICorner3.Parent = inputBox3

					local inputBoxUIStroke3 = Instance.new("UIStroke")
					inputBoxUIStroke3.Name = "InputBoxUIStroke"
					inputBoxUIStroke3.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					inputBoxUIStroke3.Color = Color3.fromRGB(255, 255, 255)
					inputBoxUIStroke3.Transparency = 0.9
					inputBoxUIStroke3.Parent = inputBox3

					local inputBoxUISizeConstraint3 = Instance.new("UISizeConstraint")
					inputBoxUISizeConstraint3.Name = "InputBoxUISizeConstraint"
					inputBoxUISizeConstraint3.Parent = inputBox3

					local inputBoxUIPadding3 = Instance.new("UIPadding")
					inputBoxUIPadding3.Name = "InputBoxUIPadding"
					inputBoxUIPadding3.PaddingLeft = UDim.new(0, 8)
					inputBoxUIPadding3.PaddingRight = UDim.new(0, 10)
					inputBoxUIPadding3.Parent = inputBox3

					inputBox3.Parent = alpha

					alpha.Parent = inputs

					local hex = Instance.new("Frame")
					hex.Name = "Hex"
					hex.AutomaticSize = Enum.AutomaticSize.XY
					hex.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					hex.BackgroundTransparency = 1
					hex.BorderColor3 = Color3.fromRGB(0, 0, 0)
					hex.BorderSizePixel = 0
					hex.Size = UDim2.fromOffset(0, 38)

					local inputName4 = Instance.new("TextLabel")
					inputName4.Name = "InputName"
					inputName4.FontFace = Font.new(
						"rbxassetid://12187365364",
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					inputName4.Text = "Hex"
					inputName4.TextColor3 = Color3.fromRGB(255, 255, 255)
					inputName4.TextSize = 13
					inputName4.TextTransparency = 0.5
					inputName4.TextTruncate = Enum.TextTruncate.AtEnd
					inputName4.TextXAlignment = Enum.TextXAlignment.Left
					inputName4.TextYAlignment = Enum.TextYAlignment.Top
					inputName4.AnchorPoint = Vector2.new(0, 0.5)
					inputName4.AutomaticSize = Enum.AutomaticSize.XY
					inputName4.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					inputName4.BackgroundTransparency = 1
					inputName4.BorderColor3 = Color3.fromRGB(0, 0, 0)
					inputName4.BorderSizePixel = 0
					inputName4.LayoutOrder = 2
					inputName4.Position = UDim2.fromScale(0, 0.5)
					inputName4.Parent = hex

					local uIListLayout7 = Instance.new("UIListLayout")
					uIListLayout7.Name = "UIListLayout"
					uIListLayout7.Padding = UDim.new(0, 15)
					uIListLayout7.FillDirection = Enum.FillDirection.Horizontal
					uIListLayout7.SortOrder = Enum.SortOrder.LayoutOrder
					uIListLayout7.VerticalAlignment = Enum.VerticalAlignment.Center
					uIListLayout7.Parent = hex

					local inputBox4 = Instance.new("TextBox")
					inputBox4.Name = "InputBox"
					inputBox4.ClearTextOnFocus = false
					inputBox4.CursorPosition = -1
					inputBox4.FontFace = Font.new(
						"rbxassetid://12187365364",
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					inputBox4.Text = "255"
					inputBox4.TextColor3 = Color3.fromRGB(255, 255, 255)
					inputBox4.TextSize = 12
					inputBox4.TextTransparency = 0.4
					inputBox4.TextXAlignment = Enum.TextXAlignment.Left
					inputBox4.AnchorPoint = Vector2.new(1, 0.5)
					inputBox4.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					inputBox4.BackgroundTransparency = 0.95
					inputBox4.BorderColor3 = Color3.fromRGB(0, 0, 0)
					inputBox4.BorderSizePixel = 0
					inputBox4.ClipsDescendants = true
					inputBox4.LayoutOrder = 1
					inputBox4.Position = UDim2.fromScale(1, 0.5)
					inputBox4.Size = UDim2.fromOffset(75, 25)

					local inputBoxUICorner4 = Instance.new("UICorner")
					inputBoxUICorner4.Name = "InputBoxUICorner"
					inputBoxUICorner4.CornerRadius = UDim.new(0, 3)
					inputBoxUICorner4.Parent = inputBox4

					local inputBoxUIStroke4 = Instance.new("UIStroke")
					inputBoxUIStroke4.Name = "InputBoxUIStroke"
					inputBoxUIStroke4.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					inputBoxUIStroke4.Color = Color3.fromRGB(255, 255, 255)
					inputBoxUIStroke4.Transparency = 0.9
					inputBoxUIStroke4.Parent = inputBox4

					local inputBoxUISizeConstraint4 = Instance.new("UISizeConstraint")
					inputBoxUISizeConstraint4.Name = "InputBoxUISizeConstraint"
					inputBoxUISizeConstraint4.Parent = inputBox4

					local inputBoxUIPadding4 = Instance.new("UIPadding")
					inputBoxUIPadding4.Name = "InputBoxUIPadding"
					inputBoxUIPadding4.PaddingLeft = UDim.new(0, 8)
					inputBoxUIPadding4.PaddingRight = UDim.new(0, 10)
					inputBoxUIPadding4.Parent = inputBox4

					inputBox4.Parent = hex

					hex.Parent = inputs

					inputs.Parent = wheel

					local uIPadding = Instance.new("UIPadding")
					uIPadding.Name = "UIPadding"
					uIPadding.PaddingRight = UDim.new(0, 5)
					uIPadding.Parent = wheel

					wheel.Parent = colorOptions

					local colorWells = Instance.new("Frame")
					colorWells.Name = "ColorWells"
					colorWells.AutomaticSize = Enum.AutomaticSize.Y
					colorWells.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					colorWells.BackgroundTransparency = 1
					colorWells.BorderColor3 = Color3.fromRGB(0, 0, 0)
					colorWells.BorderSizePixel = 0
					colorWells.LayoutOrder = 2
					colorWells.Size = UDim2.fromScale(1, 0)

					local uIGridLayout = Instance.new("UIGridLayout")
					uIGridLayout.Name = "UIGridLayout"
					uIGridLayout.CellPadding = UDim2.fromOffset(10, 0)
					uIGridLayout.CellSize = UDim2.new(0.5, -5, 0, 30)
					uIGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
					uIGridLayout.Parent = colorWells

					local newColor = Instance.new("ImageLabel")
					newColor.Name = "NewColor"
					newColor.Image = "rbxassetid://121484455191370"
					newColor.ScaleType = Enum.ScaleType.Tile
					newColor.TileSize = UDim2.fromOffset(500, 500)
					newColor.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					newColor.BackgroundTransparency = 1
					newColor.BorderColor3 = Color3.fromRGB(0, 0, 0)
					newColor.BorderSizePixel = 0
					newColor.Size = UDim2.fromOffset(100, 100)

					local uICorner2 = Instance.new("UICorner")
					uICorner2.Name = "UICorner"
					uICorner2.Parent = newColor

					local color = Instance.new("Frame")
					color.Name = "Color"
					color.AnchorPoint = Vector2.new(0.5, 0.5)
					color.BorderColor3 = Color3.fromRGB(27, 42, 53)
					color.BorderSizePixel = 0
					color.Position = UDim2.fromScale(0.5, 0.5)
					color.Size = UDim2.new(1, 1, 1, 1)

					local uICorner3 = Instance.new("UICorner")
					uICorner3.Name = "UICorner"
					uICorner3.Parent = color

					color.Parent = newColor

					newColor.Parent = colorWells

					local oldColor = Instance.new("ImageLabel")
					oldColor.Name = "OldColor"
					oldColor.Image = "rbxassetid://121484455191370"
					oldColor.ScaleType = Enum.ScaleType.Tile
					oldColor.TileSize = UDim2.fromOffset(500, 500)
					oldColor.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					oldColor.BackgroundTransparency = 1
					oldColor.BorderColor3 = Color3.fromRGB(0, 0, 0)
					oldColor.BorderSizePixel = 0
					oldColor.LayoutOrder = 1
					oldColor.Size = UDim2.fromOffset(100, 100)

					local uICorner4 = Instance.new("UICorner")
					uICorner4.Name = "UICorner"
					uICorner4.Parent = oldColor

					local color1 = Instance.new("Frame")
					color1.Name = "Color"
					color1.AnchorPoint = Vector2.new(0.5, 0.5)
					color1.BorderColor3 = Color3.fromRGB(27, 42, 53)
					color1.BorderSizePixel = 0
					color1.Position = UDim2.fromScale(0.5, 0.5)
					color1.Size = UDim2.new(1, 1, 1, 1)

					local uICorner5 = Instance.new("UICorner")
					uICorner5.Name = "UICorner"
					uICorner5.Parent = color1

					color1.Parent = oldColor

					oldColor.Parent = colorWells

					colorWells.Parent = colorOptions

					colorOptions.Parent = prompt

					local interactions = Instance.new("Frame")
					interactions.Name = "Interactions"
					interactions.AutomaticSize = Enum.AutomaticSize.Y
					interactions.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					interactions.BackgroundTransparency = 1
					interactions.BorderColor3 = Color3.fromRGB(0, 0, 0)
					interactions.BorderSizePixel = 0
					interactions.LayoutOrder = 2
					interactions.Size = UDim2.fromScale(1, 0)

					local uIListLayout8 = Instance.new("UIListLayout")
					uIListLayout8.Name = "UIListLayout"
					uIListLayout8.Padding = UDim.new(0, 10)
					uIListLayout8.SortOrder = Enum.SortOrder.LayoutOrder
					uIListLayout8.Parent = interactions

					local confirm = Instance.new("TextButton")
					confirm.Name = "Confirm"
					confirm.FontFace = Font.new(
						"rbxassetid://12187365364",
						Enum.FontWeight.SemiBold,
						Enum.FontStyle.Normal
					)
					confirm.Text = "Confirm"
					confirm.TextColor3 = Color3.fromRGB(255, 255, 255)
					confirm.TextSize = 15
					confirm.TextTransparency = 0.5
					confirm.TextTruncate = Enum.TextTruncate.AtEnd
					confirm.AutoButtonColor = false
					confirm.AutomaticSize = Enum.AutomaticSize.Y
					confirm.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
					confirm.BorderColor3 = Color3.fromRGB(0, 0, 0)
					confirm.BorderSizePixel = 0
					confirm.Size = UDim2.fromScale(1, 0)

					local uIPadding1 = Instance.new("UIPadding")
					uIPadding1.Name = "UIPadding"
					uIPadding1.PaddingBottom = UDim.new(0, 9)
					uIPadding1.PaddingLeft = UDim.new(0, 10)
					uIPadding1.PaddingRight = UDim.new(0, 10)
					uIPadding1.PaddingTop = UDim.new(0, 9)
					uIPadding1.Parent = confirm

					local baseUICorner = Instance.new("UICorner")
					baseUICorner.Name = "BaseUICorner"
					baseUICorner.CornerRadius = UDim.new(0, 4)
					baseUICorner.Parent = confirm

					confirm.Parent = interactions

					local cancel = Instance.new("TextButton")
					cancel.Name = "Cancel"
					cancel.FontFace = Font.new(
						"rbxassetid://12187365364",
						Enum.FontWeight.SemiBold,
						Enum.FontStyle.Normal
					)
					cancel.Text = "Cancel"
					cancel.TextColor3 = Color3.fromRGB(255, 255, 255)
					cancel.TextSize = 15
					cancel.TextTransparency = 0.5
					cancel.TextTruncate = Enum.TextTruncate.AtEnd
					cancel.AutoButtonColor = false
					cancel.AutomaticSize = Enum.AutomaticSize.Y
					cancel.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
					cancel.BorderColor3 = Color3.fromRGB(0, 0, 0)
					cancel.BorderSizePixel = 0
					cancel.Size = UDim2.fromScale(1, 0)

					local baseUICorner1 = Instance.new("UICorner")
					baseUICorner1.Name = "BaseUICorner"
					baseUICorner1.CornerRadius = UDim.new(0, 4)
					baseUICorner1.Parent = cancel

					local uIPadding2 = Instance.new("UIPadding")
					uIPadding2.Name = "UIPadding"
					uIPadding2.PaddingBottom = UDim.new(0, 9)
					uIPadding2.PaddingLeft = UDim.new(0, 10)
					uIPadding2.PaddingRight = UDim.new(0, 10)
					uIPadding2.PaddingTop = UDim.new(0, 9)
					uIPadding2.Parent = cancel

					cancel.Parent = interactions

					local uIPadding3 = Instance.new("UIPadding")
					uIPadding3.Name = "UIPadding"
					uIPadding3.PaddingTop = UDim.new(0, 10)
					uIPadding3.Parent = interactions

					interactions.Parent = prompt

					local globalSettingsUIPadding = Instance.new("UIPadding")
					globalSettingsUIPadding.Name = "GlobalSettingsUIPadding"
					globalSettingsUIPadding.PaddingBottom = UDim.new(0, 20)
					globalSettingsUIPadding.PaddingLeft = UDim.new(0, 20)
					globalSettingsUIPadding.PaddingRight = UDim.new(0, 20)
					globalSettingsUIPadding.PaddingTop = UDim.new(0, 20)
					globalSettingsUIPadding.Parent = prompt

					local paragraph = Instance.new("Frame")
					paragraph.Name = "Paragraph"
					paragraph.AutomaticSize = Enum.AutomaticSize.Y
					paragraph.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					paragraph.BackgroundTransparency = 1
					paragraph.BorderColor3 = Color3.fromRGB(0, 0, 0)
					paragraph.BorderSizePixel = 0
					paragraph.Size = UDim2.fromScale(1, 0)

					local paragraphHeader = Instance.new("TextLabel")
					paragraphHeader.Name = "ParagraphHeader"
					paragraphHeader.FontFace = Font.new(
						"rbxassetid://12187365364",
						Enum.FontWeight.SemiBold,
						Enum.FontStyle.Normal
					)
					paragraphHeader.RichText = true
					paragraphHeader.Text = Settings.Name
					paragraphHeader.TextColor3 = Color3.fromRGB(255, 255, 255)
					paragraphHeader.TextSize = 18
					paragraphHeader.TextTransparency = 0.4
					paragraphHeader.TextWrapped = true
					paragraphHeader.TextYAlignment = Enum.TextYAlignment.Top
					paragraphHeader.AutomaticSize = Enum.AutomaticSize.XY
					paragraphHeader.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					paragraphHeader.BackgroundTransparency = 1
					paragraphHeader.BorderColor3 = Color3.fromRGB(0, 0, 0)
					paragraphHeader.BorderSizePixel = 0
					paragraphHeader.Size = UDim2.fromScale(1, 0)
					paragraphHeader.Parent = paragraph

					local uIListLayout9 = Instance.new("UIListLayout")
					uIListLayout9.Name = "UIListLayout"
					uIListLayout9.Padding = UDim.new(0, 15)
					uIListLayout9.HorizontalAlignment = Enum.HorizontalAlignment.Center
					uIListLayout9.SortOrder = Enum.SortOrder.LayoutOrder
					uIListLayout9.Parent = paragraph

					local uIPadding4 = Instance.new("UIPadding")
					uIPadding4.Name = "UIPadding"
					uIPadding4.PaddingBottom = UDim.new(0, 15)
					uIPadding4.Parent = paragraph

					local line = Instance.new("Frame")
					line.Name = "Line"
					line.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					line.BackgroundTransparency = 0.9
					line.BorderColor3 = Color3.fromRGB(0, 0, 0)
					line.BorderSizePixel = 0
					line.LayoutOrder = 1
					line.Size = UDim2.new(1, 0, 0, 1)
					line.Parent = paragraph

					paragraph.Parent = prompt

					prompt.Parent = colorPicker

					colorPicker.Parent = base
					
					local fromHSV, fromRGB, v2, udim2 = Color3.fromHSV, Color3.fromRGB, Vector2.new, UDim2.new

					local wheel = wheel1
					local ring = target
					local slider = value
					local colour = color

					local modifierInputs = {
						Hex = hex.InputBox,
						Red = red.InputBox,
						Green = green.InputBox,
						Blue = blue.InputBox,
						Alpha = alpha.InputBox
					}

					local Mouse = LocalPlayer:GetMouse()

					local WheelDown, SlideDown = false, false
					local hue, saturation, value = 0, 0, 1

					local function toPolar(v)
						return math.atan2(v.y, v.x), v.magnitude
					end

					local function radToDeg(x)
						return ((x + math.pi) / (2 * math.pi)) * 360
					end

					local function degToRad(degrees)
						return degrees * (math.pi / 180)
					end

					local function hexToRGB(hex)
						hex = hex:gsub("#","")
						if #hex ~= 6 then return 0, 0, 0 end
						local r = tonumber(hex:sub(1, 2), 16) or 0
						local g = tonumber(hex:sub(3, 4), 16) or 0
						local b = tonumber(hex:sub(5, 6), 16) or 0
						return r, g, b
					end

					local function clampInput(value, min, max)
						local num = tonumber(value)
						if num then
							return math.clamp(num, min, max)
						end
						return min
					end

					local function update()
						local c = fromHSV(hue, saturation, value)
						colour.BackgroundColor3 = c
						colour.BackgroundTransparency = clampInput(modifierInputs.Alpha.Text, 0, 1)

						modifierInputs.Red.Text = tostring(math.floor(c.r * 255 + 0.5))
						modifierInputs.Green.Text = tostring(math.floor(c.g * 255 + 0.5))
						modifierInputs.Blue.Text = tostring(math.floor(c.b * 255 + 0.5))
						modifierInputs.Alpha.Text = clampInput(modifierInputs.Alpha.Text, 0, 1)

						local hexColor = string.format("#%02X%02X%02X", 
							math.floor(c.r * 255 + 0.5),
							math.floor(c.g * 255 + 0.5),
							math.floor(c.b * 255 + 0.5))
						modifierInputs.Hex.Text = hexColor
					end

					local function UpdateSlide(iX)
						local rY = iX - slider.AbsolutePosition.X
						local cY = math.clamp(rY, 0, slider.AbsoluteSize.X - slide.AbsoluteSize.X)
						slide.Position = udim2(0, cY, 0.5, 0)
						value = 1 - (cY / (slider.AbsoluteSize.X - slide.AbsoluteSize.X))
						update()
					end

					local function UpdateRing(iX, iY)
						local r = wheel.AbsoluteSize.x / 2
						local d = v2(iX, iY) - wheel.AbsolutePosition - wheel.AbsoluteSize / 2

						if d:Dot(d) > r * r then
							d = d.unit * r
						end

						ring.Position = udim2(0.5, d.x, 0.5, d.y)
						local phi, len = toPolar(d * v2(1, -1))
						hue, saturation = radToDeg(phi) / 360, math.clamp(len / r, 0, 1)
						slider.BackgroundColor3 = fromHSV(hue, saturation, 1)
						update()
					end

					local function UpdateSlideFromValue(value)
						local cY = (1 - value) * (slider.AbsoluteSize.X - slide.AbsoluteSize.X)
						slide.Position = UDim2.new(0, cY, 0.5, 0)
					end

					local function UpdateRingFromHSV(hue, saturation)
						local r = wheel.AbsoluteSize.X / 2
						local phi = degToRad(hue * 360)
						local len = saturation * r
						local x = len * math.cos(phi)
						local y = len * math.sin(phi)

						ring.Position = UDim2.new(0.5, -x, 0.5, y)
						slider.BackgroundColor3 = fromHSV(hue, saturation, 1)
					end

					local function updateFromRGB()
						local r = clampInput(modifierInputs.Red.Text, 0, 255)
						local g = clampInput(modifierInputs.Green.Text, 0, 255)
						local b = clampInput(modifierInputs.Blue.Text, 0, 255)
						modifierInputs.Red.Text = r
						modifierInputs.Green.Text = g
						modifierInputs.Blue.Text = b

						hue, saturation, value = Color3.fromRGB(r, g, b):ToHSV()

						UpdateSlideFromValue(value)
						UpdateRingFromHSV(hue, saturation)
						update()
					end

					local function updateFromHex()
						local hex = modifierInputs.Hex.Text
						local r, g, b = hexToRGB(hex)

						r = clampInput(r, 0, 255)
						g = clampInput(g, 0, 255)
						b = clampInput(b, 0, 255)

						modifierInputs.Red.Text = r
						modifierInputs.Green.Text = g
						modifierInputs.Blue.Text = b

						hue, saturation, value = Color3.fromRGB(r, g, b):ToHSV()
						UpdateSlideFromValue(value)
						UpdateRingFromHSV(hue, saturation)
						update()
					end
					
					local function updateFromSettings()
						local r = math.floor(ColorpickerFunctions.Color.R * 255 + 0.5)
						local g = math.floor(ColorpickerFunctions.Color.G * 255 + 0.5)
						local b = math.floor(ColorpickerFunctions.Color.B * 255 + 0.5)
						modifierInputs.Red.Text = r
						modifierInputs.Green.Text = g
						modifierInputs.Blue.Text = b
						modifierInputs.Alpha.Text = isAlpha and ColorpickerFunctions.Alpha or 0
						
						local hexColor = string.format("#%02X%02X%02X", r,g,b)
						modifierInputs.Hex.Text = hexColor

						hue, saturation, value = Color3.fromRGB(r, g, b):ToHSV()
						
						color1.BackgroundColor3 = ColorpickerFunctions.Color
						color1.BackgroundTransparency = isAlpha and ColorpickerFunctions.Alpha or 0

						colour.BackgroundColor3 = Color3.fromRGB(r,g,b)
						colour.BackgroundTransparency = isAlpha and ColorpickerFunctions.Alpha or 0

						UpdateSlideFromValue(value)
						UpdateRingFromHSV(hue, saturation)
					end

					wheel.InputBegan:Connect(function(input)
						if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
							WheelDown = true
							UpdateRing(Mouse.X, Mouse.Y)
						end
					end)

					slider.InputBegan:Connect(function(input)
						if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
							SlideDown = true
							UpdateSlide(Mouse.X)
						end
					end)

					slider.InputEnded:Connect(function(input)
						if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
							SlideDown = false
						end
					end)

					wheel.InputEnded:Connect(function(input)
						if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
							WheelDown = false
						end
					end)

					UserInputService.InputChanged:Connect(function(input)
						if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
							if SlideDown then
								UpdateSlide(Mouse.X)
							elseif WheelDown then
								UpdateRing(Mouse.X, Mouse.Y)
							end
						end
					end)

					local function onFocusEnter(instance)
						local placeholder = instance.Text
						instance.Text = ""
						instance.PlaceholderText = placeholder
					end

					modifierInputs.Hex.FocusLost:Connect(updateFromHex)
					modifierInputs.Red.FocusLost:Connect(updateFromRGB)
					modifierInputs.Green.FocusLost:Connect(updateFromRGB)
					modifierInputs.Blue.FocusLost:Connect(updateFromRGB)
					modifierInputs.Alpha.FocusLost:Connect(update)

					modifierInputs.Hex.Focused:Connect(function()
						onFocusEnter(modifierInputs.Hex)
					end)
					modifierInputs.Red.Focused:Connect(function()
						onFocusEnter(modifierInputs.Red)
					end)
					modifierInputs.Green.Focused:Connect(function()
						onFocusEnter(modifierInputs.Green)
					end)
					modifierInputs.Blue.Focused:Connect(function()
						onFocusEnter(modifierInputs.Blue)
					end)
					modifierInputs.Alpha.Focused:Connect(function()
						onFocusEnter(modifierInputs.Alpha)
					end)
					
					local function makeCanvas()
						local ColorPickerCanvas = Instance.new("CanvasGroup")
						ColorPickerCanvas.Name = "ColorPickerCanvas"
						ColorPickerCanvas.BackgroundTransparency = 1
						ColorPickerCanvas.BorderSizePixel = 0
						ColorPickerCanvas.Size = UDim2.fromScale(1, 1)
						ColorPickerCanvas.ZIndex = 5
						ColorPickerCanvas.GroupTransparency = 1
						ColorPickerCanvas.Parent = base
						ColorPickerCanvas.Visible = false
						return ColorPickerCanvas
					end

					local function transition(isIn)
						local canvas = makeCanvas()
						local tweenTransparency = isIn and 0 or 1
						local stateTransparency = isIn and 1 or 0
						local tweenInfo = TweenInfo.new(0.1, Enum.EasingStyle.Sine)
						local canvasTween = Tween(canvas, tweenInfo, { GroupTransparency = tweenTransparency })

						colorPicker.Visible = true
						colorPicker.Parent = canvas
						canvas.Visible = true
						canvas.GroupTransparency = stateTransparency
						canvasTween:Play()
						canvasTween.Completed:Wait()

						if not isIn then
							colorPicker.Visible = false
							canvas.Visible = false
						end

						colorPicker.Parent = base
						canvas:Destroy()
					end

					local function colorpickerIn()
						transition(true)
					end

					local function colorpickerOut()
						transition(false)
					end

					interact.MouseButton1Click:Connect(colorpickerIn)
					
					cancel.MouseButton1Click:Connect(colorpickerOut)
					confirm.MouseButton1Click:Connect(function()
						colorpickerOut()
						local c = fromHSV(hue, saturation, value)
						ColorpickerFunctions.Color = Color3.fromRGB(c.r * 255, c.g * 255, c.b * 255)
						ColorpickerFunctions.Alpha = isAlpha and clampInput(modifierInputs.Alpha.Text, 0, 1)
						
						color1.BackgroundColor3 = ColorpickerFunctions.Color
						color1.BackgroundTransparency = isAlpha and ColorpickerFunctions.Alpha or 0
						
						colorC.BackgroundColor3 = ColorpickerFunctions.Color
						colorC.BackgroundTransparency = isAlpha and ColorpickerFunctions.Alpha or 0
						
						if Settings.Callback then
							task.spawn(function()
								Settings.Callback(ColorpickerFunctions.Color, isAlpha and ColorpickerFunctions.Alpha)
							end)
						end
					end)
					
					updateFromSettings()
					
					function ColorpickerFunctions:UpdateName(New)
						colorpickerName.Text = New
					end
					function ColorpickerFunctions:SetVisibility(State)
						colorpicker.Visible = State
					end
			
					function ColorpickerFunctions:SetColor(color3)
						ColorpickerFunctions.Color = color3
						colorC.BackgroundColor3 = color3
						
						local r = math.floor(ColorpickerFunctions.Color.R * 255 + 0.5)
						local g = math.floor(ColorpickerFunctions.Color.G * 255 + 0.5)
						local b = math.floor(ColorpickerFunctions.Color.B * 255 + 0.5)
						modifierInputs.Red.Text = r
						modifierInputs.Green.Text = g
						modifierInputs.Blue.Text = b

						local hexColor = string.format("#%02X%02X%02X", r,g,b)
						modifierInputs.Hex.Text = hexColor

						hue, saturation, value = Color3.fromRGB(r, g, b):ToHSV()

						color1.BackgroundColor3 = ColorpickerFunctions.Color
						colour.BackgroundColor3 = Color3.fromRGB(r,g,b)

						UpdateSlideFromValue(value)
						UpdateRingFromHSV(hue, saturation)
					end
					
					function ColorpickerFunctions:SetAlpha(alpha)
						ColorpickerFunctions.Alpha = alpha
						colorC.Transparency = alpha
						updateFromSettings()
					end
					
					attachTooltip(colorpicker, Settings.Tooltip)
					return ColorpickerFunctions
				end
				
				local function createModernCard(name, height)
					local card = Instance.new("Frame")
					card.Name = name
					card.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					card.BackgroundTransparency = 0.955
					card.BorderSizePixel = 0
					card.Size = UDim2.new(1, 0, 0, height)
					card.Parent = section

					local corner = Instance.new("UICorner")
					corner.CornerRadius = UDim.new(0, 6)
					corner.Parent = card

					local stroke = Instance.new("UIStroke")
					stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					stroke.Color = Color3.fromRGB(255, 255, 255)
					stroke.Transparency = 0.91
					stroke.Thickness = 1
					stroke.Parent = card

					return card, stroke
				end

				function SectionFunctions:ProgressBar(Settings)
					Settings = Settings or {}
					local ProgressFunctions = {}
					local maximum = math.max(tonumber(Settings.Max) or 100, 0.001)
					local value = math.clamp(tonumber(Settings.Value) or 0, 0, maximum)
					local color = Settings.Color or accentColor
					local card = createModernCard("ProgressBar", 58)

					local title = Instance.new("TextLabel")
					title.BackgroundTransparency = 1
					title.FontFace = Font.new(assets.interFont, Enum.FontWeight.Medium, Enum.FontStyle.Normal)
					title.Position = UDim2.fromOffset(12, 8)
					title.Size = UDim2.new(1, -80, 0, 18)
					title.Text = tostring(Settings.Title or Settings.Name or "Progress")
					title.TextColor3 = Color3.fromRGB(245, 245, 245)
					title.TextSize = 13
					title.TextTransparency = 0.22
					title.TextXAlignment = Enum.TextXAlignment.Left
					title.Parent = card

					local valueText = Instance.new("TextLabel")
					valueText.AnchorPoint = Vector2.new(1, 0)
					valueText.BackgroundTransparency = 1
					valueText.FontFace = Font.new(assets.interFont, Enum.FontWeight.SemiBold, Enum.FontStyle.Normal)
					valueText.Position = UDim2.new(1, -12, 0, 8)
					valueText.Size = UDim2.fromOffset(64, 18)
					valueText.TextColor3 = color
					valueText.TextSize = 12
					valueText.TextXAlignment = Enum.TextXAlignment.Right
					valueText.Parent = card

					local track = Instance.new("Frame")
					track.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					track.BackgroundTransparency = 0.9
					track.BorderSizePixel = 0
					track.Position = UDim2.new(0, 12, 1, -18)
					track.Size = UDim2.new(1, -24, 0, 5)
					track.ClipsDescendants = true
					track.Parent = card
					local trackCorner = Instance.new("UICorner")
					trackCorner.CornerRadius = UDim.new(1, 0)
					trackCorner.Parent = track

					local fill = Instance.new("Frame")
					fill.BackgroundColor3 = color
					fill.BorderSizePixel = 0
					fill.Size = UDim2.fromScale(value / maximum, 1)
					fill.Parent = track
					local fillCorner = Instance.new("UICorner")
					fillCorner.CornerRadius = UDim.new(1, 0)
					fillCorner.Parent = fill

					local function render(instant)
						local ratio = math.clamp(value / maximum, 0, 1)
						local suffix = Settings.Suffix
						valueText.Text = suffix and (tostring(math.floor(value * 100 + 0.5) / 100) .. tostring(suffix)) or (tostring(math.floor(ratio * 100 + 0.5)) .. "%")
						if instant then fill.Size = UDim2.fromScale(ratio, 1) else
							Tween(fill, TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromScale(ratio, 1) }):Play()
						end
					end

					function ProgressFunctions:SetValue(newValue)
						value = math.clamp(tonumber(newValue) or value, 0, maximum)
						render(false)
					end
					function ProgressFunctions:SetMax(newMax)
						maximum = math.max(tonumber(newMax) or maximum, 0.001)
						value = math.clamp(value, 0, maximum)
						render(false)
					end
					function ProgressFunctions:SetColor(newColor)
						color = newColor
						fill.BackgroundColor3 = newColor
						valueText.TextColor3 = newColor
					end
					function ProgressFunctions:SetTitle(newTitle) title.Text = tostring(newTitle or "") end
					function ProgressFunctions:SetVisibility(state) card.Visible = state == true end
					render(true)
					return ProgressFunctions
				end

				function SectionFunctions:Status(Settings)
					Settings = Settings or {}
					local StatusFunctions = {}
					local statusColor = Settings.Color or Color3.fromRGB(73, 209, 125)
					local card, stroke = createModernCard("Status", 62)

					local icon = Instance.new("ImageLabel")
					icon.BackgroundColor3 = statusColor
					icon.BackgroundTransparency = 0.83
					icon.Position = UDim2.fromOffset(11, 13)
					icon.Size = UDim2.fromOffset(36, 36)
					icon.Parent = card
					local iconCorner = Instance.new("UICorner")
					iconCorner.CornerRadius = UDim.new(0, 9)
					iconCorner.Parent = icon
					MacLib:ApplyIcon(icon, Settings.Icon or "circle-check", Settings.IconColor or statusColor)

					local title = Instance.new("TextLabel")
					title.BackgroundTransparency = 1
					title.FontFace = Font.new(assets.interFont, Enum.FontWeight.SemiBold, Enum.FontStyle.Normal)
					title.Position = UDim2.fromOffset(58, 11)
					title.Size = UDim2.new(1, -130, 0, 19)
					title.Text = tostring(Settings.Title or Settings.Name or "Status")
					title.TextColor3 = Color3.fromRGB(248, 248, 248)
					title.TextSize = 13
					title.TextTransparency = 0.12
					title.TextXAlignment = Enum.TextXAlignment.Left
					title.Parent = card

					local description = Instance.new("TextLabel")
					description.BackgroundTransparency = 1
					description.FontFace = Font.new(assets.interFont)
					description.Position = UDim2.fromOffset(58, 31)
					description.Size = UDim2.new(1, -70, 0, 18)
					description.Text = tostring(Settings.Description or "Ready")
					description.TextColor3 = Color3.fromRGB(255, 255, 255)
					description.TextSize = 11
					description.TextTransparency = 0.52
					description.TextTruncate = Enum.TextTruncate.AtEnd
					description.TextXAlignment = Enum.TextXAlignment.Left
					description.Parent = card

					local badge = Instance.new("TextLabel")
					badge.AnchorPoint = Vector2.new(1, 0)
					badge.AutomaticSize = Enum.AutomaticSize.X
					badge.BackgroundColor3 = statusColor
					badge.BackgroundTransparency = 0.82
					badge.FontFace = Font.new(assets.interFont, Enum.FontWeight.SemiBold, Enum.FontStyle.Normal)
					badge.Position = UDim2.new(1, -11, 0, 12)
					badge.Size = UDim2.fromOffset(0, 20)
					badge.Text = tostring(Settings.Status or "ONLINE")
					badge.TextColor3 = statusColor
					badge.TextSize = 9
					badge.Parent = card
					local badgePadding = Instance.new("UIPadding")
					badgePadding.PaddingLeft = UDim.new(0, 7)
					badgePadding.PaddingRight = UDim.new(0, 7)
					badgePadding.Parent = badge
					local badgeCorner = Instance.new("UICorner")
					badgeCorner.CornerRadius = UDim.new(1, 0)
					badgeCorner.Parent = badge

					function StatusFunctions:SetStatus(text, newColor)
						badge.Text = tostring(text or "")
						if newColor then
							statusColor = newColor
							badge.BackgroundColor3 = newColor
							badge.TextColor3 = newColor
							icon.BackgroundColor3 = newColor
							icon.ImageColor3 = newColor
							stroke.Color = newColor
							stroke.Transparency = 0.82
						end
					end
					function StatusFunctions:SetTitle(text) title.Text = tostring(text or "") end
					function StatusFunctions:SetDescription(text) description.Text = tostring(text or "") end
					function StatusFunctions:SetIcon(newIcon, newColor) return MacLib:ApplyIcon(icon, newIcon, newColor or statusColor) end
					function StatusFunctions:SetVisibility(state) card.Visible = state == true end
					return StatusFunctions
				end

				-- Wide session card with live telemetry. The caller may replace any value
				-- with SetMetric without rebuilding the card.
				function SectionFunctions:Overview(Settings)
					Settings = Settings or {}
					local API = {}
					local card, stroke = createModernCard("Overview", 176)
					stroke.Transparency = 0.86
					local avatar = Instance.new("ImageLabel")
					avatar.BackgroundColor3 = accentColor; avatar.BackgroundTransparency = 0.82
					avatar.Position = UDim2.fromOffset(15, 15); avatar.Size = UDim2.fromOffset(48, 48)
					avatar.Image = tostring(Settings.Image or headshotImage or "rbxassetid://0"); avatar.Parent = card
					local avatarCorner = Instance.new("UICorner"); avatarCorner.CornerRadius = UDim.new(1, 0); avatarCorner.Parent = avatar
					local avatarStroke = Instance.new("UIStroke"); avatarStroke.Color = accentColor; avatarStroke.Transparency = .25; avatarStroke.Thickness = 2; avatarStroke.Parent = avatar

					local heading = Instance.new("TextLabel")
					heading.BackgroundTransparency=1; heading.Position=UDim2.fromOffset(76,16); heading.Size=UDim2.new(1,-145,0,24)
					heading.FontFace=Font.new(assets.interFont,Enum.FontWeight.SemiBold); heading.TextSize=15; heading.TextColor3=Color3.fromRGB(248,248,248)
					heading.TextXAlignment=Enum.TextXAlignment.Left; heading.TextTruncate=Enum.TextTruncate.AtEnd; heading.Text=tostring(Settings.Title or ("Hello, "..LocalPlayer.DisplayName)); heading.Parent=card
					local sub = Instance.new("TextLabel")
					sub.BackgroundTransparency=1; sub.Position=UDim2.fromOffset(76,39); sub.Size=UDim2.new(1,-180,0,18)
					sub.FontFace=Font.new(assets.interFont); sub.TextSize=10; sub.TextColor3=Color3.fromRGB(255,255,255); sub.TextTransparency=.5
					sub.TextXAlignment=Enum.TextXAlignment.Left; sub.Text=tostring(Settings.Subtitle or "Live session information"); sub.Parent=card
					local badge=Instance.new("TextLabel"); badge.AnchorPoint=Vector2.new(1,0); badge.AutomaticSize=Enum.AutomaticSize.X
					badge.Position=UDim2.new(1,-15,0,22); badge.Size=UDim2.fromOffset(0,22); badge.BackgroundColor3=Color3.fromRGB(43,196,112); badge.BackgroundTransparency=.78
					badge.FontFace=Font.new(assets.interFont,Enum.FontWeight.SemiBold); badge.TextSize=9; badge.TextColor3=Color3.fromRGB(75,229,143); badge.Text=tostring(Settings.Status or "ACTIVE"); badge.Parent=card
					local badgePadding=Instance.new("UIPadding"); badgePadding.PaddingLeft=UDim.new(0,9); badgePadding.PaddingRight=UDim.new(0,9); badgePadding.Parent=badge
					local badgeCorner=Instance.new("UICorner"); badgeCorner.CornerRadius=UDim.new(1,0); badgeCorner.Parent=badge

					local metricHolder=Instance.new("Frame"); metricHolder.BackgroundColor3=Color3.fromRGB(5,6,9); metricHolder.BackgroundTransparency=.42
					metricHolder.Position=UDim2.fromOffset(14,76); metricHolder.Size=UDim2.new(1,-28,0,84); metricHolder.Parent=card
					local metricCorner=Instance.new("UICorner"); metricCorner.CornerRadius=UDim.new(0,10); metricCorner.Parent=metricHolder
					local metricGrid=Instance.new("UIGridLayout"); metricGrid.CellPadding=UDim2.fromOffset(4,4); metricGrid.CellSize=UDim2.new(.25,-3,.5,-2); metricGrid.SortOrder=Enum.SortOrder.LayoutOrder; metricGrid.Parent=metricHolder
					local labels={}
					local defaults={{"FPS","--","gauge"},{"Ping","--","wifi"},{"Executor","Unknown","cpu"},{"Place",game.Name,"map-pin"},{"Country","--","globe"},{"Time",os.date("%H:%M"),"clock"},{"Players",#Players:GetPlayers().." / "..Players.MaxPlayers,"users"},{"Runtime","0:00","timer"}}
					local metrics=Settings.Metrics or defaults
					for index=1,8 do
						local data=metrics[index] or defaults[index]
						local cell=Instance.new("Frame"); cell.BackgroundTransparency=1; cell.LayoutOrder=index; cell.Parent=metricHolder
						local icon=Instance.new("ImageLabel"); icon.BackgroundColor3=Color3.fromRGB(255,255,255); icon.BackgroundTransparency=.9; icon.Position=UDim2.fromOffset(8,9); icon.Size=UDim2.fromOffset(24,24); icon.Parent=cell
						local iconCorner=Instance.new("UICorner"); iconCorner.CornerRadius=UDim.new(1,0); iconCorner.Parent=icon; MacLib:ApplyIcon(icon,data.Icon or data[3] or "circle",Color3.fromRGB(238,239,243))
						local value=Instance.new("TextLabel"); value.BackgroundTransparency=1; value.Position=UDim2.fromOffset(39,5); value.Size=UDim2.new(1,-42,0,18); value.FontFace=Font.new(assets.interFont,Enum.FontWeight.SemiBold); value.TextSize=11; value.TextColor3=Color3.fromRGB(244,244,244); value.TextXAlignment=Enum.TextXAlignment.Left; value.Text=tostring(data.Value or data[2] or "-"); value.Parent=cell
						local label=Instance.new("TextLabel"); label.BackgroundTransparency=1; label.Position=UDim2.fromOffset(39,22); label.Size=UDim2.new(1,-42,0,14); label.FontFace=Font.new(assets.interFont); label.TextSize=9; label.TextTransparency=.58; label.TextColor3=Color3.new(1,1,1); label.TextXAlignment=Enum.TextXAlignment.Left; label.Text=tostring(data.Label or data[1] or ""); label.Parent=cell
						labels[index]=value
						labels[string.lower(label.Text)]=value
					end
					local function fitOverview()
						local compact=card.AbsoluteSize.X>0 and card.AbsoluteSize.X<430
						card.Size=UDim2.new(1,0,0,compact and 244 or 176)
						metricHolder.Size=UDim2.new(1,-28,0,compact and 152 or 84)
						metricGrid.CellSize=compact and UDim2.new(.5,-2,.25,-3) or UDim2.new(.25,-3,.5,-2)
					end
					card:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitOverview)
					task.defer(fitOverview)
					function API:SetMetric(name,value) local target=type(name)=="number" and labels[name] or labels[string.lower(tostring(name))]; if target then target.Text=tostring(value) end end
					function API:SetStatus(text,color) badge.Text=tostring(text or ""); if color then badge.TextColor3=color; badge.BackgroundColor3=color end end
					function API:SetTitle(text) heading.Text=tostring(text or "") end
					function API:SetVisibility(state) card.Visible=state==true end
					if Settings.Live ~= false then
						task.spawn(function()
							local frames,lastFrames,lastTime=0,0,os.clock()
							local renderConnection=RunService.RenderStepped:Connect(function() frames=frames+1 end)
							while card.Parent and macLib.Parent do
								local now=os.clock(); local elapsed=math.max(now-lastTime,.01); API:SetMetric("FPS",math.floor((frames-lastFrames)/elapsed+.5)); lastFrames=frames; lastTime=now
								local ping=0; pcall(function() ping=math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue()+.5) end); API:SetMetric("Ping",ping.." ms")
								local executor="Unknown"; pcall(function() if identifyexecutor then executor=tostring((identifyexecutor())) end end); API:SetMetric("Executor",executor)
								API:SetMetric("Players",#Players:GetPlayers().." / "..Players.MaxPlayers); API:SetMetric("Time",os.date("%H:%M"))
								local seconds=math.floor(os.clock()-windowStartedAt); API:SetMetric("Runtime",string.format("%d:%02d",math.floor(seconds/60),seconds%60)); task.wait(1)
							end
							renderConnection:Disconnect()
						end)
					end
					return API
				end

				-- Inventory/gallery cards with explicit unavailable/owned state.
				function SectionFunctions:ItemGrid(Settings)
					Settings=Settings or {}; local API={}; local height=tonumber(Settings.Height) or 260
					local card=createModernCard("ItemGrid",height)
					local heading=Instance.new("TextLabel"); heading.BackgroundTransparency=1; heading.Position=UDim2.fromOffset(12,8); heading.Size=UDim2.new(1,-24,0,20); heading.FontFace=Font.new(assets.interFont,Enum.FontWeight.SemiBold); heading.TextSize=12; heading.TextColor3=Color3.fromRGB(245,245,245); heading.TextXAlignment=Enum.TextXAlignment.Left; heading.Text=tostring(Settings.Title or "Items"); heading.Parent=card
					local scroll=Instance.new("ScrollingFrame"); scroll.BackgroundTransparency=1; scroll.BorderSizePixel=0; scroll.Position=UDim2.fromOffset(10,35); scroll.Size=UDim2.new(1,-20,1,-45); scroll.AutomaticCanvasSize=Enum.AutomaticSize.Y; scroll.CanvasSize=UDim2.new(); scroll.ScrollBarThickness=2; scroll.Parent=card
					local layout=Instance.new("UIGridLayout"); layout.CellPadding=UDim2.fromOffset(7,7); layout.CellSize=Settings.CellSize or UDim2.fromOffset(92,108); layout.SortOrder=Enum.SortOrder.LayoutOrder; layout.Parent=scroll
					local items={}
					local function addItem(data,index)
						local item=Instance.new("TextButton"); item.AutoButtonColor=false; item.Text=""; item.BackgroundColor3=Color3.fromRGB(22,21,24); item.BackgroundTransparency=.18; item.LayoutOrder=index; item.Parent=scroll
						local corner=Instance.new("UICorner"); corner.CornerRadius=UDim.new(0,8); corner.Parent=item
						local itemStroke=Instance.new("UIStroke"); itemStroke.Color=(data.Owned==true) and Color3.fromRGB(45,204,135) or Color3.fromRGB(235,89,89); itemStroke.Transparency=.18; itemStroke.Parent=item
						local image=Instance.new("ImageLabel"); image.BackgroundTransparency=1; image.Position=UDim2.fromOffset(14,10); image.Size=UDim2.new(1,-28,0,54); image.ScaleType=Enum.ScaleType.Fit; image.Parent=item; MacLib:ApplyIcon(image,data.Image or data.Icon or "",Color3.new(1,1,1))
						local name=Instance.new("TextLabel"); name.BackgroundTransparency=1; name.Position=UDim2.fromOffset(5,67); name.Size=UDim2.new(1,-10,0,28); name.FontFace=Font.new(assets.interFont); name.TextSize=9; name.TextWrapped=true; name.TextColor3=Color3.fromRGB(225,225,225); name.Text=tostring(data.Name or data.Title or "Item"); name.Parent=item
						local state=Instance.new("TextLabel"); state.AnchorPoint=Vector2.new(1,0); state.Position=UDim2.new(1,-5,0,5); state.Size=UDim2.fromOffset(20,20); state.BackgroundColor3=(data.Owned==true) and Color3.fromRGB(35,193,127) or Color3.fromRGB(238,91,91); state.Text=(data.Owned==true) and "v" or "x"; state.TextColor3=Color3.new(1,1,1); state.TextSize=12; state.FontFace=Font.new(assets.interFont,Enum.FontWeight.Bold); state.Parent=item
						local stateCorner=Instance.new("UICorner"); stateCorner.CornerRadius=UDim.new(1,0); stateCorner.Parent=state
						local bar=Instance.new("Frame"); bar.AnchorPoint=Vector2.new(.5,1); bar.Position=UDim2.new(.5,0,1,-5); bar.Size=UDim2.new(.55,0,0,3); bar.BorderSizePixel=0; bar.BackgroundColor3=data.Color or accentColor; bar.Parent=item
						local barCorner=Instance.new("UICorner"); barCorner.CornerRadius=UDim.new(1,0); barCorner.Parent=bar
						items[tostring(data.Id or data.Name or data.Title or index)]={Button=item,State=state,Stroke=itemStroke,Data=data}
						item.MouseButton1Click:Connect(function() if Settings.Callback then task.spawn(Settings.Callback,data,API) end end)
					end
					function API:SetItems(values) for _,value in pairs(items) do value.Button:Destroy() end; table.clear(items); for index,data in ipairs(values or {}) do addItem(data,index) end end
					function API:SetOwned(id,owned) local value=items[tostring(id)]; if not value then return end; value.State.Text=owned and "v" or "x"; value.State.BackgroundColor3=owned and Color3.fromRGB(35,193,127) or Color3.fromRGB(238,91,91); value.Stroke.Color=owned and Color3.fromRGB(45,204,135) or Color3.fromRGB(235,89,89) end
					function API:SetVisibility(state) card.Visible=state==true end
					API:SetItems(Settings.Items or Settings.Values or {}); return API
				end

				-- Rich feature state card. SetActive records the start time and exposes it
				-- to the optional telemetry launcher.
				function SectionFunctions:FeatureStatus(Settings)
					Settings=Settings or {}; local API={}; local color=Settings.Color or accentColor; local card=createModernCard("FeatureStatus",128); local startedAt
					local icon=Instance.new("ImageLabel"); icon.BackgroundColor3=Color3.fromRGB(255,255,255); icon.BackgroundTransparency=.9; icon.Position=UDim2.fromOffset(13,13); icon.Size=UDim2.fromOffset(46,46); icon.Parent=card; local iconCorner=Instance.new("UICorner"); iconCorner.CornerRadius=UDim.new(1,0); iconCorner.Parent=icon; MacLib:ApplyIcon(icon,Settings.Icon or "activity",Color3.fromRGB(238,239,243))
					local title=Instance.new("TextLabel"); title.BackgroundTransparency=1; title.Position=UDim2.fromOffset(70,13); title.Size=UDim2.new(1,-145,0,21); title.FontFace=Font.new(assets.interFont,Enum.FontWeight.SemiBold); title.TextSize=14; title.TextColor3=Color3.fromRGB(246,246,246); title.TextXAlignment=Enum.TextXAlignment.Left; title.TextTruncate=Enum.TextTruncate.AtEnd; title.Text=tostring(Settings.Title or "Feature is off"); title.Parent=card
					local description=Instance.new("TextLabel"); description.BackgroundTransparency=1; description.Position=UDim2.fromOffset(70,36); description.Size=UDim2.new(1,-85,0,18); description.FontFace=Font.new(assets.interFont); description.TextSize=10; description.TextTransparency=.52; description.TextColor3=Color3.new(1,1,1); description.TextXAlignment=Enum.TextXAlignment.Left; description.Text=tostring(Settings.Description or "Turn on a feature below"); description.Parent=card
					local badge=Instance.new("TextLabel"); badge.AnchorPoint=Vector2.new(1,0); badge.Position=UDim2.new(1,-12,0,17); badge.Size=UDim2.fromOffset(55,21); badge.BackgroundColor3=Color3.fromRGB(255,255,255); badge.BackgroundTransparency=.9; badge.TextColor3=Color3.fromRGB(210,210,210); badge.TextSize=9; badge.Text="IDLE"; badge.Parent=card; local badgeCorner=Instance.new("UICorner"); badgeCorner.CornerRadius=UDim.new(1,0); badgeCorner.Parent=badge
					local stats=Instance.new("Frame"); stats.BackgroundColor3=Color3.fromRGB(5,6,8); stats.BackgroundTransparency=.46; stats.Position=UDim2.fromOffset(13,76); stats.Size=UDim2.new(1,-26,0,38); stats.Parent=card; local statsCorner=Instance.new("UICorner"); statsCorner.CornerRadius=UDim.new(0,9); statsCorner.Parent=stats
					local statsGrid=Instance.new("UIGridLayout"); statsGrid.CellSize=UDim2.new(.25,0,1,0); statsGrid.Parent=stats; local labels={}
					for index,data in ipairs(Settings.Metrics or {{Label="Runtime",Value="-"},{Label="Target",Value="-"},{Label="Count",Value="0"},{Label="State",Value="Idle"}}) do
						local holder=Instance.new("Frame"); holder.BackgroundTransparency=1; holder.LayoutOrder=index; holder.Parent=stats
						local value=Instance.new("TextLabel"); value.BackgroundTransparency=1; value.Position=UDim2.fromOffset(5,4); value.Size=UDim2.new(1,-10,0,15); value.FontFace=Font.new(assets.interFont,Enum.FontWeight.SemiBold); value.TextSize=10; value.TextColor3=Color3.fromRGB(240,240,240); value.Text=tostring(data.Value or "-"); value.Parent=holder
						local label=Instance.new("TextLabel"); label.BackgroundTransparency=1; label.Position=UDim2.fromOffset(5,18); label.Size=UDim2.new(1,-10,0,12); label.FontFace=Font.new(assets.interFont); label.TextSize=8; label.TextTransparency=.6; label.TextColor3=Color3.new(1,1,1); label.Text=tostring(data.Label or ""); label.Parent=holder; labels[index]=value; labels[string.lower(label.Text)]=value
					end
					function API:SetMetric(name,value) local target=type(name)=="number" and labels[name] or labels[string.lower(tostring(name))]; if target then target.Text=tostring(value) end end
					function API:SetActive(state,name)
						if state then startedAt=startedAt or os.clock(); badge.Text="ACTIVE"; badge.TextColor3=Color3.fromRGB(69,224,139); title.Text=tostring(name or Settings.ActiveTitle or Settings.Title or "Feature is running"); WindowFunctions:SetActivity(Settings.ActivityName or title.Text,true,description.Text)
						else startedAt=nil; badge.Text="IDLE"; badge.TextColor3=Color3.fromRGB(210,210,210); WindowFunctions:SetActivity(Settings.ActivityName or title.Text,false) end
					end
					function API:SetTitle(value) title.Text=tostring(value or "") end; function API:SetDescription(value) description.Text=tostring(value or "") end; function API:SetVisibility(state) card.Visible=state==true end
					task.spawn(function() while card.Parent and macLib.Parent do if startedAt then local seconds=math.floor(os.clock()-startedAt); API:SetMetric("Runtime",string.format("%d:%02d",math.floor(seconds/60),seconds%60)) end; task.wait(1) end end)
					API:SetActive(Settings.Active==true); return API
				end

				function SectionFunctions:ButtonRow(Settings)
					Settings = Settings or {}
					local RowFunctions = { Buttons = {} }
					local row = Instance.new("Frame")
					row.Name = "ButtonRow"
					row.AutomaticSize = Enum.AutomaticSize.Y
					row.BackgroundTransparency = 1
					row.Size = UDim2.new(1, 0, 0, 34)
					row.Parent = section
					local layout = Instance.new("UIListLayout")
					layout.FillDirection = Enum.FillDirection.Horizontal
					layout.Padding = UDim.new(0, 7)
					layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
					layout.SortOrder = Enum.SortOrder.LayoutOrder
					layout.Parent = row

					local buttons = Settings.Buttons or Settings.Values or {}
					for index, buttonSettings in ipairs(buttons) do
						local item = Instance.new("TextButton")
						item.Name = "Action" .. index
						item.AutoButtonColor = false
						item.BackgroundColor3 = buttonSettings.Color or Color3.fromRGB(255, 255, 255)
						item.BackgroundTransparency = buttonSettings.Color and 0.82 or 0.94
						item.BorderSizePixel = 0
						item.FontFace = Font.new(assets.interFont, Enum.FontWeight.Medium, Enum.FontStyle.Normal)
						item.Size = UDim2.new(1 / math.max(#buttons, 1), -7, 0, 34)
						item.Text = ""
						item.TextColor3 = Color3.fromRGB(245, 245, 245)
						item.TextSize = 11
						item.Parent = row
						local itemCorner = Instance.new("UICorner")
						itemCorner.CornerRadius = UDim.new(0, 6)
						itemCorner.Parent = item
						local itemStroke = Instance.new("UIStroke")
						itemStroke.Color = buttonSettings.Color or Color3.fromRGB(255, 255, 255)
						itemStroke.Transparency = 0.88
						itemStroke.Parent = item
						local itemTitle = Instance.new("TextLabel")
						itemTitle.BackgroundTransparency = 1
						itemTitle.FontFace = Font.new(assets.interFont, Enum.FontWeight.Medium, Enum.FontStyle.Normal)
						itemTitle.Position = UDim2.fromOffset(buttonSettings.Icon and 31 or 8, 0)
						itemTitle.Size = UDim2.new(1, buttonSettings.Icon and -38 or -16, 1, 0)
						itemTitle.Text = tostring(buttonSettings.Title or buttonSettings.Name or "Action")
						itemTitle.TextColor3 = Color3.fromRGB(245, 245, 245)
						itemTitle.TextSize = 11
						itemTitle.TextTruncate = Enum.TextTruncate.AtEnd
						itemTitle.TextXAlignment = buttonSettings.Icon and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center
						itemTitle.Parent = item
						if buttonSettings.Icon then
							local rowIcon = Instance.new("ImageLabel")
							rowIcon.BackgroundTransparency = 1
							rowIcon.Position = UDim2.fromOffset(9, 9)
							rowIcon.Size = UDim2.fromOffset(16, 16)
							rowIcon.Parent = item
							MacLib:ApplyIcon(rowIcon, buttonSettings.Icon, buttonSettings.IconColor or buttonSettings.Color or Color3.fromRGB(220, 220, 220))
						end
						item.MouseEnter:Connect(function()
							Tween(item, TweenInfo.new(0.14, Enum.EasingStyle.Sine), { BackgroundTransparency = buttonSettings.Color and 0.7 or 0.88 }):Play()
							Tween(itemStroke, TweenInfo.new(0.14, Enum.EasingStyle.Sine), { Transparency = 0.62 }):Play()
						end)
						item.MouseLeave:Connect(function()
							Tween(item, TweenInfo.new(0.14, Enum.EasingStyle.Sine), { BackgroundTransparency = buttonSettings.Color and 0.82 or 0.94 }):Play()
							Tween(itemStroke, TweenInfo.new(0.14, Enum.EasingStyle.Sine), { Transparency = 0.88 }):Play()
						end)
						item.MouseButton1Click:Connect(function()
							if buttonSettings.Callback then task.spawn(buttonSettings.Callback) end
						end)
						RowFunctions.Buttons[index] = item
					end
					function RowFunctions:SetVisibility(state) row.Visible = state == true end
					function RowFunctions:SetEnabled(index, state)
						local item = RowFunctions.Buttons[index]
						if item then
							item.Active = state == true
							local label = item:FindFirstChildWhichIsA("TextLabel")
							if label then label.TextTransparency = state and 0 or 0.55 end
						end
					end
					return RowFunctions
				end

				function SectionFunctions:Code(Settings)
					Settings = Settings or {}
					local CodeFunctions = {}
					local card = createModernCard("Code", tonumber(Settings.Height) or 92)
					card.ClipsDescendants = true

					local language = Instance.new("TextLabel")
					language.BackgroundTransparency = 1
					language.FontFace = Font.new(assets.interFont, Enum.FontWeight.SemiBold, Enum.FontStyle.Normal)
					language.Position = UDim2.fromOffset(11, 7)
					language.Size = UDim2.new(1, -70, 0, 17)
					language.Text = string.upper(tostring(Settings.Language or "LUAU"))
					language.TextColor3 = accentColor
					language.TextSize = 9
					language.TextXAlignment = Enum.TextXAlignment.Left
					language.Parent = card

					local copy = Instance.new("TextButton")
					copy.AnchorPoint = Vector2.new(1, 0)
					copy.AutoButtonColor = false
					copy.BackgroundTransparency = 1
					copy.FontFace = Font.new(assets.interFont, Enum.FontWeight.Medium, Enum.FontStyle.Normal)
					copy.Position = UDim2.new(1, -10, 0, 6)
					copy.Size = UDim2.fromOffset(45, 18)
					copy.Text = "Copy"
					copy.TextColor3 = Color3.fromRGB(255, 255, 255)
					copy.TextSize = 10
					copy.TextTransparency = 0.42
					copy.Parent = card

					local codeText = Instance.new("TextLabel")
					codeText.BackgroundTransparency = 1
					codeText.FontFace = Font.fromEnum(Enum.Font.Code)
					codeText.Position = UDim2.fromOffset(11, 29)
					codeText.Size = UDim2.new(1, -22, 1, -37)
					codeText.Text = tostring(Settings.Code or Settings.Text or "")
					codeText.TextColor3 = Color3.fromRGB(218, 224, 230)
					codeText.TextSize = 11
					codeText.TextTransparency = 0.16
					codeText.TextTruncate = Enum.TextTruncate.AtEnd
					codeText.TextWrapped = true
					codeText.TextXAlignment = Enum.TextXAlignment.Left
					codeText.TextYAlignment = Enum.TextYAlignment.Top
					codeText.Parent = card

					copy.MouseButton1Click:Connect(function()
						local clipboard = setclipboard or toclipboard
						if clipboard then pcall(clipboard, codeText.Text) end
						copy.Text = "Copied"
						task.delay(1.15, function() if copy.Parent then copy.Text = "Copy" end end)
						if Settings.Callback then task.spawn(Settings.Callback, codeText.Text) end
					end)
					function CodeFunctions:SetCode(text) codeText.Text = tostring(text or "") end
					function CodeFunctions:SetLanguage(text) language.Text = string.upper(tostring(text or "")) end
					function CodeFunctions:SetVisibility(state) card.Visible = state == true end
					return CodeFunctions
				end

				function SectionFunctions:AddDiscordBox(IdOrSettings, MaybeSettings)
					local Settings
					if type(IdOrSettings) == "table" then
						Settings = IdOrSettings
					else
						Settings = MaybeSettings or {}
						Settings.Id = Settings.Id or IdOrSettings
					end
					local DiscordFunctions = {}
					local destroyed = false
					local accent = Settings.Color or accentColor
					local onlineColor = Settings.OnlineColor or Color3.fromRGB(79, 207, 128)

					local function extractInviteCode(value)
						value = tostring(value or "")
						value = value:gsub("%s+", "")
						local code = value:match("discord%.gg/([^/%?]+)")
							or value:match("discord%.com/invite/([^/%?]+)")
							or value:match("discordapp%.com/invite/([^/%?]+)")
						if code then return code end
						return value:match("^([^/%?]+)$")
					end

					local inviteCode = extractInviteCode(Settings.Code or Settings.InviteCode or Settings.Invite or Settings.Link or Settings.Url)
					local inviteLink = tostring(Settings.Invite or Settings.Link or Settings.Url or "")
					if inviteCode and not inviteLink:match("^https?://") then inviteLink = "https://discord.gg/" .. inviteCode end

					local card, cardStroke = createModernCard("DiscordBox", 130)
					card.BackgroundTransparency = 0.965
					cardStroke.Transparency = 0.9

					local top = Instance.new("Frame")
					top.BackgroundTransparency = 1
					top.Position = UDim2.fromOffset(12, 10)
					top.Size = UDim2.new(1, -24, 0, 39)
					top.Parent = card

					local iconBack = Instance.new("Frame")
					local rawDiscordIcon = Settings.Icon or "messages-square"
					local isAssetDiscordIcon = type(rawDiscordIcon) == "number"
						or (type(rawDiscordIcon) == "string" and (rawDiscordIcon:match("^rbxassetid://") or rawDiscordIcon:match("^%d+$")))
					iconBack.BackgroundColor3 = accent
					iconBack.BackgroundTransparency = isAssetDiscordIcon and 1 or 0.86
					iconBack.BorderSizePixel = 0
					iconBack.ClipsDescendants = true
					iconBack.Size = UDim2.fromOffset(38, 38)
					iconBack.Parent = top
					local iconBackCorner = Instance.new("UICorner")
					iconBackCorner.CornerRadius = UDim.new(0, 9)
					iconBackCorner.Parent = iconBack

					local icon = Instance.new("ImageLabel")
					icon.AnchorPoint = Vector2.new(0.5, 0.5)
					icon.BackgroundTransparency = 1
					icon.Position = UDim2.fromScale(0.5, 0.5)
					icon.Size = isAssetDiscordIcon and UDim2.fromScale(1, 1) or UDim2.fromOffset(19, 19)
					icon.ScaleType = Enum.ScaleType.Fit
					icon.Parent = iconBack
					if isAssetDiscordIcon then
						local asset = type(rawDiscordIcon) == "number" and ("rbxassetid://" .. tostring(rawDiscordIcon)) or tostring(rawDiscordIcon)
						if asset:match("^%d+$") then asset = "rbxassetid://" .. asset end
						icon.Image = asset
						icon.ImageRectOffset = Vector2.zero
						icon.ImageRectSize = Vector2.zero
						icon.ImageColor3 = Settings.IconColor or Color3.fromRGB(255, 255, 255)
						icon.ImageTransparency = 0
						icon.Visible = true
						if Settings.FallbackIcon then
							task.spawn(function()
								local loaded = pcall(function()
									ContentProvider:PreloadAsync({ icon })
								end)
								if icon.Parent and (not loaded or not icon.IsLoaded) then
									MacLib:ApplyIcon(icon, Settings.FallbackIcon, Settings.FallbackIconColor or Color3.fromRGB(255,255,255))
									icon.ImageTransparency = 0
									icon.Visible = true
								end
							end)
						end
					else
						MacLib:ApplyIcon(icon, rawDiscordIcon, Settings.IconColor or Color3.fromRGB(225, 227, 232))
					end

					local title = Instance.new("TextLabel")
					title.BackgroundTransparency = 1
					title.FontFace = Font.new(assets.interFont, Enum.FontWeight.SemiBold, Enum.FontStyle.Normal)
					title.Position = UDim2.fromOffset(49, 1)
					title.Size = UDim2.new(1, -105, 0, 19)
					title.Text = tostring(Settings.Title or Settings.Name or "Discord Community")
					title.TextColor3 = Color3.fromRGB(248, 248, 248)
					title.TextSize = 13
					title.TextTransparency = 0.1
					title.TextTruncate = Enum.TextTruncate.AtEnd
					title.TextXAlignment = Enum.TextXAlignment.Left
					title.Parent = top

					local subtitle = Instance.new("TextLabel")
					subtitle.BackgroundTransparency = 1
					subtitle.FontFace = Font.new(assets.interFont)
					subtitle.Position = UDim2.fromOffset(49, 20)
					subtitle.Size = UDim2.new(1, -105, 0, 16)
					subtitle.Text = tostring(Settings.Description or Settings.Subtitle or (inviteCode and ("discord.gg/" .. inviteCode) or "Community server"))
					subtitle.TextColor3 = Color3.fromRGB(255, 255, 255)
					subtitle.TextSize = 10
					subtitle.TextTransparency = 0.58
					subtitle.TextTruncate = Enum.TextTruncate.AtEnd
					subtitle.TextXAlignment = Enum.TextXAlignment.Left
					subtitle.Parent = top

					local refresh = Instance.new("TextButton")
					refresh.AnchorPoint = Vector2.new(1, 0.5)
					refresh.AutoButtonColor = false
					refresh.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					refresh.BackgroundTransparency = 0.95
					refresh.BorderSizePixel = 0
					refresh.Position = UDim2.new(1, 0, 0.5, 0)
					refresh.Size = UDim2.fromOffset(32, 32)
					refresh.Text = ""
					refresh.Parent = top
					local refreshCorner = Instance.new("UICorner")
					refreshCorner.CornerRadius = UDim.new(0, 8)
					refreshCorner.Parent = refresh
					local refreshStroke = Instance.new("UIStroke")
					refreshStroke.Color = Color3.fromRGB(255, 255, 255)
					refreshStroke.Transparency = 0.9
					refreshStroke.Parent = refresh
					local refreshIcon = Instance.new("ImageLabel")
					refreshIcon.AnchorPoint = Vector2.new(0.5, 0.5)
					refreshIcon.BackgroundTransparency = 1
					refreshIcon.Position = UDim2.fromScale(0.5, 0.5)
					refreshIcon.Size = UDim2.fromOffset(14, 14)
					refreshIcon.Parent = refresh
					MacLib:ApplyIcon(refreshIcon, "refresh-cw", Color3.fromRGB(205, 205, 210))

					local stats = Instance.new("Frame")
					stats.BackgroundTransparency = 1
					stats.Position = UDim2.fromOffset(12, 58)
					stats.Size = UDim2.new(1, -24, 0, 31)
					stats.Parent = card
					local statsLayout = Instance.new("UIListLayout")
					statsLayout.FillDirection = Enum.FillDirection.Horizontal
					statsLayout.Padding = UDim.new(0, 7)
					statsLayout.SortOrder = Enum.SortOrder.LayoutOrder
					statsLayout.Parent = stats

					local function makeStat(name, labelText, dotColor)
						local stat = Instance.new("Frame")
						stat.Name = name
						stat.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
						stat.BackgroundTransparency = 0.965
						stat.BorderSizePixel = 0
						stat.Size = UDim2.new(0.5, -4, 1, 0)
						stat.Parent = stats
						local statCorner = Instance.new("UICorner")
						statCorner.CornerRadius = UDim.new(0, 7)
						statCorner.Parent = stat
						local statStroke = Instance.new("UIStroke")
						statStroke.Color = Color3.fromRGB(255, 255, 255)
						statStroke.Transparency = 0.92
						statStroke.Parent = stat

						local dot = Instance.new("Frame")
						dot.AnchorPoint = Vector2.new(0, 0.5)
						dot.BackgroundColor3 = dotColor
						dot.BorderSizePixel = 0
						dot.Position = UDim2.new(0, 7, 0.5, 0)
						dot.Size = UDim2.fromOffset(5, 5)
						dot.Parent = stat
						local dotCorner = Instance.new("UICorner")
						dotCorner.CornerRadius = UDim.new(1, 0)
						dotCorner.Parent = dot

						local label = Instance.new("TextLabel")
						label.BackgroundTransparency = 1
						label.FontFace = Font.new(assets.interFont)
						label.Position = UDim2.fromOffset(17, 0)
						label.Size = UDim2.new(1, -54, 1, 0)
						label.Text = labelText
						label.TextColor3 = Color3.fromRGB(255, 255, 255)
						label.TextSize = 9
						label.TextTruncate = Enum.TextTruncate.AtEnd
						label.TextTransparency = 0.54
						label.TextXAlignment = Enum.TextXAlignment.Left
						label.Parent = stat

						local value = Instance.new("TextLabel")
						value.AnchorPoint = Vector2.new(1, 0)
						value.BackgroundTransparency = 1
						value.FontFace = Font.new(assets.interFont, Enum.FontWeight.SemiBold, Enum.FontStyle.Normal)
						value.Position = UDim2.new(1, -6, 0, 0)
						value.Size = UDim2.fromOffset(30, 31)
						value.Text = "--"
						value.TextColor3 = Color3.fromRGB(238, 238, 240)
						value.TextSize = 10
						value.TextXAlignment = Enum.TextXAlignment.Right
						value.Parent = stat
						return value, dot
					end

					local onlineValue, onlineDot = makeStat("Online", Settings.OnlineText or "Online", onlineColor)
					local totalValue = makeStat("Members", Settings.MemberText or "Members", Color3.fromRGB(154, 158, 168))

					local copy = Instance.new("TextButton")
					copy.AutoButtonColor = false
					copy.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					copy.BackgroundTransparency = 0.94
					copy.BorderSizePixel = 0
					copy.FontFace = Font.new(assets.interFont, Enum.FontWeight.Medium, Enum.FontStyle.Normal)
					copy.Position = UDim2.new(0, 12, 1, -32)
					copy.Size = UDim2.new(1, -24, 0, 24)
					copy.Text = tostring(Settings.ButtonText or "Copy Discord Invite")
					copy.TextColor3 = Color3.fromRGB(240, 240, 242)
					copy.TextSize = 10
					copy.TextTransparency = 0.22
					copy.Parent = card
					local copyCorner = Instance.new("UICorner")
					copyCorner.CornerRadius = UDim.new(0, 7)
					copyCorner.Parent = copy
					local copyStroke = Instance.new("UIStroke")
					copyStroke.Color = Color3.fromRGB(255, 255, 255)
					copyStroke.Transparency = 0.88
					copyStroke.Parent = copy
					local copyIcon = Instance.new("ImageLabel")
					copyIcon.AnchorPoint = Vector2.new(0, 0.5)
					copyIcon.BackgroundTransparency = 1
					copyIcon.Position = UDim2.new(0, 9, 0.5, 0)
					copyIcon.Size = UDim2.fromOffset(12, 12)
					copyIcon.Parent = copy
					MacLib:ApplyIcon(copyIcon, "copy", Color3.fromRGB(190, 192, 198))

					local function setLoading(state)
						refresh.Active = not state
						if state then
							refreshIcon.ImageColor3 = accent
							onlineValue.Text = "..."
							totalValue.Text = "..."
						else
							refreshIcon.ImageColor3 = Color3.fromRGB(205, 205, 210)
						end
					end

					function DiscordFunctions:SetCounts(online, total)
						onlineValue.Text = tostring(online ~= nil and online or "--")
						totalValue.Text = tostring(total ~= nil and total or "--")
						onlineDot.BackgroundColor3 = online ~= nil and onlineColor or Color3.fromRGB(154, 158, 168)
					end

					function DiscordFunctions:SetInvite(value)
						inviteCode = extractInviteCode(value)
						inviteLink = tostring(value or "")
						if inviteCode and not inviteLink:match("^https?://") then inviteLink = "https://discord.gg/" .. inviteCode end
						if inviteCode and not Settings.Description and not Settings.Subtitle then subtitle.Text = "discord.gg/" .. inviteCode end
					end

					function DiscordFunctions:Refresh()
						if destroyed or not inviteCode or inviteCode == "" then
							DiscordFunctions:SetCounts(nil, nil)
							return false
						end
						setLoading(true)
						task.spawn(function()
							local ok, data = pcall(function()
								local raw = game:HttpGet("https://discord.com/api/v10/invites/" .. inviteCode .. "?with_counts=true&with_expiration=true")
								return HttpService:JSONDecode(raw)
							end)
							if destroyed then return end
							setLoading(false)
							if ok and type(data) == "table" then
								DiscordFunctions:SetCounts(data.approximate_presence_count, data.approximate_member_count)
								if Settings.UseGuildName == true and data.guild and data.guild.name then title.Text = tostring(data.guild.name) end
								if Settings.Callback then task.spawn(Settings.Callback, data) end
							else
								DiscordFunctions:SetCounts(nil, nil)
								if Settings.ErrorCallback then task.spawn(Settings.ErrorCallback, data) end
							end
						end)
						return true
					end

					function DiscordFunctions:SetTitle(value) title.Text = tostring(value or "") end
					function DiscordFunctions:SetDescription(value) subtitle.Text = tostring(value or "") end
					function DiscordFunctions:SetVisibility(state) card.Visible = state == true end
					function DiscordFunctions:Destroy() destroyed = true; card:Destroy() end

					copy.MouseEnter:Connect(function()
						Tween(copy, TweenInfo.new(0.14, Enum.EasingStyle.Sine), { BackgroundTransparency = 0.89 }):Play()
						Tween(copyStroke, TweenInfo.new(0.14, Enum.EasingStyle.Sine), { Transparency = 0.72 }):Play()
					end)
					copy.MouseLeave:Connect(function()
						Tween(copy, TweenInfo.new(0.14, Enum.EasingStyle.Sine), { BackgroundTransparency = 0.94 }):Play()
						Tween(copyStroke, TweenInfo.new(0.14, Enum.EasingStyle.Sine), { Transparency = 0.88 }):Play()
					end)
					copy.MouseButton1Click:Connect(function()
						local clipboard = setclipboard or toclipboard
						if clipboard and inviteLink ~= "" then pcall(clipboard, inviteLink) end
						local previous = copy.Text
						copy.Text = clipboard and "Invite Copied" or "Clipboard Unavailable"
						task.delay(1.25, function() if copy.Parent then copy.Text = previous end end)
						if Settings.CopyCallback then task.spawn(Settings.CopyCallback, inviteLink) end
					end)
					refresh.MouseButton1Click:Connect(function() DiscordFunctions:Refresh() end)
					refresh.MouseEnter:Connect(function()
						Tween(refresh, TweenInfo.new(0.14, Enum.EasingStyle.Sine), { BackgroundTransparency = 0.89 }):Play()
					end)
					refresh.MouseLeave:Connect(function()
						Tween(refresh, TweenInfo.new(0.14, Enum.EasingStyle.Sine), { BackgroundTransparency = 0.95 }):Play()
					end)

					if inviteCode and inviteCode ~= "" then
						DiscordFunctions:Refresh()
					else
						DiscordFunctions:SetCounts(Settings.Online or Settings.OnlineMembers, Settings.Members or Settings.TotalMembers)
					end
					local autoRefreshInterval = tonumber(Settings.AutoRefresh) or (Settings.AutoRefresh == true and 60 or nil)
					if autoRefreshInterval then
						local interval = math.max(autoRefreshInterval, 30)
						task.spawn(function()
							while not destroyed and card.Parent do
								task.wait(interval)
								if not destroyed and card.Parent then DiscordFunctions:Refresh() end
							end
						end)
					end

					return DiscordFunctions
				end

				function SectionFunctions:DiscordBox(Settings)
					return self:AddDiscordBox(Settings or {})
				end

				function SectionFunctions:Header(Settings)
					local HeaderFunctions = {}
					
					local header = Instance.new("Frame")
					header.Name = "Header"
					header.AutomaticSize = Enum.AutomaticSize.Y
					header.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					header.BackgroundTransparency = 1
					header.BorderColor3 = Color3.fromRGB(0, 0, 0)
					header.BorderSizePixel = 0
					header.LayoutOrder = 0
					header.Size = UDim2.fromScale(1, 0)
					header.Parent = section
					
					local uIPadding = Instance.new("UIPadding")
					uIPadding.Name = "UIPadding"
					uIPadding.PaddingBottom = UDim.new(0, 5)
					uIPadding.Parent = header

					local headerText = Instance.new("TextLabel")
					headerText.Name = "HeaderText"
					headerText.FontFace = Font.new(
						assets.interFont,
						Enum.FontWeight.SemiBold,
						Enum.FontStyle.Normal
					)
					headerText.RichText = true
					headerText.Text = Settings.Text or Settings.Name
					headerText.TextColor3 = Color3.fromRGB(255, 255, 255)
					headerText.TextSize = 16
					headerText.TextTransparency = 0.4
					headerText.TextWrapped = true
					headerText.TextXAlignment = Enum.TextXAlignment.Left
					headerText.AutomaticSize = Enum.AutomaticSize.Y
					headerText.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					headerText.BackgroundTransparency = 1
					headerText.BorderColor3 = Color3.fromRGB(0, 0, 0)
					headerText.BorderSizePixel = 0
					headerText.Size = UDim2.fromScale(1, 0)
					headerText.Parent = header

					local headerIcon
					if Settings.Icon then
						headerIcon = Instance.new("ImageLabel")
						headerIcon.Name = "HeaderIcon"
						headerIcon.AnchorPoint = Vector2.new(0, 0)
						headerIcon.Position = UDim2.fromOffset(0, 1)
						headerIcon.Size = UDim2.fromOffset(16, 16)
						headerIcon.BackgroundTransparency = 1
						headerIcon.ImageTransparency = 0.25
						headerIcon.Parent = header
						MacLib:ApplyIcon(headerIcon, Settings.Icon, Settings.IconColor or Color3.fromRGB(225, 227, 232))
						headerText.Position = UDim2.fromOffset(23, 0)
						headerText.Size = UDim2.new(1, -23, 0, 0)
					end
					
					function HeaderFunctions:UpdateName(New)
						headerText.Text = New
					end
					function HeaderFunctions:SetVisibility(State)
						header.Visible = State
					end
					function HeaderFunctions:SetIcon(Icon, Color)
						if not headerIcon then return false end
						return MacLib:ApplyIcon(headerIcon, Icon, Color or Color3.fromRGB(225, 227, 232))
					end
					
					return HeaderFunctions
				end
				
				function SectionFunctions:Label(Settings)
					local LabelFunctions = {}
					
					local label = Instance.new("Frame")
					label.Name = "Label"
					label.AutomaticSize = Enum.AutomaticSize.Y
					label.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					label.BackgroundTransparency = 1
					label.BorderColor3 = Color3.fromRGB(0, 0, 0)
					label.BorderSizePixel = 0
					label.Size = UDim2.new(1, 0, 0, 38)
					label.Parent = section

					local labelText = Instance.new("TextLabel")
					labelText.Name = "LabelText"
					labelText.FontFace = Font.new(
						assets.interFont,
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					labelText.RichText = true
					labelText.Text = Settings.Text or Settings.Name -- Settings.Name Deprecated
					labelText.TextColor3 = Color3.fromRGB(255, 255, 255)
					labelText.TextSize = 13
					labelText.TextTransparency = 0.5
					labelText.TextWrapped = true
					labelText.TextXAlignment = Enum.TextXAlignment.Left
					labelText.AutomaticSize = Enum.AutomaticSize.Y
					labelText.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					labelText.BackgroundTransparency = 1
					labelText.BorderColor3 = Color3.fromRGB(0, 0, 0)
					labelText.BorderSizePixel = 0
					labelText.Size = UDim2.fromScale(1, 1)
					labelText.Parent = label
					
					function LabelFunctions:UpdateName(New)
						labelText.Text = New
					end
					function LabelFunctions:SetVisibility(State)
						label.Visible = State
					end
					
					return LabelFunctions
				end
				
				function SectionFunctions:SubLabel(Settings)
					local SubLabelFunctions = {}

					local subLabel = Instance.new("Frame")
					subLabel.Name = "SubLabel"
					subLabel.AutomaticSize = Enum.AutomaticSize.Y
					subLabel.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					subLabel.BackgroundTransparency = 1
					subLabel.BorderColor3 = Color3.fromRGB(0, 0, 0)
					subLabel.BorderSizePixel = 0
					subLabel.Size = UDim2.new(1, 0, 0, 0)
					subLabel.Parent = section

					local subLabelText = Instance.new("TextLabel")
					subLabelText.Name = "SubLabelText"
					subLabelText.FontFace = Font.new(
						assets.interFont,
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					subLabelText.RichText = true
					subLabelText.Text = Settings.Text or Settings.Name -- Settings.Name Deprecated
					subLabelText.TextColor3 = Color3.fromRGB(255, 255, 255)
					subLabelText.TextSize = 11
					subLabelText.TextTransparency = 0.7
					subLabelText.TextWrapped = true
					subLabelText.TextXAlignment = Enum.TextXAlignment.Left
					subLabelText.AutomaticSize = Enum.AutomaticSize.Y
					subLabelText.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					subLabelText.BackgroundTransparency = 1
					subLabelText.BorderColor3 = Color3.fromRGB(0, 0, 0)
					subLabelText.BorderSizePixel = 0
					subLabelText.Size = UDim2.fromScale(1, 1)
					subLabelText.Parent = subLabel

					function SubLabelFunctions:UpdateName(New)
						subLabelText.Text = New
					end
					function SubLabelFunctions:SetVisibility(State)
						subLabel.Visible = State
					end

					return SubLabelFunctions
				end
				
				function SectionFunctions:Paragraph(Settings)
					local ParagraphFunctions = {}

					local paragraph = Instance.new("Frame")
					paragraph.Name = "Paragraph"
					paragraph.AutomaticSize = Enum.AutomaticSize.Y
					paragraph.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
					paragraph.BackgroundTransparency = 1
					paragraph.BorderColor3 = Color3.fromRGB(0, 0, 0)
					paragraph.BorderSizePixel = 0
					paragraph.Size = UDim2.new(1, 0, 0, 38)
					paragraph.Parent = section

					local paragraphHeader = Instance.new("TextLabel")
					paragraphHeader.Name = "ParagraphHeader"
					paragraphHeader.FontFace = Font.new(
						assets.interFont,
						Enum.FontWeight.Medium,
						Enum.FontStyle.Normal
					)
					paragraphHeader.RichText = true
					paragraphHeader.Text = Settings.Header
					paragraphHeader.TextColor3 = Color3.fromRGB(255, 255, 255)
					paragraphHeader.TextSize = 16
					paragraphHeader.TextTransparency = 0.4
					paragraphHeader.TextWrapped = true
					paragraphHeader.TextXAlignment = Enum.TextXAlignment.Left
					paragraphHeader.AutomaticSize = Enum.AutomaticSize.Y
					paragraphHeader.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					paragraphHeader.BackgroundTransparency = 1
					paragraphHeader.BorderColor3 = Color3.fromRGB(0, 0, 0)
					paragraphHeader.BorderSizePixel = 0
					paragraphHeader.Size = UDim2.fromScale(1, 0)
					paragraphHeader.Parent = paragraph

					local uIListLayout = Instance.new("UIListLayout")
					uIListLayout.Name = "UIListLayout"
					uIListLayout.Padding = UDim.new(0, 5)
					uIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
					uIListLayout.Parent = paragraph

					local paragraphBody = Instance.new("TextLabel")
					paragraphBody.Name = "ParagraphBody"
					paragraphBody.FontFace = Font.new(assets.interFont)
					paragraphBody.RichText = true
					paragraphBody.Text = Settings.Body
					paragraphBody.TextColor3 = Color3.fromRGB(255, 255, 255)
					paragraphBody.TextSize = 13
					paragraphBody.TextTransparency = 0.5
					paragraphBody.TextWrapped = true
					paragraphBody.TextXAlignment = Enum.TextXAlignment.Left
					paragraphBody.AutomaticSize = Enum.AutomaticSize.Y
					paragraphBody.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					paragraphBody.BackgroundTransparency = 1
					paragraphBody.BorderColor3 = Color3.fromRGB(0, 0, 0)
					paragraphBody.BorderSizePixel = 0
					paragraphBody.LayoutOrder = 1
					paragraphBody.Size = UDim2.fromScale(1, 0)
					paragraphBody.Parent = paragraph

					function ParagraphFunctions:UpdateHeader(New)
						paragraphHeader.Text = New
					end
					function ParagraphFunctions:UpdateBody(New)
						paragraphBody.Text = New
					end
					function ParagraphFunctions:SetVisibility(State)
						paragraph.Visible = State
					end

					attachTooltip(paragraph, Settings.Tooltip)
					return ParagraphFunctions
				end

				-- Compact image + text card for game, item and event previews.
				function SectionFunctions:AddMediaBox(IdOrSettings, MaybeSettings)
					local Settings = type(IdOrSettings) == "table" and IdOrSettings or (MaybeSettings or {})
					local MediaFunctions = {}
					local card = Instance.new("Frame")
					card.Name = tostring(type(IdOrSettings) == "string" and IdOrSettings or "MediaBox")
					card.BackgroundColor3 = Settings.BackgroundColor or Color3.fromRGB(255,255,255)
					card.BackgroundTransparency = Settings.BackgroundTransparency or 0.955
					card.BorderSizePixel = 0
					card.Size = UDim2.new(1,0,0,96)
					card.Parent = section
					local corner = Instance.new("UICorner"); corner.CornerRadius=UDim.new(0,9); corner.Parent=card
					local stroke = Instance.new("UIStroke"); stroke.Color=Color3.fromRGB(255,255,255); stroke.Transparency=0.9; stroke.Parent=card
					local image = Instance.new("ImageLabel")
					image.Name="Media"; image.BackgroundColor3=Color3.fromRGB(10,11,14); image.BackgroundTransparency=.18
					image.Position=UDim2.fromOffset(10,10); image.Size=UDim2.fromOffset(76,76); image.ScaleType=Enum.ScaleType.Crop; image.Parent=card
					local imageCorner=Instance.new("UICorner"); imageCorner.CornerRadius=UDim.new(0,8); imageCorner.Parent=image
					MacLib:ApplyIcon(image, Settings.Image or Settings.Icon or "image", Settings.ImageColor)
					local title=Instance.new("TextLabel")
					title.BackgroundTransparency=1; title.FontFace=Font.new(assets.interFont,Enum.FontWeight.SemiBold,Enum.FontStyle.Normal)
					title.Position=UDim2.fromOffset(98,13); title.Size=UDim2.new(1,-110,0,22); title.Text=tostring(Settings.Title or "Media")
					title.TextColor3=Color3.fromRGB(245,245,247); title.TextSize=14; title.TextXAlignment=Enum.TextXAlignment.Left; title.TextTruncate=Enum.TextTruncate.AtEnd; title.Parent=card
					local description=Instance.new("TextLabel")
					description.BackgroundTransparency=1; description.FontFace=Font.new(assets.interFont); description.Position=UDim2.fromOffset(98,37)
					description.Size=UDim2.new(1,-110,0,44); description.Text=tostring(Settings.Description or Settings.Content or "")
					description.TextColor3=Color3.fromRGB(220,222,228); description.TextTransparency=.38; description.TextSize=11
					description.TextWrapped=true; description.TextXAlignment=Enum.TextXAlignment.Left; description.TextYAlignment=Enum.TextYAlignment.Top; description.Parent=card
					if Settings.Badge then
						local badge=Instance.new("TextLabel"); badge.AnchorPoint=Vector2.new(1,0); badge.BackgroundColor3=Settings.BadgeColor or accentColor; badge.BackgroundTransparency=.18
						badge.Position=UDim2.new(1,-8,0,8); badge.Size=UDim2.fromOffset(54,20); badge.FontFace=Font.new(assets.interFont,Enum.FontWeight.SemiBold,Enum.FontStyle.Normal)
						badge.Text=tostring(Settings.Badge); badge.TextColor3=Color3.new(1,1,1); badge.TextSize=9; badge.Parent=card
						local badgeCorner=Instance.new("UICorner"); badgeCorner.CornerRadius=UDim.new(0,5); badgeCorner.Parent=badge
					end
					if Settings.Callback then
						local hit=Instance.new("TextButton"); hit.BackgroundTransparency=1; hit.Text=""; hit.Size=UDim2.fromScale(1,1); hit.Parent=card
						hit.MouseButton1Click:Connect(function() MacLib:PlayUISound("Click"); task.spawn(Settings.Callback) end)
					end
					function MediaFunctions:SetImage(value) MacLib:ApplyIcon(image,value,Settings.ImageColor) end
					function MediaFunctions:SetTitle(value) title.Text=tostring(value or "") end
					function MediaFunctions:SetDescription(value) description.Text=tostring(value or "") end
					function MediaFunctions:SetVisibility(value) card.Visible=value==true end
					function MediaFunctions:Destroy() card:Destroy() end
					attachTooltip(card,Settings.Tooltip)
					return MediaFunctions
				end

				function SectionFunctions:MediaBox(Settings)
					return self:AddMediaBox(Settings or {})
				end
				
				function SectionFunctions:Divider()
					local DividerFunctions = {}
					
					local divider = Instance.new("Frame")
					divider.Name = "Divider"
					divider.BackgroundTransparency = 1
					divider.BorderColor3 = Color3.fromRGB(0, 0, 0)
					divider.BorderSizePixel = 0
					divider.Size = UDim2.new(1, 0, 0, 18)
					divider.Parent = section

					-- uses the shared reusable divider component (centered tapered accent line)
					buildAnimatedDividerLine(divider)

					function DividerFunctions:Remove()
						divider:Destroy()
					end
					function DividerFunctions:SetVisibility(State)
						divider.Visible = State
					end
					
					return DividerFunctions
				end
				
				function SectionFunctions:Spacer()
					local SpacerFunctions = {}

					local spacer = Instance.new("Frame")
					spacer.Name = "Spacer"
					spacer.AnchorPoint = Vector2.new(0, 1)
					spacer.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					spacer.BackgroundTransparency = 1
					spacer.BorderColor3 = Color3.fromRGB(0, 0, 0)
					spacer.BorderSizePixel = 0
					spacer.Position = UDim2.fromScale(0, 1)
					spacer.Parent = section

					function SpacerFunctions:Remove()
						spacer:Destroy()
					end
					function SpacerFunctions:SetVisibility(State)
						spacer.Visible = State
					end

					return SpacerFunctions
				end
				return SectionFunctions
			end

			local function SelectCurrentTab()
				local easetime = 0.15

				if currentTabInstance then
					currentTabInstance.Parent = nil
				end

				-- Keep a Lua registry instead of calling GetDescendants here. Some
				-- executors run deferred callbacks without the Plugin capability and
				-- reject that Instance traversal even though the UI already exists.
				for _, v in ipairs(tabSwitcherButtons) do
					if v and v.Parent then
						Tween(v, TweenInfo.new(easetime, Enum.EasingStyle.Sine), {
							BackgroundTransparency = 1
						}):Play()
						Tween(v:FindFirstChild("TabSwitcherUIStroke"), TweenInfo.new(easetime, Enum.EasingStyle.Sine), {
							Transparency = 1
						}):Play()
						local dimName = v:FindFirstChild("TabSwitcherName")
						if dimName then
							Tween(dimName, TweenInfo.new(easetime, Enum.EasingStyle.Sine), { TextTransparency = 0.4 }):Play()
						end
						local dimImage = v:FindFirstChild("TabImage")
						if dimImage then
							Tween(dimImage, TweenInfo.new(easetime, Enum.EasingStyle.Sine), { ImageTransparency = 0.4 }):Play()
						end
					end
				end

				tabs[tabSwitcher].Parent = content
				currentTabInstance = tabs[tabSwitcher]
				currentTab.Text = Settings.Name

				Tween(tabSwitcher, TweenInfo.new(easetime, Enum.EasingStyle.Sine), {
					BackgroundTransparency = 0.98
				}):Play()
				Tween(tabSwitcherUIStroke, TweenInfo.new(easetime, Enum.EasingStyle.Sine), {
					Transparency = 0.95
				}):Play()
				Tween(tabSwitcherName, TweenInfo.new(easetime, Enum.EasingStyle.Sine), {
					TextTransparency = 0.05
				}):Play()
				local selectedImage = tabSwitcher:FindFirstChild("TabImage")
				if selectedImage then
					Tween(selectedImage, TweenInfo.new(easetime, Enum.EasingStyle.Sine), {
						ImageTransparency = 0.05
					}):Play()
				end
			end

			tabSwitcher.MouseButton1Click:Connect(function()
				SelectCurrentTab()
			end)

			local function setTabImageTransparency(value)
				local img = tabSwitcher:FindFirstChild("TabImage")
				if img then
					Tween(img, TweenInfo.new(0.15, Enum.EasingStyle.Sine), { ImageTransparency = value }):Play()
				end
			end

			tabSwitcher.MouseEnter:Connect(function()
				if tabs[tabSwitcher] == currentTabInstance then return end
				Tween(tabSwitcher, TweenInfo.new(0.15, Enum.EasingStyle.Sine), {
					BackgroundTransparency = 0.93
				}):Play()
				Tween(tabSwitcherUIStroke, TweenInfo.new(0.15, Enum.EasingStyle.Sine), {
					Transparency = 0.9
				}):Play()
				Tween(tabSwitcherName, TweenInfo.new(0.15, Enum.EasingStyle.Sine), {
					TextTransparency = 0.15
				}):Play()
				setTabImageTransparency(0.15)
			end)
			tabSwitcher.MouseLeave:Connect(function()
				if tabs[tabSwitcher] == currentTabInstance then return end
				Tween(tabSwitcher, TweenInfo.new(0.15, Enum.EasingStyle.Sine), {
					BackgroundTransparency = 1
				}):Play()
				Tween(tabSwitcherUIStroke, TweenInfo.new(0.15, Enum.EasingStyle.Sine), {
					Transparency = 1
				}):Play()
				Tween(tabSwitcherName, TweenInfo.new(0.15, Enum.EasingStyle.Sine), {
					TextTransparency = 0.4
				}):Play()
				setTabImageTransparency(0.4)
			end)

			function TabFunctions:Select()
				SelectCurrentTab()
			end

			tabs[tabSwitcher] = elements1
			-- Public handles used by NavigationGroup. They intentionally expose
			-- only the switcher/content pair and keep the rest of the tab private.
			TabFunctions.DockButton = tabSwitcher
			TabFunctions.Content = elements1
			TabFunctions.Name = Settings.Name
			table.insert(windowTabs, TabFunctions)
			TabFunctions.Index = #windowTabs
			if #windowTabs == 1 and autoSelectTabs then
				task.defer(SelectCurrentTab)
			end
			return TabFunctions
		end

		function SectionFunctions:NavigationGroup(Settings)
			Settings = Settings or {}
			local group = { Children = {}, Expanded = Settings.Expanded ~= false }
			local rowHeight = tonumber(Settings.RowHeight) or 34
			local headerHeight = tonumber(Settings.HeaderHeight) or 38

			local holder = Instance.new("Frame")
			holder.Name = "NavigationGroup"
			holder.BackgroundTransparency = 1
			holder.BorderSizePixel = 0
			holder.ClipsDescendants = true
			holder.Size = UDim2.new(1, 0, 0, headerHeight)
			holder.LayoutOrder = tonumber(Settings.Order or Settings.LayoutOrder) or 0
			holder.Parent = sectionTabSwitchers

			local header = Instance.new("TextButton")
			header.Name = "Header"
			header.AutoButtonColor = false
			header.BackgroundColor3 = Color3.fromRGB(255,255,255)
			header.BackgroundTransparency = .985
			header.BorderSizePixel = 0
			header.Size = UDim2.new(1,-21,0,headerHeight)
			header.Position = UDim2.new(.5,0,0,0)
			header.AnchorPoint = Vector2.new(.5,0)
			header.Text = ""
			header.Parent = holder
			local corner = Instance.new("UICorner"); corner.CornerRadius=UDim.new(0,5); corner.Parent=header

			local icon = Instance.new("ImageLabel")
			icon.Name="Icon"; icon.BackgroundTransparency=1; icon.Size=UDim2.fromOffset(16,16)
			icon.Position=UDim2.fromOffset(24,math.floor((headerHeight-16)/2)); icon.Parent=header
			MacLib:ApplyIcon(icon, Settings.Icon or "folder", Settings.IconColor or Color3.fromRGB(235,235,238))

			local title = Instance.new("TextLabel")
			title.Name="Title"; title.BackgroundTransparency=1; title.Position=UDim2.fromOffset(49,0)
			title.Size=UDim2.new(1,-88,1,0); title.FontFace=Font.new(assets.interFont,Enum.FontWeight.SemiBold)
			title.Text=tostring(Settings.Title or Settings.Name or "Group"); title.TextSize=15
			title.TextColor3=Color3.fromRGB(238,238,241); title.TextXAlignment=Enum.TextXAlignment.Left; title.Parent=header

			local arrow = Instance.new("TextLabel")
			arrow.Name="Arrow"; arrow.BackgroundTransparency=1; arrow.AnchorPoint=Vector2.new(.5,.5)
			arrow.Position=UDim2.new(1,-25,.5,0); arrow.Size=UDim2.fromOffset(20,20)
			-- ASCII arrows render consistently on executors whose fallback font does
			-- not contain the previous Unicode chevron glyph.
			arrow.Font=Enum.Font.GothamBold; arrow.Text=group.Expanded and "v" or ">"; arrow.TextSize=14
			arrow.TextColor3=Color3.fromRGB(205,207,214); arrow.Rotation=0; arrow.Parent=header

			local children = Instance.new("Frame")
			children.Name="Children"; children.BackgroundTransparency=1; children.BorderSizePixel=0
			children.ClipsDescendants=true; children.Position=UDim2.fromOffset(0,headerHeight)
			children.Size=UDim2.new(1,0,0,0); children.Parent=holder
			local list=Instance.new("UIListLayout"); list.SortOrder=Enum.SortOrder.LayoutOrder
			list.Padding=UDim.new(0,2); list.HorizontalAlignment=Enum.HorizontalAlignment.Center; list.Parent=children

			local function expandedHeight()
				return #group.Children>0 and (#group.Children*rowHeight+(#group.Children-1)*2) or 0
			end
			local function render(instant)
				local h=group.Expanded and expandedHeight() or 0
				local info=TweenInfo.new(instant and 0 or .22,Enum.EasingStyle.Quint,Enum.EasingDirection.Out)
				Tween(children,info,{Size=UDim2.new(1,0,0,h)}):Play()
				Tween(holder,info,{Size=UDim2.new(1,0,0,headerHeight+h)}):Play()
				arrow.Text=group.Expanded and "v" or ">"
				Tween(arrow,info,{TextTransparency=0}):Play()
			end
			function group:Add(tab, name, childIcon)
				if type(tab)~="table" or not tab.DockButton then return tab end
				local button=tab.DockButton
				button.Parent=children; button.AnchorPoint=Vector2.new(.5,0); button.Position=UDim2.new(.5,0,0,0)
				button.Visible=true
				button.Size=UDim2.new(1,-35,0,rowHeight); button.LayoutOrder=#self.Children+1
				local padding=button:FindFirstChild("TabSwitcherUIPadding")
				if padding then padding.PaddingLeft=UDim.new(0,36) end
				local label=button:FindFirstChild("TabSwitcherName")
				if label and name then label.Text=tostring(name) end
				local image=button:FindFirstChild("TabImage")
				if image and childIcon then MacLib:ApplyIcon(image,childIcon,Color3.fromRGB(230,231,235)) end
				table.insert(self.Children,tab); render(true); return tab
			end
			function group:SetExpanded(value) self.Expanded=value==true; render(false) end
			function group:Toggle() self:SetExpanded(not self.Expanded) end
			header.MouseButton1Click:Connect(function() group:Toggle() end)
			header.MouseEnter:Connect(function() Tween(header,TweenInfo.new(.14),{BackgroundTransparency=.95}):Play() end)
			header.MouseLeave:Connect(function() Tween(header,TweenInfo.new(.14),{BackgroundTransparency=.985}):Play() end)
			render(true)
			return group
		end

		return SectionFunctions
	end

	function WindowFunctions:Select(TabOrIndex)
		local target = type(TabOrIndex) == "number" and windowTabs[TabOrIndex] or TabOrIndex
		if target == nil then target = windowTabs[1] end
		if type(target) == "table" and type(target.Select) == "function" then
			target:Select()
			return target
		end
		return nil
	end
	WindowFunctions.SelectTab = WindowFunctions.Select

	function WindowFunctions:Notify(Settings)
		Settings = Settings or {}
		local NotificationFunctions = {}
		
		local notification = Instance.new("Frame")
		notification.Name = "Notification"
		notification.AnchorPoint = Vector2.new(0.5, 0.5)
		notification.AutomaticSize = Enum.AutomaticSize.Y
		notification.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
		notification.BackgroundTransparency = tonumber(Settings.BackgroundTransparency) or 0
		notification.BorderColor3 = Color3.fromRGB(0, 0, 0)
		notification.BorderSizePixel = 0
		notification.Position = UDim2.fromScale(0.5, 0.5)
		notification.Size = UDim2.fromOffset(Settings.SizeX or 250, 0)
		
		notification.Parent = notifications

		local notificationUIStroke = Instance.new("UIStroke")
		notificationUIStroke.Name = "NotificationUIStroke"
		notificationUIStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		notificationUIStroke.Color = Color3.fromRGB(255, 255, 255)
		notificationUIStroke.Transparency = 0.9
		notificationUIStroke.Parent = notification

		local notificationUICorner = Instance.new("UICorner")
		notificationUICorner.Name = "NotificationUICorner"
		notificationUICorner.CornerRadius = UDim.new(0, 4)
		notificationUICorner.Parent = notification

		local notificationUIScale = Instance.new("UIScale")
		notificationUIScale.Name = "NotificationUIScale"
		notificationUIScale.Parent = notification
		notificationUIScale.Scale = 0

		local notificationInformation = Instance.new("Frame")
		notificationInformation.Name = "NotificationInformation"
		notificationInformation.AutomaticSize = Enum.AutomaticSize.Y
		notificationInformation.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		notificationInformation.BackgroundTransparency = 1
		notificationInformation.BorderColor3 = Color3.fromRGB(0, 0, 0)
		notificationInformation.BorderSizePixel = 0
		notificationInformation.Size = UDim2.fromScale(1, 1)

		local notificationTitle = Instance.new("TextLabel")
		notificationTitle.Name = "NotificationTitle"
		notificationTitle.FontFace = Font.new(
			assets.interFont,
			Enum.FontWeight.SemiBold,
			Enum.FontStyle.Normal
		)
		notificationTitle.RichText = true
		notificationTitle.Text = Settings.Title
		notificationTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
		notificationTitle.TextSize = 13
		notificationTitle.TextTransparency = 0.2
		notificationTitle.TextTruncate = Enum.TextTruncate.SplitWord
		notificationTitle.TextXAlignment = Enum.TextXAlignment.Left
		notificationTitle.TextYAlignment = Enum.TextYAlignment.Top
		notificationTitle.AutomaticSize = Enum.AutomaticSize.XY
		notificationTitle.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		notificationTitle.BackgroundTransparency = 1
		notificationTitle.BorderColor3 = Color3.fromRGB(0, 0, 0)
		notificationTitle.BorderSizePixel = 0
		notificationTitle.Size = UDim2.new(1, -12, 0, 0)

		local notificationTitleUIPadding = Instance.new("UIPadding")
		notificationTitleUIPadding.Name = "NotificationTitleUIPadding"
		notificationTitleUIPadding.PaddingRight = UDim.new(0, 25)
		notificationTitleUIPadding.Parent = notificationTitle

		notificationTitle.Parent = notificationInformation

		local notificationDescription = Instance.new("TextLabel")
		notificationDescription.Name = "NotificationDescription"
		notificationDescription.FontFace = Font.new(
			assets.interFont,
			Enum.FontWeight.Medium,
			Enum.FontStyle.Normal
		)
		notificationDescription.Text = Settings.Description
		notificationDescription.TextColor3 = Color3.fromRGB(255, 255, 255)
		notificationDescription.TextSize = 11
		notificationDescription.TextTransparency = 0.5
		notificationDescription.TextWrapped = true
		notificationDescription.RichText = true
		notificationDescription.TextXAlignment = Enum.TextXAlignment.Left
		notificationDescription.TextYAlignment = Enum.TextYAlignment.Top
		notificationDescription.AutomaticSize = Enum.AutomaticSize.XY
		notificationDescription.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		notificationDescription.BackgroundTransparency = 1
		notificationDescription.BorderColor3 = Color3.fromRGB(0, 0, 0)
		notificationDescription.BorderSizePixel = 0
		notificationDescription.Size = UDim2.new(1, -12, 0, 0)

		local notificationDescriptionUIPadding = Instance.new("UIPadding")
		notificationDescriptionUIPadding.Name = "NotificationDescriptionUIPadding"
		notificationDescriptionUIPadding.PaddingRight = UDim.new(0, 25)
		notificationDescriptionUIPadding.PaddingTop = UDim.new(0, 17)
		notificationDescriptionUIPadding.Parent = notificationDescription

		notificationDescription.Parent = notificationInformation

		local notificationUIPadding = Instance.new("UIPadding")
		notificationUIPadding.Name = "NotificationUIPadding"
		notificationUIPadding.PaddingBottom = UDim.new(0, 12)
		notificationUIPadding.PaddingLeft = UDim.new(0, 10)
		notificationUIPadding.PaddingRight = UDim.new(0, 10)
		notificationUIPadding.PaddingTop = UDim.new(0, 10)
		notificationUIPadding.Parent = notificationInformation

		notificationInformation.Parent = notification

		local notificationControls = Instance.new("Frame")
		notificationControls.Name = "NotificationControls"
		notificationControls.AutomaticSize = Enum.AutomaticSize.Y
		notificationControls.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		notificationControls.BackgroundTransparency = 1
		notificationControls.BorderColor3 = Color3.fromRGB(0, 0, 0)
		notificationControls.BorderSizePixel = 0
		notificationControls.Size = UDim2.fromScale(1, 1)

		local interactable = Instance.new("TextButton")
		interactable.Name = "Interactable"
		interactable.FontFace = Font.new(assets.interFont)
		interactable.Text = "✓"
		interactable.TextColor3 = Color3.fromRGB(255, 255, 255)
		interactable.TextSize = 17
		interactable.TextTransparency = 0.2
		interactable.AnchorPoint = Vector2.new(1, 0.5)
		interactable.AutomaticSize = Enum.AutomaticSize.XY
		interactable.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		interactable.BackgroundTransparency = 1
		interactable.BorderColor3 = Color3.fromRGB(0, 0, 0)
		interactable.BorderSizePixel = 0
		interactable.LayoutOrder = 1
		interactable.Position = UDim2.fromScale(1, 0.5)
		interactable.Parent = notificationControls

		local uIPadding = Instance.new("UIPadding")
		uIPadding.Name = "UIPadding"
		uIPadding.PaddingBottom = UDim.new(0, 6)
		uIPadding.PaddingRight = UDim.new(0, 13)
		uIPadding.PaddingTop = UDim.new(0, 6)
		uIPadding.Parent = notificationControls

		notificationControls.Parent = notification
		
		local tweens = {
			In = Tween(notificationUIScale, TweenInfo.new(0.2, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out), {
				Scale = Settings.Scale or 1
			}),
			Out = Tween(notificationUIScale, TweenInfo.new(0.2, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out), {
				Scale = 0
			}),
		}
		
		local styles = {
			None = function() interactable:Destroy() end,
			Confirm = function() interactable.Text = "✓" end,
			Cancel = function() interactable.Text = "✗" end
		}

		local style = styles[Settings.Style] or function() interactable:Destroy() end
		style()

		if interactable then
			interactable.MouseButton1Click:Connect(function()
				NotificationFunctions:Cancel()
				if Settings.Callback then
					task.spawn(Settings.Callback)
				end
			end)
		end
	
		local AnimateNotification = task.spawn(function()
			tweens.In:Play()
			
			Settings.Lifetime = Settings.Lifetime or 3

			if Settings.Lifetime ~= 0 then
				task.wait(Settings.Lifetime)

				local out = tweens.Out
				out:Play()
				out.Completed:Wait()
				notification:Destroy()
			end
		end)
		
		function NotificationFunctions:UpdateTitle(New)
			notificationTitle.Text = New
		end
		
		function NotificationFunctions:UpdateDescription(New)
			notificationDescription.Text = New
		end
		
		function NotificationFunctions:Resize(X)
			local targ = X or 250
			notification.Size = UDim2.fromOffset(targ, 0)
		end
		
		function NotificationFunctions:Cancel()
			task.cancel(AnimateNotification)
			
			local out = tweens.Out
			out:Play()
			out.Completed:Wait()
			notification:Destroy()
		end
		
		return NotificationFunctions
	end
	
	function WindowFunctions:Dialog(Settings)
		local DialogFunctions = {}
		
		local dialogCanvas = Instance.new("CanvasGroup")
		dialogCanvas.Name = "DialogCanvas"
		dialogCanvas.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		dialogCanvas.BackgroundTransparency = 1
		dialogCanvas.BorderColor3 = Color3.fromRGB(0, 0, 0)
		dialogCanvas.BorderSizePixel = 0
		dialogCanvas.Size = UDim2.fromScale(1, 1)
		dialogCanvas.GroupTransparency = 1
		dialogCanvas.ZIndex = 400
		dialogCanvas.Parent = base

		local dialog = Instance.new("Frame")
		dialog.Name = "Dialog"
		dialog.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		dialog.BackgroundTransparency = 0.38
		dialog.BorderColor3 = Color3.fromRGB(0, 0, 0)
		dialog.BorderSizePixel = 0
		dialog.Size = UDim2.fromScale(1, 1)
		dialog.ZIndex = 400

		local baseUICorner = Instance.new("UICorner")
		baseUICorner.Name = "BaseUICorner"
		baseUICorner.CornerRadius = UDim.new(0, 4)
		baseUICorner.Parent = dialog

		local prompt = Instance.new("Frame")
		prompt.Name = "Prompt"
		prompt.AnchorPoint = Vector2.new(0.5, 0.5)
		prompt.AutomaticSize = Enum.AutomaticSize.Y
		prompt.BackgroundColor3 = Color3.fromRGB(23, 24, 28)
		prompt.BackgroundTransparency = 0.04
		prompt.BorderColor3 = Color3.fromRGB(0, 0, 0)
		prompt.BorderSizePixel = 0
		prompt.Position = UDim2.fromScale(0.5, 0.5)
		prompt.Size = UDim2.fromOffset(320, 0)
		prompt.ZIndex = 401

		local promptUIScale = Instance.new("UIScale")
		promptUIScale.Name = "PromptUIScale"
		promptUIScale.Scale = 0.85
		promptUIScale.Parent = prompt

		local globalSettingsUIStroke = Instance.new("UIStroke")
		globalSettingsUIStroke.Name = "GlobalSettingsUIStroke"
		globalSettingsUIStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		globalSettingsUIStroke.Color = Color3.fromRGB(255, 255, 255)
		globalSettingsUIStroke.Transparency = 0.82
		globalSettingsUIStroke.Parent = prompt

		local globalSettingsUICorner = Instance.new("UICorner")
		globalSettingsUICorner.Name = "GlobalSettingsUICorner"
		globalSettingsUICorner.CornerRadius = UDim.new(0, 10)
		globalSettingsUICorner.Parent = prompt

		local globalSettingsUIPadding = Instance.new("UIPadding")
		globalSettingsUIPadding.Name = "GlobalSettingsUIPadding"
		globalSettingsUIPadding.PaddingBottom = UDim.new(0, 20)
		globalSettingsUIPadding.PaddingLeft = UDim.new(0, 20)
		globalSettingsUIPadding.PaddingRight = UDim.new(0, 20)
		globalSettingsUIPadding.PaddingTop = UDim.new(0, 20)
		globalSettingsUIPadding.Parent = prompt

		local paragraph = Instance.new("Frame")
		paragraph.Name = "Paragraph"
		paragraph.AutomaticSize = Enum.AutomaticSize.Y
		paragraph.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		paragraph.BackgroundTransparency = 1
		paragraph.BorderColor3 = Color3.fromRGB(0, 0, 0)
		paragraph.BorderSizePixel = 0
		paragraph.Size = UDim2.new(1, 0, 0, 38)

		local paragraphHeader = Instance.new("TextLabel")
		paragraphHeader.Name = "ParagraphHeader"
		paragraphHeader.FontFace = Font.new(
			assets.interFont,
			Enum.FontWeight.SemiBold,
			Enum.FontStyle.Normal
		)
		paragraphHeader.RichText = true
		paragraphHeader.Text = Settings.Title
		paragraphHeader.TextColor3 = Color3.fromRGB(255, 255, 255)
		paragraphHeader.TextSize = 18
		paragraphHeader.TextTransparency = 0.08
		paragraphHeader.TextWrapped = true
		paragraphHeader.AutomaticSize = Enum.AutomaticSize.Y
		paragraphHeader.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		paragraphHeader.BackgroundTransparency = 1
		paragraphHeader.BorderColor3 = Color3.fromRGB(0, 0, 0)
		paragraphHeader.BorderSizePixel = 0
		paragraphHeader.Size = UDim2.fromScale(1, 0)
		paragraphHeader.Parent = paragraph

		local uIListLayout = Instance.new("UIListLayout")
		uIListLayout.Name = "UIListLayout"
		uIListLayout.Padding = UDim.new(0, 15)
		uIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
		uIListLayout.Parent = paragraph

		local paragraphBody = Instance.new("TextLabel")
		paragraphBody.Name = "ParagraphBody"
		paragraphBody.FontFace = Font.new(
			assets.interFont,
			Enum.FontWeight.Medium,
			Enum.FontStyle.Normal
		)
		paragraphBody.RichText = true
		paragraphBody.Text = Settings.Description
		paragraphBody.TextColor3 = Color3.fromRGB(255, 255, 255)
		paragraphBody.TextSize = 14
		paragraphBody.TextTransparency = 0.34
		paragraphBody.TextWrapped = true
		paragraphBody.AutomaticSize = Enum.AutomaticSize.Y
		paragraphBody.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		paragraphBody.BackgroundTransparency = 1
		paragraphBody.BorderColor3 = Color3.fromRGB(0, 0, 0)
		paragraphBody.BorderSizePixel = 0
		paragraphBody.LayoutOrder = 1
		paragraphBody.Size = UDim2.fromScale(1, 0)
		paragraphBody.Parent = paragraph

		paragraph.Parent = prompt

		local interactions = Instance.new("Frame")
		interactions.Name = "Interactions"
		interactions.AutomaticSize = Enum.AutomaticSize.Y
		interactions.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		interactions.BackgroundTransparency = 1
		interactions.BorderColor3 = Color3.fromRGB(0, 0, 0)
		interactions.BorderSizePixel = 0
		interactions.LayoutOrder = 1
		interactions.Size = UDim2.fromScale(1, 0)

		local uIListLayout1 = Instance.new("UIListLayout")
		uIListLayout1.Name = "UIListLayout"
		uIListLayout1.Padding = UDim.new(0, 10)
		uIListLayout1.FillDirection = Enum.FillDirection.Horizontal
		uIListLayout1.HorizontalAlignment = Enum.HorizontalAlignment.Center
		uIListLayout1.SortOrder = Enum.SortOrder.LayoutOrder
		uIListLayout1.Parent = interactions

		local uIPadding = Instance.new("UIPadding")
		uIPadding.Name = "UIPadding"
		uIPadding.PaddingTop = UDim.new(0, 20)
		uIPadding.Parent = interactions

		interactions.Parent = prompt

		local uIListLayout2 = Instance.new("UIListLayout")
		uIListLayout2.Name = "UIListLayout"
		uIListLayout2.SortOrder = Enum.SortOrder.LayoutOrder
		uIListLayout2.Parent = prompt

		prompt.Parent = dialog

		dialog.Parent = dialogCanvas
		
		local canvasIn = Tween(dialogCanvas, TweenInfo.new(0.2, Enum.EasingStyle.Sine), {
			GroupTransparency = 0,
		})
		local canvasOut = Tween(dialogCanvas, TweenInfo.new(0.16, Enum.EasingStyle.Sine), {
			GroupTransparency = 1,
		})

		local promptIn = Tween(promptUIScale, TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		})
		local promptOut = Tween(promptUIScale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Scale = 0.9,
		})

		local function dialogIn()
			promptUIScale.Scale = 0.85
			canvasIn:Play()
			promptIn:Play()
			canvasIn.Completed:Wait()
			dialog.Parent = base
		end

		local function dialogOut()
			dialog.Parent = dialogCanvas

			canvasOut:Play()
			promptOut:Play()
			canvasOut.Completed:Wait()
			dialogCanvas:Destroy()
		end
		
		for _, v in pairs(Settings.Buttons or {}) do
			local button = Instance.new("TextButton")
			button.Name = "Button"
			button.FontFace = Font.new(
				assets.interFont,
				Enum.FontWeight.SemiBold,
				Enum.FontStyle.Normal
			)
			button.Text = tostring(v.Name or v.Title or v.Text or "OK")
			button.TextColor3 = Color3.fromRGB(255, 255, 255)
			button.TextSize = 15
			button.TextTransparency = 0.12
			button.TextTruncate = Enum.TextTruncate.AtEnd
			button.AutoButtonColor = false
			button.AutomaticSize = Enum.AutomaticSize.Y
			local buttonName = tostring(v.Name or v.Title or v.Text or "OK")
			local lowerButtonName = string.lower(buttonName)
			local destructive = lowerButtonName:find("close", 1, true)
				or lowerButtonName:find("delete", 1, true)
				or lowerButtonName:find("unload", 1, true)
			button.BackgroundColor3 = destructive and Color3.fromRGB(206, 72, 72) or Color3.fromRGB(255, 255, 255)
			button.BackgroundTransparency = destructive and 0.38 or 0.92
			button.BorderColor3 = Color3.fromRGB(0, 0, 0)
			button.BorderSizePixel = 0
			button.Size = UDim2.new(0.5, -5, 0, 0)

			local uIPadding1 = Instance.new("UIPadding")
			uIPadding1.Name = "UIPadding"
			uIPadding1.PaddingBottom = UDim.new(0, 9)
			uIPadding1.PaddingLeft = UDim.new(0, 10)
			uIPadding1.PaddingRight = UDim.new(0, 10)
			uIPadding1.PaddingTop = UDim.new(0, 9)
			uIPadding1.Parent = button

			local baseUICorner1 = Instance.new("UICorner")
			baseUICorner1.Name = "BaseUICorner"
			baseUICorner1.CornerRadius = UDim.new(0, 7)
			baseUICorner1.Parent = button

			button.Parent = interactions
			
			local TweenSettings = {
				DefaultTransparency = destructive and 0.38 or 0.92,
				DefaultTransparency2 = 0.12,
				HoverTransparency = destructive and 0.22 or 0.84,
				HoverTransparency2 = 0.02,

				EasingStyle = Enum.EasingStyle.Sine
			}
			
			local function ChangeState(State)
				if State == "Idle" then
					Tween(button, TweenInfo.new(0.2, TweenSettings.EasingStyle), {
						BackgroundTransparency = TweenSettings.DefaultTransparency,
						TextTransparency = TweenSettings.DefaultTransparency2
					}):Play()
				elseif State == "Hover" then
					Tween(button, TweenInfo.new(0.2, TweenSettings.EasingStyle), {
						BackgroundTransparency = TweenSettings.HoverTransparency,
						TextTransparency = TweenSettings.HoverTransparency2
					}):Play()
				end
			end
			
			button.MouseButton1Click:Connect(function()
				if dialogCanvas.GroupTransparency ~= 0 then return end
				dialogOut()
				if v.Callback then task.spawn(v.Callback) end
			end)
			
			button.MouseEnter:Connect(function()
				ChangeState("Hover")
			end)
			button.MouseLeave:Connect(function()
				ChangeState("Idle")
			end)
		end
		
		dialogIn()
		
		function DialogFunctions:UpdateTitle(New)
			paragraphHeader.Text = New
		end
		function DialogFunctions:UpdateDescription(New)
			paragraphBody.Text = New
		end
		
		function DialogFunctions:Cancel()
			dialogOut()
		end
		
		return DialogFunctions
	end

	function WindowFunctions:SetNotificationsState(State)
		notifications.Visible = State
	end

	function WindowFunctions:GetNotificationsState(State)
		return notifications.Visible
	end

	local openButtonContainer
	local openButtonEnabled = true

	function WindowFunctions:SetState(State)
		windowState = State
		if State then
			playWindowOpen()
		else
			playWindowClose()
		end
		if openButtonContainer then
			openButtonContainer.Visible = false
			if not State and openButtonEnabled then
				task.delay(0.23, function()
					if openButtonContainer and openButtonContainer.Parent and not windowState then
						openButtonContainer.Visible = true
					end
				end)
			end
		end
	end

	function WindowFunctions:GetState()
		return windowState
	end

	function WindowFunctions:SetAnimationsEnabled(State)
		animationsEnabled = State == true
	end
	function WindowFunctions:GetAnimationsEnabled()
		return animationsEnabled
	end
	function WindowFunctions:SetConfirmClose(State)
		confirmCloseEnabled = State == true
	end
	function WindowFunctions:GetConfirmClose()
		return confirmCloseEnabled
	end
	
	local onUnloadCallback

	function WindowFunctions:Unload()
		for index = #cleanupCallbacks, 1, -1 do
			pcall(cleanupCallbacks[index])
		end
		table.clear(cleanupCallbacks)
		table.clear(activityRegistry)
		if onUnloadCallback then
			pcall(onUnloadCallback)
		end
		macLib:Destroy()
	end

	function WindowFunctions.onUnloaded(callback)
		onUnloadCallback = callback
	end

	local MenuKeybind = Settings.Keybind or Enum.KeyCode.RightControl

	local function ToggleMenu()
		local state = not WindowFunctions:GetState()
		WindowFunctions:SetState(state)
		WindowFunctions:Notify({
			Title = Settings.Title,
			Description = (state and "Maximized " or "Minimized ") .. "the menu. Use " .. tostring(MenuKeybind.Name) .. " to toggle it.",
			Lifetime = 5
		})
	end

	-- Floating launcher: intentionally separate from the main window so it remains
	-- accessible after minimizing, while retaining MacLib's restrained visual style.
	do
		local openSettings = Settings.OpenButton
		if openSettings ~= false then
			if type(openSettings) ~= "table" then openSettings = {} end
			local openStyle = string.lower(tostring(openSettings.Style or "Graph"))
			local isStatusBar = openStyle == "statusbar" or openStyle == "telemetry"
			openButtonEnabled = openSettings.Enabled ~= false
			local openColor = openSettings.Color or Color3.fromRGB(225, 227, 232)
			local openButtonSize = openSettings.Size or (isStatusBar and UDim2.fromOffset(420, 42) or UDim2.fromOffset(96, 30))
			local collapsedOpenSize = isStatusBar and UDim2.fromOffset(42, 42) or openButtonSize
			local bounceHeight = tonumber(openSettings.BounceHeight) or 3
			local bounceSpeed = math.max(tonumber(openSettings.BounceSpeed) or 1.05, 0.25)
			local pulseSpeed = math.max(tonumber(openSettings.PulseSpeed) or 1.45, 0.4)
			local dynamicPingColor = openSettings.DynamicColor == true

			openButtonContainer = Instance.new("Frame")
			openButtonContainer.Name = "OpenButtonContainer"
			openButtonContainer.AnchorPoint = Vector2.new(0.5, 0)
			openButtonContainer.BackgroundTransparency = 1
			openButtonContainer.Position = openSettings.Position or UDim2.new(0.5, 0, 0, 18)
			openButtonContainer.Size = collapsedOpenSize
			openButtonContainer.Visible = false
			openButtonContainer.ZIndex = 250
			openButtonContainer.Parent = macLib

			local motion = Instance.new("Frame")
			motion.Name = "PingMotion"
			motion.BackgroundTransparency = 1
			motion.Size = UDim2.fromScale(1, 1)
			motion.ClipsDescendants = false
			motion.ZIndex = 250
			motion.Parent = openButtonContainer

			local pulseRing = Instance.new("Frame")
			pulseRing.Name = "PulseRing"
			pulseRing.AnchorPoint = Vector2.new(0.5, 0.5)
			pulseRing.BackgroundColor3 = openColor
			pulseRing.BackgroundTransparency = 0.86
			pulseRing.BorderSizePixel = 0
			pulseRing.Position = UDim2.fromScale(0.5, 0.5)
			pulseRing.Size = UDim2.new(1, 6, 1, 6)
			pulseRing.ZIndex = 249
			pulseRing.Parent = motion
			pulseRing.Visible = not isStatusBar
			local pulseCorner = Instance.new("UICorner")
			pulseCorner.CornerRadius = UDim.new(1, 0)
			pulseCorner.Parent = pulseRing

			local glow = Instance.new("Frame")
			glow.Name = "Glow"
			glow.AnchorPoint = Vector2.new(0.5, 0.5)
			glow.BackgroundColor3 = openColor
			glow.BackgroundTransparency = 0.88
			glow.BorderSizePixel = 0
			glow.Position = UDim2.fromScale(0.5, 0.5)
			glow.Size = UDim2.new(1, 10, 1, 10)
			glow.ZIndex = 250
			glow.Parent = motion
			glow.Visible = not isStatusBar
			local glowCorner = Instance.new("UICorner")
			glowCorner.CornerRadius = UDim.new(1, 0)
			glowCorner.Parent = glow

			local launcher = Instance.new("TextButton")
			launcher.Name = "OpenButton"
			launcher.AutoButtonColor = false
			launcher.BackgroundColor3 = Color3.fromRGB(14, 15, 18)
			launcher.BackgroundTransparency = 0.08
			launcher.BorderSizePixel = 0
			launcher.FontFace = Font.new(assets.interFont, Enum.FontWeight.SemiBold, Enum.FontStyle.Normal)
			launcher.Position = UDim2.fromOffset(0, 0)
			launcher.Size = UDim2.fromScale(1, 1)
			launcher.ClipsDescendants = true
			launcher.Text = ""
			launcher.TextColor3 = Color3.fromRGB(245, 245, 245)
			launcher.TextSize = 12
			launcher.ZIndex = 252
			launcher.Parent = motion
			local launcherCorner = Instance.new("UICorner")
			launcherCorner.CornerRadius = UDim.new(0, 8)
			launcherCorner.Parent = launcher
			local launcherStroke = Instance.new("UIStroke")
			launcherStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			launcherStroke.Color = Color3.fromRGB(92, 98, 108)
			launcherStroke.Transparency = 0.62
			launcherStroke.Thickness = 0.8
			launcherStroke.Parent = launcher

			local chart = Instance.new("Frame")
			chart.Name = "LivePingChart"
			chart.BackgroundTransparency = 1
			chart.ClipsDescendants = true
			chart.Position = UDim2.fromOffset(10, 6)
			chart.Size = UDim2.new(1, -20, 1, -12)
			chart.ZIndex = 253
			chart.Parent = launcher
			local getPlayerPing
			local statusDetails = {}

			if isStatusBar then
				chart.Visible = false
				launcherCorner.CornerRadius = UDim.new(0, 7)
				local logo = Instance.new("ImageLabel")
				logo.BackgroundColor3 = Color3.fromRGB(8, 10, 14); logo.BackgroundTransparency = .2
				logo.Position = UDim2.fromOffset(5, 4); logo.Size = UDim2.fromOffset(34, 34); logo.ScaleType = Enum.ScaleType.Fit
				logo.Image = tostring(openSettings.Logo or Settings.Icon or ""); logo.ZIndex = 256; logo.Parent = launcher
				local logoCorner = Instance.new("UICorner"); logoCorner.CornerRadius = UDim.new(0, 5); logoCorner.Parent = logo
				local logoStroke=Instance.new("UIStroke"); logoStroke.ApplyStrokeMode=Enum.ApplyStrokeMode.Border; logoStroke.Color=openColor; logoStroke.Transparency=.42; logoStroke.Thickness=1; logoStroke.Parent=logo
				local divider=Instance.new("Frame"); divider.BackgroundColor3=openColor; divider.BackgroundTransparency=.58; divider.BorderSizePixel=0; divider.Position=UDim2.fromOffset(47,7); divider.Size=UDim2.fromOffset(1,28); divider.ZIndex=256; divider.Visible=false; divider.Parent=launcher
				local modeIcon = Instance.new("ImageLabel"); modeIcon.BackgroundTransparency=1; modeIcon.Position=UDim2.fromOffset(57,13); modeIcon.Size=UDim2.fromOffset(15,15); modeIcon.ZIndex=256; modeIcon.Visible=false; modeIcon.Parent=launcher; MacLib:ApplyIcon(modeIcon,"activity",openColor)
				local primary = Instance.new("TextLabel"); primary.BackgroundTransparency=1; primary.Position=UDim2.fromOffset(80,5); primary.Size=UDim2.new(1,-198,0,17); primary.FontFace=Font.fromEnum(Enum.Font.Code); primary.TextSize=10; primary.TextColor3=Color3.fromRGB(235,240,246); primary.TextXAlignment=Enum.TextXAlignment.Left; primary.TextTruncate=Enum.TextTruncate.AtEnd; primary.Text="NNVN HUB"; primary.Visible=false; primary.ZIndex=256; primary.Parent=launcher
				local secondary = Instance.new("TextLabel"); secondary.BackgroundTransparency=1; secondary.Position=UDim2.fromOffset(80,21); secondary.Size=UDim2.new(1,-198,0,15); secondary.FontFace=Font.fromEnum(Enum.Font.Code); secondary.TextSize=9; secondary.TextColor3=openColor; secondary.TextXAlignment=Enum.TextXAlignment.Left; secondary.TextTruncate=Enum.TextTruncate.AtEnd; secondary.Text="READY"; secondary.Visible=false; secondary.ZIndex=256; secondary.Parent=launcher
				local keyBox=Instance.new("Frame"); keyBox.BackgroundColor3=Color3.fromRGB(12,15,20); keyBox.BackgroundTransparency=.12; keyBox.Position=UDim2.new(1,-108,0,4); keyBox.Size=UDim2.fromOffset(103,34); keyBox.Visible=false; keyBox.ZIndex=256; keyBox.Parent=launcher; local keyCorner=Instance.new("UICorner"); keyCorner.CornerRadius=UDim.new(0,5); keyCorner.Parent=keyBox
				local keyStroke=Instance.new("UIStroke"); keyStroke.ApplyStrokeMode=Enum.ApplyStrokeMode.Border; keyStroke.Color=openColor; keyStroke.Transparency=.58; keyStroke.Thickness=1; keyStroke.Parent=keyBox
				local keyTitle=Instance.new("TextLabel"); keyTitle.BackgroundTransparency=1; keyTitle.Position=UDim2.fromOffset(7,2); keyTitle.Size=UDim2.new(1,-14,0,12); keyTitle.FontFace=Font.fromEnum(Enum.Font.Code); keyTitle.TextSize=8; keyTitle.TextColor3=openColor; keyTitle.Text="OPEN"; keyTitle.TextXAlignment=Enum.TextXAlignment.Left; keyTitle.ZIndex=257; keyTitle.Parent=keyBox
				local keyValue=Instance.new("TextLabel"); keyValue.BackgroundTransparency=1; keyValue.Position=UDim2.fromOffset(7,14); keyValue.Size=UDim2.new(1,-14,0,16); keyValue.FontFace=Font.fromEnum(Enum.Font.Code); keyValue.TextSize=9; keyValue.TextColor3=Color3.fromRGB(240,240,240); keyValue.Text=tostring(MenuKeybind.Name):upper(); keyValue.TextXAlignment=Enum.TextXAlignment.Left; keyValue.ZIndex=257; keyValue.Parent=keyBox
				statusDetails={divider,modeIcon,primary,secondary,keyBox}

				task.spawn(function()
					local frameCount,lastCount,lastSample=0,0,os.clock(); local fps=0; local connection=RunService.RenderStepped:Connect(function() frameCount=frameCount+1 end); local mode=0
					while launcher.Parent and macLib.Parent do
						local now=os.clock(); if now-lastSample>=1 then fps=math.floor((frameCount-lastCount)/(now-lastSample)+.5); lastCount=frameCount; lastSample=now end
						mode=(mode%3)+1; local activities=WindowFunctions:GetActivities(); local current=activities[1]
						if mode==1 and current then local elapsed=math.floor(now-current.StartedAt); primary.Text="Running  "..current.Name; secondary.Text=current.Detail.."  "..string.format("%d:%02d",math.floor(elapsed/60),elapsed%60); MacLib:ApplyIcon(modeIcon,"play",openColor)
						elseif mode==2 then local ping=getPlayerPing(); primary.Text="FPS  "..fps.."    PING  "..math.floor(ping+.5).." ms"; local runtime=math.floor(now-windowStartedAt); secondary.Text="Runtime  "..string.format("%d:%02d",math.floor(runtime/60),runtime%60); MacLib:ApplyIcon(modeIcon,"chart-no-axes-column-increasing",openColor)
						else primary.Text=tostring(openSettings.Credits or Settings.Title or "NNVN Hub"); secondary.Text=tostring(openSettings.Author or Settings.Author or "Ready"); MacLib:ApplyIcon(modeIcon,"sparkles",openColor) end
						task.wait(math.max(tonumber(openSettings.RotateEvery) or 3.2,1))
					end
					connection:Disconnect()
				end)
			end

			for row = 1, 3 do
				local grid = Instance.new("Frame")
				grid.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
				grid.BackgroundTransparency = 0.93
				grid.BorderSizePixel = 0
				grid.Position = UDim2.fromScale(0, row / 4)
				grid.Size = UDim2.new(1, 0, 0, 1)
				grid.ZIndex = 253
				grid.Parent = chart
			end

			local sampleCount = 12
			local pingSamples = table.create(sampleCount, 55)
			local graphSegments = {}
			local graphDots = {}
			for index = 1, sampleCount - 1 do
				local segment = Instance.new("Frame")
				segment.Name = "Segment" .. index
				segment.AnchorPoint = Vector2.new(0.5, 0.5)
				segment.BackgroundColor3 = openColor
				segment.BorderSizePixel = 0
				segment.Size = UDim2.fromOffset(1, 2)
				segment.ZIndex = 254
				segment.Parent = chart
				local segmentCorner = Instance.new("UICorner")
				segmentCorner.CornerRadius = UDim.new(1, 0)
				segmentCorner.Parent = segment
				graphSegments[index] = segment
			end
			for index = 1, sampleCount do
				local dot = Instance.new("Frame")
				dot.Name = "Point" .. index
				dot.AnchorPoint = Vector2.new(0.5, 0.5)
				dot.BackgroundColor3 = openColor
				dot.BorderSizePixel = 0
				dot.Size = UDim2.fromOffset(index == sampleCount and 4 or 2, index == sampleCount and 4 or 2)
				dot.ZIndex = 255
				dot.Parent = chart
				local dotCorner = Instance.new("UICorner")
				dotCorner.CornerRadius = UDim.new(1, 0)
				dotCorner.Parent = dot
				graphDots[index] = dot
			end

			getPlayerPing = function()
				local ok, value = pcall(function()
					return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
				end)
				if ok and tonumber(value) then return math.max(tonumber(value), 0) end
				local textOk, textValue = pcall(function()
					return Stats.Network.ServerStatsItem["Data Ping"]:GetValueString()
				end)
				if textOk then return tonumber(tostring(textValue):match("[%d%.]+")) or 0 end
				return 0
			end

			local function colorForPing(ping)
				if not dynamicPingColor then return openColor end
				if ping < 120 then return openColor end
				if ping < 220 then return Color3.fromRGB(239, 190, 75) end
				return Color3.fromRGB(239, 91, 91)
			end

			local function renderPingChart(color)
				local size = chart.AbsoluteSize
				local width = size.X > 1 and size.X or 98
				local height = size.Y > 1 and size.Y or 22
				local maxPing = math.max(tonumber(openSettings.MaxPing) or 300, 1)
				local points = {}
				for index, ping in ipairs(pingSamples) do
					local x = (index - 1) / (sampleCount - 1) * width
					local normalized = math.clamp(ping / maxPing, 0.08, 0.92)
					local y = height - normalized * height
					points[index] = Vector2.new(x, y)
					graphDots[index].Position = UDim2.fromOffset(x, y)
					graphDots[index].BackgroundColor3 = color
				end
				for index, segment in ipairs(graphSegments) do
					local a, b = points[index], points[index + 1]
					local delta = b - a
					segment.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
					segment.Size = UDim2.fromOffset(delta.Magnitude + 1, 2)
					segment.Rotation = math.deg(math.atan2(delta.Y, delta.X))
					segment.BackgroundColor3 = color
				end
			end

			local pinTip = Instance.new("Frame")
			pinTip.Name = "PinTip"
			pinTip.AnchorPoint = Vector2.new(0.5, 0.5)
			pinTip.BackgroundColor3 = openColor
			pinTip.BackgroundTransparency = 0.3
			pinTip.BorderSizePixel = 0
			pinTip.Position = UDim2.new(0.5, 0, 1, 1)
			pinTip.Rotation = 45
			pinTip.Size = UDim2.fromOffset(7, 7)
			pinTip.ZIndex = 251
			pinTip.Visible = not isStatusBar and openSettings.PinTip == true
			pinTip.Parent = motion
			local pinTipCorner = Instance.new("UICorner")
			pinTipCorner.CornerRadius = UDim.new(0, 2)
			pinTipCorner.Parent = pinTip

			-- The compact status launcher does not render the graph. Avoid keeping an
			-- invisible chart loop alive; its expanded text samples ping independently.
			if not isStatusBar then
				task.spawn(function()
					while chart.Parent and macLib.Parent do
						local ping = getPlayerPing()
						table.remove(pingSamples, 1)
						table.insert(pingSamples, ping)
						local pingColor = colorForPing(ping)
						renderPingChart(pingColor)
						launcherStroke.Color = pingColor
						pinTip.BackgroundColor3 = pingColor
						task.wait(math.max(tonumber(openSettings.UpdateRate) or 0.8, 0.25))
					end
				end)
				chart:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
					renderPingChart(colorForPing(pingSamples[#pingSamples] or 0))
				end)
			end

			launcher.MouseEnter:Connect(function()
				if isStatusBar then
					for _, object in ipairs(statusDetails) do object.Visible = true end
					Tween(openButtonContainer, TweenInfo.new(.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {Size=openButtonSize}):Play()
				end
				Tween(launcher, TweenInfo.new(0.16, Enum.EasingStyle.Sine), { BackgroundTransparency = 0 }):Play()
				Tween(launcherStroke, TweenInfo.new(0.16, Enum.EasingStyle.Sine), { Transparency = 0.34 }):Play()
				Tween(glow, TweenInfo.new(0.16, Enum.EasingStyle.Sine), { BackgroundTransparency = 0.79 }):Play()
			end)
			launcher.MouseLeave:Connect(function()
				if isStatusBar then
					local collapse=Tween(openButtonContainer, TweenInfo.new(.2, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {Size=collapsedOpenSize})
					collapse.Completed:Connect(function(playbackState)
						if playbackState == Enum.PlaybackState.Completed then
							for _, object in ipairs(statusDetails) do object.Visible = false end
						end
					end)
					collapse:Play()
				end
				Tween(launcher, TweenInfo.new(0.16, Enum.EasingStyle.Sine), { BackgroundTransparency = 0.08 }):Play()
				Tween(launcherStroke, TweenInfo.new(0.16, Enum.EasingStyle.Sine), { Transparency = 0.62 }):Play()
				Tween(glow, TweenInfo.new(0.16, Enum.EasingStyle.Sine), { BackgroundTransparency = 0.88 }):Play()
			end)

			local dragging = false
			local dragInput
			local dragStart
			local startPosition
			local moved = false
			if openSettings.Draggable ~= false then
				launcher.InputBegan:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
						dragging = true
						moved = false
						dragStart = input.Position
						startPosition = openButtonContainer.Position
						input.Changed:Connect(function()
							if input.UserInputState == Enum.UserInputState.End then dragging = false end
						end)
					end
				end)
				launcher.InputChanged:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then dragInput = input end
				end)
				UserInputService.InputChanged:Connect(function(input)
					if dragging and input == dragInput then
						local delta = input.Position - dragStart
						if delta.Magnitude > 4 then moved = true end
						openButtonContainer.Position = UDim2.new(startPosition.X.Scale, startPosition.X.Offset + delta.X, startPosition.Y.Scale, startPosition.Y.Offset + delta.Y)
					end
				end)
			end

			launcher.MouseButton1Click:Connect(function()
				if moved then moved = false; return end
				ToggleMenu()
			end)

			if openSettings.Bobbing ~= false then
				task.spawn(function()
					while motion.Parent and macLib.Parent do
						local up = Tween(motion, TweenInfo.new(bounceSpeed, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Position = UDim2.fromOffset(0, -bounceHeight) })
						up:Play(); up.Completed:Wait()
						if not motion.Parent then break end
						local down = Tween(motion, TweenInfo.new(bounceSpeed, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Position = UDim2.fromOffset(0, 0) })
						down:Play(); down.Completed:Wait()
					end
				end)
			end

			if openSettings.Pulse ~= false and not isStatusBar then
				task.spawn(function()
					while pulseRing.Parent and macLib.Parent do
						pulseRing.Size = UDim2.new(1, 4, 1, 4)
						pulseRing.BackgroundTransparency = 0.84
						local pulse = Tween(pulseRing, TweenInfo.new(pulseSpeed, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
							Size = UDim2.new(1, 14, 1, 14),
							BackgroundTransparency = 1,
						})
						pulse:Play(); pulse.Completed:Wait()
						task.wait(0.15)
					end
				end)
			end

			function WindowFunctions:EditOpenButton(config)
				config = config or {}
				if config.Color ~= nil then
					local requestedColor = config.Color
					if typeof(requestedColor) == "ColorSequence" then
						requestedColor = requestedColor.Keypoints[1] and requestedColor.Keypoints[1].Value or openColor
					end
					if typeof(requestedColor) == "Color3" then openColor = requestedColor end
					glow.BackgroundColor3 = openColor
					pulseRing.BackgroundColor3 = openColor
					launcherStroke.Color = openColor
					pinTip.BackgroundColor3 = openColor
					renderPingChart(colorForPing(pingSamples[#pingSamples] or 0))
				end
				if config.DynamicColor ~= nil then dynamicPingColor = config.DynamicColor == true end
				if config.CornerRadius ~= nil and typeof(config.CornerRadius) == "UDim" then launcherCorner.CornerRadius = config.CornerRadius end
				if config.StrokeThickness ~= nil then launcherStroke.Thickness = math.max(tonumber(config.StrokeThickness) or 1, 0) end
				if config.Size ~= nil and typeof(config.Size) == "UDim2" then
					openButtonSize = config.Size
					openButtonContainer.Size = isStatusBar and collapsedOpenSize or config.Size
				end
				if config.BounceHeight ~= nil then bounceHeight = math.max(tonumber(config.BounceHeight) or bounceHeight, 0) end
				if config.BounceSpeed ~= nil then bounceSpeed = math.max(tonumber(config.BounceSpeed) or bounceSpeed, 0.25) end
				if config.PulseSpeed ~= nil then pulseSpeed = math.max(tonumber(config.PulseSpeed) or pulseSpeed, 0.4) end
				if config.Position ~= nil then openButtonContainer.Position = config.Position end
				if config.Enabled ~= nil then
					openButtonEnabled = config.Enabled == true
					openButtonContainer.Visible = openButtonEnabled and not windowState
				end
			end
		end
	end

	UserInputService.InputEnded:Connect(function(inp, gpe)
		if gpe then return end
		if inp.KeyCode == MenuKeybind then
			ToggleMenu()
		end
	end)

	minimize.MouseButton1Click:Connect(ToggleMenu)
	local closeConfirmationOpen = false
	exit.MouseButton1Click:Connect(function()
		if not confirmCloseEnabled then
			WindowFunctions:Unload()
			return
		end
		if closeConfirmationOpen then return end
		closeConfirmationOpen = true
		WindowFunctions:Dialog({
			Title = "Close Menu?",
			Description = "Are you sure you want to unload this interface?",
			Buttons = {
				{
					Name = "Cancel",
					Callback = function() closeConfirmationOpen = false end,
				},
				{
					Name = "Close",
					Callback = function()
						closeConfirmationOpen = false
						WindowFunctions:Unload()
					end,
				},
			},
		})
	end)

	function WindowFunctions:SetKeybind(Keycode)
		MenuKeybind = Keycode
	end

	function WindowFunctions:SetAcrylicBlurState(State)
		acrylicBlur = State
		base.BackgroundTransparency = configuredBackgroundTransparency
	end

	function WindowFunctions:GetAcrylicBlurState()
		return acrylicBlur
	end

	local anonymous = Settings.Anonymous == true
		or (type(Settings.User) == "table" and Settings.User.Anonymous == true)
	local anonymousName = tostring(Settings.AnonymousName
		or (type(Settings.User) == "table" and Settings.User.Name)
		or "Anonymous")

	local function _SetUserInfoState(State)
		if anonymous then
			headshot.Image = assets.userInfoBlurred
			username.Text = "@anonymous"
			displayName.Text = anonymousName
		elseif State then
			headshot.Image = (isReady and headshotImage) or "rbxassetid://0"
			username.Text = "@"..LocalPlayer.Name
			displayName.Text = LocalPlayer.DisplayName
		else
			headshot.Image = assets.userInfoBlurred
			local nameLength = #LocalPlayer.Name
			local displayNameLength = #LocalPlayer.DisplayName
			username.Text = "@"..string.rep(".", nameLength)
			displayName.Text = string.rep(".", displayNameLength)
		end
	end

	local showUserInfo
	if Settings.ShowUserInfo ~= nil then
		showUserInfo = Settings.ShowUserInfo
	else
		showUserInfo = true
	end

	_SetUserInfoState(showUserInfo)

	function WindowFunctions:SetUserInfoState(State)
		showUserInfo = State == true
		_SetUserInfoState(State)
	end
	function WindowFunctions:GetUserInfoState(State)
		return showUserInfo
	end
	function WindowFunctions:SetAnonymous(State, Name)
		anonymous = State == true
		if Name ~= nil then anonymousName = tostring(Name) end
		_SetUserInfoState(showUserInfo)
	end
	function WindowFunctions:GetAnonymous()
		return anonymous
	end
	
	function WindowFunctions:SetSize(Size)
		base.Size = Size
	end
	function WindowFunctions:GetSize(Size)
		return base.Size
	end
	function WindowFunctions:SetResizable(State)
		resizeEnabled = State == true
		resizeHandle.Visible = resizeEnabled
	end
	function WindowFunctions:GetResizable()
		return resizeEnabled
	end
	function WindowFunctions:SetResizeLimits(Minimum, Maximum)
		if typeof(Minimum) == "Vector2" then resizeMin = Minimum end
		if typeof(Maximum) == "Vector2" then resizeMax = Maximum end
	end
	
	function WindowFunctions:SetScale(Scale)
		baseUIScale.Scale = Scale
	end
	function WindowFunctions:GetScale()
		return baseUIScale.Scale
	end

	function WindowFunctions:SetDPIScale(Percent)
		local scale = math.clamp((tonumber(Percent) or 100) / 100, 0.5, 2)
		baseUIScale.Scale = scale
		return scale
	end

	-- Compact account/settings popover opened from the user card in the sidebar.
	-- It intentionally exposes only presentation controls; scripts may subscribe to
	-- language changes without coupling their logic to the library.
	do
		local profileOpen = false
		local profile = Instance.new("CanvasGroup")
		profile.Name = "ProfileMenu"
		profile.AnchorPoint = Vector2.new(0, 1)
		profile.BackgroundColor3 = Color3.fromRGB(7, 8, 10)
		profile.BackgroundTransparency = 0.48
		profile.BorderSizePixel = 0
		profile.Position = UDim2.new(0, 10, 1, -62)
		profile.Size = UDim2.fromOffset(226, 334)
		profile.Visible = false
		profile.ZIndex = 310
		profile.Parent = base
		local profileCorner = Instance.new("UICorner"); profileCorner.CornerRadius = UDim.new(0, 4); profileCorner.Parent = profile
		local profileStroke = Instance.new("UIStroke"); profileStroke.Color = Color3.fromRGB(214,218,226); profileStroke.Transparency = 0.8; profileStroke.Thickness = 1; profileStroke.Parent = profile
		registerAccent(function(color) profileStroke.Color = color end)
		local profileScale=Instance.new("UIScale"); profileScale.Scale=.94; profileScale.Parent=profile

		local avatar = Instance.new("ImageLabel")
		avatar.BackgroundTransparency = 1; avatar.Position = UDim2.fromOffset(13, 12); avatar.Size = UDim2.fromOffset(38, 38)
		avatar.Image = headshot.Image; avatar.ZIndex = 312; avatar.Parent = profile
		local avatarCorner = Instance.new("UICorner"); avatarCorner.CornerRadius = UDim.new(0, 4); avatarCorner.Parent = avatar
		local profileName = Instance.new("TextLabel")
		profileName.BackgroundTransparency = 1; profileName.Position = UDim2.fromOffset(60, 12); profileName.Size = UDim2.new(1, -72, 0, 20)
		profileName.FontFace = Font.new(assets.interFont, Enum.FontWeight.SemiBold); profileName.Text = displayName.Text; profileName.TextColor3 = Color3.fromRGB(242, 242, 245); profileName.TextSize = 12; profileName.TextXAlignment = Enum.TextXAlignment.Left; profileName.ZIndex = 312; profileName.Parent = profile
		local profileUser = Instance.new("TextLabel")
		profileUser.BackgroundTransparency = 1; profileUser.Position = UDim2.fromOffset(60, 31); profileUser.Size = UDim2.new(1, -72, 0, 16)
		profileUser.FontFace = Font.new(assets.interFont); profileUser.Text = username.Text; profileUser.TextColor3 = Color3.fromRGB(150, 153, 160); profileUser.TextSize = 9; profileUser.TextXAlignment = Enum.TextXAlignment.Left; profileUser.ZIndex = 312; profileUser.Parent = profile
		local divider = Instance.new("Frame"); divider.BackgroundColor3 = Color3.fromRGB(255,255,255); divider.BackgroundTransparency=.86; divider.BorderSizePixel=0; divider.Position=UDim2.fromOffset(12,59); divider.Size=UDim2.new(1,-24,0,1); divider.ZIndex=312; divider.Parent=profile

		local rowY = 68
		local rowButtons = {}
		local function row(iconName, titleText, valueText, callback, danger)
			local button = Instance.new("TextButton")
			button.AutoButtonColor=false; button.BackgroundColor3=Color3.fromRGB(8,9,12); button.BackgroundTransparency=.62; button.BorderSizePixel=0
			button.Position=UDim2.fromOffset(10,rowY); button.Size=UDim2.new(1,-20,0,32); button.Text=""; button.ZIndex=312; button.Parent=profile
			local corner=Instance.new("UICorner"); corner.CornerRadius=UDim.new(0,3); corner.Parent=button
			local icon=Instance.new("ImageLabel"); icon.BackgroundTransparency=1; icon.Position=UDim2.fromOffset(9,8); icon.Size=UDim2.fromOffset(16,16); icon.ZIndex=313; icon.Parent=button; MacLib:ApplyIcon(icon,iconName,danger and Color3.fromRGB(241,91,91) or Color3.fromRGB(190,193,201))
			local label=Instance.new("TextLabel"); label.BackgroundTransparency=1; label.Position=UDim2.fromOffset(34,0); label.Size=UDim2.new(.52,-34,1,0); label.FontFace=Font.new(assets.interFont); label.Text=titleText; label.TextColor3=danger and Color3.fromRGB(241,91,91) or Color3.fromRGB(225,226,230); label.TextSize=10; label.TextXAlignment=Enum.TextXAlignment.Left; label.ZIndex=313; label.Parent=button
			local value=Instance.new("TextLabel"); value.BackgroundTransparency=1; value.Position=UDim2.new(.52,0,0,0); value.Size=UDim2.new(.48,-20,1,0); value.FontFace=Font.new(assets.interFont); value.Text=tostring(valueText or ""); value.TextColor3=danger and Color3.fromRGB(241,91,91) or Color3.fromRGB(165,168,176); value.TextSize=9; value.TextXAlignment=Enum.TextXAlignment.Right; value.ZIndex=313; value.Parent=button
			if not danger then local arrow=Instance.new("TextLabel"); arrow.BackgroundTransparency=1; arrow.Position=UDim2.new(1,-17,0,0); arrow.Size=UDim2.fromOffset(12,32); arrow.FontFace=Font.new(assets.interFont); arrow.Text=">"; arrow.TextColor3=Color3.fromRGB(125,128,136); arrow.TextSize=12; arrow.ZIndex=313; arrow.Parent=button end
			button.MouseEnter:Connect(function() Tween(button,TweenInfo.new(.12),{BackgroundTransparency=.46}):Play() end)
			button.MouseLeave:Connect(function() Tween(button,TweenInfo.new(.12),{BackgroundTransparency=.62}):Play() end)
			button.MouseButton1Click:Connect(function() if callback then callback(value) end end)
			rowButtons[#rowButtons+1]=button
			rowY = rowY + 36
			return value
		end

		local function openChoice(titleText, choices, selected, apply)
			local old=profile:FindFirstChild("ChoicePanel"); if old then old:Destroy() end
			for _,button in ipairs(rowButtons) do button.Visible=false end
			local panel=Instance.new("CanvasGroup"); panel.Name="ChoicePanel"; panel.BackgroundColor3=Color3.fromRGB(7,8,10); panel.BackgroundTransparency=.44
			panel.Position=UDim2.fromOffset(8,64); panel.Size=UDim2.new(1,-16,1,-72); panel.GroupTransparency=1; panel.ZIndex=320; panel.Parent=profile
			local panelCorner=Instance.new("UICorner"); panelCorner.CornerRadius=UDim.new(0,4); panelCorner.Parent=panel
			local panelStroke=Instance.new("UIStroke"); panelStroke.Color=Color3.fromRGB(230,232,238); panelStroke.Transparency=.84; panelStroke.Parent=panel
			local panelScale=Instance.new("UIScale"); panelScale.Scale=.96; panelScale.Parent=panel
			local header=Instance.new("TextLabel"); header.BackgroundTransparency=1; header.Position=UDim2.fromOffset(12,8); header.Size=UDim2.new(1,-48,0,24); header.FontFace=Font.new(assets.interFont,Enum.FontWeight.SemiBold); header.Text=titleText; header.TextSize=11; header.TextColor3=Color3.fromRGB(243,244,247); header.TextXAlignment=Enum.TextXAlignment.Left; header.ZIndex=322; header.Parent=panel
			local back=Instance.new("TextButton"); back.AutoButtonColor=false; back.BackgroundColor3=Color3.fromRGB(255,255,255); back.BackgroundTransparency=.91; back.Position=UDim2.new(1,-38,0,7); back.Size=UDim2.fromOffset(28,26); back.Text="<"; back.TextColor3=Color3.fromRGB(235,237,242); back.TextSize=13; back.ZIndex=322; back.Parent=panel
			local backCorner=Instance.new("UICorner"); backCorner.CornerRadius=UDim.new(0,3); backCorner.Parent=back
			local list=Instance.new("ScrollingFrame"); list.BackgroundTransparency=1; list.BorderSizePixel=0; list.Position=UDim2.fromOffset(8,40); list.Size=UDim2.new(1,-16,1,-48); list.ScrollBarThickness=2; list.AutomaticCanvasSize=Enum.AutomaticSize.Y; list.CanvasSize=UDim2.new(); list.ZIndex=321; list.Parent=panel
			local layout=Instance.new("UIListLayout"); layout.Padding=UDim.new(0,6); layout.Parent=list
			local function closeChoice()
				Tween(panel,TweenInfo.new(.14,Enum.EasingStyle.Quint),{GroupTransparency=1}):Play(); Tween(panelScale,TweenInfo.new(.14,Enum.EasingStyle.Quint),{Scale=.96}):Play()
				task.delay(.15,function() if panel.Parent then panel:Destroy() end; for _,button in ipairs(rowButtons) do button.Visible=true end end)
			end
			back.MouseButton1Click:Connect(closeChoice)
			for _,choice in ipairs(choices) do
				local name=tostring(choice.Name or choice[1] or choice)
				local option=Instance.new("TextButton"); option.AutoButtonColor=false; option.BackgroundColor3=Color3.fromRGB(12,14,17); option.BackgroundTransparency=.5; option.Size=UDim2.new(1,-2,0,36); option.Text=""; option.ZIndex=322; option.Parent=list
				local oc=Instance.new("UICorner"); oc.CornerRadius=UDim.new(0,3); oc.Parent=option
				local os=Instance.new("UIStroke"); os.Color=(name==selected) and accentColor or Color3.fromRGB(255,255,255); os.Transparency=(name==selected) and .32 or .9; os.Parent=option
				if choice.Color then local swatch=Instance.new("Frame"); swatch.BackgroundColor3=choice.Color; swatch.Position=UDim2.fromOffset(9,9); swatch.Size=UDim2.fromOffset(18,18); swatch.ZIndex=323; swatch.Parent=option; local sc=Instance.new("UICorner"); sc.CornerRadius=UDim.new(0,2); sc.Parent=swatch end
				local textLabel=Instance.new("TextLabel"); textLabel.BackgroundTransparency=1; textLabel.Position=UDim2.fromOffset(choice.Color and 36 or 11,0); textLabel.Size=UDim2.new(1,choice.Color and -70 or -45,1,0); textLabel.FontFace=Font.new(assets.interFont); textLabel.Text=name; textLabel.TextColor3=Color3.fromRGB(235,236,240); textLabel.TextSize=10; textLabel.TextXAlignment=Enum.TextXAlignment.Left; textLabel.ZIndex=323; textLabel.Parent=option
				local mark=Instance.new("TextLabel"); mark.BackgroundTransparency=1; mark.Position=UDim2.new(1,-30,0,0); mark.Size=UDim2.fromOffset(22,36); mark.Text=name==selected and "v" or ""; mark.TextColor3=Color3.fromRGB(236,238,243); mark.TextSize=11; mark.ZIndex=323; mark.Parent=option
				option.MouseButton1Click:Connect(function() apply(choice,name); closeChoice() end)
			end
			Tween(panel,TweenInfo.new(.18,Enum.EasingStyle.Quint),{GroupTransparency=0}):Play(); Tween(panelScale,TweenInfo.new(.18,Enum.EasingStyle.Back),{Scale=1}):Play()
		end

		local themes={{"Graphite",Color3.fromRGB(18,19,23)},{"Midnight",Color3.fromRGB(10,16,27)},{"Ember",Color3.fromRGB(27,17,13)}}
		local themeIndex=1
		local themeValue; themeValue=row("sun","Interface",themes[themeIndex][1],function(value) openChoice("Choose Interface",{{Name="Graphite",Color=themes[1][2],Value=themes[1][2]},{Name="Midnight",Color=themes[2][2],Value=themes[2][2]},{Name="Ember",Color=themes[3][2],Value=themes[3][2]}},value.Text,function(choice,name) value.Text=name; base.BackgroundColor3=choice.Value end) end)
		local accents={Color3.fromRGB(120,150,255),Color3.fromRGB(255,132,46),Color3.fromRGB(63,211,163),Color3.fromRGB(225,225,230)}
		local accentIndex=1
		row("palette","Accent","Preset 1",function(value) local choices={}; for i,color in ipairs(accents) do choices[i]={Name="Preset "..i,Color=color,Value=color} end; openChoice("Choose Accent",choices,value.Text,function(choice,name) value.Text=name; WindowFunctions:SetAccent(choice.Value) end) end)
		local scales={.85,1,1.1}; local scaleIndex=2
		row("maximize-2","Menu Scale","100%",function(value) openChoice("Choose Menu Scale",{{Name="85%",Value=.85},{Name="100%",Value=1},{Name="110%",Value=1.1}},value.Text,function(choice,name) value.Text=name; WindowFunctions:SetScale(choice.Value) end) end)
		local languages={"English","Vietnamese"}
		local initialLanguage=tostring(Settings.Language or "English")
		if initialLanguage~="Vietnamese" then initialLanguage="English" end
		row("globe","Language",initialLanguage,function(value) openChoice("Choose Language",{{Name="English"},{Name="Vietnamese"}},value.Text,function(_,name) value.Text=name; if type(Settings.OnLanguageChanged)=="function" then pcall(Settings.OnLanguageChanged,name) end end) end)
		local keys={{"Right Ctrl",Enum.KeyCode.RightControl},{"Left Ctrl",Enum.KeyCode.LeftControl},{"Insert",Enum.KeyCode.Insert}}; local keyIndex=1
		row("keyboard","Menu Key",keys[keyIndex][1],function(value) openChoice("Choose Menu Key",{{Name="Right Ctrl",Value=Enum.KeyCode.RightControl},{Name="Left Ctrl",Value=Enum.KeyCode.LeftControl},{Name="Insert",Value=Enum.KeyCode.Insert}},value.Text,function(choice,name) value.Text=name; WindowFunctions:SetKeybind(choice.Value) end) end)
		local views={{"Free",Enum.CameraType.Custom},{"Follow",Enum.CameraType.Follow}}; local viewIndex=1
		row("video","Camera View",views[viewIndex][1],function(value) openChoice("Choose Camera View",{{Name="Free",Value=Enum.CameraType.Custom},{Name="Follow",Value=Enum.CameraType.Follow}},value.Text,function(choice,name) value.Text=name; pcall(function() workspace.CurrentCamera.CameraType=choice.Value end) end) end)
		row("power","Shut Down","",function() profile.Visible=false; profileOpen=false; WindowFunctions:Dialog({Title="Unload Script?",Description="This closes the menu and stops every registered feature.",Buttons={{Name="Cancel"},{Name="Unload",Callback=function() WindowFunctions:Unload() end}}}) end,true)

		local profileHitbox = Instance.new("TextButton")
		profileHitbox.Name="ProfileMenuButton"; profileHitbox.BackgroundTransparency=1; profileHitbox.Size=UDim2.fromScale(1,1); profileHitbox.Text=""; profileHitbox.ZIndex=40; profileHitbox.Parent=userInfo
		profileHitbox.MouseButton1Click:Connect(function()
			profileOpen=not profileOpen; profile.Visible=profileOpen
			avatar.Image=headshot.Image; profileName.Text=displayName.Text; profileUser.Text=username.Text
			if profileOpen then profile.GroupTransparency=1; profileScale.Scale=.94; Tween(profile,TweenInfo.new(.18,Enum.EasingStyle.Quint),{GroupTransparency=0}):Play(); Tween(profileScale,TweenInfo.new(.22,Enum.EasingStyle.Back),{Scale=1}):Play()
			else Tween(profile,TweenInfo.new(.14,Enum.EasingStyle.Quint),{GroupTransparency=1}):Play(); Tween(profileScale,TweenInfo.new(.14,Enum.EasingStyle.Quint),{Scale=.94}):Play(); task.delay(.15,function() if not profileOpen then profile.Visible=false end end) end
		end)
	end

	local backgroundImage
	local backgroundTransparency = tonumber(Settings.BackgroundImageTransparency) or 0.72
	local function ensureBackgroundImage()
		if backgroundImage then return backgroundImage end
		backgroundImage = Instance.new("ImageLabel")
		backgroundImage.Name = "WindowBackgroundImage"
		backgroundImage.BackgroundTransparency = 1
		backgroundImage.BorderSizePixel = 0
		backgroundImage.ImageTransparency = backgroundTransparency
		backgroundImage.ScaleType = Settings.BackgroundImageScaleType or Enum.ScaleType.Crop
		backgroundImage.Size = UDim2.fromScale(1, 1)
		backgroundImage.ZIndex = 0
		backgroundImage.Parent = base
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 4)
		corner.Parent = backgroundImage
		return backgroundImage
	end

	function WindowFunctions:SetBackgroundImage(Value)
		local image = ensureBackgroundImage()
		if type(Value) == "number" then Value = "rbxassetid://" .. tostring(Value) end
		if type(Value) == "string" and Value:match("^%d+$") then Value = "rbxassetid://" .. Value end
		image.Image = tostring(Value or "")
		image.Visible = image.Image ~= ""
		return image
	end
	WindowFunctions.SetBackground = WindowFunctions.SetBackgroundImage

	function WindowFunctions:SetBackgroundImageTransparency(Value)
		backgroundTransparency = math.clamp(tonumber(Value) or backgroundTransparency, 0, 1)
		ensureBackgroundImage().ImageTransparency = backgroundTransparency
		return backgroundTransparency
	end

	function WindowFunctions:SetBackgroundImageScaleType(Value)
		local image = ensureBackgroundImage()
		if typeof(Value) == "EnumItem" then image.ScaleType = Value end
		return image.ScaleType
	end

	function WindowFunctions:SetBackgroundImageEnabled(State)
		local image = ensureBackgroundImage()
		image.Visible = State == true and image.Image ~= ""
		return image.Visible
	end
	function WindowFunctions:GetBackgroundImageEnabled()
		return backgroundImage ~= nil and backgroundImage.Visible == true
	end

	function WindowFunctions:SetWindowTransparencyEnabled(State)
		base.BackgroundTransparency = State == true and configuredBackgroundTransparency or 0
		return base.BackgroundTransparency
	end
	function WindowFunctions:GetWindowTransparencyEnabled()
		return base.BackgroundTransparency > 0
	end

	local footerFrame
	local footerContent
	local footerValue
	local function flattenSegments(Value)
		if type(Value) ~= "table" then return tostring(Value or ""), nil end
		local parts = {}
		local copyValue
		for _, segment in ipairs(Value) do
			if type(segment) == "table" then
				table.insert(parts, tostring(segment.Text or segment.Title or segment.Value or ""))
				if not copyValue and segment.Copyable then copyValue = tostring(segment.CopyText or segment.Text or "") end
			else
				table.insert(parts, tostring(segment))
			end
		end
		return table.concat(parts, " "), copyValue
	end

	local function clipboardFunction()
		return setclipboard or toclipboard or writeclipboard
	end

	local function clearFooterContent()
		if not footerContent then return end
		for _, child in ipairs(footerContent:GetChildren()) do
			if not child:IsA("UIListLayout") then child:Destroy() end
		end
	end

	local function makeFooterSegment(segment)
		local isTable = type(segment) == "table"
		local text = isTable and tostring(segment.Text or segment.Title or segment.Value or "") or tostring(segment or "")
		local copyable = isTable and segment.Copyable == true
		local copyValue = isTable and tostring(segment.CopyText or text) or nil
		local holder = Instance.new(copyable and "TextButton" or "Frame")
		holder.Name = copyable and "CopyableSegment" or "Segment"
		holder.AutomaticSize = Enum.AutomaticSize.X
		holder.Size = UDim2.fromOffset(0, 18)
		holder.BackgroundTransparency = 1
		holder.BorderSizePixel = 0
		holder.ZIndex = 91
		if copyable then
			holder.AutoButtonColor = false
			holder.Text = ""
		end
		holder.Parent = footerContent

		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.Padding = UDim.new(0, copyable and 4 or 0)
		layout.Parent = holder

		local label = Instance.new("TextLabel")
		label.Name = "Text"
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.fromOffset(0, 18)
		label.BackgroundTransparency = 1
		label.FontFace = Font.new(assets.interFont, copyable and Enum.FontWeight.Medium or Enum.FontWeight.Regular)
		label.Text = text
		label.TextColor3 = copyable and Color3.fromRGB(88, 166, 255) or Color3.fromRGB(205, 208, 216)
		label.TextSize = 10
		label.TextTransparency = copyable and 0.02 or math.clamp(tonumber(Settings.FooterTextTransparency) or 0.22, 0, 1)
		label.ZIndex = 92
		label.Parent = holder

		local copyIcon
		if copyable then
			copyIcon = Instance.new("ImageLabel")
			copyIcon.Name = "CopyIcon"
			copyIcon.Size = UDim2.fromOffset(11, 11)
			copyIcon.BackgroundTransparency = 1
			copyIcon.ZIndex = 92
			copyIcon.Parent = holder
			MacLib:ApplyIcon(copyIcon, "copy", Color3.fromRGB(88, 166, 255))
			holder.MouseEnter:Connect(function()
				label.TextColor3 = Color3.fromRGB(130, 190, 255)
				copyIcon.ImageColor3 = Color3.fromRGB(130, 190, 255)
			end)
			holder.MouseLeave:Connect(function()
				label.TextColor3 = Color3.fromRGB(88, 166, 255)
				copyIcon.ImageColor3 = Color3.fromRGB(88, 166, 255)
			end)
			holder.MouseButton1Click:Connect(function()
				local clipboard = clipboardFunction()
				local ok = clipboard and pcall(clipboard, copyValue)
				if ok then
					label.Text = "Copied"
					MacLib:ApplyIcon(copyIcon, "check", Color3.fromRGB(98, 218, 150))
					task.delay(1.1, function()
						if label.Parent then
							label.Text = text
							MacLib:ApplyIcon(copyIcon, "copy", Color3.fromRGB(88, 166, 255))
						end
					end)
				end
			end)
			attachTooltip(holder, "Click to copy")
		end
		return holder
	end

	local function ensureFooter()
		if footerFrame then return footerFrame end
		footerFrame = Instance.new("Frame")
		footerFrame.Name = "Footer"
		footerFrame.AnchorPoint = Vector2.new(0.5, 1)
		footerFrame.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
		footerFrame.BackgroundTransparency = math.clamp(tonumber(Settings.FooterTransparency) or 0.62, 0, 1)
		footerFrame.BorderSizePixel = 0
		footerFrame.Position = UDim2.fromScale(0.5, 1)
		footerFrame.Size = UDim2.new(1, 0, 0, 23)
		footerFrame.ZIndex = 90
		footerFrame.Parent = base
		local footerCorner = Instance.new("UICorner")
		footerCorner.CornerRadius = UDim.new(0, 4)
		footerCorner.Parent = footerFrame
		local footerStroke = Instance.new("UIStroke")
		footerStroke.Color = Color3.fromRGB(255, 255, 255)
		footerStroke.Transparency = math.clamp(tonumber(Settings.FooterStrokeTransparency) or 0.92, 0, 1)
		footerStroke.Parent = footerFrame
		footerContent = Instance.new("Frame")
		footerContent.Name = "Content"
		footerContent.AnchorPoint = Vector2.new(0.5, 0.5)
		footerContent.Position = UDim2.fromScale(0.5, 0.5)
		footerContent.Size = UDim2.new(1, -24, 1, 0)
		footerContent.BackgroundTransparency = 1
		footerContent.ClipsDescendants = true
		footerContent.ZIndex = 91
		footerContent.Parent = footerFrame
		local footerLayout = Instance.new("UIListLayout")
		footerLayout.FillDirection = Enum.FillDirection.Horizontal
		footerLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		footerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		footerLayout.Padding = UDim.new(0, 6)
		footerLayout.Parent = footerContent
		return footerFrame
	end

	function WindowFunctions:SetFooter(Value)
		ensureFooter()
		footerValue = Value
		clearFooterContent()
		local values = type(Value) == "table" and Value or { Value }
		local hasText = false
		for _, segment in ipairs(values) do
			local segmentText = type(segment) == "table" and (segment.Text or segment.Title or segment.Value) or segment
			if tostring(segmentText or "") ~= "" then
				hasText = true
				makeFooterSegment(segment)
			end
		end
		footerFrame.Visible = hasText
		return footerFrame
	end

	function WindowFunctions:SetCompact(State)
		WindowFunctions.Compact = State == true
		return WindowFunctions.Compact
	end

	if Settings.BackgroundImage and Settings.BackgroundImage ~= "" then
		WindowFunctions:SetBackgroundImage(Settings.BackgroundImage)
	end
	if Settings.Footer then WindowFunctions:SetFooter(Settings.Footer) end
	if MacLib.__DPIScale then WindowFunctions:SetDPIScale(MacLib.__DPIScale) end

	-- Built-in quick settings opened from the globe icon.
	if Settings.NativeSettings ~= false then
		WindowFunctions:GlobalSetting({
			Name = "Anonymous",
			Default = WindowFunctions:GetAnonymous(),
			Callback = function(state) WindowFunctions:SetAnonymous(state) end,
		})
		WindowFunctions:GlobalSetting({
			Name = "Window Animation",
			Default = WindowFunctions:GetAnimationsEnabled(),
			Callback = function(state) WindowFunctions:SetAnimationsEnabled(state) end,
		})
		WindowFunctions:GlobalSetting({
			Name = "Confirm Close",
			Default = WindowFunctions:GetConfirmClose(),
			Callback = function(state) WindowFunctions:SetConfirmClose(state) end,
		})
		WindowFunctions:GlobalSetting({
			Name = "Notifications",
			Default = WindowFunctions:GetNotificationsState(),
			Callback = function(state) WindowFunctions:SetNotificationsState(state) end,
		})
		WindowFunctions:GlobalSetting({
			Name = "Acrylic Blur",
			Default = WindowFunctions:GetAcrylicBlurState(),
			Callback = function(state) WindowFunctions:SetAcrylicBlurState(state) end,
		})
		WindowFunctions:GlobalSetting({
			Name = "Window Transparency",
			Default = WindowFunctions:GetWindowTransparencyEnabled(),
			Callback = function(state) WindowFunctions:SetWindowTransparencyEnabled(state) end,
		})
		WindowFunctions:GlobalSetting({
			Name = "Resizable",
			Default = WindowFunctions:GetResizable(),
			Callback = function(state) WindowFunctions:SetResizable(state) end,
		})
		WindowFunctions:GlobalSetting({
			Name = "User Information",
			Default = WindowFunctions:GetUserInfoState(),
			Callback = function(state) WindowFunctions:SetUserInfoState(state) end,
		})
		if backgroundImage and backgroundImage.Image ~= "" then
			WindowFunctions:GlobalSetting({
				Name = "Background Image",
				Default = WindowFunctions:GetBackgroundImageEnabled(),
				Callback = function(state) WindowFunctions:SetBackgroundImageEnabled(state) end,
			})
		end
		if WindowFunctions.EditOpenButton and openButtonContainer then
			WindowFunctions:GlobalSetting({
				Name = "Open Button",
				Default = openButtonEnabled,
				Callback = function(state) WindowFunctions:EditOpenButton({ Enabled = state }) end,
			})
		end
	end

	-- Window lock overlay. This mirrors the simple WindUI-style lock while
	-- allowing scripts to replace the generic "Locked" text (for example,
	-- Window:Lock({ Title = "Premium Only" })).
	local lockOverlay
	local lockTitle
	local lockDescription
	local lockIcon

	local function ensureLockOverlay()
		if lockOverlay then return lockOverlay end

		lockOverlay = Instance.new("TextButton")
		lockOverlay.Name = "WindowLock"
		lockOverlay.Size = UDim2.fromScale(1, 1)
		lockOverlay.BackgroundColor3 = Color3.fromRGB(7, 8, 11)
		lockOverlay.BackgroundTransparency = 0.14
		lockOverlay.BorderSizePixel = 0
		lockOverlay.AutoButtonColor = false
		lockOverlay.Text = ""
		lockOverlay.Active = true
		lockOverlay.Modal = true
		lockOverlay.Visible = false
		lockOverlay.ZIndex = 900
		lockOverlay.Parent = base

		local card = Instance.new("Frame")
		card.Name = "Card"
		card.AnchorPoint = Vector2.new(0.5, 0.5)
		card.Position = UDim2.fromScale(0.5, 0.5)
		card.Size = UDim2.fromOffset(280, 132)
		card.BackgroundColor3 = Color3.fromRGB(22, 23, 28)
		card.BackgroundTransparency = 0.04
		card.BorderSizePixel = 0
		card.ZIndex = 901
		card.Parent = lockOverlay

		local cardCorner = Instance.new("UICorner")
		cardCorner.CornerRadius = UDim.new(0, 10)
		cardCorner.Parent = card

		local cardStroke = Instance.new("UIStroke")
		cardStroke.Color = Color3.fromRGB(255, 255, 255)
		cardStroke.Transparency = 0.84
		cardStroke.Thickness = 1
		cardStroke.Parent = card

		lockIcon = Instance.new("ImageLabel")
		lockIcon.Name = "Icon"
		lockIcon.AnchorPoint = Vector2.new(0.5, 0)
		lockIcon.Position = UDim2.new(0.5, 0, 0, 18)
		lockIcon.Size = UDim2.fromOffset(24, 24)
		lockIcon.BackgroundTransparency = 1
		lockIcon.ImageColor3 = Color3.fromRGB(238, 240, 245)
		lockIcon.ZIndex = 902
		lockIcon.Parent = card
		MacLib:ApplyIcon(lockIcon, "lock-keyhole", lockIcon.ImageColor3)

		lockTitle = Instance.new("TextLabel")
		lockTitle.Name = "Title"
		lockTitle.Position = UDim2.new(0, 16, 0, 50)
		lockTitle.Size = UDim2.new(1, -32, 0, 24)
		lockTitle.BackgroundTransparency = 1
		lockTitle.Font = Enum.Font.GothamSemibold
		lockTitle.Text = "Locked"
		lockTitle.TextColor3 = Color3.fromRGB(245, 246, 249)
		lockTitle.TextSize = 16
		lockTitle.TextWrapped = true
		lockTitle.ZIndex = 902
		lockTitle.Parent = card

		lockDescription = Instance.new("TextLabel")
		lockDescription.Name = "Description"
		lockDescription.Position = UDim2.new(0, 18, 0, 78)
		lockDescription.Size = UDim2.new(1, -36, 0, 36)
		lockDescription.BackgroundTransparency = 1
		lockDescription.Font = Enum.Font.Gotham
		lockDescription.Text = "This content is currently unavailable."
		lockDescription.TextColor3 = Color3.fromRGB(170, 174, 184)
		lockDescription.TextSize = 12
		lockDescription.TextWrapped = true
		lockDescription.ZIndex = 902
		lockDescription.Parent = card

		return lockOverlay
	end

	function WindowFunctions:Lock(options)
		if type(options) ~= "table" then options = { Title = options } end
		options = options or {}
		local overlay = ensureLockOverlay()
		lockTitle.Text = tostring(options.Title or options.Text or options.Name or "Locked")
		lockDescription.Text = tostring(options.Description or options.Content or "This content is currently unavailable.")
		MacLib:ApplyIcon(lockIcon, options.Icon or "lock-keyhole", options.IconColor or Color3.fromRGB(238, 240, 245))
		overlay.Visible = true
		return overlay
	end

	function WindowFunctions:Unlock()
		if lockOverlay then lockOverlay.Visible = false end
	end

	function WindowFunctions:SetLocked(locked, options)
		if locked then return self:Lock(options) end
		return self:Unlock()
	end

	function WindowFunctions:IsLocked()
		return lockOverlay ~= nil and lockOverlay.Visible == true
	end

	WindowFunctions.LockWindow = WindowFunctions.Lock
	WindowFunctions.UnlockWindow = WindowFunctions.Unlock

	macLib.Enabled = false
	
	local assetList = {}
	for _, assetId in pairs(assets) do
		table.insert(assetList, assetId)
	end
	
	ContentProvider:PreloadAsync(assetList)
	macLib.Enabled = true
	windowState = true
	if openButtonContainer then openButtonContainer.Visible = false end
	playWindowOpen()

	return WindowFunctions
end

function MacLib:Demo()
	local Window = MacLib:Window({
		Title = "MacLib Demo",
		Subtitle = "This is a subtitle.",
		Size = UDim2.fromOffset(868, 650),
		DragStyle = 1,
		DisabledWindowControls = {},
		ShowUserInfo = true,
		Anonymous = true,
		AnonymousName = "Anonymous User",
		AutoSelect = true,
		Keybind = Enum.KeyCode.RightControl,
		AcrylicBlur = true,
		Tags = {
			{ Title = "PREMIUM", Icon = "crown", Color = Color3.fromRGB(245, 186, 73) },
			{ Title = "BETA", Icon = "flask-conical", Color = Color3.fromRGB(109, 141, 255) },
			{ Title = "SECURE", Icon = "shield-check", Color = Color3.fromRGB(72, 205, 133) },
		},
		OpenButton = {
			Enabled = true,
			Color = Color3.fromRGB(225, 227, 232),
			Size = UDim2.fromOffset(118, 34),
			Draggable = true,
			Bobbing = true,
			BounceHeight = 3,
			Pulse = true,
			DynamicColor = false,
			UpdateRate = 0.8,
		},
	})

	local globalSettings = {
		UIBlurToggle = Window:GlobalSetting({
			Name = "UI Blur",
			Default = Window:GetAcrylicBlurState(),
			Callback = function(bool)
				Window:SetAcrylicBlurState(bool)
				Window:Notify({
					Title = "MacLib Demo",
					Description = (bool and "Enabled" or "Disabled") .. " UI Blur",
					Lifetime = 5
				})
			end,
		}),
		NotificationToggler = Window:GlobalSetting({
			Name = "Notifications",
			Default = Window:GetNotificationsState(),
			Callback = function(bool)
				Window:SetNotificationsState(bool)
				Window:Notify({
					Title = "MacLib Demo",
					Description = (bool and "Enabled" or "Disabled") .. " Notifications",
					Lifetime = 5
				})
			end,
		}),
		ShowUserInfo = Window:GlobalSetting({
			Name = "Show User Info",
			Default = Window:GetUserInfoState(),
			Callback = function(bool)
				Window:SetUserInfoState(bool)
				Window:Notify({
					Title = "MacLib Demo",
					Description = (bool and "Showing" or "Redacted") .. " User Info",
					Lifetime = 5
				})
			end,
		})
	}
	
	local tabGroups = {
		TabGroup1 = Window:TabGroup()
	}

	local tabs = {
		Main = tabGroups.TabGroup1:Tab({ Name = "Named Icon", Icon = "sparkles" }),
		AssetIcon = tabGroups.TabGroup1:Tab({ Name = "Asset Icon", Image = "rbxassetid://18821914323" }),
	}
	
	local sections = {
		MainSection1 = tabs.Main:Section({ Side = "Left" }),
		AssetIconSection = tabs.AssetIcon:Section({ Side = "Left" }),
	}

	sections.MainSection1:Header({
		Name = "Modern Components",
		Icon = "layout-dashboard"
	})

	sections.MainSection1:Status({
		Title = "Service Status",
		Description = "All systems are ready",
		Status = "ONLINE",
		Icon = "circle-check",
	})

	sections.MainSection1:ProgressBar({
		Title = "Loading Assets",
		Value = 72,
		Max = 100,
	})

	sections.MainSection1:ButtonRow({
		Buttons = {
			{ Title = "Refresh", Icon = "refresh-cw", Callback = function() print("Refresh") end },
			{ Title = "Share", Icon = "share-2", Callback = function() print("Share") end },
			{ Title = "Settings", Icon = "settings", Callback = function() print("Settings") end },
		}
	})

	sections.MainSection1:Code({
		Language = "Luau",
		Code = [=[-- Named Lucide icon
TabGroup:Tab({ Name = "Home", Icon = "house" })

-- Direct Roblox asset (Icon or legacy Image both work)
TabGroup:Tab({ Name = "Custom", Icon = "rbxassetid://18821914323" })]=],
	})

	sections.MainSection1:AddDiscordBox("MacLibDiscord", {
		Title = "MacLib Community",
		Description = "News, support and updates",
		Invite = "https://discord.gg/n4DbXTyNPj",
		Icon = "messages-square",
		ButtonText = "Copy Discord Invite",
	})

	sections.AssetIconSection:Header({
		Name = "Direct Asset Test",
		Icon = "rbxassetid://18821914323",
	})

	sections.AssetIconSection:Paragraph({
		Header = "Compatibility",
		Body = "This tab, header and button use a direct rbxassetid while the first tab uses Lucide icon names.",
	})

	sections.AssetIconSection:Button({
		Name = "Asset Icon Button",
		Icon = "rbxassetid://18821914323",
		Callback = function()
			Window:Notify({
				Title = "Asset icon works",
				Description = "MacLib accepts both named icons and rbxassetid values.",
				Lifetime = 4,
			})
		end,
	})

	sections.MainSection1:Button({
		Name = "Button",
		Callback = function()
			Window:Dialog({
				Title = "MacLib Demo",
				Description = "Lorem ipsum odor amet, consectetuer adipiscing elit. Eros vestibulum aliquet mattis, ex platea nunc.",
				Buttons = {
					{
						Name = "Confirm",
						Callback = function()
							print("Confirmed!")
						end,
					},
					{
						Name = "Cancel"
					}
				}
			})
		end,
	})

	sections.MainSection1:Input({
		Name = "Input",
		Placeholder = "Input",
		AcceptedCharacters = "All",
		Callback = function(input)
			Window:Notify({
				Title = "MacLib Demo",
				Description = "Successfully set input to " .. input
			})
		end,
		onChanged = function(input)
			print("Input is now ".. input)
		end,
	})

	sections.MainSection1:Slider({
		Name = "Slider",
		Default = 50,
		Minimum = 0,
		Maximum = 100,
		DisplayMethod = "Percent",
		Callback = function(Value)
			print("Changed to ".. Value)
		end,
	})

	sections.MainSection1:Toggle({
		Name = "Toggle",
		Default = false,
		Callback = function(value)
			Window:Notify({
				Title = "MacLib Demo",
				Description = (value and "Enabled " or "Disabled ") .. "Toggle"
			})
		end,
	})

	sections.MainSection1:Keybind({
		Name = "Keybind",
		Callback = function(binded)
			Window:Notify({
				Title = "Demo Window",
				Description = "Pressed keybind - "..tostring(binded.Name),
				Lifetime = 3
			})
		end,
		onBinded = function(bind)
			Window:Notify({
				Title = "Demo Window",
				Description = "Successfully Binded Keybind to - "..tostring(bind.Name),
				Lifetime = 3
			})
		end,
	})

	sections.MainSection1:Colorpicker({
		Name = "Colorpicker",
		Default = Color3.fromRGB(0, 255, 255),
		Callback = function(color)
			print("Color: ", color)
		end,
	})

	local alphaColorPicker = sections.MainSection1:Colorpicker({
		Name = "Transparency Colorpicker",
		Default = Color3.fromRGB(255,0,0),
		Alpha = 0,
		Callback = function(color, alpha)
			print("Color: ", color, " Alpha: ", alpha)
		end,
	})
	
	local rainbowActive
	local rainbowConnection
	local hue = 0

	sections.MainSection1:Toggle({
		Name = "Rainbow",
		Default = false,
		Callback = function(value)
			rainbowActive = value
			if rainbowActive then
				rainbowConnection = game:GetService("RunService").RenderStepped:Connect(function(deltaTime)
					hue = (hue + deltaTime * 0.1) % 1
					local newColor = Color3.fromHSV(hue, 1, 1)
					alphaColorPicker:SetColor(newColor)
				end)
			else
				if rainbowConnection then
					rainbowConnection:Disconnect()
					rainbowConnection = nil
				end
			end
		end,
	})
	
	local optionTable = {}
	
	for i = 1,10 do
		local formatted = "Option ".. tostring(i)
		table.insert(optionTable, formatted)
	end

	local Dropdown = sections.MainSection1:Dropdown({
		Name = "Dropdown",
		Multi = false,
		Required = true,
		Options = optionTable,
		Default = 1,
		Callback = function(Value)
			print("Dropdown changed: ".. Value)
		end,
	})

	local MultiDropdown = sections.MainSection1:Dropdown({
		Name = "Multi Dropdown",
		Search = true,
		Multi = true,
		Required = false,
		Options = optionTable,
		Default = {"Option 1", "Option 3"},
		Callback = function(Value)
			local Values = {}
			for Value, State in next, Value do
				table.insert(Values, Value)
			end
			print("Mutlidropdown changed:", table.concat(Values, ", "))
		end,
	})

	sections.MainSection1:Button({
		Name = "Update Selection",
		Callback = function()
			Dropdown:UpdateSelection(4)
			MultiDropdown:UpdateSelection({"Option 2", "Option 5"})
		end,
	})

	sections.MainSection1:Divider()

	sections.MainSection1:Header({
		Text = "Header #2"
	})

	sections.MainSection1:Paragraph({
		Header = "Paragraph",
		Body = "Paragraph body. Lorem ipsum odor amet, consectetuer adipiscing elit. Morbi tempus netus aliquet per velit est gravida."
	})

	sections.MainSection1:Label({
		Text = "Label. Lorem ipsum odor amet, consectetuer adipiscing elit."
	})

	sections.MainSection1:SubLabel({
		Text = "Sub-Label. Lorem ipsum odor amet, consectetuer adipiscing elit."
	})
	
	Window.onUnloaded(function()
		print("Unloaded!")
	end)

	tabs.Main:Select()
end

--// WindUI + Fluent compatibility layer
-- Drop-in goal:
--   local Library = loadstring(game:HttpGet(".../maclib.lua"))()
--   local Window = Library:CreateWindow({...}) -- WindUI/Fluent style
--   local Tab = Window:Tab({...}) or Window:AddTab({...})
--   local Section = Tab:Section({...}) or Tab:AddSection({...})
-- Existing native MacLib calls still work.
do
	MacLib.Options = MacLib.Options or {}
	MacLib.Flags = MacLib.Flags or MacLib.Options

	local function first(...)
		for i = 1, select("#", ...) do
			local value = select(i, ...)
			if value ~= nil then
				return value
			end
		end
		return nil
	end

	local function toName(opts, fallback)
		opts = opts or {}
		return tostring(first(opts.Name, opts.Title, opts.Text, opts.Label, fallback or "Item"))
	end

	local function toDescription(opts)
		opts = opts or {}
		return tostring(first(opts.Description, opts.Desc, opts.Body, opts.Content, ""))
	end

	local function toCallback(opts)
		opts = opts or {}
		return first(opts.Callback, opts.callback, opts.OnChanged, opts.onChanged, opts.OnChange, opts.onChange)
	end

	local function normalizeOptions(options)
		local output = {}
		if type(options) ~= "table" then
			return output
		end
		for _, option in ipairs(options) do
			if type(option) == "table" then
				table.insert(output, tostring(first(option.Value, option.Name, option.Title, option.Text, option[1], "")))
			else
				table.insert(output, tostring(option))
			end
		end
		return output
	end

	local function normalizeDefault(default, options, multi)
		if multi then
			return type(default) == "table" and default or {}
		end
		if type(default) == "table" then
			default = first(default.Value, default.Name, default.Title, default.Text, default[1])
		end
		if type(default) == "string" and type(options) == "table" then
			for i, option in ipairs(options) do
				if option == default then
					return i
				end
			end
		end
		return default
	end

	local function hasEntries(tbl)
		return type(tbl) == "table" and next(tbl) ~= nil
	end

	local function mergeIdOptions(idOrOptions, options)
		if type(idOrOptions) == "table" then
			return first(idOrOptions.Id, idOrOptions.Flag), idOrOptions
		end
		options = options or {}
		if type(idOrOptions) == "string" then
			if hasEntries(options) then
				options.Id = first(options.Id, options.Flag, idOrOptions)
				options.Title = first(options.Title, options.Name, options.Text, idOrOptions)
			else
				options.Title = first(options.Title, options.Name, idOrOptions)
			end
		end
		return first(options.Id, options.Flag), options
	end

	local function registerOption(id, control)
		if id and type(control) == "table" then
			MacLib.Options = MacLib.Options or {}
			control.Id = id
			MacLib.Options[id] = control
		end
		return control
	end

	local function callbackProxy(userCallback, controlRef)
		return function(value)
			local control = controlRef and controlRef()
			if type(control) == "table" then
				control.Value = value
				if control.Disabled or control.Locked or control.StateEnabled == false then return end
			end
			if userCallback then
				userCallback(value)
			end
			if type(control) == "table" and control.Changed then
				control.Changed(value)
			end
		end
	end

	local function patchControl(control, kind)
		if type(control) ~= "table" or control.__MacCompatPatched then
			return control
		end
		control.__MacCompatPatched = true
		control.Type = control.Type or kind

		local function currentValue(self)
			if self.Value ~= nil then return self.Value end
			if self.State ~= nil then return self.State end
			if self.Text ~= nil then return self.Text end
			if self.GetState then return self:GetState() end
			if self.GetValue then return self:GetValue() end
			if self.GetInput then return self:GetInput() end
			return nil
		end

		control.OnChanged = control.OnChanged or function(self, callback)
			self.Changed = callback
			if callback then
				task.spawn(callback, currentValue(self))
			end
			return self
		end
		control._MacCompatFireChanged = control._MacCompatFireChanged or function(self, value)
			self.Value = value
			if self.Changed then
				task.spawn(self.Changed, value)
			end
		end
		control.Destroy = control.Destroy or function(self)
			if self.SetVisibility then
				self:SetVisibility(false)
			end
			if self.Id and MacLib.Options then
				MacLib.Options[self.Id] = nil
			end
		end
		control.SetDisabled = control.SetDisabled or function(self, state)
			self.Disabled = state == true
			return self
		end
		control.SetLocked = control.SetLocked or function(self, state)
			self.Locked = state == true
			return self
		end
		control.SetStateEnabled = control.SetStateEnabled or function(self, state)
			self.StateEnabled = state ~= false
			return self
		end
		control.IsDisabled = control.IsDisabled or function(self)
			return self.Disabled == true or self.Locked == true or self.StateEnabled == false
		end

		if control.UpdateName then
			control.SetTitle = control.SetTitle or function(self, value) return self:UpdateName(value) end
			control.SetText = control.SetText or function(self, value) return self:UpdateName(value) end
		end
		if control.SetVisibility then
			control.SetVisible = control.SetVisible or function(self, value) return self:SetVisibility(value) end
			control.Visible = control.Visible or function(self, value) return self:SetVisibility(value) end
		end
		if control.UpdateState then
			control.Set = control.Set or function(self, value) self:UpdateState(value); self.Value = self.GetState and self:GetState() or value; return self end
			control.SetValue = control.SetValue or function(self, value) return self:Set(value) end
			control.SetState = control.SetState or function(self, value) return self:Set(value) end
		end
		if control.GetState then
			control.Get = control.Get or function(self) return self:GetState() end
			control.GetValue = control.GetValue or function(self) return self:GetState() end
		end
		if control.UpdateValue then
			control.Set = control.Set or function(self, value) self:UpdateValue(value); self.Value = self.GetValue and self:GetValue() or value; return self end
			control.SetValue = control.SetValue or function(self, value) return self:Set(value) end
		end
		if control.GetValue then
			control.Get = control.Get or function(self) return self:GetValue() end
		end
		if control.UpdateText then
			control.Set = control.Set or function(self, value) self:UpdateText(value); self.Value = self.GetInput and self:GetInput() or value; return self end
			control.SetValue = control.SetValue or function(self, value) return self:Set(value) end
			control.SetText = control.SetText or function(self, value) return self:Set(value) end
		end
		if control.GetInput then
			control.Get = control.Get or function(self) return self:GetInput() end
			control.GetValue = control.GetValue or function(self) return self:GetInput() end
		end
		if control.UpdateSelection then
			control.Set = control.Set or function(self, value) self:UpdateSelection(value); self.Value = value; return self end
			control.SetValue = control.SetValue or function(self, value) return self:Set(value) end
			control.Select = control.Select or function(self, value) return self:Set(value) end
			control.SetValues = control.SetValues or function(self, values)
				if self.ClearOptions then self:ClearOptions() end
				if self.InsertOptions then self:InsertOptions(normalizeOptions(values)) end
				return self
			end
		end
		if control.UpdateHeader then
			control.SetTitle = control.SetTitle or function(self, value) return self:UpdateHeader(value) end
			control.SetText = control.SetText or function(self, value) return self:UpdateHeader(value) end
		end
		if control.UpdateBody then
			control.SetDesc = control.SetDesc or function(self, value) return self:UpdateBody(value) end
			control.SetDescription = control.SetDescription or function(self, value) return self:UpdateBody(value) end
			control.SetBody = control.SetBody or function(self, value) return self:UpdateBody(value) end
		end
		return control
	end

	local function finalizeControl(id, control, opts)
		control = registerOption(id, control)
		if type(control) ~= "table" then return control end
		opts = opts or {}
		control.Disabled = opts.Disabled == true
		control.Locked = opts.Locked == true
		control.StateEnabled = opts.Enabled ~= false
		if opts.Visible == false then
			if control.SetVisible then control:SetVisible(false)
			elseif control.SetVisibility then control:SetVisibility(false) end
		end
		return control
	end

	local function patchSection(section)
		if type(section) ~= "table" or section.__MacCompatSection then
			return section
		end
		section.__MacCompatSection = true

		local nativeButton = section.Button
		function section:Button(opts)
			opts = opts or {}
			local id = first(opts.Id, opts.Flag)
			local control
			local userCallback = toCallback(opts)
			control = patchControl(nativeButton(self, {
				Name = toName(opts, "Button"),
				Icon = opts.Icon,
				IconColor = opts.IconColor,
				Tooltip = opts.Tooltip,
				Callback = function(...)
					if control and control:IsDisabled() then return end
					if userCallback then return userCallback(...) end
				end,
			}), "Button")
			return finalizeControl(id, control, opts)
		end
		section.AddButton = section.AddButton or function(self, title, opts)
			if type(title) == "table" and type(opts) == "function" and toCallback(title) == nil then title.Callback = opts end
			local _, merged = mergeIdOptions(title, opts)
			opts = merged
			return self:Button(opts)
		end

		local nativeToggle = section.Toggle
		function section:Toggle(opts)
			opts = opts or {}
			local id = first(opts.Id, opts.Flag)
			local control
			local userCallback = toCallback(opts)
			control = patchControl(nativeToggle(self, {
				Name = toName(opts, "Toggle"),
				Default = first(opts.Default, opts.Value, false),
				Tooltip = opts.Tooltip,
				Submenu = opts.Submenu,
				SideMenu = opts.SideMenu,
				Callback = callbackProxy(userCallback, function() return control end),
			}), "Toggle")
			control.Value = control.GetState and control:GetState() or first(opts.Default, opts.Value, false)
			return finalizeControl(id, control, opts)
		end
		section.AddToggle = section.AddToggle or function(self, title, opts)
			local _, merged = mergeIdOptions(title, opts)
			opts = merged
			return self:Toggle(opts)
		end

		local nativeSlider = section.Slider
		function section:Slider(opts)
			opts = opts or {}
			local id = first(opts.Id, opts.Flag)
			local value = opts.Value
			local min = first(opts.Minimum, opts.Min, opts.MinValue, type(value) == "table" and value.Min, 0)
			local max = first(opts.Maximum, opts.Max, opts.MaxValue, type(value) == "table" and value.Max, 100)
			local default = first(opts.Default, type(value) == "table" and value.Default, opts.CurrentValue, min)
			local control
			local userCallback = toCallback(opts)
			control = patchControl(nativeSlider(self, {
				Name = toName(opts, "Slider"),
				Minimum = tonumber(min) or 0,
				Maximum = tonumber(max) or 100,
				Default = tonumber(default) or tonumber(min) or 0,
				DisplayMethod = opts.DisplayMethod or "Value",
				Tooltip = opts.Tooltip,
				Callback = callbackProxy(userCallback, function() return control end),
			}), "Slider")
			control.Value = control.GetValue and control:GetValue() or tonumber(default) or tonumber(min) or 0
			return finalizeControl(id, control, opts)
		end
		section.AddSlider = section.AddSlider or function(self, title, opts)
			local _, merged = mergeIdOptions(title, opts)
			opts = merged
			return self:Slider(opts)
		end

		local nativeInput = section.Input
		function section:Input(opts)
			opts = opts or {}
			local id = first(opts.Id, opts.Flag)
			local control
			local callback = toCallback(opts)
			control = patchControl(nativeInput(self, {
				Name = toName(opts, "Input"),
				Default = tostring(first(opts.Default, opts.Value, opts.Text, "")),
				Placeholder = tostring(first(opts.Placeholder, opts.PlaceholderText, "")),
				AcceptedCharacters = opts.AcceptedCharacters,
				Tooltip = opts.Tooltip,
				Callback = callbackProxy(callback, function() return control end),
				onChanged = callbackProxy(callback, function() return control end),
			}), "Input")
			control.Value = control.GetInput and control:GetInput() or tostring(first(opts.Default, opts.Value, opts.Text, ""))
			return finalizeControl(id, control, opts)
		end
		section.AddInput = section.AddInput or function(self, title, opts)
			local _, merged = mergeIdOptions(title, opts)
			opts = merged
			return self:Input(opts)
		end

		local nativeDropdown = section.Dropdown
		function section:Dropdown(opts)
			opts = opts or {}
			local id = first(opts.Id, opts.Flag)
			local options = normalizeOptions(first(opts.Options, opts.Values, opts.List, {}))
			local multi = first(opts.Multi, opts.MultiSelect, false) == true
			local control
			local userCallback = toCallback(opts)
			control = patchControl(nativeDropdown(self, {
				Name = toName(opts, "Dropdown"),
				Options = options,
				OptionIcons = first(opts.OptionIcons, opts.Icons),
				OptionIconColor = opts.OptionIconColor,
				Multi = multi,
				-- Every dropdown is searchable by default. This keeps large NPC,
				-- island, quest, fish, and item lists practical on PC and mobile.
				Search = true,
				Required = opts.Required ~= false,
				Default = normalizeDefault(first(opts.Default, opts.Value, opts.CurrentOption), options, multi),
				Tooltip = opts.Tooltip,
				Callback = callbackProxy(userCallback, function() return control end),
			}), "Dropdown")
			control.Options = options
			control.Value = control.Value or first(opts.Default, opts.Value, opts.CurrentOption)
			local rawSet = control.Set
			function control:Set(value)
				if not multi and type(value) == "string" then
					for i, option in ipairs(self.Options or {}) do
						if option == value then
							rawSet(self, i)
							self.Value = value
							return self
						end
					end
				end
				rawSet(self, value)
				self.Value = value
				return self
			end
			control.SetValue = function(self, value) return self:Set(value) end
			function control:SetValues(values)
				local normalized = normalizeOptions(values)
				self.Options = normalized
				if self.ClearOptions then self:ClearOptions() end
				if self.InsertOptions then self:InsertOptions(normalized) end
				return self
			end
			return finalizeControl(id, control, opts)
		end
		section.AddDropdown = section.AddDropdown or function(self, title, opts)
			local _, merged = mergeIdOptions(title, opts)
			opts = merged
			return self:Dropdown(opts)
		end

		local nativeColorpicker = section.Colorpicker
		function section:Colorpicker(opts)
			opts = opts or {}
			local id = first(opts.Id, opts.Flag)
			local defaultColor = first(opts.Default, opts.Value, opts.Color, Color3.fromRGB(255, 255, 255))
			if typeof(defaultColor) ~= "Color3" then
				defaultColor = Color3.fromRGB(255, 255, 255)
			end
			local control
			local userCallback = toCallback(opts)
			control = patchControl(nativeColorpicker(self, {
				Name = toName(opts, "Colorpicker"),
				Default = defaultColor,
				Alpha = first(opts.Alpha, opts.Transparency),
				Tooltip = opts.Tooltip,
				Callback = function(color, alpha)
					if control then
						control.Value = color
						control.Color = color
						control.Alpha = alpha
						if control.Changed then task.spawn(control.Changed, color, alpha) end
					end
					if userCallback then return userCallback(color, alpha) end
				end,
			}), "Colorpicker")
			control.Value = control.Color or defaultColor
			control.SetValue = control.SetValue or function(self, color)
				self:SetColor(color)
				self.Value = color
				self.Color = color
				return self
			end
			control.GetValue = control.GetValue or function(self) return self.Color end
			return finalizeControl(id, control, opts)
		end
		section.AddColorpicker = section.AddColorpicker or function(self, title, opts)
			local _, merged = mergeIdOptions(title, opts)
			return self:Colorpicker(merged)
		end
		section.AddColorPicker = section.AddColorPicker or section.AddColorpicker

		local nativeParagraph = section.Paragraph
		function section:Paragraph(opts)
			opts = opts or {}
			local id = first(opts.Id, opts.Flag)
			return finalizeControl(id, patchControl(nativeParagraph(self, {
				Header = toName(opts, "Paragraph"),
				Body = toDescription(opts),
				Tooltip = opts.Tooltip,
			}), "Paragraph"), opts)
		end
		section.AddParagraph = section.AddParagraph or function(self, title, opts)
			local _, merged = mergeIdOptions(title, opts)
			opts = merged
			return self:Paragraph(opts)
		end

		local nativeHeader = section.Header
		section.AddSectionHeader = section.AddSectionHeader or function(self, opts)
			opts = opts or {}
			return patchControl(nativeHeader(self, {
				Text = toName(opts, "Header"),
				Icon = opts.Icon,
				IconColor = opts.IconColor,
			}), "Header")
		end
		section.AddProgressBar = section.AddProgressBar or function(self, opts) return self:ProgressBar(opts or {}) end
		section.AddStatus = section.AddStatus or function(self, opts) return self:Status(opts or {}) end
		section.AddOverview = section.AddOverview or function(self, opts) return self:Overview(opts or {}) end
		section.AddItemGrid = section.AddItemGrid or function(self, opts) return self:ItemGrid(opts or {}) end
		section.AddFeatureStatus = section.AddFeatureStatus or function(self, opts) return self:FeatureStatus(opts or {}) end
		section.AddButtonRow = section.AddButtonRow or function(self, opts) return self:ButtonRow(opts or {}) end
		section.AddSegmented = section.AddSegmented or function(self, idOrOpts, maybeOpts)
			local _, opts = mergeIdOptions(idOrOpts, maybeOpts)
			opts = opts or {}
			local values = opts.Values or opts.Options or {}
			local controller
			local buttons = {}
			for _, value in ipairs(values) do
				buttons[#buttons + 1] = {
					Title = tostring(value),
					Callback = function() if controller then controller:SetValue(value, true) end end,
				}
			end
			controller = self:ButtonRow({ Buttons = buttons })
			controller.Value = opts.Default or values[1]
			function controller:SetValue(value, fireCallback)
				if not table.find(values, value) then return end
				self.Value = value
				for index, button in ipairs(self.Buttons or {}) do
					local selected = values[index] == value
					button.BackgroundTransparency = selected and 0.72 or 0.94
					local stroke = button:FindFirstChildOfClass("UIStroke")
					if stroke then stroke.Transparency = selected and 0.46 or 0.88 end
					local label = button:FindFirstChildWhichIsA("TextLabel")
					if label then label.TextTransparency = selected and 0 or 0.32 end
				end
				if fireCallback ~= false and opts.Callback then task.spawn(opts.Callback, value) end
			end
			function controller:GetValue() return self.Value end
			controller:SetValue(controller.Value, false)
			return controller
		end
		section.Segmented = section.Segmented or section.AddSegmented
		section.AddCode = section.AddCode or function(self, opts) return self:Code(opts or {}) end
		section.AddDivider = section.AddDivider or function(self) return self:Divider() end
		section.AddSpacer = section.AddSpacer or function(self) return self:Spacer() end

		return section
	end

	local function patchTab(tab)
		if type(tab) ~= "table" or tab.__MacCompatTab then
			return tab
		end
		tab.__MacCompatTab = true
		local sideIndex = 0
		local nativeSection = tab.Section
		local defaultSection
		local function getDefaultSection(self)
			if not defaultSection then
				defaultSection = self:Section({ Title = "Main", Side = "Left" })
			end
			return defaultSection
		end
		function tab:Section(opts)
			opts = opts or {}
			sideIndex += 1
			local section = patchSection(nativeSection(self, {
				Side = opts.Side or opts.Position or ((sideIndex % 2 == 1) and "Left" or "Right"),
			}))
			local title = first(opts.Title, opts.Name, opts.Text)
			if title and section.Header then
				pcall(function()
					section:Header({
						Text = tostring(title),
						Icon = opts.Icon,
						IconColor = opts.IconColor,
					})
				end)
			end
			local desc = first(opts.Desc, opts.Description, opts.Body)
			if desc and section.SubLabel then
				pcall(function() section:SubLabel({ Text = tostring(desc) }) end)
			end
			return section
		end
		tab.AddSection = tab.AddSection or function(self, title, opts)
			if type(title) == "table" then opts = title else opts = opts or {}; opts.Title = opts.Title or title end
			return self:Section(opts)
		end
		tab.CreateSection = tab.CreateSection or tab.AddSection
		for _, method in ipairs({
			"Button", "Toggle", "Slider", "Input", "Dropdown", "Colorpicker", "Paragraph",
			"AddButton", "AddToggle", "AddSlider", "AddInput", "AddDropdown", "AddColorpicker", "AddColorPicker", "AddParagraph",
			"AddSegmented", "Segmented", "AddDivider", "AddSpacer", "AddMediaBox", "MediaBox"
		}) do
			if tab[method] == nil then
				tab[method] = function(self, ...)
					local section = getDefaultSection(self)
					return section[method](section, ...)
				end
			end
		end
		return tab
	end

	local function patchWindow(window)
		if type(window) ~= "table" or window.__MacCompatWindow then
			return window
		end
		window.__MacCompatWindow = true
		window.__MacCompatTabs = window.__MacCompatTabs or {}
		window.__MacCompatTabGroup = window.__MacCompatTabGroup or window:TabGroup()

		local nativeNotify = window.Notify
		function window:Notify(opts)
			opts = opts or {}
			local payload = {
				Title = tostring(first(opts.Title, opts.Name, "Notification")),
				Description = tostring(first(opts.Description, opts.Desc, opts.Content, opts.Text, "")),
				Lifetime = first(opts.Lifetime, opts.Duration, opts.Time, 5),
				Callback = toCallback(opts),
			}
			-- Several executors expose Instance creation only to deferred UI
			-- threads. Queue notifications instead of constructing them in the
			-- caller's Heartbeat/loadstring thread.
			task.defer(function()
				pcall(function() patchControl(nativeNotify(self, payload), "Notification") end)
			end)
		end

		local nativeDialog = window.Dialog
		if nativeDialog then
			function window:Dialog(opts)
				opts = opts or {}
				local buttons = {}
				for _, button in ipairs(opts.Buttons or {}) do
					table.insert(buttons, {
						Name = tostring(first(button.Name, button.Title, button.Text, "OK")),
						Title = tostring(first(button.Title, button.Text, button.Name, "OK")),
						Callback = toCallback(button),
					})
				end
				if #buttons == 0 then
					buttons = {{ Name = "OK", Title = "OK" }}
				end
				local payload = {
					Title = tostring(first(opts.Title, opts.Name, "Dialog")),
					Description = tostring(first(opts.Description, opts.Content, opts.Text, "")),
					Buttons = buttons,
				}
				task.defer(function() pcall(function() nativeDialog(self, payload) end) end)
			end
		end

		function window:Tab(opts)
			opts = opts or {}
			local tab = patchTab(self.__MacCompatTabGroup:Tab({
				Name = toName(opts, "Tab"),
				Image = first(opts.Image, opts.Icon),
			}))
			table.insert(self.__MacCompatTabs, tab)
			return tab
		end
		window.AddTab = window.AddTab or function(self, title, opts)
			if type(title) == "table" then opts = title else opts = opts or {}; opts.Title = opts.Title or title end
			return self:Tab(opts)
		end
		window.CreateTab = window.CreateTab or window.AddTab
		window.NavigationGroup = window.NavigationGroup or function(self, opts)
			return self.__MacCompatTabGroup:NavigationGroup(opts or {})
		end
		window.Section = window.Section or function(self, opts)
			opts = opts or {}
			local group = {
				Title = toName(opts, "Section"),
				Window = self,
			}
			function group:Tab(tabConfig)
				return self.Window:Tab(tabConfig)
			end
			function group:AddTab(tabConfig)
				return self:Tab(tabConfig)
			end
			function group:Open() self.Opened = true end
			function group:Close() self.Opened = false end
			return group
		end

		window.SelectTab = window.SelectTab or function(self, tabOrIndex)
			local tab = type(tabOrIndex) == "number" and self.__MacCompatTabs[tabOrIndex] or tabOrIndex
			if type(tab) == "table" and tab.Select then
				return tab:Select()
			end
		end
		window.SetCompact = window.SetCompact or function() end
		window.SetTheme = window.SetTheme or function(self, theme) self.__MacCompatTheme = theme end
		window.GetCurrentTheme = window.GetCurrentTheme or function(self) return self.__MacCompatTheme or "Dark" end
		window.GetThemes = window.GetThemes or function()
			return {"Dark", "Light", "Midnight", "Aqua", "Rose", "Emerald", "Purple", "Rainbow"}
		end
		window.Tag = window.Tag or function() end
		window.EditOpenButton = window.EditOpenButton or function() end
		window.SetFooter = window.SetFooter or function(self, value) self.__MacCompatFooter = value end
		window.SetBackground = window.SetBackground or function(self, value) self.__MacCompatBackground = value end
		window.SetBackgroundImage = window.SetBackgroundImage or window.SetBackground
		window.Destroy = window.Destroy or function(self) return self:Unload() end
		window.ToggleAcrylic = window.ToggleAcrylic or function(self, value) self.Acrylic = value end
		window.ToggleTransparency = window.ToggleTransparency or function(self, value) self.Transparent = value end
		window.OnClose = window.OnClose or function(self, callback) self.__MacCompatOnClose = callback end
		window.OnDestroy = window.OnDestroy or function(self, callback) self.__MacCompatOnDestroy = callback end
		return window
	end

	local nativeWindow = MacLib.Window
	function MacLib:Window(settings)
		if self ~= MacLib then
			settings = self
			self = MacLib
		end
		settings = settings or {}
		local window = nativeWindow(self, {
			Title = tostring(first(settings.Title, settings.Name, "MacLib")),
			Subtitle = tostring(first(settings.Subtitle, settings.SubTitle, settings.Author, settings.Description, "")),
			Author = settings.Author,
			Icon = settings.Icon,
			Sounds = settings.Sounds,
			OnLanguageChanged = settings.OnLanguageChanged,
			Size = settings.Size,
			Accent = settings.Accent,
			DragStyle = settings.DragStyle,
			ShowUserInfo = settings.ShowUserInfo,
			Anonymous = settings.Anonymous,
			AnonymousName = settings.AnonymousName,
			User = settings.User,
			AutoSelect = settings.AutoSelect,
			AcrylicBlur = first(settings.AcrylicBlur, settings.Acrylic, true),
			Transparent = settings.Transparent == true,
			BackgroundTransparency = settings.BackgroundTransparency,
			BackgroundColor = settings.BackgroundColor,
			Resizable = settings.Resizable,
			MinSize = settings.MinSize,
			MaxSize = settings.MaxSize,
			ConfirmClose = settings.ConfirmClose,
			Animations = settings.Animations,
			NativeSettings = settings.NativeSettings,
			DisabledWindowControls = settings.DisabledWindowControls,
			WindowControls = settings.WindowControls,
			Keybind = first(settings.Keybind, settings.ToggleKey, Enum.KeyCode.RightControl),
			Tags = settings.Tags,
			OpenButton = settings.OpenButton,
			BackgroundImage = first(settings.BackgroundImage, settings.Background),
			BackgroundImageTransparency = settings.BackgroundImageTransparency,
			BackgroundImageScaleType = settings.BackgroundImageScaleType,
			Footer = settings.Footer,
			FooterTransparency = settings.FooterTransparency,
			FooterStrokeTransparency = settings.FooterStrokeTransparency,
			FooterTextTransparency = settings.FooterTextTransparency,
		})
		self.__LastWindow = patchWindow(window)
		self.Window = self.__LastWindow
		self.UseAcrylic = settings.Acrylic or false
		self.Acrylic = settings.Acrylic or false
		self.Transparent = settings.Transparent or false
		if settings.Footer then self.__LastWindow:SetFooter(settings.Footer) end
		local requestedBackground = first(settings.BackgroundImage, settings.Background)
		if requestedBackground and requestedBackground ~= "" then self.__LastWindow:SetBackgroundImage(requestedBackground) end
		if settings.BackgroundImageTransparency ~= nil then self.__LastWindow:SetBackgroundImageTransparency(settings.BackgroundImageTransparency) end
		return self.__LastWindow
	end

	MacLib.CreateWindow = MacLib.CreateWindow or function(self, settings)
		if self ~= MacLib then
			settings = self
			self = MacLib
		end
		return self:Window(settings)
	end
	MacLib.MakeWindow = MacLib.MakeWindow or MacLib.CreateWindow
	MacLib.NewWindow = MacLib.NewWindow or MacLib.CreateWindow

	MacLib.Scheme = MacLib.Scheme or {
		BackgroundColor = Color3.fromRGB(15, 15, 17),
		MainColor = Color3.fromRGB(22, 23, 27),
		AccentColor = Color3.fromRGB(120, 150, 255),
		OutlineColor = Color3.fromRGB(52, 54, 61),
		FontColor = Color3.fromRGB(245, 245, 247),
		DarkColor = Color3.fromRGB(9, 9, 11),
		WhiteColor = Color3.fromRGB(255, 255, 255),
		BackgroundImage = "",
	}

	function MacLib:SetIconModule(Module)
		return self:SetIconProvider(Module)
	end

	function MacLib:SetDPIScale(Percent)
		self.__DPIScale = math.clamp(tonumber(Percent) or 100, 50, 200)
		if self.__LastWindow and self.__LastWindow.SetDPIScale then
			self.__LastWindow:SetDPIScale(self.__DPIScale)
		end
		return self.__DPIScale
	end

	function MacLib:UpdateColors()
		if self.__LastWindow and self.__LastWindow.SetAccent and self.Scheme.AccentColor then
			self.__LastWindow:SetAccent(self.Scheme.AccentColor)
		end
		return self.Scheme
	end

	function MacLib:Notify(opts)
		if self ~= MacLib then
			opts = self
			self = MacLib
		end
		if self.__LastWindow and self.__LastWindow.Notify then
			return self.__LastWindow:Notify(opts)
		end
		local window = self:CreateWindow({ Title = "Notification" })
		return window:Notify(opts)
	end

	MacLib.SetTheme = MacLib.SetTheme or function(self, theme)
		if self ~= MacLib then theme = self; self = MacLib end
		self.__MacCompatTheme = theme
	end
	MacLib.ToggleAcrylic = MacLib.ToggleAcrylic or function(self, value)
		if self ~= MacLib then value = self; self = MacLib end
		self.Acrylic = value
	end
	MacLib.ToggleTransparency = MacLib.ToggleTransparency or function(self, value)
		if self ~= MacLib then value = self; self = MacLib end
		self.Transparent = value
	end
	MacLib.Destroy = MacLib.Destroy or function(self)
		if self ~= MacLib then self = MacLib end
		if self.__LastWindow and self.__LastWindow.Destroy then
			return self.__LastWindow:Destroy()
		end
	end
	MacLib.GetThemes = MacLib.GetThemes or function()
		return {"Dark", "Light", "Midnight", "Aqua", "Rose", "Emerald", "Purple", "Rainbow"}
	end
	MacLib.GetCurrentTheme = MacLib.GetCurrentTheme or function(self)
		if self ~= MacLib then self = MacLib end
		return self.__MacCompatTheme or "Dark"
	end

	-- Full-screen, reusable startup sequence. It is intentionally independent
	-- from Window so a hub may finish its intro before constructing heavy tabs.
	function MacLib:CreateIntro(options)
		if self ~= MacLib then options=self; self=MacLib end
		options=options or {}
		local remember=tostring(options.RememberKey or "MacLib_Intro"):gsub("[^%w_%-]","")
		local rememberFile="MacLib/"..remember..".skip"
		if isfile and readfile then
			local ok,value=pcall(readfile,rememberFile)
			if ok and tostring(value)=="1" then return false end
		end
		local ok,result=pcall(function()
			local TS=game:GetService("TweenService")
			local UIS=game:GetService("UserInputService")
			local CoreGui=game:GetService("CoreGui")
			local parent=(gethui and gethui()) or CoreGui
			local accent=options.Accent or Color3.fromRGB(150,110,255)
			local duration=tonumber(options.Duration) or 3.4
			local done=false; local rememberChoice=false; local connections={}; local fade={}
			local function add(o) fade[#fade+1]=o; return o end

			local gui=Instance.new("ScreenGui")
			gui.Name="MacLibIntro"; gui.IgnoreGuiInset=true; gui.ResetOnSpawn=false; gui.DisplayOrder=1000000
			if syn and syn.protect_gui then pcall(syn.protect_gui,gui) end
			gui.Parent=parent
			local shade=Instance.new("Frame"); shade.BackgroundColor3=Color3.new(0,0,0); shade.BackgroundTransparency=1
			shade.BorderSizePixel=0; shade.Size=UDim2.fromScale(1,1); shade.Parent=gui
			TS:Create(shade,TweenInfo.new(.35),{BackgroundTransparency=.14}):Play()

			local center=Instance.new("Frame"); center.AnchorPoint=Vector2.new(.5,.5); center.Position=UDim2.fromScale(.5,.47)
			center.Size=UDim2.fromOffset(360,300); center.BackgroundTransparency=1; center.Parent=shade
			local scale=Instance.new("UIScale"); scale.Scale=.72; scale.Parent=center
			TS:Create(scale,TweenInfo.new(.65,Enum.EasingStyle.Quint,Enum.EasingDirection.Out),{Scale=1}):Play()

			local glow=add(Instance.new("ImageLabel")); glow.AnchorPoint=Vector2.new(.5,.5); glow.Position=UDim2.fromScale(.5,.39)
			glow.Size=UDim2.fromOffset(205,205); glow.BackgroundTransparency=1; glow.Image=tostring(options.Logo or "")
			glow.ImageColor3=accent; glow.ImageTransparency=1; glow.Parent=center
			local logo=add(Instance.new("ImageLabel")); logo.AnchorPoint=Vector2.new(.5,.5); logo.Position=UDim2.fromScale(.5,.39)
			logo.Size=UDim2.fromOffset(142,142); logo.BackgroundTransparency=1; logo.Image=tostring(options.Logo or "")
			logo.ImageTransparency=1; logo.Parent=center

			-- Split a second copy of the logo into clipped cells. The cells fly
			-- apart at the end, creating a true shatter instead of a plain fade.
			local fragmentLayer=Instance.new("Frame")
			fragmentLayer.AnchorPoint=Vector2.new(.5,.5); fragmentLayer.Position=UDim2.fromScale(.5,.39)
			fragmentLayer.Size=UDim2.fromOffset(158,158); fragmentLayer.BackgroundTransparency=1
			fragmentLayer.Visible=false; fragmentLayer.Parent=center
			local fragments={}
			for row=0,3 do
				for column=0,3 do
					local cell=Instance.new("Frame")
					cell.BackgroundTransparency=1; cell.BorderSizePixel=0; cell.ClipsDescendants=true
					cell.Position=UDim2.fromScale(column/4,row/4); cell.Size=UDim2.fromScale(.25,.25); cell.Parent=fragmentLayer
					local piece=Instance.new("ImageLabel")
					piece.BackgroundTransparency=1; piece.Size=UDim2.fromScale(4,4)
					piece.Position=UDim2.fromScale(-column,-row); piece.Image=tostring(options.Logo or "")
					piece.Parent=cell
					fragments[#fragments+1]={Cell=cell,Piece=piece,Column=column,Row=row}
				end
			end
			TS:Create(glow,TweenInfo.new(.8,Enum.EasingStyle.Quint),{ImageTransparency=.72,Size=UDim2.fromOffset(235,235)}):Play()
			TS:Create(logo,TweenInfo.new(.6,Enum.EasingStyle.Quint),{ImageTransparency=0,Size=UDim2.fromOffset(158,158)}):Play()

			for i=1,8 do
				local shard=Instance.new("Frame"); shard.AnchorPoint=Vector2.new(.5,.5); shard.Position=UDim2.fromScale(.5,.39)
				shard.Size=UDim2.fromOffset(tonumber(options.ShardLength) or 30,2); shard.Rotation=i*45
				shard.BackgroundColor3=accent:Lerp(Color3.new(1,1,1),i%2*.55); shard.BackgroundTransparency=.15
				shard.BorderSizePixel=0; shard.Parent=center
				local radius=92+(i%3)*12; local a=math.rad(i*45)
				TS:Create(shard,TweenInfo.new(.7,Enum.EasingStyle.Quint,Enum.EasingDirection.Out),{
					Position=UDim2.new(.5,math.cos(a)*radius,.39,math.sin(a)*radius),BackgroundTransparency=1,Rotation=i*45+35
				}):Play()
			end

			local title=add(Instance.new("TextLabel")); title.BackgroundTransparency=1; title.Position=UDim2.new(0,0,.69,0)
			title.Size=UDim2.new(1,0,0,30); title.Font=Enum.Font.GothamBold; title.Text=tostring(options.Name or "MACLIB")
			title.TextColor3=Color3.fromRGB(245,245,248); title.TextSize=22; title.TextTransparency=1; title.Parent=center
			local subtitle=add(Instance.new("TextLabel")); subtitle.BackgroundTransparency=1; subtitle.Position=UDim2.new(0,0,.79,0)
			subtitle.Size=UDim2.new(1,0,0,18); subtitle.Font=Enum.Font.GothamMedium
			subtitle.Text=tostring(options.Subtitle or ""); subtitle.TextColor3=accent; subtitle.TextSize=11
			subtitle.TextTransparency=1; subtitle.Parent=center
			TS:Create(title,TweenInfo.new(.5),{TextTransparency=0}):Play(); TS:Create(subtitle,TweenInfo.new(.6),{TextTransparency=.08}):Play()

			local progress=Instance.new("Frame"); progress.AnchorPoint=Vector2.new(.5,0); progress.Position=UDim2.new(.5,0,.9,0)
			progress.Size=UDim2.fromOffset(230,2); progress.BackgroundColor3=Color3.fromRGB(55,55,62); progress.BorderSizePixel=0; progress.Parent=center
			local fill=Instance.new("Frame"); fill.Size=UDim2.fromScale(0,1); fill.BackgroundColor3=accent; fill.BorderSizePixel=0; fill.Parent=progress
			TS:Create(fill,TweenInfo.new(duration,Enum.EasingStyle.Linear),{Size=UDim2.fromScale(1,1)}):Play()

			local bottom=Instance.new("Frame"); bottom.AnchorPoint=Vector2.new(.5,1); bottom.Position=UDim2.new(.5,0,1,-24)
			bottom.AutomaticSize=Enum.AutomaticSize.X; bottom.Size=UDim2.fromOffset(0,28); bottom.BackgroundTransparency=1; bottom.Parent=shade
			local flow=Instance.new("UIListLayout"); flow.FillDirection=Enum.FillDirection.Horizontal; flow.Padding=UDim.new(0,14)
			flow.VerticalAlignment=Enum.VerticalAlignment.Center; flow.HorizontalAlignment=Enum.HorizontalAlignment.Center; flow.Parent=bottom
			local skip=Instance.new("TextLabel"); skip.AutomaticSize=Enum.AutomaticSize.X; skip.Size=UDim2.fromOffset(0,24)
			skip.BackgroundTransparency=1; skip.Text=tostring(options.SkipText or "Press Enter to skip"); skip.TextColor3=Color3.fromRGB(220,220,226)
			skip.TextSize=12; skip.Font=Enum.Font.GothamMedium; skip.Parent=bottom
			local check=Instance.new("TextButton"); check.AutoButtonColor=false; check.Size=UDim2.fromOffset(18,18); check.Text=""
			check.BackgroundColor3=Color3.fromRGB(14,14,18); check.BorderSizePixel=0; check.Parent=bottom
			local checkStroke=Instance.new("UIStroke"); checkStroke.Color=Color3.fromRGB(215,215,224); checkStroke.Thickness=1.2; checkStroke.Parent=check
			local mark=Instance.new("TextLabel"); mark.Size=UDim2.fromScale(1,1); mark.BackgroundTransparency=1; mark.Text="✓"
			mark.TextColor3=accent; mark.TextSize=14; mark.Font=Enum.Font.GothamBold; mark.Visible=false; mark.Parent=check
			local rememberLabel=Instance.new("TextLabel"); rememberLabel.AutomaticSize=Enum.AutomaticSize.X; rememberLabel.Size=UDim2.fromOffset(0,24)
			rememberLabel.BackgroundTransparency=1; rememberLabel.Text="Don't show again"; rememberLabel.TextColor3=Color3.fromRGB(220,220,226)
			rememberLabel.TextSize=12; rememberLabel.Font=Enum.Font.GothamMedium; rememberLabel.Parent=bottom
			connections[#connections+1]=check.MouseButton1Click:Connect(function() rememberChoice=not rememberChoice; mark.Visible=rememberChoice; checkStroke.Color=rememberChoice and accent or Color3.fromRGB(215,215,224) end)
			connections[#connections+1]=UIS.InputBegan:Connect(function(input,processed) if not processed and input.KeyCode==Enum.KeyCode.Return then done=true end end)

			local started=os.clock(); repeat task.wait(.03) until done or os.clock()-started>=duration
			if rememberChoice and writefile then pcall(function() if makefolder then pcall(makefolder,"MacLib") end; writefile(rememberFile,"1") end) end
			for _,connection in ipairs(connections) do connection:Disconnect() end
			if options.Shatter ~= false and not done then
				local rng=Random.new()
				fragmentLayer.Visible=true; logo.Visible=false
				for i=1,18 do
					local crack=Instance.new("Frame")
					crack.AnchorPoint=Vector2.new(0,.5); crack.Position=UDim2.fromScale(.5,.39)
					crack.Size=UDim2.fromOffset(0,i%3==0 and 2 or 1); crack.Rotation=rng:NextNumber(0,360)
					crack.BackgroundColor3=(i%2==0 and accent or Color3.fromRGB(245,245,250))
					crack.BackgroundTransparency=.08; crack.BorderSizePixel=0; crack.Parent=center
					TS:Create(crack,TweenInfo.new(.24,Enum.EasingStyle.Quint,Enum.EasingDirection.Out),{
						Size=UDim2.fromOffset(rng:NextInteger(70,165),crack.Size.Y.Offset),BackgroundTransparency=1
					}):Play()
					task.delay(.3,function() if crack then crack:Destroy() end end)
				end
				for _,fragment in ipairs(fragments) do
					local dx=(fragment.Column-1.5)*rng:NextInteger(25,48)+rng:NextInteger(-22,22)
					local dy=(fragment.Row-1.5)*rng:NextInteger(22,44)+rng:NextInteger(-18,18)
					TS:Create(fragment.Cell,TweenInfo.new(.34,Enum.EasingStyle.Quart,Enum.EasingDirection.Out),{
						Position=fragment.Cell.Position+UDim2.fromOffset(dx,dy),Rotation=rng:NextInteger(-80,80)
					}):Play()
					TS:Create(fragment.Piece,TweenInfo.new(.3),{ImageTransparency=1}):Play()
				end
				TS:Create(scale,TweenInfo.new(.12,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),{Scale=1.08}):Play()
				task.wait(.3)
			end
			TS:Create(shade,TweenInfo.new(.35),{BackgroundTransparency=1}):Play()
			for _,object in ipairs(fade) do
				if object:IsA("ImageLabel") then TS:Create(object,TweenInfo.new(.28),{ImageTransparency=1}):Play()
				elseif object:IsA("TextLabel") then TS:Create(object,TweenInfo.new(.28),{TextTransparency=1}):Play() end
			end
			task.wait(.38); gui:Destroy(); return true
		end)
		if not ok then warn("[MacLib Intro] "..tostring(result)); return false end
		return result
	end
end

return MacLib
