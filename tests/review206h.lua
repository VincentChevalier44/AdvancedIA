-- 2.0.6 z (passe 24, audit des lignes droites du 27 novembre, décisions du pilote du 27 novembre) : pas de priorité au
-- virage dans une courbe prise à fond, enveloppe d'approche d'une zone jaune commencée après le dernier virage, ligne
-- « priorite au virage » une fois par paire et par épisode, et (VERSION D'ESSAI, K.followStraightFree) pas de prudence de
-- suivi en ligne droite derrière une voiture qui ne se rapproche pas. Chargé par tests/extended.lua. Noms LOCK_*_206
-- (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local K=C.K
local tests={}
tests.K_206H=function()
 assert(K.cornerFlatLead==2.0 and K.yellowAfterCorner==true and K.yellowCornerDip==0.9 and K.cornerLogGap==20 and K.cornerLogMin==5,'pass 24 constants')
 -- Version d'essai : un seul interrupteur (vrai dans la version d'essai, faux pour la couper avant publication).
 assert(type(K.followStraightFree)=='boolean','pass 24 test-build switch')
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end

-- ---------------------------------------------------------------------------------------------------------------
-- (1) C1. Course de Bakou du 27 novembre : « priorite au virage: Maxim Shaymiev cede a Ken Williams (nez derriere) » à
-- 256 km/h, 920 m avant le freinage suivant (puis 260 -> 220 km/h, dépassé) ; une autre IA à 310 km/h, 520 m avant ;
-- course du 26 novembre : 272 -> 257 km/h, 210 m avant. Voiture 2 attaque la 3, côte à côte (2,5 m), nez 3 m derrière,
-- dans une courbe rapide (lacet 0,12 rad/s à 280 km/h : a.corner < cornerMin), point de freinage connu à point m devant
-- (nil : inconnu), frein de la voiture 2 : brake.
local function bend(side,point,brake)
 local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C); e.profiles.C.personalLineJitter=0; E.changed(e); F.tick(e,f,0.2)
 F.place(f,1,-5000,0)
 local s=e.states[2]; local v=280; local z=1000; local minThr=1
 for k=1,90 do
  z=z+v/3.6/60
  F.place(f,2,z-3,v,-1.25*side); F.place(f,3,z,v,1.25*side)
  for i=2,3 do f.cars[i].yawRate=0.12; f.cars[i].brake=i==2 and brake or 0 end
  if point then e.fl.count=1; e.fl.points[1]=((z+point)/f.length)%1 else e.fl.count=0 end
  if k==1 then s.state='OVT_HOLD'; s.reason='pass'; s.since=e.time; s.target=3; s.targetSide=side; s.passStartAt=e.time; s.passMinGap=0; s.passName='Cible'; s.passAlongside=true; s.lastPassTarget=3 end
  s.nextPerception=0; e.states[3].nextPerception=0
  F.tick(e,f,1/60)
  minThr=math.min(minThr,e.commands[2].throttleLimit or 1)
 end
 assert(f.cars[2].corner<e.profiles.C.cornerMin,'scene is a corner by the yaw rule ('..tostring(f.cars[2].corner)..')')
 return e,s,minThr
end
tests.LOCK_CORNER_PRIORITY_FLAT_BEND_206=function()
 for _,side in ipairs({1,-1}) do
  -- Courbe à fond, freinage à 600 m (7,7 s) : aucune priorité, aucun lever de pied, l'attaque continue.
  local e,s,thr=bend(side,600,0)
  assert((e.stats.cornerGive or 0)==0 and s.cornerGiveTo==0,side..': flat bend, braking 7.7 s ahead: no corner priority ('..tostring(e.stats.cornerGive)..')')
  assert(thr>=1-1e-9,side..': flat bend: no lift ('..thr..')')
  -- Protections gardées : freinage à 100 m (1,3 s), point inconnu, ou voiture qui freine : la règle s'applique.
  local e2,_,thr2=bend(side,100,0)
  assert((e2.stats.cornerGive or 0)==1 and thr2<=K.cornerGiveLift+1e-9,side..': braking point 1.3 s ahead: gives way and lifts')
  local e3,_,thr3=bend(side,nil,0)
  assert((e3.stats.cornerGive or 0)==1 and thr3<=K.cornerGiveLift+1e-9,side..': unknown braking point: rule unchanged')
  local e4=bend(side,600,0.5)
  assert((e4.stats.cornerGive or 0)==1,side..': braking (pedal 0.5): rule applies')
  -- Pédale légère au-dessus du seuil des règles (0,25) : pas une courbe prise à fond, la règle s'applique.
  local e5=bend(side,600,0.25)
  assert((e5.stats.cornerGive or 0)==1,side..': light braking (pedal 0.25): rule applies')
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- (2) Journal. Même course : 52 lignes « priorite au virage » en 100 s dans un bouchon à 30 km/h, les mêmes paires toutes
-- les 1 à 6 s. Voiture 2 nez 3 m derrière la 3, côte à côte, point de freinage inconnu : courbe (lacet 0,12 rad/s) 1 s
-- puis ligne droite 2 s (épisode clos), episodes fois ; puis pause s en ligne droite et un dernier épisode. forget :
-- dernière paire oubliée avant chaque épisode (comme une autre paire entre-temps).
local function jam(side,episodes,pause,forget)
 local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C); e.profiles.C.personalLineJitter=0; E.changed(e); F.tick(e,f,0.2)
 F.place(f,1,-5000,0)
 local s=e.states[2]; local v=280; local z=1000
 local function run(seconds,yaw)
  for _=1,math.floor(seconds*60+0.5) do
   z=z+v/3.6/60
   F.place(f,2,z-3,v,-1.25*side); F.place(f,3,z,v,1.25*side)
   for i=2,3 do f.cars[i].yawRate=yaw; f.cars[i].brake=0 end
   e.fl.count=0
   s.nextPerception=0; e.states[3].nextPerception=0
   F.tick(e,f,1/60)
  end
 end
 for _=1,episodes do if forget then s.cornerLogTo=nil end; run(1,0.12); run(2,0) end
 local before=count(e,'priorite au virage: Driver_2 cede a Driver_3')
 local given=e.stats.cornerGive or 0
 run(pause,0); run(1,0.12)
 return before,given,count(e,'priorite au virage: Driver_2 cede a Driver_3'),e.stats.cornerGive or 0
end
tests.LOCK_CORNER_PRIORITY_LOG_ONCE_206=function()
 for _,side in ipairs({1,-1}) do
  -- Dix épisodes en 30 s, la même paire : une ligne ; chaque épisode compté (bilan inchangé).
  local lines,given,after,given2=jam(side,10,25)
  assert(given==10,side..': every episode counted ('..given..')')
  assert(lines==1,side..': same pair, 10 episodes in 30 s: one line ('..lines..')')
  -- Paire revue après 25 s sans cession : nouvel épisode, nouvelle ligne.
  assert(after==2 and given2==11,side..': same pair again after 25 s: one more line ('..after..', '..given2..')')
  -- Règle coupée (avant la passe 24) : une ligne par épisode, au déduplicage de 5 s du journal près.
  local gap,min=K.cornerLogGap,K.cornerLogMin; K.cornerLogGap=0; K.cornerLogMin=0
  local old,oldGiven=jam(side,10,25); K.cornerLogGap=gap; K.cornerLogMin=min
  assert(oldGiven==10 and old>=4,side..': before pass 24: a line every few seconds ('..old..')')
  -- Borne par IA (une autre paire à chaque épisode) : au plus une ligne toutes les K.cornerLogMin s (ici 10 s : épisodes
  -- toutes les 3 s, lignes à 0, 12 et 24 s ; le déduplicage du journal seul en laisserait passer une toutes les 6 s).
  K.cornerLogMin=10; local bounded=jam(side,10,25,true); K.cornerLogMin=min
  assert(bounded==3,side..': another pair each episode: one line per K.cornerLogMin s ('..bounded..')')
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- (3) C3. Course du 27 novembre : voiture arrêtée en piste (double jaune) ; douze voitures freinaient de 268 à 228 km/h
-- dans la ligne droite d'avant un virage, 700 à 750 m avant l'incident, alors qu'elles freinent de toute façon pour ce
-- virage. Voiture 4 arrêtée à 2000 m (zone à 1700 m) ; voiture 2 à 1300 m (700 m de l'incident) à 270 km/h ; allure libre
-- apprise : 300 km/h, cornerKmh km/h de 1460 à 1520 m (virage 180 m devant ; nil : pas de virage), 100 km/h dans la zone
-- (virage lent). La voiture roule à 270 km/h jusqu'à 1440 m, à l'allure du virage dans le virage, puis accélère à 3 m/s²,
-- jamais au-dessus de sa limite jaune (AC la respecte). Rend les limites jaunes de la voiture 2 (position -> limite), la
-- référence de la zone (km/h, marge comprise), la décélération d'approche et la marge. z0, v0 : départ (1300 m, 270 km/h).
local function approach(lat,cornerKmh,z0,v0)
 local e,f=F.scene('C',4); e.startedAt=-100
 local p=e.profiles.C; p.lapseEnabled=false; p.pressureEnabled=false; p.personalLineJitter=0
 local s=e.states[2]
 local function learn()
  s.paceCount=e.delta.bins; s.paceMean=300/3.6
  for b=1,e.delta.bins do
   local zc=(b-0.5)/e.delta.bins*f.length
   s.pace[b]=(zc>=1700 and zc<=2100 and 100 or cornerKmh and zc>=1460 and zc<=1520 and cornerKmh or 300)/3.6
  end
 end
 F.place(f,1,-6000,150); F.place(f,2,-4000,150); F.place(f,3,-4100,150); F.place(f,4,2000,0)
 learn(); F.tick(e,f,10)
 assert(e.incidents.zoneCount>=1,'zone opened')
 local out={}; local z=z0 or 1300; local v=v0 or 270
 while z<1760 do
  if z<1440 then v=v0 or 270 elseif z<=1520 then v=cornerKmh or 270 else v=v+3*3.6/30 end
  v=math.min(v,e.commands[2].yellowLimit)
  F.place(f,1,-6000,150); F.place(f,3,-4100,150); F.place(f,4,2000,0); F.place(f,2,z,v,lat)
  learn(); F.tick(e,f,1/30)
  out[#out+1]={z=z,limit=e.commands[2].yellowLimit,v=v}
  z=z+v/3.6/30
 end
 local slow=(1-(s.persona.deltaMargin or 0))
 return out,100/(1+p.zoneDeltaPct/100)*slow,p.yellowDecel,slow
end
local function minBefore(out,zmax) local m=math.huge; for _,r in ipairs(out) do if r.z<zmax then m=math.min(m,r.limit) end end return m end
local function at(out,z0) for _,r in ipairs(out) do if r.z>=z0 then return r.limit,r.z end end end
tests.LOCK_YELLOW_APPROACH_AFTER_CORNER_206=function()
 for _,lat in ipairs({0.6,-0.6}) do
  -- Virage à 150 km/h 180 m devant : aucune limite jaune sous 270 km/h sur la ligne droite avant le virage, et jusqu'à
  -- la sortie du virage aucune limite sous la vitesse de la voiture (elle ne freine que pour le virage).
  local out,zone,dec,slow=approach(lat,150)
  local m=minBefore(out,1440)
  assert(m>=270-1e-6,lat..': no yellow cap below 270 km/h before the corner ('..string.format('%.0f',m)..')')
  for _,r in ipairs(out) do if r.z<1520 then assert(r.limit>=r.v-1e-6,lat..': no cap under the car speed before the corner exit ('..string.format('%.0f < %.0f at %.0f m',r.limit,r.v,r.z)..')') end end
  -- Après le virage : l'enveloppe amène toujours à l'allure de la zone à son début (et 100 m avant elle).
  local l100=at(out,1600); local env100=math.sqrt((zone/3.6)^2+2*dec*100)*3.6
  assert(l100<=env100+2,lat..': after the corner, 100 m before the zone: envelope ('..string.format('%.0f > %.0f',l100,env100)..')')
  local l0,z0=at(out,1700)
  assert(l0<=zone+4,lat..': zone speed at the zone start ('..string.format('%.0f > %.0f at %.0f m',l0,zone,z0)..')')
  -- Témoins : sans virage, ou virage pas assez lent (250 km/h, plus de 0,9 fois 270), ou règle coupée : la limite
  -- d'approche de toujours, dès 400 m avant la zone.
  local env0=math.sqrt((zone/3.6)^2+2*dec*400)*3.6
  local nc=approach(lat,nil); assert(minBefore(nc,1460)<=env0+2 and env0<270,lat..': no corner: envelope from 400 m ('..string.format('%.0f',minBefore(nc,1460))..')')
  local fast=approach(lat,250); assert(minBefore(fast,1460)<=env0+2,lat..': corner faster than the envelope: unchanged ('..string.format('%.0f',minBefore(fast,1460))..')')
  -- Virage à 220 km/h (sous 0,9 fois 270, mais au-dessus de l'enveloppe à cet endroit, 190 km/h) : pas un virage pour lequel
  -- elle freine assez de toute façon : inchangé.
  local mid=approach(lat,220); assert(minBefore(mid,1440)<=env0+2,lat..': corner above the envelope there: unchanged ('..string.format('%.0f',minBefore(mid,1440))..')')
  K.yellowAfterCorner=false; local off=approach(lat,150); K.yellowAfterCorner=true
  assert(minBefore(off,1460)<=env0+2,lat..': rule off (2.0.5): capped on the straight ('..string.format('%.0f',minBefore(off,1460))..')')
  -- Virage : la limite passe une seule fois de « aucune » à une valeur (jamais levée puis remise).
  local switches=0; for k=2,#out do if (out[k].limit<1e9)~=(out[k-1].limit<1e9) then switches=switches+1 end end
  assert(switches==1,lat..': the limit appears once, after the corner ('..switches..')')
  -- Début de l'approche (800 m avant la zone), ligne droite sans virage : une ligne droite n'est pas un virage. À 270 km/h
  -- (allure apprise 300) : limite dès la première image (enveloppe de suivi et approche douce armées) ; à 330 km/h dans
  -- l'aspiration : limitée sous 330 km/h comme avant.
  local far=approach(lat,nil,900,270); assert(far[1].limit<1e9,lat..': straight, 800 m before the zone: yellow limit from the first frame ('..string.format('%.0f',far[1].limit)..')')
  local tow=approach(lat,nil,900,330); assert(minBefore(tow,1440)<330,lat..': straight at 330 km/h in the tow: capped below 330 as before ('..string.format('%.0f',minBefore(tow,1440))..')')
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- (4) C2, VERSION D'ESSAI (K.followStraightFree). Banc rstr EXP_START_CARE : départ arrêté, deux voitures dans la même
-- file en ligne droite (gap m, même vitesse, puis rapprochement de sa km/h pendant 6 m après 12 s), premier tour attentif
-- care ; point de freinage connu point m devant la voiture 3 (nil : inconnu). Rend, par fenêtre (0-12 s, 12-30 s), la
-- prudence la plus haute (en fois la base), l'accélérateur le plus bas et le frein le plus fort de la voiture 3.
local function start(care,gap,sa,point,vmax,lat)
 local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C)
 local p=e.profiles.C; p.firstLapCare=care; p.startLaneHold=false; p.personalLineJitter=0
 E.changed(e); E.configure(e); e.g.offsetSign=-1
 f.started=false
 F.place(f,1,-3000,0); F.place(f,2,0,0,0); F.place(f,3,-gap-4.4,0,0)
 for i=2,3 do f.cars[i].leftWidth=7.5; f.cars[i].rightWidth=7.5 end
 F.tick(e,f,2)
 f.started=true
 local z=0; local v=0; local out={}
 for k=1,60*30 do
  local t=k/60
  v=math.min(vmax or 250,v+(v<200 and 12 or 3)*3.6/60)
  z=z+v/3.6/60
  F.place(f,2,z,v,0); F.place(f,3,z-gap-4.4+(t>12 and math.min(6,(t-12)*sa/3.6) or 0),v+(t>12 and t<12+6*3.6/math.max(sa,0.1) and sa or 0),t>12 and lat or 0)
  if point then e.fl.count=1; e.fl.points[1]=((f.cars[3].z+point)/f.length)%1 else e.fl.count=0 end
  F.tick(e,f,1/60)
  local c=e.commands[3]; local s=e.states[3]
  local w=out[t<12 and 1 or 2] or {cau=0,thr=1,brk=0}; out[t<12 and 1 or 2]=w
  w.cau=math.max(w.cau,c.caution/(s.baseCaution>0 and s.baseCaution or 1)); w.thr=math.min(w.thr,c.throttleLimit or 1); w.brk=math.max(w.brk,c.brake or 0)
 end
 return out
end
local function same(a,b) return a[1].cau==b[1].cau and a[2].cau==b[2].cau and a[1].thr==b[1].thr and a[2].thr==b[2].thr and a[1].brk==b[1].brk and a[2].brk==b[2].brk end
tests.LOCK_FOLLOW_STRAIGHT_FREE_206=function()
 local flat=K.flatEnabled; K.flatEnabled=false -- 2.2.0 : règle « à fond » du 23 décembre jugée par LOCK_RACE_FLAT_OUT_220V ; ce verrou juge K.followStraightFree seul
 -- 2.0.8-test2h25 (décision du pilote du 7 décembre : premier virage attentif imposé aussi au départ arrêté, réglage décoché ; adapté avec son accord) :
 -- ce verrou juge le suivi en ligne droite après le départ : scènes sans le premier virage attentif imposé ; contrôles inchangés.
 local t1=K.startT1Care; K.startT1Care=false
 -- 2.0.9 (décision du pilote du 10 décembre, K.raceNoLift : côté libre, aucune prudence de suivi) : ce verrou juge la
 -- règle des lignes droites seule ; K.raceNoLift coupé dans ce test (comme LOCK_FIRSTLAP_LEARNS_WITHOUT_CARE_206).
 local noLift=K.raceNoLift; K.raceNoLift=false
 -- 2.2.0 (décision du pilote du 22 décembre, questionnaire « Oui, l'isoler ») : K.followOpenFree (aucune prudence en ligne droite
 -- dégagée) coupé dans ce test, qui juge K.followStraightFree seul ; contrôles inchangés. Voir LOCK_OPEN_STRAIGHT_KEEPS_CAUTION_220T.
 local openFree=K.followOpenFree; K.followOpenFree=false
 local okAll,errAll=pcall(function()
 local was=K.followStraightFree
 local function with(on,...) K.followStraightFree=on; local ok,r=pcall(start,...); K.followStraightFree=was; assert(ok,r); return r end
 -- Premier tour attentif coupé, 12 m, pas de rapprochement, freinage connu à 600 m, après le départ (12 s) : prudence au
 -- plus base x 0,9. Dans le sillage (aligné, plus de 150 km/h), le rapprochement de la 1.63 (« sillage: ») le fait déjà.
 local on=with(true,false,12,0,600); assert(on[2].cau<=0.9,'12 m in the tow, not closing: caution <= base x 0.9 ('..string.format('%.2f',on[2].cau)..')')
 -- Hors du sillage (2 m de côté, toujours dans sa file) : en essai, pas de prudence de suivi (au plus base x 0,9) ;
 -- coupé : la prudence de suivi de toujours (x 1,11).
 local side=with(true,false,12,0,600,250,2); local sideOff=with(false,false,12,0,600,250,2)
 assert(side[2].cau<=0.9,'test build: 12 m, 2 m aside, not closing: no follow caution ('..string.format('%.2f',side[2].cau)..')')
 assert(sideOff[2].cau>1.0,'switch off: follow caution as before ('..string.format('%.2f',sideOff[2].cau)..')')
 -- Sous 150 km/h (ni sillage ni aspiration) : 1,31 -> 1,00 en essai.
 local slowOn=with(true,false,12,0,600,140); local slowOff=with(false,false,12,0,600,140)
 assert(slowOn[2].cau<=1.02 and slowOff[2].cau>1.2,'140 km/h: no follow caution in the test build ('..string.format('%.2f / %.2f',slowOn[2].cau,slowOff[2].cau)..')')
 -- Interrupteur de la version d'essai : la valeur de K suit l'une ou l'autre branche.
 local cur=start(false,12,0,600,250,2)
 if was then assert(same(cur,side),'switch on: test-build branch') else assert(same(cur,sideOff),'switch off: published branch') end
 -- Départ (0-12 s) : rien de nouveau.
 assert(side[1].cau==sideOff[1].cau and side[1].thr==sideOff[1].thr and side[1].brk==sideOff[1].brk,'start window: unchanged')
 -- 6 m, rapprochement à 10 km/h : le radar freine toujours.
 local close=with(true,false,6,10,600)
 assert(close[2].brk>0,'6 m closing at 10 km/h: radar brake kept ('..string.format('%.2f',close[2].brk)..')')
 -- Témoins (2 m de côté) : rapprochement à 15 km/h (temps avant contact 2,9 s), point de freinage inconnu ou proche
 -- (100 m à 250 km/h, 1,4 s) : prudence de suivi gardée.
 local closing=with(true,false,12,15,600,250,2); assert(closing[2].cau>1.0,'closing 15 km/h: follow caution kept ('..string.format('%.2f',closing[2].cau)..')')
 local unknown=with(true,false,12,0,nil,250,2); assert(unknown[2].cau>1.0,'unknown braking point: unchanged ('..string.format('%.2f',unknown[2].cau)..')')
 local near=with(true,false,12,0,100,250,2); assert(near[2].cau>1.0,'braking point under 2 s: unchanged ('..string.format('%.2f',near[2].cau)..')')
 -- Premier tour attentif en service : rien de nouveau (sa ligne droite est déjà libre).
 for _,c in ipairs({{12,0,0},{12,0,2},{12,15,2},{6,10,0}}) do
  assert(same(with(true,true,c[1],c[2],600,250,c[3]),with(false,true,c[1],c[2],600,250,c[3])),'careful first lap: unchanged ('..c[1]..' m, '..c[2]..' km/h, '..c[3]..' m aside)')
 end
 end)
 K.startT1Care=t1; K.raceNoLift=noLift; K.followOpenFree=openFree; K.flatEnabled=flat; assert(okAll,errAll)
end
-- Décision du pilote du 22 décembre 2026 (questionnaire) : la règle qui ne lève plus le pied en ligne droite dégagée
-- (K.followOpenFree) garde la prudence dès que le danger est réel : mêmes valeurs que sans elle.
tests.LOCK_OPEN_STRAIGHT_KEEPS_CAUTION_220T=function()
 local t1,noLift,openFree,straight=K.startT1Care,K.raceNoLift,K.followOpenFree,K.followStraightFree; K.startT1Care=false; K.raceNoLift=false; K.followStraightFree=false
 local flat=K.flatEnabled; K.flatEnabled=false -- 2.2.0 : règle « à fond » du 23 décembre jugée par LOCK_RACE_FLAT_OUT_220V, coupée ici ; contrôles inchangés
 local ok,err=pcall(function()
  local function both(...) K.followOpenFree=false; local off=start(false,...); K.followOpenFree=true; return start(false,...),off end
  local on,off=both(12,0,600,250,2); assert(on[2].cau<=1.0 and off[2].cau>1.0,'clear straight: no follow caution ('..string.format('%.2f / %.2f',on[2].cau,off[2].cau)..')')
  for _,s in ipairs({{'closing 15 km/h',12,15,600},{'unknown braking point',12,0,nil},{'braking point 100 m ahead',12,0,100}}) do
   on,off=both(s[2],s[3],s[4],250,2); assert(on[2].cau>1.0 and on[2].cau==off[2].cau,s[1]..': follow caution kept ('..string.format('%.2f / %.2f',on[2].cau,off[2].cau)..')')
  end
  on,off=both(6,10,600); assert(on[2].brk>0 and on[2].brk==off[2].brk,'6 m closing at 10 km/h: radar brake kept ('..string.format('%.2f / %.2f',on[2].brk,off[2].brk)..')')
 end)
 K.startT1Care=t1; K.raceNoLift=noLift; K.followOpenFree=openFree; K.followStraightFree=straight; K.flatEnabled=flat; assert(ok,err)
end
-- Relecture de la nuit du 23 décembre : la règle des lignes droites dégagées (K.followOpenFree) ne retire que la prudence de suivi :
-- sortie des stands, deuxième voiture au frein, calme après un contact et joueur devant gardent la leur, à l'identique.
tests.LOCK_OPEN_STRAIGHT_KEEPS_OTHER_CAUTIONS_220T=function()
 local FirstLap=require('src/firstlap'); local np,open=FirstLap.nextPoint,K.followOpenFree
 local flat=K.flatEnabled; K.flatEnabled=false -- 2.2.0 : LOCK_RACE_FLAT_OUT_220V a sa propre scène
 local function run(on,step)
  K.followOpenFree=on; FirstLap.nextPoint=function() return 900 end
  local e,f=F.scene('C',4); f.started=true; f.leaderLaps=5; for k=1,4 do f.cars[k].lap=5 end; F.tick(e,f,2); local z,most=20000,0
  for k=1,40 do z=z+130/36; F.place(f,1,z-900,130,0); F.place(f,2,z,130,0); F.place(f,3,z+18,130,0); F.place(f,4,z+3000,130,0); step(e,f,z,k); for j=1,4 do f.cars[j].gas=0.7 end; F.tick(e,f,0.1); if k>15 then most=math.max(most,e.commands[2].caution) end end
  return most
 end
 local ok,err=pcall(function()
  local plain,free=run(false,function() end),run(true,function() end); assert(free<plain,'scene: the rule acts when nothing else does ('..free..' / '..plain..')')
  for name,step in pairs({
   ['pit exit']=function(e) e.states[2].pitGuardUntil=e.time+3 end,
   ['calm after a contact']=function(e) if e.states[2].state~='CALM' then e.states[2].state='CALM'; e.states[2].calmUntil=e.time+9; e.states[2].since=e.time end end,
   ['second car ahead braking']=function(e,f,z) e.p.rearAwareness=true; e.run.rearAwareness=true; F.place(f,4,z+40,100,0); f.cars[4].brake=0.8 end,
   ['behind the player']=function(_,f,z) F.place(f,3,z+4000,130,0); F.place(f,1,z+10.4,130,0) end}) do
   local off,on=run(false,step),run(true,step); assert(math.abs(on-off)<1e-6,name..': same caution, '..on..' / '..off)
  end
 end)
 FirstLap.nextPoint=np; K.followOpenFree=open; K.flatEnabled=flat; assert(ok,err)
end
return tests
