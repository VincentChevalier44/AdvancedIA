-- Virtual crews. AC provides one car and one driver name per entry. Only the
-- behaviour changes at a real box visit. There is no forced stop or name edit.
local U=require('src/util')
local Persona=require('src/persona')
local M={}
local function gradeFor(c,d)
 if c.hyper then return d==2 and 2 or 1 end
 if c.wec and c.gt then return d==1 and 4 or d==2 and 3 or 1 end
 if c.wec then return d==1 and 3 or d==2 and 2 or 1 end
 if c.am then return d==1 and 4 or d==2 and c.count==3 and 3 or 2 end
 return d==1 and 2 or 1
end
-- WEC 2026 13.2.3. Never interpret a shorter AC heat as a six-hour race.
function M.minimum(sport,class,minutes,grade)
 if sport~='Endurance' or class~=3 or (grade~=3 and grade~=4) then return 0 end
 if minutes==360 or minutes==480 or minutes==600 then return minutes*60*7/24 end
 return 0
end
local function create(e,f,s,a,i)
 local sport=e.run.sport
 local c={sport=sport,class=s.class,gen=e.raceGen,identity=a.identity or a.id,slot=1,count=sport=='GT' and 2 or 3,
  am=U.unit(e.runtimeG.seed,s.driverKey or i,48177)<0.35,wec=e.run.series=='WEC',hyper=s.classified and s.class==1,gt=s.classified and s.class==3,
  time={0,0,0},continuous=0,stints=0,changes=0,box=false,stopped=0,track=false}
 c.minutes=f.timedRace and f.sessionMinutes or 0
 c.grade=gradeFor(c,1)
 return c
end
local function change(e,c,a,i,now)
 if not c.box or c.stopped<0.7 or c.continuous<=0 then return end
 local required=M.minimum(c.sport,c.class,c.minutes,c.grade)
 local progress=e.race.progress or -1
 local share=progress>=0 and progress or 0
 if required>0 and c.time[c.slot]<required then return end
 if c.count==2 then
  -- The simulated sprint handover happens during the scheduled stop.
  if c.slot==2 then return end
  local pc=e.pits.cars[i]
  if e.pits.gtWindow and pc.identity==c.identity then
   if not pc.doneInWindow or pc.windowStops<1 then return end
  elseif share<e.run.pitWindowOpenPct/100 or share>e.run.pitWindowClosePct/100 then return end
 elseif required<=0 then
  local target=c.wec and 100*60 or 58*60
  if c.continuous<target and (share<=0 or share<(c.changes+0.65)/c.count) then return end
 end
 local nextDriver=c.slot%c.count+1
 if c.time[nextDriver]>0 and (share>=0.9 or c.continuous<80*60) then return end
 c.slot=nextDriver; c.grade=gradeFor(c,nextDriver); c.changes=c.changes+1; c.continuous=0
 if e.log then U.log(e.log,now,'INFO',string.format('equipage: %s pilote %d/%d, temps de conduite %.1f / %.1f / %.1f min',
  a.name or '',c.slot,c.count,c.time[1]/60,c.time[2]/60,c.time[3]/60),i) end
end
local function advance(e,f,s,a,i,now,dt)
 local c=s.crew
 if not c or c.sport~=e.run.sport or c.gen~=e.raceGen or c.identity~=(a.identity or a.id) then
  c=create(e,f,s,a,i); s.crew=c
 elseif s.classified and (s.class~=c.class or s.class==1 and not c.hyper or s.class==3 and not c.gt) then
  c.class=s.class; c.hyper=c.class==1; c.gt=c.class==3; c.grade=gradeFor(c,c.slot)
 end
 if not f.started or e.incidents.formation or e.incidents.red or f.paused or f.finished or a.finished then return end
 if a.pit or a.inPitBox then
  if c.track then c.stints=c.stints+1; c.track=false end
  if a.inPitBox and (a.kmh or 0)<1 and not e.commands[i].penaltyPass then
   c.stopped=c.stopped+dt; c.box=true
  end
 elseif not a.teleport then
  if not c.track then
   change(e,c,a,i,now)
   c.stopped=0; c.box=false; c.track=true
  end
  c.time[c.slot]=c.time[c.slot]+dt
  c.continuous=c.continuous+dt
 end
end

-- Cache the name independently from AC's session-specific grid position.
-- Duplicate display names are distinguished by occurrence in the entry list.
local function bind(s,a,f,i)
 local name=a.baseName or a.name or ''
 if s.driverName==name and s.driverCar==a.id then return end
 s.driverName=name; s.driverCar=a.id
 local duplicate=0
 for j=1,i-1 do
  local b=f.cars[j]
  if b.valid and (b.baseName or b.name or '')==name then duplicate=duplicate+1 end
 end
 s.driverKey=Persona.key(name,duplicate)
end

function M.update(e,f,now,dt)
 local p=e.run
 local enabled=e.profile=='C' and p.proAmEnabled and (p.series=='WEC' or p.series=='GT' and p.sport~='Macau')
 -- A mood switch must not roll a different driver's skill or baseline.
 local stable=p.realisticPace==true
 if not (stable or enabled or e.hadCrews) then return end
 e.hadCrews=enabled or stable
 for i=1,f.count do
  local a,s=f.cars[i],e.states[i]
  if a.valid and a.control and not a.player and not a.safetyCar then
   if stable then bind(s,a,f,i) else s.driverKey=nil; s.driverName=nil end
   if enabled and not s.excluded then advance(e,f,s,a,i,now,dt)
   elseif s.crew then s.crewGrade=nil; s.crew=nil end
   if s.crew then s.crewGrade=s.crew.grade end
   local seat=s.crew and s.crew.slot or 1
   if s.persona.driverKey~=s.driverKey or s.persona.seat~=seat then
    Persona.refresh(s,e.runtimeG.seed,i,e.profile,p,now)
   end
  end
 end
end
return M
