--[[
	CrashYardShared  (ModuleScript)
	Put this in:  ReplicatedStorage  and name it exactly  CrashYardShared

	Map layout, traffic-light timing and the arcade car physics, shared by the
	server script and the client script. The original game works in metres;
	S converts metres to Roblox studs.
]]

local M = {}

M.S = 3 -- studs per metre

-- city grid: 6 x 6 blocks separated by roads
M.NBX, M.NBY = 6, 6
M.R = 11.2 -- road width (m)
M.BW, M.BH = 29.4, 21 -- block width / depth (m)
M.PX, M.PY = M.BW + M.R, M.BH + M.R
M.WW = M.NBX * M.BW + (M.NBX + 1) * M.R
M.WH = M.NBY * M.BH + (M.NBY + 1) * M.R

-- centre lines of the roads (1-based arrays)
M.RX, M.RY = {}, {}
for i = 0, M.NBX do
	M.RX[i + 1] = M.R / 2 + i * M.PX
end
for j = 0, M.NBY do
	M.RY[j + 1] = M.R / 2 + j * M.PY
end

-- districts, one row per j:  R residential, P park, C commercial, D downtown, Z plaza, H hospital
M.DIST = { "RRRCCC", "RPRCDC", "RRRDZD", "CCDDDH", "CPCRRR", "CCCRPR" }

function M.kind(i, j) -- 0-based block indices
	return string.sub(M.DIST[j + 1], i + 1, i + 1)
end

function M.blockOrigin(i, j) -- top-left corner of block (m)
	return M.R + i * M.PX, M.R + j * M.PY
end

-- car hull (m)
M.CAR_HALF_W, M.CAR_HALF_L, M.CAR_H = 1.0, 2.3, 1.0

M.hex = function(h)
	return Color3.fromHex(h)
end

M.COLORS = {}
for _, h in { "#d9392b", "#2f6fd0", "#e6dfca", "#3a9d5d", "#f08a1c", "#7b4bb5", "#2a2d33", "#c9c14a" } do
	table.insert(M.COLORS, Color3.fromHex(h))
end

function M.wrap(a)
	return math.atan2(math.sin(a), math.cos(a))
end

--[[ Traffic signals: 25 s cycle; neighbouring intersections run half a cycle apart.
	Returns s = { east-west light, north-south light } as "g" / "y" / "r", and the
	seconds of green left for each. ]]
function M.sigAt(simT, a, b)
	local t = (simT + ((a + b) % 2) * 12.5) % 25
	if t < 9 then
		return { "g", "r" }, { 9 - t, 0 }
	elseif t < 11 then
		return { "y", "r" }, { 0, 0 }
	elseif t < 12.5 then
		return { "r", "r" }, { 0, 0 }
	elseif t < 21.5 then
		return { "r", "g" }, { 0, 21.5 - t }
	elseif t < 23.5 then
		return { "r", "y" }, { 0, 0 }
	end
	return { "r", "r" }, { 0, 0 }
end

-- Nearest signal ahead of a car at (x, z) heading a. Returns metres to the stop line and its light.
function M.lightAhead(x, z, a, simT)
	local ca, sa = math.cos(a), math.sin(a)
	local ax = (math.abs(ca) >= math.abs(sa)) and 0 or 1
	local sg = (((ax == 1) and sa or ca) >= 0) and 1 or -1
	local pos = (ax == 1) and z or x
	local lat = (ax == 1) and x or z
	local along = (ax == 1) and M.RY or M.RX
	local cross = (ax == 1) and M.RX or M.RY
	local m, bd = 1, 1e9
	for q = 1, #cross do
		local e = math.abs(lat - cross[q])
		if e < bd then
			bd, m = e, q
		end
	end
	if bd > 5.6 then
		return nil
	end
	local best, bk = -1, 1e9
	for k = 1, #along do
		local dk = (along[k] - pos) * sg
		if dk - 2.15 >= 5.1 and dk < bk then
			bk, best = dk, k
		end
	end
	if best < 0 then
		return nil
	end
	local s = M.sigAt(simT, (ax == 1) and m or best, (ax == 1) and best or m)
	return bk - 2.15 - 10.6, s[ax + 1]
end

-- speed limit (m/s): 50 km/h in residential and park areas, 70 km/h elsewhere
function M.limitAt(x, z)
	local i = math.clamp(math.floor((x - M.R) / M.PX), 0, M.NBX - 1)
	local j = math.clamp(math.floor((z - M.R) / M.PY), 0, M.NBY - 1)
	local k = M.kind(i, j)
	return (k == "R" or k == "P") and 13.9 or 19.4
end

--[[ Arcade car physics, ported from the original.
	root : the car's hull part (unanchored; the caller must own its physics)
	c    : state table { w = yaw rate, dmg = 0..1.2, fuel = gallons or nil, lastSet = Vector3 }
	inp  : { th = -1..1 throttle, st = -1..1 steer (+ = right), hb = handbrake, hold = bool } or nil (coasting)
	Returns  brake (bool), forward speed (m/s), impact (m/s of velocity lost to a collision since last step) ]]
function M.stepCar(root, c, inp, dt)
	local S = M.S
	local vel = root.AssemblyLinearVelocity
	local j = 0
	if c.lastSet then
		j = Vector3.new(vel.X - c.lastSet.X, 0, vel.Z - c.lastSet.Z).Magnitude / S
	end
	local look = root.CFrame.LookVector
	local a = math.atan2(look.Z, look.X)
	local ca, sa = math.cos(a), math.sin(a)
	local vx, vz = vel.X / S, vel.Z / S
	local vf = vx * ca + vz * sa
	local vr = -vx * sa + vz * ca
	local dmg = c.dmg or 0
	local pw = 1 - math.min(dmg, 1) * 0.6
	local live = dmg < 1 and (c.fuel == nil or c.fuel > 0)
	local brake = false
	c.w = c.w or 0
	if inp then
		brake = (inp.th < 0 and vf > 0.7) or inp.hb or inp.hold or false
		if live then
			if inp.th > 0 then
				if vf < -0.7 then
					vf += 63 * dt
				elseif vf <= 38 * pw then
					vf += 36 * pw * dt
				end
			elseif inp.th < 0 then
				if vf > 0.7 then
					vf -= 63 * dt
				else
					vf -= 21 * pw * dt
				end
			end
		end
		vr *= math.exp(-(inp.hb and 1.3 or 6.5) * dt)
		if inp.hb then
			vf *= math.exp(-1.2 * dt)
		end
		vf *= math.exp(-((inp.th ~= 0) and 0.15 or 0.7) * dt)
		if inp.hold then
			vf *= math.exp(-8 * dt)
		end
		local rate = 2.5 / (1 + math.abs(vf) / 31)
		local tw = inp.st * rate * math.clamp(vf / 5.6, -1, 1) * (inp.hb and 1.5 or 1)
		c.w += (tw - c.w) * math.min(1, dt * 5)
	else
		vf *= math.exp(-1.6 * dt)
		vr *= math.exp(-5 * dt)
		c.w *= math.exp(-3 * dt)
	end
	c.w *= math.exp(-0.4 * dt)
	local nvx = vf * ca - vr * sa
	local nvz = vf * sa + vr * ca
	local set = Vector3.new(nvx * S, vel.Y, nvz * S)
	root.AssemblyLinearVelocity = set
	-- positive w turns from +X toward +Z, which is a negative rotation about Roblox's +Y axis
	root.AssemblyAngularVelocity = Vector3.new(0, -c.w, 0)
	c.lastSet = set
	return brake, vf, j
end

return M
