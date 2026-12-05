--[[ SpectralWare loader, started from a link.

This file goes in your GitHub repo next to client.zip (the whole client in one file) and version.txt.
Set BASE below to your repo's raw address (change USERNAME, and the repo name if it is not bedwars), then run just:

	loadstring(game:HttpGet('https://raw.githubusercontent.com/demigodszn/bedwars/refs/heads/main/init.lua', true))()

or, with options (Source in the table wins over BASE, so BASE can stay as it is):

	loadstring(game:HttpGet('https://raw.githubusercontent.com/demigodszn/bedwars/refs/heads/main/init.lua', true), 'init.lua')({
		Source = 'https://raw.githubusercontent.com/demigodszn/bedwars/refs/heads/main/',
		Closet = false -- true: no window, no notifications, no console lines, no loading screen
	})

What it does, in order: reads version.txt, waits for the game to load so it knows which game it is, then downloads only
what that game needs (the core files, plus the pack for that game; the BedWars lobby and match share one pack) and
unpacks it into the spectralware folder in your executor's workspace. client_parts.txt lists the parts: each is small
enough for a slow link, a part that fails is tried again, and a run that stops part-way carries on from the part it
reached. Then it hands over to spectralware/init.lua A window shows each step; the X (or Ctrl+C) cancels before the hand-over. Update = true in
the table forces a fresh download, and Full = true downloads the packs of every game, not only the one you are in. Everything it logs goes to spectralware/loader.log, and a failure also writes the
last lines to spectralware/errors/ and copies the message to your clipboard. Nothing is sent anywhere but the requests
for these files. ]]
local licence = ... or {}
if type(licence) ~= 'table' then licence = {} end
local closet = licence.Closet == true

-- Where client.zip and version.txt are. Change USERNAME (and the repo name, if it is not bedwars).
local BASE = 'https://raw.githubusercontent.com/demigodszn/bedwars/refs/heads/main/'

local source = licence.Source
if type(source) ~= 'string' or source == '' then source = BASE end
if source:find('USERNAME', 1, true) then
	error('[SpectralWare] this file still says USERNAME: edit BASE near the top of init.lua to your repo address, or pass Source = "https://raw.githubusercontent.com/YOURNAME/bedwars/refs/heads/main/" in the table', 0)
end
if source:sub(-1) ~= '/' then source ..= '/' end

-- A second run while one is still going is turned away, so two windows never fight over the same files.
local startedAt = shared.SpectralWareHostedBoot
if type(startedAt) == 'number' and os.clock() - startedAt < 180 then
	if not closet then warn('[SpectralWare] the loader is already running') end
	return
end
shared.SpectralWareHostedBoot = os.clock()
local bootStamp = shared.SpectralWareHostedBoot

local cloneref = cloneref or function(object)
	return object
end
local isfile = isfile or function(file)
	local success, result = pcall(readfile, file)
	return success and result ~= nil and result ~= ''
end

local delfile = delfile or function(file)
	writefile(file, '')
end

local ROOT = 'spectralware/'
local INSTALLED_PATH = ROOT..'profiles/installed.txt'
local PARTS_DONE_PATH = ROOT..'profiles/parts.done'
local LOG_PATH = ROOT..'loader.log'
local ERROR_DIR = ROOT..'errors'

------------------------------------------------------------------------------------------------------------------
-- text, log and error buffer
------------------------------------------------------------------------------------------------------------------

local function stamp()
	local value
	pcall(function() value = os.date('!%Y-%m-%dT%H:%M:%SZ') end)
	return value or tostring(os.time())
end

-- One line of plain text with anything key-shaped blanked out, cut to a length.
local function safeText(value, limit)
	local text = tostring(value or '')
	text = text:gsub('[\r\n]+', ' ')
	text = text:gsub('([Kk]ey%s*[:=]%s*)[^%s,;]+', '%1<redacted>')
	text = text:gsub('([?&][Kk]ey=)[^&%s]+', '%1<redacted>')
	limit = limit or 900
	if #text > limit then text = text:sub(1, limit - 3)..'...' end
	return text
end

local function appendText(path, text)
	if type(appendfile) == 'function' and pcall(appendfile, path, text) then return end
	local previous = ''
	pcall(function()
		local body = readfile(path)
		if type(body) == 'string' then previous = body end
	end)
	if #previous > 131072 then previous = previous:sub(-65536) end
	pcall(writefile, path, previous..text)
end

local function ensureParentFolder(path)
	local parent = path:match('^(.*)/[^/]+$')
	if not parent or parent == '' then return end
	local walked = ''
	for part in string.gmatch(parent, '[^/]+') do
		walked = walked == '' and part or (walked..'/'..part)
		if not isfolder(walked) then
			pcall(makefolder, walked)
		end
	end
end

-- The emblem shown in the window: a small copy of the S, as a PNG, in base64.
local S_PNG = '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'

local function b64decode(data)
	local lookup = {}
	local letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
	for index = 1, 64 do
		lookup[letters:byte(index)] = index - 1
	end
	local out, count = {}, 0
	local buffer, bits = 0, 0
	for index = 1, #data do
		local value = lookup[data:byte(index)]
		if value then
			buffer = buffer * 64 + value
			bits = bits + 6
			if bits >= 8 then
				bits = bits - 8
				local divisor = 2 ^ bits
				count += 1
				out[count] = string.char(math.floor(buffer / divisor))
				buffer = buffer % divisor
			end
		end
	end
	return table.concat(out)
end

local logLines = {}
local function log(level, event, message)
	local line = ('[%s] [spectralware] [%s] [%s] %s'):format(stamp(), level:upper(), event, safeText(message, 1200))
	table.insert(logLines, line)
	if #logLines > 200 then table.remove(logLines, 1) end
	appendText(LOG_PATH, line..'\n')
	if not closet and level ~= 'info' then warn(line) end
	return line
end

local function dumpErrors(reason)
	pcall(function()
		if not isfolder(ERROR_DIR) then makefolder(ERROR_DIR) end
		local path = ERROR_DIR..'/'..(stamp():gsub('[^%w]', ''))..'.txt'
		writefile(path, 'SpectralWare loader error buffer\nreason='..safeText(reason, 240)..'\nplaceId='..tostring(game.PlaceId)
			..'\nentries='..#logLines..'\n\n'..table.concat(logLines, '\n')..'\n')
	end)
end

------------------------------------------------------------------------------------------------------------------
-- the window
------------------------------------------------------------------------------------------------------------------

local palette = {
	Window = Color3.fromRGB(12, 12, 16),
	TitleBar = Color3.fromRGB(32, 30, 42),
	Border = Color3.fromRGB(54, 50, 76),
	Title = Color3.fromRGB(232, 228, 245),
	Glyph = Color3.fromRGB(190, 186, 205),
	Accent = Color3.fromRGB(176, 154, 255),
	AccentHex = '#B09AFF',
	Line = Color3.fromRGB(230, 230, 238),
	Footer = Color3.fromRGB(110, 108, 125),
	Track = Color3.fromRGB(34, 32, 46),
	Error = Color3.fromRGB(225, 80, 70),
	Ok = Color3.fromRGB(120, 225, 150)
}

-- Used only when the executor cannot show the picture: a plain S, one row of squares per line.
local glyph = {
	'.#####.',
	'##...##',
	'#......',
	'##.....',
	'.#####.',
	'.....##',
	'......#',
	'##...##',
	'.#####.'
}

local function createConsole()
	local tweenService = cloneref(game:GetService('TweenService'))
	local inputService = cloneref(game:GetService('UserInputService'))
	local playersService = cloneref(game:GetService('Players'))

	-- A window left by an earlier run goes first.
	pcall(function()
		if type(shared.SpectralWareLoaderTeardown) == 'function' then
			shared.SpectralWareLoaderTeardown()
		end
	end)

	local WIDTH, HEIGHT, BAR = 560, 250, 44
	local ART_W, ART_H = 112, 108
	local TEXT_X = 28 + ART_W + 24

	local connections = {}
	local function track(connection)
		table.insert(connections, connection)
		return connection
	end

	local screen = Instance.new('ScreenGui')
	screen.Name = 'SpectralWareLoader'
	screen.DisplayOrder = 999999999
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	local parented = pcall(function()
		screen.Parent = (gethui and gethui()) or cloneref(game:GetService('CoreGui'))
	end)
	if not parented then
		pcall(function()
			screen.Parent = playersService.LocalPlayer:FindFirstChildOfClass('PlayerGui')
		end)
	end

	local window = Instance.new('Frame')
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	window.BackgroundColor3 = palette.Window
	window.BorderSizePixel = 0
	window.ClipsDescendants = true
	window.Parent = screen
	local windowCorner = Instance.new('UICorner')
	windowCorner.CornerRadius = UDim.new(0, 10)
	windowCorner.Parent = window
	local windowStroke = Instance.new('UIStroke')
	windowStroke.Color = palette.Border
	windowStroke.Thickness = 1
	windowStroke.Parent = window

	-- One UIScale fits the whole window to the screen: full size on a monitor, smaller on a phone.
	local uiscale = Instance.new('UIScale')
	uiscale.Parent = window
	local camera = workspace.CurrentCamera
	local function applyScale()
		local viewport = camera and camera.ViewportSize or Vector2.new(WIDTH, HEIGHT)
		if viewport.X <= 0 or viewport.Y <= 0 then return end
		local fit = math.min(viewport.X * 0.94 / WIDTH, viewport.Y * 0.9 / HEIGHT)
		local scale = math.min(fit, 1)
		if inputService.TouchEnabled and not inputService.KeyboardEnabled then
			scale = math.max(scale, math.min(fit, 0.8))
		end
		uiscale.Scale = math.clamp(scale, 0.3, 1.2)
	end
	applyScale()
	if camera then
		track(camera:GetPropertyChangedSignal('ViewportSize'):Connect(applyScale))
	end

	local titlebar = Instance.new('Frame')
	titlebar.Size = UDim2.new(1, 0, 0, BAR)
	titlebar.BackgroundColor3 = palette.TitleBar
	titlebar.BorderSizePixel = 0
	titlebar.Parent = window
	local titlebarCorner = Instance.new('UICorner')
	titlebarCorner.CornerRadius = UDim.new(0, 10)
	titlebarCorner.Parent = titlebar
	local titlebarFill = Instance.new('Frame')
	titlebarFill.Position = UDim2.new(0, 0, 1, -10)
	titlebarFill.Size = UDim2.new(1, 0, 0, 10)
	titlebarFill.BackgroundColor3 = palette.TitleBar
	titlebarFill.BorderSizePixel = 0
	titlebarFill.Parent = titlebar

	local icon = Instance.new('TextLabel')
	icon.Position = UDim2.fromOffset(10, 10)
	icon.Size = UDim2.fromOffset(24, 24)
	icon.BackgroundColor3 = Color3.fromRGB(22, 20, 30)
	icon.BorderSizePixel = 0
	icon.Text = '>_'
	icon.TextColor3 = palette.Accent
	icon.TextSize = 13
	icon.Font = Enum.Font.Code
	icon.Parent = titlebar
	local iconCorner = Instance.new('UICorner')
	iconCorner.CornerRadius = UDim.new(0, 5)
	iconCorner.Parent = icon

	local title = Instance.new('TextLabel')
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(46, 0)
	title.Size = UDim2.new(1, -110, 1, 0)
	title.Text = './spectralware-loader'
	title.TextColor3 = palette.Title
	title.TextSize = 17
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Font = Enum.Font.Code
	title.Parent = titlebar

	local closed, aborted, finished, halted = false, false, false, false
	local console

	local function destroy()
		if closed then return end
		closed = true
		for _, connection in connections do
			pcall(function() connection:Disconnect() end)
		end
		table.clear(connections)
		pcall(function() screen:Destroy() end)
		if shared.SpectralWareLoaderTeardown == destroy then
			shared.SpectralWareLoaderTeardown = nil
		end
	end

	-- Closing the window is a cancel, until the hand-over has happened: then it only closes the window.
	local function cancel()
		if finished then
			destroy()
			return
		end
		if aborted then return end
		aborted = true
		destroy()
	end

	local close = Instance.new('TextButton')
	close.AnchorPoint = Vector2.new(1, 0.5)
	close.Position = UDim2.new(1, -10, 0.5, 0)
	close.Size = UDim2.fromOffset(34, 34)
	close.BackgroundColor3 = Color3.new(1, 1, 1)
	close.BackgroundTransparency = 1
	close.AutoButtonColor = false
	close.Modal = true
	close.Text = 'x'
	close.TextColor3 = palette.Glyph
	close.TextSize = 20
	close.Font = Enum.Font.Code
	close.Parent = titlebar
	local closeCorner = Instance.new('UICorner')
	closeCorner.CornerRadius = UDim.new(0, 6)
	closeCorner.Parent = close
	close.MouseEnter:Connect(function()
		close.BackgroundTransparency = 0.9
		close.TextColor3 = palette.Error
	end)
	close.MouseLeave:Connect(function()
		close.BackgroundTransparency = 1
		close.TextColor3 = palette.Glyph
	end)
	close.MouseButton1Click:Connect(cancel)

	-- Drag by the title bar.
	local dragging, dragStart, dragOrigin
	titlebar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, dragStart, dragOrigin = true, input.Position, window.Position
			local release
			release = track(input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
					release:Disconnect()
				end
			end))
		end
	end)
	track(inputService.InputChanged:Connect(function(input)
		if not dragging then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			local delta = input.Position - dragStart
			window.Position = UDim2.new(dragOrigin.X.Scale, dragOrigin.X.Offset + delta.X, dragOrigin.Y.Scale, dragOrigin.Y.Offset + delta.Y)
		end
	end))

	track(inputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end
		if input.KeyCode == Enum.KeyCode.C and inputService:IsKeyDown(Enum.KeyCode.LeftControl) then
			cancel()
		end
	end))

	-- The S: the emblem picture when the executor can show one, else a plain S drawn from squares. It fills in as the boot goes on.
	local artFrame = Instance.new('Frame')
	artFrame.BackgroundTransparency = 1
	artFrame.Position = UDim2.fromOffset(28, BAR + 28)
	artFrame.Size = UDim2.fromOffset(ART_W, ART_H)
	artFrame.Parent = window

	local artImage
	pcall(function()
		if not (getcustomasset and writefile and isfolder and makefolder) then return end
		local data = b64decode(S_PNG)
		if #data < 100 then return end
		local path = ROOT..'assets/registered/spectralware-loader-s-'..#data..'.png'
		ensureParentFolder(path)
		if not isfile(path) then writefile(path, data) end
		local asset = getcustomasset(path)
		if type(asset) ~= 'string' or asset == '' then return end
		local image = Instance.new('ImageLabel')
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.ScaleType = Enum.ScaleType.Fit
		image.ImageTransparency = 0.88
		image.Image = asset
		image.Parent = artFrame
		artImage = image
	end)

	local art = {}
	if artImage then
		function art.progress(alpha)
			pcall(function()
				tweenService:Create(artImage, TweenInfo.new(0.2), {ImageTransparency = 0.88 * (1 - alpha)}):Play()
			end)
		end
		function art.fail()
			pcall(function()
				artImage.ImageColor3 = palette.Error
				artImage.ImageTransparency = 0
			end)
		end
	else
		local SQUARE = 12
		local rows = {}
		for row, text in glyph do
			rows[row] = {}
			for column = 1, #text do
				if text:sub(column, column) == '#' then
					local cell = Instance.new('Frame')
					cell.Position = UDim2.fromOffset(14 + (column - 1) * SQUARE, (row - 1) * SQUARE)
					cell.Size = UDim2.fromOffset(SQUARE, SQUARE)
					cell.BorderSizePixel = 0
					cell.BackgroundColor3 = palette.Accent
					cell.BackgroundTransparency = 1
					cell.Parent = artFrame
					table.insert(rows[row], cell)
				end
			end
		end
		local shown = 0
		function art.progress(alpha)
			local target = math.floor(alpha * #rows + 0.5)
			while shown < target do
				shown += 1
				for _, cell in rows[shown] do
					pcall(function()
						tweenService:Create(cell, TweenInfo.new(0.18), {BackgroundTransparency = 0}):Play()
					end)
				end
			end
		end
		function art.fail()
			for _, row in rows do
				for _, cell in row do
					cell.BackgroundColor3 = palette.Error
					cell.BackgroundTransparency = 0
				end
			end
		end
	end

	local status = Instance.new('TextLabel')
	status.BackgroundTransparency = 1
	status.Position = UDim2.fromOffset(TEXT_X, BAR + 26)
	status.Size = UDim2.new(1, -TEXT_X - 28, 0, 28)
	status.RichText = true
	status.TextColor3 = palette.Line
	status.TextSize = 22
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.Font = Enum.Font.Code
	status.Parent = window

	local track_ = Instance.new('Frame')
	track_.Position = UDim2.fromOffset(TEXT_X, BAR + 66)
	track_.Size = UDim2.new(1, -TEXT_X - 28, 0, 6)
	track_.BackgroundColor3 = palette.Track
	track_.BorderSizePixel = 0
	track_.Parent = window
	local trackCorner = Instance.new('UICorner')
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = track_
	local fill = Instance.new('Frame')
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = palette.Accent
	fill.BorderSizePixel = 0
	fill.Parent = track_
	local fillCorner = Instance.new('UICorner')
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill

	local line = Instance.new('TextLabel')
	line.BackgroundTransparency = 1
	line.Position = UDim2.fromOffset(TEXT_X, BAR + 86)
	line.Size = UDim2.new(1, -TEXT_X - 28, 0, 78)
	line.Text = ''
	line.TextColor3 = palette.Line
	line.TextSize = 16
	line.TextWrapped = true
	line.TextXAlignment = Enum.TextXAlignment.Left
	line.TextYAlignment = Enum.TextYAlignment.Top
	line.Font = Enum.Font.Code
	line.Parent = window

	local footer = Instance.new('TextLabel')
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.BackgroundTransparency = 1
	footer.Position = UDim2.new(0, 28, 1, -14)
	footer.Size = UDim2.new(1, -56, 0, 20)
	footer.Text = (inputService.TouchEnabled and not inputService.KeyboardEnabled) and 'Tap [x] to cancel' or 'Press [CTRL+C] to cancel'
	footer.TextColor3 = palette.Footer
	footer.TextSize = 15
	footer.TextXAlignment = Enum.TextXAlignment.Left
	footer.Font = Enum.Font.Code
	footer.Parent = window

	local progress = 0

	console = {}

	function console:SetStatus(text, color)
		status.Text = '<font color="#9E9E9E">&gt;</font> <font color="'..(color or palette.AccentHex)..'">'..text..'</font>'
	end

	function console:SetLine(text, color)
		line.Text = text or ''
		line.TextColor3 = color or palette.Line
	end

	function console:SetProgress(alpha)
		alpha = math.clamp(alpha, 0, 1)
		if alpha < progress then return end
		progress = alpha
		pcall(function()
			tweenService:Create(fill, TweenInfo.new(0.15), {Size = UDim2.fromScale(alpha, 1)}):Play()
		end)
		art.progress(alpha)
	end

	function console:IsAborted()
		return aborted
	end

	function console:Destroy()
		destroy()
	end

	-- A failure: the status goes red, the S turns red at once, and the message stays up to be read.
	function console:Fail(message)
		if closed then return end
		halted = true
		self:SetStatus('FAILED', '#E15046')
		self:SetLine(message, palette.Error)
		art.fail()
	end

	function console:Finish(message, seconds)
		finished = true
		if closed then return end
		self:SetProgress(1)
		task.wait(0.3)
		if closed then return end
		self:SetStatus('DONE', '#78E196')
		local deadline = os.clock() + (seconds or 3)
		task.spawn(function()
			while not closed do
				local left = math.max(0, math.ceil(deadline - os.clock()))
				self:SetLine(message..' Closing in '..left..'s.')
				if left <= 0 then break end
				task.wait(0.2)
			end
			destroy()
		end)
	end

	shared.SpectralWareLoaderTeardown = destroy
	return console
end

-- Closet: the same surface with nothing drawn.
local function createHeadlessConsole()
	local console = {}
	function console:SetStatus() end
	function console:SetLine() end
	function console:SetProgress() end
	function console:Fail() end
	function console:Finish() end
	function console:Destroy() end
	function console:IsAborted() return false end
	return console
end

local console
if closet then
	console = createHeadlessConsole()
else
	local built, result = pcall(createConsole)
	console = built and result or createHeadlessConsole()
	if not built then log('warn', 'console', 'the window could not be built: '..tostring(result)) end
end

------------------------------------------------------------------------------------------------------------------
-- files
------------------------------------------------------------------------------------------------------------------

-- The executor's own request function stands in where HttpGet is missing or refused.
local sendRequest
for _, candidate in {request, http_request, httprequest, type(syn) == 'table' and syn.request or nil, type(http) == 'table' and http.request or nil} do
	if type(candidate) == 'function' then
		sendRequest = candidate
		break
	end
end

local function httpGet(url)
	local ok, body = pcall(function()
		return game:HttpGet(url, true)
	end)
	if ok and type(body) == 'string' then
		return body
	end
	if sendRequest then
		local sent, response = pcall(sendRequest, {Url = url, Method = 'GET'})
		if sent and type(response) == 'table' and type(response.Body) == 'string' and response.Body ~= '' then
			local status = tonumber(response.StatusCode)
			if response.Success ~= false and (not status or (status >= 200 and status < 300)) then
				return response.Body
			end
		end
	end
	error(ok and 'the answer was not text' or tostring(body), 0)
end

local function get(rel)
	local ok, body = pcall(httpGet, source..rel)
	if ok and type(body) == 'string' and body ~= '' then
		return body
	end
	return nil, ok and 'empty answer' or tostring(body)
end

local function readLocal(path)
	local success, body = pcall(readfile, path)
	if not success or type(body) ~= 'string' then
		return nil
	end
	return body
end

local function u16(s, i)
	local a, b = s:byte(i, i + 1)
	return a + b * 256
end

local function u32(s, i)
	local a, b, c, d = s:byte(i, i + 3)
	return a + b * 256 + c * 65536 + d * 16777216
end

-- Unpacks a zip whose files are stored without compression. Only names under spectralware/ are written.
local function unpack(zip, onProgress)
	local eocd
	for i = #zip - 21, math.max(1, #zip - 65557), -1 do
		if zip:byte(i) == 0x50 and zip:byte(i + 1) == 0x4B and zip:byte(i + 2) == 5 and zip:byte(i + 3) == 6 then
			eocd = i
			break
		end
	end
	if not eocd then error('client.zip is not a zip file', 0) end

	local count = u16(zip, eocd + 10)
	local pos = u32(zip, eocd + 16) + 1
	local written, skipped = 0, 0
	for index = 1, count do
		if console:IsAborted() then return written, skipped, true end
		if u32(zip, pos) ~= 0x02014B50 then error('client.zip is damaged (directory)', 0) end
		local method = u16(zip, pos + 10)
		local compressed = u32(zip, pos + 20)
		local size = u32(zip, pos + 24)
		local nameLength, extraLength, commentLength = u16(zip, pos + 28), u16(zip, pos + 30), u16(zip, pos + 32)
		local offset = u32(zip, pos + 42) + 1
		local name = zip:sub(pos + 46, pos + 45 + nameLength)
		pos = pos + 46 + nameLength + extraLength + commentLength

		if name:sub(-1) == '/' then
			-- a folder entry: nothing to write
		elseif name:sub(1, #ROOT) ~= ROOT or name:find('..', 1, true) or name:find('\\', 1, true) then
			skipped += 1
		else
			if method ~= 0 or compressed ~= size then error('client.zip must be made without compression ('..name..')', 0) end
			if u32(zip, offset) ~= 0x04034B50 then error('client.zip is damaged ('..name..')', 0) end
			local start = offset + 30 + u16(zip, offset + 26) + u16(zip, offset + 28)
			local data = zip:sub(start, start + size - 1)
			if #data ~= size then error('client.zip is cut short ('..name..')', 0) end
			ensureParentFolder(name)
			writefile(name, data)
			written += 1
			if written % 25 == 0 then
				if onProgress then pcall(onProgress, index, count) end
				task.wait()
			end
		end
	end
	return written, skipped, false
end

------------------------------------------------------------------------------------------------------------------
-- the boot
------------------------------------------------------------------------------------------------------------------

local CANCELLED = {}

-- The folder the client treats this game as: the same table and rules main.lua uses to pick a game folder.
local PLACE_ALIAS = {
	[6872265039] = 6872265039,
	[16008862571] = 6872265039,
	[6872274481] = 6872274481,
	[8444591321] = 6872274481,
	[8560631822] = 6872274481,
	[132768098780837] = 6872274481,
	[8768229691] = 8768229691,
	[8542275097] = 8768229691,
	[8592115909] = 8768229691,
	[8951451142] = 8768229691,
	[13246639586] = 8768229691,
	[8542259458] = 8768229691,
	[71480482338212] = 71480482338212,
	[71657866091528] = 71480482338212,
	[74441430126650] = 71480482338212,
}
local function resolveFolder()
	local id = game.PlaceId
	if PLACE_ALIAS[id] then return tostring(PLACE_ALIAS[id]) end
	if game.GameId == 2619619496 then
		if id == 6872265039 or id == 16008862571 then return '6872265039' end
		return '6872274481'
	end
	if game.GameId == 7534782259 then return '71480482338212' end
	if game.GameId == 3258873704 then return '8768229691' end
	return tostring(id)
end

-- installed.txt: the version on the first line, then the packs unpacked at that version.
local function readInstalled()
	local body = readLocal(INSTALLED_PATH)
	local version, groups = nil, {}
	if body then
		for line in body:gmatch('[^\r\n]+') do
			local clean = line:match('^%s*(.-)%s*$')
			if clean ~= '' then
				if version == nil then version = clean else groups[clean] = true end
			end
		end
	end
	return version, groups
end

local function writeInstalled(version, groups)
	local names = {}
	for name in groups do
		table.insert(names, name)
	end
	table.sort(names)
	table.insert(names, 1, version)
	pcall(writefile, INSTALLED_PATH, table.concat(names, '\n'))
end

local function boot()
	log('info', 'start', 'loader started, source '..source)
	console:SetStatus('CHECKING')
	console:SetLine('Reading the version...')
	console:SetProgress(0.05)

	for _, folder in {'spectralware', 'spectralware/profiles'} do
		if not isfolder(folder) then pcall(makefolder, folder) end
	end
	-- Keep the log from growing for ever: a big one is cut to its newest half.
	pcall(function()
		local body = readLocal(LOG_PATH)
		if body and #body > 262144 then writefile(LOG_PATH, body:sub(-131072)) end
	end)

	local remoteVersion = get('version.txt')
	if remoteVersion and (#remoteVersion > 200 or remoteVersion:find('^%s*404') or remoteVersion:find('<html', 1, true)) then
		remoteVersion = nil
	end
	if remoteVersion then remoteVersion = remoteVersion:gsub('%s+$', '') end
	local installedVersion, installedGroups = readInstalled()
	local version = remoteVersion or installedVersion or 'unknown'
	log('info', 'version', 'installed='..tostring(installedVersion)..' remote='..tostring(remoteVersion))
	console:SetProgress(0.1)
	if console:IsAborted() then return CANCELLED end

	-- Which game this is has to be known before anything is fetched, so the game has to have loaded first.
	console:SetStatus('WAITING')
	console:SetLine('Waiting for the game to load...')
	local players = cloneref(game:GetService('Players'))
	local deadline = os.clock() + 120
	repeat task.wait() until game:IsLoaded() or console:IsAborted() or os.clock() > deadline
	repeat task.wait() until players.LocalPlayer or console:IsAborted() or os.clock() > deadline
	if console:IsAborted() then return CANCELLED end
	local folder = resolveFolder()
	log('info', 'place', 'place '..game.PlaceId..', game '..game.GameId..' -> '..folder)
	console:SetProgress(0.16)

	-- client_parts.txt: pack <group> <zip> | group <name> <folder>... | join <group> <path> <pieces> <bytes>
	console:SetStatus('CHECKING')
	console:SetLine('Reading the part list...')
	local packs, joins, groupOf = {}, {}, {}
	local listing = get('client_parts.txt')
	if listing and not listing:find('<html', 1, true) then
		for line in listing:gmatch('[^\r\n]+') do
			local clean = line:match('^%s*(.-)%s*$')
			local group, zip = clean:match('^pack%s+(%S+)%s+([%w_%-%.]+%.zip)$')
			if group then
				packs[group] = packs[group] or {}
				table.insert(packs[group], zip)
			else
				local name, members = clean:match('^group%s+(%S+)%s+(.+)$')
				if name then
					for member in members:gmatch('%S+') do groupOf[member] = name end
				else
					local joinGroup, path, count, size = clean:match('^join%s+(%S+)%s+(%S+)%s+(%d+)%s+(%d+)$')
					if joinGroup and not path:find('..', 1, true) and path:sub(1, 1) ~= '/' then
						joins[joinGroup] = joins[joinGroup] or {}
						table.insert(joins[joinGroup], {Path = ROOT..path, Count = tonumber(count), Size = tonumber(size)})
					end
				end
			end
		end
	end
	local hasFiles = isfile(ROOT..'main.lua') and isfile(ROOT..'init.lua')
	if next(packs) == nil and not hasFiles then
		error('client_parts.txt could not be read from '..source..'. Is the repo public, and is the file there?', 0)
	end

	-- What this game needs: the core, and the pack for its folder when there is one (the BedWars lobby and match share one).
	local required = {'core'}
	if licence.Full == true then
		-- Full = true: every pack, for every game, not just the one this game needs.
		local names = {}
		for group in packs do
			if group ~= 'core' then table.insert(names, group) end
		end
		table.sort(names)
		for _, group in names do table.insert(required, group) end
	else
		local placeGroup = groupOf[folder] or folder
		if packs[placeGroup] then table.insert(required, placeGroup) end
	end

	if licence.Update == true or (installedVersion ~= nil and installedVersion ~= version) then
		installedGroups = {}
		pcall(delfile, PARTS_DONE_PATH)
	end
	if not hasFiles then installedGroups.core = nil end
	local missing = {}
	for _, name in required do
		if not installedGroups[name] then table.insert(missing, name) end
	end
	log('info', 'packs', 'needs '..table.concat(required, ', ')..' | to fetch: '..(#missing > 0 and table.concat(missing, ', ') or 'nothing'))

	if #missing > 0 and next(packs) ~= nil then
		local list, remaining = {}, {}
		for _, group in missing do
			for _, zip in packs[group] or {} do
				table.insert(list, {Group = group, Zip = zip})
				remaining[group] = (remaining[group] or 0) + 1
			end
		end

		-- Parts already unpacked by an earlier run of this same version are not fetched again.
		local done = {}
		local doneText = readLocal(PARTS_DONE_PATH)
		if doneText then
			local first = true
			for line in doneText:gmatch('[^\r\n]+') do
				if first then
					first = false
					if line ~= version then break end
				else
					done[line] = true
				end
			end
		end
		local function markDone(zip)
			done[zip] = true
			local names = {version}
			for _, item in list do
				if done[item.Zip] then table.insert(names, item.Zip) end
			end
			pcall(writefile, PARTS_DONE_PATH, table.concat(names, '\n'))
		end

		-- A file that was too big for one part comes in pieces; put each back together and check its size.
		local function finishGroup(group)
			for _, item in joins[group] or {} do
				local existing = readLocal(item.Path)
				-- Pieces on disk were unpacked a moment ago, so they are the newest copy: they win over an older file of the
				-- same size, and they are always cleaned up, also on an update over an existing install.
				local fresh = isfile(item.Path..'.part1')
				if fresh or not (existing and #existing == item.Size) then
					local pieces = {}
					for piece = 1, item.Count do
						local body = readLocal(item.Path..'.part'..piece)
						if not body then error('a piece of '..item.Path..' is missing (part'..piece..'); run it again with Update = true', 0) end
						pieces[piece] = body
					end
					local whole = table.concat(pieces)
					if #whole ~= item.Size then error(item.Path..' came out at the wrong size; run it again with Update = true', 0) end
					writefile(item.Path, whole)
					for piece = 1, item.Count do
						pcall(delfile, item.Path..'.part'..piece)
					end
					log('info', 'join', item.Path..' put back together, '..#whole..' bytes')
				end
			end
			installedGroups[group] = true
			writeInstalled(version, installedGroups)
			log('info', 'pack', group..' installed')
		end

		local total = #list
		local failure
		for index, item in list do
			if console:IsAborted() then return CANCELLED end
			local base = 0.2 + 0.7 * (index - 1) / total
			local span = 0.7 / total
			if done[item.Zip] then
				console:SetProgress(base + span)
			else
				console:SetStatus('DOWNLOADING')
				console:SetLine('Downloading part '..index..' of '..total..'...')
				console:SetProgress(base)
				local zip, reason
				for attempt = 1, 3 do
					zip, reason = get(item.Zip)
					if zip and zip:sub(1, 4) == 'PK\3\4' then break end
					reason = reason or 'not a zip'
					zip = nil
					if console:IsAborted() then return CANCELLED end
					if attempt < 3 then
						log('warn', 'download', item.Zip..' failed (attempt '..attempt..'): '..tostring(reason))
						console:SetLine('Part '..index..' of '..total..' failed, trying again...')
						task.wait(attempt)
					end
				end
				if not zip then
					failure = item.Zip..' could not be downloaded ('..tostring(reason)..')'
					break
				end
				log('info', 'download', item.Zip..', '..#zip..' bytes')
				console:SetStatus('UNPACKING')
				console:SetProgress(base + span * 0.5)
				local written, skipped, cancelled = unpack(zip, function(doneCount, count)
					console:SetLine('Unpacking part '..index..' of '..total..' ('..doneCount..'/'..count..')...')
					console:SetProgress(base + span * (0.5 + 0.5 * doneCount / math.max(count, 1)))
				end)
				if cancelled then
					log('warn', 'unpack', 'cancelled in '..item.Zip..'; the next run carries on from here')
					return CANCELLED
				end
				log('info', 'unpack', item.Zip..': '..written..' files written, '..skipped..' skipped')
				markDone(item.Zip)
			end
			remaining[item.Group] -= 1
			if remaining[item.Group] == 0 then finishGroup(item.Group) end
		end

		if failure then
			if hasFiles then
				log('warn', 'download', failure..'; using the files already in the spectralware folder')
			else
				error(failure..'. Run it again: it carries on from the part that failed. If it keeps failing, check the repo is public and the file is there.', 0)
			end
		else
			pcall(delfile, PARTS_DONE_PATH)
		end
	end
	console:SetProgress(0.92)

	if not isfile(ROOT..'init.lua') then
		error('spectralware/init.lua is missing, so there is nothing to start', 0)
	end
	local launcher, compileError = loadstring(readfile(ROOT..'init.lua'), 'init.lua')
	if not launcher then
		error('spectralware/init.lua could not be loaded: '..tostring(compileError), 0)
	end
	return launcher
end

local ok, result = xpcall(boot, function(err)
	local trace
	pcall(function()
		if debug and type(debug.traceback) == 'function' then trace = debug.traceback(tostring(err), 2) end
	end)
	return trace or tostring(err)
end)

if shared.SpectralWareHostedBoot == bootStamp then
	shared.SpectralWareHostedBoot = nil
end

if not ok then
	local message = safeText(result, 3000)
	log('error', 'boot', message)
	dumpErrors('boot failed')
	local copied = pcall(function() setclipboard('SpectralWare loader failed: '..message) end)
	console:Fail(safeText(result:match('^[^\n]*') or result, 600)..(copied and '\n(copied to clipboard)' or ''))
	if closet then error(result, 0) end
	return
end

if result == CANCELLED then
	log('info', 'cancelled', 'cancelled before the hand-over')
	console:Destroy()
	return
end

-- The hand-over. The window goes first, because spectralware/init.lua shows its own loading screen.
log('info', 'handover', 'starting spectralware/init.lua')
console:Destroy()
local started, startError = pcall(result, licence)
if not started then
	local message = safeText(startError, 3000)
	log('error', 'start', message)
	dumpErrors('start failed')
	if closet then error(startError, 0) end
	local copied = pcall(function() setclipboard('SpectralWare failed to start: '..message) end)
	local ok2, again = pcall(createConsole)
	if ok2 then
		again:SetProgress(1)
		again:Fail(safeText(startError, 600)..(copied and '\n(copied to clipboard)' or ''))
	end
	return
end
log('info', 'done', 'started')
