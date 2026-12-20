--[[
	CrashYardClient  (LocalScript)
	Put this in:  StarterPlayer > StarterPlayerScripts

	Controls, the car physics for the car you drive, the chase camera, ragdoll
	handling for your own character, and the on-screen display.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local plr = Players.LocalPlayer
local Sh = require(RS:WaitForChild("CrashYardShared"))
local S = Sh.S
local hex = Sh.hex
local remotes = RS:WaitForChild("CrashYardRemotes")
local rAction = remotes:WaitForChild("Action")
local rCrash = remotes:WaitForChild("CarCrash")
local rRagdoll = remotes:WaitForChild("Ragdoll")
local rNotify = remotes:WaitForChild("Notify")
local cam = workspace.CurrentCamera
local World = workspace:WaitForChild("CrashYard")

local function hyp(a, b)
	return math.sqrt(a * a + b * b)
end

---------------------------------------------------------------- UI helpers
local INK = Color3.fromRGB(244, 247, 251)
local DIM = Color3.fromRGB(170, 180, 195)
local ACC = hex("#5ee1ff")
local ACC2 = hex("#8a7dff")
local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function glass(props, parent)
	local f = new("Frame", props, parent)
	f.BackgroundColor3 = hex("#0c1018")
	f.BackgroundTransparency = props.BackgroundTransparency or 0.3
	new("UICorner", { CornerRadius = UDim.new(0, 16) }, f)
	new("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.82, Thickness = 1 }, f)
	return f
end
local function text(props, parent)
	local t = new("TextLabel", {
		BackgroundTransparency = 1,
		TextColor3 = INK,
		Font = Enum.Font.GothamMedium,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
	for k, v in props do
		t[k] = v
	end
	return t
end
local function bar(parent, y, label, c1, c2)
	text({ Text = label, Position = UDim2.fromOffset(16, y), Size = UDim2.fromOffset(160, 14), TextSize = 11, TextColor3 = DIM }, parent)
	local bg = new("Frame", { Position = UDim2.fromOffset(16, y + 17), Size = UDim2.new(1, -70, 0, 8), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.88 }, parent)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, bg)
	local fill = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, bg)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
	new("UIGradient", { Color = ColorSequence.new(c1, c2) }, fill)
	local num = text({ Position = UDim2.new(1, -48, 0, y + 10), Size = UDim2.fromOffset(36, 20), TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold, TextSize = 15 }, parent)
	return fill, num
end

---------------------------------------------------------------- HUD
local gui = new("ScreenGui", { Name = "CrashYardHUD", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, plr:WaitForChild("PlayerGui"))

local hurtFx = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = hex("#c80a1e"), BackgroundTransparency = 1, BorderSizePixel = 0 }, gui)
new("UIGradient", {
	Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 1), NumberSequenceKeypoint.new(1, 0) }),
}, hurtFx)

-- top-left: health, car condition, chips
local hud = glass({ Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(250, 136) }, gui)
local hpFill, hpNum = bar(hud, 12, "HEALTH", hex("#ff5d6c"), hex("#ffa07a"))
local dmFill, dmNum = bar(hud, 50, "CAR CONDITION", ACC, ACC2)
local chips = text({ Position = UDim2.fromOffset(16, 90), Size = UDim2.new(1, -32, 0, 18), TextSize = 13, RichText = true }, hud)
local fuelTxt = text({ Position = UDim2.fromOffset(16, 110), Size = UDim2.new(1, -32, 0, 18), TextSize = 13, RichText = true }, hud)

-- top-right: mini-map and clock
local MW = 200
local MH = math.floor(MW * Sh.WH / Sh.WW)
local mapF = glass({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(MW + 12, MH + 12), BackgroundTransparency = 0.2 }, gui)
local map = new("Frame", { Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(MW, MH), BackgroundColor3 = hex("#2a2d30"), ClipsDescendants = true }, mapF)
new("UICorner", { CornerRadius = UDim.new(0, 10) }, map)
local KCOL = { R = "#4d7a3a", P = "#3f8a3a", C = "#8f8d87", D = "#6f6d68", Z = "#a5a39b", H = "#c75050" }
for i = 0, Sh.NBX - 1 do
	for j = 0, Sh.NBY - 1 do
		local bx, by = Sh.blockOrigin(i, j)
		new("Frame", {
			Position = UDim2.fromScale(bx / Sh.WW, by / Sh.WH),
			Size = UDim2.fromScale(Sh.BW / Sh.WW, Sh.BH / Sh.WH),
			BackgroundColor3 = hex(KCOL[Sh.kind(i, j)]),
			BorderSizePixel = 0,
		}, map)
	end
end
local function mapPos(x, z)
	return UDim2.fromScale(x / Sh.WW, z / Sh.WH)
end
local pumpsF = World:WaitForChild("City"):WaitForChild("Pumps", 30)
if pumpsF then
	task.defer(function()
		for _, p in pumpsF:GetChildren() do
			local d = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = mapPos(p.Position.X / S, p.Position.Z / S), Size = UDim2.fromOffset(7, 7), BackgroundColor3 = hex("#4ad07a"), BorderSizePixel = 0, ZIndex = 3 }, map)
			new("UICorner", { CornerRadius = UDim.new(1, 0) }, d)
		end
	end)
end
local others = {}
local arrow = text({ AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(16, 16), Text = "▲", TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = ACC, ZIndex = 5, TextStrokeTransparency = 0.3 }, map)
local clock = text({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, MH + 34), Size = UDim2.fromOffset(MW + 12, 22), TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBold, TextSize = 15 }, gui)

-- bottom-right: speedometer
local speedo = glass({ AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -18, 1, -18), Size = UDim2.fromOffset(140, 140), Visible = false }, gui)
speedo:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
local spdNum = text({ Size = UDim2.new(1, 0, 0, 50), Position = UDim2.fromOffset(0, 38), TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBlack, TextSize = 44, Text = "0" }, speedo)
text({ Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 88), TextXAlignment = Enum.TextXAlignment.Center, TextSize = 11, TextColor3 = DIM, Text = "KM/H" }, speedo)

-- bottom-left: driving pay panel and money feed
local drv = glass({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, -20), Size = UDim2.fromOffset(200, 82), Visible = false }, gui)
local drvMult = text({ Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 26), Font = Enum.Font.GothamBlack, TextSize = 22, RichText = true }, drv)
local drvLine = text({ Position = UDim2.fromOffset(14, 38), Size = UDim2.new(1, -28, 0, 36), TextSize = 12, TextColor3 = DIM, TextYAlignment = Enum.TextYAlignment.Top }, drv)
local limit = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.fromOffset(46, 46), BackgroundColor3 = Color3.new(1, 1, 1) }, drv)
new("UICorner", { CornerRadius = UDim.new(1, 0) }, limit)
new("UIStroke", { Color = hex("#d6222a"), Thickness = 5 }, limit)
local limitTxt = text({ Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBlack, TextSize = 17, TextColor3 = hex("#111111") }, limit)
local feedF = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, -112), Size = UDim2.fromOffset(320, 200), BackgroundTransparency = 1 }, gui)
new("UIListLayout", { VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, feedF)

-- centre: hint, toast, pump
local hint = glass({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.fromOffset(420, 38) }, gui)
hint:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
local hintTxt = text({ Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = DIM, RichText = true }, hint)
local toastF = glass({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), Size = UDim2.fromOffset(420, 36), Visible = false }, gui)
toastF:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
local toastTxt = text({ Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBold, TextSize = 13 }, toastF)
local pump = glass({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -140), Size = UDim2.fromOffset(250, 110), Visible = false }, gui)
text({ Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 14), TextXAlignment = Enum.TextXAlignment.Center, TextSize = 11, TextColor3 = DIM, Text = "UNLEADED  ·  REGULAR" }, pump)
local pumpGal = text({ Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 34), TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBlack, TextSize = 28, TextColor3 = hex("#6dff9a") }, pump)
local pumpCost = text({ Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 0, 30), TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBlack, TextSize = 24 }, pump)
local pumpSub = text({ Position = UDim2.fromOffset(0, 88), Size = UDim2.new(1, 0, 0, 14), TextXAlignment = Enum.TextXAlignment.Center, TextSize = 11, TextColor3 = DIM }, pump)

-- help card
local help = glass({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(400, 430), BackgroundTransparency = 0.15 }, gui)
text({ Position = UDim2.fromOffset(28, 22), Size = UDim2.new(1, -56, 0, 40), Text = "CRASH YARD", Font = Enum.Font.GothamBlack, TextSize = 36 }, help)
text({ Position = UDim2.fromOffset(28, 64), Size = UDim2.new(1, -56, 0, 20), Text = "Drive, crash, fight, survive. The city never sleeps.", TextSize = 13, TextColor3 = DIM }, help)
local KEYS = {
	{ "W A S D", "Drive / walk" },
	{ "Space", "Handbrake" },
	{ "Shift", "Run" },
	{ "E", "Get in or out of a car" },
	{ "Q", "Bail out of a moving car" },
	{ "J / Left click", "Punch" },
	{ "K / Right click", "Kick" },
	{ "F", "Refuel at a gas pump" },
	{ "T", "Roadside assist (out of fuel)" },
	{ "Mouse wheel", "Zoom the car camera" },
	{ "R", "Start over" },
	{ "H", "Show or hide this card" },
}
for k, row in KEYS do
	text({ Position = UDim2.fromOffset(28, 92 + k * 24), Size = UDim2.fromOffset(140, 20), Text = row[1], Font = Enum.Font.GothamBold, TextSize = 13 }, help)
	text({ Position = UDim2.fromOffset(170, 92 + k * 24), Size = UDim2.fromOffset(210, 20), Text = row[2], TextSize = 13, TextColor3 = DIM }, help)
end
task.delay(12, function()
	help.Visible = false
end)

-- death screen
local over = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = hex("#3c0008"), BackgroundTransparency = 0.35, Visible = false, ZIndex = 20 }, gui)
text({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromOffset(600, 80), Text = "YOU DIED", TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBlack, TextSize = 64, ZIndex = 21 }, over)
text({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.55), Size = UDim2.fromOffset(600, 24), Text = "Press R to start over", TextXAlignment = Enum.TextXAlignment.Center, TextSize = 16, TextColor3 = DIM, ZIndex = 21 }, over)

local toastToken = 0
local function toast(msg, dur)
	toastToken += 1
	local my = toastToken
	toastTxt.Text = msg
	toastF.Size = UDim2.fromOffset(math.max(220, #msg * 8 + 40), 36)
	toastF.Visible = true
	task.delay(dur or 3, function()
		if toastToken == my then
			toastF.Visible = false
		end
	end)
end
local feedN = 0
local function feed(msg, cls)
	feedN += 1
	local good = cls == "g"
	local f = glass({ Size = UDim2.fromOffset(math.max(120, #msg * 8 + 28), 28), LayoutOrder = feedN, BackgroundTransparency = 0.25 }, feedF)
	f:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
	f:FindFirstChildOfClass("UIStroke").Color = good and hex("#6dff9a") or hex("#ff6450")
	f:FindFirstChildOfClass("UIStroke").Transparency = 0.5
	text({ Size = UDim2.fromScale(1, 1), Text = msg, TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = good and hex("#6dff9a") or hex("#ff8a7a") }, f)
	local kids = {}
	for _, c in feedF:GetChildren() do
		if c:IsA("Frame") then
			table.insert(kids, c)
		end
	end
	if #kids > 5 then
		table.sort(kids, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		kids[1]:Destroy()
	end
	task.delay(3.6, function()
		if f.Parent then
			f:Destroy()
		end
	end)
end

---------------------------------------------------------------- server messages
local shake = 0
rNotify.OnClientEvent:Connect(function(kind, msg, extra)
	if kind == "toast" then
		toast(msg, 3.8)
	elseif kind == "feed" then
		feed(msg, extra)
	elseif kind == "shake" then
		shake = math.max(shake, extra or 0.5)
	elseif kind == "hurt" then
		shake = math.max(shake, extra or 0.3)
		hurtFx.BackgroundTransparency = 0.35
		TweenService:Create(hurtFx, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
	end
end)

---------------------------------------------------------------- character, ragdoll
local ragdolled = false
local function charParts()
	local ch = plr.Character
	return ch, ch and ch:FindFirstChildOfClass("Humanoid"), ch and ch:FindFirstChild("HumanoidRootPart")
end
rRagdoll.OnClientEvent:Connect(function(on, vel)
	local ch, hum = charParts()
	if not ch or not hum then
		return
	end
	if on then
		ragdolled = true
		if hum.Health > 0 then
			hum:ChangeState(Enum.HumanoidStateType.Physics)
		end
		for _, p in ch:GetDescendants() do
			if p:IsA("BasePart") then
				if p:GetAttribute("CYColC") == nil then
					p:SetAttribute("CYColC", p.CanCollide)
				end
				p.CanCollide = p.Name ~= "HumanoidRootPart"
				if vel then
					p.AssemblyLinearVelocity = vel + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * S
				end
			end
		end
	else
		ragdolled = false
		for _, p in ch:GetDescendants() do
			if p:IsA("BasePart") and p:GetAttribute("CYColC") ~= nil then
				p.CanCollide = p:GetAttribute("CYColC")
				p:SetAttribute("CYColC", nil)
			end
		end
		hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end)
local function onCharacter(ch)
	ragdolled = false
	over.Visible = false
	local hum = ch:WaitForChild("Humanoid")
	hum.Died:Connect(function()
		over.Visible = true
	end)
end
if plr.Character then
	task.spawn(onCharacter, plr.Character)
end
plr.CharacterAdded:Connect(onCharacter)

---------------------------------------------------------------- input
local function down(...)
	for _, k in { ... } do
		if UIS:IsKeyDown(k) then
			return 1
		end
	end
	return 0
end
local KC = Enum.KeyCode
UIS.InputBegan:Connect(function(input, processed)
	if processed or UIS:GetFocusedTextBox() then
		return
	end
	local k = input.KeyCode
	local t = input.UserInputType
	if k == KC.E then
		rAction:FireServer("e")
	elseif k == KC.J or t == Enum.UserInputType.MouseButton1 then
		rAction:FireServer("attack", "p")
	elseif k == KC.K or t == Enum.UserInputType.MouseButton2 then
		rAction:FireServer("attack", "k")
	elseif k == KC.Q then
		rAction:FireServer("eject")
	elseif k == KC.F then
		rAction:FireServer("fuel")
	elseif k == KC.T then
		rAction:FireServer("roadside")
	elseif k == KC.R then
		rAction:FireServer("respawn")
	elseif k == KC.H then
		help.Visible = not help.Visible
	end
end)
local zoom = 1
UIS.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		zoom = math.clamp(zoom * (input.Position.Z < 0 and 1.08 or 0.92), 0.6, 2)
	end
end)

---------------------------------------------------------------- driving
local car = { root = nil } -- state of the car you are in
local lastCrash = 0
local function seatedRoot()
	local _, _, hrp = charParts()
	local w = hrp and hrp:FindFirstChild("CYSeatWeld")
	return w and w.Part0
end
local function setTails(model, on)
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p.Name == "Tail" then
			p.Material = on and Enum.Material.Neon or Enum.Material.SmoothPlastic
		end
	end
end
RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 0.1)
	local root = seatedRoot()
	if root ~= car.root then
		car = { root = root, w = 0, frames = 0, braking = false }
	end
	local _, hum = charParts()
	if root and root.Parent and hum and hum.Health > 0 then
		local model = root.Parent
		hum.Sit = true
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		local typing = UIS:GetFocusedTextBox() ~= nil
		local inp = {
			th = typing and 0 or (down(KC.W, KC.Up) - down(KC.S, KC.Down)),
			st = typing and 0 or (down(KC.D, KC.Right) - down(KC.A, KC.Left)),
			hb = not typing and UIS:IsKeyDown(KC.Space),
			hold = false,
		}
		car.dmg = model:GetAttribute("Damage") or 0
		car.fuel = model:GetAttribute("Fuel")
		local brake, _, j = Sh.stepCar(root, car, inp, dt)
		car.frames += 1
		if j > 3.2 and car.frames > 20 and os.clock() - lastCrash > 0.15 then
			lastCrash = os.clock()
			rCrash:FireServer(j)
		end
		if brake ~= car.braking then
			car.braking = brake
			setTails(model, brake)
		end
	elseif hum then
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		if not ragdolled and hum.Health > 0 then
			hum.WalkSpeed = (UIS:IsKeyDown(KC.LeftShift) or UIS:IsKeyDown(KC.RightShift)) and 6.5 * S or 3.3 * S
		end
	end
end)

-- chase camera while driving
local camPos
RunService:BindToRenderStep("CrashYardCam", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local root = car.root
	local _, hum = charParts()
	if root and root.Parent and hum and hum.Health > 0 then
		cam.CameraType = Enum.CameraType.Scriptable
		local look = root.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
		local target = root.Position - flat * 7.5 * S * zoom + Vector3.new(0, 2.8 * S * zoom, 0)
		camPos = camPos and camPos:Lerp(target, 1 - math.exp(-dt * 6)) or target
		local sh = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * shake * S
		cam.CFrame = CFrame.lookAt(camPos + sh, root.Position + Vector3.new(0, 1.2 * S, 0) + flat * 2 * S)
	elseif cam.CameraType == Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Custom
		if hum then
			cam.CameraSubject = hum
		end
		camPos = nil
	end
	shake = math.max(0, shake - dt * 1.6)
end)

---------------------------------------------------------------- per-frame HUD
local function money(n)
	local s = string.format("%.2f", n):gsub("%.00$", "")
	return s
end
local fuelWarn = 0
local hudT = 0
RunService.RenderStepped:Connect(function(dt)
	hudT -= dt
	if hudT > 0 then
		return
	end
	hudT = 0.08
	local _, hum, hrp = charParts()
	local ls = plr:FindFirstChild("leaderstats")
	local cash = ls and ls:FindFirstChild("Cash")
	local ko = ls and ls:FindFirstChild("K.O.")
	-- health
	local hp = hum and math.max(0, hum.Health) or 0
	hpFill.Size = UDim2.fromScale(math.clamp(hp / 100, 0, 1), 1)
	hpNum.Text = tostring(math.ceil(hp))
	chips.Text = string.format("K.O. <b>%d</b>     $ <b>%s</b>", ko and ko.Value or 0, money(cash and cash.Value or 0))
	-- car
	local root = car.root
	local model = root and root.Parent
	local inCar = model ~= nil and hum ~= nil and hum.Health > 0
	speedo.Visible = inCar
	drv.Visible = inCar
	if inCar then
		local dmg = model:GetAttribute("Damage") or 0
		dmFill.Size = UDim2.fromScale(math.clamp(1 - dmg, 0, 1), 1)
		dmNum.Text = tostring(math.max(0, math.round((1 - dmg) * 100)))
		local v = root.AssemblyLinearVelocity
		spdNum.Text = tostring(math.round(hyp(v.X, v.Z) / S * 3.6))
		local fuel, tank = model:GetAttribute("Fuel") or 0, model:GetAttribute("Tank") or 14
		local pc = fuel / tank
		local col = fuel <= 0 and "#ff4a3a" or (pc < 0.2 and "#ffb347" or "#4ad07a")
		fuelTxt.Text = string.format('FUEL <font color="%s"><b>%s</b></font>  %.1f gal', col, string.rep("|", math.round(pc * 20)), fuel)
		if fuel <= 0 and fuelWarn ~= 2 then
			fuelWarn = 2
			toast("Out of fuel. The engine cuts out.", 4.2)
		elseif fuel > 0 and fuel < 2.5 and fuelWarn == 0 then
			fuelWarn = 1
			toast("Low fuel", 2.8)
		elseif fuel >= 3.5 then
			fuelWarn = 0
		end
		local mult = plr:GetAttribute("DrvMult") or 1
		local streak = plr:GetAttribute("DrvStreak") or 0
		local trip = plr:GetAttribute("DrvTrip") or 0
		drvMult.Text = string.format('<font size="10" color="#aab4c3">DRIVING  </font>x%.2f', mult)
		drvLine.Text = string.format("Clean streak  %d:%02d\nTrip  %s $%s", math.floor(streak / 60), math.floor(streak % 60), trip >= 0 and "+" or "-", money(math.abs(trip)))
		limitTxt.Text = tostring(plr:GetAttribute("SpeedLimit") or 70)
	else
		dmFill.Size = UDim2.fromScale(0, 1)
		dmNum.Text = "-"
		fuelTxt.Text = ""
	end
	-- pump
	local fueling = plr:GetAttribute("Fueling") == true
	pump.Visible = inCar and fueling
	if pump.Visible then
		pumpGal.Text = string.format("%.2f gal", plr:GetAttribute("FuelGal") or 0)
		pumpCost.Text = string.format("$%.2f", plr:GetAttribute("FuelCost") or 0)
		pumpSub.Text = string.format("$%.2f per gallon  ·  F to stop", plr:GetAttribute("FuelPrice") or 0)
	end
	-- hint
	local h = ""
	if not hum or hum.Health <= 0 then
		h = ""
	elseif inCar then
		local dmg = model:GetAttribute("Damage") or 0
		local fuel = model:GetAttribute("Fuel") or 1
		local tank = model:GetAttribute("Tank") or 14
		local slow = hyp(root.AssemblyLinearVelocity.X, root.AssemblyLinearVelocity.Z) / S < 1.2
		local nearPump
		if pumpsF then
			for _, p in pumpsF:GetChildren() do
				if hyp(p.Position.X - root.Position.X, p.Position.Z - root.Position.Z) / S < 3.8 then
					nearPump = p
				end
			end
		end
		if fueling then
			h = "<b>F</b>  stop fueling"
		elseif nearPump and slow then
			h = fuel >= tank - 0.05 and "Tank is full" or string.format("<b>F</b>  refuel  ·  $%.2f / gal", nearPump:GetAttribute("Price") or 0)
		elseif dmg >= 1 then
			h = "Car wrecked  ·  <b>E</b> get out and find another car"
		elseif fuel <= 0 then
			h = "Out of fuel  ·  <b>T</b> call roadside assist"
		elseif fuel < tank * 0.2 then
			h = "Low fuel  ·  head to a gas station (green dots on the map)"
		else
			h = "<b>E</b> get out   ·   <b>Q</b> bail out   ·   <b>Space</b> handbrake"
		end
	elseif hrp then
		local near
		for _, m in World.Cars:GetChildren() do
			local hull = m:FindFirstChild("Hull")
			if hull and not m:GetAttribute("HasDriver") then
				local lp = hull.CFrame:PointToObjectSpace(hrp.Position) / S
				local ox = math.max(0, math.abs(lp.X) - Sh.CAR_HALF_W)
				local oz = math.max(0, math.abs(lp.Z) - Sh.CAR_HALF_L)
				if hyp(ox, oz) < 2.4 then
					near = m
				end
			end
		end
		if ragdolled then
			h = "Ouch..."
		elseif near then
			h = (near:GetAttribute("Damage") or 0) >= 1 and "This car is wrecked" or "<b>E</b>  get in"
		else
			h = "<b>J</b> punch   ·   <b>K</b> kick   ·   <b>Shift</b> run   ·   <b>H</b> help"
		end
	end
	hintTxt.Text = h
	hint.Visible = h ~= ""
	hint.Size = UDim2.fromOffset(math.max(200, #h * 7), 38)
	-- clock
	local ct = Lighting.ClockTime
	clock.Text = string.format("%02d:%02d", math.floor(ct), math.floor((ct % 1) * 60))
	-- mini-map
	local me = (inCar and root) or hrp
	if me then
		local lv = me.CFrame.LookVector
		arrow.Position = mapPos(me.Position.X / S, me.Position.Z / S)
		arrow.Rotation = math.deg(math.atan2(lv.X, -lv.Z))
	end
	for _, o in Players:GetPlayers() do
		if o ~= plr then
			local r = o.Character and o.Character:FindFirstChild("HumanoidRootPart")
			local d = others[o]
			if r then
				if not d then
					d = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(7, 7), BackgroundColor3 = hex("#ffc24a"), BorderSizePixel = 0, ZIndex = 4 }, map)
					new("UICorner", { CornerRadius = UDim.new(1, 0) }, d)
					others[o] = d
				end
				d.Position = mapPos(r.Position.X / S, r.Position.Z / S)
			elseif d then
				d:Destroy()
				others[o] = nil
			end
		end
	end
	for o, d in others do
		if not o.Parent then
			d:Destroy()
			others[o] = nil
		end
	end
end)
