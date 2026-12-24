-- Beta 2.0.8.1 d : relecture adversariale du 8 décembre au soir (5 relecteurs, scènes tirées de leurs preuves au banc et
-- des courses du pilote du même jour) ; décisions du pilote par questionnaire : A gardé tout l'épisode avec fin douce,
-- B dans le repère de la piste et tenu, C plafonné par le régulateur arrière (gardé), filtre de l'accordéon partout ;
-- défauts du premier virage attentif corrigés sans question (régression, défaut évident).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local FirstLap=require('src/firstlap')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
local function lineOf(e,text) for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then return r.message end end end

tests.K_2081C=function()
 assert(K.rejoinThreatHold==1 and K.rejoinRateAge==0.3,'B constants')
 assert(K.firstLapReleaseHold==0.3 and K.modulatorTau>K.fastModulatorTau,'release hold and gentle tau')
end

-- ---------------------------------------------------------------------------------------------------------------
-- Premier virage attentif. Monza, 8 décembre : « premier tour: freinage leger au lancement ignore, Colton Herta a
-- 698 m » ; Silverstone, 8 décembre : retrait à 39 m vers 32 s. Départ arrêté, IA 2 lancée à 150 km/h donne un coup de
-- frein léger à 200 m (libre devant : point posé), puis relâche (point retiré) ; IA 3 à z3 m, 3 m sur le côté, passe
-- ou approche ce point pendant l'attente. Avant : IA 3 finissait son premier virage attentif à ~300 m, en ligne droite.
local function removed(z3)
 local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=false; f.length=5802; E.changed(e)
 F.place(f,1,-3000,100); F.place(f,2,40,150); F.place(f,3,25,150,3); F.place(f,4,0,150)
 F.tick(e,f,1/60)
 assert(FirstLap.arm(e,f,e.time,'depart arrete',true),'armed')
 F.tick(e,f,K.rollT1Min+0.5)
 local z2=200
 local function step(b2)
  F.place(f,1,-3000,100); F.place(f,4,-2000,100)
  local a=F.place(f,2,z2,150,0); a.brake=b2
  local b=F.place(f,3,z3,150,3); b.brake=0
  e.states[2].nextPerception=0; e.states[3].nextPerception=0
  F.tick(e,f,1/60); z2=z2+150/3.6/60; z3=z3+150/3.6/60
 end
 for k=1,10 do step(0.5) end
 local pointAdded=e.fl.count==1 and e.states[2].flPend
 local reached=e.states[3].flReached
 for k=1,25 do step(0) end
 local reset=not e.states[3].flReached and e.fl.count==0
 for k=1,250 do step(0) end
 return {added=pointAdded,reached=reached,reset=reset,on=e.states[3].flOn,lines=count(e,'premier virage attentif fini: Driver_3')}
end
tests.LOCK_FIRST_CORNER_REMOVED_POINT_ALL_2081=function()
 -- 30 m derrière (pas encore au point quand il est retiré : la distance au prochain point saute, jamais lue comme une
 -- zone passée), 15 m et 5 m derrière (passent le point pendant l'attente).
 for _,z3 in ipairs({170,185,195}) do
  local r=removed(z3)
  assert(r.added,z3..': light braking: point added while pending')
  assert(r.reset,z3..': point removed, nobody keeps it as a passed braking zone')
  assert(r.on and r.lines==0,z3..': car 3 still careful on the straight, no end line')
 end
 assert(removed(195).reached,'5 m behind: car 3 had passed the point before it was removed')
end
-- Creux de pédale : zone passée à 280 km/h, une seule image de pédale à 0,1 en plein freinage : le mode continue ; frein
-- relâché K.firstLapReleaseHold s : fin.
tests.LOCK_FIRST_CORNER_PEDAL_DIP_2081=function()
 local LENGTH,POINT=5802,600
 local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=false; f.length=LENGTH; E.changed(e)
 F.place(f,1,-3000,100); F.place(f,2,40,180); F.place(f,3,20,180); F.place(f,4,0,180); F.tick(e,f,1/60)
 assert(FirstLap.arm(e,f,e.time,'depart arrete',true),'armed')
 e.fl.count=1; e.fl.points[1]=POINT/LENGTH; if e.fl.quiet then e.fl.quiet[1]=false end
 F.tick(e,f,K.rollT1Min+0.5)
 local s=e.states[2]; s.flLaunch=false
 local z,kmh=POINT-5,280
 local function at(b) F.place(f,1,-3000,100); local a=F.place(f,2,z,kmh,0); a.brake=b; s.nextPerception=0; F.tick(e,f,1/60); z=z+kmh/3.6/60 end
 for k=1,20 do at(0.9); kmh=kmh-3 end
 assert(s.flReached and s.flOn,'braking zone passed while braking')
 at(0.1); kmh=kmh-1
 for k=1,5 do at(0.9); kmh=kmh-3 end
 assert(s.flOn and e.fl.why.virage==0,'one-frame pedal dip in the braking zone: still careful')
 for k=1,math.ceil(K.firstLapReleaseHold*60)+2 do at(0) end
 assert(not s.flOn and e.fl.why.virage==1,'brake released for K.firstLapReleaseHold s: ended')
end
-- Accordéon : point de la session (M.sessionLearn) jamais appris derrière une voiture plus lente, comme au premier tour ;
-- appris comme avant sans elle. Monza, 8 décembre : 13 IA finissaient leur premier virage attentif vers 395 m.
local function sessionAccordion(gap,lat,kmh3,launched)
 local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=false; f.length=5755; E.changed(e)
 F.place(f,1,-3000,100); F.place(f,2,200,120); F.place(f,3,200+gap,kmh3,lat); F.place(f,4,-2000,100)
 F.tick(e,f,1/60)
 assert(FirstLap.arm(e,f,e.time,'depart arrete',true),'armed')
 if launched then e.states[2].flLaunch=false end
 e.fl.count=0
 local z2,z3=200,200+gap
 for k=1,10 do F.place(f,2,z2,120,0).brake=0; F.place(f,3,z3,kmh3,lat); F.place(f,1,-3000,100); F.place(f,4,-2000,100); e.states[2].nextPerception=0; F.tick(e,f,1/60); z2=z2+120/3.6/60; z3=z3+kmh3/3.6/60 end
 e.fl.count=0; if e.fl.sess then FirstLap.sessionReset(e.fl) end
 for k=1,40 do local kmh=120-k; local a=F.place(f,2,z2,kmh,0); a.brake=0.8; F.place(f,3,z3,kmh3,lat); F.place(f,1,-3000,100); F.place(f,4,-2000,100); e.states[2].nextPerception=0; F.tick(e,f,1/60); z2=z2+kmh/3.6/60; z3=z3+kmh3/3.6/60 end
 local t=e.fl.sess
 return e.fl.count,t and t.count or 0
end
tests.LOCK_ACCORDION_EVERYWHERE_2081=function()
 for _,lat in ipairs({5,0}) do
  local fl,sess=sessionAccordion(45,lat,80)
  assert(fl==0 and sess==0,string.format('lat %d: braking behind a slower car: no first-lap point (%d), no session point (%d)',lat,fl,sess))
 end
 local fl,sess=sessionAccordion(45,5,125)
 assert(fl==1 and sess==1,string.format('car ahead not slower: learned as before (%d, %d)',fl,sess))
 -- Branche hors lancement (départ lancé, ou lancement fini) : même filtre.
 local fl2=sessionAccordion(45,5,80,true); local fl3=sessionAccordion(3000,0,80,true)
 assert(fl2==0 and fl3==1,string.format('launch over: not behind a slower car (%d), learned when free (%d)',fl2,fl3))
 local was=K.firstLapPointSa; K.firstLapPointSa=nil; local _,s0=sessionAccordion(45,5,80); K.firstLapPointSa=was
 assert(s0==1,'2.0.8: session point learned behind the slower car')
end

-- ---------------------------------------------------------------------------------------------------------------
-- (A) Relecture : maintien jugé à chaque image. IA 2 qui évite la voiture 3 en tête-à-queue (obKmh km/h, glissade) :
--  decel : 180 -> 70 km/h en freinant (sous K.avoidKeepLevelKmh en plein freinage) ;
--  release : frein relâché à 0,1 une seconde après le début du freinage (en virage) ;
--  echo : pédale d'AC à 0,45, relue comme le maximum du frein d'AC et de celui de l'app (radar) ;
--  stop : l'obstacle passe sous la vitesse d'obstacle 0,8 s après le début de l'épisode (fin du maintien : baisse en
--  douceur).
local function keepRun(mode,blocked,obKmh)
 local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C)
 local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0; p.firstLapCare=false
 E.changed(e)
 for i=1,4 do local a=f.cars[i]; a.leftWidth=6; a.rightWidth=6; a.aiLevel=1.0 end
 local s=e.states[2]
 local z2,zo=0,(mode=='echo' and 120 or 230)
 local v=mode=='release' and 150 or 180
 obKmh=obKmh or 60
 local base,minLevel,t,tb,ta=nil,9,0,nil,nil
 local trace={}
 for k=1,60*8 do
  F.place(f,1,-20000,150)
  local ok=obKmh
  if mode=='stop' and ta and t-ta>0.8 then ok=10 end
  local o=F.place(f,3,zo,ok,0.8); o.slip=90; o.stopped=0
  local near=zo-z2<=(mode=='release' and 140 or 200)
  local native=0
  if near then tb=tb or t; native=0.8 end
  if mode=='release' and tb and t-tb>1 then native=0.1 end
  if mode=='echo' then native=near and 0.45 or 0 end
  local a=F.place(f,2,z2,v,0)
  a.brake=mode=='echo' and math.max(native,s.appBrake or 0) or native
  if blocked then F.place(f,4,z2+1,v,-2.6) else F.place(f,4,-30000,100) end
  F.tick(e,f,1/60)
  local lv=e.commands[2].level
  if not near or base==nil then base=base and (near and base or lv) or lv end
  if s.state=='AVOID' then ta=ta or t; minLevel=math.min(minLevel,lv); if mode=='stop' and t-ta>0.8 then trace[#trace+1]=lv end end
  if mode=='decel' and near and v>70 then v=v-9*3.6/60 end
  z2=z2+v/3.6/60; zo=zo+ok/3.6/60; t=t+1/60
  if zo-z2<12 then break end
 end
 return base,minLevel,trace,e
end
tests.LOCK_AVOID_KEEP_EPISODE_2081=function()
 for _,c in ipairs({{'decel',false},{'decel',true},{'release',true},{'echo',false}}) do
  local base,min=keepRun(c[1],c[2])
  assert(min>=base-0.03,string.format('%s, blocked %s: level kept for the whole episode (base %.3f, min %.3f)',c[1],tostring(c[2]),base,min))
 end
 -- Fin du maintien dans l'épisode (obstacle sous la vitesse d'obstacle) : baisse en douceur (K.modulatorTau), jamais en
 -- 0,3 s : 0,2 s après, bien plus haut qu'avec la coupure rapide (K.fastModulatorTau).
 local base,min,trace=keepRun('stop',false)
 assert(#trace>20 and min<base-0.1,string.format('obstacle almost stopped: level cut in the end (base %.3f, min %.3f)',base,min))
 local tau=K.modulatorTau; K.modulatorTau=K.fastModulatorTau; local _,_,fast=keepRun('stop',false); K.modulatorTau=tau
 assert(trace[12]>fast[12]+0.05,string.format('gentle cut: %.3f after 0.2 s (fast cut: %.3f)',trace[12],fast[12]))
end

-- ---------------------------------------------------------------------------------------------------------------
-- (B) Scène de LOCK_REJOIN_THREAT_AVOIDED_2081 (Silverstone, 8 décembre : Stromsted revenu à 68 km/h devant Sharp à
-- 186 km/h) : voiture 3 hors piste à lat m, à kmh km/h, cap tourné de 25 degrés vers la file ; drift : écart à la
-- trajectoire qui change de drift fois la composante du cap (1 : revient vraiment ; 0 : longe la piste, comme dans une
-- courbe ; -1 : s'en éloigne) ; aiBrake : frein de l'IA ; blip : vitesse lue une image sur dix.
local function race()
 local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C)
 local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0; p.firstLapCare=false
 E.changed(e)
 for i=1,3 do local a=f.cars[i]; a.leftWidth=6; a.rightWidth=6; a.aiLevel=1.0 end
 F.place(f,1,-20000,150); F.place(f,2,0,180); F.place(f,3,-30000,100); F.tick(e,f,1/60)
 return e,f,p
end
local function rejoin(o)
 local e,f=race()
 local s=e.states[2]
 local st={entries=0,exits=0}; local z2=0; local lat=o.lat or -10; local prev
 local turn=math.rad(25); local lx=(lat<0 and 1 or -1)*math.sin(turn); local lz=math.cos(turn)
 local drift=o.drift or 1
 for k=1,60 do
  F.place(f,1,-20000,150)
  local kmh=(o.blip and k%10==0) and o.blip or (o.kmh or 70)
  local b=F.place(f,3,z2+(o.gap or 25),kmh,lat); b.offtrack=true; b.wheelsOut=4; b.lx=lx; b.lz=lz
  local a=F.place(f,2,z2,o.aiKmh or 186,0); a.brake=o.aiBrake or 0
  F.tick(e,f,1/60)
  if s.state=='AVOID' and prev~='AVOID' then st.entries=st.entries+1 end
  if prev=='AVOID' and s.state~='AVOID' then st.exits=st.exits+1 end
  prev=s.state; st[s.state]=true; st.min=math.min(st.min or 9,e.commands[2].level); st.base=st.base or e.commands[2].level
  z2=z2+(o.aiKmh or 186)/3.6/60
  lat=lat+drift*lx*(o.kmh or 70)/3.6/60
 end
 return st,e,s
end
tests.LOCK_REJOIN_TRACK_FRAME_2081=function()
 for _,side in ipairs({-10,10}) do
  local st,e=rejoin({lat=side})
  assert(st.AVOID and count(e,'retour en piste:')==1,side..': really coming back: avoided, one line')
  -- Imola, 8 décembre : voitures qui longeaient la piste dehors ou s'en éloignaient, prises pour des retours (cap tourné
  -- vers la file dans le repère de l'IA en courbe) : jamais évitées.
  for _,drift in ipairs({0,-1}) do
   local st2,e2=rejoin({lat=side,drift=drift})
   assert(not st2.AVOID and count(e2,'retour en piste:')==0,side..', drift '..drift..': heading toward the lane, not coming back on the track: not avoided')
  end
 end
 -- Écart de vitesse de K.rejoinThreatSa km/h jugé seul : IA à 120 km/h, voiture à 70 (rapport 0,58) : pas une menace ;
 -- IA à 140 : menace.
 -- Trop loin sur le côté dans le repère de la piste (40 m, revient à 8 m/s : encore à plus de K.rejoinThreatLat m).
 local far,ef=rejoin({lat=-40})
 assert(not far.AVOID and count(ef,'retour en piste:')==0,'40 m from the AI line on the track: not avoided')
 local st3=rejoin({aiKmh=120}); local st4=rejoin({aiKmh=140})
 assert(not st3.AVOID and st4.AVOID,'speed difference below K.rejoinThreatSa: not avoided; above: avoided')
end
-- Menace retenue K.rejoinThreatHold s : une vitesse lue hors des seuils une image sur dix ne fait plus sortir de
-- l'évitement (avant : 6 entrées, 6 sorties et 6 lignes en une seconde).
tests.LOCK_REJOIN_HELD_2081=function()
 local st,e=rejoin({blip=115})
 assert(st.entries==1 and st.exits==0,string.format('one episode (entries %d, exits %d)',st.entries,st.exits))
 assert(count(e,'retour en piste:')==1 and (e.stats.rejoinThreat or 0)==1,'one line, counted once')
end
-- A et B : IA qui freine devant une voiture qui revient en piste : niveau coupé (jamais gardé), pas de « niveau garde ».
tests.LOCK_AVOID_KEEP_NOT_FOR_REJOIN_2081=function()
 local st,e=rejoin({aiBrake=0.8})
 assert(st.AVOID and st.min<st.base-0.05,string.format('braking AI, car coming back: level cut (base %.3f, min %.3f)',st.base,st.min))
 assert(count(e,'niveau garde')==0,'never « niveau garde » for a car coming back')
end

-- ---------------------------------------------------------------------------------------------------------------
-- (C) Scène de LOCK_RADAR_EARLY_BRAKE_AHEAD_2081 (Silverstone, 8 décembre : « radar avant: N. Stathos freine derriere
-- Tim Tramnitz (9 m, 29 km/h plus vite), suiveur a 29 m ») ; back : voiture 4 derrière l'IA 2 à back m (+43 km/h).
local function aheadBrake(o)
 local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C)
 local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0; p.firstLapCare=false
 E.changed(e)
 for i=1,4 do local a=f.cars[i]; a.leftWidth=6; a.rightWidth=6; a.aiLevel=1.0 end
 F.place(f,1,-20000,150); F.place(f,2,0,180); F.place(f,3,-30000,100); F.place(f,4,-25000,100); F.tick(e,f,1/60)
 local s=e.states[2]; local mx=0; local z2=1000; local ai=o.aiKmh or 250
 for k=1,30 do
  e.fl.count=1; e.fl.points[1]=((z2+(o.gate or 120))/f.length)%1; if e.fl.quiet then e.fl.quiet[1]=false end
  F.place(f,1,-20000,150)
  local b=F.place(f,3,z2+(o.gap or 10)+5,ai-(o.sa or 25),0); b.brake=1
  local a=F.place(f,2,z2,ai,0); a.brake=s.appBrake or 0
  local c=F.place(f,4,o.back and z2-o.back-5 or -5000,ai+43,0); c.brake=0
  s.nextPerception=0; e.states[4].nextPerception=0
  F.tick(e,f,1/60)
  mx=math.max(mx,e.commands[2].brake or 0)
 end
 return mx,lineOf(e,'radar avant: Driver_2 freine derriere Driver_3')
end
-- Décision du pilote : le régulateur arrière garde son plafond (K.rearBrakeMax) quand une voiture suit de près.
tests.LOCK_RADAR_AHEAD_FOLLOWER_CAP_2081=function()
 local free=aheadBrake({})
 assert(free>K.radarBrakeMax+0.05,string.format('nobody behind: up to K.radarAheadBrakeMax (%.2f)',free))
 local capped,line=aheadBrake({back=29})
 assert(capped>0 and capped<=K.rearBrakeMax+0.001,string.format('follower at 29 m: capped at K.rearBrakeMax (%.2f)',capped))
 assert(line and line:find('suiveur a',1,true) and line:find('(freinage tot devant)',1,true),'logged with the follower: '..tostring(line))
end
-- Bornes : meneur à moins de K.radarAheadLead m de son point (écart de 25 m, point à 60 m de l'IA : 30 m) ; IA sous
-- K.radarAheadKmh km/h : radar comme avant ; avec 55 m : déclenché.
-- 2.2.0 (accord du pilote du 23 décembre 2026, « garder les feux stop ») : l'ancienne règle du radar jugée seule, réaction aux feux stop coupée ici
-- (M.stopLights a son propre verrou, LOCK_BRAKE_LIGHTS_220W) ; mêmes assertions.
tests.LOCK_RADAR_AHEAD_BOUNDS_2081=function()
 local lights=K.stopEnabled; K.stopEnabled=false
 local ok,err=pcall(function()
 local near=aheadBrake({gap=25,sa=50,gate=60}); local ok=aheadBrake({gap=25,sa=50,gate=85})
 assert(near==0 and ok>0,string.format('leader %d m from its point: nothing (%.2f); 55 m: early braking (%.2f)',30,near,ok))
 local slow,line=aheadBrake({aiKmh=140})
 assert(not (line and line:find('freinage tot devant',1,true)) and slow<=K.radarBrakeMax+0.001,string.format('AI under K.radarAheadKmh: as before (%.2f)',slow))
 end); K.stopEnabled=lights; assert(ok,err)
end

-- ---------------------------------------------------------------------------------------------------------------
-- 2.0.8.1 e : cession croisée au virage. Course du pilote du 9 décembre à Monza, Parabolica (« priorite au virage: Julián
-- Jaramillo cede a Phil Orr (nez derriere) » à 171,4 s, puis « Phil Orr cede a Julián Jaramillo (freinage, sans droit a
-- l espace) » à 171,8 s ; contact à 29 km/h, deux tête-à-queue) ; décision du pilote du même jour. IA 2 à l'intérieur,
-- start m de l'IA 3 (négatif : nez derrière), rel km/h plus vite, au gros freinage ; scène de review164n1.
local function crossed(sign,start,rel)
 local e,f=F.scene('C',4)
 e.g.offsetSign=sign; e.g.sideSign=sign; E.changed(e)
 for i=1,f.count do f.cars[i].sideDot=sign end
 F.place(f,1,-5000,100); f.started=true; F.tick(e,f,30)
 for _,i in ipairs({2,3}) do local c=f.cars[i]; c.length=5; c.axleKnown=true; c.axleFront=1.6; c.axleRear=-2; c.mirror=0; c.geomRead=true end
 local z2=start
 F.place(f,2,z2,150,-2*sign); F.place(f,3,0,150,0); F.tick(e,f,0.3)
 local first={}
 for k=1,240 do
  F.place(f,2,z2,150+rel,-2*sign); F.place(f,3,0,150,0)
  f.cars[2].brake=0.95; f.cars[3].brake=0.95; f.cars[2].yawRate=-0.3*sign; f.cars[3].yawRate=-0.3*sign
  F.tick(e,f,1/60)
  for _,i in ipairs({2,3}) do if e.states[i].cornerGiveTo>0 and not first[i] then first[i]=k/60 end end
  z2=z2+rel/3.6/60
 end
 local l23,l32=count(e,'priorite au virage: Driver_2 cede a Driver_3'),count(e,'priorite au virage: Driver_3 cede a Driver_2')
 -- Virage suivant, la cession de l'IA 2 finie depuis longtemps : ligne droite 3 s, puis gros freinage, IA 2 à l'intérieur
 -- 0,4 m devant à la même vitesse : l'IA 3 (sans droit à l'espace) lui cède de nouveau, comme avant.
 for k=1,180 do F.place(f,2,0.4,150,-2*sign); F.place(f,3,0,150,0); f.cars[2].brake=0; f.cars[3].brake=0; f.cars[2].yawRate=0; f.cars[3].yawRate=0; F.tick(e,f,1/60) end
 local later=false
 for k=1,60 do
  F.place(f,2,0.4,150,-2*sign); F.place(f,3,0,150,0)
  f.cars[2].brake=0.95; f.cars[3].brake=0.95; f.cars[2].yawRate=-0.3*sign; f.cars[3].yawRate=-0.3*sign
  F.tick(e,f,1/60); later=later or e.states[3].cornerGiveTo==2
 end
 return first,l23,l32,later
end
tests.LOCK_CORNER_NO_CROSSED_YIELD_2081=function()
 for _,sign in ipairs({1,-1}) do
  for _,rel in ipairs({29,15}) do
   -- Nez derrière puis devant (plus rapide) : l'IA 2 cède d'abord ; l'IA 3 ne lui cède jamais en retour.
   local first,l23,l32,later=crossed(sign,-3.5,rel)
   assert(first[2] and l23==1,sign..', '..rel..': nose behind: car 2 gives way')
   assert(not first[3] and l32==0,string.format('%d, %d: never given back to the car that just gave way (car 3 at %s s)',sign,rel,tostring(first[3])))
   assert(later,sign..', '..rel..': next corner, once that give way is over: car 3 concedes again (unchanged)')
  end
  -- Sans cession avant : la voiture sans droit à l'espace cède au gros freinage, comme avant.
  local first,l23,l32=crossed(sign,0.4,29)
  assert(first[3] and l32==1 and not first[2] and l23==0,sign..': no earlier give way: outside without the right concedes (unchanged)')
 end
end

return tests
