-- 2.0.6 t (passe 17, relecture du tour 12 (Y, Z) et décisions du pilote du 25 novembre, questionnaires) : voiture de
-- sécurité seulement pour des voitures arrêtées sur la trajectoire ; aspiration du lancement aussi au premier départ de
-- la session (carte des lignes droites vide) ; début de session (sorties étalées, répartition) sans l'onglet Général ;
-- attaque à moitié jugée sur la largeur ; règle de l'intérieur jamais vers la cible ; refus d'évitement dit une fois par
-- voiture ; double jaune jugé du côté de la voiture. Chargé par tests/extended.lua. Noms LOCK_*_206 (tests/LOCKS.md).
-- 2.0.6 (passe 32, décision du pilote du 30 novembre : premier tour attentif coupé par défaut) : scènes réglées par le
-- préréglage Course : premier tour attentif coché exprès (firstLapCare=true), comme avec l'ancien défaut ; assertions
-- inchangées.
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local J=require('src/journal')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end

-- ---------------------------------------------------------------------------------------------------------------
-- (1) Course loin du départ (comme tests/review206b.lua) : joueur à -6000 m, voiture 2 à -4000 m, les autres devant à
-- 150 km/h ; voiture de sécurité (voiture 7) garée à son stand, escalade en service.
local function race(n,mode,setup)
 local e,f=F.scene('C',n or 4); local p=e.profiles.C
 p.neutralization=mode or 'vsc'; p.redFlagEnabled=false
 if setup then setup(e,f,p) end
 E.changed(e); e.startedAt=-1000
 F.place(f,1,-6000,150); F.place(f,2,-4000,150)
 for i=3,f.count do F.place(f,i,1000*(i-2),150) end
 F.tick(e,f,1)
 return e,f,e.incidents
end
local function stop(f,i,z,x) local a=F.place(f,i,z,0,x); a.engineLife=0; return a end -- moteur cassé : aucun essai de redémarrage
local function watch(e,f,seconds) for _=1,math.floor(seconds*60+0.5) do F.tick(e,f,1/60) end end
local function scRace(mode)
 local e,f,t=race(7,mode,function(e,f,p) p.safetyCarEscalation=true; e.g.safetyCarModel='sc_car'; f.cars[7].id='sc_car' end)
 F.place(f,7,9000,0); f.cars[7].pit=true; f.cars[7].inPitBox=true; F.tick(e,f,1/60)
 assert(t.safety==7,'scene: safety car on the grid')
 return e,f,t
end

-- LOCK (décision du pilote du 25 novembre) : trois voitures arrêtées à 3,5 m de la trajectoire, hors de la grâce de
-- redémarrage (moteur cassé) : VSC ou FCY au délai réglé, jamais la voiture de sécurité pendant 60 s (avant : voiture de
-- sécurité au délai réglé) ; immobilisation longue sous VSC : voiture de sécurité, comme avant ; règles de base : rien ;
-- deux sur la trajectoire et une hors d'elle : VSC ; trois sur la trajectoire : voiture de sécurité.
tests.LOCK_SC_ON_LINE_ONLY_206=function()
 for _,mode in ipairs({'vsc','fcy'}) do
  local e,f,t=scRace(mode); local major=e.run.majorIncidentTime
  stop(f,3,1000,3.5); stop(f,4,2000,-3.5); stop(f,5,3000,3.5)
  watch(e,f,major+1)
  assert(t.neutral and t.neutralMode==mode and not t.escalated,mode..': three cars off the line: '..mode..' at the set delay ('..tostring(t.neutralMode)..')')
  watch(e,f,(K.scEscalateTime or 60)-2)
  assert(t.neutralMode==mode and not t.escalated and t.safetyPhase~='call',mode..': off the line: no safety car within 60 s ('..string.format('%.1f',t.cars[3].still)..' s)')
  assert(count(e,'neutralisation: sc')==0,mode..': no escalation line')
  watch(e,f,2)
  assert(t.neutralMode=='sc' and t.escalated,mode..': long stop under '..mode..': safety car as before')
  assert(count(e,'neutralisation: sc (escalade apres '..mode..', 3 voiture(s) immobilisee(s) en piste')==1,mode..': escalation line with the stopped cars')
 end
 -- Règles de base (jaune local) : trois voitures hors de la trajectoire, jamais la voiture de sécurité.
 local e,f,t=scRace('local')
 stop(f,3,1000,3.5); stop(f,4,2000,-3.5); stop(f,5,3000,3.5)
 watch(e,f,90)
 assert(not t.neutral and not t.escalated,'base rules: three cars off the line: no safety car')
 -- Deux sur la trajectoire, une hors d'elle : VSC, pas de voiture de sécurité.
 e,f,t=scRace(); local major=e.run.majorIncidentTime
 stop(f,3,1000,0); stop(f,4,2000,0.5); stop(f,5,3000,3.5)
 watch(e,f,major+(K.scEscalateTime or 60)-2)
 assert(t.neutral and t.neutralMode=='vsc' and not t.escalated,'two on the line, one off: VSC, no safety car')
 -- Trois sur la trajectoire : voiture de sécurité au délai réglé (depuis la VSC et depuis les règles de base).
 for _,mode in ipairs({'vsc','local'}) do
  e,f,t=scRace(mode)
  stop(f,3,1000,0); stop(f,4,2000,0.5); stop(f,5,3000,-1)
  watch(e,f,e.run.majorIncidentTime+1)
  assert(t.neutral and t.neutralMode=='sc' and t.escalated,mode..': three cars on the line: safety car')
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- (2) Départ arrêté réel (relecture du tour 12, Y) : n IA en file, 12 m d'écart, préréglage Course, premier tour attentif,
-- attente 2 s ; feu vert, puis toutes de 0 à 250 km/h (8 m/s²) en ligne droite pendant 12 s ; carte des lignes droites
-- laissée au moteur (vide au feu vert : réapprise à chaque session). ahead : prochain point de freinage connu ahead m
-- devant la tête (nil : aucun) ; prefill : carte apprise avant le feu vert, prefill m de ligne droite devant partout. Rend
-- le temps d'aspiration relevée (cumul des IA, s), celui compté au lancement, et l'état de la voiture 5.
local function standing(ahead,prefill,n)
 n=n or 9
 local e,f=F.scene('C',n); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true
 local p=e.profiles.C; p.firstLapCare=true; p.startDelay=2; p.startRelax=25; p.personalLineJitter=0
 E.changed(e); E.configure(e)
 f.started=false
 F.place(f,1,-3000,0)
 for i=2,n do F.place(f,i,-(i-2)*12,0,0); f.cars[i].leftWidth=7.5; f.cars[i].rightWidth=7.5 end
 local function fill() local m=e.aero; local r=math.floor(prefill*m.bins/f.length+0.5); for b=1,m.bins do m.seen[b]=K.towMapSeen; m.st[b]=1; m.run[b]=r end; m.at=e.time+K.towMapPeriod-0.1 end
 if prefill then fill() end
 F.tick(e,f,2)
 f.started=true
 local t,z0,v=0,0,0
 for _=1,60*12 do
  t=t+1/60
  if t>2 then v=math.min(250/3.6,v+8/60) end
  z0=z0+v/60
  for i=2,n do F.place(f,i,z0-(i-2)*12,v*3.6,0); e.states[i].nextPerception=0 end
  if ahead then e.fl.count=1; e.fl.points[1]=((z0+ahead)/f.length)%1 else e.fl.count=0 end
  if prefill then fill() end
  F.tick(e,f,1/60)
 end
 return e.stats.towBoost or 0,e.stats.towLaunch or 0,e.states[5],e
end
-- Départ lancé par l'app (réglage raceStart, tests/review204a.lua) : n IA en deux files sur la grille, tour de formation
-- à 100 km/h jusqu'au drapeau vert de l'app, puis de 100 à 250 km/h (8 m/s²) pendant 8 s dans les files. clear : carte
-- vidée pendant l'appel du départ lancé (tour de formation qui n'a rien appris) ; ahead comme plus haut.
local function rolling(ahead,clear,n)
 n=n or 9
 local e,f=F.scene('C',n); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true
 local p=e.profiles.C; p.raceStart='rolling'; p.startRealism=false; p.firstLapCare=true; p.startDelay=2; p.startRelax=25; p.personalLineJitter=0
 f.length=5000; e.g.offsetSign=1; e.g.sideSign=1
 local function slotZ(k) return -(K.gridFirst+(k-1)*K.gridPitch) end
 for i=1,n do f.cars[i].position=i; F.place(f,i,slotZ(i),0); f.cars[i].leftWidth=7.5; f.cars[i].rightWidth=7.5 end
 E.changed(e); e.gridCaps=true; F.tick(e,f,1/60)
 f.started=false; F.tick(e,f,1/60)
 f.started=true; F.tick(e,f,1/60)
 local t=e.incidents
 assert(t.formationKind=='rolling','scene: rolling start chosen')
 local function move(kmh)
  for i=1,f.count do
   local a=f.cars[i]
   if not a.pit then
    a.kmh=kmh; a.speed=kmh/3.6; a.z=a.z+a.speed/60; a.spline=(a.z/f.length)%1
    if t.rollCall and i~=1 then a.x=i%2==1 and 0.1 or 5.5 end
   end
  end
 end
 local called,green=false,false
 for _=1,60*460 do
  move(100)
  if clear and called then local m=e.aero; for b=1,m.bins do m.seen[b]=0; m.st[b]=0; m.run[b]=0; m.len[b]=0 end; m.at=-math.huge end
  F.tick(e,f,1/60)
  called=called or t.rollCall
  if called and not t.neutral then green=true; break end
 end
 assert(green and e.launchAt==e.time,'scene: green flag given by the app')
 local kmh=100; local lead=f.cars[2]
 for _=1,60*8 do
  kmh=math.min(250,kmh+8*3.6/60); move(kmh)
  for i=2,n do e.states[i].nextPerception=0 end
  if ahead then e.fl.count=1; e.fl.points[1]=((lead.z+ahead)/f.length)%1 else e.fl.count=0 end
  F.tick(e,f,1/60)
 end
 return e.stats.towBoost or 0,e.stats.towLaunch or 0,e
end

-- LOCK (décision du pilote du 25 novembre, « dans l'aspiration du lancement au premier freinage ») : au premier départ
-- arrêté de la session (carte vide), point de freinage connu loin devant : aspiration relevée au lancement (avant :
-- jamais, la carte vide ne disait rien) ; aucun point connu, ou point à moins de K.towBoostEndAhead m : rien ; carte apprise
-- avant le feu vert (relance) qui dit la ligne droite trop courte : elle décide, aucun coup de pouce malgré le point loin.
-- Départ lancé : carte apprise pendant le tour de formation : coup de pouce, comme avant ; tour de formation qui n'a rien
-- appris (carte vide au vert) : le point de freinage décide (coup de pouce s'il est loin, rien sans point).
tests.LOCK_START_TOW_FRESH_206=function()
 local boost,launch,s=standing(900)
 assert(not s.startBraked and not s.startAhead,'scene: launch not ended')
 assert(boost>3 and math.abs(launch-boost)<1e-6,'standing start, empty map, braking point 900 m ahead: boost at the launch ('..string.format('%.2f / %.2f',boost,launch)..' s)')
 -- Compteur du résumé de la minute (point 8 de la passe 17) et sa règle anglaise.
 local _,_,_,e=standing(900)
 local line=J.summary(e)
 assert(line:find(string.format(' | aspiration relevee au lancement %.1f s (cumul des IA)',launch),1,true),'minute summary: launch boost counted ('..line:sub(-300)..')')
 local en=J.english(line)
 assert(en and en:find('slipstream boost at the launch',1,true) and en:find('(all AI summed)',1,true) and not en:find('aspiration',1,true),'minute summary in English: '..tostring(en and en:sub(-300)))
 boost=standing(nil); assert(boost==0,'no braking point known: no boost ('..boost..')')
 boost=standing(40); assert(boost==0,'braking point under 150 m ahead of every car: no boost ('..boost..')')
 -- 2.0.8 (essai du 5 décembre au soir, décision du pilote) : la carte des lignes droites ne décide plus ; le point de
 -- freinage connu, toujours (la carte se morcelait sur les longues lignes droites, src/director.lua).
 boost=standing(900,100); assert(boost>3,'map learnt before the green (100 m of straight), braking point 900 m ahead: the braking point decides, boost ('..boost..')')
 boost=standing(40,600); assert(boost==0,'map learnt before the green (600 m of straight), braking point 40 m ahead: no boost ('..boost..')')
 boost=standing(nil,600); assert(boost==0,'map learnt before the green (600 m of straight), no braking point known: no boost ('..boost..')')
 boost=standing(900,600); assert(boost>3,'map learnt before the green (600 m of straight): boost as before ('..boost..')')
 local b1,l1=rolling(900); assert(b1>1 and math.abs(l1-b1)<1e-6,'rolling start, map learnt on the formation lap: boost ('..string.format('%.2f / %.2f',b1,l1)..')')
 local b2,l2=rolling(900,true); assert(b2>1 and math.abs(l2-b2)<1e-6,'rolling start, empty map at the green, point far: boost ('..string.format('%.2f / %.2f',b2,l2)..')')
 local b3=rolling(nil,true); assert(b3==0,'rolling start, empty map, no point: no boost ('..b3..')')
end

-- ---------------------------------------------------------------------------------------------------------------
-- (5) Règle de l'intérieur (relecture du tour 12, Y 3) : attaque de la voiture 2 (210 km/h) sur la voiture 3 (200 km/h)
-- en course, côté de dépassement « auto », virage à 120 m (sens turn) avec 6 m de chaque côté (comme
-- tests/review206c.lua) ; x : écart de la cible à la trajectoire (m, repère de la scène). Rend le côté visé.
local function attack(sign,turn,x)
 local Snapshot=require('src/snapshot')
 local savedT,savedS=Snapshot.turnInfo,Snapshot.sidesAhead
 local e,f=F.scene('C',3); e.startedAt=-100; e.g.offsetSign=sign; e.g.sideSign=sign
 local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0
 p.overtakeSide='auto'
 E.changed(e)
 for i=1,f.count do f.cars[i].sideDot=sign; f.cars[i].leftWidth=6; f.cars[i].rightWidth=6 end
 Snapshot.turnInfo=function() return turn,120,1.0 end
 Snapshot.sidesAhead=function() return 6,6 end
 local s=e.states[2]; local side
 local ok,err=pcall(function()
  local z=2000; local gap=15
  for _=1,600 do
   z=z+210/3.6/60; gap=gap-10/3.6/60
   F.place(f,2,z,210,0); F.place(f,3,z+gap+4.4,200,x); F.place(f,1,-4000,100)
   s.nextPerception=0; F.tick(e,f,1/60)
   if s.target==3 and s.targetSide~=0 and (s.state=='OVT_ARM' or s.state=='OVT_IN' or s.state=='OVT_HOLD') then side=s.targetSide; break end
  end
 end)
 Snapshot.turnInfo=savedT; Snapshot.sidesAhead=savedS
 assert(ok,err)
 return side,s
end
-- LOCK (défaut contre la décision du 25 novembre : « l'intérieur, pas vers la cible ») : cible penchée de 0,5 ou 0,8 m vers
-- l'intérieur du virage : côté de la règle d'avant, jamais l'intérieur (avant : l'intérieur, vers elle) ; penchée vers
-- l'extérieur : l'intérieur ; presque sur la ligne (0,1 m) : l'intérieur (LOCK_PASS_INSIDE_206). Deux sens de virage, deux
-- repères. Intérieur dans le repère du pilotage : -1 pour turn>0 (comme src/director.lua insideSide) ; écart de la scène
-- vers l'intérieur : x*inside>0.
tests.LOCK_PASS_INSIDE_LEAN_206=function()
 for _,sign in ipairs({1,-1}) do
  for _,turn in ipairs({1,-1}) do
   local inside=turn>0 and -1 or 1
   for _,lean in ipairs({0.5,0.8}) do
    local x=inside*lean
    local on,s=attack(sign,turn,x)
    local was=K.insideEnabled; K.insideEnabled=false
    local ok,off=pcall(attack,sign,turn,x)
    K.insideEnabled=was; assert(ok,off)
    assert(on and on==off and on~=inside and not s.insideUsed,string.format('sign %d turn %d: target %.1f m towards the inside: side as before (%s, rule off %s, inside %d)',sign,turn,lean,tostring(on),tostring(off),inside))
    on,s=attack(sign,turn,-x)
    assert(on==inside and s.insideUsed,string.format('sign %d turn %d: target %.1f m towards the outside: inside (%s)',sign,turn,lean,tostring(on)))
   end
   local on,s=attack(sign,turn,0.1)
   assert(on==inside and s.insideUsed,string.format('sign %d turn %d: target almost on the line: inside (%s)',sign,turn,tostring(on)))
  end
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- (6) Refus d'évitement du premier tour (relecture du tour 12, Y 4) : mode attentif armé en pleine course (comme
-- tests/review206a.lua) ; deux voitures glissent à l'allure du peloton (110 km/h, sans incident) devant la voiture 2,
-- chacune son tour dans sa voie (l'autre écartée de 5 m) : A, B, puis A, B, à des vitesses un peu différentes (textes
-- différents : le journal ne fusionne pas les lignes).
tests.LOCK_FL_AVOID_ONCE_206=function()
 local FirstLap=require('src/firstlap')
 local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true; E.changed(e); F.tick(e,f,1/60)
 assert(FirstLap.arm(e,f,e.time,'relance'),'scene: careful first lap armed')
 local function slide(inLane,kmh)
  F.place(f,1,-3000,150); F.place(f,2,0,150)
  F.place(f,3,60,kmh,inLane==3 and 0 or 5); F.place(f,4,70,kmh,inLane==4 and 0 or -5)
  f.cars[3].slip=inLane==3 and 60 or 0; f.cars[4].slip=inLane==4 and 60 or 0
  e.states[2].nextPerception=0; F.tick(e,f,0.7)
  assert(not e.incidents.cars[3].incident and not e.incidents.cars[4].incident,'scene: slides at pack speed are no incident')
 end
 slide(3,110); slide(4,110); slide(3,112); slide(4,112)
 local a,b=count(e,'premier tour: evitement refuse, Driver_3'),count(e,'premier tour: evitement refuse, Driver_4')
 assert(a==1 and b==1,'one line per refused car for the whole careful lap (A, B, A, B: '..a..' and '..b..')')
 assert(count(e,'premier tour: evitement refuse, Driver_3 (110 km/h) devant Driver_2')==1,'cars named')
end

-- ---------------------------------------------------------------------------------------------------------------
-- (3) Début de session sans l'onglet Général (choix du pilote du 25 novembre, demande d'un joueur) : 11 IA à leur
-- emplacement (voitures 2 à 12), une IA en piste (voiture 13, niveau 0,9 et agressivité 0,4 de Content Manager), session
-- qui commence (comme tests/extended.lua PIT_EXIT_SPREAD) ; onglet Général décoché, variation lente coupée.
local function boxed(profile,spread)
 local e,f=F.scene(profile,13); E.select(e,profile)
 local p=e.profiles[profile]; p.section_general=false; p.paceDriftPct=0
 if spread then p.pitExitSpread=spread end
 E.changed(e)
 f.session=1; f.time=5
 for i=2,12 do local a=f.cars[i]; a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0 end
 for i=1,f.count do f.cars[i].aiLevel=0.9; f.cars[i].aiAggression=0.4 end
 F.place(f,13,3000,150)
 F.tick(e,f,0.1)
 return e,f
end
-- LOCK (choix du pilote du 25 novembre) : onglet Général décoché : niveau et agressivité de Content Manager (natifs) ;
-- essais et qualifications : sorties des stands étalées au réglage (12 s), chacune son tour (avant : aucune, départ laissé
-- au jeu) ; journée circuit : répartition sur tout le circuit (réglage par défaut, un quart aux stands).
tests.LOCK_START_GROUP_WITHOUT_GENERAL_206=function()
 for _,profile in ipairs({'Q','P'}) do
  local e=boxed(profile,12)
  assert(not e.run.section_general and e.run.pitExitSpread==12 and e.run.spawnMode=='pits',profile..': session start kept with General off ('..tostring(e.run.pitExitSpread)..', '..tostring(e.run.spawnMode)..')')
  local x=e.traffic.exits
  assert(x.count==11,profile..': staggered pit exits for the 11 AI in their box ('..x.count..')')
  local waits=0; for i=2,12 do if e.commands[i].startDelay>0 then waits=waits+1 end end
  assert(waits>=9,profile..': each one waits its turn ('..waits..')')
  local cmd=e.commands[13]
  assert(math.abs(cmd.level-0.9)<0.002 and math.abs(cmd.aggression-0.4)<0.002,profile..': native level and aggression kept ('..cmd.level..', '..cmd.aggression..')')
  assert(e.run.paceSpreadPct==0 and e.run.aggrSpreadPct==0,profile..': no spread between drivers')
 end
 local j=boxed('J')
 assert(j.run.spawnMode=='track' and j.traffic.exits.mode=='track' and j.traffic.exits.count==8 and j.traffic.exits.kept==3,'track day: spread on the whole track with General off ('..tostring(j.traffic.exits.mode)..', '..j.traffic.exits.count..')')
end

-- ---------------------------------------------------------------------------------------------------------------
-- (7) Double jaune « juste au-delà du bord » (relecture du tour 12, Z 2) : piste dissymétrique (1 m d'un côté de la
-- trajectoire, 11 m de l'autre), voiture arrêtée hors piste à x m de la trajectoire (règles de base, 4 s). Rend le double.
local function edgeYellow(sign,x,narrowRight)
 local e,f,t=race(4,'local'); e.g.offsetSign=sign
 local a=stop(f,3,1000,x); a.offtrack=true
 if narrowRight then a.leftWidth=11; a.rightWidth=1 else a.leftWidth=1; a.rightWidth=11 end
 watch(e,f,4)
 assert(t.cars[3].incident,'scene: incident ('..x..')')
 return t.cars[3].double==true
end
-- LOCK (défaut contre la décision du 25 novembre, « double juste au-delà du bord ») : mesuré sur la demi-largeur du côté
-- de la voiture (repère du SDK, comme src/grid.lua : écart*offsetSign>0 -> largeur droite) : 7 m au-delà du bord étroit :
-- jaune simple (avant : double, comparé au côté large) ; 1 m au-delà du bord étroit : double ; du côté large, 1 m au-delà
-- du bord : double ; sens latéral inconnu : côté le plus large, comme avant. Deux sens latéraux, deux dissymétries.
tests.LOCK_DOUBLE_OWN_SIDE_206=function()
 for _,sign in ipairs({1,-1}) do
  for _,narrowRight in ipairs({false,true}) do
   -- Côté étroit, dans le repère de la scène : x*sign>0 côté droit.
   local narrow=(narrowRight and 1 or -1)*sign
   local label=string.format('sign %d, narrow %s',sign,narrowRight and 'right' or 'left')
   assert(not edgeYellow(sign,narrow*8,narrowRight),label..': 7 m beyond the narrow edge: single yellow')
   assert(edgeYellow(sign,narrow*2,narrowRight),label..': 1 m beyond the narrow edge: double yellow')
   assert(edgeYellow(sign,-narrow*12,narrowRight),label..': 1 m beyond the wide edge: double yellow')
  end
 end
 assert(edgeYellow(0,-8,false),'lateral direction unknown: widest side as before (double)')
end

return tests
