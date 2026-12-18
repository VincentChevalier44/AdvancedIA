-- 2.1.0 (qualifications à Spa du 17 décembre, journal AdvancedIA_1758 et replay du même jour, gardés dans
-- AdvancedIA_garde/2026-12-17_spa_qualif) : 18 cessions à des voitures lancées, un seul passage. Daniel Tidemand, lancé,
-- 46,7 s derrière Marko Vilenius en tour de sortie (« sans progres », cession finie par la durée maximale) ; Taisko
-- Markkula 49 s derrière Eyvind Østberg en tour de rentrée. Replay : la voiture qui cède roulait à 96-101 % de l'allure
-- d'un tour lancé dans les virages et ne levait le pied que de K.blueSlowdown en ligne droite ; la voiture lancée reprenait
-- 25 à 30 m par ligne droite et les reperdait dans les virages. Décision du pilote du même jour : tour de rentrée abaissé
-- comme le tour de sortie, et vrai lever de pied en ligne droite une fois écartée. Chargé par tests/extended.lua. Noms
-- LOCK_*_210 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
local function withK(over,fn)
 local old={}; for k,v in pairs(over) do old[k]=K[k]; K[k]=v end
 local ok,err=pcall(fn); for k,v in pairs(old) do K[k]=v end; assert(ok,err)
end
tests.K_210S=function()
 assert(K.qualiInLapCut==true and K.qualiHoldLift==0.15 and K.pqPassLineGap==40 and K.qualiOutLevel==0.12 and K.blueHoldGap==80,'2.1.0 qualifying constants')
end
-- Scène de la passe 33 (tests/review206p.lua) : IA 2 pas lancée, le pilote (voiture 1) lancé. mode 'flat' : tour de sortie
-- sans baisse de chauffe (voiture qui cède à l'allure d'un tour lancé) ; 'in' : pas en tour de sortie (tour de rentrée).
local function qscene(profile,mode)
 local e,f=F.scene(profile or 'Q',3); local p=e.profiles[profile or 'Q']
 p.qualiTraffic=true; p.rearAwareness=true; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false
 e.g.offsetSign=-1; e.g.sideSign=-1
 E.changed(e); F.tick(e,f,0.2)
 local q=e.quali.cars[2]; q.seen=true; q.out=mode~='in'; q.outLap=f.cars[2].lap; q.exitAt=e.time-10; q.outPit=true; q.noDrop=mode=='flat'; q.wasPit=false
 local q1=e.quali.cars[1]; q1.seen=true; q1.out=false; q1.wasPit=false
 return e,f
end
-- Piste : sortie de virage 0-60 m (100 km/h), ligne droite jusqu'à 760 m (jusqu'à 250 km/h), freinage jusqu'à 860 m,
-- virage 860-960 m (110 km/h).
local function vfree(z)
 if z<60 then return 100 elseif z<760 then return math.min(250,100+(z-60)*0.6) elseif z<860 then return 250-(z-760)*1.4 elseif z<960 then return 110 else return math.min(250,110+(z-960)*0.6) end
end
local function bend(z) return z<60 or (z>=860 and z<960) end
-- Roulage de tests/review206p.lua, à une différence : la voiture lancée n'a que `edge` d'allure de plus que la voiture qui
-- cède à niveau égal (Spa : +6 à +10 km/h, la voiture qui cède à l'allure d'un tour lancé).
local function run(e,f,z1,v1,x1,seconds,edge,each,vf,bd,v20)
 vf=vf or vfree; bd=bd or bend
 local z2,v2=0,v20 or 100; local L0
 for k=1,math.floor(seconds*60) do
  local cmd=e.commands[2]; local s=e.states[2]
  if not L0 and k>2 then L0=cmd.level end
  local factor=L0 and (cmd.level*(cmd.levelScale or 1))/L0 or 1
  local t2=math.min(vf(z2)*factor,cmd.speedLimit or K.unlimitedSpeed)
  if t2<v2 then v2=math.max(t2,v2-150/60) else v2=math.min(t2,v2+25/60) end
  local t1=vf(z1%10000)*edge
  if t1<v1 then v1=math.max(t1,v1-150/60) else v1=math.min(t1,v1+25/60) end
  z1=z1+v1/3.6/60; z2=z2+v2/3.6/60
  f.cars[2].yawRate=bd(z2) and e.run.cornerYawRef*0.9 or 0
  f.cars[1].yawRate=bd(z1%10000) and e.run.cornerYawRef*0.9 or 0
  F.place(f,1,z1,v1,x1); F.place(f,2,z2,v2,(s.offset or 0)*6); F.place(f,3,-5000,100)
  F.tick(e,f,1/60)
  if each then each(k/60,z1,z2,v1,v2,s,cmd,L0) end
 end
end
-- Ligne droite rapide, prise en pleine vitesse (Spa, 186-190 s : la voiture qui cède à 285 km/h, la voiture lancée 30 à 44 m
-- derrière) : 280 km/h jusqu'à CFG.SE m, freinage sur 100 m, virage de 100 m (110 km/h), puis réaccélération.
local CFG={SE=450,GAP=30,CS=300}
local function vfast(z)
 if z<CFG.SE then return 280 elseif z<CFG.SE+100 then return 280-(z-CFG.SE)*1.7 elseif z<CFG.SE+200 then return 110 else return math.min(280,110+(z-CFG.SE-200)*0.6) end
end
local function bfast(z) return z>=CFG.SE+100 and z<CFG.SE+200 end
-- Voiture qui cède à l'allure d'un tour lancé (sans baisse de chauffe), voiture lancée 4 % plus rapide, CFG.GAP m derrière à la
-- sortie du virage : une fois écartée, en ligne droite, K.qualiHoldLift de niveau en moins (une ligne au journal) ; passée
-- avant le freinage, côte à côte à 2,2 m au moins ; jamais de lever de pied en virage. Sans la règle (2.0.9) : toujours
-- derrière au freinage.
local function holdRun(x1,vf,bd)
 local e,f=qscene('Q','flat')
 local passedAt,minSep,minLevel,bendLevel,asideAt,bendT=nil,math.huge,math.huge,math.huge,nil,nil
 run(e,f,-CFG.GAP,291,x1,(CFG.SE+200)/60,1.04,function(t,z1,z2,v1,v2,s,cmd,L0)
  local x2=(s.offset or 0)*6
  if not asideAt and s.yieldQuali and math.abs(s.offset or 0)>=0.5*(s.yWant or math.huge) then asideAt=e.time end
  if math.abs(z1-z2)<5.5 then minSep=math.min(minSep,math.abs(x1-x2)) end
  if not passedAt and z1>z2+6 then passedAt=z2 end
  if L0 and not passedAt and z2<CFG.SE and s.yieldQuali then minLevel=math.min(minLevel,cmd.level/L0) end
  local inBend=(bd or bfast)(z2); if inBend and not bendT then bendT=t end
  if L0 and inBend and bendT and t>bendT+1 and s.yieldQuali then bendLevel=math.min(bendLevel,cmd.level/L0) end
 end,vf or vfast,bd or bfast,280)
 return e,passedAt,minSep,minLevel,bendLevel,asideAt
end
local function lineAt(e,text) for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then return r.time end end end
tests.LOCK_QUALI_HOLD_LIFT_210=function()
 -- Voiture lancée du côté opposé à la cession (côté réglé : à droite) : dans cette scène la voiture lancée ne braque pas ;
 -- arrivée à 24 m du côté de la cession, elle touche déjà avec la règle de la 2.0.9 (scène sans valeur pour ce côté).
 for _,x1 in ipairs({2.5}) do
  local tag=' (flying car at '..x1..' m)'
  local e,passedAt,minSep,minLevel,bendLevel,asideAt=holdRun(x1)
  local passedOld,minOld
  withK({qualiHoldLift=0},function() local _,p,_,m=holdRun(x1); passedOld=p; minOld=m end)
  assert(count(e,'cede a Driver_1 en tour lance')==1,'yields to the flying car'..tag)
  -- (niveau lissé : la baisse se voit au moins aux deux tiers avant le passage)
  assert(minLevel<=minOld*(1-K.qualiHoldLift*2/3),'really lifts on the straight once aside'..tag..' ('..minLevel..' vs '..minOld..')')
  assert(count(e,'leve vraiment le pied en ligne droite')==1,'one line'..tag)
  local at=lineAt(e,'leve vraiment le pied en ligne droite')
  assert(asideAt and at and at>=asideAt-1e-6,'only once aside (half the yield offset)'..tag..' ('..tostring(at)..' / '..tostring(asideAt)..')')
  assert(passedAt and passedAt<CFG.SE,'passed before the braking zone'..tag..' ('..tostring(passedAt)..')')
  assert(minSep>=2.2,'no contact: side by side at least 2.2 m apart'..tag..' ('..minSep..')')
  assert(bendLevel>=0.99,'never a lift in the corner'..tag..' ('..bendLevel..')')
  assert(not passedOld or passedOld>=CFG.SE,'2.0.9 rule: still behind at the braking zone'..tag..' ('..tostring(passedOld)..')')
 end
 -- Ligne droite courte (300 m) puis courbe rapide à fond (280 km/h, sans freinage), voiture lancée 30 m derrière : la
 -- cession continue dans la courbe ; plus d'une seconde dans la courbe, aucun lever de pied en plus (jamais en virage).
 local vc,bc=function() return 280 end,function(z) return z>=CFG.CS end
 local was=CFG.GAP
 local ok,err=pcall(function()
  local eB,_,_,_,bendB=holdRun(2.5,vc,bc)
  local bendOld; withK({qualiHoldLift=0},function() local _,_,_,_,b=holdRun(2.5,vc,bc); bendOld=b end)
  assert(count(eB,'cede a Driver_1 en tour lance')==1 and bendB<math.huge and bendOld<math.huge,'curve: still yielding in the curve ('..count(eB,'cede a Driver_1')..' '..bendB..' '..bendOld..' '..count(eB,'cession finie')..')')
  -- (niveau lissé : ce qui reste du lever de pied de la ligne droite s'efface en une seconde ou deux : marge 0,04)
  assert(bendB>=bendOld-0.04,'curve: never the extra lift in the corner ('..bendB..' vs '..bendOld..')')
 end)
 CFG.GAP=was; assert(ok,err)
end
-- Tour de rentrée (IA appelée aux stands), ligne droite, personne autour : niveau écrit x 0,88 après la montée, une ligne ;
-- voie des stands : rendu aussitôt ; fin du tour de rentrée : rendu par la rampe ; course ou règle coupée : rien.
local function inLap(profile,seconds,pit,after,tweak)
 local e,f=qscene(profile,'in')
 if tweak then tweak(e) end
 local scale={}
 for k=1,math.floor(seconds*60) do
  local t=k/60
  F.place(f,2,1000+t*40,150); f.cars[2].yawRate=0; F.place(f,1,-4000,150); F.place(f,3,-5000,100)
  f.cars[2].pit=pit and pit(t) or false
  local called=not (after and t>=after)
  e.commands[2].stratCalled=called
  F.tick(e,f,1/60)
  scale[k]=e.commands[2].levelScale or 1
 end
 return e,scale
end
tests.LOCK_QUALI_INLAP_CUT_210=function()
 local e,scale=inLap('Q',5)
 assert(math.abs(scale[#scale]-(1-K.qualiOutLevel))<1e-9,'in-lap level factor 0.88 ('..scale[#scale]..')')
 assert(scale[60]>scale[#scale]+0.02,'reached by a ramp, never at once ('..scale[60]..')')
 assert(count(e,'tour de rentree: Driver_2 (niveau -12 %)')==1,'one line')
 local _,s2=inLap('Q',6,function(t) return t>=5 end)
 assert(s2[#s2]==1,'pit lane: given back at once ('..s2[#s2]..')')
 local _,s3=inLap('Q',9,nil,5)
 assert(s3[5*60+30]<1 and s3[5*60+30]>1-K.qualiOutLevel,'end of the in-lap: given back by the ramp ('..s3[5*60+30]..')')
 assert(math.abs(s3[#s3]-1)<1e-9,'then given back in full ('..s3[#s3]..')')
 local e4,s4=inLap('C',5)
 -- Essais et qualifications, réglage « voitures lancées d'abord » coupé (rien n'est suivi) : rien.
 local e6,s6=inLap('Q',5,nil,nil,function(e) e.profiles.Q.qualiTraffic=false; E.changed(e) end)
 assert(s6[#s6]==1 and count(e6,'tour de rentree:')==0,'flying-laps-first setting off: no in-lap cut')
 assert(s4[#s4]==1 and count(e4,'tour de rentree:')==0,'race: never')
 withK({qualiInLapCut=false},function() local e5,s5=inLap('Q',5); assert(s5[#s5]==1 and count(e5,'tour de rentree:')==0,'2.0.9 rule: no in-lap cut') end)
end

-- Essais et qualifications à Spa du 17 décembre au soir (journal AdvancedIA_1856_POQR, replays du même dossier) : Ole
-- McIvor 42 s derrière Jonathan Olson, James McAuley 49 s derrière Marc Rozada, Marc Rozada 49 s derrière Ole McIvor ;
-- replay : attaquant déboîté dès 66 à 135 m, décalé de 3 à 4 m dans tous les virages, jusqu'à 40 km/h plus lent que la
-- voiture qui lui cède. Décision du pilote du même jour : sur sa ligne tant qu'elle est à plus de K.pqPassLineGap m.
-- Scène : IA 2 en tour de sortie (sans baisse) qui cède, IA 3 lancée 130 m derrière, +25 km/h, ligne droite.
local function lineRun(profile)
 local e,f=F.scene(profile,3); local p=e.profiles[profile]
 p.qualiTraffic=true; p.rearAwareness=true; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false
 e.g.offsetSign=-1; e.g.sideSign=-1
 E.changed(e); F.tick(e,f,0.2)
 local q=e.quali.cars[2]; q.seen=true; q.out=true; q.outLap=f.cars[2].lap; q.exitAt=e.time-10; q.outPit=true; q.noDrop=true; q.wasPit=false
 local q3=e.quali.cars[3]; q3.seen=true; q3.out=false; q3.wasPit=false
 local far,near,passing=0,0,false
 for k=1,18*60 do
  local t=k/60
  local z2,z3=t*200/3.6,-130+t*225/3.6
  F.place(f,1,-5000,100); F.place(f,2,z2,200,(e.states[2].offset or 0)*6); F.place(f,3,z3,225,(e.states[3].offset or 0)*6)
  for j=1,3 do f.cars[j].yawRate=0 end
  F.tick(e,f,1/60)
  local s3=e.states[3]; local gap=z2-z3
  if s3.state=='OVT_IN' or s3.state=='OVT_HOLD' then
   passing=true
   if gap>K.pqPassLineGap+5 then far=math.max(far,math.abs((s3.offset or 0)-(s3.base or 0))) end
   if gap<K.pqPassLineGap-10 and gap>8 then near=math.max(near,math.abs((s3.offset or 0)-(s3.base or 0))) end
  end
 end
 return e,far,near,passing
end
tests.LOCK_PQ_PASS_LINE_FAR_210=function()
 for _,profile in ipairs({'Q','P'}) do
  local e,far,near,passing=lineRun(profile)
  assert(count(e,'cede a Driver_3 en tour lance')==1 and passing,profile..': yield and pass started')
  assert(far<=0.05,profile..': on its line while the yielding car is more than K.pqPassLineGap m ahead ('..far..')')
  assert(near>=0.3,profile..': pulls out once closer ('..near..')')
  assert(count(e,'depassement: Driver_3 reste sur sa ligne')==1,profile..': one line')
  local farOld
  withK({pqPassLineGap=0},function() local _,f0=lineRun(profile); farOld=f0 end)
  assert(farOld>=0.3,profile..': 2.1.0 before the rule: pulled out far behind ('..farOld..')')
 end
end
return tests
