-- Single source of permission for DRS (2011–25) and Overtake (2026).
-- See REGLEMENTS.md for the event documents, limits of the AC spline and fallback.
local U=require('src/util')
local K=require('src/config').K
local RaceStats=require('src/racestats')
local M={}
-- Official length, detection and activation distances (metres), layout aliases, TBC.
local events={
 {5278,4650,4713,'melbourne albert_park',true}, -- australian
 {5451,5130,5250,'shanghai'}, -- chinese
 {5807,5480,5562,'suzuka',true}, -- japanese
 {5412,4908,5057,'miami'}, -- miami
 {4361,3870,3982,'montreal gilles_villeneuve'}, -- canadian
 {3337,2805,2950,'monaco monte_carlo montecarlo'}, -- monaco
 {4657,4047,4271,'barcelona catalunya'}, -- barcelona-catalunya
 {4236,3936,4088,'red_bull_ring redbullring spielberg'}, -- austrian
 {5891,5560,5631,'silverstone',true}, -- british
 {7004,6745,6885,'spa spa_francorchamps'}, -- belgian
 {4381,3974,4121,'hungaroring'}, -- hungarian
 {4259,3431,3648,'zandvoort'}, -- dutch
 {5793,5050,5249,'monza',true}, -- italian
 {5416,5160,5230,'madrid madring'}, -- spanish
 {6003,4177,4270,'baku azerbaijan',true}, -- azerbaijan
 {5543,5110,5160,'sepang malaysia',true}, -- malaysian (Sepang), not Bahrain: label corrected in 2.2.0, data unchanged
 {4927,4350,4430,'singapore marina_bay'}, -- singapore
 {5513,5326,5420,'cota austin circuit_of_the_americas'}, -- united_states
 {4304,3871,4051,'mexico hermanos_rodriguez'}, -- mexico_city
 {4309,3250,3411,'interlagos sao_paulo'}, -- sao_paulo
 {6201,5299,5400,'las_vegas lasvegas'}, -- las_vegas
 {5419,5020,5078,'lusail losail'}, -- qatar
 {5281,5052,5109,'abu_dhabi abudhabi yas_marina yasmarina'}, -- abu_dhabi
}
local function norm(id) return '_'..(id or ''):lower():gsub('[^a-z0-9]+','_')..'_' end
function M.match(track,length,layout)
 if not U.finite(length) or length<=0 then return end
 local key=norm(track)..norm(layout)
 for i=1,#events do
  local t=events[i]
  if math.abs(length-t[1])<=t[1]*0.012 then
   for name in t[4]:gmatch('%S+') do
    if key:find('_'..name..'_',1,true) then return t end
   end
  end
 end
end

-- Some tracks have no zones and CSP versions differ in INI support.
-- Never create or save an INI, never treat a missing value as a start line.
local function readZones(sdk)
 local ini=sdk.INIConfig.trackData('drs_zones.ini')
 if not ini then return end
 local zones={}
 for i=0,15 do
  local section='ZONE_'..i
  local d,a,b=ini:get(section,'DETECTION',-1),ini:get(section,'START',-1),ini:get(section,'END',-1)
  if U.finite(d) and U.finite(a) and U.finite(b) and d>=0 and a>=0 and b>=0 and d<=1 and a<=1 and b<=1
    and (a-d)%1<0.6 and (b-a)%1>0 and (b-a)%1<0.6 then
   zones[#zones+1]={detect=d%1,start=a%1,finish=b%1}
  end
 end
 if #zones>0 then return zones end
end
-- sdk: the CSP table, passed by src/snapshot.lua (the only reader of the SDK with src/applier.lua).
function M.zones(sdk)
 local ok,t=pcall(readZones,sdk)
 if ok then return t end
end

-- There is no CSP convention that the last program is the most powerful one.
-- Select only an explicitly named deployment program. Leave unknown mods alone.
function M.program(sdk,index,count)
 if not sdk or not sdk.getMGUKDeliveryName or count<2 then return end
 local alt
 for j=0,count-1 do
  local ok,name=pcall(sdk.getMGUKDeliveryName,index,j)
  if ok and type(name)=='string' then
   local id=norm(name)
   if id:find('_overtake_',1,true) or id:find('_over_take_',1,true) or id=='_ot_' then return j end
   if id=='_attack_' or id=='_boost_' or id=='_hotlap_' or id=='_hot_lap_' then alt=alt or j end
  end
 end
 return alt
end

local function modernZone(p,f)
 local t=(p.sport=='F1_2026' or p.sport=='Sprint26') and M.match(f.track,f.length,f.layout)
 if t then return {detect=t[2]/t[1],start=t[3]/t[1]},t[5] and 'FIA 2026 TBC' or 'FIA 2026' end
 local best
 if f.drsZones then
  for i=1,#f.drsZones do
   local z=f.drsZones[i]
   if z.detect>=0.65 and (not best or z.detect>best.detect) then best=z end
  end
 end
 if best then return best,'estimation DRS' end
 return {detect=K.overtakeDetect,start=0},'estimation ligne'
end
local function init(e,f,now,modern)
 local p=e.run
 local t={sport=p.sport,profile=e.profile,key=f.trackKey,length=f.length,raw=f.drsZones,modern=modern,cars={},lines={}}
 if modern then
  local z,source=modernZone(p,f)
  t.lines[1]={zone=z,stamps={}}
  t.source=source
  if e.log then U.log(e.log,now,'INFO',string.format('Overtake %s : detection %.1f m, activation %.1f m (projection AC)',source,z.detect*f.length,z.start*f.length),-1) end
 else
  for i=1,#f.drsZones do t.lines[i]={zone=f.drsZones[i],stamps={}} end
  t.source='DRS AC'
 end
 e.drsRule.timing=t
 return t
end
local function passed(x,ds,line)
 return ds>0 and (x-line)%1<ds
end
local function clear(c,lines,i)
 c.valid=false; c.prev=nil; c.armed=false; c.crossed=nil; c.block=false; c.gap=nil; c.pushing=false
 for k=1,#lines do lines[k].stamps[i]=nil; c.right[k]=nil end
end
local function eligible(a)
 return a.valid and a.splineValid and not a.pit and not a.inPitBox and not a.safetyCar and not a.finished and (a.control or a.player)
end
local function detect(line,i,n,limit)
 local stamps=line.stamps
 local own=stamps[i]
 local nearest
 for j=1,n do
  local stamp=stamps[j]
  if i~=j and stamp and stamp<own and (not nearest or stamp>nearest) then nearest=stamp end
 end
 local gap=nearest and own-nearest or nil
 return gap~=nil and gap<limit-1e-8,gap
end

-- Crossing times are interpolated first for the whole field. Otherwise, when two
-- cars pass in the same frame the answer depends on the order of the entry list.
-- 2.2.0 (demande du pilote du 22 décembre : « il me faut ces journaux, si je veux savoir si ça vient de chez nous ou pas ») : une
-- ligne par séance où une voiture a le DRS : zones du circuit et règle de la seconde en service ou non, avec la raison.
function M.zonesNote(e,f,now)
 local dr=e.drsRule
 if dr.zonesSession==f.session and dr.zonesKey==f.trackKey or not f.started or f.replay or f.online then return end
 local any=false; for i=1,f.count do if f.cars[i].valid and f.cars[i].drsPresent then any=true; break end end
 if not any then return end
 dr.zonesSession=f.session; dr.zonesKey=f.trackKey
 local p,z=e.run,f.drsZones
 if not z then U.log(e.log,now,'WARN','DRS: aucune zone valable dans ce circuit (drs_zones.ini absent ou incomplet) : ecart d une seconde impossible a juger, ouverture laissee a AC',-1); return end
 local list=''; for i=1,math.min(#z,6) do list=list..(i>1 and ' ; ' or '')..string.format('%.0f/%.0f-%.0f',z[i].detect*f.length,z[i].start*f.length,z[i].finish*f.length) end
 local why=p.overtakeMode==true and 'Overtake Mode 2026' or p.series~='F1' and 'regles hors F1' or not p.rulesDrs and 'coupee dans les reglages' or e.profile~='C' and 'hors course'
 U.log(e.log,now,'INFO',string.format('DRS: %d zone(s) dans ce circuit (detection/debut-fin en m : %s), regle d une seconde %s',#z,list,why and 'non appliquee ('..why..')' or 'en service'),-1)
end
function M.update(e,f,now,restart)
 M.zonesNote(e,f,now)
 local p,inc,dr=e.run,e.incidents,e.drsRule
 local modern=p.series=='F1' and p.overtakeMode==true
 local race=e.profile=='C'
 if not p.rulesDrs or p.series~='F1' or not (modern or race and f.drsZones)
   or not f.started or f.finished or f.online or f.replay or f.paused then
  dr.timing=nil
  return nil
 end
 local t=dr.timing
 if not t or t.sport~=p.sport or t.profile~=e.profile or t.modern~=modern or t.key~=f.trackKey or t.raw~=f.drsZones or t.length~=f.length then
  t=init(e,f,now,modern)
 end
 local rows,lines=t.cars,t.lines
 local blocked=e.weather.wet or inc.neutral or inc.red or inc.formation
 local dt=now-(t.last or now)
 t.last=now
 if inc.red then t.afterSC=nil
 elseif race and modern and inc.neutral and inc.neutralMode=='sc' and not inc.formation then t.afterSC=true end
 if restart and t.afterSC then t.scAt=now; t.afterSC=nil end
 local waiting=false
 local leader
 for i=1,f.count do
  local a=f.cars[i]
  local c=rows[i]
  if not c then c={right={}}; rows[i]=c end
  local ok=eligible(a)
  local x=a.spline
  local ds=ok and c.prev and (x-c.prev)%1 or 0
  local reset=not ok or dt<0 or dt>1 or c.identity~=a.identity or ds*f.length>math.min(K.deltaJump,math.max(6,dt*145+3))
  if reset or blocked then
   clear(c,lines,i)
   c.identity=a.identity
   ds=0
  end
  -- Record the location even under SC to catch a crossing on the green frame.
  c.prev=ok and x or nil
  c.valid=ok and not blocked and not reset
  c.ds=ds
  if ok and not blocked then
   if a.position==1 then leader=i end
   if t.scAt then
    if passed(x,ds,0) then c.crossed=true end
    if not c.crossed and not (inc.cars and inc.cars[i] and inc.cars[i].incident) then waiting=true end
   end
   if race and ds>0 then
    for k=1,#lines do
     local line=lines[k]
     local tail=(x-line.zone.detect)%1
     if tail<ds then line.stamps[i]=now-tail/ds*dt end
    end
   end
  end
 end
 if t.scAt and (not waiting or now-t.scAt>math.max(120,f.length/12)) then t.scAt=nil end
 if blocked or restart then t.enabled=false end
 if not blocked and not t.scAt and (not race or not modern or not leader or lines[1].stamps[leader]) then t.enabled=true end
 for i=1,f.count do
  local a,c=f.cars[i],rows[i]
  local x,ds=a.spline,c.ds
  c.block=false
  if c.valid and race then
   for k=1,#lines do
    local line=lines[k]; local z=line.zone
    if passed(x,ds,z.detect) then
     local right,gap=detect(line,i,f.count,modern and p.overtakeModeGap or 1)
     c.right[k]=right and t.enabled==true
     c.gap=gap
    end
    if modern then
     if passed(x,ds,z.start) then
      c.armed=c.right[k]==true and t.enabled==true
      c.right[k]=nil
      if c.armed and e.raceStats then RaceStats.overtake(e.raceStats,i) end
     end
    elseif c.right[k]==false and (x-z.start)%1<(z.finish-z.start)%1 then c.block=true end
   end
  elseif modern then c.armed=c.valid and not race and p.realisticPace==true end -- hors course : seulement en rythme réaliste (2.1.0 : jamais)
 end
 return t
end

function M.deploy(e,a,s,cmd,row,blocked)
 local armed=row and row.valid and row.armed and not blocked or false
 s.overtakeArmed=armed
 -- Without realistic pace, src/director.lua keeps the 2.1.0 MGU-K mode, level fallback and Boost on this arming.
 if not e.run.realisticPace then return end
 cmd.ersMode=nil; cmd.ersTag=nil
 if not row then return end
 local push=armed and cmd.active and a.control and not a.player and not cmd.ersRefused and a.attackProgram~=nil
  and (a.mguk or -1)>=0 and (a.kers or -1)>=(row.pushing and K.boostStop or K.boostCharge)
  and (a.brake or 1)<K.drsAiBrake and (a.gas or 0)>=K.boostGas and (a.cornerYaw or a.corner or 0)>=K.drsAiCorner
  and a.kmh>=K.drsAiKmh and (cmd.throttleLimit or 1)>=K.boostGas and not cmd.pitHold and not cmd.rulePit
 if push then cmd.ersMode=a.attackProgram; cmd.ersTag='Overtake' end
 row.pushing=push
end
return M
