-- Drawing helpers for the minimap marker (ARCHITECTURE §7): pooled regions and the styles.
local _, ns = ...
local D = {}
ns.RouteDraw = D

local BRONZE = { 0.86, 0.66, 0.36 }
D.STYLE = {
  VERIFIED = { color = BRONZE, alpha = 0.8, width = 2 },
  APPROXIMATE = { color = BRONZE, alpha = 0.5, width = 1.5 },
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

function D.Color(r, style, alphaScale)
  local c = style.color
  if r.SetColorTexture then r:SetColorTexture(c[1], c[2], c[3], style.alpha * (alphaScale or 1)) end
end

