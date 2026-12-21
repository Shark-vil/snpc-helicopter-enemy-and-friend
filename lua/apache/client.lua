local debugOverlay = CreateClientConVar('apache_debug_draw', '0', false, false, 'Draw debug traces for both Apache helicopters.', 0, 1)
local forwardColor = Color(100, 255, 0)
local rightColor = Color(255, 255, 0)
local leftColor = Color(100, 255, 255)
local shortTraceColor = Color(255, 255, 255)
local verticalColor = Color(255, 50, 255)
local clearColor = Color(0, 255, 0)
local blockedColor = Color(255, 0, 0)

function ENT:Draw()
	self:DrawModel()
	if not debugOverlay:GetBool() then return end

	local origin = self:GetPos()
	local angles = self:GetAngles()
	local forward = angles:Forward()
	local right = angles:Right()
	local longTraceOrigin = origin - Vector(0, 0, 100)
	local nose = longTraceOrigin + forward * 150
	local forwardEnd = origin + forward * 550 + Vector(0, 0, 30)

	render.DrawLine(nose, forwardEnd, forwardColor, true)
	render.DrawLine(longTraceOrigin + right * 150, longTraceOrigin + right * 1000, rightColor, true)
	render.DrawLine(longTraceOrigin - right * 150, longTraceOrigin - right * 1000, leftColor, true)
	render.DrawLine(longTraceOrigin + right * 150, longTraceOrigin + right * 350, shortTraceColor, true)
	render.DrawLine(longTraceOrigin - right * 150, longTraceOrigin - right * 350, shortTraceColor, true)
	render.DrawLine(origin + Vector(0, 0, 200), origin + Vector(0, 0, 500), verticalColor, true)
	render.DrawLine(longTraceOrigin, origin - Vector(0, 0, 700), verticalColor, true)

	local observer = LocalPlayer()
	if not IsValid(observer) then return end

	local observerCenter = observer:WorldSpaceCenter()
	local trace = util.TraceLine({
		start = longTraceOrigin,
		endpos = observerCenter,
		filter = self,
	})
	local visible = not trace.Hit or trace.Entity == observer
	render.DrawLine(longTraceOrigin, observerCenter, visible and clearColor or blockedColor, false)
end
