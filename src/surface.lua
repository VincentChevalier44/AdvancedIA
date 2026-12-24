-- Observe a vertical impulse followed by actual loss of direction. Remember at
-- most six trouble spots for this car and this session. A smooth crest, a curb
-- without slip, a contact and a teleport do not create a slow zone.
local U=require('src/util')
local K=require('src/config').K
local M={}
local min,max,abs=math.min,math.max,math.abs

local function learn(s,a,frame,now,peak,e)
 local list=s.roughList
 if not list then list={};s.roughList=list end
 local hit
 for i=1,#list do
  if abs(U.spline(s.roughAt-list[i].x))*frame.length<28 then hit=list[i];break end
 end
 if not hit then
  hit={x=s.roughAt,kmh=a.kmh,confidence=0,last=-math.huge}
  local index=(s.roughIndex or 0)%6+1
  list[index]=hit; s.roughIndex=index
 end
 if now-hit.last<8 then return end
 hit.last=now; hit.confidence=min(1,hit.confidence+(peak>=9 and 0.8 or 0.45))
 hit.kmh=min(hit.kmh,a.kmh);hit.passed=nil
 e.stats.roughLearned=(e.stats.roughLearned or 0)+1
 if e.log then U.log(e.log,now,'INFO',string.format('vibreur ou bosse: %s, derive %.1f deg apres une secousse a %.0f m',a.name or '',peak,hit.x*frame.length),a.slot or -1) end
end
function M.observe(e,frame,a,s,ay,now,dt)
 local vy=a.verticalSpeed
 local last=s.roughVelocity
 s.roughVelocity=vy
 local slip=a.slip or 0
 local prev=s.roughSlip or 0
 s.roughSlip=slip
 if s.roughID~=(a.identity or a.id) or s.roughSession~=e.session or s.roughGen~=e.raceGen then
  s.roughID=a.identity or a.id; s.roughSession=e.session; s.roughGen=e.raceGen
  s.roughList=nil;s.roughIndex=nil;s.roughTime=nil;s.roughThrottle=1;return -- 2.2.0 (relecture du 21 déc., soir) : l'index suit la liste, sinon panique à la bosse suivante
 end
 if a.teleport or (s.roughSeen and (now-s.roughSeen>0.22 or now<s.roughSeen)) then last=nil;s.roughTime=nil;ay=0 end
 s.roughSeen=now
 if a.collided or a.offtrack or a.safetyCar or not a.control or not a.splineValid or not frame.started or not e.runtimeG.useSlideAssist
    or a.kmh<K.bumpKmh or dt<=0 or dt>0.12 or e.incidents.neutral or e.incidents.red or s.yellow or a.teleport then
  s.roughTime=nil;return
 end
 if vy and last then ay=abs(vy-last)/dt end
 if s.roughTime then
  if now-s.roughTime>0.45 or now<s.roughTime then s.roughTime=nil
  elseif slip>max(6,s.roughBase+3.5) and slip<32 then learn(s,a,frame,now,slip,e);s.roughTime=nil end
 elseif ay>=K.bumpAy and ay<280 and prev<6 then s.roughTime=now; s.roughAt=a.spline; s.roughBase=prev end
end

local function anticipation(s,a,length,now)
 local list=s.roughList
 if not list or not a.splineValid or length<=0 then return 0 end
 local amount=0
 for i=1,#list do
  local h=list[i]
  if h.confidence>0 and now-h.last>8 then
   local dist=U.spline(h.x-a.spline)*length
   local seconds=dist/max(1,a.speed)
   if seconds>=-0.18 and seconds<1.15 and a.kmh>=h.kmh*0.88 then
    local rise=U.clamp((1.15-seconds)/0.70,0,1)
    local fall=U.clamp((seconds+0.18)/0.42,0,1)
    amount=max(amount,min(rise,fall)*h.confidence*0.10)
    h.approach=true
   elseif h.approach and seconds< -0.5 then
    h.approach=false;h.confidence=max(0,h.confidence-0.23)
   end
  end
 end
 return amount
end

function M.resolve(e,frame,now,dt)
 local enabled=e.runtimeG.useSlideAssist~=false and frame.started and not frame.online and not frame.replay and not frame.paused
  and not e.incidents.red and not e.incidents.neutral and not e.incidents.formation
 for i=1,frame.count do
  local a,s,cmd=frame.cars[i],e.states[i],e.commands[i]
  -- The anti-slide grip (src/slide.lua, x K.slideGrip) is kept for the applier; this only adds a throttle lift.
  local correction=cmd.slideGrip or 1
  if not enabled or not cmd.active or not a.valid or not a.control or a.player or a.safetyCar or a.pit or a.offtrack or a.teleport
    or a.finished or s.yellow or s.alongside or s.rearClose or a.kmh<60 or (a.brake or 1)>K.ruleBrake or s.state=='AVOID' then
   s.roughThrottle=1
  else
   local lift=anticipation(s,a,frame.length,now)
   if correction>1 and (a.slip or 0)>5 and (a.gas or 0)>0.5 then
    lift=max(lift,min(0.13,(correction-1)*0.65))
   end
   local before=s.roughThrottle or 1
   s.roughThrottle=U.approach(before,1-lift,dt*(lift>0 and 0.65 or 0.38))
   if s.roughThrottle<1 then
    if before==1 then e.stats.roughLifts=(e.stats.roughLifts or 0)+1 end
    cmd.throttleLimit=min(cmd.throttleLimit or 1,s.roughThrottle)
   end
  end
 end
end
return M
