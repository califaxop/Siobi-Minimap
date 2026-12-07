-- Siobi Navigation: hand corrections and approved traversals (docs/DATA_SCHEMA.md, VALIDATION §6).
-- The only way a segment becomes VERIFIED: a traversal approved at the validation gate, recorded
-- here with its source. Empty until the EWD gate is passed.
local _, ns = ...
ns.NavData = ns.NavData or {}
local D = ns.NavData
D.overrides = {
  verified = {},   -- { region, route = "EWD-07", points = {x1, y1, ...}, src = "traversal:<date>@<build>" }
  blocked = {},    -- { region, x, y, radius, reason, src }
  names = {},      -- id -> corrected name, with src
}
