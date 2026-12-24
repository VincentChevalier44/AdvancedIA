-- In-session qualifying director. Never edits the AC leaderboard or the player.
-- Scoring is by completed clean laps within a segment, not session bests.
local Sport=require('src/regulations')
local M={}
local min,max,ceil=math.min,math.max,math.ceil
local function heat(list,group,round,label,minutes,pause,advance)
 list[#list+1]={group=group,round=round,label=label,duration=minutes*60,pause=pause*60,advance=advance}
end
local classNames={[1]='HYP',[2]='LMP2',[3]='LMGT3',[4]='GT4',[5]='OPEN'}
local function classes(_groups,g)
 if g==0 then return '' end
 if g==6 then return 'LMP2 + GT' end
 return classNames[g] or (g==7 and 'A' or 'B')
end

-- Keep official running times where possible. If AC was set up for a shorter
-- session, preserve enough time for an out-lap and a timed lap. If that still
-- won't fit, use one run per group or leave the session open.
function M.plan(code,seconds,groups,lap,n)
 local spec=Sport.info[code]
 if not spec or not spec.format or seconds<=0 then return nil end
 local format=spec.format
 local list={}
 if format=='gp' or format=='knockout' or format=='sq' then
  local sq=format=='sq'
  local current=spec.year>=2026
  local prefix=sq and 'SQ' or 'Q'
  local first=sq and 12 or spec.year==2007 and 15 or spec.year<2014 and 20 or 18
  local last=sq and 8 or current and 13 or spec.year==2007 and 15 or spec.year<2014 and 10 or 12
  heat(list,0,1,prefix..'1',first,7,max(10,ceil((n+10)/2)))
  heat(list,0,2,prefix..'2',sq and 10 or 15,(sq or current) and 7 or 8,10)
  heat(list,0,3,prefix..'3',last,0)
 elseif format=='macau' then
  heat(list,0,1,'Q1',30,15,8)
  heat(list,0,2,'SUPERPOLE',max(8,ceil((4*lap+105)/60)),0)
 elseif format=='wec' then
  for _,g in ipairs(groups) do
   heat(list,g,1,classes(groups,g)..' Q',12,4,10)
   heat(list,g,2,classes(groups,g)..' HP',10,4)
  end
 elseif format=='lemans' then
  for r=1,3 do
   for _,g in ipairs(groups) do
    heat(list,g,r,classes(groups,g)..({' Q',' H1',' H2'})[r],({30,20,15})[r],5,(g==6 and {12,8} or {15,10})[r])
   end
  end
 elseif format=='sroSprint' or format=='sroEndurance' then
  for r=1,format=='sroEndurance' and 3 or 2 do
   for k,g in ipairs(groups) do
    -- In GTWC Endurance the two groups run back-to-back. The break
    -- belongs between changes of driver, not between A and B.
    local pause=format=='sroEndurance' and (k==#groups and 5 or 0) or 2
    heat(list,g,r,'Q'..r..classes(groups,g),10,pause)
   end
  end
 end
 if #list==0 then return nil end
 local function duration()
  list[#list].pause=0
  local d=0
  for _,h in ipairs(list) do d=d+h.duration+h.pause end
  return d
 end
 local total=duration()
 local factor=min(1,seconds/total)
 local compact=false
 for _,h in ipairs(list) do
  if h.duration*factor<max(100,2.4*lap) then
   if #groups<2 or seconds/#groups<2.6*lap then return nil end
   list={}; compact=true
   for _,g in ipairs(groups) do heat(list,g,1,classes(groups,g)..' Q',seconds/#groups/60,1) end
   total=duration(); factor=seconds/total
   break
  end
 end
 local extra=max(0,seconds-total)
 local breaks=0
 if format~='macau' then
  for _,h in ipairs(list) do if h.pause>0 then breaks=breaks+1 end end
 end
 local cursor=0
 for _,h in ipairs(list) do
  h.start=cursor
  h.finish=cursor+h.duration*factor
  -- Keep group changes consecutive. Macau has a fixed 15-minute break.
  cursor=h.finish+h.pause*factor+(h.pause>0 and breaks>0 and extra/breaks or 0)
  h.nextAt=cursor
 end
 list[#list].finish=seconds; list[#list].nextAt=seconds
 return {code=code,format=format,heats=list,short=factor<0.999,compact=compact,total=seconds,lap=lap,
  index=1,rows={},buckets={},active=true,elapsed=0,stamp=0,entered=0}
end

local function division(format,s)
 if format=='wec' or format=='lemans' then
  local class=s.classified and s.class or 5
  return class,format=='lemans' and (class==2 or class==3) and 6 or class
 end
 if format=='sroSprint' or format=='sroEndurance' then
  local grade=s.persona and s.persona.grade
  local silverOrBronze=(grade or 2)>=3
  return 0,(silverOrBronze==(format=='sroEndurance')) and 7 or 8
 end
 return 0,0
end
local function id(a) return a.identity or a.id or '' end
local function member(a) return a and a.valid and not a.safetyCar and (a.control or a.player) end
local function note(e,text) if e.note then e.note('INFO','qualifications: '..text,-1) end end
local function open(t,e,reason)
 t.schedule={active=false,reason=reason,code=e.run.sport}
 note(e,'seance libre ('..reason..')')
end
local function start(t,e,f,now)
 local p=e.run
 local left=f.left or 0
 if left<=0 then return end
 local elapsed=max(0,f.time or 0)
 if elapsed>45 then open(t,e,'chargement en cours de seance'); return end
 local seconds=left+elapsed
 if seconds>12*3600 or (f.sessionMinutes or 0)>0 and math.abs(seconds-f.sessionMinutes*60)>90 then
  open(t,e,'horloge incertaine');return
 end
 local n,has,groups=0,{},{}
 local unknown=false
 for i=1,f.count do
  local a=f.cars[i]
  if member(a) then
   local c,g=division(p.format,e.states[i])
   if c==5 then unknown=true end
   if not has[g] then groups[#groups+1]=g; has[g]=true end
   n=n+1
  end
 end
 if n<2 then return end
 if unknown and #groups>1 then open(t,e,'classes incompletes');return end
 local function priority(g) return g==1 and 9 or g==3 and 1 or g end
 table.sort(groups,function(a,b) return priority(a)<priority(b) end)
 local lap=max(40,(f.length or 0)/(p.series=='F1' and 51 or 42))
 local q=M.plan(p.sport,seconds,groups,lap,n)
 if not q then open(t,e,'temps insuffisant pour les phases'); return end
 q.scoringOnly=e.stopCap==false or e.pitCap==false
 q.began=now-elapsed; q.startClock=elapsed; q.lastTime=now; q.count=f.count
 q.track=f.track; q.layout=f.layout; q.driverCount=n
 q.wait=0; q.direction=0
 for i=1,f.count do
  local a=f.cars[i]
  if member(a) then
   local class,group=division(p.format,e.states[i])
   q.rows[i]={id=id(a),index=i,class=class,group=group,lap=a.lap or 0,best=0,stamp=0,rank=0,previous=0,
    laps=0,rounds=0,sum=0,times={},stamps={},name=a.name or '?'}
  end
 end
 t.schedule=q
 note(e,string.format('%s, %d phases%s',p.sport,#q.heats,q.compact and ', groupes seuls' or q.short and ', horaires adaptes' or ''))
end

local function better(a,b)
 if a.best~=b.best then return a.best>0 and (b.best<=0 or a.best<b.best) end
 if a.stamp~=b.stamp then return a.stamp<b.stamp end
 if a.previous~=b.previous then return a.previous<b.previous end
 return a.index<b.index
end

local function rank(q,buckets)
 for _,list in pairs(buckets or q.buckets) do
  table.sort(list,better)
  for k,r in ipairs(list) do r.rank=k end
 end
 if not buckets or buckets==q.buckets then q.dirty=false end
end
local function enter(q,e,f)
 local h=q.heats[q.index]
 q.heat=h; q.buckets={}; q.entered=q.index
 local n=0
 for i=1,q.count do
  local r=q.rows[i]
  if r then
   r.inGroup=r.group==h.group and not r.out
   if not r.linger then
    r.flying=false; r.invalid=false; r.attempts=0; r.departed=false; r.parked=false
    r.lap=f.cars[i] and f.cars[i].lap or 0
   end
   if r.inGroup then
    n=n+1
    r.previous=r.rank; r.best=0; r.laps=0; r.stamp=0; r.rank=0; r.round=h.round
    local bucket=q.buckets[r.class]
    if not bucket then bucket={};q.buckets[r.class]=bucket end
    bucket[#bucket+1]=r
   end
  end
 end
 local pos=0
 local margin=max(0,h.finish-h.start-2.3*q.lap)
 for i=1,q.count do
  local r=q.rows[i]
  if r and r.inGroup then
   local reverse=q.format=='macau' and h.round==2
   local order=reverse and max(0,n-max(r.previous,1)) or pos
   local spread=min(margin/max(1,n-1),reverse and 15 or 4)
   r.readyAt=h.start+order*spread
   pos=pos+1
  end
 end
 note(e,string.format('%s, %d voiture(s), %.1f min',h.label,n,(h.finish-h.start)/60))
end
local function finish(q,e,h,buckets)
 h=h or q.heat
 buckets=buckets or q.buckets
 rank(q,buckets)
 for _,list in pairs(buckets) do
  local valid=0
  for _,r in ipairs(list) do
   if r.best>0 then
    valid=valid+1; r.times[h.round]=r.best; r.stamps[h.round]=r.stamp; r.sum=r.sum+r.best; r.rounds=r.rounds+1
   end
   if valid==0 and h.round>1 and (q.format=='wec' or q.format=='lemans') and r.times[h.round-1] then
    -- No time at all in this Hyperpole. Fall back to the last completed phase.
    r.best=r.times[h.round-1]; r.stamp=r.stamps[h.round-1]; r.round=h.round-1
    r.fromPrevious=true
   end
   if h.round==1 and (q.format=='gp' or q.format=='sq') and list[1].best>0 and not q.wet then
    r.outside107=r.best>1.07*list[1].best
   end
   -- Fail open for an entire group with missing timing. Never take the
   -- whole grid out of a session because a mod did not publish its times.
   if h.advance and list[1].best>0 and r.rank>h.advance then r.out=true end -- 2.2.0 (relecture du 21 déc., soir) : sans chrono mais qualifiée au rang (drapeau rouge en Q1, plateau réduit) : elle passe
  end
  if #list>0 then note(e,string.format('%s, %d chronos, P1 %s %.3f s',h.label,valid,valid>0 and list[1].name or '-',list[1].best)) end
 end
end

local function sample(q,r,e,a,elapsed,h)
 h=h or q.heat
 local lap=a.lap or 0
 -- 2.2.0 (qualifications en jeu du 23 déc.) : voiture du joueur en pilote automatique : AC marque tous ses tours « coupés », même
 -- propres (elle n'avait jamais de chrono) ; les sanctions de l'app, elles, comptent toujours.
 local auto=a.index==0 and a.autopilot==true
 if not r.inGroup and not r.linger then r.flying=false;r.lap=lap;return end
 if a.pit or a.inPitBox or a.teleport or e.incidents.red or a.lapValid==false then
  r.invalid=true;r.flying=false;r.lap=lap;return
 end
 if lap~=r.lap then
  local last=a.lastLap or 0
  local pen=e.sanctions and e.sanctions.cars and e.sanctions.cars[r.index]
  if lap==r.lap+1 and r.flying then
   r.attempts=r.attempts+1
   if not r.invalid and (auto or a.lastLapValid~=false) and last>5 and last<3600 and
      not (pen and (pen.invalidLap==r.lap or pen.invalidNext==r.lap)) then
    r.laps=r.laps+1
    if r.best<=0 or last<r.best then
     q.stamp=q.stamp+1;r.best=last;r.stamp=q.stamp;q.dirty=true
    end
   end
  end
  r.lap=lap; r.invalid=false; r.crossedAt=elapsed
  r.flying=elapsed<h.finish and (q.format~='macau' or h.round~=2 or r.attempts<2)
 end
 -- Tour annulé par AC ou par les sanctions de l'app (vu plus haut) seulement : une image avec trois roues dehors, pardonnée
 -- par src/sanctions.lua (durée courte, trafic, ligne des IA hors des limites), annulait tous les chronos des IA.
 if a.lapNowValid==false and not auto then r.invalid=true end
end

-- The timing line stays open for a lap started before the flag even if
-- another class has its green light. At most one other group can finish.
local function closePrevious(q,e,f,force)
 local tail=q.tail
 if not tail then return end
 local pending=false
 for i,r in pairs(tail.racing) do
  local a=f.cars[i]
  if a and a.valid and id(a)==r.id and q.elapsed<=tail.deadline then
   sample(q,r,e,a,q.elapsed,tail.heat)
   if not force and r.flying and not r.invalid and not a.finished then pending=true
   else r.linger=nil; tail.racing[i]=nil end
  else r.linger=nil; tail.racing[i]=nil end
 end
 if pending then return end
 finish(q,e,tail.heat,tail.buckets)
 q.tail=nil
end

local function transition(q,e,f)
 closePrevious(q,e,f,true)
 local h=q.heat
 local deadline=h.finish+1.6*q.lap
 if q.heats[q.index+1].group~=h.group and q.elapsed<=deadline then
  local racing={}
  for i,r in pairs(q.rows) do
   local fresh=r.crossedAt and q.elapsed-r.crossedAt<=1.6*max(q.lap,r.best)
   if fresh and r.inGroup and r.flying and not r.invalid then r.linger=true; racing[i]=r end
  end
  if next(racing) then q.tail={heat=h,buckets=q.buckets,deadline=deadline,racing=racing} end
 end
 if not q.tail then finish(q,e) end
 q.index=q.index+1
 enter(q,e,f)
end

-- Select an entrant's simulated crew role without changing a manual driver.
function M.grade(p,s,stage)
 local grade=s.persona.grade
 if not p.proAmEnabled or p.series~='WEC' or not grade or not s.classified then return nil end
 if s.class==1 then return grade>2 and grade-2 or grade end
 if s.class==3 and stage then
  if stage==1 then return 4 end
  return p.sport=='LeMans' and min(grade,2) or 3
 end
 if s.class==2 and stage then return stage==1 and max(3,grade) or min(grade,2) end
 return nil
end

local function sprintGrid(rows,round)
 local grid={}
 for _,r in pairs(rows) do grid[#grid+1]=r end
 table.sort(grid,function(a,b)
  local left,right=a.times[round] or math.huge,b.times[round] or math.huge
  if left~=right then return left<right end
  local one,two=a.stamps[round] or 0,b.stamps[round] or 0
  if one~=two then return one<two end
  return a.index<b.index
 end)
 for i,r in ipairs(grid) do
  r.positions=r.positions or {}
  r.positions[round]=i
 end
 return grid
end

local function standings(q)
 if q.format=='sroSprint' and not q.compact then
  q.grids={sprintGrid(q.rows,1),sprintGrid(q.rows,2)}
  q.standings={[0]=q.grids[1]}
  for i,r in ipairs(q.grids[1]) do r.position=i end
  return
 end
 -- No insertion into AC's own leaderboard. Publish a stable, internal order.
 local groups={}
 for _,r in pairs(q.rows) do
  local list=groups[r.class]
  if not list then list={}; groups[r.class]=list end
  list[#list+1]=r
  if q.format=='sroEndurance' and r.rounds>0 then r.average=r.sum/r.rounds end
 end
 for _,list in pairs(groups) do
  if q.format=='sroEndurance' then
   table.sort(list,function(a,b)
    if a.rounds~=b.rounds then return a.rounds>b.rounds end
    if a.average~=b.average then return a.average<b.average end
    return better(a,b)
   end)
  else
   table.sort(list,function(a,b)
    if a.round~=b.round then return (a.round or 0)>(b.round or 0) end
    return better(a,b)
   end)
  end
  for i,r in ipairs(list) do r.position=i end
 end
 q.standings=groups
end
function M.update(t,e,f,now)
 local p=e.run
 if not (e.profile=='Q' and p.format and p.qualiRuns and f.type==2) then
  t.schedule=nil
  return nil
 end
 if f.online or f.replay or f.paused then return nil end
 local q=t.schedule
 if q and q.code~=p.sport then t.schedule=nil;q=nil end
 if not f.started and not (q and f.finished) then
  if q then t.schedule=nil end
  return nil
 end
 if not q then start(t,e,f,now);q=t.schedule end
 if not q or not q.active then return nil end
 local clock=max(0,f.time or 0)
 local left=max(0,f.left or 0)
 local elapsed=max(clock,left>0 and q.total-left or 0)
 if f.finished then elapsed=max(q.elapsed,elapsed) end
 if elapsed<q.elapsed-2 or (f.count~=q.count) then
  open(t,e,'grille ou horloge modifiee'); return nil
 end
 if elapsed>q.elapsed then q.lastTime=now end
 if now-q.lastTime>4 and not e.incidents.red and elapsed<q.total-1 and not f.finished then
  open(t,e,'horloge immobile');return nil
 end
 q.elapsed=max(q.elapsed,elapsed)
 if not q.heat then enter(q,e,f) end
 while q.heats[q.index+1] and q.elapsed>=q.heat.nextAt do
  transition(q,e,f)
 end
 closePrevious(q,e,f,f.finished)
 local h=q.heat
 q.interval=q.elapsed>=h.finish
 q.left=max(0,(q.interval and h.nextAt or h.finish)-q.elapsed)
 q.wet=q.wet or e.weather and e.weather.wet
 local pending=false
 for i=1,f.count do
  local a,r=f.cars[i],q.rows[i]
  if r and member(a) and id(a)~=r.id then open(t,e,'changement de pilote'); return nil end
  if r and member(a) then
   if not r.linger then sample(q,r,e,a,q.elapsed) end
   local super=q.format=='macau' and h.round==2
   if super and r.inGroup then
    if a.pit or a.inPitBox then
     if r.departed then r.parked=true end
    elseif q.elapsed>=r.readyAt then r.departed=true end
   end
   r.remaining=h.finish-q.elapsed
   r.finishLap=r.linger or r.inGroup and q.interval and r.flying
   if r.finishLap and not a.finished and not r.invalid then pending=true end
   r.returning=not r.linger and (not r.inGroup or q.interval and not r.finishLap or super and (r.attempts>=2 or r.parked))
   r.hold=r.returning or q.interval or r.inGroup and q.elapsed<r.readyAt
   if r.inGroup and a.inPitBox and r.remaining<q.lap*1.12 then r.hold=true end
   if not r.linger then r.role=M.grade(p,e.states[i],r.inGroup and h.round or nil) end
  end
 end
 if q.dirty then rank(q) end
 if left<=0 and q.elapsed>=q.total-1 and not f.finished and pending then
  q.finishing=q.finishing or now
  if now-q.finishing<max(90,2*q.lap) then q.player=q.rows[f.player];return q end
 end
 if f.finished or left<=0 and q.elapsed>=q.total-1 then
  closePrevious(q,e,f,true)
  finish(q,e);standings(q);q.active=false;q.done=true
  e.lastQualifying=q
  return nil
 end
 q.player=q.rows[f.player]
 return q
end

-- No stopping on track. A missed invitation to pit only results in a normal
-- pit request; the driver can finish a flying lap during the interval.
function M.gate(q,r,e,a,i,c,cmd)
 if not q or q.scoringOnly or not r or a.player or not a.control or a.finished or a.safetyCar or not a.valid then return false end
 if e.incidents.red or e.incidents.neutral or (e.incidents.gate and e.incidents.gate[i]) or cmd.penaltyPass or cmd.recover then return false end
 if a.inPitBox and r.hold and e.stopCap~=false then
  cmd.pitHold=true; c.phase='box'; c.called=false; c.lanePlanned=false; c.stay=false; c.formatHold=true
  if not a.repairingNative and not a.servingNative then cmd.laneServed=true end
  return true
 end
 if not a.pit and r.returning then
  cmd.rulePit=true; c.phase='in'; c.called=true
  return true
 end
 return false
end

function M.rebase(q,amount)
 if q and q.active then q.began=q.began-amount;q.lastTime=q.lastTime-amount;if q.finishing then q.finishing=q.finishing-amount end end
end
return M
