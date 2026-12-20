--[[
	CrashYardServer  (Script)
	Put this in:  ServerScriptService

	Builds the city, runs traffic, traffic lights, crash-test-dummy pedestrians,
	fighting, ragdolls, car damage, fuel, gas stations and the money system.
	Needs the ModuleScript  ReplicatedStorage.CrashYardShared.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")
local PhysicsService = game:GetService("PhysicsService")
local TweenService = game:GetService("TweenService")
local DataStoreService = game:GetService("DataStoreService")

local Sh = require(RS:WaitForChild("CrashYardShared"))
local S = Sh.S
local hex = Sh.hex
local rnd = math.random
local WW, WH, R, BW, BH = Sh.WW, Sh.WH, Sh.R, Sh.BW, Sh.BH
local RX, RY = Sh.RX, Sh.RY

local function V(x, y, z)
	return Vector3.new(x * S, y * S, z * S)
end
local function pick(t)
	return t[rnd(1, #t)]
end
local function hyp(a, b)
	return math.sqrt(a * a + b * b)
end
local function round2(n)
	return math.round(n * 100) / 100
end
local function flatSpeed(part) -- m/s
	local v = part.AssemblyLinearVelocity
	return hyp(v.X, v.Z) / S
end

Players.CharacterAutoLoads = false

---------------------------------------------------------------- remotes
local remotes = Instance.new("Folder")
remotes.Name = "CrashYardRemotes"
local function RE(n)
	local r = Instance.new("RemoteEvent")
	r.Name = n
	r.Parent = remotes
	return r
end
local rAction = RE("Action") -- client -> server: action name, arg
local rCrash = RE("CarCrash") -- client -> server: impact speed of the car you drive
local rRagdoll = RE("Ragdoll") -- server -> client: on, launch velocity
local rNotify = RE("Notify") -- server -> client: kind, text, style
remotes.Parent = RS

local function toast(plr, text)
	rNotify:FireClient(plr, "toast", text)
end
local function feed(plr, text, cls)
	rNotify:FireClient(plr, "feed", text, cls)
end

---------------------------------------------------------------- collision groups
pcall(function()
	PhysicsService:RegisterCollisionGroup("CYRiders")
end)
PhysicsService:CollisionGroupSetCollidable("CYRiders", "Default", false)
PhysicsService:CollisionGroupSetCollidable("CYRiders", "CYRiders", false)

---------------------------------------------------------------- folders
local old = workspace:FindFirstChild("CrashYard")
if old then
	old:Destroy()
end
local World = Instance.new("Folder")
World.Name = "CrashYard"
World.Parent = workspace
local function folder(name, parent)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end
local City = folder("City", World)
local Marks = folder("Markings", City)
local Signals = folder("Signals", City)
local PumpsF = folder("Pumps", City)
local CarsF = folder("Cars", World)
local PeopleF = folder("People", World)

---------------------------------------------------------------- part helpers (metres)
local M = Enum.Material
local function P(parent, cx, cy, cz, sx, sy, sz, color, mat, collide)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = Vector3.new(sx * S, sy * S, sz * S)
	p.CFrame = CFrame.new(cx * S, cy * S, cz * S)
	p.Color = typeof(color) == "string" and hex(color) or color
	p.Material = mat or M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = collide ~= false
	if collide == false then
		p.CanTouch = false
		p.CanQuery = false
	end
	p.Parent = parent
	return p
end
local function Cyl(parent, cx, cy, cz, d, h, color, mat, collide)
	local p = P(parent, cx, cy, cz, h, d, d, color, mat, collide)
	p.Shape = Enum.PartType.Cylinder
	p.CFrame = CFrame.new(cx * S, cy * S, cz * S) * CFrame.Angles(0, 0, math.pi / 2)
	return p
end
local function Ball(parent, cx, cy, cz, d, color, mat, collide)
	local p = P(parent, cx, cy, cz, d, d, d, color, mat, collide)
	p.Shape = Enum.PartType.Ball
	return p
end
-- part placed relative to a base CFrame (studs), offsets in metres
local function PR(parent, base, ox, oy, oz, sx, sy, sz, color, mat, collide)
	local p = P(parent, 0, 0, 0, sx, sy, sz, color, mat, collide)
	p.CFrame = base * CFrame.new(ox * S, oy * S, oz * S)
	return p
end
local function sign(parent, cx, cy, cz, w, h, bg, lines, face, ry)
	local p = P(parent, cx, cy, cz, w, h, 0.1, bg, M.SmoothPlastic, false)
	if ry then
		p.CFrame = p.CFrame * CFrame.Angles(0, ry, 0)
	end
	for _, f in face do
		local g = Instance.new("SurfaceGui")
		g.Face = f
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 40
		g.LightInfluence = 0
		g.Parent = p
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.TextColor3 = Color3.new(1, 1, 1)
		t.Font = Enum.Font.GothamBlack
		t.TextScaled = true
		t.Text = lines
		t.Parent = g
	end
	return p
end

local GREENS = { "#3f6b36", "#4d7a3a", "#587f3a", "#3a6a46", "#66883e" }
local SID = { "#d8d2c4", "#b9c7cf", "#c9a98b", "#8aa08a", "#d9c27a", "#b08a7a", "#e2e2dc", "#7f93a6", "#a9b9a1" }
local ROOFC = { "#5b4a44", "#3f4448", "#6b3b34", "#4a4f45", "#2f3a4a" }
local DOORC = { "#7a1f1f", "#1f3f6a", "#2f5d3a", "#c79a2d", "#2a2a2a", "#5a2f6b" }
local FLC = { "#e8453c", "#f2c230", "#f08ab4", "#f4f4f4", "#a070e0", "#ff8a2a" }
local AWN = { "#9c2b2b", "#2c5d8f", "#2f6b4a", "#c79a2d", "#5a2f6b" }
local STY = {
	{ base = "#9b5b46", mat = M.Brick, frame = "#e6e1d6", glass = "#2b3d52" },
	{ base = "#bcb9b1", mat = M.Concrete, frame = "#8e8c86", glass = "#33495c" },
	{ base = "#58788f", mat = M.SmoothPlastic, frame = "#1d252c", glass = "#7fa4c2" },
	{ base = "#cdbd9f", mat = M.Sandstone, frame = "#f1eadb", glass = "#2c3b4b" },
}

local WINDOWS = {} -- glass parts that light up at night
local LAMPS = {} -- PointLights on at night
local PUMPS = {} -- { part, x, z, price }
local HOSP = {}

---------------------------------------------------------------- ground, world edge, road markings
P(City, WW / 2, -0.5, WH / 2, WW + 40, 1, WH + 40, "#2a2d30", M.Asphalt, true)
for _, w in { { WW / 2, -0.5, WW + 2, 1 }, { WW / 2, WH + 0.5, WW + 2, 1 } } do
	P(City, w[1], 20, w[2], w[3], 40, w[4], "#000000", M.SmoothPlastic, true).Transparency = 1
end
for _, w in { { -0.5, WH / 2 }, { WW + 0.5, WH / 2 } } do
	P(City, w[1], 20, w[2], 1, 40, WH + 2, "#000000", M.SmoothPlastic, true).Transparency = 1
end

local function nearAny(v, list, d)
	for _, c in list do
		if math.abs(v - c) < d then
			return true
		end
	end
	return false
end
for _, x in RX do
	local z = 1.5
	while z < WH - 1.5 do
		if not nearAny(z, RY, R / 2 + 1.5) then
			P(Marks, x, 0.01, z, 0.22, 0.02, 3, "#bfa93f", M.SmoothPlastic, false).CastShadow = false
		end
		z += 6
	end
end
for _, z in RY do
	local x = 1.5
	while x < WW - 1.5 do
		if not nearAny(x, RX, R / 2 + 1.5) then
			P(Marks, x, 0.01, z, 3, 0.02, 0.22, "#bfa93f", M.SmoothPlastic, false).CastShadow = false
		end
		x += 6
	end
end
-- zebra crossings on every approach
for _, X in RX do
	for _, Z in RY do
		for s = -4, 4, 2 do
			local spots = {
				{ X + s, Z - R / 2 - 1.8, 0.9, 2.8 },
				{ X + s, Z + R / 2 + 1.8, 0.9, 2.8 },
				{ X - R / 2 - 1.8, Z + s, 2.8, 0.9 },
				{ X + R / 2 + 1.8, Z + s, 2.8, 0.9 },
			}
			for _, q in spots do
				if q[1] > 0 and q[1] < WW and q[2] > 0 and q[2] < WH then
					P(Marks, q[1], 0.012, q[2], q[3], 0.02, q[4], "#ebebe1", M.SmoothPlastic, false).CastShadow = false
				end
			end
		end
	end
end

---------------------------------------------------------------- street furniture
local function tree(parent, x, z, s, collide)
	Cyl(parent, x, 1.3 * s, z, 0.38 * s, 2.6 * s, "#4a3626", M.Wood, collide)
	local c = pick(GREENS)
	Ball(parent, x, 3.9 * s, z, 3.2 * s, c, M.Grass, false)
	Ball(parent, x + 0.6 * s, 3.2 * s, z - 0.3 * s, 2.2 * s, c, M.Grass, false)
	if s > 1 then
		Ball(parent, x - 0.7 * s, 3.4 * s, z + 0.4 * s, 2.3 * s, pick(GREENS), M.Grass, false)
	end
end
local function streetLamp(parent, x, z, h)
	h = h or 6
	Cyl(parent, x, h / 2, z, 0.18, h, "#4b4f55", M.Metal, true)
	local head = P(parent, x, h + 0.05, z, 0.9, 0.14, 0.4, "#fff2c6", M.SmoothPlastic, false)
	local l = Instance.new("PointLight")
	l.Range = 40
	l.Brightness = 1.3
	l.Color = hex("#ffd9a0")
	l.Enabled = false
	l.Parent = head
	table.insert(LAMPS, { head = head, light = l })
end
local function bush(parent, x, z, s)
	Ball(parent, x, 0.45 * s, z, 1.2 * s, pick(GREENS), M.Grass, false)
	if rnd() < 0.35 then
		Ball(parent, x + 0.3 * s, 0.75 * s, z + 0.1 * s, 0.4 * s, pick(FLC), M.SmoothPlastic, false)
	end
end
local function bench(parent, px, pz, fx, fz)
	local base = CFrame.lookAt(V(px, 0, pz), V(px + fx, 0, pz + fz))
	PR(parent, base, 0, 0.46, 0, 1.8, 0.08, 0.5, "#7a5a3a", M.Wood, true)
	PR(parent, base, 0, 0.78, 0.23, 1.8, 0.5, 0.06, "#7a5a3a", M.Wood, false)
	PR(parent, base, -0.8, 0.23, 0, 0.08, 0.46, 0.45, "#333333", M.Metal, false)
	PR(parent, base, 0.8, 0.23, 0, 0.08, 0.46, 0.45, "#333333", M.Metal, false)
end
local dn = 0
local function deco(parent, x, z)
	dn += 1
	if dn % 2 == 1 then
		streetLamp(parent, x, z)
	else
		tree(parent, x, z, 0.9 + rnd() * 0.4, true)
	end
end

---------------------------------------------------------------- commercial / downtown buildings
local function windowBands(parent, cx, cz, bw, bd, y0, y1, glass)
	local y = y0
	while y + 1.6 < y1 do
		local b = P(parent, cx, y + 0.8, cz, bw + 0.08, 1.5, bd + 0.08, glass, M.Glass, false)
		b.CastShadow = false
		b:SetAttribute("DayColor", b.Color)
		table.insert(WINDOWS, b)
		y += 3
	end
end
local function lot(parent, x, z, w, d, h, si)
	local st = STY[si]
	local cx, cz, ww = x + w / 2, z + d / 2, w - 0.04
	P(parent, cx, h / 2, cz, ww, h, d, st.base, st.mat, true)
	P(parent, cx, 1.7, cz, ww + 0.1, 3.4, d + 0.1, "#1a2733", M.Glass, false)
	P(parent, cx, 3.5, cz, ww + 0.3, 0.28, d + 0.4, st.frame, M.SmoothPlastic, false)
	windowBands(parent, cx, cz, ww, d, 4.6, h - 0.6, st.glass)
	P(parent, cx, h + 0.35, cz, ww + 0.3, 0.7, d + 0.3, "#8a8e92", M.Concrete, false)
	local top, aw, ad = h, ww, d
	if h >= 30 then
		local tier = 6 * rnd(1, 2)
		aw, ad = ww - 4, d - 4
		P(parent, cx, h + tier / 2, cz, aw, tier, ad, st.base, st.mat, true)
		windowBands(parent, cx, cz, aw, ad, h + 1, h + tier - 0.6, st.glass)
		top = h + tier
		P(parent, cx, top + 0.35, cz, aw + 0.3, 0.7, ad + 0.3, "#8a8e92", M.Concrete, false)
	end
	for _ = 1, 2 do
		local hh = 1.1 + rnd() * 0.6
		P(parent, cx + (rnd() - 0.5) * (aw - 5), top + hh / 2, cz + (rnd() - 0.5) * (ad - 5), 2 + rnd() * 1.5, hh, 2 + rnd() * 1.5, "#8a8e93", M.Metal, false)
	end
	if top >= 36 then
		Cyl(parent, cx - aw * 0.3, top + 3, cz + ad * 0.2, 0.1, 6, "#555555", M.Metal, false)
	end
	-- doors and awnings on both street faces
	for _, sd in { -1, 1 } do
		local fz = sd > 0 and z + d or z
		local dx = (rnd() - 0.5) * math.max(0, ww - 3.8)
		local ac = pick(AWN)
		P(parent, cx + dx, 1.4, fz + sd * 0.08, 2, 2.8, 0.1, "#2a2c30", M.SmoothPlastic, false)
		P(parent, cx + dx, 1.3, fz + sd * 0.14, 1.6, 2.5, 0.05, "#0b1620", M.Glass, false)
		P(parent, cx + dx, 3.05, fz + sd * 0.75, 3.4, 0.08, 1.5, ac, M.Fabric, false)
	end
end
local function buildBlock(parent, bx, by, kind)
	local w, d, x0, z0 = BW - 6, BH - 6, bx + 3, by + 3
	local n = rnd() < 0.5 and 2 or 3
	local cuts = n == 2 and { 0.36 + 0.28 * rnd() } or { 0.27 + 0.1 * rnd(), 0.6 + 0.12 * rnd() }
	local xs = { 0 }
	for _, c in cuts do
		table.insert(xs, c * w)
	end
	table.insert(xs, w)
	local ps, ph = -1, 0
	for q = 1, n do
		local si, h
		repeat
			si = rnd(1, 4)
		until si ~= ps
		repeat
			h = (kind == "D" and 24 or 12) + 6 * rnd(0, 5)
		until math.abs(h - ph) >= 6
		ps, ph = si, h
		lot(parent, x0 + xs[q], z0, xs[q + 1] - xs[q], d, h, si)
	end
end

---------------------------------------------------------------- residential
local HOUSEWIN = {}
local function house(parent, lx, zS, sgn, lw, ld, edge)
	local two = rnd() < 0.4
	local garage = rnd() < 0.55
	local gs = rnd() < 0.5 and -1 or 1
	local w, d = 5.4 + rnd(), 4.6 + rnd() * 0.6
	local vf = 2 + rnd() * 0.4
	local gw = 3.2
	local tw = w + (garage and gw or 0)
	local us = (lw - tw) / 2
	local uh = us + ((garage and gs < 0) and gw or 0)
	local ug = garage and (gs < 0 and us or us + w) or 0
	local H = two and 5.6 or 3
	local rh = 1.7 + rnd() * 0.6
	local siding, roofc, doorc, trim = pick(SID), pick(ROOFC), pick(DOORC), "#f2f2ee"
	local function Z(v)
		return zS + sgn * v
	end
	local function X(u)
		return lx + u
	end
	local cxh, czh, zf = X(uh + w / 2), Z(vf + d / 2), Z(vf)
	P(parent, cxh, 0.25, czh, w + 0.2, 0.5, d + 0.2, "#8a8780", M.Concrete, true)
	P(parent, cxh, 0.5 + H / 2, czh, w, H, d, siding, M.WoodPlanks, true)
	-- gable roof: two wedges, ridge along the street
	local dd = d + 1
	for _, side in { -1, 1 } do
		local wp = Instance.new("WedgePart")
		wp.Anchored = true
		wp.Size = Vector3.new((w + 1) * S, rh * S, (dd / 2) * S)
		local cf = CFrame.new(cxh * S, (0.5 + H + rh / 2) * S, (czh + side * dd / 4) * S)
		if side == 1 then
			cf = cf * CFrame.Angles(0, math.pi, 0)
		end
		wp.CFrame = cf
		wp.Color = hex(roofc)
		wp.Material = M.Slate
		wp.Parent = parent
	end
	P(parent, cxh + w * 0.25, 0.5 + H + rh * 0.55, czh - sgn * d * 0.15, 0.7, 2.4, 0.7, "#8c5a48", M.Brick, false)
	-- door and step
	local du = uh + w * (rnd() < 0.5 and 0.28 or 0.72)
	local dx = X(du)
	P(parent, dx, 0.5 + 1.18, zf - sgn * 0.02, 1.25, 2.35, 0.08, trim, M.SmoothPlastic, false)
	P(parent, dx, 0.5 + 1.05, zf - sgn * 0.05, 0.95, 2.1, 0.1, doorc, M.SmoothPlastic, false)
	P(parent, dx, 0.12, zf - sgn * 0.6, 1.9, 0.25, 1.2, "#b5b2aa", M.Concrete, false)
	-- windows
	local function win(x, y, z)
		P(parent, x, y, z - sgn * 0.01, 1.35, 1.45, 0.06, trim, M.SmoothPlastic, false)
		local g = P(parent, x, y, z - sgn * 0.04, 1.05, 1.15, 0.1, "#4a6378", M.Glass, false)
		g:SetAttribute("DayColor", g.Color)
		table.insert(HOUSEWIN, g)
	end
	local wx = X((du < uh + w / 2) and uh + w * 0.72 or uh + w * 0.28)
	win(wx, 2.1, zf)
	if two then
		win(wx, 4.7, zf)
		win(dx, 4.7, zf)
	end
	-- garage and driveway
	if garage then
		local gx = X(ug + gw / 2)
		local gd, vg = d - 0.6, vf - 0.3
		local gcz = Z(vg + gd / 2)
		P(parent, gx, 0.5 + 1.35, gcz, gw, 2.7, gd, siding, M.WoodPlanks, true)
		P(parent, gx, 0.5 + 2.8, gcz, gw + 0.3, 0.2, gd + 0.3, roofc, M.Slate, false)
		P(parent, gx, 0.5 + 1.1, Z(vg) - sgn * 0.04, 2.7, 2.2, 0.08, "#ece9e2", M.SmoothPlastic, false)
		local a, b = edge, Z(vg)
		P(parent, gx, 0.045, (a + b) / 2, 3, 0.07, math.abs(b - a), "#9d9b94", M.Concrete, false)
	end
	do
		local a, b = edge, zf - sgn * 1.2
		P(parent, dx, 0.045, (a + b) / 2, 1.2, 0.07, math.abs(b - a), "#b9b6ae", M.Concrete, false)
	end
	bush(parent, dx - 1.5, zf - sgn * 0.7, 0.9 + rnd() * 0.3)
	bush(parent, dx + 1.5, zf - sgn * 0.7, 0.9 + rnd() * 0.3)
	if rnd() < 0.5 then
		tree(parent, X(lw * 0.5 + (rnd() - 0.5) * 2), Z(ld - 1), 0.75 + rnd() * 0.3, true)
	end
end
local function resBlock(parent, bx, by)
	local x0, z0, w, d = bx + 1.4, by + 1.4, BW - 2.8, BH - 2.8
	P(parent, x0 + w / 2, 0.04, z0 + d / 2, w, 0.06, d, "#5b8a3e", M.Grass, false)
	local lw, ld = w / 3, d / 2
	for row = 0, 1 do
		for c = 0, 2 do
			house(parent, x0 + c * lw, row == 1 and z0 + d or z0, row == 1 and -1 or 1, lw, ld, row == 1 and by + BH or by)
		end
	end
end

---------------------------------------------------------------- parks and plaza
local function parkBlock(parent, bx, by, pond)
	local x0, z0, w, d = bx + 1.4, by + 1.4, BW - 2.8, BH - 2.8
	local cx, cz = bx + BW / 2, by + BH / 2
	P(parent, cx, 0.04, cz, w, 0.06, d, "#4f8a3a", M.Grass, false)
	P(parent, cx, 0.045, cz, w, 0.07, 2, "#c4b695", M.Sand, false)
	P(parent, cx, 0.045, cz, 2, 0.07, d, "#c4b695", M.Sand, false)
	local clear
	if pond then
		Cyl(parent, cx, 0.12, cz, 12, 0.24, "#9a9a92", M.Concrete, true)
		local water = Cyl(parent, cx, 0.2, cz, 11.2, 0.2, "#2f6f9c", M.Glass, false)
		water.Transparency = 0.15
		water.Reflectance = 0.25
		for k = 0, 3 do
			local a = 0.8 + k * 1.55
			local px, pz = cx + math.cos(a) * 7.6, cz + math.sin(a) * 7.6
			bench(parent, px, pz, cx - px, cz - pz)
		end
		clear = 7.5
	else
		Cyl(parent, cx, 0.35, cz, 3.8, 0.7, "#9a9a94", M.Concrete, true)
		Cyl(parent, cx, 1.3, cz, 0.5, 1.6, "#b0b0aa", M.Marble, true)
		Ball(parent, cx, 2.2, cz, 0.7, "#b0b0aa", M.Marble, false)
		local water = Cyl(parent, cx, 0.68, cz, 3.2, 0.06, "#2f6f9c", M.Glass, false)
		water.Transparency = 0.2
		bench(parent, cx - 5, cz + 1.9, 0, -1)
		bench(parent, cx + 5, cz - 1.9, 0, 1)
		bench(parent, cx + 1.9, cz - 5, -1, 0)
		bench(parent, cx - 1.9, cz + 5, 1, 0)
		clear = 4.5
	end
	local trees = {}
	for _ = 1, 60 do
		if #trees >= 11 then
			break
		end
		local x, z = x0 + 1.5 + rnd() * (w - 3), z0 + 1.5 + rnd() * (d - 3)
		local ok = math.abs(x - cx) > 2.3 and math.abs(z - cz) > 2.3 and hyp(x - cx, z - cz) > clear
		for _, t in trees do
			if hyp(t[1] - x, t[2] - z) < 3.6 then
				ok = false
			end
		end
		if ok then
			table.insert(trees, { x, z })
			tree(parent, x, z, 0.95 + rnd() * 0.5, true)
		end
	end
	for _ = 1, 8 do
		local x, z = x0 + 1 + rnd() * (w - 2), z0 + 1 + rnd() * (d - 2)
		if math.abs(x - cx) > 2 and math.abs(z - cz) > 2 and hyp(x - cx, z - cz) > clear then
			bush(parent, x, z, 1 + rnd() * 0.5)
		end
	end
	for _, q in { { x0 + 3, cz - 1.3 }, { x0 + w - 3, cz + 1.3 }, { cx + 1.3, z0 + 3 }, { cx - 1.3, z0 + d - 3 } } do
		streetLamp(parent, q[1], q[2], 4)
	end
end
local function plazaBlock(parent, bx, by)
	local cx, cz = bx + BW / 2, by + BH / 2
	Cyl(parent, cx, 0.5, cz, 3, 1, "#77756f", M.Granite, true)
	P(parent, cx, 2.2, cz, 0.8, 2.6, 0.8, "#c9b26a", M.Metal, true).CFrame *= CFrame.Angles(0, math.rad(30), math.rad(12))
	for _, q in { { -8, -5 }, { 8, -5 }, { -8, 5 }, { 8, 5 } } do
		local x, z = cx + q[1], cz + q[2]
		P(parent, x, 0.35, z, 2.6, 0.7, 2.6, "#8a8780", M.Concrete, true)
		tree(parent, x, z, 0.9, false)
		bench(parent, x + (q[1] > 0 and -2.6 or 2.6), z, q[1] > 0 and 1 or -1, 0)
	end
end

---------------------------------------------------------------- hospital
local function buildHospital(parent, bx, by, j)
	local w, d, x, z, h = BW - 6, BH - 6, bx + 3, by + 3, 30
	local cx, cz, ex, fz = x + w / 2, z + d / 2, x + w * 0.3, z + d
	P(parent, cx, h / 2, cz, w, h, d, "#e4e9ed", M.Concrete, true)
	P(parent, cx, 1.7, cz, w + 0.1, 3.4, d + 0.1, "#1a2733", M.Glass, false)
	windowBands(parent, cx, cz, w, d, 4.6, h - 0.6, "#6e95b5")
	P(parent, cx, h + 0.35, cz, w + 0.3, 0.7, d + 0.3, "#8a8e92", M.Concrete, false)
	P(parent, ex, 3.75, fz + 1.7, 6.8, 0.25, 3.4, "#c1121f", M.SmoothPlastic, false)
	P(parent, ex - 3.2, 1.85, fz + 3.2, 0.25, 3.7, 0.25, "#e8e8e8", M.Metal, true)
	P(parent, ex + 3.2, 1.85, fz + 3.2, 0.25, 3.7, 0.25, "#e8e8e8", M.Metal, true)
	P(parent, cx + 6.5, h - 6, fz + 0.15, 5.4, 5.4, 0.2, "#f4f4f4", M.SmoothPlastic, false)
	P(parent, cx + 6.5, h - 6, fz + 0.3, 3.8, 1.2, 0.12, "#d62828", M.Neon, false)
	P(parent, cx + 6.5, h - 6, fz + 0.3, 1.2, 3.8, 0.12, "#d62828", M.Neon, false)
	sign(parent, ex, 6.4, fz + 0.14, 9, 2.46, "#1c4f8a", "HOSPITAL\nEMERGENCY", { Enum.NormalId.Back })
	Cyl(parent, cx - 5, h + 0.08, cz, 8, 0.15, "#2d3945", M.Concrete, false)
	P(parent, cx - 6.3, h + 0.2, cz, 0.5, 0.05, 3, "#f2f2f2", M.SmoothPlastic, false)
	P(parent, cx - 3.7, h + 0.2, cz, 0.5, 0.05, 3, "#f2f2f2", M.SmoothPlastic, false)
	P(parent, cx - 5, h + 0.2, cz, 2.1, 0.05, 0.5, "#f2f2f2", M.SmoothPlastic, false)
	P(parent, ex, 0.045, by + BH - 1.5, 6.8, 0.07, 3, "#be3c3c", M.SmoothPlastic, false)
	HOSP.sx, HOSP.sz = ex, fz + 2.2 -- where players wake up
	HOSP.laneZ = RY[j + 2] - 2.8 -- road in front, lane heading west
	HOSP.ex = ex
end

---------------------------------------------------------------- gas stations
local function buildStation(parent, bx, by, idx)
	local cx = bx + BW / 2
	local red = idx % 2 == 0
	local price = red and 3.79 or 3.99
	local brand = red and "#d6322e" or "#2e8bd6"
	local name = red and "REDLINE" or "BLUE OIL"
	local iz = { by + 11.2, by + 16.2 }
	local lz = by + 13.7
	P(parent, cx, 0.045, by + BH / 2, BW, 0.07, BH, "#3a3b3f", M.Concrete, false)
	-- convenience store
	local sw, sd, sh = 14, 5.6, 4.2
	local sx, sz = cx - sw / 2 - 4, by + 2.6
	P(parent, sx + sw / 2, sh / 2, sz + sd / 2, sw, sh, sd, "#e8e3d8", M.Concrete, true)
	P(parent, sx + sw / 2, sh + 0.17, sz + sd / 2, sw + 0.4, 0.35, sd + 0.4, brand, M.SmoothPlastic, false)
	P(parent, sx + sw / 2, 1.6, sz + sd + 0.05, sw - 2, 2.4, 0.1, "#1a2b3c", M.Glass, false)
	sign(parent, sx + sw / 2, sh - 0.55, sz + sd + 0.12, 7, 1.3, brand, name .. " MART", { Enum.NormalId.Back })
	-- canopy
	local cw, cd, cy = 20, 9.6, 5.3
	P(parent, cx, cy, lz, cw, 0.5, cd, "#f1f1f1", M.SmoothPlastic, false)
	P(parent, cx, cy, lz - cd / 2, cw + 0.1, 0.55, 0.3, brand, M.SmoothPlastic, false)
	P(parent, cx, cy, lz + cd / 2, cw + 0.1, 0.55, 0.3, brand, M.SmoothPlastic, false)
	for _, dx in { -5, 5 } do
		P(parent, cx + dx, cy - 0.28, lz, 5, 0.06, 1, "#fff8e0", M.Neon, false)
	end
	for _, px in { -9, 9 } do
		for _, pz in iz do
			P(parent, cx + px, cy / 2, pz, 0.6, cy, 0.6, "#d9d9d9", M.Metal, true)
		end
	end
	-- pumps
	for _, z in iz do
		P(parent, cx, 0.11, z, 9, 0.22, 1.5, "#9a9a9a", M.Concrete, false)
		for _, dx in { -3, 3 } do
			local px = cx + dx
			local pump = P(PumpsF, px, 1, z, 0.7, 1.6, 0.45, "#ececee", M.SmoothPlastic, true)
			pump.Name = "Pump"
			pump:SetAttribute("Price", price)
			P(parent, px, 0.55, z, 0.72, 0.35, 0.47, brand, M.SmoothPlastic, false)
			P(parent, px, 1.85, z, 0.78, 0.18, 0.5, "#444444", M.SmoothPlastic, false)
			for _, f in { Enum.NormalId.Front, Enum.NormalId.Back } do
				local g = Instance.new("SurfaceGui")
				g.Face = f
				g.LightInfluence = 0
				g.Parent = pump
				local t = Instance.new("TextLabel")
				t.Size = UDim2.fromScale(1, 0.4)
				t.Position = UDim2.fromScale(0, 0.15)
				t.BackgroundColor3 = hex("#0b1a12")
				t.TextColor3 = hex("#6dff9a")
				t.Font = Enum.Font.Code
				t.TextScaled = true
				t.Text = string.format("REGULAR\n$%.2f", price)
				t.Parent = g
			end
			table.insert(PUMPS, { part = pump, x = px, z = z, price = price })
		end
	end
	-- price pylon
	local px, pz = bx + 2.4, by + BH - 2.4
	Cyl(parent, px, 3.5, pz, 0.36, 7, "#777777", M.Metal, true)
	sign(parent, px, 6.8, pz, 2.4, 3, brand, string.format("%s\nREGULAR\n$%.2f", name, price), { Enum.NormalId.Front, Enum.NormalId.Back })
end

---------------------------------------------------------------- build every block
local stations = 0
for i = 0, Sh.NBX - 1 do
	for j = 0, Sh.NBY - 1 do
		local kind = Sh.kind(i, j)
		local bx, by = Sh.blockOrigin(i, j)
		local g = Instance.new("Model")
		g.Name = string.format("Block_%d_%d_%s", i, j, kind)
		g.Parent = City
		P(g, bx + BW / 2, 0.03, by + BH / 2, BW, 0.06, BH, kind == "Z" and "#85847d" or "#8f8d87", M.Concrete, false)
		local u = bx + 5
		while u < bx + BW - 4 do
			deco(g, u, by + 1.5)
			deco(g, u, by + BH - 1.5)
			u += 12
		end
		deco(g, bx + 1.5, by + BH / 2)
		deco(g, bx + BW - 1.5, by + BH / 2)
		if kind == "R" then
			resBlock(g, bx, by)
		elseif kind == "P" then
			parkBlock(g, bx, by, (i == 1 and j == 1) or (i == 4 and j == 5))
		elseif kind == "H" then
			buildHospital(g, bx, by, j)
		elseif kind == "Z" then
			plazaBlock(g, bx, by)
		elseif (i == 1 and j == 3) or (i == 4 and j == 0) then
			buildStation(g, bx, by, stations)
			stations += 1
		else
			buildBlock(g, bx, by, kind)
		end
		if (i * 7 + j) % 4 == 0 then
			task.wait() -- keep the server responsive while building
		end
	end
end

---------------------------------------------------------------- traffic signals
local SIG = {}
local SIGCOL = { r = hex("#ff2a1a"), y = hex("#ffb300"), g = hex("#2dff6a") }
local OFFCOL = hex("#151515")
for a = 1, #RX do
	for b = 1, #RY do
		local g = (a + b) % 2
		local X, Z = RX[a], RY[b]
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local px, pz = X + sx * 6.6, Z + sz * 6.6
				if px > 0 and px < WW and pz > 0 and pz < WH then
					Cyl(Signals, px, 2.65, pz, 0.2, 5.3, "#3a3d42", M.Metal, true)
					for ax = 0, 1 do
						local fx = (ax == 1) and 0 or -sx
						local fz = (ax == 1) and -sz or 0
						local hx, hz = px + fx * 0.5, pz + fz * 0.5
						P(Signals, hx, 4.65, hz, 0.42, 1.3, 0.42, "#1a1b1d", M.SmoothPlastic, false)
						for _, L in { { "r", 5.05 }, { "y", 4.65 }, { "g", 4.25 } } do
							local lamp = Ball(Signals, hx + fx * 0.2, L[2], hz + fz * 0.2, 0.28, OFFCOL, M.SmoothPlastic, false)
							lamp.CastShadow = false
							local key = g .. ":" .. ax .. ":" .. L[1]
							SIG[key] = SIG[key] or {}
							table.insert(SIG[key], lamp)
						end
					end
				end
			end
		end
	end
end
local sigState = {}
local function updSignals(simT)
	for g = 0, 1 do
		local s = Sh.sigAt(simT, g, 0)
		for ax = 0, 1 do
			for _, c in { "r", "y", "g" } do
				local key = g .. ":" .. ax .. ":" .. c
				local on = s[ax + 1] == c
				if sigState[key] ~= on then
					sigState[key] = on
					for _, lamp in SIG[key] or {} do
						lamp.Material = on and M.Neon or M.SmoothPlastic
						lamp.Color = on and SIGCOL[c] or OFFCOL
					end
				end
			end
		end
	end
end

---------------------------------------------------------------- lighting and day / night
Lighting.ClockTime = 8
Lighting.Brightness = 2.2
Lighting.GlobalShadows = true
Lighting.EnvironmentDiffuseScale = 0.6
Lighting.EnvironmentSpecularScale = 0.6
if not Lighting:FindFirstChildOfClass("Atmosphere") then
	local atm = Instance.new("Atmosphere")
	atm.Density = 0.3
	atm.Haze = 1.4
	atm.Color = hex("#c7d3dd")
	atm.Decay = hex("#6a7c8c")
	atm.Parent = Lighting
end
if not Lighting:FindFirstChild("CYBloom") then
	local bl = Instance.new("BloomEffect")
	bl.Name = "CYBloom"
	bl.Intensity = 0.5
	bl.Size = 28
	bl.Threshold = 1.4
	bl.Parent = Lighting
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "CYGrade"
	cc.Contrast = 0.08
	cc.Saturation = 0.06
	cc.Parent = Lighting
end

local CARS = {} -- list of car records
local isNight = false
local WARM = hex("#ffd59a")
local function setCarLights(c, on)
	for _, p in c.heads do
		p.Material = on and M.Neon or M.SmoothPlastic
	end
	c.spot.Enabled = on
end
local function setNight(on)
	isNight = on
	for _, l in LAMPS do
		l.light.Enabled = on
		l.head.Material = on and M.Neon or M.SmoothPlastic
	end
	for _, list in { WINDOWS, HOUSEWIN } do
		for _, b in list do
			if on and rnd() < 0.5 then
				b.Material = M.Neon
				b.Color = WARM
			else
				b.Material = M.Glass
				b.Color = b:GetAttribute("DayColor")
			end
		end
	end
	for _, c in CARS do
		setCarLights(c, on)
	end
end

---------------------------------------------------------------- cars
local function weldTo(p, root)
	local w = Instance.new("WeldConstraint")
	w.Part0 = root
	w.Part1 = p
	w.Parent = p
end
local function mkCar(x, z, a, color, ai)
	local model = Instance.new("Model")
	model.Name = "Car"
	local cf = CFrame.lookAt(V(x, 0.52, z), V(x + math.cos(a), 0.52, z + math.sin(a)))
	local root = Instance.new("Part")
	root.Name = "Hull"
	root.Size = Vector3.new(2 * Sh.CAR_HALF_W * S, Sh.CAR_H * S, 2 * Sh.CAR_HALF_L * S)
	root.CFrame = cf
	root.Transparency = 1
	root.CustomPhysicalProperties = PhysicalProperties.new(0.5, 0, 0.05, 100, 1)
	root.Parent = model
	model.PrimaryPart = root
	local paint = {}
	local function vis(sx, sy, sz, ox, oy, oz, col, mat, shape)
		local p = Instance.new("Part")
		p.Size = Vector3.new(sx * S, sy * S, sz * S)
		if shape then
			p.Shape = shape
		end
		p.CFrame = cf * CFrame.new(ox * S, oy * S, oz * S)
		p.Color = col
		p.Material = mat or M.SmoothPlastic
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		weldTo(p, root)
		p.Parent = model
		return p
	end
	-- body (front is -Z)
	table.insert(paint, vis(2.0, 0.55, 4.6, 0, 0.05, 0, color, M.SmoothPlastic))
	table.insert(paint, vis(1.9, 0.12, 1.4, 0, 0.38, -1.5, color, M.SmoothPlastic))
	local cabin = vis(1.75, 0.75, 2.3, 0, 0.7, 0.3, hex("#1c2833"), M.Glass)
	cabin.Transparency = 0.35
	table.insert(paint, vis(1.8, 0.08, 2.1, 0, 1.1, 0.3, color, M.SmoothPlastic))
	vis(2.04, 0.18, 0.2, 0, -0.12, -2.3, hex("#2b2b2b"))
	vis(2.04, 0.18, 0.2, 0, -0.12, 2.3, hex("#2b2b2b"))
	for _, wx in { -0.88, 0.88 } do
		for _, wz in { -1.45, 1.45 } do
			vis(0.3, 0.7, 0.7, wx, -0.16, wz, hex("#151515"), M.SmoothPlastic, Enum.PartType.Cylinder)
		end
	end
	local heads, tails = {}, {}
	for _, hx in { -0.62, 0.62 } do
		table.insert(heads, vis(0.38, 0.16, 0.06, hx, 0.15, -2.31, hex("#fff4d6")))
		local tl = vis(0.38, 0.16, 0.06, hx, 0.15, 2.31, hex("#b3121f"))
		tl.Name = "Tail"
		table.insert(tails, tl)
	end
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Range = 60
	spot.Angle = 70
	spot.Brightness = 3
	spot.Enabled = false
	spot.Parent = heads[1]
	-- keep upright, yaw free
	local att = Instance.new("Attachment")
	att.Name = "Up"
	att.CFrame = CFrame.fromMatrix(Vector3.zero, Vector3.new(0, 1, 0), Vector3.new(-1, 0, 0))
	att.Parent = root
	local al = Instance.new("AlignOrientation")
	al.Mode = Enum.OrientationAlignmentMode.OneAttachment
	al.AlignType = Enum.AlignType.PrimaryAxisParallel
	al.PrimaryAxis = Vector3.new(0, 1, 0)
	al.Attachment0 = att
	al.MaxTorque = 1e9
	al.Responsiveness = 40
	al.Parent = root
	-- effects
	local hood = Instance.new("Attachment")
	hood.Position = Vector3.new(0, 0.5 * S, -1.6 * S)
	hood.Parent = root
	local smoke = Instance.new("Smoke")
	smoke.Enabled = false
	smoke.Color = hex("#8c8c8c")
	smoke.Opacity = 0.35
	smoke.RiseVelocity = 5
	smoke.Size = 3
	smoke.Parent = hood
	local fire = Instance.new("Fire")
	fire.Enabled = false
	fire.Size = 5
	fire.Heat = 9
	fire.Parent = hood
	local sparks = Instance.new("ParticleEmitter")
	sparks.Enabled = false
	sparks.Color = ColorSequence.new(hex("#ffd27a"), hex("#ff7a1a"))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.35, 0)
	sparks.Lifetime = NumberRange.new(0.25, 0.6)
	sparks.Speed = NumberRange.new(15, 35)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Acceleration = Vector3.new(0, -60, 0)
	sparks.Parent = root
	local drv = Instance.new("Attachment")
	drv.Name = "Driver"
	drv.Position = Vector3.new(-0.45 * S, 0.15 * S, 0.3 * S)
	drv.Parent = root

	model:SetAttribute("Damage", 0)
	model:SetAttribute("HasDriver", false)
	model:SetAttribute("BaseColor", color)
	model.Parent = CarsF
	root.AssemblyLinearVelocity = Vector3.zero
	pcall(function()
		root:SetNetworkOwner(nil) -- the server drives traffic and parked cars
	end)

	local c = {
		model = model,
		root = root,
		ai = ai,
		w = 0,
		dmg = 0,
		color = color,
		paint = paint,
		heads = heads,
		tails = tails,
		spot = spot,
		smoke = smoke,
		fire = fire,
		sparks = sparks,
		driver = nil,
		lastUsed = os.clock(),
		braking = false,
	}
	table.insert(CARS, c)
	if isNight then
		setCarLights(c, true)
	end
	return c
end
local function destroyCar(c)
	local i = table.find(CARS, c)
	if i then
		table.remove(CARS, i)
	end
	c.model:Destroy()
end
local function setTail(c, on)
	if c.braking == on then
		return
	end
	c.braking = on
	for _, p in c.tails do
		p.Material = on and M.Neon or M.SmoothPlastic
	end
end

---------------------------------------------------------------- players state
local PS = {} -- [player] = state
local LASTBY = setmetatable({}, { __mode = "k" }) -- [character model] = who hurt it last
local RAG = {} -- [model] = { untilT, maxT, rest }
local NPCS = {} -- [model] = npc record
local CD = setmetatable({}, { __mode = "k" }) -- attack cooldowns
local BASEC0 = setmetatable({}, { __mode = "k" })

local function addCash(plr, n)
	local ps = PS[plr]
	if not ps then
		return
	end
	ps.cash.Value = math.max(0, round2(ps.cash.Value + n))
end
local function breakStreak(plr, why)
	local ps = PS[plr]
	if ps.streak >= 10 then
		feed(plr, "Streak lost: " .. why, "r")
	end
	ps.streak, ps.ms = 0, 0
end
local function fine(plr, amount, label)
	local ps = PS[plr]
	local p = math.min(amount, ps.cash.Value)
	addCash(plr, -p)
	ps.trip -= p
	feed(plr, string.format("- $%d  %s", amount, label), "r")
	breakStreak(plr, label)
end

---------------------------------------------------------------- ragdolls
local function setJoints(model, on)
	for _, m in model:GetDescendants() do
		if m:IsA("Motor6D") and m.Name ~= "Root" and m.Name ~= "RootJoint" and m.Part0 and m.Part1 then
			if on then
				local a0 = Instance.new("Attachment")
				a0.Name = "CYRagA"
				a0.CFrame = m.C0
				a0.Parent = m.Part0
				local a1 = Instance.new("Attachment")
				a1.Name = "CYRagA"
				a1.CFrame = m.C1
				a1.Parent = m.Part1
				local bs = Instance.new("BallSocketConstraint")
				bs.Name = "CYRag"
				bs.LimitsEnabled = true
				bs.UpperAngle = 70
				bs.TwistLimitsEnabled = true
				bs.TwistLowerAngle = -45
				bs.TwistUpperAngle = 45
				bs.Attachment0 = a0
				bs.Attachment1 = a1
				bs.Parent = m.Part1
				m.Enabled = false
			else
				m.Enabled = true
			end
		end
	end
	if not on then
		for _, d in model:GetDescendants() do
			if d.Name == "CYRag" or d.Name == "CYRagA" then
				d:Destroy()
			end
		end
	end
end
local function setLimbCollide(model, on)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			if on then
				if p:GetAttribute("CYCol") == nil then
					p:SetAttribute("CYCol", p.CanCollide)
				end
				p.CanCollide = p.Name ~= "HumanoidRootPart"
			elseif p:GetAttribute("CYCol") ~= nil then
				p.CanCollide = p:GetAttribute("CYCol")
				p:SetAttribute("CYCol", nil)
			end
		end
	end
end
-- velocities in m/s
local function ragdoll(model, vx, vz, vy, stun)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum or not model.Parent then
		return
	end
	local now = os.clock()
	local already = RAG[model] ~= nil
	RAG[model] = { untilT = now + stun, maxT = now + 3.5 + stun, rest = 0 }
	if not already then
		setJoints(model, true)
	end
	local vel = Vector3.new(vx, vy, vz) * S
	local plr = Players:GetPlayerFromCharacter(model)
	if plr then
		rRagdoll:FireClient(plr, true, vel)
	else
		hum:ChangeState(Enum.HumanoidStateType.Physics)
		setLimbCollide(model, true)
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") then
				p.AssemblyLinearVelocity = vel + Vector3.new(rnd() - 0.5, 0, rnd() - 0.5) * S
			end
		end
	end
end
local function standUp(model)
	RAG[model] = nil
	setJoints(model, false)
	local hum = model:FindFirstChildOfClass("Humanoid")
	local plr = Players:GetPlayerFromCharacter(model)
	if plr then
		rRagdoll:FireClient(plr, false)
	elseif hum then
		setLimbCollide(model, false)
		hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
	CD[model] = os.clock() + 0.5
end

local function hurt(model, dmg, by)
	local hum = model and model:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or dmg <= 0 then
		return
	end
	if by then
		LASTBY[model] = by
	end
	hum:TakeDamage(dmg)
	local plr = Players:GetPlayerFromCharacter(model)
	if plr then
		rNotify:FireClient(plr, "hurt", nil, math.min(1, 0.3 + dmg * 0.02))
	end
end
local function flash(pos, color)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(1.2, 1.2, 1.2)
	p.CFrame = CFrame.new(pos)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = M.Neon
	p.Color = color or hex("#ffe27a")
	p.Transparency = 0.2
	p.Parent = World
	TweenService:Create(p, TweenInfo.new(0.15), { Size = Vector3.new(2.6, 2.6, 2.6), Transparency = 1 }):Play()
	Debris:AddItem(p, 0.2)
end

---------------------------------------------------------------- people (players' characters and dummies)
local function isSeated(model)
	local hrp = model:FindFirstChild("HumanoidRootPart")
	return hrp ~= nil and hrp:FindFirstChild("CYSeatWeld") ~= nil
end
local function everyone()
	local list = {}
	for model, n in NPCS do
		if model.Parent and n.hum.Health > 0 then
			table.insert(list, { model = model, hum = n.hum, root = n.root, npc = n })
		end
	end
	for _, plr in Players:GetPlayers() do
		local ch = plr.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		if hum and root and hum.Health > 0 then
			table.insert(list, { model = ch, hum = hum, root = root, plr = plr })
		end
	end
	return list
end

local function swing(model, kind)
	local motor = model:FindFirstChild(kind == "k" and "RightHip" or "RightShoulder", true)
	if not motor or not motor:IsA("Motor6D") then
		return
	end
	local base = BASEC0[motor] or motor.C0
	BASEC0[motor] = base
	local up = TweenService:Create(motor, TweenInfo.new(kind == "k" and 0.16 or 0.1, Enum.EasingStyle.Quad), {
		C0 = base * CFrame.Angles(math.rad(kind == "k" and 85 or 95), 0, 0),
	})
	up:Play()
	up.Completed:Once(function()
		TweenService:Create(motor, TweenInfo.new(0.2), { C0 = base }):Play()
	end)
end

local function strike(attacker, kind, byPlayer)
	local aroot = attacker:FindFirstChild("HumanoidRootPart")
	local ahum = attacker:FindFirstChildOfClass("Humanoid")
	if not aroot or not ahum or ahum.Health <= 0 or RAG[attacker] then
		return
	end
	local kick = kind == "k"
	local rng = kick and 2.3 or 1.9
	local dmg = byPlayer and (kick and 16 or 9) or (kick and 12 or 7)
	local look = aroot.CFrame.LookVector
	local fa = math.atan2(look.Z, look.X)
	local fx, fz = math.cos(fa), math.sin(fa)
	for _, q in everyone() do
		if q.model ~= attacker and not RAG[q.model] and not isSeated(q.model) then
			local d = q.root.Position - aroot.Position
			local dx, dz = d.X / S, d.Z / S
			if hyp(dx, dz) <= rng and math.abs(Sh.wrap(math.atan2(dz, dx) - fa)) <= 1 then
				hurt(q.model, dmg, byPlayer or attacker)
				flash(q.root.Position + Vector3.new(0, 1, 0))
				if q.hum.Health > 0 then
					if kick or q.hum.Health <= 12 then
						ragdoll(q.model, fx * (kick and 6 or 3), fz * (kick and 6 or 3), kick and 3.5 or 2, kick and 1.4 or 0.8)
					elseif q.npc then
						q.root.CFrame += Vector3.new(fx, 0, fz) * 0.35 * S
					end
				end
				if q.npc then
					q.npc.target = attacker
					for _, o in NPCS do
						if o ~= q.npc and not o.target and o.hum.Health > 0 and (o.root.Position - q.root.Position).Magnitude < 16 * S and rnd() < 0.65 then
							o.target = attacker
						end
					end
				end
			end
		end
	end
end

local function doAttack(model, kind, byPlayer)
	local now = os.clock()
	if (CD[model] or 0) > now or RAG[model] or isSeated(model) then
		return
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	CD[model] = now + (kind == "p" and 0.45 or 0.85)
	swing(model, kind)
	task.delay(kind == "p" and 0.135 or 0.25, strike, model, kind, byPlayer)
end

---------------------------------------------------------------- crash-test-dummy pedestrians
local SHIRTS = { "#c9ced4", "#2f5d8a", "#8a2f2f", "#3d6b4a", "#d6b24a", "#4a4a52", "#d9d4c7", "#6b3f7a", "#e07a2b", "#2b7a78" }
local PANTS = { "#2a3550", "#3b4f73", "#6a5a46", "#8a8a80", "#1f2124", "#4a4f5a" }
local DUMMY = hex("#e8c33a")
local ANIM_WALK, ANIM_IDLE = "rbxassetid://507777826", "rbxassetid://507766388" -- Roblox's default R15 animations

local function ringCorners(bi, bj)
	local bx, by = Sh.blockOrigin(bi, bj)
	local e = 0.5
	return { { bx + e, by + e }, { bx + BW - e, by + e }, { bx + BW - e, by + BH - e }, { bx + e, by + BH - e } }
end
local spawnNPC
local function farFromPlayers(x, z, dist)
	for _, plr in Players:GetPlayers() do
		local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		if r and hyp(r.Position.X / S - x, r.Position.Z / S - z) < dist then
			return false
		end
	end
	return true
end
spawnNPC = function(awayFromPlayers)
	local bi, bj, corners, e, t, x, z
	for _ = 1, 20 do
		bi, bj = rnd(0, Sh.NBX - 1), rnd(0, Sh.NBY - 1)
		corners = ringCorners(bi, bj)
		e, t = rnd(1, 4), rnd()
		local A, B = corners[e], corners[e % 4 + 1]
		x, z = A[1] + (B[1] - A[1]) * t, A[2] + (B[2] - A[2]) * t
		if not awayFromPlayers or farFromPlayers(x, z, 40) then
			break
		end
	end
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = DUMMY
	desc.LeftArmColor = DUMMY
	desc.RightArmColor = DUMMY
	desc.TorsoColor = hex(pick(SHIRTS))
	local pc = hex(pick(PANTS))
	desc.LeftLegColor = pc
	desc.RightLegColor = pc
	local ok, model = pcall(function()
		local okA, m = pcall(function()
			return (Players :: any):CreateHumanoidModelFromDescriptionAsync(desc, Enum.HumanoidRigType.R15)
		end)
		if okA and m then
			return m
		end
		return (Players :: any):CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		warn("CrashYard: could not create a dummy: " .. tostring(model))
		return
	end
	model.Name = "Dummy"
	for _, d in model:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			d:Destroy()
		end
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	hum.MaxHealth = 70
	hum.Health = 70
	hum.BreakJointsOnDeath = false
	hum.NameDisplayDistance = 0
	hum.HealthDisplayDistance = 60
	hum.WalkSpeed = (1.2 + rnd() * 0.3) * S
	-- crash-test markers on the head
	local head = model:FindFirstChild("Head")
	if head then
		for _, sd in { -1, 1 } do
			local m = Instance.new("Part")
			m.Shape = Enum.PartType.Cylinder
			m.Size = Vector3.new(0.05, 0.55, 0.55)
			m.Color = hex("#111111")
			m.CanCollide = false
			m.Massless = true
			m.CFrame = head.CFrame * CFrame.new(sd * head.Size.X / 2, 0, 0)
			weldTo(m, head)
			m.Parent = model
		end
	end
	model:PivotTo(CFrame.new(V(x, 0, z) + Vector3.new(0, 3.2, 0)))
	model.Parent = PeopleF
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	local tracks = {}
	pcall(function()
		local wa = Instance.new("Animation")
		wa.AnimationId = ANIM_WALK
		tracks.walk = animator:LoadAnimation(wa)
		tracks.walk.Looped = true
		local ia = Instance.new("Animation")
		ia.AnimationId = ANIM_IDLE
		tracks.idle = animator:LoadAnimation(ia)
		tracks.idle.Looped = true
	end)
	local dir = rnd() < 0.5 and 1 or -1
	local n = {
		model = model,
		hum = hum,
		root = root,
		corners = corners,
		ci = dir == 1 and (e % 4 + 1) or e,
		dir = dir,
		target = nil,
		lose = 0,
		tracks = tracks,
		moving = nil,
		baseSpeed = hum.WalkSpeed,
	}
	NPCS[model] = n
	hum.Died:Connect(function()
		local by = LASTBY[model]
		if typeof(by) == "Instance" and by:IsA("Player") and PS[by] then
			PS[by].ko.Value += 1
			feed(by, "K.O.!", "g")
		end
		RAG[model] = nil
		setJoints(model, true)
		hum:ChangeState(Enum.HumanoidStateType.Physics)
		setLimbCollide(model, true)
		for _, tr in tracks do
			tr:Stop()
		end
		task.delay(12, function()
			NPCS[model] = nil
			model:Destroy()
			spawnNPC(true)
		end)
	end)
	return n
end

local function npcStep(n, dt)
	local hum, root = n.hum, n.root
	if hum.Health <= 0 or RAG[n.model] or not root.Parent then
		return
	end
	local tg = n.target
	if tg then
		local th = tg:FindFirstChildOfClass("Humanoid")
		local tr = tg:FindFirstChild("HumanoidRootPart")
		if not tg.Parent or not th or th.Health <= 0 or not tr or (tr.Position - root.Position).Magnitude > 45 * S then
			n.target, tg = nil, nil
		elseif isSeated(tg) then
			n.lose += dt
			if n.lose > 2 then
				n.target, tg = nil, nil
			end
		else
			n.lose = 0
		end
	end
	if tg then
		local tr = tg.HumanoidRootPart
		local d = tr.Position - root.Position
		local dist = hyp(d.X, d.Z) / S
		if dist > 1.4 then
			hum.WalkSpeed = 3.7 * S
			hum:MoveTo(tr.Position)
		else
			hum:MoveTo(root.Position)
			root.CFrame = CFrame.lookAt(root.Position, Vector3.new(tr.Position.X, root.Position.Y, tr.Position.Z))
			if not RAG[tg] then
				doAttack(n.model, rnd() < 0.7 and "p" or "k", nil)
			end
		end
	else
		hum.WalkSpeed = n.baseSpeed
		local c = n.corners[n.ci]
		local pos = root.Position
		if hyp(c[1] - pos.X / S, c[2] - pos.Z / S) < 1 then
			n.ci = (n.ci - 1 + n.dir) % 4 + 1
			c = n.corners[n.ci]
		end
		hum:MoveTo(Vector3.new(c[1] * S, pos.Y, c[2] * S))
	end
	-- animation
	local sp = flatSpeed(root) * S
	local moving = sp > 1
	if n.tracks.walk and moving ~= n.moving then
		n.moving = moving
		if moving then
			n.tracks.idle:Stop(0.2)
			n.tracks.walk:Play(0.2)
		else
			n.tracks.walk:Stop(0.2)
			n.tracks.idle:Play(0.2)
		end
	end
	if moving and n.tracks.walk then
		n.tracks.walk:AdjustSpeed(sp / 12)
	end
end

---------------------------------------------------------------- entering and leaving cars
local function setRider(char, on)
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = on and "CYRiders" or "Default"
			d.Massless = on
		end
	end
end
local function stopFuel(plr, msg)
	local ps = PS[plr]
	local f = ps and ps.fueling
	if not f then
		return
	end
	ps.fueling = nil
	plr:SetAttribute("Fueling", false)
	addCash(plr, 0) -- rounds the balance
	if f.gal > 0 then
		toast(plr, string.format("%sPumped %.2f gal for $%.2f", msg and (msg .. " - ") or "", f.gal, f.cost))
	elseif msg then
		toast(plr, msg)
	end
end
local function flushTrip(plr)
	local ps = PS[plr]
	if ps.acc > 0 then
		addCash(plr, ps.acc)
		ps.trip += ps.acc
		ps.acc = 0
	end
	if math.abs(ps.trip) >= 0.5 then
		feed(plr, string.format("Trip total %s $%.2f", ps.trip >= 0 and "+" or "-", math.abs(ps.trip)), ps.trip >= 0 and "g" or "r")
	end
	ps.trip = 0
end
local function seat(plr, c)
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp or hum.Health <= 0 or c.driver then
		return
	end
	local ps = PS[plr]
	c.ai = nil
	c.driver = plr
	c.lastUsed = os.clock()
	ps.car = c
	c.model:SetAttribute("HasDriver", true)
	if not c.tank then
		c.tank = 14
		c.fuel = c.tank * (0.4 + 0.5 * rnd())
	end
	c.model:SetAttribute("Tank", c.tank)
	c.model:SetAttribute("Fuel", c.fuel)
	setRider(char, true)
	local off = CFrame.new(-0.45 * S, 0.15 * S, 0.3 * S)
	hrp.CFrame = c.root.CFrame * off
	local w = Instance.new("Weld")
	w.Name = "CYSeatWeld"
	w.Part0 = c.root
	w.Part1 = hrp
	w.C0 = off
	w.Parent = hrp
	hum.Sit = true
	pcall(function()
		c.root:SetNetworkOwner(plr)
	end)
end
-- mode: "walk" | "roll" | "eject" | "dead"
local function unseat(plr, c, mode)
	local ps = PS[plr]
	c.driver = nil
	c.lastSet = nil
	c.lastUsed = os.clock()
	c.model:SetAttribute("HasDriver", false)
	if ps then
		ps.car = nil
		stopFuel(plr)
		flushTrip(plr)
	end
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local w = hrp and hrp:FindFirstChild("CYSeatWeld")
	if w then
		w:Destroy()
	end
	pcall(function()
		c.root:SetNetworkOwner(nil)
	end)
	if not hrp or not hum then
		return
	end
	if plr.Parent then
		pcall(function()
			hrp:SetNetworkOwner(plr)
		end)
	end
	setRider(char, false)
	hum.Sit = false
	if mode == "dead" then
		return
	end
	local rcf = c.root.CFrame
	local vel = c.root.AssemblyLinearVelocity / S
	local look = rcf.LookVector
	if mode == "eject" then
		hrp.CFrame = CFrame.new(rcf.Position + look * 0.5 * S + Vector3.new(0, 1.6 * S, 0)) * rcf.Rotation
		ragdoll(char, vel.X + look.X * 5, vel.Z + look.Z * 5, 7, 2.2)
	else
		local p = rcf * CFrame.new(-(Sh.CAR_HALF_W + 0.9) * S, 0, 0)
		hrp.CFrame = CFrame.new(p.Position.X, 3.2, p.Position.Z) * rcf.Rotation
		local s = hyp(vel.X, vel.Z)
		if s > 6 then
			ragdoll(char, vel.X * 0.9, vel.Z * 0.9, 2 + s * 0.1, 1 + s * 0.05)
		end
	end
end

local function carHit(c, j)
	if j < 3.2 then
		return
	end
	local d = (j - 2.5) / 105
	c.dmg = math.min(1.2, c.dmg + d)
	c.model:SetAttribute("Damage", c.dmg)
	local dark = hex("#14100e")
	for _, p in c.paint do
		p.Color = c.color:Lerp(dark, math.min(0.85, c.dmg * 0.8))
	end
	c.smoke.Enabled = c.dmg > 0.45
	c.fire.Enabled = c.dmg > 0.9
	c.sparks:Emit(math.floor(math.min(18, j * 1.8)))
	if c.dmg >= 1 then
		c.ai = nil
	end
	local plr = c.driver
	if plr and PS[plr] then
		local ps = PS[plr]
		rNotify:FireClient(plr, "shake", nil, math.min(0.9, j / 40))
		if j >= 6 and os.clock() - ps.crashT > 1.5 then
			ps.crashT = os.clock()
			breakStreak(plr, "Crashed")
		end
		if j > 29 then
			local char = plr.Character
			unseat(plr, c, "eject")
			hurt(char, 12 + j * 0.4, nil)
		end
	end
end

---------------------------------------------------------------- spawning players
local function carSpot()
	for k = 0, 12 do
		local x = HOSP.ex + 8 - k * 9
		local free = true
		for _, c in CARS do
			local p = c.root.Position
			if hyp(p.X / S - x, p.Z / S - HOSP.laneZ) < 6 then
				free = false
				break
			end
		end
		if free then
			return x, HOSP.laneZ, math.pi
		end
	end
	return HOSP.ex, HOSP.laneZ + 5.6, 0
end

local function spawnPlayer(plr)
	local ps = PS[plr]
	if not ps or ps.spawning then
		return
	end
	ps.spawning = true
	if ps.car then
		unseat(plr, ps.car, "dead")
	end
	if ps.own and ps.own.model.Parent and not ps.own.driver then
		destroyCar(ps.own)
	end
	ps.own = nil
	plr:LoadCharacter()
	local char = plr.Character
	local hrp = char and char:WaitForChild("HumanoidRootPart", 10)
	if hrp then
		hrp.CFrame = CFrame.new(V(HOSP.sx, 0, HOSP.sz) + Vector3.new(0, 3.2, 0)) * CFrame.Angles(0, math.pi, 0)
		local x, z, a = carSpot()
		local c = mkCar(x, z, a, pick(Sh.COLORS), nil)
		c.tank, c.fuel = 14, 10
		ps.own = c
		task.wait(0.4)
		if plr.Parent and plr.Character == char then
			seat(plr, c)
		end
	end
	ps.spawning = false
end

local store
pcall(function()
	store = DataStoreService:GetDataStore("CrashYard_v1")
end)

local function onCharacter(plr, char)
	local hum = char:WaitForChild("Humanoid")
	hum.BreakJointsOnDeath = false
	hum.MaxHealth = 100
	hum.Health = 100
	local function noRegen(d)
		if d.Name == "Health" and d:IsA("Script") then
			d:Destroy()
		end
	end
	for _, d in char:GetChildren() do
		noRegen(d)
	end
	char.ChildAdded:Connect(noRegen)
	hum.Died:Connect(function()
		local ps = PS[plr]
		if ps and ps.car then
			unseat(plr, ps.car, "dead")
		end
		RAG[char] = nil
		setJoints(char, true)
		setLimbCollide(char, true)
		rRagdoll:FireClient(plr, true, nil)
	end)
end

local function onPlayer(plr)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local ko = Instance.new("IntValue")
	ko.Name = "K.O."
	ko.Parent = ls
	local cash = Instance.new("NumberValue")
	cash.Name = "Cash"
	cash.Value = 500
	cash.Parent = ls
	ls.Parent = plr
	PS[plr] = {
		cash = cash,
		ko = ko,
		car = nil,
		own = nil,
		streak = 0,
		ms = 0,
		acc = 0,
		trip = 0,
		flush = 0,
		crashT = 0,
		pedT = 0,
		attrT = 0,
		fueling = nil,
		lastRespawn = 0,
	}
	if store then
		task.spawn(function()
			local ok, v = pcall(function()
				return store:GetAsync("u_" .. plr.UserId)
			end)
			if ok and type(v) == "table" and type(v.cash) == "number" then
				cash.Value = v.cash
			end
		end)
	end
	plr.CharacterAdded:Connect(function(ch)
		onCharacter(plr, ch)
	end)
	task.spawn(spawnPlayer, plr)
end

local function save(plr)
	local ps = PS[plr]
	if store and ps then
		pcall(function()
			store:SetAsync("u_" .. plr.UserId, { cash = ps.cash.Value })
		end)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, plr in Players:GetPlayers() do
	task.spawn(onPlayer, plr)
end
Players.PlayerRemoving:Connect(function(plr)
	local ps = PS[plr]
	if ps then
		if ps.car then
			unseat(plr, ps.car, "dead")
		end
		if ps.own and ps.own.model.Parent and not ps.own.driver then
			destroyCar(ps.own)
		end
		save(plr)
	end
	PS[plr] = nil
end)
game:BindToClose(function()
	for _, plr in Players:GetPlayers() do
		save(plr)
	end
end)
task.spawn(function()
	while true do
		task.wait(90)
		for _, plr in Players:GetPlayers() do
			save(plr)
		end
	end
end)

---------------------------------------------------------------- remote handlers
local function nearestPump(c)
	local p = c.root.Position
	for _, pu in PUMPS do
		if hyp(p.X / S - pu.x, p.Z / S - pu.z) < 3.8 then
			return pu
		end
	end
	return nil
end

rAction.OnServerEvent:Connect(function(plr, action, arg)
	local ps = PS[plr]
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not ps or type(action) ~= "string" then
		return
	end
	if action == "respawn" then
		if os.clock() - ps.lastRespawn > 3 then
			ps.lastRespawn = os.clock()
			task.spawn(spawnPlayer, plr)
		end
		return
	end
	if not hum or hum.Health <= 0 then
		return
	end
	local c = ps.car
	if action == "attack" then
		if not c and (arg == "p" or arg == "k") then
			doAttack(char, arg, plr)
		end
	elseif action == "e" then
		if c then
			unseat(plr, c, flatSpeed(c.root) < 2.5 and "walk" or "roll")
		elseif not RAG[char] then
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if not hrp then
				return
			end
			local best, bd = nil, 2.4
			for _, k in CARS do
				if not k.driver then
					local lp = k.root.CFrame:PointToObjectSpace(hrp.Position) / S
					local ox = math.max(0, math.abs(lp.X) - Sh.CAR_HALF_W)
					local oz = math.max(0, math.abs(lp.Z) - Sh.CAR_HALF_L)
					local d = hyp(ox, oz)
					if d < bd and math.abs(lp.Y) < 3 then
						best, bd = k, d
					end
				end
			end
			if best then
				if best.dmg >= 1 then
					toast(plr, "This car is wrecked")
				elseif flatSpeed(best.root) < 6 then
					seat(plr, best)
				end
			end
		end
	elseif action == "eject" then
		if c then
			unseat(plr, c, "eject")
		end
	elseif action == "fuel" then
		if not c then
			return
		end
		if ps.fueling then
			stopFuel(plr)
			return
		end
		local pu = nearestPump(c)
		if pu and c.fuel < c.tank - 0.05 and flatSpeed(c.root) < 1.2 then
			ps.fueling = { pump = pu, gal = 0, cost = 0 }
			plr:SetAttribute("Fueling", true)
			plr:SetAttribute("FuelPrice", pu.price)
		end
	elseif action == "roadside" then
		if c and c.fuel <= 0.2 and not ps.fueling then
			if ps.cash.Value >= 35 then
				addCash(plr, -35)
				c.fuel += 3
				toast(plr, "Roadside assist: 3 gallons delivered (-$35)")
			else
				c.fuel += 1
				toast(plr, "A passer-by gave you a gallon of fuel")
			end
			c.model:SetAttribute("Fuel", c.fuel)
		end
	end
end)

local crashT = {}
rCrash.OnServerEvent:Connect(function(plr, j)
	local ps = PS[plr]
	if not ps or not ps.car or type(j) ~= "number" or j ~= j then
		return
	end
	if os.clock() - (crashT[plr] or 0) < 0.12 then
		return
	end
	crashT[plr] = os.clock()
	carHit(ps.car, math.clamp(j, 0, 60))
end)

---------------------------------------------------------------- traffic
local function aiIn(c, obstacles, simT, dt)
	local a = c.ai
	local root = c.root
	local pos = root.Position
	local x, z = pos.X / S, pos.Z / S
	local look = root.CFrame.LookVector
	local ang = math.atan2(look.Z, look.X)
	local ca, sa = math.cos(ang), math.sin(ang)
	local vel = root.AssemblyLinearVelocity
	local vf = (vel.X * ca + vel.Z * sa) / S
	local stopMode, vcap, hold = false, 99, false
	local d, s = Sh.lightAhead(x, z, ang, simT)
	if d and d > -1.5 and (s == "r" or (s == "y" and d > vf * vf / 14 + 0.8)) then
		stopMode = true
		vcap = math.sqrt(12 * math.max(d - 0.4, 0))
		if d < 0.6 and vf < 1.2 then
			hold = true
		end
	end
	local w = a.pts[a.wi]
	if hyp(w[1] - x, w[2] - z) < 7 and not stopMode then
		a.wi = a.wi % 4 + 1
		w = a.pts[a.wi]
	end
	local err = Sh.wrap(math.atan2(w[2] - z, w[1] - x) - ang)
	local tv = math.min(math.abs(err) > 0.5 and 5 or 11, vcap)
	local block = false
	for _, o in obstacles do
		if o ~= root then
			local dx, dz = o.Position.X / S - x, o.Position.Z / S - z
			local lx = dx * ca + dz * sa
			local lz = -dx * sa + dz * ca
			if lx > 2.4 and lx < 4.2 + vf * 0.9 and math.abs(lz) < 2.4 then
				block = true
				break
			end
		end
	end
	a.stuck = (block and vf < 0.5) and a.stuck + dt or 0
	if a.stuck > 4 and not stopMode then
		block = false
	end
	local th
	if block then
		th = vf > 0.7 and -1 or 0
	elseif vf < tv then
		th = 1
	elseif vf > tv + (stopMode and 1 or 3) then
		th = -1
	else
		th = 0
	end
	return { th = th, st = math.clamp(err * 1.6, -1, 1), hb = false, hold = hold }
end

local function loopFor(i, j)
	local o = 2.8
	local x0, x1, y0, y1 = RX[i + 1] + o, RX[i + 2] - o, RY[j + 1] + o, RY[j + 2] - o
	return { { x0, y0 }, { x1, y0 }, { x1, y1 }, { x0, y1 } }
end
local function spawnTraffic(i, j, colorIdx, awayFromPlayers)
	local pts = loopFor(i, j)
	local x0, x1, y0 = pts[1][1], pts[2][1], pts[1][2]
	local x = x0 + 8 + rnd() * (x1 - x0 - 16)
	if awayFromPlayers and not farFromPlayers(x, y0, 45) then
		return nil
	end
	for _, c in CARS do
		local p = c.root.Position
		if hyp(p.X / S - x, p.Z / S - y0) < 9 then
			return nil
		end
	end
	local c = mkCar(x, y0, 0, Sh.COLORS[(colorIdx % 8) + 1], { pts = pts, wi = 2, stuck = 0 })
	c.root.AssemblyLinearVelocity = Vector3.new(8 * S, 0, 0)
	return c
end

do
	local loops = {}
	for i = 0, Sh.NBX - 1 do
		for j = 0, Sh.NBY - 1 do
			table.insert(loops, { i, j })
		end
	end
	for k = #loops, 2, -1 do
		local q = rnd(1, k)
		loops[k], loops[q] = loops[q], loops[k]
	end
	local nr, rs = {}, {}
	for _, L in loops do
		local k = Sh.kind(L[1], L[2])
		table.insert((k == "R" or k == "P") and rs or nr, L)
	end
	local n = 0
	for k = 1, 10 do
		spawnTraffic(nr[k][1], nr[k][2], n * 3 + 2, false)
		n += 1
	end
	for k = 1, 4 do
		spawnTraffic(rs[k][1], rs[k][2], n * 3 + 2, false)
		n += 1
	end
	for k, s in { { RX[3], RY[3] + 16, math.pi / 2 }, { RX[5], RY[4] + 16, math.pi / 2 }, { RX[2] + 16, RY[5], 0 }, { RX[4] + 16, RY[2], math.pi } } do
		mkCar(s[1], s[2], s[3], Sh.COLORS[k + 1], nil)
	end
end
for _ = 1, 40 do
	task.spawn(spawnNPC, false)
end

-- keep the city populated and clear away abandoned cars
task.spawn(function()
	while true do
		task.wait(5)
		local ai = 0
		for _, c in CARS do
			if c.ai then
				ai += 1
			end
		end
		if ai < 14 then
			spawnTraffic(rnd(0, Sh.NBX - 1), rnd(0, Sh.NBY - 1), rnd(0, 7), true)
		end
		for k = #CARS, 1, -1 do
			local c = CARS[k]
			local p = c.root.Position
			local owned = false
			for _, ps in PS do
				if ps.own == c then
					owned = true
				end
			end
			if not c.model.Parent then
				table.remove(CARS, k)
			elseif not c.ai and not c.driver and not owned and os.clock() - c.lastUsed > 120 and farFromPlayers(p.X / S, p.Z / S, 70) then
				destroyCar(c)
			elseif p.Y < -50 then
				destroyCar(c)
			end
		end
	end
end)

-- dummies think 10 times a second
task.spawn(function()
	while true do
		local dt = task.wait(0.1)
		for _, n in NPCS do
			local ok, err = pcall(npcStep, n, dt)
			if not ok then
				warn("CrashYard dummy: " .. tostring(err))
			end
		end
	end
end)

---------------------------------------------------------------- main loop
local epoch = os.clock()
local HIT = setmetatable({}, { __mode = "k" })
RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 0.1)
	local simT = os.clock() - epoch
	updSignals(simT)

	-- 1 real minute = 1 game hour
	local ct = (Lighting.ClockTime + dt / 60) % 24
	Lighting.ClockTime = ct
	local night = ct >= 18.3 or ct < 6.3
	if night ~= isNight then
		setNight(night)
	end

	local people = everyone()
	local obstacles = {}
	for _, c in CARS do
		table.insert(obstacles, c.root)
	end
	for _, q in people do
		if not isSeated(q.model) then
			table.insert(obstacles, q.root)
		end
	end

	for k = #CARS, 1, -1 do
		local c = CARS[k]
		local root = c.root
		if not c.model.Parent or not root.Parent then
			table.remove(CARS, k)
			continue
		end
		local plr = c.driver
		if plr then
			-- the driver's client runs the physics; the server keeps the books
			local char = plr.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if not PS[plr] or not hrp or not hrp:FindFirstChild("CYSeatWeld") then
				c.driver = nil
				c.model:SetAttribute("HasDriver", false)
				pcall(function()
					root:SetNetworkOwner(nil)
				end)
				if PS[plr] then
					PS[plr].car = nil
				end
				continue
			end
			local ps = PS[plr]
			c.lastUsed = os.clock()
			local v = flatSpeed(root)
			local p = root.Position
			-- fuel
			if c.fuel > 0 and not ps.fueling then
				c.fuel = math.max(0, c.fuel - (0.0012 + 0.00035 * v + (v > 22 and 0.0009 * (v - 22) or 0)) * dt)
			end
			-- pumping
			local f = ps.fueling
			if f then
				local near = hyp(p.X / S - f.pump.x, p.Z / S - f.pump.z) < 3.8
				if v > 1.5 or not near then
					stopFuel(plr, "Pump disconnected")
				else
					local dg = math.min(0.5 * dt, c.tank - c.fuel)
					local cost = dg * f.pump.price
					if ps.cash.Value < cost then
						stopFuel(plr, "Not enough cash")
					else
						c.fuel += dg
						f.gal += dg
						f.cost += cost
						ps.cash.Value -= cost
						if c.tank - c.fuel < 0.001 then
							c.fuel = c.tank
							stopFuel(plr, "Tank full")
						end
					end
				end
			end
			-- driving pay: about a cent per metre, more on a clean streak
			if v > 1.5 then
				ps.streak += dt
			end
			local mult = math.min(3, 1 + math.floor(ps.streak / 20) * 0.25)
			if v > 2.5 and c.dmg < 1 and c.fuel > 0 then
				ps.acc += v * dt * 0.01 * mult
			end
			ps.flush += dt
			if ps.flush > 2 and ps.acc >= 0.25 then
				ps.flush = 0
				local a = round2(ps.acc)
				addCash(plr, a)
				ps.trip += a
				ps.acc = 0
			end
			for _, m in { { 30, 5 }, { 60, 15 }, { 120, 40 }, { 300, 100 } } do
				if ps.streak >= m[1] and ps.ms < m[1] then
					ps.ms = m[1]
					addCash(plr, m[2])
					ps.trip += m[2]
					feed(plr, string.format("+ $%d  Clean streak %d s", m[2], m[1]), "g")
				end
			end
			ps.attrT -= dt
			if ps.attrT <= 0 then
				ps.attrT = 0.2
				c.model:SetAttribute("Fuel", c.fuel)
				plr:SetAttribute("DrvMult", mult)
				plr:SetAttribute("DrvStreak", ps.streak)
				plr:SetAttribute("DrvTrip", ps.trip + ps.acc)
				plr:SetAttribute("SpeedLimit", math.round(Sh.limitAt(p.X / S, p.Z / S) * 3.6))
				if f then
					plr:SetAttribute("FuelGal", f.gal)
					plr:SetAttribute("FuelCost", f.cost)
				end
			end
		else
			-- server-driven: traffic, or a parked car coasting to a stop
			local inp = c.ai and aiIn(c, obstacles, simT, dt) or nil
			local brake, _, j = Sh.stepCar(root, c, inp, dt)
			setTail(c, brake)
			if j > 3.2 then
				carHit(c, j)
			end
		end

		-- cars knock people over
		local vel = root.AssemblyLinearVelocity
		local cs = hyp(vel.X, vel.Z) / S
		if cs > 3.5 then
			for _, q in people do
				if not RAG[q.model] and not isSeated(q.model) and (HIT[q.model] or 0) < os.clock() then
					local lp = root.CFrame:PointToObjectSpace(q.root.Position) / S
					if math.abs(lp.X) < Sh.CAR_HALF_W + 0.45 and math.abs(lp.Z) < Sh.CAR_HALF_L + 0.45 and math.abs(lp.Y) < 2.2 then
						local pv = q.root.AssemblyLinearVelocity
						local rel = hyp(vel.X - pv.X, vel.Z - pv.Z) / S
						if rel > 3.5 then
							HIT[q.model] = os.clock() + 0.6
							local drv = c.driver
							if drv and PS[drv] and q.npc and rel >= 5 and os.clock() - PS[drv].pedT > 2.5 then
								PS[drv].pedT = os.clock()
								fine(drv, 75, "Hit a pedestrian")
							end
							hurt(q.model, math.min(80, rel * 2.8), drv)
							if q.hum.Health > 0 then
								ragdoll(q.model, vel.X / S * 1.1, vel.Z / S * 1.1, math.min(9, rel * 0.4), 1.3 + rel * 0.08)
								if q.npc and drv and drv.Character then
									q.npc.target = drv.Character
								end
							end
							if drv then
								rNotify:FireClient(drv, "shake", nil, 0.7)
							end
						end
					end
				end
			end
		end
	end

	-- getting back up after a ragdoll
	local now = os.clock()
	for model, r in RAG do
		local hum = model.Parent and model:FindFirstChildOfClass("Humanoid")
		if not hum then
			RAG[model] = nil
		elseif hum.Health > 0 then
			local lt = model:FindFirstChild("LowerTorso") or model:FindFirstChild("HumanoidRootPart")
			local slow = lt and lt.AssemblyLinearVelocity.Magnitude < 0.8 * S
			r.rest = slow and r.rest + dt or 0
			if (now > r.untilT and r.rest > 0.5) or now > r.maxT then
				standUp(model)
			end
		end
	end
end)

print("Crash Yard: city built with " .. #CARS .. " cars")
