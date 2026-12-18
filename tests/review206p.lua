-- 2.0.6 (passe 33, essais et qualifications du 30 novembre à Monza, décision du pilote du 30 novembre ; suite de la passe
-- 32, Q3 b) : une IA pas lancée laisse passer une voiture lancée (se range, garde son allure de chauffe, cession tenue tant
-- que la voiture lancée est derrière) ; niveau du tour de chauffe écrit et affiché ; vitesse de repli d'une zone gardée
-- prise aux passages libres, jamais à l'armement. Chargé par tests/extended.lua. Noms LOCK_*_206 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local K=C.K
local tests={}
tests.K_206P=function()
 assert(K.dangerKmhFromFleet==true and K.dangerFillPasses==3 and K.dangerFillStep==100 and K.qualiOutYield==true,'pass 33 constants')
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
-- ---------------------------------------------------------------------------------------------------------------
-- (C) Course du 30 novembre (r1130 F3 : zone de Lesmo armée au premier tour, vitesse de repli 148,5 km/h prise à
-- l'armement, là où les voitures libres roulent ~183-190) ; décision du pilote du 30 novembre au soir (Q3 b) : vitesse
-- de repli prise seulement aux passages mesurés de voitures libres, hors de la fenêtre du départ, jamais à l'armement ;
-- jusque-là règle « allure inconnue » (plafond sur l'allure connue à l'endroit, sinon aucun).
local Incidents=require('src/incidents')
local Dangerfile=require('src/dangerfile')
local function cross(e,f,i,kmh) for _,m in ipairs({3990,4010}) do F.place(f,i,m,kmh); e.states[i].nextPerception=0; F.tick(e,f,1/60) end; F.place(f,i,-1000*i,kmh) end
local function probe(e,f,i)
 e.states[i].dangerCapped=true; F.place(f,i,3950,200); F.tick(e,f,1/60) -- (sonde : rien appris)
 local s=e.states[i]; local cmd=e.commands[i]; cmd.speedLimit=K.unlimitedSpeed; s.dangerCapped=false
 E.dangerCapTest(e,i,s,e.time)
 return s.dangerCapped,cmd.speedLimit
end
tests.LOCK_DANGER_KMH_FROM_FLEET_206=function()
 local e,f=F.scene('C',5); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=false; E.changed(e); F.tick(e,f,0.2)
 local L=f.length; F.place(f,5,-4500,185); e.states[5].class=1; local DK=Incidents.DK
 -- Premier tour : allure apprise 148,5 km/h au virage de 4000 m (voitures ralenties par l'accident), 250 ailleurs ;
 -- flotte de même.
 local function v(b,n) local m=(b-0.5)/n*L; return ((m>=3920 and m<=4100) and 148.5 or 250)/3.6 end
 for i=2,5 do local s=e.states[i]; s.class=1; for b=1,#s.pace do s.pace[b]=v(b,#s.pace) end; s.paceCount=#s.pace end
 local fl=e.delta.fleet[1]; for b=1,e.delta.bins do fl[b]=v(b,e.delta.bins) end
 assert(e.incidents.hotspotPause==true,'inside the start window')
 for i=2,4 do Incidents.hotspotNote(e.incidents,4000/L,L,e.time,i,true) end
 F.tick(e,f,1/60)
 local z=e.danger.zones[1]
 assert(e.danger.n==1 and (z.kmh or 0)==0,'armed: the fleet pace at arming is never taken ('..tostring(z.kmh)..')')
 -- Règle « allure inconnue » jusque-là : plafond sur l'allure connue à l'endroit (ici 148,5).
 local capped,limit=probe(e,f,2)
 assert(capped and math.abs(limit-148.5*(1-DK.dangerPct[1]))<0.5,'until filled: capped on the pace known at the spot ('..tostring(limit)..')')
 -- Passages libres dans la fenêtre (premier tour) : rien de compté.
 for i=2,4 do cross(e,f,i,185) end; cross(e,f,2,185)
 assert((z.kmh or 0)==0 and not z.fillV,'free passes inside the start window: not counted')
 -- Hors de la fenêtre : la flotte connue (148,5) n'est toujours pas prise sans passage.
 e.startedAt=e.time-1000; F.tick(e,f,0.5)
 assert(e.incidents.hotspotPause==false and (z.kmh or 0)==0,'outside the window, no pass yet: still none')
 -- Voiture collée derrière une autre (pas libre) : pas comptée.
 F.place(f,3,4030,185); F.place(f,4,-3000,185); F.place(f,2,3990,185); e.states[2].nextPerception=0; F.tick(e,f,1/60); F.tick(e,f,1/60); F.place(f,2,4010,185); F.tick(e,f,1/60)
 assert(not z.fillV or #z.fillV==0,'a car right behind another is not a free pass')
 F.place(f,3,-2000,185); for i=2,4 do e.states[i].nextPerception=0 end; F.tick(e,f,1/60)
 e.dangerSaveAsk=nil
 -- Premier passage d'une voiture dans le lancement (voiture 5, pas encore passée) : pas compté.
 F.place(f,2,-2000,185); F.place(f,1,1500,150)
 for m=3900,3985,0.7 do F.place(f,5,m,150); F.tick(e,f,1/60) end
 cross(e,f,5,150); assert(e.states[5].paceFree==true and z.fillSeen and z.fillSeen[5] and not z.fillV,'first (free) pass of a car in the launch: not counted')
 cross(e,f,2,183); cross(e,f,3,186); cross(e,f,4,190)
 assert(math.abs((z.kmh or 0)-186)<0.5,'filled from the median of three free passes ('..tostring(z.kmh)..')')
 assert(e.dangerSaveAsk==true and count(e,'zone dangereuse gardee: 4000 m, vitesse de repli 186 km/h (mediane de 3 passages libres)')==1,'saved, one line')
 cross(e,f,2,120); assert(math.abs(z.kmh-186)<0.5,'taken once')
 -- Lancement suivant : fichier relu, allure inconnue : repli 0,96 x 186 dès le premier tour.
 local list=assert(Dangerfile.decode(Dangerfile.encode(e.danger,{track=f.track,layout='',length=L}),f.track,'',L),'decoded')
 local e2,f2=F.scene('C',4); C.preset('Course','C',e2.profiles.C); E.changed(e2); F.tick(e2,f2,0.2)
 assert(Dangerfile.loaded(e2.danger,list,'k')==1,'next launch: loaded')
 capped,limit=probe(e2,f2,2)
 assert(capped and math.abs(limit-186*(1-DK.dangerPct[1]))<0.5,'next launch, lap 1: fallback from the free passes ('..tostring(limit)..')')
end
-- ---------------------------------------------------------------------------------------------------------------
-- (Q) Qualifications du 30 novembre à Monza (le pilote au volant ; journal quali1130) : Pontus Roman sort des stands
-- (919,0 s « tour de chauffe (niveau -12 %) », puis 95 à 102 % affichés), cède au pilote lancé (926,2 s, +73 km/h),
-- réaccélère comme en tour lancé à la sortie du virage, « conscience arriere : garde sa ligne » (929,7 et 949,8 s),
-- cession finie par la durée maximale (951,2 s), contact (951,7 s) ; Filippi, 672,3 s : « suiveur perdu (ne se rapproche
-- plus) » après 5,9 s. Décision du pilote du 30 novembre : une IA pas lancée se range, garde son allure de chauffe et
-- laisse passer la voiture lancée avant le freinage ; dans un virage elle tient sa ligne, puis s'écarte à la sortie.
local Quali=require('src/quali')
-- Piste de la scène : sortie de virage 0-60 m (100 km/h), ligne droite jusqu'à 760 m (jusqu'à 250 km/h), freinage de
-- 760 à 860 m, virage 860-960 m (110 km/h). IA 2 en tour de sortie (chauffe), le pilote (voiture 1) lancé, sur la gauche.
local function vfree(z)
 if z<60 then return 100 elseif z<760 then return math.min(250,100+(z-60)*0.6) elseif z<860 then return 250-(z-760)*1.4 elseif z<960 then return 110 else return math.min(250,110+(z-960)*0.6) end
end
local function bend(z) return z<60 or (z>=860 and z<960) end
local function qscene(profile)
 local e,f=F.scene(profile or 'Q',3); local p=e.profiles[profile or 'Q']
 p.qualiTraffic=true; p.rearAwareness=true; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false
 e.g.offsetSign=-1; e.g.sideSign=-1
 E.changed(e); F.tick(e,f,0.2)
 local q=e.quali.cars[2]; q.seen=true; q.out=true; q.outLap=f.cars[2].lap; q.exitAt=e.time-10; q.outPit=true; q.noDrop=false; q.wasPit=false
 local q1=e.quali.cars[1]; q1.seen=true; q1.out=false; q1.wasPit=false
 return e,f
end
-- Roulage : l'IA suit l'allure de la piste multipliée par son niveau écrit (rapporté à celui du début) et sous la limite de
-- l'app (150 km/h/s au freinage, 25 à l'accélération) ; son écart latéral est celui que l'app commande (6 m de part et
-- d'autre) ; le pilote suit l'allure de la piste, x1 m sur le côté. Rend la trace par image.
local function run(e,f,z1,v1,x1,seconds,each)
 local z2,v2=0,100; local L0
 for k=1,math.floor(seconds*60) do
  local cmd=e.commands[2]; local s=e.states[2]
  if not L0 and k>2 then L0=cmd.level end
  local factor=L0 and (cmd.level*(cmd.levelScale or 1))/L0 or 1
  local t2=math.min(vfree(z2)*factor,cmd.speedLimit or K.unlimitedSpeed)
  if t2<v2 then v2=math.max(t2,v2-150/60) else v2=math.min(t2,v2+25/60) end
  local t1=vfree(z1%10000)
  if t1<v1 then v1=math.max(t1,v1-150/60) else v1=math.min(t1,v1+30/60) end
  z1=z1+v1/3.6/60; z2=z2+v2/3.6/60
  f.cars[2].yawRate=bend(z2) and e.run.cornerYawRef*0.9 or 0
  f.cars[1].yawRate=bend(z1%10000) and e.run.cornerYawRef*0.9 or 0
  F.place(f,1,z1,v1,x1); F.place(f,2,z2,v2,(s.offset or 0)*6); F.place(f,3,-5000,100)
  F.tick(e,f,1/60)
  if each then each(k/60,z1,z2,v1,v2,s,cmd) end
 end
end
-- 2.1.0 (17 décembre) : aussi sans le vrai lever de pied en ligne droite (K.qualiHoldLift, tests/review210s.lua) : avec lui,
-- la voiture lancée passe avant le freinage et la garde « suiveur lancé jamais perdu au freinage » n'était plus jouée.
local function outlapYields(x1)
  local e,f=qscene()
  local exitAt,yieldAt,passedAt,minSep,maxScale,offAt=nil,nil,nil,math.huge,0,nil
  run(e,f,-120,150,x1,20,function(t,z1,z2,v1,v2,s,cmd)
   if not exitAt and z2>=60 then exitAt=t end
   if not yieldAt and s.state=='YIELD_IN' and s.yieldQuali then yieldAt=t end
   local x2=(s.offset or 0)*6
   if yieldAt and not offAt and math.abs(x2)>=0.5*0.8*6 then offAt=t end
   if math.abs(z1-z2)<5.5 then minSep=math.min(minSep,math.abs(x1-x2)) end
   if not passedAt and z1>z2+6 then passedAt=z2 end
   -- Sur la ligne droite, la cession lancée depuis 2,5 s et le pilote pas encore passé : allure de chauffe, jamais rendue.
   if yieldAt and t>yieldAt+2.5 and not passedAt and z2<760 then maxScale=math.max(maxScale,cmd.levelScale or 1) end
  end)
  local tag=' (pilot at '..x1..' m)'
  assert(yieldAt and exitAt and yieldAt-exitAt<=2,'yields within 2 s of the corner exit'..tag..' ('..tostring(yieldAt)..' / '..tostring(exitAt)..')')
  assert(offAt and offAt-yieldAt<=3.5,'off the line (half the yield offset) within 3.5 s'..tag)
  assert(maxScale>0 and maxScale<=(1-K.qualiOutLevel)+1e-6,'warm-up pace kept while yielding on the straight'..tag..' ('..maxScale..')')
  assert(passedAt and passedAt<760,'passed before the braking zone'..tag..' ('..tostring(passedAt)..')')
  assert(minSep>=2.2,'no contact: side by side at least 2.2 m apart'..tag..' ('..minSep..')')
  assert(count(e,'garde sa ligne')==0,'never « garde sa ligne »'..tag)
  assert(count(e,'cede a Driver_1 en tour lance')==1 and count(e,'cession finie: ')==1 and count(e,'suiveur passe')==1,'one yield, ended by the pass'..tag)
end
tests.LOCK_QUALI_OUTLAP_YIELDS_206=function()
 for _,x1 in ipairs({2.5,-2.5}) do
  outlapYields(x1)
  local was=K.qualiHoldLift; K.qualiHoldLift=0
  local ok,err=pcall(outlapYields,x1); K.qualiHoldLift=was; assert(ok,'without the straight-line lift: '..tostring(err))
 end
end
-- Pilote lancé qui reste derrière, à portée, et se rapproche lentement (de 150 m à 40 m en 32 s, +12 km/h) : la cession
-- tient au-delà de la durée maximale (25 s), sans « suiveur perdu » ; plus lancé ou parti : elle finit.
local function behind(seconds,gapAt,player)
 local e,f=qscene()
 local o={}
 for k=1,math.floor(seconds*60) do
  local t=k/60
  F.place(f,2,t*150/3.6,150,(e.states[2].offset or 0)*6); f.cars[2].yawRate=0; f.cars[1].yawRate=0
  F.place(f,1,t*150/3.6-gapAt(t),150+12,2.5); F.place(f,3,-5000,100)
  if player then player(e,f,t) end
  F.tick(e,f,1/60)
  o[k]=e.states[2].state
 end
 return e,f,o
end
tests.LOCK_QUALI_YIELD_NO_TIMEOUT_206=function()
 local e,f,o=behind(36,function(t) return math.max(40,150-t*110/32) end)
 local first; for k=1,#o do if o[k]=='YIELD_IN' then first=k; break end end
 assert(first and first<=4*60,'yield started ('..tostring(first)..')')
 local yieldStart=e.states[2].yieldStart
 for k=first,#o do assert(o[k]=='YIELD_IN' or o[k]=='YIELD_HOLD','still yielding at '..string.format('%.1f',k/60)..' s ('..o[k]..')') end
 assert(e.time-yieldStart>e.profiles.Q.yieldMaxHold+5,'kept past the maximum duration')
 assert(count(e,'cession finie: ')==0 and count(e,'duree maximale')==0 and count(e,'suiveur perdu')==0,'no end line')
 -- Le pilote s'éloigne au-delà de la portée de la cession (405 m, vers 29 s) : la cession finit (durée maximale passée).
 local e2=behind(40,function(t) return t<20 and math.max(40,150-t*110/32) or 40+(t-20)*40 end)
 assert(count(e2,'cession finie: ')==1 and e2.states[2].state~='YIELD_IN' and e2.states[2].state~='YIELD_HOLD','follower really gone: the yield ends')
 -- Le pilote n'est plus lancé (tour de rentrée) : règles d'avant (durée maximale).
 local e3=behind(40,function(t) return math.max(40,150-t*110/32) end,function(e,f,t) if t>5 then e.quali.cars[1].out=true; e.quali.cars[1].outLap=f.cars[1].lap end end)
 assert(count(e3,'cession finie: ')>=1,'follower no longer on a flying lap: old rules')
end
-- Tour de chauffe : niveau écrit (celui que l'app passe à AC, src/applier.lua) = niveau réglé x 0,88, dans l'écart des
-- personnalités ; affiché après le nom comme écrit (avant : 95 à 102 % affichés).
tests.LOCK_QUALI_WARMUP_LEVEL_206=function()
 local e,f=qscene()
 local a=f.cars[2]; a.cmSuffix=true; a.baseName='Roman'
 for _=1,4*60 do F.place(f,2,1000+e.time*40,150); a.yawRate=0; F.place(f,1,-4000,150); F.place(f,3,-5000,100); F.tick(e,f,1/60) end
 local cmd=e.commands[2]
 local written=cmd.level*cmd.levelScale
 assert(math.abs(cmd.levelScale-(1-K.qualiOutLevel))<1e-9,'warm-up level factor 0.88 ('..cmd.levelScale..')')
 local setting=e.profiles.Q.levelPct/100*K.levelLift
 assert(math.abs(written/setting-(1-K.qualiOutLevel))<=0.88*(e.profiles.Q.paceSpreadPct/100+e.profiles.Q.paceDriftPct/100)+1e-6,'written level = setting x 0.88 within the spread ('..written..' / '..setting..')')
 local lv=math.floor(written*100+0.5)
 assert(a.name:find('('..lv..'%',1,true)==1+#'Roman ','displayed level = written level ('..a.name..', '..lv..')')
end
-- Témoin : course (et journée circuit) : commandes identiques image par image, règle de la passe 33 coupée ou non.
tests.QUALI_OUTLAP_RACE_WITNESS_206=function()
 local function trace(on,profile)
  local was=K.qualiOutYield; K.qualiOutYield=on
  local ok,res=pcall(function()
   local e,f=qscene(profile)
   local o={}
   run(e,f,-120,150,2.5,12,function(t,z1,z2,v1,v2,s,cmd)
    o[#o+1]=string.format('%.6f %.6f %.6f %.6f %s',cmd.level,cmd.levelScale or 1,cmd.speedLimit or 0,s.offset or 0,s.state)
   end)
   local m={}; for k=1,e.log.limit do local r=e.log[k]; if r and r.message then m[#m+1]=r.message end end
   return table.concat(o,';')..'|'..table.concat(m,';')
  end)
  K.qualiOutYield=was; assert(ok,res); return res
 end
 for _,profile in ipairs({'C','J'}) do assert(trace(true,profile)==trace(false,profile),profile..': unchanged') end
end
-- Gardes de la cession à une voiture lancée (relecture de la passe 33) : (1) voiture lancée collée au début de la
-- cession : aucune baisse de niveau tant que l'IA n'est pas écartée de la moitié du décalage (jamais de lever de pied sur
-- la ligne devant elle) ; (2) essais : décalage tenu dans un virage ; (3) voiture lancée qui arrive déjà du côté réglé :
-- l'autre côté ; (4) piste qui se rétrécit pendant la cession, voiture lancée derrière : jamais « garde sa ligne » ;
-- (5) fin par deux fois la durée maximale, voiture lancée toujours là : aucun retour vers elle.
local function pinned(e,f,gapM,dKmh,x1,seconds,each)
 for k=1,math.floor(seconds*60) do
  local t=k/60
  F.place(f,2,t*150/3.6,150,(e.states[2].offset or 0)*6); f.cars[2].yawRate=0; f.cars[1].yawRate=0
  F.place(f,1,t*150/3.6-gapM(t),150+dKmh,x1); F.place(f,3,-5000,100)
  if each then each(t,e.states[2],e.commands[2]) end
  F.tick(e,f,1/60)
 end
end
tests.LOCK_QUALI_YIELD_GUARDS_206=function()
 -- (1) Collée : le pilote lancé à 25 m à la sortie du virage, essais et qualifications.
 for _,profile in ipairs({'Q','P'}) do
  local e,f=qscene(profile)
  local yieldAt,passedAt,minScale=nil,nil,1
  run(e,f,-25,105,2.5,12,function(t,z1,z2,v1,v2,s,cmd)
   if not yieldAt and s.state=='YIELD_IN' and s.yieldQuali then yieldAt=t end
   if yieldAt and not passedAt and math.abs((s.offset or 0)*6)<0.5*4.8 then minScale=math.min(minScale,cmd.levelScale or 1) end
   if not passedAt and z1>z2+6 then passedAt=z2 end
  end)
  assert(yieldAt and passedAt,profile..': yielded and passed')
  assert(minScale>=1-1e-6,profile..': no level cut while still on the line with the flying car close ('..minScale..')')
 end
 -- (2) Essais : cession tenue (voiture lancée à 25 m, même allure), puis 2 s de virage : décalage tenu.
 do
  local e,f=qscene('P'); local minOff=math.huge; local held=false
  pinned(e,f,function() return 25 end,0,2.5,10,function(t,s)
   f.cars[2].yawRate=(t>7 and t<9) and e.run.cornerYawRef*0.9 or 0
   if t>7.2 and t<9 then held=held or s.state=='YIELD_HOLD'; minOff=math.min(minOff,math.abs(s.offset or 0)) end
  end)
  assert(held and minOff>=0.75,'practice: yield offset held through the corner ('..minOff..')')
 end
 -- (3) Pilote lancé à 12 m, +25 km/h, déjà décalé du côté réglé (droite) : l'IA s'écarte de l'autre côté.
 do
  local e,f=qscene(); local side=0
  pinned(e,f,function() return 12 end,25,-2.5,3,function(t,s) if side==0 and s.state=='YIELD_IN' then side=s.targetSide end end)
  assert(side~=0 and (e.states[2].offset or 0)*6>1.5,'set side taken by the flying car: the other side ('..side..', '..tostring(e.states[2].offset)..')')
 end
 -- (4) Écartée à droite, pilote lancé à 10 m sur la gauche (+25 km/h), piste qui se rétrécit à droite : écart tenu.
 do
  local e,f=qscene(); local narrow=false
  pinned(e,f,function(t) return t<6 and 40 or 10 end,0,2.5,8,function(t,s)
   if t>6 then f.cars[1].speed=(150+25)/3.6; f.cars[1].kmh=175 end
   if t>6.2 then f.cars[2].rightWidth=1.5; f.cars[2].leftWidth=10.5; narrow=true end
  end)
  assert(narrow and count(e,'garde sa ligne')==0,'never « garde sa ligne » during a flying-lap yield')
 end
 -- (5) Deux fois la durée maximale, pilote lancé toujours à 15 m (+25 km/h) entre l'IA et la ligne : écart gardé.
 do
  local e,f=qscene(); local after=math.huge; local endAt
  local maxHold=e.profiles.Q.yieldMaxHold
  pinned(e,f,function() return 15 end,25,-1.5,2*maxHold+4,function(t,s)
   if s.state=='YIELD_OUT' and not endAt then endAt=t end
   if endAt and t>endAt+0.5 then after=math.min(after,math.abs(s.offset or 0)) end
  end)
  assert(endAt and endAt>=2*maxHold-1,'yield kept to twice the maximum duration ('..tostring(endAt)..')')
  assert(after>=0.6,'no return toward the flying car still alongside the line ('..after..')')
 end
end
return tests
