-- Traffic decisions complement AC's longitudinal controller. No acceleration
-- command, no bypass of a flag, occupied lane, local veto or braking point.
local C=require('src/config')
local P=require('src/perception')
local K=C.K
local U=require('src/util')
local min,max,abs=math.min,math.max,math.abs
local M={}

-- On a straight a prototype can be stuck at the speed of a GT car. The
-- instantaneous closing speed then approaches zero. Weight recent evidence
-- instead of mistaking this for two cars with the same free pace.
function M.opening(e,s,a,front,b,other,now,firstLap)
 local p=e.run
 if not p.multiClass or not (s.classified and other.classified and s.class<other.class)
    or e.profile=='J' or not (p.realisticPace and p.predictableSlowClass) or firstLap
    or s.yellow or e.incidents.red or e.incidents.neutral or a.pit or b.pit or b.offtrack or b.safetyCar or b.finished
    or b.teleport or a.teleport or a.kmh<65 or a.brake>K.ruleBrake or (b.brake or 0)>K.ruleBrake
    or (a.cornerYaw or a.corner or 0)<0.82 or abs(b.yawRate or 0)>0.21 or (b.slip or 0)>K.slipDegrees
    or front.gap<0 or front.gap>min(p.overtakeDetectAhead,1.3*a.speed) or front.sa< -1.2
    or s.abnormal or s.alongside or s.rearClose and (s.rearTtc or 10)<0.8
    or e.profile=='Q' and e.quali and e.quali.active and not e.quali.push[a.slot] then
  s.followClass=nil; return false
 end
 local known=(s.modelClass or s.manualClass or s.weekendClass) and (other.modelClass or other.manualClass or other.weekendClass)
 local free=(s.freePace or 0)-b.speed
 local gain=max(free*3.6,front.sa)
 if not known and gain<4 then s.followClass=nil;return false end
 if s.followClass~=front.index or not s.followAt or now-s.followAt>0.35 or now<s.followAt then
  s.followClass=front.index; s.followFrom=now; s.followBest=0
 end
 s.followAt=now; s.followBest=max(front.sa,s.followBest)
 local elapsed=now-s.followFrom
 local margin=max(5,a.speed*(e.weather.wet and 0.62 or 0.8))
 if gain>=9 and front.sa>=4 and front.gap<=margin and elapsed>=0.18 then return true end
 local patience=U.clamp(s.persona.patience or 1,0.75,1.4)
 local wait=(e.weather.wet and 1.6 or 0.85)*patience
 return elapsed>wait and front.gap<=margin and (s.followBest>=4 or free>=1.8 or known and elapsed>wait+0.65)
end

-- Touristenfahrten: allow the first follower to pull out before the next
-- one commits. A driver stuck behind an indecisive car can still pass both
-- once the lead pair is clearly identified. Never follow it side by side.
function M.touristLane(e,s,a,r,b,other)
 if (a.cornerYaw or a.corner or 1)<0.78 or abs(b.yawRate or 0)>0.15 or a.brake>=K.ruleBrake
  or (b.brake or 0)>K.ruleBrake or b.offtrack or b.pit or b.teleport or b.finished or b.safetyCar then return false end
 if other.state=='OVT_IN' or other.state=='OVT_HOLD' or other.state=='OVT_OUT' or other.state=='AVOID' then return false end
 if other.crawling or other.abnormal or (other.state=='YIELD_IN' or other.state=='YIELD_HOLD') and other.target==a.slot then return true end
 local row=e.perception.rows[r.index]
 local nextCar=row.front>0 and row.neighbors[row.front]
 if nextCar and nextCar.gap<max(K.slowFollowGap,b.speed) and nextCar.long>0 and nextCar.sa>=-K.slowLeadMargin then
  local lead=e.states[nextCar.index]
  if lead.state=='OVT_IN' or lead.state=='OVT_HOLD' then return false end
  if r.sa<5 then
   return (lead.crawling or lead.abnormal) and (s.stuck or 0)>max(6,e.run.stuckTime*1.4) and not other.alongside
  end
 end
 return true
end

-- Once pulled out, a prototype can be more than latPass from the GT
-- train. The traffic radar intentionally excludes that adjacent file from
-- the car-following controller. Consider it here only for this manoeuvre.
function M.nextInTrain(e,s,a,row,front)
 local p=e.run
 if not p.overtakeChain or not p.realisticPace or not p.multiClass or not s.classified or (s.targetSide or 0)==0
  or e.profile=='J' or s.yellow or e.incidents.red or e.incidents.neutral or s.passCornerOn then return front end
 local ahead=front
 local distance=front and front.long or min(p.overtakeDetectAhead,1.2*a.speed)
 local maxLat=e.runtimeG.occLatMax
 for k=1,row.count do
  local r=row.neighbors[k]
  local across=r.lat*s.targetSide
  if r.index~=s.target and r.long>0 and r.long<distance and r.sa>=1.5 and across>K.latPass and across<=maxLat then
   local b=e.frame.cars[r.index]
   local other=e.states[r.index]
   if b.valid and b.control and not b.pit and not b.finished and not b.safetyCar and not b.teleport and not b.offtrack
     and other.classified and s.class<other.class and across>(a.width+b.width)*0.5+0.6 then
    ahead=r; distance=r.long
   end
  end
 end
 return ahead
end

function M.chain(e,s,a,front,b,other,braking)
 if not e.run.realisticPace then return true end
 if not b.valid or b.pit or b.safetyCar or b.finished or s.yellow or e.incidents.neutral or e.incidents.red
   or braking or (b.brake or 0)>K.ruleBrake or (a.brake or 0)>K.ruleBrake
   or a.corner<K.passCornerC or s.zone.noOvertake or s.zone.passWait or s.hotspot then return false end
 if e.run.tourist and s.targetSide*e.runtimeG.offsetSign>=0 then return false end
 if e.run.multiClass and s.classified and other.classified and s.class>other.class then return false end
 if e.run.multiClass and s.classified and other.classified and s.class<other.class then
  return front.sa>=1.5 and front.gap<=1.2*a.speed
 end
 return other.abnormal or front.sa>=3 and front.gap<=a.speed
end

-- Perception samples are intentionally spaced out. Retest the overlap and
-- closing rate of plausible braking targets on the current physics sample.
-- Keep the measured relation used for passing intact.
function M.radar(r,a,b,length,now)
 if not b or not b.valid or b.pit and not b.merging or b.teleport or a.teleport then return nil end
 if r.long<0 and r.gap>0 or r.gap>max(25,a.speed*2.7+6) then return r end
 if r.gap>max(10,r.sa*0.8+4) and r.gap>0.8*(a.kmh-b.kmh)+4 then return r end
 local live=r.live
 if not live then live={}; r.live=live end
 local last=now and live.at and live.index==b.slot and now-live.at
 local previous=live.lat
 P.relative(a,b,length,live)
 live.at=now
 if not live.same then return nil end
 -- Side-by-side cars have no longitudinal gap. A zero TTC from that gap
 -- alone would brake a clean pass. Keep the veto on a closing side gap,
 -- at turn-in, under firm braking or if either car loses control.
 if live.gap<=0 and live.long>0 and last and last>0 and last<0.16 and
    a.kmh>55 and b.kmh>55 and not b.offtrack and not b.collided and
    (b.brake or 0)<math.max(0.42,(a.brake or 0)+0.25) and live.sa<36 and (b.slip or 0)<K.slipDegrees and
    abs(a.yawRate or 0)<0.13 and abs(b.yawRate or 0)<0.13 then
  local clearance=abs(live.lat)-(a.width+b.width)*0.5
  local inward=((-a.lz*b.lx+a.lx*b.lz)*b.speed)*(live.lat>0 and -1 or 1)
  local closing=max(inward,(abs(previous)-abs(live.lat))/last)
  if clearance>0.005+max(0,closing)*0.22 and live.lat*previous>0 then return nil end
 end
 if live.long>0 and (a.kmh or 0)>0 and (b.kmh or 0)>=0 then
  local current=a.kmh-b.kmh
  -- A 400 ms EMA trails acceleration by several car lengths. If the
  -- leader has recovered and the gap has stopped shrinking, lift the veto.
  if b.kmh>25 and (b.brake or 0)<0.08 and (b.gas or 0)>0.25 and abs(b.yawRate or 0)<0.18
     and (b.slip or 0)<K.slipDegrees and live.gap>=1.2 and live.sa<42 then
   live.sa=min(live.sa,max(current,0)*0.8+live.sa*0.2)
  elseif (b.brake or 0)>K.ruleBrake and current>live.sa then
   live.sa=live.sa+0.65*(current-live.sa)
  end
  live.ttc=live.sa>K.ttcEpsilon*3.6 and max(0,live.gap)*3.6/live.sa or math.huge
 end
 return live
end
function M.squeeze(a,b,ttc,r)
 if ttc<0.7 or r.gap<2.8 or r.sa>17 or (b.brake or 0)>=0.08 or (a.brake or 0)>0.08
  or (b.kmh or 0)<65 or (b.gas or 0)<0.4 or abs(b.yawRate or 0)>0.13 or abs(a.yawRate or 0)>0.13
  or (b.slip or 0)>=K.slipDegrees or b.offtrack or b.collided then return nil end
 return U.clamp(0.58+(ttc-0.7)*0.6,0.58,0.90)
end

-- Some mod cars remain in first gear for an entire tourist session. Require
-- sustained high throttle in low gear, no obstacle ahead and a straight line.
-- A slow hairpin, queue for pit exit or a single shift does not qualify.
function M.crawl(e,frame,a,s,row,dt)
 local p=e.run
 if e.profile~='J' or not p.realisticPace or not p.overtakeEnabled or not frame.started or a.pit or a.offtrack
   or a.teleport or a.player or not a.valid or a.safetyCar or not a.control or a.finished or s.yellow
   or e.incidents.red or e.incidents.neutral or a.gear~=1 or a.kmh<=10 or a.kmh>72
   or (a.gas or 0)<0.8 or (a.brake or 1)>0.05 or abs(a.yawRate or 0)>0.09 or (a.slip or 0)>10
   or (a.pitDistance and a.pitDistance>=0 and a.pitDistance<K.pitZone)
   or (row.front>0 and row.neighbors[row.front].gap<max(25,a.speed*2)) then
  s.gearCrawlFor=0;s.crawling=false; return
 end
 s.gearCrawlFor=min(10,(s.gearCrawlFor or 0)+min(dt,0.25))
 if s.gearCrawlFor>=4 and not s.crawling then
  s.crawling=true; e.stats.crawling=(e.stats.crawling or 0)+1
  if e.log then U.log(e.log,e.time,'INFO',string.format('trafic: %s en premiere depuis %.1f s, %.0f km/h, gaz %.2f',a.name or '',s.gearCrawlFor,a.kmh,a.gas),a.slot) end
 end
end
return M
