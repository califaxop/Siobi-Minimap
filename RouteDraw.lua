-- Drawing helpers shared by the world-map and minimap renderers (ARCHITECTURE §7): pooled regions,
-- segment clipping, and the styles. Pure geometry; the renderers own their frames.
local _, ns = ...
local D = {}
ns.RouteDraw = D

local BRONZE = { 0.86, 0.66, 0.36 }
D.STYLE = {
  VERIFIED = { color = BRONZE, alpha = 0.8, width = 2 },
  APPROXIMATE = { color = BRONZE, alpha = 0.5, width = 1.5 },
  DIRECTION = { color = { 0.6, 0.8, 1.0 }, alpha = 0.9 },        -- direction only: ticks and chevrons, never a line
  WARNING = { color = { 1.0, 0.82, 0.2 }, alpha = 1 },
}

-- a pool of Line or Texture regions on a frame
function D.Pool(frame, kind, layer)
  local p = { frame = frame, kind = kind, layer = layer or "OVERLAY", free = {}, used = {} }
  function p:Acquire()
    local r = table.remove(self.free)
    if not r then
      if self.kind == "line" then r = self.frame:CreateLine(nil, self.layer) else r = self.frame:CreateTexture(nil, self.layer) end
      r._kind = self.kind
    end
    r:Show()
    self.used[#self.used + 1] = r
    return r
  end
  function p:ReleaseAll()
    for i = #self.used, 1, -1 do
      local r = self.used[i]
      r:Hide()
      if r.ClearAllPoints then r:ClearAllPoints() end
      self.free[#self.free + 1] = r
      self.used[i] = nil
    end
  end
  function p:Count() return #self.used end
  return p
end

-- Liang-Barsky: the part of a segment inside a rectangle, or nil
function D.Clip(x0, y0, x1, y1, xmin, ymin, xmax, ymax)
  local dx, dy = x1 - x0, y1 - y0
  local t0, t1 = 0, 1
  local p = { -dx, dx, -dy, dy }
  local q = { x0 - xmin, xmax - x0, y0 - ymin, ymax - y0 }
  for i = 1, 4 do
    if p[i] == 0 then
      if q[i] < 0 then return nil end
    else
      local t = q[i] / p[i]
      if p[i] < 0 then
        if t > t1 then return nil elseif t > t0 then t0 = t end
      else
        if t < t0 then return nil elseif t < t1 then t1 = t end
      end
    end
  end
  return x0 + dx * t0, y0 + dy * t0, x0 + dx * t1, y0 + dy * t1
end

-- the parts of a segment outside a circle around (0, 0) of radius r (up to two pieces)
function D.OutsideCircle(x0, y0, x1, y1, r)
  local dx, dy = x1 - x0, y1 - y0
  local a = dx * dx + dy * dy
  if a == 0 then return {} end
  local b = 2 * (x0 * dx + y0 * dy)
  local c = x0 * x0 + y0 * y0 - r * r
  local disc = b * b - 4 * a * c
  if disc <= 0 then return { { x0, y0, x1, y1 } } end
  local s = math.sqrt(disc)
  local ta, tb = (-b - s) / (2 * a), (-b + s) / (2 * a)
  local out = {}
  if ta > 0 then local t = math.min(ta, 1); out[#out + 1] = { x0, y0, x0 + dx * t, y0 + dy * t } end
  if tb < 1 then local t = math.max(tb, 0); out[#out + 1] = { x0 + dx * t, y0 + dy * t, x1, y1 } end
  return out
end

function D.Color(r, style, alphaScale)
  local c = style.color
  if r.SetColorTexture then r:SetColorTexture(c[1], c[2], c[3], style.alpha * (alphaScale or 1)) end
end

-- the plan's parts to draw: the walk's points with its class, the direction-only legs, the
-- warnings that sit on the route (not those about the whole plan)
local WHOLE = { OUTSIDE_VALIDATED_REGION = true, NO_PATH = true, OTHER_CONTINENT = true }
function D.Parts(plan)
  local parts = { walk = nil, walkConf = nil, directions = {}, warnings = {} }
  if not plan then return parts end
  for _, lg in ipairs(plan.legs or {}) do
    if lg.mode == "walk" then parts.walkConf = lg.conf
    elseif lg.mode == "direction" then parts.directions[#parts.directions + 1] = lg end
  end
  if plan.points and #plan.points >= 4 and parts.walkConf then parts.walk = plan.points end
  for _, w in ipairs(plan.warnings or {}) do
    if w.x and not WHOLE[w.code] and not w.atStart then parts.warnings[#parts.warnings + 1] = w end
  end
  return parts
end
