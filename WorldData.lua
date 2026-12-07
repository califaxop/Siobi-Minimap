-- World data (ARCHITECTURE §5.2): loads the generated tables in Data/*.lua, drops any record
-- without a source, indexes places, and registers ground regions with GroundRouting.
local _, ns = ...
local D = ns.NavData or {}
local WD = { dropped = 0, counts = {} }
ns.WorldData = WD

local function Keep(list, name)
  local out = {}
  for _, r in ipairs(list or {}) do
    if type(r.src) == "string" and r.src ~= "" then out[#out + 1] = r else WD.dropped = WD.dropped + 1 end
  end
  WD.counts[name] = #out
  return out
end

function WD.Load()
  if WD.loaded then return end
  WD.places = Keep(D.places, "places")
  WD.flightmasters = Keep(D.flightmasters, "flightmasters")
  WD.flights = Keep(D.flights, "flights")
  WD.docks = Keep(D.docks, "docks")
  WD.transports = Keep(D.transports, "transports")
  WD.zones = D.zones or {}
  WD.geom = D.geom or {}
  WD.overrides = D.overrides or { verified = {}, blocked = {}, names = {} }
  WD.byID = {}
  for _, list in ipairs({ WD.places, WD.flightmasters, WD.docks }) do
    for _, r in ipairs(list) do WD.byID[r.id] = r end
  end
  WD.regions = {}
  for id, R in pairs(D.ground or {}) do
    if type(R.src) == "string" and R.grid and R.nodes and R.edges then
      ns.Ground.AddRegion(R)
      WD.regions[#WD.regions + 1] = id
    else
      WD.dropped = WD.dropped + 1
    end
  end
  table.sort(WD.regions)
  WD.loaded = true
end

-- what the data covers (API GetCoverage): ground regions with their zones, and the table counts
function WD.Coverage()
  WD.Load()
  local out = { regions = {}, counts = {}, dropped = WD.dropped,
    flights = "loaded, not routed until flight-master visits and times are known (milestone 5)",
    transports = "loaded, not routed until their times are known (milestone 5)" }
  for k, v in pairs(WD.counts) do out.counts[k] = v end
  for _, id in ipairs(WD.regions) do
    local R = ns.Ground.regions[id]
    local zones = {}
    for _, m in pairs(R.zones) do
      zones[#zones + 1] = { map = m, name = WD.zones[m] and WD.zones[m].name or tostring(m) }
    end
    table.sort(zones, function(a, b) return a.map < b.map end)
    out.regions[#out.regions + 1] = { id = id, name = R.name, cont = R.cont, build = R.build, src = R.src,
      zones = zones, nodes = #R.nodes, edges = #R.edges, conf = "APPROXIMATE" }
  end
  return out
end
