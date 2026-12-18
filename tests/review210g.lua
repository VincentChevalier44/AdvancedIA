-- 2.1.0 (demandes du pilote du 15 décembre) : grip propre à chaque IA réglée à la main (tableau des pilotes, colonne
-- Grip) et journaux étoffés (bilan par pilote à l'arrivée, lien niveau / allure). Chargé par tests/extended.lua.
local F=require('tests/fixture')
local C=require('src/config')
local K=C.K
local Drivers=require('src/drivers')
local RS=require('src/racestats')
local J=require('src/journal')
local tests={}
-- Sources lues par io.lines : sous tests/extended.lua, l'hôte simulé (tests/host.lua) remplace io.open.
local function source(path)
 local here=debug.getinfo(1,'S').source:gsub('^@',''):gsub('tests[/\\]review210g%.lua$','')
 local parts={}; for line in io.lines(here..path) do parts[#parts+1]=line end; return table.concat(parts,'\n')
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
local function find(e,text) for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then return r.message end end end
-- Grip par pilote : 100 % par défaut, texte gardé lisible par les versions d'avant (4e valeur seulement si elle n'est pas
-- 100), borné à K.driverGripMin-K.driverGripMax.
tests.LOCK_DRIVER_GRIP_STORE_210=function()
 assert(K.driverGripMin==80 and K.driverGripMax==120 and Drivers.bounds.gr[1]==80 and Drivers.bounds.gr[2]==120,'grip bounds')
 local p={levelPct=95,aggressionPct=55,caution=1.6}
 local d=Drivers.new('Old=90,50,2')
 assert(d.map.Old.gr==100 and d.count==1,'old text: grip 100 %')
 assert(Drivers.encode(d.map)=='Old=90,50,2','grip 100 %: text as before')
 local m=Drivers.manual(d,'New',p)
 assert(m and m.gr==100,'new manual driver: grip 100 %')
 assert(Drivers.set(d,'New','gr',110) and m.gr==110,'grip set')
 assert(Drivers.set(d,'New','gr',500) and m.gr==120 and Drivers.set(d,'New','gr',1) and m.gr==80,'grip clamped')
 Drivers.set(d,'New','gr',112)
 local text=Drivers.encode(d.map)
 assert(text:find('New=95,55,1.6,112',1,true),'grip written as a 4th value: '..text)
 local back,errors=Drivers.decode(text)
 assert(errors==0 and back.New.gr==112 and back.Old.gr==100,'round trip')
 local bad,errs=Drivers.decode('A=90,50,2,nan;B=90,50,2,1,2;C=90,50,2,150')
 assert(errs==2 and not bad.A and not bad.B and bad.C.gr==120,'bad grip ignored, high clamped')
end
-- Commande : grip du pilote à la main seulement (1 en automatique), écrit par l'applicateur par-dessus le reste.
tests.LOCK_DRIVER_GRIP_COMMAND_210=function()
 local e,f=F.scene('C',3); e.startedAt=-1000; e.p.section_general=true
 F.place(f,2,1000,150); F.place(f,3,3000,150)
 F.tick(e,f,0.5)
 assert(e.commands[2].driverGrip==1 and e.commands[3].driverGrip==1,'automatic: no grip change')
 local m=Drivers.manual(e.drivers,'Driver_2',e.p); Drivers.set(e.drivers,'Driver_2','gr',115)
 F.tick(e,f,0.5)
 assert(math.abs(e.commands[2].driverGrip-1.15)<1e-9 and e.commands[3].driverGrip==1,'manual driver: own grip')
 assert(count(e,'pilote a la main: Driver_2 niveau ')==1 and count(e,', grip 115 %')==1,'grip in the manual driver line')
 assert(m.gr==115)
 e.p.section_general=false; F.tick(e,f,0.5)
 assert(e.commands[2].driverGrip==1,'general off: no grip change')
 local src=source('src/applier.lua')
 assert(src:find("if (cmd.driverGrip or 1)~=1 then grip=grip*U.number(cmd.driverGrip,K.driverGripMin/100,K.driverGripMax/100,1); gripOwned=true end",1,true),'applied on top, bounded')
 assert(J.english('pilote a la main: Driver_2 niveau 90 %, agressivite 50 %, prudence 2, grip 110 %')=='manual driver: Driver_2 level 90 %, aggression 50 %, caution 2, grip 110 %','English line')
end
-- Bilan par pilote à l'arrivée : une ligne par IA (places, meilleur tour, niveau et grip écrits, allure seule,
-- dépassements, contacts, incidents) et une ligne niveau / allure ; journal seulement.
tests.LOCK_DRIVER_SUMMARY_210=function()
 local e,f=F.scene('C',5); e.startedAt=-1000
 local z=3*f.length+1000
 for k=1,60*14 do
  F.place(f,1,z-6000,100); F.place(f,2,z+k*150/3.6/60,150); F.place(f,3,z-150+k*200/3.6/60,200,3)
  F.place(f,4,z+2000+k*150/3.6/60,150); F.place(f,5,z+3000+k*150/3.6/60,150)
  for i=2,5 do f.cars[i].yawRate=0; f.cars[i].brake=0; f.cars[i].position=i-1 end
  F.tick(e,f,1/60)
 end
 local t=e.raceStats
 assert(t.made[3]==1 and t.lost[2]==1 and t.made[2]==0,'overtakes per car')
 assert(t.grid[2]==1 and t.grid[5]==4,'start place')
 for i=2,5 do e.commands[i].levelOut=nil end
 f.finished=true; F.tick(e,f,1/60)
 assert(count(e,'bilan pilote: ')==4,'one line per AI: '..count(e,'bilan pilote: '))
 local line=find(e,'bilan pilote: Driver_3 ')
 assert(line and line:find('depart P2 arrivee P2',1,true) and line:find('depassements faits 1 subis 0',1,true),tostring(line))
 assert(count(e,'bilan niveau et allure: ')==1,'level and pace line')
 assert(J.english('bilan pilote: Driver_3 depart P2 arrivee P1, meilleur tour 1:23.456, niveau ecrit 102.0%, grip ecrit 100.0%, allure seule +0.52% (virages -0.10%, 340 mesures), depassements faits 1 subis 0, contacts 2, incidents 0, batterie deployee 340%, overtake arme 3, boost 2')
  =='driver summary: Driver_3 start P2 finish P1, best lap 1:23.456, written level 102.0%, written grip 100.0%, free-air pace +0.52% (corners -0.10%, 340 samples), overtakes made 1 suffered 0, contacts 2, incidents 0, battery deployed 340%, overtake armed 3, boost 2','English driver line')
 assert(J.english('bilan niveau et allure: correlation 0.67 sur 20 IA, pente +1.600% d allure par point de niveau, niveaux ecrits 90.0-110.0%')
  =='level and pace summary: correlation 0.67 over 20 AIs, slope +1.600% of pace per level point, written levels 90.0-110.0%','English level line')
end
-- Indice d'allure et corrélation : calcul vérifié sur des mesures posées à la main.
tests.LOCK_DRIVER_PACE_INDEX_210=function()
 local e,f=F.scene('C',6)
 local t=RS.new(); t.started=0; t.bins=4
 local speeds={[2]=99,[3]=100,[4]=101,[5]=102,[6]=98}
 local levels={[2]=0.99,[3]=1.00,[4]=1.01,[5]=1.02,[6]=0.98}
 for i,v in pairs(speeds) do
  local pc={}; for b=1,2*K.statPaceBins do pc[b]=0 end
  for b=1,4 do local sp=b==4 and v*0.5 or v; pc[2*b-1]=sp*10; pc[2*b]=10 end
  t.pace[i]=pc; t.init[i]=true; t.lvS[i]=levels[i]*10; t.lvN[i]=10; t.grS[i]=10; t.grN[i]=10
 end
 for i=1,f.count do f.cars[i].position=i end
 f.cars[1].player=true
 t.done=false
 RS.flush(t,e,f,10,'arrivee')
 local line=find(e,'bilan pilote: Driver_5 ')
 assert(line and line:find('allure seule +2.00%',1,true) and line:find('virages +2.00%',1,true) and line:find('40 mesures',1,true) and line:find('niveau ecrit 102.0%',1,true),tostring(line))
 local r=find(e,'bilan niveau et allure: ')
 assert(r and r:find('correlation 1.00 sur 5 IA',1,true) and r:find('pente +1.000%',1,true),tostring(r))
end
-- Overtake Mode des IA (décision du pilote du 15 décembre) : voiture à plusieurs modes MGU-K armée : son mode le plus
-- haut demandé, sans gain de niveau ; sans modes : gain de niveau comme avant ; rien hors du tour armé.
tests.LOCK_OVERTAKE_ERS_MODE_210=function()
 local E=require('src/engine')
 local function lap(count,gap)
  local e,f=F.scene('C',3); e.profiles.C.overtakeMode=true; e.profiles.C.overtakeEnabled=false; e.profiles.C.overtakeModeBoostPct=5; E.changed(e)
  for i=1,3 do f.cars[i].mgukCount=count end
  F.place(f,2,9450,100); F.place(f,3,9450+gap,100); F.place(f,1,2000,100)
  F.tick(e,f,3,true)
  return e
 end
 local ers=lap(4,24.4)
 assert(ers.states[2].overtakeArmed and ers.commands[2].ersMode==3,'armed, four modes: mode 3 asked')
 local plain=lap(0,24.4)
 assert(plain.states[2].overtakeArmed and plain.commands[2].ersMode==nil,'no ERS modes: no mode asked')
 assert(lap(4,60).commands[2].ersMode==nil,'not armed: no mode asked')
 local src=source('src/director.lua')
 assert(src:find("if s.overtakeArmed and not ers and a.corner>=p.cornerMin then level=level*(1+p.overtakeModeBoostPct/100) end",1,true),'level gain only without ERS modes')
 local J=require('src/journal')
 assert(J.english('overtake mode: Max Verstappen mode MGU-K 1 -> 3 (batterie 80%)')=='overtake mode: Max Verstappen MGU-K mode 1 -> 3 (battery 80%)','English start line')
 assert(J.english('overtake mode: Max Verstappen fin apres 21.4 s, mode relu 3, retour au mode 1, batterie 80% -> 50%')=='overtake mode: Max Verstappen ended after 21.4 s, mode read back 3, back to mode 1, battery 80% -> 50%','English end line')
end
-- 2.1.0 (règles F1 2026, décision du pilote du 15 décembre : « Boost, attaque + défense ») : bouton Boost des IA à
-- plusieurs modes MGU-K : mode le plus haut pendant une attaque de l'app ou en défense contre la voiture qui se rapproche
-- derrière, batterie au moins K.boostCharge, coupé sous K.boostStop, K.boostGap s entre deux, jamais sans modes ni sous
-- neutralisation ; journal (début, fin, bilan) et traduction.
tests.LOCK_AI_BOOST_210=function()
 local E=require('src/engine')
 local function scene(count)
  local e,f=F.scene('C',3); E.changed(e)
  for i=1,3 do f.cars[i].mgukCount=count; f.cars[i].kers=0.8; f.cars[i].gas=1; f.cars[i].brake=0 end
  F.place(f,1,1000,100); F.place(f,2,1500,100); F.place(f,3,3000,100)
  F.tick(e,f,30,true)
  return e,f
 end
 -- Attaque : l'IA 2 rattrape l'IA 3 (états de dépassement de l'app) ; l'IA 3 attaquée se défend.
 local e,f=scene(4)
 F.place(f,1,100,100); F.place(f,2,5000,130); F.place(f,3,5030,100); e.states[2].nextPerception=0
 F.tick(e,f,4,true)
 assert(find(e,'boost: Driver_2 attaque Driver_3, batterie 80%'),'attack boost')
 assert(find(e,'boost: Driver_3 defense Driver_2, batterie 80%'),'defence boost against the attacking AI')
 assert(e.raceStats.boAtk>=1 and e.raceStats.boDef>=1 and e.raceStats.bo[2]>=1,'counted for the summary')
 -- Défense contre le joueur qui se rapproche : mode le plus haut, marqué « boost » pour l'applicateur.
 e,f=scene(4)
 F.place(f,2,5000,100); F.place(f,1,5000-12-4.4,120); e.states[2].nextPerception=0
 F.tick(e,f,0.5,true)
 assert(e.commands[2].ersMode==3 and e.commands[2].ersTag=='boost' and e.states[2].boostUntil,'defence boost: highest mode')
 -- Batterie sous K.boostStop : fin notée, puis K.boostGap s sans Boost.
 f.cars[2].kers=K.boostStop-0.05; F.tick(e,f,0.1,true)
 assert(not e.states[2].boostUntil and e.commands[2].ersMode==nil and find(e,'boost: Driver_2 fin (batterie) apres '),'end on battery')
 f.cars[2].kers=0.8; F.place(f,2,8000,100); F.place(f,1,8000-12-4.4,120); e.states[2].nextPerception=0
 F.tick(e,f,0.5,true)
 assert(not e.states[2].boostUntil,'no boost again before K.boostGap s')
 -- Batterie trop basse pour partir.
 e,f=scene(4); for i=1,3 do f.cars[i].kers=K.boostCharge-0.05 end
 F.place(f,2,5000,100); F.place(f,1,5000-12-4.4,120); e.states[2].nextPerception=0
 F.tick(e,f,0.5,true)
 assert(not e.states[2].boostUntil,'battery under K.boostCharge: no boost')
 -- Sans modes MGU-K, ou sous neutralisation : jamais.
 e,f=scene(0)
 F.place(f,2,5000,100); F.place(f,1,5000-12-4.4,120); e.states[2].nextPerception=0
 F.tick(e,f,0.5,true)
 assert(not e.states[2].boostUntil and e.commands[2].ersMode==nil,'no ERS modes: no boost')
 e,f=scene(4)
 local Inc=require('src/incidents'); local orig=Inc.update
 Inc.update=function(t,...) orig(t,...); t.neutral=true; t.neutralMode='vsc' end
 local ok,err=pcall(function()
  F.place(f,2,5000,100); F.place(f,1,5000-12-4.4,120); e.states[2].nextPerception=0
  F.tick(e,f,0.5,true)
 end)
 Inc.update=orig; assert(ok,tostring(err))
 assert(not e.states[2].boostUntil,'neutralised: no boost')
 assert(K.boostCharge==0.35 and K.boostStop==0.2 and K.boostTime==4 and K.boostGap==12,'boost constants')
 assert(J.english('boost: Max Verstappen attaque Lando Norris, batterie 80%')=='boost: Max Verstappen attacking Lando Norris, battery 80%','English attack line')
 assert(J.english('boost: Max Verstappen fin (freinage) apres 2.4 s, batterie 80% -> 61%')=='boost: Max Verstappen ended (freinage) after 2.4 s, battery 80% -> 61%','English end line')
 assert(J.english('bilan boost: attaque 12, defense 9, depassements faits avec boost 4, subis malgre un boost 2')=='boost summary: attacking 12, defending 9, passes made with boost 4, passes suffered despite a boost 2','English summary')
end
-- Melbourne (16 déc., décision du pilote) : Boost coupé seulement au vrai lever de pied (gaz sous K.boostLift), plus
-- au moindre jeu d'accélérateur (14 fins sur 33 en 0 à 0,4 s).
tests.LOCK_AI_BOOST_LIFT_210=function()
 local E=require('src/engine')
 local e,f=F.scene('C',3); E.changed(e)
 for i=1,3 do f.cars[i].mgukCount=4; f.cars[i].kers=0.8; f.cars[i].gas=1; f.cars[i].brake=0 end
 F.place(f,1,1000,100); F.place(f,2,1500,100); F.place(f,3,3000,100)
 F.tick(e,f,30,true)
 F.place(f,2,5000,100); F.place(f,1,5000-12-4.4,120); e.states[2].nextPerception=0
 F.tick(e,f,0.5,true)
 assert(e.states[2].boostUntil,'boost started')
 f.cars[2].gas=0.85; F.tick(e,f,0.3,true)
 assert(e.states[2].boostUntil,'throttle play (0.85): boost kept')
 f.cars[2].gas=K.boostLift-0.1; F.tick(e,f,0.1,true)
 assert(not e.states[2].boostUntil and find(e,'boost: Driver_2 fin (lever) apres '),'real lift: boost ended')
 assert(K.boostLift==0.5 and K.boostGas==0.95,'start full throttle, end under half throttle')
end
-- Melbourne (16 déc., RSS 2026, décision du pilote « détecter et basculer ») : voiture qui garde son propre mode MGU-K
-- (cmd.ersRefused, src/applier.lua) : Overtake par le gain de niveau, comme sans modes, et jamais de Boost.
tests.LOCK_ERS_REFUSED_FALLBACK_210=function()
 local E=require('src/engine')
 local e,f=F.scene('C',3); e.profiles.C.overtakeMode=true; e.profiles.C.overtakeEnabled=false; e.profiles.C.overtakeModeBoostPct=5; E.changed(e)
 for i=1,3 do f.cars[i].mgukCount=4; f.cars[i].kers=0.8; f.cars[i].gas=1; f.cars[i].brake=0 end
 e.commands[2].ersRefused=true
 F.place(f,2,9450,100); F.place(f,3,9450+24.4,100); F.place(f,1,2000,100)
 F.tick(e,f,3,true)
 assert(e.states[2].overtakeArmed and e.commands[2].ersMode==nil,'refused: armed, no mode asked (level gain instead)')
 local src=source('src/director.lua')
 assert(src:find("local ers=s.overtakeArmed and (a.mgukCount or 0)>=2 and not cmd.ersRefused",1,true),'refused car: level gain path')
 local e2,f2=F.scene('C',3); E.changed(e2)
 for i=1,3 do f2.cars[i].mgukCount=4; f2.cars[i].kers=0.8; f2.cars[i].gas=1; f2.cars[i].brake=0 end
 e2.commands[2].ersRefused=true
 F.place(f2,1,1000,100); F.place(f2,2,1500,100); F.place(f2,3,3000,100); F.tick(e2,f2,30,true)
 F.place(f2,2,5000,100); F.place(f2,1,5000-12-4.4,120); e2.states[2].nextPerception=0
 F.tick(e2,f2,0.5,true)
 assert(not e2.states[2].boostUntil and e2.commands[2].ersMode==nil,'refused: never a boost')
 assert(J.english('mode MGU-K refuse: Max Verstappen relu 2 apres 2.0 s de reecriture, retour au mode 2 ; overtake par le niveau, boost coupe')
  =='MGU-K mode refused: Max Verstappen read back 2 after 2.0 s of rewriting, back to mode 2; overtake through the level, boost off','English refusal line')
end
-- Melbourne (16 déc., décision du pilote) : voiture abîmée (accident, dégâts) : plus de mesure d'allure, hors du lien
-- niveau / allure, heure notée au bilan pilote.
tests.LOCK_RACE_PACE_HURT_210=function()
 local E=require('src/engine')
 local e,f=F.scene('C',5); E.changed(e)
 for i=2,5 do F.place(f,i,1000+i*200,200) end; F.place(f,1,100,200)
 F.tick(e,f,K.statLap1+5,true)
 local t=e.raceStats
 assert(t.started and t.hurt[3]==0,'race measured')
 local function samples(i) local n=0; local pc=t.pace[i]; if pc then for b=1,t.bins do n=n+pc[2*b] end end; return n end
 assert(samples(3)>0 and samples(4)>0,'free-air pace measured before the damage')
 e.commands[3].damageCalled=true; F.tick(e,f,1,true); e.commands[3].damageCalled=nil
 assert(t.hurt[3]>0,'damage call: car marked hurt')
 local before,other=samples(3),samples(4)
 F.tick(e,f,5,true)
 assert(samples(3)==before,'no pace sample after the damage')
 assert(samples(4)>other,'undamaged car still measured')
 f.finished=true; F.tick(e,f,1/60)
 local line=find(e,'bilan pilote: Driver_3 ')
 assert(line and line:find(', abimee a ',1,true),tostring(line))
 local other=find(e,'bilan pilote: Driver_4 ')
 assert(other and not other:find('abimee',1,true),tostring(other))
 assert(J.english('bilan pilote: Driver_3 depart P2 arrivee P1, meilleur tour 1:23.456, niveau ecrit 102.0%, grip ecrit 100.0%, allure seule +0.52% (virages -0.10%, 340 mesures), depassements faits 1 subis 0, contacts 2, incidents 0, batterie deployee 340%, overtake arme 3, boost 2, abimee a 41 s')
  :find('boost 2, damaged at 41 s',1,true),'English hurt line')
end
-- 2.1.0 (règles F1 2026, décision du pilote du 16 déc. : « IA seulement ») : mode ligne droite simulé (densité de l'air)
-- sur les voitures à DRS classique, hors de la zone DRS d'AC, pied au plancher en ligne droite depuis K.aeroHold s ;
-- rendu au lever, jamais sans règles 2026, dans la zone (vrai DRS), sous la pluie, ni pour le joueur.
tests.LOCK_AERO_STRAIGHT_2026_210=function()
 local E=require('src/engine')
 local function scene(rule)
  local e,f=F.scene('C',3); e.profiles.C.overtakeMode=rule; E.changed(e)
  for i=1,3 do local a=f.cars[i]; a.drsPresent=true; a.drsAvailable=false; a.drsActive=false; a.gas=1; a.brake=0 end
  F.place(f,1,100,250); F.place(f,2,2000,250); F.place(f,3,4000,250)
  F.tick(e,f,20,true)
  return e,f
 end
 local e,f=scene(true)
 assert(e.commands[2].airDensity==K.aeroDensity and e.commands[3].airDensity==K.aeroDensity,'straight, full throttle: straight mode')
 assert(e.commands[1].airDensity==nil,'never the player')
 -- Voiture du joueur conduite par l'IA d'AC (control vrai) : jamais non plus.
 f.cars[1].control=true; F.tick(e,f,1,true)
 assert(e.commands[1].airDensity==nil,'never the player, even driven by the AI')
 f.cars[1].control=false
 assert(find(e,'aero ligne droite: Driver_2 simulee (densite de l air 85%'),'first use logged')
 f.cars[2].gas=K.aeroLift-0.1; F.tick(e,f,0.1,true)
 assert(e.commands[2].airDensity==nil,'lift: closed')
 f.cars[2].gas=1; F.tick(e,f,0.2,true)
 assert(e.commands[2].airDensity==nil,'reopens only after K.aeroHold s')
 F.tick(e,f,0.5,true); assert(e.commands[2].airDensity==K.aeroDensity,'reopened')
 f.cars[2].drsAvailable=true; F.tick(e,f,0.1,true)
 assert(e.commands[2].airDensity==nil,'in the DRS zone: the real DRS, no simulation')
 f.cars[2].drsAvailable=false; f.cars[2].brake=0.5; F.tick(e,f,0.6,true)
 assert(e.commands[2].airDensity==nil,'braking: closed')
 local e2=scene(false)
 assert(e2.commands[2].airDensity==nil,'not F1 2026 rules: nothing')
 local e3,f3=scene(true); f3.cars[2].drsPresent=false; F.tick(e3,f3,1,true)
 assert(e3.commands[2].airDensity==nil,'car without DRS: nothing')
 assert(K.aeroDensity==0.85 and K.aeroHold==0.5 and K.aeroLift==0.8,'straight mode constants')
 assert(J.english('bilan aero ligne droite: 120 passages, 640 s en mode ligne droite, vitesse de pointe moyenne 312 km/h')
  =='straight-line aero summary: 120 runs, 640 s in straight mode, average top speed 312 km/h','English summary')
end
-- 2.1.0 (règles F1 2026, décision du pilote du 16 déc. : « les deux ») : Overtake Mode par la densité de l'air quand le
-- mode MGU-K n'est pas utilisable (refusé, ou voiture sans modes) ; voiture attaquée sans mode ligne droite ni Boost de
-- défense tant que la voiture derrière (à moins de l'écart de détection) a son DRS, sauf si elle a le sien.
tests.LOCK_OVERTAKE_AIR_AND_DRS_DEFENDER_2026_210=function()
 local E=require('src/engine')
 local function lap(count,gap)
  local e,f=F.scene('C',3); e.profiles.C.overtakeMode=true; e.profiles.C.overtakeEnabled=false; E.changed(e)
  for i=1,3 do local a=f.cars[i]; a.mgukCount=count; a.kers=0.8; a.drsPresent=true; a.drsAvailable=false; a.drsActive=false; a.gas=1; a.brake=0 end
  F.place(f,2,9450,100); F.place(f,3,9450+gap,100); F.place(f,1,2000,100)
  F.tick(e,f,3,true)
  return e,f
 end
 local e,f=lap(0,24.4)
 assert(e.states[2].overtakeArmed and e.commands[2].airDensity==K.overtakeAirDensity,'armed, no ERS modes: overtake through the air '..tostring(e.commands[2].airDensity))
 assert(count(e,'overtake mode: Driver_2 par l air (densite 80%')==1,'logged once')
 assert(e.commands[3].airDensity==K.aeroDensity,'car ahead: ordinary straight mode')
 F.tick(e,f,1,true); assert(count(e,'overtake mode: Driver_2 par l air')==1 and e.stats.overtakeAir==1,'once per armed lap: '..tostring(e.stats.overtakeAir))
 e,f=lap(4,24.4)
 assert(e.commands[2].ersMode==3 and e.commands[2].airDensity==K.aeroDensity,'ERS mode in use: ordinary straight mode')
 e.commands[2].ersRefused=true; F.tick(e,f,1,true)
 assert(e.commands[2].ersMode==nil and e.commands[2].airDensity==K.overtakeAirDensity,'mode refused by the car: through the air')
 e,f=lap(0,60)
 assert(not e.states[2].overtakeArmed and e.commands[2].airDensity==K.aeroDensity,'not armed: ordinary straight mode')
 f.cars[2].drsAvailable=true; F.tick(e,f,0.2,true)
 assert(e.commands[3].airDensity==K.aeroDensity,'car with DRS too far behind: straight mode kept')
 -- Voiture attaquée, DRS derrière à moins de l'écart de détection : mode ligne droite retenu (une ligne par K.aeroHeldLog s).
 e,f=lap(0,24.4)
 f.cars[2].drsAvailable=true; F.tick(e,f,0.2,true)
 assert(e.commands[3].airDensity==nil and e.commands[2].airDensity==nil,'held back; attacker on its real DRS')
 F.tick(e,f,1,true)
 assert(count(e,'aero ligne droite retenue: Driver_3, Driver_2 derriere avec le DRS')==1,'held back: one line')
 assert((e.stats.aeroHeld or 0)>0,'counted')
 f.cars[2].drsAvailable=false; F.tick(e,f,1,true)
 assert(e.commands[3].airDensity==K.aeroDensity,'DRS gone: straight mode back')
 -- Boost de défense : jamais contre une voiture qui a son DRS, sauf si la voiture attaquée a le sien.
 local function boost(def,rule)
  local e,f=F.scene('C',3); e.profiles.C.overtakeMode=rule~=false; E.changed(e)
  for i=1,3 do f.cars[i].mgukCount=4; f.cars[i].kers=0.8; f.cars[i].gas=1; f.cars[i].brake=0 end
  F.place(f,1,1000,100); F.place(f,2,1500,100); F.place(f,3,3000,100)
  F.tick(e,f,30,true)
  F.place(f,1,100,100); F.place(f,2,5000,130); F.place(f,3,5030,100); e.states[2].nextPerception=0
  f.cars[2].drsAvailable=true; f.cars[3].drsActive=def
  F.tick(e,f,4,true)
  return e
 end
 local nb=boost(false)
 assert(find(nb,'boost: Driver_2 attaque Driver_3') and not find(nb,'boost: Driver_3 defense'),'attacker with DRS: no defence boost')
 assert(find(boost(true),'boost: Driver_3 defense Driver_2'),'both with DRS (active aero): defence boost as before')
 assert(find(boost(false,false),'boost: Driver_3 defense Driver_2'),'not F1 2026 rules: defence boost as before, DRS or not')
 assert(K.overtakeAirDensity==0.80 and K.aeroHeldLog==20,'constants')
 assert(J.english('overtake mode: Max Verstappen par l air (densite 80%, 290 km/h)')=='overtake mode: Max Verstappen through the air (density 80%, 290 km/h)','English overtake line')
 assert(J.english('aero ligne droite retenue: Max Verstappen, Lando Norris derriere avec le DRS')=='straight-line aero held back: Max Verstappen, Lando Norris behind with DRS','English held line')
end
-- Melbourne (16 déc., décision du pilote : diagnostic seulement) : grosse secousse verticale d'une IA notée (endroit,
-- écart, bords, décalage de l'app, voiture à côté), au plus une ligne toutes les K.bumpGap s par IA, jamais le joueur ;
-- rien ne change dans la conduite.
tests.LOCK_BUMP_LOGGED_210=function()
 local E=require('src/engine')
 local e,f=F.scene('C',3); E.changed(e)
 for i=1,3 do f.cars[i].y=0 end
 F.place(f,1,100,200); F.place(f,2,2000,200); F.place(f,3,4000,200)
 F.tick(e,f,5,true)
 assert(count(e,'secousse: ')==0,'smooth road: nothing')
 local function jolt(i) f.cars[i].y=0.05; F.tick(e,f,1/60,true); f.cars[i].y=0; F.tick(e,f,1/60,true) end
 jolt(2)
 assert(count(e,'secousse: Driver_2 ')==1,'big jolt: one line')
 local line=find(e,'secousse: Driver_2 ')
 assert(line:find(' m/s2 a ',1,true) and line:find('ecart a la trajectoire ',1,true) and line:find('decalage de l app ',1,true) and line:find('a cote ',1,true),line)
 F.tick(e,f,1,true); jolt(2)
 assert(count(e,'secousse: Driver_2 ')==1,'at most one line every K.bumpGap s')
 F.tick(e,f,K.bumpGap,true); jolt(2)
 assert(count(e,'secousse: Driver_2 ')==2,'again after K.bumpGap s')
 jolt(1)
 assert(count(e,'secousse: Driver_1 ')==0,'never the player')
 -- Silverstone (16 déc.) : voiture reposée en piste (saut de position et de hauteur) : pas une secousse.
 F.tick(e,f,K.bumpGap,true)
 local before=count(e,'secousse: Driver_3 ')
 f.cars[3].z=f.cars[3].z+60; f.cars[3].y=0.4; F.tick(e,f,1/60,true); f.cars[3].y=0; F.tick(e,f,1/60,true)
 assert(count(e,'secousse: Driver_3 ')==before,'teleport: not a jolt')
 assert(K.bumpAy==30 and K.bumpKmh==60 and K.bumpGap==5,'jolt constants')
 assert(J.english('secousse: Ella Brunthaler 20 m/s2 a 1340 m (161 km/h, tour 1), ecart a la trajectoire -5.1 m, bords 6.2 / 5.8 m, decalage de l app -0.40 (DRIVE), a cote Rémi Haulle (+3.5 m)')
  =='jolt: Ella Brunthaler 20 m/s2 at 1340 m (161 km/h, lap 1), off the racing line -5.1 m, edges 6.2 / 5.8 m, app offset -0.40 (DRIVE), alongside Rémi Haulle (+3.5 m)','English jolt line')
end
-- Imola (16 déc., décision du pilote « les deux ») : le lever avant du 1er tour s'était posé sur la chicane Villeneuve à
-- 250 km/h, avait été levé en plein freinage à 205-214 km/h (« plus a l interieur », l'intérieur change de côté) puis
-- remis 0,8 s après : trois tête-à-queue (Saby, Haut-Labourdette, Kollevold). Désormais : jamais posé ni rendu pendant un
-- freinage, jamais posé avant une chicane (Snapshot.reverseAfter : caps relevés sur la trajectoire d'Imola et de
-- Silverstone, tous les 25 m).
tests.LOCK_COLD_INSIDE_CHICANE_210=function()
 assert(K.coldChicaneGap==150 and K.coldChicaneBack==0.35,'chicane constants')
 local Snapshot=require('src/snapshot')
 -- (A) Géométrie réelle : caps (rad) par pas de 25 m depuis le point de déclenchement.
 local function path(angles)
  local pts={{0,0}}; local x,z,h=0,0,0
  for k=1,#angles+1 do local a=angles[k-1] or 0; x=x+25*math.cos(a); z=z+25*math.sin(a); pts[#pts+1]={x,z} end
  return pts
 end
 local function back(angles,turn,dist)
  local pts=path(angles); local length=25*(#pts+10)
  local savedAc,savedVec=ac.trackProgressToWorldCoordinateTo,rawget(_G,'vec3')
  if not savedVec then rawset(_G,'vec3',function() return {x=0,y=0,z=0} end) end
  ac.trackProgressToWorldCoordinateTo=function(v,r) local k=math.floor(v*length/25+0.5)+1; local q=pts[math.min(k,#pts)]; r.x=q[1]; r.y=0; r.z=q[2] end
  local ok,res=pcall(Snapshot.reverseAfter,0,length,dist,turn,K.coldChicaneGap)
  ac.trackProgressToWorldCoordinateTo=savedAc; if not savedVec then rawset(_G,'vec3',nil) end
  assert(ok,res); return res
 end
 -- Imola, Villeneuve vue depuis 1 170 m : braquage à 125 m, -0,52 rad puis +0,59 (cap du 1er segment = 0).
 local villeneuve={0.00,0.00,-0.05,-0.13,-0.26,-0.44,-0.52,-0.40,-0.07,0.21,0.42,0.55,0.59,0.59,0.58}
 local copse={0.00,0.04,0.16,0.29,0.46,0.64,0.79,0.91,1.02,1.07,1.02,0.89,0.77,0.67,0.56}
 local bv=back(villeneuve,-1,125); local bc=back(copse,1,100)
 assert(bv>=K.coldChicaneBack,'Villeneuve is a chicane ('..bv..')')
 assert(bc<K.coldChicaneBack,'a single fast corner is not ('..bc..')')
 -- Petit S sous le seuil de braquage (±0,18 rad) avant une courbe rapide : seul compte ce qui suit le braquage.
 local kink={0.00,0.10,0.18,0.00,-0.18,0.25,0.45,0.60,0.70,0.75,0.78,0.80,0.80,0.80,0.80}
 local bk=back(kink,1,125)
 assert(bk<K.coldChicaneBack,'a kink before the turn-in does not make a chicane ('..bk..')')
 -- (B) Comportement (mêmes scènes que LOCK_COLD_INSIDE_LIFT_2081).
 local ti,ta,ra=Snapshot.turnInfo,Snapshot.trackAcross,Snapshot.reverseAfter
 local across={}; local rev=0
 Snapshot.turnInfo=function() return 1,150,0.46 end
 Snapshot.trackAcross=function(a) return across[a.slot or a.index] end
 Snapshot.reverseAfter=function() return rev end
 local function run()
  local function scene(x2,brake)
   local e,f=F.scene('C',3); e.g.offsetSign=-1; if e.runtimeG then e.runtimeG.offsetSign=-1 end
   f.started=true
   F.place(f,1,-3000,100); F.place(f,2,100,250); F.place(f,3,100,215,-6)
   for i=1,3 do f.cars[i].lap=0; f.cars[i].slot=i; f.cars[i].brake=0 end
   f.cars[2].brake=brake or 0
   across={[1]=0,[2]=x2,[3]=0.02}
   return e,f
  end
  local function lim(e,i) return e.commands[i].speedLimit end
  rev=0.94; local e,f=scene(0.50); F.tick(e,f,1)
  assert(lim(e,2)>=K.unlimitedSpeed and count(e,'leve le pied')==0,'chicane ahead: no lift')
  rev=0; e,f=scene(0.50,0.6); F.tick(e,f,1)
  assert(lim(e,2)>=K.unlimitedSpeed and count(e,'leve le pied')==0,'braking: never put on')
  e,f=scene(0.50); F.tick(e,f,1)
  assert(lim(e,2)<K.unlimitedSpeed and count(e,'leve le pied')==1,'fast corner, no braking: lifts')
  f.cars[2].brake=0.6; across[2]=0.05; F.tick(e,f,1)
  assert(lim(e,2)<K.unlimitedSpeed and count(e,'rendu apres')==0,'no longer inside but braking: held')
  F.tick(e,f,K.coldInsideMax)
  assert(lim(e,2)<K.unlimitedSpeed and count(e,'rendu apres')==0,'past the longest hold but braking: held')
  f.cars[2].brake=0; F.tick(e,f,0.5)
  assert(lim(e,2)>=K.unlimitedSpeed and count(e,'(plus a l interieur,')==1,'braking over: released')
 end
 local ok,err=pcall(run)
 Snapshot.turnInfo=ti; Snapshot.trackAcross=ta; Snapshot.reverseAfter=ra
 assert(ok,err)
end
-- Silverstone (16 déc., décision du pilote « vraie ligne droite ») : 25 Boosts sur 28 finis en moins d'une seconde
-- (18 au lever, 7 au freinage). Lancé seulement après K.boostHold s pied au plancher volant droit, et jamais à moins de
-- K.boostBrakeLead s du prochain point de freinage appris.
tests.LOCK_AI_BOOST_STRAIGHT_210=function()
 assert(K.boostHold==0.5 and K.boostBrakeLead==3,'boost straight constants')
 local E=require('src/engine'); local FirstLap=require('src/firstlap')
 local np=FirstLap.nextPoint; local ahead=math.huge
 FirstLap.nextPoint=function() return ahead end
 local function run()
  local function scene()
   local e,f=F.scene('C',3); E.changed(e)
   for i=1,3 do f.cars[i].mgukCount=4; f.cars[i].kers=0.8; f.cars[i].gas=1; f.cars[i].brake=0 end
   F.place(f,1,1000,100); F.place(f,2,1500,100); F.place(f,3,3000,100)
   -- Pied levé jusqu'à l'attaque : le chronomètre de la ligne droite part de zéro.
   f.cars[2].gas=0.3; F.tick(e,f,30,true)
   F.place(f,2,5000,100); F.place(f,1,5000-12-4.4,120); e.states[2].nextPerception=0
   return e,f
  end
  local e,f=scene(); f.cars[2].gas=1; F.tick(e,f,0.3,true)
  assert(not e.states[2].boostUntil,'flat out for 0.3 s only: no boost yet')
  F.tick(e,f,0.4,true)
  assert(e.states[2].boostUntil,'flat out for 0.7 s on a straight: boost')
  e,f=scene(); f.cars[2].gas=1; f.cars[2].yawRate=e.run.cornerYawRef*0.8; F.tick(e,f,1,true)
  assert(not e.states[2].boostUntil,'wheel turned: no boost')
  -- Volant redressé : le chronomètre de la ligne droite repart de zéro (le virage pied au plancher ne compte pas).
  f.cars[2].yawRate=0; F.tick(e,f,0.2,true)
  assert(not e.states[2].boostUntil,'straight again for 0.2 s only: no boost yet')
  F.tick(e,f,0.5,true)
  assert(e.states[2].boostUntil,'straight for 0.7 s: boost')
  -- Prochain freinage à moins de 3 s à 100 km/h.
  ahead=(100/3.6)*K.boostBrakeLead*0.9
  e,f=scene(); f.cars[2].gas=1; F.tick(e,f,1,true)
  assert(not e.states[2].boostUntil,'braking point under 3 s ahead: no boost')
  ahead=(100/3.6)*K.boostBrakeLead*1.2
  e,f=scene(); f.cars[2].gas=1; F.tick(e,f,1,true)
  assert(e.states[2].boostUntil,'braking point far enough: boost')
 end
 local ok,err=pcall(run)
 FirstLap.nextPoint=np
 assert(ok,err)
end
-- 2.1.0 (décision du pilote du 16 décembre ; Laguna Seca, replay : Griebel à 5-6 m de sa trajectoire dans la ligne
-- droite, 20 m derrière Carlo Re à la même vitesse, retraverse la piste au freinage et part en tête-à-queue ; même schéma
-- à Imola et Melbourne) : ramenée vers sa trajectoire par une consigne stricte avant le freinage ; jamais pour une vraie
-- attaque, une voiture proche, un écart faible, un freinage lointain ou hors course ; fin au freinage.
tests.LOCK_LINE_RETURN_BEFORE_BRAKING_210=function()
 assert(K.lineReturn==true and K.lineOffMin==3 and K.lineLead==3 and K.lineLeadMin==1 and K.lineRate==2.5 and K.lineSideGap==10,'line return constants')
 local FirstLap=require('src/firstlap'); local Snapshot=require('src/snapshot'); local D=require('src/director')
 local np,ll=FirstLap.nextPoint,Snapshot.lineLat
 local lead=2.5
 FirstLap.nextPoint=function(_,a) return a.speed*lead end
 local cur,curF,stuck=nil,nil,false
 Snapshot.lineLat=function(a)
  local s=nil
  if cur then for k=1,curF.count do if curF.cars[k]==a then s=cur.states[k] end end end
  if s and s.lineOn and not stuck then return s.lineM end
  return a.x
 end
 local function scene(profile,x,frontGap,frontKmh,frontX)
  local e,f=F.scene(profile or 'C',3); e.startedAt=-1000; cur=e; curF=f
  F.place(f,1,1000,100); F.place(f,2,5000,240,x or -5.5); F.place(f,3,5000+(frontGap or 20)+4.4,frontKmh or 240,frontX or 0)
  for i=2,3 do f.cars[i].yawRate=0; f.cars[i].brake=0; f.cars[i].gas=1 end
  e.states[2].nextPerception=0
  return e,f
 end
 local function run()
  local e,f=scene()
  F.tick(e,f,0.1,true)
  local s,cmd=e.states[2],e.commands[2]
  assert(count(e,'retour a la ligne: Driver_2 ramenee vers sa trajectoire avant le freinage (a 5.5 m')==1,'line return started')
  assert(find(e,', Driver_3 devant a 20 m)'),'leader named: '..tostring(find(e,'retour a la ligne:')))
  assert(cmd.lineStrict==true and cmd.offset<0 and cmd.offset>-5.5/6,'strict offset from where it is, towards the line')
  local o1,m0=cmd.offset,s.lineM
  F.tick(e,f,1,true)
  assert(cmd.lineStrict==true and math.abs(s.lineM-m0-2.5)<0.05,'ramped at 2.5 m/s: '..tostring(m0)..' -> '..tostring(s.lineM))
  assert(s.lineChecked and not find(e,'sans effet'),'following car: checked, kept')
  assert(math.abs(cmd.offset)<math.abs(o1),'closer to the line')
  F.tick(e,f,1.5,true)
  assert(cmd.lineStrict==true and cmd.offset==0 and s.lineM==0,'on the line, held at zero until braking')
  f.cars[2].brake=0.9; F.tick(e,f,0.1,true)
  assert(not cmd.lineStrict and find(e,'retour a la ligne fini: Driver_2 a ') and find(e,'(freinage, '),'ended at braking')
  assert(e.stats.lineReturn==1,'one episode')
  -- Pas de retour : écart faible, vraie attaque (arrive à la hauteur avant le freinage), voiture proche, freinage loin
  -- ou trop près, hors course.
  local function none(why,...)
   local e2,f2=scene(...); F.tick(e2,f2,0.5,true)
   assert(count(e2,'retour a la ligne: Driver_2')==0 and not e2.commands[2].lineStrict,why)
  end
  none('small gap',nil,-2.5)
  none('real attack',nil,-5.5,20,205)
  none('car close',nil,-5.5,6)
  -- Voiture juste derrière (8,5 m), de l'autre côté de la trajectoire (8 m de côté, hors des côtés occupés) : le retour
  -- vers la trajectoire la rapprocherait d'elle.
  none('car close behind',nil,-5.5,-12.9,240,2.5)
  none('qualifying','Q')
  lead=3.5; none('braking point too far')
  lead=0.8; none('braking point too close')
  lead=2.5
  -- Une voiture qui arrive à côté pendant le retour : fin aussitôt.
  -- Sans effet (la voiture reste à 5,5 m : trajectoire d'AC elle-même à cet endroit) : arrêté après 1 s, point de
  -- freinage oublié pour la course ; une autre voiture au même endroit : rien ; nouvelle course : de nouveau permis.
  assert(K.lineCheck==1 and K.lineGainMin==1,'no-effect constants')
  stuck=true
  e,f=scene(); F.tick(e,f,0.9,true); assert(e.commands[2].lineStrict,'started, not yet checked')
  F.tick(e,f,0.2,true)
  assert(not e.commands[2].lineStrict and find(e,'(sans effet, 1.0 s)') and count(e,'retour a la ligne oublie pour la course au point de freinage de ')==1,'no effect: stopped, point dropped')
  -- Voiture 3 à l'endroit où le retour de la voiture 2 a commencé (même point de freinage), voiture 2 loin devant.
  F.place(f,2,9000,240,0); F.place(f,3,5005,240,-5.5); f.cars[3].brake=0; e.states[3].nextPerception=0; e.states[2].nextPerception=0
  F.tick(e,f,0.3,true)
  assert(count(e,'retour a la ligne: Driver_3')==0,'other car at the dropped braking point: nothing')
  e.startedAt=-500; F.place(f,2,5000,240,-5.5); F.place(f,3,7000,240,0); e.states[2].lineCool=0; F.tick(e,f,0.3,true)
  assert(e.commands[2].lineStrict,'new race: allowed again')
  stuck=false
  e,f=scene(); F.tick(e,f,0.3,true); assert(e.commands[2].lineStrict,'started')
  F.place(f,3,f.cars[2].z+2,240,0); e.states[2].nextPerception=0; F.tick(e,f,0.1,true)
  assert(not e.commands[2].lineStrict and find(e,'retour a la ligne fini: Driver_2'),'car alongside: ended')
 end
 local ok,err=pcall(run)
 FirstLap.nextPoint=np; Snapshot.lineLat=ll
 assert(ok,err)
 local src=source('src/applier.lua')
 assert(src:find("local strict=offset~=0 and g.overrideAwareness or cmd.gridStrict==true or cmd.lineStrict==true",1,true),'strict write, even at zero')
 assert(src:find("s.stop or s.parked or cmd.lineStrict==true or cmd.active and (",1,true),'strict zero keeps the car driven')
 assert(J.english('retour a la ligne: Driver_2 ramenee vers sa trajectoire avant le freinage (a 5.5 m, freinage dans 167 m, 240 km/h, Driver_3 devant a 20 m)')=='line return: Driver_2 brought back towards its racing line before braking (5.5 m off, braking in 167 m, 240 km/h, Driver_3 ahead at 20 m)','English start')
 assert(J.english('retour a la ligne fini: Driver_2 a 0.3 m de sa trajectoire (freinage, 2.6 s)')=='line return over: Driver_2 0.3 m from its racing line (braking, 2.6 s)','English end')
end
-- 2.1.0 (décision du pilote du 16 décembre ; Laguna Seca : Kadokawa « defense au freinage » pendant que Barth lui cédait,
-- les deux restés côte à côte, Barth poussé à 6,5 m puis tête-à-queue) : pas de défense contre une voiture qui cède,
-- épisode levé dès qu'elle cède, dans les deux ordres des voitures.
tests.LOCK_DUEL_DEFEND_NOT_VS_YIELDER_210=function()
 local D=require('src/director')
 local e=F.scene('C',3); local now=500
 for _,pair in ipairs({{2,3},{3,2}}) do
  local d,y=pair[1],pair[2]
  local sd,sy=e.states[d],e.states[y]
  sy.cornerGiveTo=0; sy.cornerGaveTo=0; sy.cornerGiveUntil=0
  assert(not D.cedesTo(e,y,d,now),'not ceding')
  sd.duelDefUntil=now+0.3; sd.duelDefVs=y; D.duelDefLift(e,sd,e.frame.cars[d],d,now)
  assert(sd.duelDefUntil==now+0.3,'defence kept while the other does not cede')
  sy.cornerGiveTo=d
  assert(D.cedesTo(e,y,d,now),'ceding now')
  D.duelDefLift(e,sd,e.frame.cars[d],d,now)
  assert(sd.duelDefUntil==now,'defence lifted')
  assert(count(e,'defense au freinage levee: Driver_'..d..', Driver_'..y..' lui cede')==1,'lift logged')
  sy.cornerGiveTo=0; sy.cornerGaveTo=d; sy.cornerGiveUntil=now+2
  assert(D.cedesTo(e,y,d,now+1) and not D.cedesTo(e,y,d,now+3),'ceding hold counted until it ends')
 end
 local src=source('src/director.lua')
 assert(src:find("and not M.isMate(e,i,r.index) and not M.cedesTo(e,r.index,i,now) and",1,true),'no new defence against a car ceding to it')
 assert(src:find(" M.duelDefLift(e,s,a,i,now)\n if now<(s.duelDefUntil or 0) then caution=",1,true),'running defence lifted before the caution')
 assert(J.english('defense au freinage levee: Driver_2, Driver_3 lui cede')=='braking defence lifted: Driver_2, Driver_3 gives way to it','English')
end
-- 2.1.0 (décision du pilote du 16 décembre ; Laguna Seca : Burmeister à -0,35 six secondes après un évitement, contact
-- et tête-à-queue, sans savoir pourquoi) : règle qui a tenu le décalage notée et dite au tête-à-queue et aux contacts.
tests.LOCK_OFFSET_WHY_LOGGED_210=function()
 local D=require('src/director')
 local e,f=F.scene('C',3); local s=e.states[2]; local now=200
 s.offsetWhy='cote occupe'; s.offsetWhyAt=now-0.4
 local why,ago=D.offsetNote(s,now)
 assert(why=='cote occupe' and math.abs(ago-0.4)<1e-9,'recent hold reported')
 why,ago=D.offsetNote(s,now+K.offsetWhyKeep+1)
 assert(why=='rampe ordinaire' and ago==nil,'old hold: ordinary ramp')
 -- Côté occupé : le décalage est figé et la raison notée.
 s.offset=-0.35; s.filtered=-0.35; s.velocity=0; s.blocked=0; s.holdWhy=nil
 local row={left=false,right=true,count=0,neighbors={}}
 local out=D.lateral(s,0.2,row,f.cars[2],e.run,e.runtimeG,1/60,now)
 assert(out==-0.35 and s.holdWhy=='cote occupe','blocked side: held and noted')
 local src=source('src/engine.lua')
 assert(src:find("'tete-a-queue, decalage: %s %+.2f (%s, il y a %.1f s)'",1,true) and src:find("M.contactOffsets(e,frame,i,j,now)",1,true),'spin and contact lines')
 assert(J.english('tete-a-queue, decalage: Driver_2 -0.35 (cote occupe, il y a 0.4 s)')=='spin, offset: Driver_2 -0.35 (side occupied, 0.4 s ago)' or J.english('tete-a-queue, decalage: Driver_2 -0.35 (cote occupe, il y a 0.4 s)'):find('^spin, offset: Driver_2 %-0.35 %(.+, 0.4 s ago%)$'),'English spin: '..J.english('tete-a-queue, decalage: Driver_2 -0.35 (cote occupe, il y a 0.4 s)'))
 assert(J.english('tete-a-queue, decalage: Driver_2 -0.35 (rampe ordinaire)')=='spin, offset: Driver_2 -0.35 (ordinary ramp)','English spin, no hold')
 assert(J.english('contact, decalages: Driver_2 -0.35 (cote occupe) ; Driver_3 +0.00 (rampe ordinaire)'):find('^contact, offsets: Driver_2 %-0.35 %(.+%) ; Driver_3 %+0.00 %(ordinary ramp%)$'),'English contact')
end
return tests
