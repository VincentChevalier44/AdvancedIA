-- Comparisons need a shared start line, including grids that straddle the
-- timing loop. AC's own lap counter remains authoritative for fuel, race
-- distance, lap validity, penalties served and the chequered flag.
local M={}
function M.distance(a)
 return (a.lap or 0)-(a.raceOffset or 0)+(a.spline or 0)
end

function M.completed(a)
 return math.max(0,(a.lap or 0)-(a.raceOffset or 0))
end

function M.begin(e,frame)
 local base,anchors={},{}
 for i=1,frame.count do
  local a=frame.cars[i]
  local lap=a.lapValid and a.lap or 0
  local behind=a.splineValid and a.spline>0.5
  base[i]=lap+(behind and 1 or 0)
  if a.valid and a.splineValid and a.lapValid then
   anchors[i]={id=a.identity or a.id,lap=lap,behind=behind}
   a.raceOffset=base[i]
  else a.raceOffset=nil end
 end
 e.lapBase=base; e.lapAnchors=anchors; e.hadLapOffsets=true
end

function M.update(e,frame)
 local base=e.lapBase
 local anchors=base and e.lapAnchors
 if not base and not e.hadLapOffsets then return end
 if not base then e.lapAnchors=nil end
 e.hadLapOffsets=base~=nil
 for i=1,frame.count do
  local a=frame.cars[i]
  local rec=anchors and anchors[i]
  if rec and not frame.replay and a.valid and a.splineValid and a.lapValid then
   if rec.id~=(a.identity or a.id) or a.lap<rec.lap then
    -- A replacement driver or a reset must not inherit another lap.
    anchors[i]=nil; base[i]=0; a.raceOffset=nil
   else
    if rec.behind and a.spline<0.5 then
     -- Spline and lap counters arrive separately. Never let a crossing
     -- create a lap lead while waiting for the first timing packet.
     base[i]=rec.lap+((a.lap>rec.lap) and 1 or 0)
     if a.lap>rec.lap or a.spline>=0.2 or a.spline*frame.length>250 then
      rec.behind=false
     end
    end
    a.raceOffset=base[i]
   end
  else a.raceOffset=nil end
 end
end
return M
