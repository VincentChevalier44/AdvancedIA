-- 2.0.6 (passe 29, course du pilote du 29 novembre au soir : creux de pédale d'AC de 0,15 s, frein 252 -> 0 -> 246,
-- au milieu d'un vrai premier freinage 239 -> 52 km/h, à -11 % ; pris pour un frein léger relâché par les passes 27 et
-- 28 ; décision du pilote du 30 novembre) : un relâché ne compte qu'après K.firstLapReleaseHold s pédale au repos
-- (FirstLap.brakeHeld, src/firstlap.lua et src/director.lua). Chargé par tests/extended.lua. Noms LOCK_*_206
-- (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local FirstLap=require('src/firstlap')
local K=C.K
local tests={}
tests.K_206R=function()
 assert(K.firstLapReleaseHold==0.3,'pass 29 hold')
 local h,o=FirstLap.brakeHeld(true,0.25,1/60); assert(h==true and o==0,'pedal pressed: braking, release time reset')
 h,o=FirstLap.brakeHeld(false,0,0.15); assert(h==true and o==0.15,'0.15 s off: still the same braking')
 h,o=FirstLap.brakeHeld(false,0.25,0.06); assert(h==false and math.abs(o-0.31)<1e-12,'0.31 s off: released')
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end

-- ---------------------------------------------------------------------------------------------------------------
-- Scène (celle de tests/review206m.lua) : circuit de 5000 m, départ arrêté (feu vert d'AC), préréglage Course, premier
-- tour attentif en service, attente 2 s, carte des lignes droites apprise. Voiture 2 seule devant (libre), voiture 3 à
-- 1,5 s derrière à 80 km/h (33 m) dans la même file, joueur 2500 m devant. Vitesse et pédale de la voiture 2 écrites
-- image par image (l'IA d'AC), la voiture 3 ne freine jamais elle-même.
--  dip : lancement jusqu'à 239 km/h, vrai premier freinage 239 -> 52 km/h (frein 0,8, 150 km/h par seconde) avec, à
--        -11 % (212,7 km/h), un creux de pédale à 0 de 0,15 s (9 images, vitesse tenue), puis le frein revient ;
--  light (témoin) : lancement jusqu'à 176 km/h, frein léger 0,3, 176 -> 166 km/h, puis pédale relâchée 0,5 s (vitesse
--        tenue).
-- trace : une ligne par image (points du premier tour, premier freinage du peloton, lancement, anticipations et commandes
-- de la voiture 3, aspiration du lancement).
local function scene(kind)
 local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C)
 local p=e.profiles.C; p.firstLapCare=true; p.startDelay=2; p.startRelax=25; p.startLaneHold=false; p.personalLineJitter=0
 E.changed(e); E.configure(e); e.g.offsetSign=-1
 f.length=5000; f.started=false
 for i=2,3 do f.cars[i].leftWidth=7.5; f.cars[i].rightWidth=7.5 end
 local function fill() local m=e.aero; local r=math.floor(600*m.bins/f.length+0.5); for b=1,m.bins do m.seen[b]=K.towMapSeen; m.st[b]=1; m.run[b]=r end; m.at=e.time+K.towMapPeriod-0.1 end
 local z=150; local v=0; local gap=80/3.6*1.5
 local s3=e.states[3]
 local r={e=e,f=f,trace={}}
 local function place()
  F.place(f,2,z,v,0); F.place(f,3,z-gap-4.4,v,0); F.place(f,1,z+2500,v,0)
  for i=2,3 do e.states[i].nextPerception=0 end
 end
 fill(); place(); F.tick(e,f,2)
 f.started=true
 local function frame(brake)
  z=z+v/3.6/60; place(); f.cars[2].brake=brake; f.cars[3].brake=0; fill()
  F.tick(e,f,1/60)
  local pts={}; for k=1,e.fl.count do pts[k]=string.format('%.9f',e.fl.points[k]) end
  r.trace[#r.trace+1]=string.format('%s %s %s %s %.9f %.9f %s %.9f %.9f %.9f %.6f',table.concat(pts,','),tostring(e.startPackSpline),tostring(s3.startBraked),tostring(s3.startAhead),s3.startCare or 0,s3.flCare or 0,tostring(s3.flApproach),e.commands[3].caution,e.commands[3].level,e.stats.towLaunch or 0,math.min(1e9,FirstLap.nextPoint(e.fl,f.cars[3],f.length)))
 end
 local function accel(to,rate) while v<to do v=math.min(to,v+rate/60); frame(0) end end
 if kind=='dip' then
  accel(239,60)
  r.onsetFrame=#r.trace+1; r.t=e.time-e.startedAt
  frame(0.8); r.onsetSpline=f.cars[2].spline; r.marker=e.startPackSpline; r.points=e.fl.count; r.ahead3=s3.startAhead
  while v>239*0.89 do v=math.max(239*0.89,v-150/60); frame(0.8) end
  r.dipFrom=#r.trace+1
  for _=1,9 do frame(0) end
  r.dipTo=#r.trace
  while v>52 do v=math.max(52,v-150/60); frame(0.8) end
  frame(0)
  r.after=e.startPackSpline; r.pend=e.startPackPend; r.launch2=e.states[2].flLaunch; r.after3=s3.startBraked
  r.pointsAfter={}; for k=1,e.fl.count do r.pointsAfter[k]=e.fl.points[k] end
 else
  accel(176,60)
  frame(0.3); r.onsetSpline=f.cars[2].spline; r.marker=e.startPackSpline; r.points=e.fl.count; r.ahead3=s3.startAhead
  while v>166 do v=math.max(166,v-20/60); frame(0.3) end
  r.release=#r.trace+1
  for _=1,30 do frame(0) end
  r.after=e.startPackSpline; r.pointsAfter=e.fl.count; r.after3=s3.startBraked; r.ahead3after=s3.startAhead
 end
 r.lines=count(e,'depart: freinage leger de Driver_2 a '); r.flLines=count(e,'premier tour: freinage leger au lancement ignore, Driver_2 a ')
 return r
end
local function fields(line) local o={}; for x in (line..' '):gmatch('([^ ]*) ') do o[#o+1]=x end return o end
local function same(a,b) if #a~=#b then return false,'frames '..#a..' vs '..#b end; for k=1,#a do if a[k]~=b[k] then return false,'frame '..k..': '..a[k]..' | '..b[k] end end return true end
local function with(keys,fn,...)
 local was={}; for k,v in pairs(keys) do was[k]=K[k]; K[k]=v end
 local ok,r=pcall(fn,...)
 for k in pairs(keys) do K[k]=was[k] end
 assert(ok,r); return r
end

tests.LOCK_LAUNCH_PEDAL_DIP_KEEPS_POINT_206=function()
 -- Vrai premier freinage 239 -> 52 km/h avec un creux de pédale d'AC de 0,15 s à -11 % : point du premier tour et premier
 -- freinage du peloton posés au début du freinage dès la première image, gardés pendant le creux et après ; la voiture 3
 -- l'anticipe ; image par image comme les règles des passes 27 et 28 coupées (règle d'avant) ; aucune ligne.
 local on=scene('dip')
 assert(on.t<12,'scene: inside the start window ('..string.format('%.1f',on.t)..' s)')
 assert(on.marker==on.onsetSpline and on.points==1 and on.ahead3==true,'real first braking: point and pack first braking at its onset from the first braking frame, follower anticipating')
 for k=on.dipFrom,on.dipTo do local x=fields(on.trace[k]); assert(x[1]~='' and x[2]~='nil' and x[4]=='true','0.15 s pedal dip: point, pack first braking and follower anticipation kept (frame '..k..': '..on.trace[k]..')') end
 assert(on.after==on.onsetSpline and on.pend==false and on.launch2==false and on.after3==true,'after the braking: pack first braking kept at the onset, committed, launch over, follower launch over')
 assert(#on.pointsAfter==1 and on.pointsAfter[1]==on.onsetSpline,'one braking point, at the onset spline')
 assert(on.lines==0 and on.flLines==0,'no light-brake line for a real braking')
 local off=with({firstLapLaunchReal=false,startPackReal=false},scene,'dip')
 local eq,why=same(on.trace,off.trace)
 assert(eq,'pedal dip in a real braking: every frame as with the rules of passes 27/28 off ('..tostring(why)..')')
 -- Sans attente (règle de test7) : le creux retirait le point et le premier freinage du peloton (la scène passe bien par
 -- le creux).
 local now=with({firstLapReleaseHold=0},scene,'dip')
 assert(not same(on.trace,now.trace) and now.lines==1 and now.flLines==1,'scene check: without the hold the dip was taken for a release')
 -- Témoin : frein léger 176 -> 166 km/h, pédale relâchée 0,5 s : point et premier freinage du peloton retirés (au plus
 -- K.firstLapReleaseHold s plus une image après le relâché), la voiture 3 reprend son lancement, une ligne chacun ; même
 -- état à la fin que sans attente.
 local w=scene('light')
 assert(w.marker==w.onsetSpline and w.points==1 and w.ahead3==true,'light brake: set at the onset as before')
 assert(w.after==nil and w.pointsAfter==0 and w.after3==false and w.ahead3after==false,'light brake released 0.5 s: point and pack first braking removed, follower given back')
 assert(w.lines==1 and w.flLines==1,'one line each')
 local gone; for k=w.release,#w.trace do local x=fields(w.trace[k]); if x[1]=='' and x[2]=='nil' then gone=k-w.release+1; break end end
 assert(gone and gone>=math.floor(K.firstLapReleaseHold*60) and gone<=math.ceil(K.firstLapReleaseHold*60)+1,'removed after the hold ('..tostring(gone)..' frames)')
 local w0=with({firstLapReleaseHold=0},scene,'light')
 local a,b=fields(w0.trace[#w0.trace]),fields(w.trace[#w.trace])
 assert(a[1]==b[1] and a[2]==b[2] and a[3]==b[3] and a[4]==b[4],'end state (points, pack first braking, follower launch) as without the hold ('..w0.trace[#w0.trace]..' | '..w.trace[#w.trace]..')')
end
return tests
