-- 2.2.0, relecture adversariale du 22 décembre 2026 (mandat d'absence du pilote : dette technique et défauts). Chaque test
-- rejoue le défaut prouvé par le relecteur. Chargé par tests/extended.lua. Noms LOCK_*_220S (tests/LOCKS.md) ; les puces
-- des panneaux et « Tout rendre à AC » sont dans tests/integration_cases.lua.
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local PF=require('src/presetfile')
local K=C.K
local tests={}
local function fresh()
 local g=C.validateGlobals(C.globalDefaults); local pr={}
 for _,p in ipairs(C.profiles) do pr[p]=C.validate(p,C.defaults(p)) end
 C.migrate(g,pr,{}); return g,pr
end
local function session(g,pr,profile) C.applyBuiltin(g,pr,C.sessionPreset(g,profile,'test',5700),profile,true,{},'test',5700) end

-- Règlement GT ou endurance choisi avant la course : le préréglage de la session, appliqué tout seul, remettait le départ arrêté.
tests.LOCK_ROLLING_RULES_SURVIVE_SESSION_220S=function()
 for _,rules in ipairs({'GT','GT_Endurance','LeMans','WEC'}) do
  local g,pr=fresh(); if C.rulePresets[rules] then
   assert(C.applyRules(rules,pr)); assert(pr.C.raceStart=='rolling',rules..': rolling start set')
   session(g,pr,'P'); session(g,pr,'Q'); session(g,pr,'C')
   assert(pr.C.sport==rules or pr.C.sport~='',rules..': rule set kept'); assert(pr.C.raceStart=='rolling',rules..': rolling start kept when the race loads, '..pr.C.raceStart)
  end
 end
 -- Règles de base ou F1 : le préréglage de la session garde son départ arrêté, comme avant.
 for _,rules in ipairs({'base','F1'}) do local g,pr=fresh(); C.applyRules(rules,pr); pr.C.raceStart='rolling'; session(g,pr,'C'); assert(pr.C.raceStart=='standing',rules..': as before') end
end
-- Règlement quitté depuis un autre profil (tuile Qualifications) : le départ lancé restait, une F1 partait lancée ensuite.
tests.LOCK_ROLLING_LEFT_WITH_RULES_220S=function()
 local g,pr=fresh(); C.applyRules('GT_Endurance',pr); assert(pr.C.raceStart=='rolling')
 C.applyBuiltin(g,pr,'Qualifications','Q',false,{},'test',5700); assert(pr.C.sport=='','back to the basic rules'); assert(pr.C.raceStart=='standing','rolling start left with its rule set')
 C.applyRules('F1',pr); assert(pr.C.raceStart=='standing','F1 from the grid')
 -- Choix du joueur sous des règles sans départ lancé : jamais touché par un changement d'un autre profil.
 g,pr=fresh(); C.applyRules('F1',pr); pr.C.raceStart='formation'; C.applyBuiltin(g,pr,'Qualifications','Q',false,{},'test',5700); assert(pr.C.raceStart=='formation','player choice kept')
end
-- Profils importés d'un fichier : effacés à la première image de la séance suivante, après « Importé… ».
tests.LOCK_IMPORTED_PROFILE_KEPT_220S=function()
 local ga,pa=fresh(); C.preset('Course','C',pa.C); pa.C.levelPct=104; pa.C.aggressionPct=60; pa.C.mistakesEnabled=false; C.preset('Essais','P',pa.P)
 local text=PF.build(pa,ga,{})
 local g,pr=fresh(); local staged=assert(PF.prepare(assert(PF.parse(text)),g)); PF.apply(staged,pr,g,{},function() return true end)
 assert(pr.C.levelPct==104 and C.mark(g,'C')==C.personalMark,'race profile imported, kept as personal')
 assert(C.sessionPreset(g,'C','test',5700)==nil,'the session preset no longer replaces it')
 assert(C.mark(g,'P')~=C.personalMark and C.sessionPreset(g,'P','test',5700)=='Essais','a profile equal to its built-in preset still follows the session')
 -- Relecture du lot : profil jamais réglé chez l'auteur du fichier (aucun onglet) : le préréglage de la séance s'applique toujours.
 assert(C.mark(g,'J')~=C.personalMark and C.sessionPreset(g,'J','test',5700)=='Circuit','a profile never used by the author stays with the session preset')
end
-- Journée circuit réglée sur un circuit, importée pour un autre : le préréglage du circuit s'applique toujours ; départ
-- de la course choisi par l'auteur du fichier gardé.
tests.LOCK_IMPORT_TRACK_DAY_AND_START_220S=function()
 for _,name in ipairs({'Circuit','Nordschleife'}) do
  local ga,pa=fresh(); C.preset(name,'J',pa.J,'test',5700); C.preset('Course','C',pa.C); pa.C.raceStart='formation'; local text=PF.build(pa,ga,{})
  local g,pr=fresh(); PF.apply(assert(PF.prepare(assert(PF.parse(text)),g)),pr,g,{},function() return true end)
  assert(C.mark(g,'J')~=C.personalMark and C.sessionPreset(g,'J','ks_nordschleife',20832)=='Nordschleife' and C.sessionPreset(g,'J','test',5700)=='Circuit',name..': the track still decides')
  assert(pr.C.raceStart=='formation' and C.mark(g,'C')~=C.personalMark and C.retouches(g,'C').raceStart,name..': race start of the file kept as a choice')
 end
end
-- Profil jamais touché par l'auteur du fichier : il effaçait celui du joueur (app inactive en journée circuit).
tests.LOCK_IMPORT_KEEPS_MY_PROFILE_220S=function()
 local ga,pa=fresh(); C.preset('Course','C',pa.C); local text=PF.build(pa,ga,{})
 local g,pr=fresh(); C.preset('Circuit','J',pr.J,'test',5700); pr.J.levelPct=97; C.setMark(g,'J',C.personalMark)
 PF.apply(assert(PF.prepare(assert(PF.parse(text)),g)),pr,g,{},function() return true end)
 assert(pr.J.levelPct==97 and C.anySection(pr.J) and C.mark(g,'J')==C.personalMark,'my track day profile kept, level '..pr.J.levelPct)
 -- Préréglage importé reconnu à la place d'un autre choisi avant : sa marque suit.
 ga,pa=fresh(); C.preset('Circuit','J',pa.J,'test',5700); text=PF.build(pa,ga,{}); g,pr=fresh(); C.preset('Endurance','J',pr.J,'test',5700); C.setMark(g,'J','Endurance')
 PF.apply(assert(PF.prepare(assert(PF.parse(text)),g)),pr,g,{},function() return true end); assert(C.mark(g,'J')=='Circuit','mark of the imported preset, '..C.mark(g,'J'))
end
-- Fichier d'une version antérieure : réglages ajoutés depuis comptés « hors plage » à tort.
tests.LOCK_IMPORT_OLDER_FILE_220S=function()
 local ga,pa=fresh(); local text=PF.build(pa,ga,{})
 local old=text:gsub('p_realisticPace=[^\n]*\n',''):gsub('p_qualiFormat=[^\n]*\n',''); assert(old~=text,'scene: keys removed')
 local g=fresh(); local staged=assert(PF.prepare(assert(PF.parse(old)),g)); assert(staged.nProfiles==#C.profiles and staged.corrected==0,'older file: nothing out of range, '..staged.corrected)
 local bad=text:gsub('p_levelPct=[^\n]*','p_levelPct=99999'); staged=assert(PF.prepare(assert(PF.parse(bad)),g)); assert(staged.corrected>0,'a value really out of range is still counted')
end
-- Liste de prudence partagée avec les autres apps : figée quand l'app était coupée ou la séance finie.
tests.LOCK_CAUTION_LIST_RELEASED_220S=function()
 local H=require('tests/host'); local A=require('src/applier'); local Caps=require('src/caps')
 local host=H.create(true); local e,f=F.scene('C'); local a=A.new(); assert(A.access(a))
 for _,cmd in ipairs(e.commands) do cmd.active=false end
 local cmd=e.commands[2]; cmd.active=true; cmd.levelOwned=false; cmd.aggressionOwned=false; cmd.cautionOwned=true; cmd.caution=1.6; cmd.offset=0
 Caps.mode(a.caps,e.g); A.apply(a,f,e.commands,e.g,10); A.publishCaution(a,f,1)
 assert(host.values['AdvancedIA.caution']:find('1.60',1,true),'published')
 A.restore(a,f,true,2); assert(host.values['AdvancedIA.caution']:find('1.60',1,true),'pending cars only: list untouched')
 A.restore(a,f,false,3); assert(host.values['AdvancedIA.caution']=='v=1;stamp=2;c=','app switched off: empty list, '..host.values['AdvancedIA.caution'])
end
-- GT Endurance (deux arrêts obligatoires, fenêtre 0-100 %) : le deuxième arrêt était dû dès le premier fait.
local function race(sport,setup)
 local e,f=F.scene('C'); local p=e.p; C.preset('Course','C',p); C.applyRules(sport,e.profiles); setup(e,f,p); E.changed(e); return e,f
end
tests.LOCK_TWO_STOPS_SPREAD_220S=function()
 local e,f=race('GT_Endurance',function(_,x,q) q.mandatoryStops=2; x.sessionLaps=0; x.timedRace=true; x.sessionMinutes=180 end)
 e.run.mandatoryStops=2; local t=e.pits
 local function at(position,done)
  f.sessionLaps=100; f.timedRace=false; t.openedPos=-1
  for i=1,f.count do f.cars[i].lap=math.floor(position*100); f.cars[i].valid=true; f.cars[i].control=i~=f.player end
  F.tick(e,f,0.1); for i=1,f.count do t.cars[i].windowStops=done; t.cars[i].wanted=false; e.commands[i].rulePit=false end
  e.run.mandatoryStops=2; e.run.pitWindowOpenPct=0; e.run.pitWindowClosePct=100; F.tick(e,f,0.1)
 end
 local n=0
 at(0.3,1); for i=1,f.count do if f.cars[i].control and t.cars[i].mandAt>=0 then n=n+1; assert(t.cars[i].mandAt>=0.5 and not t.cars[i].wanted,'second stop in the second half of the window, '..t.cars[i].mandAt) end end
 assert(n>0,'scene: race stops followed, state '..tostring(t.state)..' stops '..tostring(e.run.mandatoryStops))
 local lo,hi=1,0
 at(0.1,0); for i=1,f.count do if f.cars[i].control and t.cars[i].mandAt>=0 then local m=t.cars[i].mandAt; lo=math.min(lo,m); hi=math.max(hi,m); assert(m<0.5 and m>=K.stopEarliest,'first stop in the first half, never before the earliest stop (all called at once there), '..m) end end
 assert(hi>lo,'first stops spread')
 -- Fenêtre refermée tôt par le joueur (40 %) : premiers arrêts encore étalés.
 local Pits=require('src/pits'); local a,b=1,0; for i=1,20 do local m=Pits.mandatoryAt(7,i,0,0.4,nil,-1,false,2,0); a=math.min(a,m); b=math.max(b,m) end
 assert(b-a>0.04 and a>=0.1 and b<=0.2,string.format('window closed at 40 %%: spread from %.3f to %.3f',a,b))
end
-- F1 au temps d'à peine 5 tours : règle levée, puis exigée de nouveau quand la médiane des tours baisse ; et aucun
-- verdict tant que la durée d'un tour n'est pas connue.
tests.LOCK_SHORT_F1_DECIDED_ONCE_220S=function()
 local Pits=require('src/pits'); local TyreRule=require('src/tyrepolicy'); local real=Pits.refLap; local lap=0
 local ok,err=pcall(function()
  Pits.refLap=function() return lap end
  local e,f=race('F1',function(_,x) x.sessionLaps=0; x.timedRace=true; x.sessionMinutes=10 end)
  F.tick(e,f,0.1); local t=e.pits; assert(t.tyreRule==true,'scene: F1 tyre rule'); assert(t.tyreUndecided==true,'no lap known: not judged yet')
  -- Joueur arrivé, une seule gomme, preuve complète : hors classement une fois la durée connue, rien avant.
  local proof={identity='x',windowStops=0,startObserved=true,catalog=true,unknownStart=false,unverified=false,setPending=false,lastCompound=0,usedCount=1,setVisits=1,wetUsed=false,noSecondDry=false}
  local function verdict(undecided) return TyreRule.verdict({pits={tyreRule=true,tyreUndecided=undecided,waived=false,cars={[2]=proof}},run={tyreRule=true,mandatoryStops=1,playerPenalties=true},g={enabled=true},incidents={red=false}},{identity='x',finished=true,compoundIndex=0,pit=false,teleport=false,player=true},2) end
  assert(verdict(false)=='dq' and verdict(true)=='','no verdict while no lap time is known')
  lap=124; F.tick(e,f,0.1); assert(t.tyreShort==true,'under 5 laps: lifted'); lap=114; F.tick(e,f,0.1); assert(t.tyreShort==true,'never asked again later in the race')
  -- App rechargée en pleine course : décision relue, pas rejugée sur un tour partiel.
  local saved=Pits.serialize(t,f.session); assert(saved:find('*short,1',1,true),'decision saved'); local t2=Pits.new(); Pits.restore(t2,saved,f.session); assert(t2.restoredShort==true,'decision read back'); Pits.forget(t2); assert(t2.restoredShort==nil,'race restarted: forgotten')
  t.tyreShort=nil; t.restoredShort=true; t.restoredSession=f.session; lap=42; F.tick(e,f,0.1); assert(t.tyreShort==true,'reloaded: the saved decision wins'); t.restoredShort=nil; lap=114
  Pits.reset(t,e.time); assert(t.tyreShort==nil,'new session: judged again'); F.tick(e,f,0.1); assert(t.tyreShort==false,'5 laps or more: rule in force')
 end)
 Pits.refLap=real; assert(ok,err)
end
-- IA lente déjà reconnue et rangée : oubliée en entrant dans la zone d'un point difficile (plafond pris pour une limite de l'app).
tests.LOCK_SLOW_CAR_KEPT_AT_HOTSPOT_220S=function()
 local e,f=F.scene('C',4); local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.mistakesEnabled=false; p.incidentStop=false
 E.changed(e); e.startedAt=-1000; f.length=20000; f.track='test'
 for i=1,4 do f.cars[i].leftWidth=6; f.cars[i].rightWidth=6; f.cars[i].gas=1 end
 local function learned() for i=1,4 do local s=e.states[i]; s.paceCount=e.delta.bins; for b=1,e.delta.bins do s.pace[b]=200/3.6 end; s.freePace=200/3.6; s.longRatio=1; s.longRatioTime=K.longRatioMin end end
 local z,spot,x=6100,6500,0; local function place() F.place(f,1,1000,200); F.place(f,2,3000,200); F.place(f,4,16000,200); F.place(f,3,z,60,x) end
 place(); F.tick(e,f,1/60); learned()
 local h=e.incidents; h.hotspots[1]=h.hotspots[1] or {}; local q=h.hotspots[1]; q.spline=spot/20000; q.at=e.time; q.level=1; q.class=nil; h.hotspotN=1
 local s=e.states[3]; local before,capped=false,false
 while z<spot+20 do
  z=z+60/3.6/30; local want=(s.offset or 0)*6; x=x+math.max(-1.5/30,math.min(1.5/30,want-x)); place(); if math.floor(z)%4==0 then learned() end; F.tick(e,f,1/30)
  if z<spot-160 then before=before or s.abnormal==true else capped=capped or s.dangerLowered==true or e.commands[3].speedLimit<K.unlimitedSpeed; assert(s.abnormal==true,string.format('slow car still known %.0f m from the spot',z-spot)) end
 end
 assert(before and capped,'scene: known as slow before the spot '..tostring(before)..', zone cap active '..tostring(capped))
end
-- IA reposée en piste pendant un passage (essais, qualifications) : tout le programme repartait à zéro.
tests.LOCK_RUN_KEPT_AFTER_RECOVERY_220S=function()
 local e,f=F.scene('P',3); local p=e.profiles.P; p.qualiRuns=true; E.changed(e); f.left=9000; f.length=5000
 local a=f.cars[2]; a.id='x'; a.fuel=40; a.maxFuel=100; a.fuelPerLap=2.5; a.lastLap=90; a.bestLap=88; a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0
 F.tick(e,f,0.2); local c=e.runs.cars[2]; a.pit=false; a.inPitBox=false; a.kmh=150; a.speed=150/3.6; a.lap=5; a.spline=0.1; F.tick(e,f,0.2); assert(c.phase=='out','scene: out lap')
 local function jump(phase) c.phase=phase; c.spoiled=false; c.lapStart=2; c.planned=6; a.lap=5; a.teleport=true; F.tick(e,f,1/60); a.teleport=false; return c.phase end
 assert(jump('in')=='in','in-lap: still coming back'); assert(jump('run')=='run' and c.spoiled==true,'flying lap: spoiled, the run goes on'); assert(jump('out')=='out' and c.lapStart==5,'out lap: starts again')
 c.phase='in'; a.lapValid=false; F.tick(e,f,1/60); a.lapValid=nil; assert(c.phase=='in','unreadable lap data: nothing changes')
end
-- Moteur mort sans chute brutale de vitesse : prise pour une voiture saine, évitée seulement au dernier moment.
tests.LOCK_BROKEN_ENGINE_ALWAYS_AVOIDED_220S=function()
 local D=require('src/director'); local e,f=F.scene('C',4); local o=f.cars[3]; o.kmh=110; o.speed=110/3.6; o.stopped=0; o.slip=0; o.damageSuspension=0; o.damageBody=0
 o.engineLife=1000; assert(D.slowMover(e,e.p,o,3)==true,'healthy slow car: overtaken'); o.engineLife=0; assert(D.slowMover(e,e.p,o,3)==false,'dead engine: avoided from afar')
end
-- Pneus froids : ai.ini de tout le plateau lu à l'image du feu vert (saccade) ; lu à l'avance, une voiture par image.
tests.LOCK_COLD_HINT_READ_AHEAD_220S=function()
 local H=require('tests/host'); H.create(true); local A=require('src/applier'); local reads,writes=0,{}
 local was,ini=physics.setAITyresHint,ac.INIConfig.carData
 physics.setAITyresHint=function(index,value) writes[index]=value end
 ac.INIConfig.carData=function(index) reads=reads+1; return {get=function() return index==2 and '1.20' or '1' end} end
 local ok,err=pcall(function()
  local e,f=F.scene('C',5); local a=A.new(); assert(A.access(a)); f.started=false
  for i=1,5 do F.place(f,i,100*i,0); f.cars[i].lap=0; f.cars[i].player=i==1; e.commands[i].active=true end
  for k=1,4 do A.coldHint(a,f,e); assert(reads==k and next(writes)==nil,'before the start: one file per frame, nothing written, '..reads) end
  A.coldHint(a,f,e); assert(reads==4,'every AI read once, never the player')
  f.started=true; A.coldHint(a,f,e); assert(reads==4,'green light: no file read'); local n=0; for _ in pairs(writes) do n=n+1 end
  assert(n==4 and math.abs(writes[f.cars[3].index]-(f.cars[3].index==2 and 1.20 or 1)*K.coldHintFactor)<1e-9,'same values, written at the same frame')
 end)
 physics.setAITyresHint,ac.INIConfig.carData=was,ini; assert(ok,err)
end
-- Règlement reconnu à partir des valeurs : comparé aux 19 jeux de règles à chaque image de course.
tests.LOCK_RULE_CATEGORY_KEPT_220S=function()
 local e,f=F.scene('C'); local p=e.profiles.C; C.preset('Course','C',p); C.applyRules('F1_2024',e.profiles); p.sport=''; p.yellowSpeedKmh=p.yellowSpeedKmh+1
 local real,calls=C.ruleCategory,0; C.ruleCategory=function(...) calls=calls+1; return real(...) end
 local ok,err=pcall(function()
  local run={}; for _=1,5 do C.distanceDefault('C',p,e.g,run,f) end; local first=calls; assert(first<=1,'same values: recognised once, '..first)
  p.yellowSpeedKmh=p.yellowSpeedKmh+1; C.distanceDefault('C',p,e.g,run,f); assert(calls==first+1,'a value changed, even by another app: recognised again')
 end)
 C.ruleCategory=real; assert(ok,err)
end
-- Changement de séance : AC garde 1 à 5 s les voitures de la séance d'avant ; décisions « une fois par séance » prises dessus.
-- 1. Plein de la course calculé sur « tours de la course moins tours de la qualification » : IA à sec après quelques tours.
tests.LOCK_RACE_FUEL_AFTER_QUALIFYING_220S=function()
 local Pits=require('src/pits'); local e,f=F.scene('C',3); local p=e.run; p.pitFuel='plan'; p.mandatoryStops=0; p.maxStintMin=0
 f.started=false; f.sessionLaps=30; f.timedRace=false; f.fuelRate=1; f.track='test'
 local function full(lap,laps,minutes)
  local t=Pits.new(); f.sessionLaps=laps; f.timedRace=minutes>0; f.sessionMinutes=minutes; for i=1,3 do local a=f.cars[i]; a.fuel=8; a.maxFuel=100; a.fuelPerLap=2; a.lap=lap; a.pit=false; e.commands[i].fuelSet=-1; t.cars[i].lapTime=100 end
  Pits.fuel(t,f,e.commands,p,'C',0,false); return e.commands[2].fuelSet
 end
 local want=30*2*K.fuelMargin+2*K.fuelReserveLaps
 assert(math.abs(full(0,30,0)-want)<1e-6 and math.abs(full(12,30,0)-want)<1e-6,'laps of the previous session ignored: '..full(12,30,0)..' instead of '..want)
 assert(full(0,0,30)>0 and math.abs(full(0,0,30)-full(12,0,30))<1e-6,'timed race: same')
end
-- 2. Sorties des stands étalées : les IA encore en piste à la première demi-seconde étaient oubliées et sortaient ensemble.
tests.LOCK_PIT_EXITS_AFTER_SESSION_CHANGE_220S=function()
 local e,f=F.scene('Q',12); E.select(e,'Q'); E.changed(e); f.session=1; f.time=0.6
 for i=2,12 do local a=f.cars[i]; a.pit=i<=3; a.inPitBox=i<=3; a.lap=i<=3 and 0 or 4 end
 F.tick(e,f,0.1); local x=e.traffic.exits; assert(x.planned,'scene: plan already made')
 f.time=4; for i=2,12 do local a=f.cars[i]; a.pit=true; a.inPitBox=true; a.lap=0; a.kmh=0; a.speed=0 end; F.tick(e,f,0.1); F.tick(e,f,0.1)
 local d={}; for i=2,12 do d[#d+1]=x.releaseAt[i]-x.at end; table.sort(d)
 assert(d[1]>=-5 and d[#d]>30,'planned again once everybody is in the pits, last one at '..tostring(d[#d])); for k=2,#d do assert(d[k]-d[k-1]>1,'one after the other') end
end
-- 3. Départ de la course : IA au stand en fin de qualification prises pour des voitures qui sortent des stands (prudence).
tests.LOCK_GRID_NOT_A_PIT_EXIT_220S=function()
 local function start(inPit) local e,f=F.scene('C',3); f.started=false; for i=2,3 do f.cars[i].pit=inPit; f.cars[i].inPitBox=inPit end; F.tick(e,f,0.1); for i=2,3 do f.cars[i].pit=false; f.cars[i].inPitBox=false end; F.tick(e,f,0.1); f.started=true; F.tick(e,f,0.1); return e,f end
 local e,f=start(true); assert(e.states[2].pitCautionUntil<=e.time and e.states[2].stint==0,'standing on the grid: not a pit exit')
 f.cars[2].pit=true; F.tick(e,f,0.1); f.cars[2].pit=false; F.tick(e,f,0.1); assert(e.states[2].stint==1,'a real pit exit in the race still counts')
end
-- 4. Tour de sortie sur pneus froids perdu pour les IA replacées à leur stand par AC au début de la séance.
tests.LOCK_OUT_LAP_AFTER_SESSION_CHANGE_220S=function()
 local function out(profile,lap) local e,f=F.scene(profile,3); local p=e.profiles[profile]; p.outLapEnabled=true; p.outLapLevelPct=7; E.changed(e); f.started=true; F.tick(e,f,0.1); local a=f.cars[2]
  a.lap=lap; a.teleport=true; a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0; F.tick(e,f,0.1); a.teleport=false; for _=1,5 do F.tick(e,f,0.1) end
  a.pit=false; a.inPitBox=false; a.kmh=100; a.speed=100/3.6; F.tick(e,f,0.1); return e.strategy.cars[2].outLap==true end
 assert(out('Q',0) and out('P',0),'put in its box at the start of the session: a real out lap'); assert(not out('Q',5),'towed back later: as before')
end
-- Décisions du pilote du 22 décembre 2026 (questionnaire).
-- Grille : joueur parti des stands au départ du tour de formation, revenu dans la file : au fond, chacun garde sa place.
tests.LOCK_GRID_LATE_STARTER_AT_THE_BACK_220S=function()
 local function slotZ(k) return -(K.gridFirst+(k-1)*K.gridPitch) end
 local e,f=F.scene('C',6); C.preset('Course','C',e.profiles.C); E.changed(e); e.gridCaps=true; for i=1,6 do f.cars[i].position=i; F.place(f,i,slotZ(i)-200,60) end
 F.tick(e,f,0.2); local t=e.incidents; t.formationRank={[2]=1,[3]=2,[4]=4,[5]=5,[6]=6}; t.formationRankN=6; t.formationAt=e.time-30; t.formationNode={[2]=1,[3]=2,[4]=4,[5]=5,[6]=6}
 t.standing='grid'; F.tick(e,f,0.1); local g=e.grid
 assert(g.slotOf[2]==1 and g.slotOf[3]==2 and g.slotOf[4]==4 and g.slotOf[5]==5 and g.slotOf[6]==6,string.format('own places kept: %s %s %s %s %s',g.slotOf[2],g.slotOf[3],g.slotOf[4],g.slotOf[5],g.slotOf[6]))
 assert(g.slotOf[1]==7,'the car that started from the pits: behind the last place, '..tostring(g.slotOf[1]))
end
-- Pluie : l'appel aux stands dure au moins 1,3 tour (180 s : moins qu'un tour de la Nordschleife).
tests.LOCK_RAIN_CALL_LASTS_A_LAP_220S=function()
 local Weather=require('src/weather')
 local function kept(length,best,seconds)
  local live={called={},calledAt={},skipUntil={},critical={},urgency={1}}; local f={count=1,length=length,cars={{pit=false,bestLap=best}}}; local held=true
  for now=0,seconds,1 do local cmd={weatherPit=true}; Weather.stagger(live,f,{cmd},now); held=cmd.weatherPit end
  return held
 end
 assert(kept(20832,480,620) and not kept(20832,480,630),'480 s lap: call kept 624 s'); assert(kept(20832,0,600),'lap unknown: estimated from the length')
 assert(kept(3000,75,175) and not kept(3000,75,185),'short lap: 180 s as before')
end
-- Monaco (F1) : deux arrêts à partir de 12 tours, un seul en dessous.
tests.LOCK_MONACO_SHORT_RACE_220S=function()
 local function stops(laps,minutes) local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C); C.applyRules('F1',e.profiles); e.g.mandatoryManual=false; e.profiles.C.raceStart='standing'; E.changed(e)
  f.track='ks_monaco'; f.length=3337; f.sessionLaps=laps; f.timedRace=minutes>0; f.sessionMinutes=minutes; e.session=-1; F.tick(e,f,1); return e.run.mandatoryStops,e.run.monacoSets==true end
 local n,sets=stops(11,0); assert(n==1 and not sets,'11 laps: one stop'); n,sets=stops(12,0); assert(n==2 and sets,'12 laps: two stops'); n=stops(0,10); assert(n==1,'10 minutes: one stop'); n=stops(0,60); assert(n==2,'one hour: two stops')
end
-- Choix « arrêt obligatoire réglé par vous » : gardé par un préréglage de course et par l'export.
tests.LOCK_MANDATORY_CHOICE_IN_PRESETS_220S=function()
 local Presets=require('src/presets'); local g,pr=fresh(); C.preset('Course','C',pr.C); pr.C.mandatoryStops=0; g.mandatoryManual=true
 local entry=assert(Presets.decode(Presets.encode(assert(Presets.capture('mine','C',pr.C,g))))); local g2,pr2=fresh(); Presets.apply(entry,pr2,g2); assert(g2.mandatoryManual==true and pr2.C.mandatoryStops==0,'race preset without a mandatory stop: the choice comes with it')
 local old=Presets.encode(assert(Presets.capture('old','C',pr.C,g))); old.mandatoryManual=nil; g2.mandatoryManual=true; Presets.apply(assert(Presets.decode(old)),pr2,g2); assert(g2.mandatoryManual==true,'older preset: current choice kept')
 local other=assert(Presets.decode(Presets.encode(assert(Presets.capture('day','J',pr.J,g))))); g2.mandatoryManual=false; Presets.apply(other,pr2,g2); assert(g2.mandatoryManual==false,'other profiles never touch it')
 local g3,pr3=fresh(); PF.apply(assert(PF.prepare(assert(PF.parse(PF.build(pr,g,{}))),g3)),pr3,g3,{},function() return true end); assert(g3.mandatoryManual==true,'export and import: kept')
end
-- Clignotants : voiture cible refusée par CSP comptée comme un succès, clignotant oublié allumé.
tests.LOCK_TURN_SIGNAL_ONE_CAR_REFUSED_220S=function()
 local H=require('tests/host'); H.create(true); local A=require('src/applier'); local Caps=require('src/caps'); local Signals=require('src/signals'); local e,f=F.scene('J',4)
 local target,lights,current=ac.setTargetCar,ac.setTurningLights,nil; local lit={}
 ac.setTargetCar=function(index) if index==f.cars[2].index then return false end; current=index; return true end; ac.setTurningLights=function(v) lit[current]=v end
 local a=A.new(); assert(A.access(a)); Caps.mode(a.caps,e.g); a.caps.turnSignals.available=true
 local ok,err=pcall(function()
  for i=2,4 do f.cars[i].valid=true; f.cars[i].control=true; f.cars[i].player=false; e.commands[i].signal=0 end
  e.commands[2].signal=2; for _=1,20 do Signals.write(a,f,e.commands,Caps) end
  e.commands[3].signal=2; Signals.write(a,f,e.commands,Caps); assert(lit[f.cars[3].index]==2 and a.caps.turnSignals.available,'one refused car: the others keep their signals')
 end)
 ac.setTargetCar,ac.setTurningLights=target,lights; assert(ok,err)
end
tests.LOCK_TURN_SIGNAL_REFUSED_220S=function()
 local H=require('tests/host'); H.create(true); local A=require('src/applier'); local Caps=require('src/caps'); local e=F.scene('J')
 local target,lights=ac.setTargetCar,ac.setTurningLights
 ac.setTargetCar=function() return false end; ac.setTurningLights=function() end
 local a=A.new(); assert(A.access(a)); Caps.mode(a.caps,e.g); local cap=a.caps.turnSignals
 local ok=pcall(function()
  cap.available=true; assert(Caps.call(a.caps,'turnSignals',1,1,0)==false and cap.failures==1,'refused target car: a failure')
  ac.setTargetCar=function() return true end; assert(Caps.call(a.caps,'turnSignals',1,1,0)==true and cap.failures==0,'accepted: a success')
 end)
 ac.setTargetCar,ac.setTurningLights=target,lights; assert(ok,'see above')
end

-- Vu en jeu par le pilote le 22 décembre 2026 (F1 2026) : « Zone DRS : ouvrez l'aileron » sur la grille, puis juste après les
-- feux. « Il ne faut pas qu'il l'affiche au premier tour, et surtout au départ » : ni panneau ni bip.
tests.LOCK_NO_DRS_CALL_ON_THE_GRID_220T=function()
 local function run(started,lap,profile,kmh,pit) local e,f=F.scene(profile or 'C',3); e.p.drsAssist=true; e.p.rulesDrs=false; E.changed(e); F.tick(e,f,2)
  f.started=started; local a=f.cars[f.player]; a.lap=lap; a.drsPresent=true; a.drsAvailable=false; a.drsActive=false; a.kmh=kmh or 200; a.speed=a.kmh/3.6; a.pit=pit==true; if not started then f.startIn=20 end; F.tick(e,f,12)
  local beeps=e.drs.beepId; a.drsAvailable=true; F.tick(e,f,0.5); return e.panel.kind,e.drs.beepId-beeps end
 local kind,beep=run(false,0); assert(kind~='drs' and beep==0,'on the grid before the lights: nothing')
 kind,beep=run(true,0); assert(kind~='drs' and beep==0,'first lap: nothing')
 kind,beep=run(true,1); assert(kind=='drs' and beep==1,'second lap: DRS call and beep')
 kind,beep=run(true,0,'P'); assert(kind=='drs' and beep==1,'practice: shown as before')
 kind,beep=run(true,3,'C',0,true); assert(kind~='drs' and beep==0,'in the pits: nothing')
 kind,beep=run(true,3,'C',10); assert(kind~='drs' and beep==0,'nearly stopped on track: nothing')
 -- « DRS autorisé » après une neutralisation du premier tour : annoncé au deuxième.
 local e,f=F.scene('C',3); e.p.drsAssist=true; e.p.rulesDrs=true; e.p.rulesDrsLaps=0; E.changed(e); f.started=true; f.leaderLaps=0
 for i=1,3 do f.cars[i].drsPresent=true; f.cars[i].lap=0 end; F.tick(e,f,1)
 local t=e.incidents; e.drsRule.announced='flag'; t.messageKind=''; for i=1,3 do f.cars[i].lap=0 end; F.tick(e,f,2); assert(t.messageKind~='drsOn','first lap: not announced')
 for i=1,3 do f.cars[i].lap=1 end; F.tick(e,f,2); assert(t.messageKind=='drsOn','second lap: announced, '..tostring(t.messageKind))
 -- Relecture de la nuit du 23 décembre : règle « après un tour du leader » : ni message sur la grille, ni pastille au premier tour ;
 -- l'ouverture est toujours annoncée au deuxième.
 e,f=F.scene('C',3); e.p.drsAssist=true; e.p.rulesDrs=true; e.p.rulesDrsLaps=1; e.p.flagPanel=true; E.changed(e); f.length=2000; for i=1,3 do f.cars[i].drsPresent=true; F.place(f,i,(i-1)*30,100); f.cars[i].lap=0 end
 e.drsRule={restart=false,started=false,seen=false,travel={},last={},leader=0,reason=''}; f.started=false; f.time=0; t=e.incidents; t.messageKind=''; F.tick(e,f,0.1); f.started=true; F.tick(e,f,0.5)
 assert(t.drsReason=='laps' and t.messageKind~='drsLaps','grid and first lap: no DRS message, '..tostring(t.messageKind)); t.greenUntil=e.time+5; for i=1,3 do f.cars[i].lap=0 end; F.tick(e,f,0.5); assert(not e.panel.drsBlocked,'first lap: no DRS pill')
 F.tick(e,f,90,true); for i=1,3 do f.cars[i].lap=1 end; F.tick(e,f,1); assert(t.drsReason=='' and t.messageKind=='drsOn','second lap: opening announced, '..tostring(t.messageKind))
end
-- Courses en jeu du 22 décembre 2026 : coupure des gaz donnée à 313 m de la ligne, drapeau noir d'AC 6 s plus tard (« before
-- the end of current lap ») : elle attend le tour suivant quand la ligne est trop proche pour la purger.
tests.LOCK_PENALTY_CAN_BE_SERVED_220T=function()
 local Applier,Caps=require('src/applier'),require('src/caps'); local real=Caps.call; local writes={}
 Caps.call=function(_,name,_,value) writes[#writes+1]=name..' '..tostring(value); return true end
 local ok,err=pcall(function()
  local me={spline=0.927,splineValid=true,speed=124/3.6,valid=true} -- vitesse en m/s, comme src/snapshot.lua
 ; local f={online=false,replay=false,paused=false,player=1,cars={me},length=4286}
  local a={allowed=true,penaltyServed=0,caps={penalty={available=true}}}; local t={requestId=1,kind='slow',seconds=5}
  Applier.penalty(a,f,t); assert(#writes==0 and a.penaltyHeld==1 and a.penaltyServed==0,'the race of 22 Dec: line 313 m ahead at 124 km/h: held')
  me.spline=0.95; me.speed=160/3.6; Applier.penalty(a,f,t)
  me.spline=0.99; Applier.penalty(a,f,t); assert(#writes==0,'still held')
  me.spline=0.002; Applier.penalty(a,f,t); assert(#writes==1 and writes[1]=='penalty 5' and a.penaltyWritten==1 and a.penaltyHeld==nil,'next lap: written once')
  Applier.penalty(a,f,t); assert(#writes==1,'once only')
  me.spline=0.5; t.requestId=2; Applier.penalty(a,f,t); assert(#writes==2,'far from the line: at once, as before')
  me.spline=0.97; me.speed=0; t.requestId=3; Applier.penalty(a,f,t); assert(#writes==3,'stopped car: at once')
  me.speed=160/3.6; t.requestId=4; Applier.penalty(a,f,t); me.finished=true; me.spline=0.01; Applier.penalty(a,f,t); assert(#writes==3 and a.penaltyServed==4,'race over: never written')
  me.finished=false; me.spline=0.98; t.requestId=5; t.kind='dq'; Applier.penalty(a,f,t); assert(#writes==4,'black flag of the app: at once')
 end)
 Caps.call=real; assert(ok,err)
end
-- La même coupure retenue jusqu'au tour suivant n'est pas prise pour un refus d'AC (du temps en plus de la coupure).
tests.LOCK_PENALTY_HELD_NOT_TWICE_220T=function()
 local e,f=F.scene('C',3); for k,v in pairs({sanPlayerTrackLimits=true,sanPlayerPenalty='throttle',sanTrackWarnings=0}) do e.p[k]=v end; E.changed(e); e.penaltyCap=true; F.tick(e,f,1)
 local me=f.cars[f.player]; me.splineValid=true; me.wheelsOut=4; F.tick(e,f,1); me.wheelsOut=0; F.tick(e,f,0.1)
 local c=e.sanctions.cars[f.player]; local asked=c.cutRequest; assert(asked>0,'scene: throttle cut asked')
 e.penaltyHeld=asked; F.tick(e,f,C.K.sanPlayerCutConfirm+3); assert(c.cutRequest==asked and c.time==0,'held by the applier: no time penalty on top')
 e.penaltyHeld=nil; e.penaltyWritten=asked; F.tick(e,f,0.1); assert(c.cutRequest==0 and c.time==0,'written on the next lap: nothing more')
end
-- Courses en jeu du 22 décembre 2026 : jaune d'AC d'une demi-seconde, puis 5 s de « DRAPEAU VERT ». Et le drapeau de départ
-- qu'AC remontre après un jaune n'est jamais annoncé comme un départ.
tests.LOCK_SHORT_NATIVE_YELLOW_220T=function()
 local Panel=require('src/panel'); local K=C.K
 local function run(seconds) local p=Panel.new(); local f={flagOwned=false,player=1,started=true,session=1,cars={{lap=3,valid=true}},length=5000}; local now=10
  local function step(flag,time) f.flag=flag; for _=1,math.floor(time/0.2+0.5) do now=now+0.2; Panel.native(p,f,now,{drsAssist=false},'C') end; return p.kind end
  step(K.flagNone,2); assert(step(K.flagCaution,seconds)=='native','yellow of the game shown'); local kind=step(K.flagStart,0.6); return kind,p.title end
 assert(run(0.6)=='none','half a second of yellow: nothing after it'); local kind,title=run(6); local L=require('src/lang'); assert(kind=='green' and title==L.flagTitles.green and title~=L.flagTitles.start,'real yellow: green flag, never a race start, '..tostring(title))
end
-- Demande du pilote du 22 décembre 2026 : une IA plus rapide qui reste derrière une autre alors qu'il y a la place : une ligne au
-- journal par épisode, avec la raison ; rien d'autre ne change (observation seule).
tests.LOCK_HELD_UP_AI_EXPLAINED_220T=function()
 local Held=require('src/heldwatch'); local log=require('src/util').newLog(50,50,0.5); local e={log=log,incidents={},states={{},{}}}
 local a={valid=true,name='Fast',kmh=130,speed=130/3.6,leftWidth=2,rightWidth=10,corner=0.9,brake=0,gas=0.4}; local b={valid=true,name='Slow',kmh=128}
 local s={state='DRIVE',freePace=170/3.6,closeMeters=3}; local front={index=2,gap=8,lat=0.2,sa=2}; local row={front=1,neighbors={front}}; local frame={started=true,cars={a,b}}; local p={overtakeAheadMargin=8}
 local env={room=function(_,_,_,right) return right and 8 or 0.8 end,pass={OVT_IN=true},point=function() return 200 end}; local now=10
 local function run(seconds,key) for _=1,math.floor(seconds/0.1+0.5) do now=now+0.1; s.heldJudged=now; if key then s.refLast=key; s.refLastAt=now end; Held.step(e,s,a,row,p,frame,{},now,0.1,1,env) end end
 local function lines() local n,last=0,''; for k=1,log.limit do local r=log[k]; if r and r.message and r.message:find('IA retenue',1,true) then n=n+1; last=r.message end end return n,last end
 run(2,'corner'); run(1); a.kmh=168; run(1); local n,text=lines(); assert(n==1 and text:find('Fast derriere Slow',1,true) and text:find('raison: virage ou freinage 2.0 s',1,true) and text:find('meme vitesse que la cible 1.0 s',1,true) and text:find('d 8.0 m',1,true),'one line with its reasons: '..text)
 a.kmh=130; e.incidents.neutral=true; run(4,'corner'); assert(lines()==1,'neutralisation: nothing'); e.incidents.neutral=nil
 run(0.8,'corner'); a.kmh=168; run(1); assert(lines()==1,'less than K.heldLogTime: nothing'); assert(s.held==nil,'episode closed')
 -- Premier tour, allure libre inconnue : pied levé en ligne droite derrière une autre.
 s.freePace=0; a.kmh=150; a.gas=0.3; run(2,'firstlap'); a.gas=1; run(1); n,text=lines(); assert(n==2 and text:find('150 au lieu de ? km/h',1,true) and text:find('premier tour attentif',1,true),'first lap: explained too, '..text)
end
-- Demande du pilote du 22 décembre 2026, mesurée en jeu : en sortie de virage, personne ne freinant, l'app écrivait une prudence
-- de 1,4 à 1,9 derrière une autre voiture : AC levait le pied. Plus de prudence ajoutée là ; rien ne change au freinage, près
-- d'un point de freinage, sous drapeau, quand la voiture de devant se rapproche vite, hors course.
tests.LOCK_NO_EXTRA_CAUTION_WHEN_NOBODY_BRAKES_220T=function()
 local flat=C.K.flatEnabled; C.K.flatEnabled=false -- 2.2.0 : jugée à part par LOCK_RACE_FLAT_OUT_220V
 local FirstLap,I=require('src/firstlap'),require('src/incidents'); local np,was,up=FirstLap.nextPoint,C.K.followOpenFree,I.update; local neutral=false
 I.update=function(t,...) local a={up(t,...)}; if neutral then t.neutral=true; t.neutralMode='vsc' end; return unpack(a) end
 local function run(on,change,profile)
  neutral=false; C.K.followOpenFree=on; local point=600; FirstLap.nextPoint=function() return point end
  local e,f=F.scene(profile or 'C',3); f.started=true; F.tick(e,f,2)
  -- Sortie de virage : lacet qui donne la courbure voulue (le moteur la recalcule à chaque image : écrite à la main, elle valait 1).
  local bend=0; while require('src/director').cornerness(bend,130/3.6,e.run.cornerYawRef)>0.4 do bend=bend+0.005 end
  local function hold(seconds) for _=1,math.floor(seconds/0.1+0.5) do F.place(f,2,2000,130,0); F.place(f,1,f.cars[1].z,130,0); F.place(f,3,2016,130,0); f.cars[2].yawRate=bend; f.cars[2].gas=0.6
    if change then point=change(e,f) or point end; F.tick(e,f,0.1) end end
  hold(3); return e.commands[2].caution end
 local ok,err=pcall(function()
  local before,after=run(false),run(true); assert(before>=1.2 and after<=1.01,string.format('corner exit behind another car: %.2f -> %.2f',before,after))
  for name,change in pairs({['the AI brakes']=function(_,f) f.cars[2].brake=0.6 end,['the car ahead brakes']=function(_,f) f.cars[3].brake=0.6 end,['braking point near']=function() return 40 end,['virtual safety car']=function() neutral=true end,['wet track']=function(_,f) f.wet=0.5 end}) do
   local a,b=run(false,change),run(true,change); assert(math.abs(a-b)<0.02,string.format('%s: unchanged, %.2f / %.2f',name,a,b)) end
  local a,b=run(false,nil,'J'),run(true,nil,'J'); assert(math.abs(a-b)<0.02,'track day: unchanged')
 end)
 FirstLap.nextPoint=np; C.K.followOpenFree=was; C.K.flatEnabled=flat; I.update=up; assert(ok,err)
end
-- Photo en jeu du 22 décembre 2026 : dernier tour annoncé comme tel ; le temps affiché est celui du tour précédent.
tests.FINAL_LAP_PANEL_220T=function()
 local L=require('src/lang')
 local function line(done,laps) local e,f=F.scene('C',3); f.started=true; f.sessionLaps=laps; f.timedRace=false; local me=f.cars[f.player]; me.lap=done-1; me.lastLap=93.958; me.bestLap=93.091; F.tick(e,f,1); me.lap=done; F.tick(e,f,0.5); return e.hud.lapTitle,e.hud.lapDetail end
 local title,detail=line(9,10); assert(title==L.hudLapFinal and detail:find(L.hudPrevDetail:match('^(.-)%%s'),1,true),'final lap: '..title..' / '..detail)
 title,detail=line(5,10); assert(title==string.format(L.hudLapTitle,6,10) and detail:find(L.hudLapDetail:match('^(.-)%%s'),1,true),'other laps: as before, '..title..' / '..detail)
end
-- Consigne du pilote du 22 décembre 2026 : « quand elles ont possibilité de passer, elles doivent toujours passer […] sauf la sécurité
-- entre coéquipiers ». IA retenue par une voiture plus lente que son allure libre, à la même vitesse qu'elle (AC lève le pied) :
-- elle déboîte sans exiger d'élan ; jamais sans place, près d'un freinage, au freinage, ni sur son coéquipier.
tests.LOCK_HELD_UP_AI_PULLS_OUT_220T=function()
 local FirstLap,D=require('src/firstlap'),require('src/director'); local np,was=FirstLap.nextPoint,C.K.heldPass; local mate=D.isMate
 local function run(on,change)
  C.K.heldPass=on; local point=800; FirstLap.nextPoint=function() return point end; D.isMate=mate
  local e,f=F.scene('C',3); f.started=true; f.leaderLaps=5; for k=1,3 do f.cars[k].lap=5 end; F.tick(e,f,2); local z,seen=20000,nil
  for step=1,30 do z=z+130/36; F.place(f,3,z+14,130,0); F.place(f,2,z,130,0); F.place(f,1,z-600,130,0); local s=e.states[2]; for b=1,#s.pace do s.pace[b]=165/3.6 end; s.paceRatioCount=0
   f.cars[2].corner=1; if change then point=change(e,f,D) or point end; F.tick(e,f,0.1); if e.states[2].state=='OVT_IN' or e.states[2].state=='OVT_HOLD' then seen=seen or step/10 end end
  return seen,e end
 local ok,err=pcall(function()
  assert(not run(false),'before: stays behind, same speed, no pass within 3 s'); local passed,e=run(true); assert(passed and passed<=1.2 and (e.stats.heldPass or 0)==1,'now: pulls out without hesitating, after '..tostring(passed)..' s')
  for name,change in pairs({['braking point near']=function() return 60 end,['no room']=function(_,f) f.cars[2].leftWidth=1.1; f.cars[2].rightWidth=1.1 end,['car ahead braking']=function(_,f) f.cars[3].brake=0.7 end,['team mate']=function(_,_,d) d.isMate=function() return true end end}) do
   assert(not run(true,change),name..': stays behind') end
 end)
 FirstLap.nextPoint=np; C.K.heldPass=was; D.isMate=mate; assert(ok,err)
end
-- Consigne du pilote du 22 décembre 2026 : « à chaque opportunité, dans l'aspiration de la voiture qui est devant […] et qu'il déboîte
-- au dernier moment ». IA retenue en ligne droite : attaque préparée dans le sillage ; en sortie de virage : déboîtement direct.
tests.LOCK_TOW_FIRST_THEN_PULL_OUT_220T=function()
 local FirstLap=require('src/firstlap'); local np,was=FirstLap.nextPoint,C.K.heldPass
 local function run(kmh,corner,point) C.K.heldPass=true; FirstLap.nextPoint=function() return point end
  local e,f=F.scene('C',3); f.started=true; f.leaderLaps=5; for k=1,3 do f.cars[k].lap=5 end; F.tick(e,f,2); local z=20000
  for _=1,20 do z=z+kmh/36; F.place(f,3,z+14,kmh,0); F.place(f,2,z,kmh,0); F.place(f,1,z-600,kmh,0); local s=e.states[2]; for b=1,#s.pace do s.pace[b]=(kmh+35)/3.6 end; s.paceRatioCount=0
   -- Courbure voulue : lacet qui la donne (le moteur la recalcule à chaque image).
   local yaw=0; while corner<1 and yaw<1 and require('src/director').cornerness(yaw,kmh/3.6,e.run.cornerYawRef)>corner do yaw=yaw+0.002 end; f.cars[2].yawRate=yaw
   F.tick(e,f,0.1); if s.state:sub(1,4)=='OVT_' then return s.state end end
  return 'none' end
 local ok,err=pcall(function()
  assert(run(200,1,1500)=='OVT_ARM','long straight: tow first'); local out=run(200,0.7,1500); assert(out=='OVT_IN','corner exit: pulls out at once, '..out); out=run(200,1,190); assert(out=='OVT_IN','end of the straight: pulls out at once, '..out)
 end)
 FirstLap.nextPoint=np; C.K.heldPass=was; assert(ok,err)
end
-- Signalé par un joueur le 22 décembre 2026 (2.1.0, F1 2011 à 2014) : le leader et les voitures à plus d'une seconde ouvraient
-- toujours le DRS. Règles F1 2011-2014 : DRS seulement à moins d'une seconde de la voiture de devant à la détection.
tests.LOCK_DRS_WITHIN_ONE_SECOND_220T=function()
 local e,f=F.scene('C',3); f.started=true; f.track='test'; f.trackKey='test'; f.length=5000; f.drsZones={{detect=0.40,start=0.50,finish=0.70}}
 e.p.sport='F1_2011'; e.p.series='F1'; e.p.rulesDrs=true; e.p.rulesDrsLaps=0; e.p.aiDrs=true; E.changed(e)
 local v=50; local gap={0,0.6*v,0.6*v+2.5*v}; local z=5000*3; local inZone={}
 for i=1,3 do f.cars[i].drsPresent=true; f.cars[i].player=false; f.cars[i].control=true end; f.player=0
 for step=1,2300 do z=z+v*0.1; f.leaderLaps=math.floor(z/5000)
  for i=1,3 do F.place(f,i,z-gap[i],v*3.6,0); f.cars[i].position=i; f.cars[i].drsAvailable=f.cars[i].spline>=0.5 and f.cars[i].spline<=0.7 end
  F.tick(e,f,0.1)
  if step>1000 then for i=1,3 do if f.cars[i].drsAvailable then local r=inZone[i] or {0,0}; inZone[i]=r; r[1]=r[1]+1; if not e.commands[i].drsBlock then r[2]=r[2]+1 end end end end
 end
 assert(inZone[1] and inZone[2] and inZone[3],'scene: all three crossed the zone')
 assert(inZone[1][2]==0,'leader: never allowed, '..inZone[1][2]..' / '..inZone[1][1]); assert(inZone[2][2]==inZone[2][1],'0.6 s behind: allowed, '..inZone[2][2]..' / '..inZone[2][1]); assert(inZone[3][2]==0,'2.5 s behind: never allowed, '..inZone[3][2]..' / '..inZone[3][1])
end
-- Même signalement : le journal dit si le circuit a des zones de DRS et si la règle de la seconde s'applique.
tests.DRS_ZONES_IN_THE_JOURNAL_220T=function()
 local function lines(zones,sport) local e,f=F.scene('C',3); f.started=true; f.trackKey='test'; f.length=5000; f.drsZones=zones; for i=1,3 do f.cars[i].drsPresent=true end
  e.p.sport=sport; E.changed(e); F.tick(e,f,2); local out={}; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('^DRS: ') then out[#out+1]=r.message end end return out end
 local none=lines(nil,'F1_2011'); assert(#none==1 and none[1]:find('aucune zone valable',1,true),'no zone: said once')
 local on=lines({{detect=0.4,start=0.5,finish=0.7}},'F1_2011'); assert(#on==1 and on[1]:find('1 zone(s)',1,true) and on[1]:find('2000/2500-3500',1,true) and on[1]:find('en service',1,true),'zones listed, rule on: '..tostring(on[1]))
 local gt=lines({{detect=0.4,start=0.5,finish=0.7}},'GT'); assert(#gt==1 and gt[1]:find('non appliquee',1,true),'other rules: said, '..tostring(gt[1]))
end
-- Image du 22 décembre 2026 : « Formation lap · Formation lap: keep your grid place » : titre jamais écrit deux fois.
tests.HUD_MESSAGE_TITLE_ONCE_220T=function()
 local H=require('src/hudinfo'); local h=F.scene('C',2).hud
 local function text(a,b) H.message(h,a,b,nil,5,10); return h.msgText end
 assert(text('Formation lap','Formation lap: keep your grid place.')=='Formation lap: keep your grid place.','title repeated by the text: once')
 assert(text('Tour de formation','Tour de formation : gardez votre place.')=='Tour de formation : gardez votre place.','French: once')
 assert(text('DRS','DRS autorisé.')=='DRS autorisé.','DRS: once')
 assert(text('ABS','3')=='ABS · 3' and text('ABS','')=='ABS' and text('','x')=='x','other messages unchanged')
 assert(text('Pit','Pitlane open')=='Pit · Pitlane open','longer word: title kept')
end
-- Relecture de la nuit du 23 décembre : lignes nouvelles du journal entièrement en anglais, morceaux compris (la couverture du
-- journal ne voit que la forme des lignes).
tests.NEW_JOURNAL_LINES_ALL_ENGLISH_220T=function()
 local J=require('src/journal'); local W=require('src/heldwatch'); local french={'cible','retenue','ecart','manoeuvre','virage','freinage','premier','trop','pas ','hors','coupee','service','aucun','ligne','fichier','inconnu','circuit ouvert','depassement','place','cote','couloir'}
 local function clean(line) local out=J.english(line); assert(out,'not translated: '..line); local low=out:lower(); for _,word in ipairs(french) do assert(not low:find(word,1,true),'French left ('..word..'): '..out) end end
 local n=0; for _,text in pairs(W.reasonText) do n=n+1; if text~='confirmation' then
  clean('IA retenue: Bob derriere Al pendant 3.5 s (7 m, 113 au lieu de ? km/h, devant 109), place g 1.3 d 1.3 m, raison: '..text..' 1.9 s ('..text..' 1.3 s) | bords 3.2 / 9.8, virage 0.47, frein 0.55, gaz 0.08, limite 0.99, prudence 1.88, cible libre 130 km/h, freinage dans inconnu, gagne 7 m, file non') end end
 assert(n>=20,'scene: '..n)
 clean('grille: Bob part de l arriere de la grille (partie des stands)'); clean('depassement: Al -> Bob (retenue franche, 10 m, +0 km/h)')
 for _,why in ipairs({'en service','non appliquee (Overtake Mode 2026)','non appliquee (regles hors F1)','non appliquee (coupee dans les reglages)','non appliquee (hors course)'}) do clean('DRS: 2 zone(s) dans ce circuit (detection/debut-fin en m : 10/20-30), regle d une seconde '..why) end
 for _,why in ipairs({'aucun virage reconnu','aucune ligne','circuit ouvert','fichier incomplet','fichier vide','format inconnu','ligne illisible','table incomplete'}) do clean('lignes alternatives: aucune pour ce circuit ('..why..')') end
end
-- Relecture de la nuit du 23 décembre : dépassement fait au vert par le pilote automatique, puis VSC et volant repris par le joueur
-- avec cette voiture juste derrière lui : jamais « rendez la place », jamais de pénalité.
tests.LOCK_NO_PENALTY_FOR_THE_AUTOPILOT_220T=function()
 local I=require('src/incidents'); local up=I.update; local neutral=false
 I.update=function(t,...) local r={up(t,...)}; if neutral then t.neutral=true; t.neutralMode='vsc' end; return unpack(r) end
 local function run(before)
  neutral=false; local e,f=F.scene('C',3); e.profiles.C.playerPenalties=true; e.p.playerPenalties=true; e.profiles.C.deltaTolerance=5; f.started=true; f.leaderLaps=5; for k=1,3 do f.cars[k].lap=5 end
  local z=20000; local function step(sec,rel) for _=1,math.floor(sec*10+0.5) do z=z+100/36; F.place(f,1,z,100,0); F.place(f,2,z+rel,100,3); F.place(f,3,z+3000,100,0); F.tick(e,f,0.1) end end
  local function who(human) f.player=human and 1 or 0; f.view=human and 0 or 1; f.cars[1].player=human; f.cars[1].control=not human; f.cars[1].autopilot=not human end
  who(true); step(3,25); who(false); neutral=before; if before then step(3,25) end; neutral=false
  for k=1,20 do step(0.1,25-50*k/20) end; step(4,-25); neutral=true; step(4,-25); who(true); local asked=0
  for _=1,140 do step(0.1,-25); if (e.penalties.giveBack or 0)>0 then asked=asked+1 end end
  return e.penalties.requestId,asked
 end
 local ok,err=pcall(function()
  for _,before in ipairs({false,true}) do local count,asked=run(before); assert(count==0 and asked==0,'passed by the autopilot under green, wheel taken back under VSC: nothing owed ('..count..' penalties, '..asked..')') end
 end)
 I.update=up; assert(ok,err)
end
-- Même relecture : coupure des gaz décidée et retenue près de la ligne, puis nouvelle séance ou course relancée : jamais écrite.
tests.LOCK_HELD_PENALTY_ENDS_WITH_THE_SESSION_220T=function()
 local Applier,Caps,P=require('src/applier'),require('src/caps'),require('src/penalties'); local real=Caps.call; local writes={}
 Caps.call=function(_,name,_,value) writes[#writes+1]=name..' '..tostring(value); return true end
 local ok,err=pcall(function()
  for _,how in ipairs({'session','race'}) do
   local me={spline=0.95,splineValid=true,speed=160/3.6,valid=true,lap=3,lapValid=true}; local f={online=false,replay=false,paused=false,player=1,cars={me},length=4286}
   local a={allowed=true,penaltyServed=0,caps={penalty={available=true}}}; local e=F.scene('C',2); local t=e.penalties; t.requestId=t.requestId+1; t.kind='slow'; t.seconds=5
   Applier.penalty(a,f,t); assert(#writes==0 and a.penaltyHeld==t.requestId,'scene: held near the line'); if how=='session' then P.reset(t) else P.newRace(t,{}) end
   me.spline=0.99; me.speed=0; me.lap=0; Applier.penalty(a,f,t); me.spline=0.1; me.speed=50; Applier.penalty(a,f,t); assert(#writes==0 and a.penaltyHeld==nil,how..': never written afterwards')
   t.requestId=t.requestId+1; t.seconds=5; Applier.penalty(a,f,t); assert(#writes==1,how..': a new one still works'); writes={}
  end
  -- Ligne d'arrivée après la position 0 de la trajectoire : elle attend que le compteur de tours change.
  local me={spline=0.97,splineValid=true,speed=45,valid=true,lap=3,lapValid=true}; local f={online=false,replay=false,paused=false,player=1,cars={me},length=7000}; local a={allowed=true,penaltyServed=0,caps={penalty={available=true}}}; local t={requestId=1,kind='slow',seconds=5}
  Applier.penalty(a,f,t); me.spline=0.005; Applier.penalty(a,f,t); assert(#writes==0,'past position 0 but before the line: still held'); me.lap=4; Applier.penalty(a,f,t); assert(#writes==1,'line crossed: written')
  -- Dernier virage lent avant la ligne.
  writes={}; me.spline=1-300/7000; me.speed=25; me.lap=5; t.requestId=2; Applier.penalty(a,f,t); assert(#writes==0,'slow last corner 300 m before the line: held')
  -- Deuxième relecture : compteur de tours resté à 0 au départ (écrite 500 m après la ligne), et circuit très court (un tiers du tour au plus).
  writes={}; a={allowed=true,penaltyServed=0,caps={penalty={available=true}}}; me.lap=0; me.spline=0.99; me.speed=30; t.requestId=3; Applier.penalty(a,f,t); assert(#writes==0,'grid, just before the line: held'); me.spline=0.03; Applier.penalty(a,f,t); assert(#writes==0,'just past it: still held'); me.spline=0.08; Applier.penalty(a,f,t); assert(#writes==1,'500 m later at the latest, even if the lap counter did not move')
  writes={}; f.length=390; me.lap=2; me.spline=0.5; t.requestId=4; Applier.penalty(a,f,t); assert(#writes==1,'very short track: never held for more than a third of the lap')
 end)
 Caps.call=real; assert(ok,err)
end
-- Relecture de la nuit du 23 décembre : table des écarts d'une ligne rangée par distance (points du fichier espacés irrégulièrement).
tests.LOCK_LINE_TABLE_FOLLOWS_DISTANCE_220T=function()
 local Lines=require('src/lines'); local n,length=1000,5000; local l={}; local sum=0
 for i=0,n-1 do l[i]=sum; sum=sum+(i<300 and 2 or i<600 and 9 or 4.25) end; for i=0,n-1 do l[i]=l[i]*length/sum end
 local shift={}; for i=0,n-1 do shift[i]=2*math.sin(2*math.pi*l[i]/length*7) end
 local t=Lines.table(shift,n,2000,function(i) return l[i]/length end); local worst,old=0,0; local u=Lines.table(shift,n,2000)
 for m=0,length-1,3 do local real=2*math.sin(2*math.pi*m/length*7); worst=math.max(worst,math.abs(Lines.at(t,m/length)-real)); old=math.max(old,math.abs(Lines.at(u,m/length)-real)) end
 assert(worst<0.06,'offset read at the real distance: worst '..worst); assert(old>0.5,'scene: by point number, up to '..old..' m wrong')
end
-- Qualifications en jeu du 23 décembre 2026 : tour de 1:12,531 annulé par AC (coupe de piste), annoncé « nouveau meilleur tour ! ».
tests.LOCK_CANCELLED_LAP_IS_NEVER_A_RECORD_220T=function()
 local L=require('src/lang'); local H=require('src/hudinfo'); local e,f=F.scene('Q',3); f.started=true; local me=f.cars[f.player]; me.lap=1; me.bestLap=0; me.lastLap=0; F.tick(e,f,1)
 local function cross(last,valid,best) me.lap=me.lap+1; me.lastLap=last; me.lastLapValid=valid; me.bestLap=best; F.tick(e,f,0.5); return e.hud.lapDetail,e.hud.lapRecord end
 local detail,record=cross(72.531,false,72.531); assert(not record and detail==string.format(L.hudLapVoid,H.lapTime(72.531)),'cancelled lap: '..detail)
 local function strip() for k=1,e.hud.stripCount do local i=e.hud.strip[k]; if i.label==L.hudBest then return i.value end end return 'none' end
 F.tick(e,f,1); assert(strip()=='none','no best lap yet in the session line: '..strip())
 detail,record=cross(73.4,true,72.531); assert(record and detail==string.format(L.hudLapRecord,H.lapTime(73.4)),'first valid lap is the best one: '..detail); F.tick(e,f,1); assert(strip()==H.lapTime(73.4),'session line: '..strip())
 detail,record=cross(74,true,72.531); assert(not record and detail==string.format(L.hudLapDetail,H.lapTime(74),H.lapTime(73.4)),'slower lap: '..detail)
 -- Pilote automatique : AC marque chaque tour « coupé », même propre : jamais annoncé annulé ; en course non plus (le temps reste).
 me.autopilot=true; detail,record=cross(72.3,false,72.3); assert(record and detail==string.format(L.hudLapRecord,H.lapTime(72.3)),'autopilot lap: '..detail); me.autopilot=false
 detail,record=cross(72.1,true,72.1); assert(record and detail==string.format(L.hudLapRecord,H.lapTime(72.1)),'real record: '..detail)
 local e2,f2=F.scene('C',3); f2.started=true; f2.sessionLaps=9; local m2=f2.cars[f2.player]; m2.lap=1; m2.lastLap=0; m2.bestLap=0; F.tick(e2,f2,1); m2.lap=2; m2.lastLap=95; m2.bestLap=95; m2.lastLapValid=false; F.tick(e2,f2,0.5); assert(e2.hud.lapDetail==string.format(L.hudLapRecord,H.lapTime(95)),'race: as before, '..e2.hud.lapDetail)
 local h=e.hud; H.message(h,'Replay saved : ','file.acreplay','info',5,e.time); assert(h.msgTitle=='Replay saved' and h.msgText=='Replay saved · file.acreplay','no lone colon: '..h.msgText)
end
-- Course du 23 décembre 2026 (voiture de sécurité) : une IA qui doit rendre sa place à une voiture qui ne passe pas a tenu tout le
-- peloton à 32 km/h pendant 34 s. Mesuré sur 81 cas : 55 des 59 places rendues le sont en moins de 16 s.
tests.LOCK_PLACE_BACK_NEVER_HOLDS_THE_FIELD_220T=function()
 assert(K.aiGiveBackMax<=16,'place given back within 16 s, or never: '..K.aiGiveBackMax)
 local P=require('src/penalties'); local t=P.new(); t.ai.giveBack={}; assert(P.giveBackLimit(100,0,60,32,5)>=K.trafficMinSpeed,'scene: crawling speed')
end
-- Demande du pilote du 23 décembre 2026 (départs en jeu) : « une voiture qui est derrière une autre est trop prudente si ça ralentit
-- devant […] dès qu'il a de la place, il doit toujours passer ». Départ de Monza : 8 m derrière, même vitesse, pied levé, 4 m libres.
tests.LOCK_START_HELD_CAR_PULLS_OUT_220V=function()
 local D=require('src/director'); local e,f=F.scene('C',4); f.started=true; local g={offsetSign=-1}; local real=D.gate; local straight=900; local _
 local function car(w,gas) local a=f.cars[2]; a.leftWidth,a.rightWidth,a.leftAhead,a.rightAhead,a.leftAhead2,a.rightAhead2=w,w,w,w,w,w
  a.width=1.9; a.length=4.5; a.kmh=106; a.speed=106/3.6; a.splineLatValid=true; a.splineLat=0; a.gas=gas or 0.14; a.brake=0; a.name='A'; f.cars[3].width=1.9; f.cars[3].name='B'; f.cars[3].brake=0; f.cars[4].width=1.9; return a end
 local function fresh() local s=e.states[2]; s.offset=0; s.zone={maxOffset=1}; s.sdKey=nil; s.sdOn=false; s.lane=0; s.laneActive=false; s.sdHeldAt=nil; return s end
 local function row(sa,extra,left,right) local r={count=1,front=1,left=left or false,right=right or false,neighbors={{index=3,long=12.5,lat=0,gap=8,sa=sa}}}; if extra then r.count=2; r.neighbors[2]=extra end; return r end
 local function run(a,s,r,t0) local off; for k=0,8 do off=D.startDodge(e,s,a,r,g,f,t0+k*0.1,2,7,0) end return off,s.sdOn end
 local ok,err=pcall(function()
  D.gate=function() return straight end
  local a=car(6); local off,on=run(a,fresh(),row(-1),100); assert(on and math.abs(off)>0.3,'held, same speed, room: pulls out ('..tostring(off)..')')
  _,on=run(car(6,1),fresh(),row(-1),200); assert(not on,'flat out behind it: nothing holds it, stays')
  _,on=run(car(6),fresh(),row(-20),300); assert(not on,'the car ahead pulls away: stays')
  straight=50; _,on=run(car(6),fresh(),row(-1),400); assert(not on,'braking 50 m ahead: stays'); straight=900
  a=car(6); f.cars[3].brake=0.6; _,on=run(a,fresh(),row(-1),500); assert(on,'the car ahead slows down on the straight: goes round it'); f.cars[3].brake=0
  -- Journaux de cinq départs du 23 décembre : 6 déboîtements sur 7 finis « freinage » en 0,0 à 0,4 s, puis plus aucun.
  local function push(a,s,r,t0,brake) for k=0,8 do D.startDodge(e,s,a,r,g,f,t0+k*0.1,2,7,k>=4 and brake or 0) end return s.sdOn,s.sdPast end
  local past; on,past=push(car(6),fresh(),row(-1),520,0.5); assert(on and not past,'a dab of brake behind a car, corner far away: keeps pulling out')
  straight=50; on,past=push(car(6),fresh(),row(20),540,0.5); assert(not on and past,'real braking for the first corner: over for this start'); straight=900
  _,on=run(car(6),fresh(),row(-1,{index=4,long=0,lat=-2.5,gap=-4,sa=0},true,true),600); assert(not on,'both sides taken: stays')
  _,on=run(car(2.5),fresh(),row(-1),700); assert(not on,'narrow track: stays')
  -- Red Bull Ring, 23 décembre : deux files à 6-7 m, voiture de l'autre file à hauteur : passe entre les deux ; à 4,5 m, reste.
  local s=fresh(); a=car(7); off,on=run(a,s,row(-1,{index=4,long=1,lat=-6.4,gap=-3,sa=0},true,true),720); assert(on and off>0.3,'two files 6.4 m apart: goes between them ('..tostring(off)..')')
  s.offset=0; s.filtered=0; s.velocity=0; s.blocked=0; for k=1,30 do local t=721+k/60; local want=D.startDodge(e,s,a,row(-1,{index=4,long=1,lat=-6.4,gap=-3,sa=0},true,true),g,f,t,2,8,0); D.lateral(s,want,row(-1,{index=4,long=1,lat=-6.4,gap=-3,sa=0},true,true),a,e.run or e.profile,g,1/60,t) end
  assert(s.offset>0.02,'and really moves there ('..tostring(s.offset)..')')
  _,on=run(car(7),fresh(),row(-1,{index=4,long=1,lat=-4.5,gap=-3,sa=0},true,true),740); assert(not on,'two files 4.5 m apart: stays')
  -- Remarque du pilote : deux voitures ralentissent devant, une dans chaque file, la suivante de sa file décalée d'un mètre : au milieu.
  -- Bord de piste tout près de sa file.
  a=car(9); a.rightWidth,a.rightAhead,a.rightAhead2=3,3,3; s=fresh(); local r=row(-1,nil,false,false); r.count=3; r.neighbors[2]={index=4,long=11,lat=-6.8,gap=6.5,sa=-1}; r.neighbors[3]={index=5,long=17,lat=-1.0,gap=12.5,sa=-2}
  f.cars[5]=f.cars[5] or f.cars[4]; local y=D.dodgeLane(f,r,a,g,0,nil); assert(y and y>=1+2.5-1e-6 and y<=6.8-2.5+1e-6,'aims between the two files ('..tostring(y)..')')
  -- Départ du 23 décembre à 11 h 33 : côté dit occupé par la voiture en diagonale 9 m plus loin : 6 abandons sur 6.
  r.right=true; r.neighbors[2].long=9; y=D.dodgeLane(f,r,a,g,0,nil); assert(y and y>3.4,'side flagged by a car diagonally ahead: still goes between ('..tostring(y)..')'); r.neighbors[2].long=11
  r.neighbors[2].lat=-5.5; y=D.dodgeLane(f,r,a,g,0,nil); assert(not y or y<0 or y>5.5,'no room between them: never aims there ('..tostring(y)..')')
  e.incidents.neutral=true; _,on=run(car(6),fresh(),row(-1),800); assert(not on,'neutralisation: stays'); e.incidents.neutral=false
 end); D.gate=real; assert(ok,err)
end
-- Décision du pilote du 23 décembre 2026 (questionnaire, « Attaquer la fautive ») : une faute ou un accident devant n'est pas une raison de
-- lever le pied : rythme gardé si la trajectoire est libre, attaque de la voiture en difficulté, les autres jamais doublées sous jaune.
tests.LOCK_CAR_IN_TROUBLE_IS_ATTACKED_220V=function()
 local D=require('src/director'); local e,f=F.scene('C',4); f.started=true; f.length=4000; local inc=e.incidents; local p=e.run or e.profile
 local a,b=f.cars[2],f.cars[3]; a.spline=0.5; a.splineValid=true; a.splineLatValid=true; a.splineLat=0; a.width=2
 b.spline=0.55; b.splineValid=true; b.valid=true; b.pit=false; b.width=2; b.lineLatValid=false; b.splineLatValid=true; b.kmh=0
 for j=1,f.count do if j>3 or j==1 then f.cars[j].spline=0.1; f.cars[j].splineValid=true end end
 local oldCount,old=inc.zoneCount,inc.zones[1]; inc.zoneCount=1; inc.zones[1]={slot=3,spline=0.55,onTrack=true}; inc.cars[3].incident=true; inc.neutral=false; inc.red=false
 local function clear(lat) b.splineLat=lat; return (D.culpritClear(e,a,f,2,p)) end
 assert(clear(5) and clear(-4),'car stopped off the line: pace kept')
 assert(not clear(0) and not clear(2.5),'car on or near the line: slows down as before')
 b.splineLatValid=false; assert(not clear(5),'position unknown: slows down as before'); b.splineLatValid=true
 a.splineLat=4.5; b.spline=0.51; assert(not clear(5),'it is on the side we are driving on, 40 m ahead: slows down'); a.splineLat=0; b.spline=0.55
 inc.neutral=true; assert(not clear(5),'safety car: never'); inc.neutral=false; inc.red=true; assert(not clear(5),'red flag: never'); inc.red=false
 -- En difficulté : incident, roues dehors, glisse, inattention ; une voiture saine et lente ne l'est pas.
 local s=e.states[3]; inc.cars[3].incident=false; inc.cars[3].trouble=false; b.offtrack=false; b.wheelsOut=0; b.slip=0; s.lapseUntil=0; b.kmh=90
 local function bad() return D.troubled(e,f,3,100) end
 assert(not bad(),'healthy slow car: no'); b.wheelsOut=2; assert(bad(),'two wheels off'); b.wheelsOut=0; b.slip=14; assert(bad(),'sliding'); b.slip=0; s.lapseUntil=101; assert(bad(),'driving error'); s.lapseUntil=0; b.offtrack=true; assert(bad(),'off the track'); b.offtrack=false; b.pit=true; b.slip=14; assert(not bad(),'in the pits: no'); b.pit=false; b.slip=0
 inc.zoneCount=oldCount; inc.zones[1]=old
end
-- Remarque du pilote du 23 décembre 2026 : « la voiture ralentit dans des virages, on ne sait pas pourquoi ». Grande courbe de Monza au
-- premier tour : plafond fixe de 180 km/h là où une GT passe à fond. Plafond selon le rayon, jamais sous 180.
tests.LOCK_FAST_BEND_CAP_FOLLOWS_RADIUS_220V=function()
 local Snap=require('src/snapshot'); local old=ac.trackProgressToWorldCoordinateTo; local oldVec=rawget(_G,'vec3'); rawset(_G,'vec3',function() return {x=0,y=0,z=0} end)
 local function track(radius) -- 100 m droits puis un arc
  ac.trackProgressToWorldCoordinateTo=function(p,out) local m=(p%1)*4000; if m<100 then out.x=m; out.y=0; out.z=0 else local g=math.min((m-100)/radius,2.5); out.x=100+radius*math.sin(g); out.y=0; out.z=radius*(1-math.cos(g)) end; return true end
 end
 local function cap(radius) track(radius); local r=Snap.bendRadius(0,4000,125); return r and 3.6*math.sqrt(K.coldInsideLat*r) or nil,r end
 local ok,err=pcall(function()
  local v,r=cap(300); assert(r and r>255 and r<345 and r>K.coldInsideRadius,'gentle fast bend, radius 300 m: no cap at all, F1 or GT ('..tostring(r)..')')
  v,r=cap(150); assert(r and r>125 and r<175 and r<K.coldInsideRadius and v<K.coldInsideKmh and v>=K.coldInsideSlowKmh,'Abbey-like bend, radius 150 m: 180 km/h kept ('..tostring(r)..')')
  v=cap(40); assert(v and v<K.coldInsideSlowKmh,'hairpin: the AI brakes by itself, no cap')
  ac.trackProgressToWorldCoordinateTo=function(p,out) out.x=(p%1)*4000; out.y=0; out.z=0; return true end; assert(Snap.bendRadius(0,4000,125)==nil,'straight or unreadable: as before (180 km/h)')
 end); rawset(_G,'vec3',oldVec); ac.trackProgressToWorldCoordinateTo=old; assert(ok,err)
end
-- Demande du pilote du 23 décembre 2026 (départ de 11 h 40) : « à 1,50 m ou 2 m de la voiture, il freinait ; tant qu'il n'est pas à 10 cm, on
-- accélère tout le temps à fond, encore trop d'anticipation ». Prudence envoyée à AC pendant le départ : 1,15 à 1,38, pied à 0,1-0,3.
tests.LOCK_START_FLAT_OUT_TO_FIRST_CORNER_220V=function()
 local D=require('src/director'); local e,f=F.scene('C',4); f.started=true; e.launchStanding=true; e.fl=e.fl or {}; local real=D.gate; local far=900
 local a=f.cars[2]; a.kmh=100; a.speed=100/3.6; a.lap=0; local s=e.states[2]; s.softStyle=nil; s.startOpenKey=nil
 local function row(gap,ttc) return {front=1,count=1,neighbors={{index=3,gap=gap,ttc=ttc,long=gap+4.5,lat=0,sa=5}}} end
 local ok,err=pcall(function()
  D.gate=function() return far end
  assert(D.startOpen(e,s,a,row(1.5,1.1),f,10,2,true),'1.5 m behind, first corner far away: flat out')
  assert(not D.startOpen(e,s,a,row(0.3,0.2),f,10.1,2,true),'about to touch: AC keeps its distance')
  assert(D.startOpen(e,s,a,row(1.5,1.1),f,10.2,2,true),'and flat out again')
  assert(not D.startOpen(e,s,a,row(1.5,1.1),f,10.3,2,false),'yellow, neutralisation, avoiding a car: no')
  s.softStyle=true; assert(not D.startOpen(e,s,a,row(9,9),f,10.4,2,true),'soft start: unchanged'); s.softStyle=nil
  a.lap=1; assert(not D.startOpen(e,s,a,row(9,9),f,10.5,2,true),'second lap: never'); a.lap=0
  far=40; assert(not D.startOpen(e,s,a,row(9,9),f,11,2,true),'braking point 40 m ahead: normal caution back'); far=900
  assert(not D.startOpen(e,s,a,row(9,9),f,12,2,true),'over for this start')
 end); D.gate=real; assert(ok,err)
end
-- Remarque du pilote du 23 décembre 2026 (départ de 11 h 46) : « au premier virage ça ralentissait, elle restait derrière les autres voitures
-- alors qu'elle avait la possibilité de passer sur le côté et de doubler ». Journal : IA à 5 m derrière, 86 km/h, pied à 0,04, 3 m libres.
tests.LOCK_FIRST_CORNER_QUEUE_GOES_ROUND_220V=function()
 local D=require('src/director'); local e,f=F.scene('C',4); f.started=true; e.launchStanding=true; e.incidents.neutral=false; e.incidents.red=false; local g={offsetSign=-1}
 local a=f.cars[2]; a.width=1.9; a.length=4.5; a.name='A'; a.kmh=86; a.speed=86/3.6; a.gas=0.04; a.brake=0; a.corner=0.88; a.splineLatValid=true; a.splineLat=0; f.cars[3].width=1.9; f.cars[3].name='B'; f.cars[4].width=1.9
 local function width(l,r) a.leftWidth,a.leftAhead,a.leftAhead2=l,l,l; a.rightWidth,a.rightAhead,a.rightAhead2=r,r,r end
 local s=e.states[2]; local function fresh() s.offset=0; s.zone=nil; s.yellow=false; s.qsKey=nil; s.qsOn=false; s.lane=0; s.laneActive=false; s.startOpenOffAt=100 end
 local function row(extra) local r={count=1,front=1,left=false,right=false,neighbors={{index=3,long=9.5,lat=0,gap=5,sa=-1}}}; if extra then r.count=2; r.neighbors[2]=extra end return r end
 local function run(r,t0,n) local off; for k=0,(n or 5) do off=D.queueSide(e,s,a,r,g,f,t0+k*0.1,2) end return s.qsOn,off end
 width(6,1.6); fresh(); local on,off=run(row(),101); assert(on and off and math.abs(off)>0.3 and s.laneActive,'held in the queue, room on one side: goes alongside ('..tostring(off)..')')
 on=run(row({index=4,long=1,lat=-2.4,gap=-3,sa=0}),102); assert(not on,'the lane closes: back on its line, never into a car')
 fresh(); on=run(row({index=4,long=1,lat=-2.6,gap=-3,sa=0}),103); assert(not on,'a car already there: stays')
 fresh(); a.corner=0.2; on=run(row(),104); assert(not on,'full lock: never starts there'); a.corner=0.88
 fresh(); a.gas=1; on=run(row(),105); assert(not on,'flat out: nothing holds it'); a.gas=0.04
 fresh(); s.yellow=true; on=run(row(),106); assert(not on,'yellow: no')
 -- Même jour : « dans tous les virages […] il pourrait se faufiler sur le côté ; tant qu'il est sur la piste, il faut qu'il passe ».
 f.cars[3].kmh=84; s.freePace=100/3.6; fresh(); s.qsNext=0; on=run(row(),130,7); assert(on,'any lap, front 16 km/h under our own pace: goes round it')
 s.freePace=88/3.6; fresh(); s.qsNext=0; on=run(row(),140,7); assert(not on,'front at our own pace: stays, nothing to gain')
 s.freePace=100/3.6; fresh(); s.qsNext=0; f.cars[3].player=true; on=run(row(),150,7); assert(not on,'never this way on the player'); f.cars[3].player=false
 fresh(); s.qsNext=0; run(row(),160,7); on=run(row(),169.5,1); assert(not on,'eight seconds at most, then it drops back'); s.freePace=0
 fresh(); width(2.4,1.6); on=run(row(),107); assert(not on,'narrow track: stays')
end
-- Règle de référence du pilote (23 décembre 2026) : « les IA sont toujours accélérées à fond, sauf pour les virages, et sauf si elles sont à
-- moins de dix centimètres d'une autre voiture ».
tests.LOCK_RACE_FLAT_OUT_220V=function()
 local D=require('src/director'); local e,f=F.scene('C',4); f.started=true; e.fl=e.fl or {}; f.player=1; local real=D.gate; local far=900
 local a=f.cars[2]; a.kmh=180; a.speed=50; a.pit=false; local s=e.states[2]
 local function row(gap,ttc,who) return {front=1,count=1,neighbors={{index=who or 3,gap=gap,ttc=ttc,long=gap+4.5,lat=0,sa=5}}} end
 local ok,err=pcall(function()
  D.gate=function() return far end
  assert(D.flatOut(e,s,a,row(3,2),f,10,2,true,0),'3 m behind another car, next braking far away: flat out')
  assert(D.flatOut(e,s,a,{front=0,count=0,neighbors={}},f,10,2,true,0),'nobody ahead: flat out')
  assert(not D.flatOut(e,s,a,row(0.2,0.1),f,10,2,true,0),'about to touch: no')
  assert(not D.flatOut(e,s,a,row(3,0.6),f,10,2,true,0) and D.flatOut(e,s,a,row(1,1),f,10,2,true,0),'closing in fast on its bumper: eases before the radar has to brake; at the same pace, 1 m: flat out')
  assert(not D.flatOut(e,s,a,row(3,2,1),f,10,2,true,0),'behind the player: unchanged')
  assert(not D.flatOut(e,s,a,row(3,2),f,10,2,false,0),'flag, yielding, avoiding: unchanged')
  assert(not D.flatOut(e,s,a,row(3,2),f,10,2,true,0.5),'braking itself: unchanged')
  f.cars[3].brake=0.6; assert(not D.flatOut(e,s,a,row(3,2),f,10,2,true,0),'the car right ahead brakes: margin kept'); f.cars[3].brake=0
  far=30; assert(not D.flatOut(e,s,a,row(3,2),f,10,2,true,0),'braking point 30 m ahead at 180 km/h: normal caution')
 end); D.gate=real; assert(ok,err)
end
-- Départ du 23 décembre 2026 à 11 h 55 : la voiture du pilote se glisse entre deux autres ; radar avant à 3 m, 15 km/h de plus : elle freine
-- et n'y va pas (« au dernier moment il a ralenti, il n'est pas passé alors qu'il avait la place »).
tests.LOCK_RADAR_LETS_IT_THROUGH_220V=function()
 local D=require('src/director'); local e,f=F.scene('C',4); local s=e.states[2]; local a=f.cars[2]; a.width=2; f.cars[3].width=2
 s.sdOn=true; s.qsOn=false; assert(D.goingRound(s,a,f,{index=3,lat=-0.8},0.7),'going round it, 3 m, 15 km/h faster: the radar lets it go')
 assert(not D.goingRound(s,a,f,{index=3,lat=-0.8},0.2),'about to hit it: the radar brakes')
 assert(D.goingRound(s,a,f,{index=3,lat=-2.1},0.2),'already beside it: nothing to hit')
 s.sdOn=false; assert(not D.goingRound(s,a,f,{index=3,lat=-0.8},0.7),'not going round it: radar as before'); s.qsOn=true; assert(D.goingRound(s,a,f,{index=3,lat=-0.8},0.7),'leaving the queue in a corner: same'); s.qsOn=false
 s.startOpen=true; assert(D.goingRound(s,a,f,{index=3,lat=-2.2},0.5) and not D.goingRound(s,a,f,{index=3,lat=-1.5},0.5),'flat out, one car width aside: nothing to hit'); s.startOpen=false
end
-- F1 à Monza, 23 décembre 2026 à 15 h 07 (le pilote : « la voiture s'est mise à ralentir et a laissé passer la voiture de derrière, alors
-- qu'il n'y avait aucun obstacle devant, elle aurait dû rester à fond ») : 7 F1 tenues à 234 km/h à l'intérieur de la grande courbe.
tests.LOCK_GENTLE_FAST_BEND_NEVER_LIFTED_220W=function()
 local D=require('src/director'); local Snap=require('src/snapshot'); local ti,ta,br,ra=Snap.turnInfo,Snap.trackAcross,Snap.bendRadius,Snap.reverseAfter; local radius=300
 Snap.turnInfo=function() return 1,100,0.46 end; Snap.trackAcross=function() return 0.57 end; Snap.bendRadius=function() return radius end; Snap.reverseAfter=function() return 0 end
 local function lifted(r)
  radius=r; local e,f=F.scene('C',3); e.g.offsetSign=-1; if e.runtimeG then e.runtimeG.offsetSign=-1 end; f.started=true
  F.place(f,1,-3000,100); F.place(f,3,3000,100); local a=F.place(f,2,100,215); a.lap=0; local s=e.states[2]; s.coldInsideAt=nil
  D.coldInsideCap(e,2,s,10,0.2); return s.coldInside==true
 end
 local ok,err=pcall(function()
  assert(lifted(150),'Abbey-like bend, radius 150 m, inside on cold tyres: still lifts (LOCK_COLD_INSIDE_LIFT_2081)')
  assert(not lifted(300),'gentle bend, radius 300 m: stays flat out')
  assert(not lifted(K.coldInsideRadius+1) and lifted(K.coldInsideRadius-1),'the limit is K.coldInsideRadius')
 end); Snap.turnInfo,Snap.trackAcross,Snap.bendRadius,Snap.reverseAfter=ti,ta,br,ra; assert(ok,err)
end
-- Demande du pilote du 23 décembre 2026 (15 h 07) : « c'est souvent en sortie de virage qu'il ralentit et qu'il hésite. Sortie de virage,
-- c'est plein gaz ». Plancher de prudence de virage (LOCK_CORNER_GRIP_GUARD_164) levé seulement quand la voiture se redresse sans glisser.
tests.LOCK_CORNER_EXIT_FULL_THROTTLE_220W=function()
 local D=require('src/director'); local real=D.gate
 local function run(y0,y1,v0,v1,slip) -- lacet puis vitesse, du milieu du virage à sa sortie
  local e,f=F.scene('C',3); f.started=true; f.player=1; local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0
  E.changed(e); F.tick(e,f,0.2); local a
  for k=1,150 do local w=k/150; F.place(f,1,-3000,100); F.place(f,3,3000,100); a=F.place(f,2,0,v0+(v1-v0)*w,0); a.yawRate=y0+(y1-y0)*w; a.baseLevel=0.9; a.slip=slip or 0; a.gas=1; a.brake=0; F.tick(e,f,1/60) end
  return e.commands[2].caution,a.corner,e.states[2]
 end
 local ok,err=pcall(function()
  D.gate=function() return 900 end
  local c,k,s=run(0.55,0.4,45,75); assert(s.flatOn and k<0.4,'slow corner exit: the corner value alone says mid-corner ('..tostring(k)..')')
  assert(c<0.65,'picking up speed, bend opening: full throttle caution ('..c..')')
  c,k=run(0.4,0.4,60,60); assert(c>=0.8-1e-6 and k<K.passCornerC,'steady in the corner: grip floor kept ('..c..')')
  c=run(0.3,0.5,70,50); assert(c>=0.8-1e-6,'corner tightening, slowing: grip floor kept ('..c..')')
  c=run(0.35,0.5,60,86); assert(c>=0.8-1e-6,'gaining speed but same bend, mid-corner: grip floor kept ('..c..')')
  c=run(0.55,0.4,45,75,K.mistakeSlip); assert(c>=0.8-1e-6,'sliding on the way out: grip floor kept ('..c..')')
 end); D.gate=real; assert(ok,err)
end
-- MX-5 au Red Bull Ring, 23 décembre 2026 à 15 h 14 (le pilote : « il est resté à la queue leu leu derrière une voiture alors qu'il aurait
-- pu se décaler sur la droite et la doubler à l'intérieur ») : 164 -> 144 km/h avant le freinage, la voiture de devant restant à 163.
tests.LOCK_FLAT_OUT_UNTIL_BRAKING_220W=function()
 local D=require('src/director'); local e,f=F.scene('C',4); f.started=true; e.fl=e.fl or {}; f.player=1; local real=D.gate; local far=70
 local a=f.cars[2]; a.kmh=164; a.speed=45.5; a.pit=false; a.width=1.7; local s=e.states[2]; for j=1,4 do f.cars[j].brake=0 end
 local function row(...) return {front=1,count=select('#',...),neighbors={...}} end
 local function car(who,gap,lat,ttc) return {index=who,gap=gap,long=gap+4,lat=lat,ttc=ttc or 9,sa=0} end
 local ok,err=pcall(function()
  D.gate=function() return far end; a.lap=1
  assert(D.flatOut(e,s,a,row(car(3,6,-2.9)),f,10,2,true,0),'6 m ahead but 3 m aside, 1.5 s before braking: foot down')
  far=0; assert(D.flatOut(e,s,a,row(car(3,6,-2.9)),f,10,2,true,0),'nothing in line: until its own braking'); assert(not D.flatOut(e,s,a,row(car(3,6,-2.9)),f,10,2,true,0.5),'own braking: over')
  far=70; assert(D.flatOut(e,s,a,row(car(3,10,-0.5)),f,10,2,true,0),'car in line, same speed, 1.5 s before braking: foot down')
  far=30; assert(not D.flatOut(e,s,a,row(car(3,10,-0.5)),f,10,2,true,0),'car in line, braking point 0.7 s ahead: margin back')
  far=70; assert(not D.flatOut(e,s,a,row(car(3,6,-2.9),car(4,15,0.2,0.5)),f,10,2,true,0),'the next one is in line and caught fast: margin back')
  f.cars[3].brake=0.6; assert(not D.flatOut(e,s,a,row(car(3,10,-0.5)),f,10,2,true,0),'car in line on the brakes: margin back'); assert(D.flatOut(e,s,a,row(car(3,10,-2.9)),f,10,2,true,0),'beside, on the brakes: nothing to hit'); f.cars[3].brake=0
  assert(not D.flatOut(e,s,a,row(car(1,6,-2.9)),f,10,2,true,0),'the player ahead: as before')
  -- GT au Red Bull Ring, 23 décembre à 16 h 11 : file ralentie 72 m devant, 90 km/h plus lente : trois chocs en chaîne.
  local slow=car(4,72,3.5); slow.sa=90; assert(not D.flatOut(e,s,a,row(car(3,20,-2.9),slow),f,10,2,true,0),'queue already slowed down 72 m ahead: margin back in time')
  slow.sa=30; assert(D.flatOut(e,s,a,row(car(3,20,-2.9),slow),f,10,2,true,0),'a car 72 m ahead, 30 km/h slower: room enough, foot down')
  local side=car(3,5,-2.9); side.sa=40; assert(D.flatOut(e,s,a,row(side),f,10,2,true,0),'slower car right beside its path: nothing to hit, foot down')
  a.lap=0; s.startOpenKey=nil; assert(not D.flatOut(e,s,a,row(car(3,6,-2.9)),f,10,2,true,0),'start, before the first corner: as validated')
  e.launchStanding=true; s.startOpenKey=(e.startedAt or 0)+(e.launchAt or 0); s.startOpenOffAt=5; assert(not D.flatOut(e,s,a,row(car(3,6,-2.9)),f,10,2,true,0),'in the first corner: as validated')
  assert(D.flatOut(e,s,a,row(car(3,6,-2.9)),f,5+K.qsTime+1,2,true,0),'first corner behind: the rule applies on lap one too')
 end); D.gate=real; assert(ok,err)
end
-- Remarques du pilote du 23 décembre 2026 (15 h 24 et 15 h 25, MX-5) : « il n'y a que deux lignes, mais on peut mettre au moins trois
-- voitures côte à côte largement » ; « s'il y a un trou de libre quelque part sur la piste, il faut toujours qu'il le prenne ; si ça
-- commence à bouchonner devant, il faut toujours prendre un espace libre sur les côtés ». Replay : files à 0 et +4 m, route de 1,3 m à
-- gauche et 11,3 m à droite, 60 km/h, 6,5 m derrière, personne ne prend les 7 m libres (côté compté pour 6 m au plus).
tests.LOCK_PACK_USES_THE_WHOLE_ROAD_220W=function()
 local D=require('src/director'); local e,f=F.scene('C',4); f.started=true; e.launchStanding=true; e.incidents.neutral=false; e.incidents.red=false; local g={offsetSign=1}; local p=e.run
 local gate,inside=D.gate,D.insideSideTest; local dist=0; local a=f.cars[2]; for j=2,4 do f.cars[j].width=1.7; f.cars[j].length=3.9; f.cars[j].name='V'..j end
 a.kmh=60; a.speed=60/3.6; a.gas=0.05; a.brake=0; a.corner=0.95; a.yawRate=0; a.splineLatValid=true
 local function width(l,r) a.leftWidth,a.leftAhead,a.leftAhead2=l,l,l; a.rightWidth,a.rightAhead,a.rightAhead2=r,r,r end
 local s=e.states[2]; local function fresh(y) a.splineLat=y; s.offset=y/11.3; s.zone=nil; s.yellow=false; s.qsKey=nil; s.qsOn=false; s.qsNext=0; s.lane=0; s.laneActive=false; s.startOpenOffAt=100 end
 -- Deux voitures devant : une dans la même file, une dans l'autre (lat : positif vers la gauche de l'IA).
 local function row(behind) local r={count=2,front=1,left=false,right=false,neighbors={{index=3,long=10.5,lat=0,gap=6.6,sa=0},{index=4,long=11.5,lat=4,gap=7.6,sa=0}}}; if behind then r.count=3; r.neighbors[3]=behind end return r end
 local function run(r,t0) for k=0,7 do D.queueSide(e,s,a,r,g,f,t0+k*0.1,2,p) end return s.qsOn,s.qsAim end
 local ok,err=pcall(function()
  D.gate=function() return dist end; D.insideSideTest=function() return 0 end
  width(1.3,11.3); fresh(4); local on,aim=run(row(),101); assert(on and aim>=4+1.7+K.sdThree-1e-6 and aim<=11.3-1.7*0.5-K.sdEdge+1e-6,'second file, 7 m free on the right: opens a third one ('..tostring(aim)..')')
  fresh(4); on=run(row({index=4,long=-8.5,lat=-2.4,gap=4.6,sa=0}),102); assert(on,'a car 4.6 m behind on that side, same pace: room enough')
  fresh(4); on=run(row({index=4,long=-5,lat=-2.4,gap=1.1,sa=0}),103); assert(not on,'a car right behind on that side: stays')
  a.corner=0; a.yawRate=0.3; fresh(4); on=run(row(),104); assert(on,'jam in the corner, 60 km/h, grip to spare: goes round')
  a.yawRate=0.5; fresh(4); on=run(row(),105); assert(not on,'cornering hard: stays'); a.yawRate=0.3; a.kmh=90; a.speed=25; fresh(4); on=run(row(),106); assert(not on,'not a jam: stays'); a.kmh=60; a.speed=60/3.6; a.corner=0.95; a.yawRate=0
  -- Dégagement compté dans la largeur (40 m annoncés) : route de K.roadMax m en tout, jamais plus.
  width(1.3,40); assert(math.abs(D.sideCap(a,1,g)-(K.roadMax-1.3))<1e-9,'run-off counted in the width: the road stops at 14 m'); width(9,9); assert(D.sideCap(a,1,g)==K.reachSideMax,'never less than before')
  -- Intérieur pris ou inconnu, freinage pas commencé, voiture rattrapée : une autre place libre.
  width(6,7); a.kmh=160; a.speed=160/3.6; a.gas=1; s.freePace=160/3.6; dist=90; fresh(0); s.startOpenOffAt=nil; on=run(row(),107); assert(on,'approach, no inside: any free place'); a.brake=0.5; fresh(0); s.startOpenOffAt=nil; on=run(row(),108); assert(not on,'already braking, no inside: stays'); a.brake=0
 end); D.gate=gate; D.insideSideTest=inside; assert(ok,err)
end
-- Suite du même jour (15 h 55) : l'ordre était donné, puis figé par la règle « rien au freinage » : 2,8 m demandés, 0 m obtenus.
tests.LOCK_QUEUE_MOVES_WHILE_BRAKING_220W=function()
 local D=require('src/director'); local gate=D.gate
 local function run(brake,corner,yaw,kmh,slip)
  local e,f=F.scene('C',4); f.started=true; f.player=1; local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0
  E.changed(e); F.tick(e,f,0.2); local s=e.states[2]; local a,b
  for k=1,90 do
   F.place(f,1,-3000,100); F.place(f,4,3000,100); b=F.place(f,3,10.5,kmh,0); a=F.place(f,2,0,kmh,0)
   for _,c in ipairs({a,b}) do c.leftWidth,c.leftAhead,c.leftAhead2=6,6,6; c.rightWidth,c.rightAhead,c.rightAhead2=6,6,6; c.width=1.7; c.yawRate=yaw end
   a.gas=0.05; a.brake=brake; a.slip=slip or 0; a.splineLatValid=true; a.splineLat=0; F.tick(e,f,1/60)
  end
  return math.abs(s.offset),s
 end
 local ok,err=pcall(function()
  D.gate=function() return 0 end
  local off,s=run(0.5,1,0,60); assert((s.qsOn or s.state=='OVT_IN') and off>0.12,'jam, half brake: really moves aside ('..off..', '..tostring(s.holdWhy)..')')
  off=run(0.95,1,0,60); assert(off<0.02,'full braking: line held ('..off..')')
  off=run(0.5,1,0,60,K.mistakeSlip); assert(off<0.02,'sliding: line held ('..off..')')
  off=run(0.3,0,0.3,60); assert(off>0.12,'jam inside the corner, grip to spare: moves aside ('..off..')')
 end); D.gate=gate; assert(ok,err)
end
-- Départ des MX-5 du 23 décembre 2026 à 16 h 08 (le pilote : « il a ralenti plein de fois alors qu'il a eu beaucoup d'opportunités de passer
-- devant et de gagner des voitures avant le premier virage »). Journal : 117 km/h, demi-gaz, 7 m derrière une voiture qui s'éloigne de 6 km/h.
tests.LOCK_START_HALF_THROTTLE_PULLS_OUT_220W=function()
 local D=require('src/director'); local e,f=F.scene('C',4); f.started=true; e.launchStanding=true; e.incidents.neutral=false; e.incidents.red=false; local g={offsetSign=-1}; local gate=D.gate
 local a=f.cars[2]; for j=2,3 do f.cars[j].width=1.7; f.cars[j].length=3.9; f.cars[j].name='V'..j end; a.kmh=117; a.speed=32.5; a.brake=0; a.corner=0.91; a.splineLatValid=true; a.splineLat=-2.7
 a.leftWidth,a.leftAhead,a.leftAhead2=3.2,3.3,3; a.rightWidth,a.rightAhead,a.rightAhead2=9.7,9.7,9.9; local s=e.states[2]
 local function run(gap,sa,gas) s.offset=0; s.sdKey=nil; s.sdOn=false; s.yellow=false; s.softStyle=nil; a.gas=gas
  for k=0,8 do D.startDodge(e,s,a,{count=1,front=1,left=false,right=false,neighbors={{index=3,long=gap+3.9,lat=0.2,gap=gap,sa=sa}}},g,f,100+k*0.1,2,10+k*0.1,0) end return s.sdOn end
 local ok,err=pcall(function()
  D.gate=function() return 250 end
  assert(run(7,-6.5,0.51),'half throttle right behind, the car ahead drawing away because of it: pulls out')
  assert(not run(7,-6.5,1),'foot down: nothing holds it'); assert(not run(18,-6.5,0.51),'far behind a faster car: stays'); assert(not run(7,-20,0.51),'much faster car ahead: stays')
 end); D.gate=gate; assert(ok,err)
end
-- Accident du 23 décembre 2026 à 16 h 25 (le pilote : « il y a trop d'accidents, il faudrait qu'on arrive à les corriger »). Sortie du premier
-- virage : Lopez, 5 m sur le côté, se rabat devant Haulle, 14 km/h plus rapide ; jugé « à côté », le radar ne freine pas ; tête-à-queue.
tests.LOCK_CAR_CUTTING_ACROSS_IS_SEEN_220W=function()
 local D=require('src/director'); local e,f=F.scene('C',4); local s=e.states[2]; local a=f.cars[2]; a.width=2; f.cars[3].width=2; local clock=D.clock
 local function run(from,to,ttc) s.grFor=nil; s.grAt=nil; s.grRate=nil; s.startOpen=false; s.flatOn=true; s.sdOn=false; s.qsOn=false; local r
  for k=0,20 do D.clock=100+k/60; r=D.goingRound(s,a,f,{index=3,lat=from+(to-from)*k/20},ttc) end return r end
 local ok,err=pcall(function()
  assert(run(-2.6,-2.6,0.8),'beside it, holding its lane: the radar lets it go')
  assert(not run(-4.2,-2.6,0.8),'cutting across in front (5 m/s sideways): the radar sees it')
  assert(run(-2.6,-4.2,0.8),'moving away: lets it go'); assert(run(-4.2,-4.0,0.8),'drifting slowly, still a car apart: lets it go')
  local function ahead(gap,lat) return {count=1,neighbors={{index=3,long=gap+4.5,gap=gap,lat=lat}}} end
  assert(not D.clearAhead(ahead(5,0.4),a) and D.clearAhead(ahead(5,3),a) and D.clearAhead(ahead(K.exitClear+3,0),a) and D.clearAhead({count=0,neighbors={}},a),'corner exit: full throttle only when nobody is right ahead')
 end); D.clock=clock; assert(ok,err)
end
-- Course du 23 décembre 2026 à 16 h 24 : voiture du pilote réglée à 110 % dans le tableau des pilotes, sous pilote automatique : 13 km/h de moins
-- que les autres à 86 %. Réglage cherché une seule fois, quand elle était encore « au joueur ».
tests.LOCK_AUTOPILOT_CAR_KEEPS_ITS_OWN_LEVEL_220W=function()
 local Drivers=require('src/drivers'); local e,f=F.scene('C',4); f.started=true; local p=e.profiles.C; p.section_general=true; p.levelPct=86; p.paceSpreadPct=0; p.lapseEnabled=false; p.personalLineJitter=0
 e.drivers=Drivers.new('Moi=110,100,0.8'); for j=1,4 do f.cars[j].name='V'..j; f.cars[j].baseName='V'..j end; f.cars[2].name='Moi'; f.cars[2].baseName='Moi'
 f.cars[2].player=true; f.cars[2].control=false; E.changed(e); F.tick(e,f,0.2); assert(e.states[2].manual==nil,'human at the wheel: no AI setting')
 f.cars[2].player=false; f.cars[2].control=true; for _=1,60 do F.tick(e,f,1/30) end
 assert(e.states[2].manual and e.states[2].manual.lv==110,'autopilot: its own line of the drivers table'); assert(e.commands[2].level>e.commands[3].level+0.15,'faster than the others ('..e.commands[2].level..' / '..e.commands[3].level..')')
 f.cars[2].player=true; f.cars[2].control=false; F.tick(e,f,0.2); assert(e.states[2].manual==nil,'human again: dropped')
end
-- Départ du 23 décembre 2026 à 16 h 30 (le pilote : « encore un départ chaotique, il a hésité gauche-droite »). Journal : déboîte à droite à
-- 2,0 s, trajet fermé à 4,4 s, retour sur sa ligne.
tests.LOCK_START_NO_LEFT_RIGHT_220W=function()
 local D=require('src/director'); local e,f=F.scene('C',4); f.started=true; e.launchStanding=true; e.incidents.neutral=false; e.incidents.red=false; local g={offsetSign=-1}; local gate=D.gate
 local a=f.cars[2]; for j=2,4 do f.cars[j].width=1.9; f.cars[j].length=4.5; f.cars[j].name='V'..j end; a.kmh=100; a.speed=28; a.brake=0; a.gas=0.5; a.corner=1; a.splineLatValid=true; a.splineLat=0
 a.leftWidth,a.leftAhead,a.leftAhead2=4,4,4; a.rightWidth,a.rightAhead,a.rightAhead2=10,10,10; local s=e.states[2]; s.offset=0; s.sdKey=nil; s.sdOn=false; s.yellow=false; s.softStyle=nil
 local function row(...) return {count=select('#',...),front=1,left=false,right=false,neighbors={...}} end
 local ahead={index=3,long=11,lat=0,gap=6.5,sa=14}; local ok,err=pcall(function()
  D.gate=function() return 400 end; local off
  for k=0,8 do off=D.startDodge(e,s,a,row(ahead),g,f,100+k*0.1,2,3+k*0.1,0) end; assert(s.sdOn and off and off~=0,'pulls out')
  s.offset=off*0.8; a.splineLat=s.offset*(off<0 and 10 or 4); local held=s.offset
  -- Une voiture à sa hauteur des deux côtés : trajet fermé.
  local l,r={index=4,long=0,lat=-2.6,gap=-4,sa=0},{index=1,long=0,lat=2.6,gap=-4,sa=0}; for k=9,30 do off=D.startDodge(e,s,a,row({index=3,long=11,lat=0.4,gap=6.5,sa=0},l,r),g,f,100+k*0.1,2,3+k*0.1,0) end
  assert(not s.sdOn and off and math.abs(off-held)<1e-6 and s.laneActive,'way closed: keeps its place, no swing back ('..tostring(off)..' / '..held..')')
  s.yellow=true; off=D.startDodge(e,s,a,row(ahead),g,f,103.2,2,6.2,0); assert(off==nil,'yellow: back to normal driving'); s.yellow=false
 end); D.gate=gate; assert(ok,err)
end
-- Virage 3 du Red Bull Ring, 23 décembre 2026 à 16 h 31 (le pilote : « il aurait pu se positionner à l'intérieur, il s'est gardé à l'extérieur, du
-- coup il a perdu du temps »). Trace : 240 km/h, 31 m derrière une voiture à 182 km/h, freinage dans moins d'une seconde.
tests.LOCK_FAST_CAR_DIVES_EARLY_220W=function()
 local D=require('src/director'); local e,f=F.scene('C',4); f.started=true; e.incidents.neutral=false; e.incidents.red=false; local g={offsetSign=1}; local p=e.run; local gate,inside=D.gate,D.insideSideTest
 local a=f.cars[2]; for j=2,4 do f.cars[j].width=1.9; f.cars[j].length=4.5; f.cars[j].name='V'..j end; a.kmh=240; a.speed=240/3.6; a.gas=1; a.brake=0; a.corner=1; a.yawRate=0; a.splineLatValid=true; a.splineLat=0
 a.leftWidth,a.leftAhead,a.leftAhead2=2,2,2; a.rightWidth,a.rightAhead,a.rightAhead2=10,10,10; local s=e.states[2]
 local function run(gap,sa,extra) s.offset=0; s.zone=nil; s.yellow=false; s.qsKey=nil; s.qsOn=false; s.qsDive=nil; s.qsNext=0; s.lane=0; s.laneActive=false; s.startOpenOffAt=nil; s.freePace=240/3.6; a.brake=0
  local r={count=1,front=1,left=false,right=false,neighbors={{index=3,long=gap+4.5,lat=0,gap=gap,sa=sa}}}; if extra then r.count=2; r.neighbors[2]=extra end
  for k=0,7 do D.queueSide(e,s,a,r,g,f,100+k*0.1,2,p) end return s.qsOn,s.qsAim,r end
 local ok,err=pcall(function()
  D.gate=function() return 55 end; D.insideSideTest=function() return 1 end
  local on,aim,r=run(31,58); assert(on and aim>2.5,'58 km/h faster, 31 m behind, corner coming: already on the inside ('..tostring(aim)..')')
  a.brake=0.6; for k=8,16 do D.queueSide(e,s,a,r,g,f,100+k*0.1,2,p) end; assert(s.qsOn,'and stays there under braking')
  assert(not run(31,5),'same pace, 31 m behind: stays in the tow'); assert(not run(31,58,{index=4,long=1,lat=-3,gap=-3,sa=0}),'a car already on the inside: stays')
 end); D.gate=gate; D.insideSideTest=inside; assert(ok,err)
end
-- Accident du 23 décembre 2026 à 16 h 32 (le pilote : « encore un tête-à-queue juste avant le virage ») : Lopez « prend l'intérieur » du leader,
-- 8 m derrière, 22 km/h de plus, figé dans son axe par son propre freinage : choc à 20 km/h, tête-à-queue. Et l'enregistreur de l'essai.
tests.LOCK_ATTACKER_MOVES_WHILE_BRAKING_220W=function()
 local D=require('src/director'); local gate=D.gate
 local function run(brake,corner)
  local e,f=F.scene('C',4); f.started=true; f.player=0; local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0
  e.g.debugLog=true; E.changed(e); F.tick(e,f,0.2); local s=e.states[2]; f.view=2; if e.runtimeG then e.runtimeG.debugLog=true end; local at=s.offset
  for k=1,40 do
   F.place(f,1,-3000,100); F.place(f,4,3000,100); local b=F.place(f,3,12.5,160,0); local a=F.place(f,2,0,175,0); a.yawRate=corner and 0.5 or 0
   for _,x in ipairs({a,b}) do x.leftWidth,x.leftAhead,x.leftAhead2=6,6,6; x.rightWidth,x.rightAhead,x.rightAhead2=6,6,6 end
   a.brake=brake; a.gas=0; a.splineLatValid=true; a.splineLat=0; b.brake=brake
   s.state='OVT_IN'; s.target=3; s.targetSide=1; s.since=e.time-1; s.passStartAt=e.time-1; s.passName='V3'; s.confirm=0; F.tick(e,f,1/60)
  end
  return math.abs(s.offset-at),s,e
 end
 local ok,err=pcall(function()
  D.gate=function() return 0 end
  local off,s,e=run(0.5); assert(off>0.02,'attacking under braking: really moves aside ('..off..', '..tostring(s.holdWhy)..', '..s.state..')')
  off=run(0.95); assert(off<0.005,'full braking: line held ('..off..')')
  local n=0; for k=1,e.log.count do local x=e.log[k]; if x and tostring(x.message):find('suivi: ',1,true) then n=n+1 end end; assert(n>=1,'recorder: detailed log ticked, the driver car on autopilot ('..n..' of '..e.log.count..')')
 end); D.gate=gate; assert(ok,err)
end
-- Journal d'un joueur du 23 décembre 2026 (Beta 2.1.0, CSP 0.2.11) : une voiture accidentée reposée en piste, pose jamais vue sur elle, puis
-- « ODE INTERNAL ERROR 1 » et fermeture du jeu 8 s plus tard. Quatrième cas du même genre, toujours une ancienne version de CSP.
tests.LOCK_OLD_CSP_NEVER_REPOSITIONS_220W=function()
 local A=require('src/applier'); local notes={}; local version,code=ac.getPatchVersion,ac.getPatchVersionCode
 local ok,err=pcall(function()
  ac.getPatchVersion=function() return '0.2.11' end; ac.getPatchVersionCode=function() return 3459 end
  local function host() return {log={}, patchSeen='x'} end
  local old=host(); A.oldPatch(old,{missingCar='isAIUsingRainTyres',missingSim='isAltOnlineRace'}); assert(old.poseBroken==true,'old CSP: no car is ever put back on the track')
  local new=host(); A.oldPatch(new,{missingCar='',missingSim='isAltOnlineRace'}); assert(not new.poseBroken,'recent CSP: unchanged'); A.oldPatch(new,nil); assert(not new.poseBroken,'nothing read yet: unchanged')
 end); ac.getPatchVersion,ac.getPatchVersionCode=version,code; assert(ok,err)
end
-- Voiture du pilote à 84 %, en tête, 23 décembre 2026 à 16 h 39 : « l'IA qui est derrière a hésité plusieurs fois à doubler, il aurait pu doubler
-- avant ; il y a une grande file de bouchons derrière ». Journal : attaque lancée, 30 s dans l'aspiration, décalage voulu 0,00.
tests.LOCK_ATTACKER_IN_THE_TOW_TAKES_THE_INSIDE_220W=function()
 local D=require('src/director'); local gate,inside=D.gate,D.insideSideTest; local dist=110
 local function run(view)
  local e,f=F.scene('C',4); f.started=true; f.player=view or 0; local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0
  E.changed(e); F.tick(e,f,0.2); local s=e.states[2]; local at=s.offset; local on=false; local dbg='-'
  for k=1,60 do
   F.place(f,1,-3000,100); F.place(f,4,3000,100); local b=F.place(f,3,14.5,160,0); local a=F.place(f,2,0,165,0)
   for _,x in ipairs({a,b}) do x.leftWidth,x.leftAhead,x.leftAhead2=6,6,6; x.rightWidth,x.rightAhead,x.rightAhead2=6,6,6; x.yawRate=0 end
   a.brake=0; a.gas=0.8; a.splineLatValid=true; a.splineLat=0
   s.state='OVT_IN'; s.target=3; s.targetSide=0; s.since=e.time-3; s.passStartAt=e.time-3; s.passName='V3'; s.confirm=0; F.tick(e,f,1/60); on=on or s.qsOn==true
   if k==40 then local w=e.perception.rows[2]; local n=w.neighbors[w.front>0 and w.front or 1]; dbg=string.format('etat %s front %s gap %s lat %s cible %s sa %s pourquoi %s open %s started %s jaune %s arm %s hold %s',s.state,tostring(w.front),tostring(n and n.gap),tostring(n and n.lat),tostring(s.target),tostring(n and n.sa),tostring(s.qsWhy),tostring(s.startOpen),tostring(e.startedAt),tostring(s.yellow),tostring(s.qsArmAt),tostring(s.holdWhy)) end
  end
  return on,math.abs(s.offset-at),dbg
 end
 local ok,err=pcall(function()
  D.gate=function() return dist end; D.insideSideTest=function() return 1 end
  local on,off,dbg=run(); assert(on and off>0.02,'attack waiting in the tow, corner 2.4 s ahead, inside free: goes there ('..tostring(on)..', '..off..', '..dbg..')')
  dist=900; on=run(); assert(not on,'corner far away: keeps the tow'); dist=110; on=run(3); assert(not on,'the player ahead: unchanged')
 end); D.gate=gate; D.insideSideTest=inside; assert(ok,err)
end
-- Trois courses du 23 décembre 2026 (le pilote : « il y a trop d'accidents, je trouve ») : 35 contacts sur 48 par l'arrière. Radar : « freine
-- derrière … (2 m, 28 km/h plus vite) », « (2 m, 45 km/h plus vite) » : IA sortie de file sur le papier, encore dans l'axe.
tests.LOCK_RADAR_BRAKES_IN_TIME_220W=function()
 local D=require('src/director'); local e,f=F.scene('C',4); local s=e.states[2]; local a=f.cars[2]; a.width=2; f.cars[3].width=2; local clock=D.clock
 local function run(from,to,ttc,sa) s.grFor=nil; s.grAt=nil; s.grRate=nil; s.startOpen=false; s.flatOn=false; s.sdOn=false; s.qsOn=true; local r
  for k=0,20 do D.clock=200+k/60; r=D.goingRound(s,a,f,{index=3,lat=from+(to-from)*k/20,sa=sa},ttc) end return r end
 local ok,err=pcall(function()
  assert(not run(-0.3,-0.3,0.8,40),'40 km/h faster, still in line, 0.8 s away: the radar brakes'); assert(run(-0.3,-0.3,1.3,40),'same, 1.3 s away: time to move aside')
  assert(run(-0.5,-1.5,0.8,40),'moving aside at 3 m/s: clear in time, goes on'); assert(run(-2.1,-2.1,0.3,40),'already clear: goes on')
  -- Attaque : seuils réduits du radar (0,6 s) seulement si elle ne va pas toucher.
  s.grFor=3; s.grRate=0; assert(D.wontClear(s,a,f,{index=3,lat=-0.3,sa=28},0.9),'attack, 28 km/h faster, in line: ordinary radar'); s.grRate=3; assert(not D.wontClear(s,a,f,{index=3,lat=-0.6,sa=28},0.9),'attack already moving aside: reduced threshold kept')
  s.grRate=0; assert(not D.wontClear(s,a,f,{index=3,lat=-0.3,sa=12},0.9),'attack at 12 km/h more: reduced threshold kept')
  assert(run(-0.8,-0.8,0.7,15),'15 km/h faster: as validated at the start (LOCK_RADAR_LETS_IT_THROUGH_220V)')
 end); D.clock=clock; s.qsOn=false; assert(ok,err)
end
-- Choc du 23 décembre 2026 à 16 h 39 rejoué (replay) : Beels suit Calì à 2,5 m, à fond, en sortie de virage ; elle pile ; il ne freine que 0,4 s
-- après : 32 km/h. Et freinage du radar limité à 45 %, atteint en 0,3 s. À travers le moteur (F.tick), pas la fonction seule.
tests.LOCK_BRAKE_LIGHTS_220W=function()
 local D=require('src/director')
 local function run(gap,brake,lat,own,steps,yellow)
  local e,f=F.scene('C',4); f.started=true; f.player=0; local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0
  E.changed(e); F.tick(e,f,0.2); local s=e.states[2]; local first=nil
  for k=1,(steps or 30) do
   F.place(f,1,-3000,100); F.place(f,4,3000,100); local b=F.place(f,3,gap+4.5,65,lat or 0); local a=F.place(f,2,0,65,0)
   a.brake=own or 0; a.gas=1; b.brake=k>10 and brake or 0; if yellow then s.yellow=true end; F.tick(e,f,1/60); if not first and (e.commands[2].brake or 0)>=0.3 then first=(k-10)/60 end
  end
  return first,e.commands[2].brake or 0
 end
 local first,b=run(2.5,0.9); assert(first and first<=0.12 and b>=0.6,'2.5 m behind, the car ahead slams on the brakes: brakes within 0.12 s ('..tostring(first)..', '..b..')')
 assert(D.stopLights(({F.scene('C',4)})[1].states[2],{kmh=100,speed=28,width=2,brake=0},{count=1,neighbors={{index=1,long=8,gap=3.5,lat=0,sa=5}}},{cars={{brake=0.9,width=2}}})>=0.6,'under yellow too: the rule itself knows no flag'); assert(run(2.5,0.9,nil,nil,nil,true),'yellow flag: brakes as well')
 first=run(14,0.9); assert(not first,'14 m behind: room enough, no brake'); first=run(2.5,0.9,3.2); assert(not first,'beside its path: nothing to hit'); first=run(2.5,0.1); assert(not first,'a touch of brake: nothing')
 assert(D.neededBrake({sa=21,gap=6})>0.3 and D.neededBrake({sa=45,gap=6})==K.radarNeedMax and D.neededBrake({sa=20,gap=30})<0.06,'braking force follows what is needed')
end
-- Fin de course du 23 décembre 2026 à 17 h 20 (le pilote : « après la ligne d'arrivée il y a eu un carambolage et ça bug complètement »). Trace :
-- deux voitures calent dans la montée après l'arrivée, treize s'immobilisent derrière, la sienne comprise.
tests.LOCK_STOPPED_AFTER_FINISH_GOES_HOME_220W=function()
 local Cooldown=require('src/cooldown'); local e,f=F.scene('C',4); local t=Cooldown.new(); local dt=1/30
 for j=2,4 do local a=F.place(f,j,-j*20,60); a.finished=true; a.control=true; a.valid=true; a.pit=false end; f.view=4
 local function run(seconds) for _=1,math.floor(seconds/dt) do Cooldown.step(t,f,e.states,e.delta.bins,true,dt,nil,e.runtimeG,true) end end
 run(10); assert(t.cars[2].on and not t.cars[2].home,'rolling on its slow lap: left alone')
 f.cars[2].kmh=2; f.cars[2].speed=0.5; f.cars[4].kmh=0; f.cars[4].speed=0; run(K.coolStuckTime-1); assert(not t.cars[2].home,'just stopped: waits')
 run(2); assert(t.cars[2].home and not t.cars[3].home,'stopped on the track after the finish: taken back to its pit box, the others drive on')
 assert(t.cars[4].on and not t.cars[4].home,'the driver car on autopilot: never moved')
 f.cars[2].kmh=40; f.cars[2].speed=11; run(0.2); assert(not t.cars[2].home,'rolling again: left alone'); f.cars[2].pit=true; f.cars[2].kmh=0; run(8); assert(not t.cars[2].home,'pit lane: never')
end
-- Monza, 23 décembre 2026 à 17 h 24 : la voiture du pilote autorisée à doubler Alias (25 km/h, en difficulté), sanctionnée 8 s plus tard pour l'avoir
-- doublé « sous drapeau jaune » : il était reparti entre-temps. Deux autres IA sanctionnées de même au même endroit.
tests.LOCK_ALLOWED_PASS_NOT_PUNISHED_220W=function()
 local Pen=require('src/penalties')
 local function run(ok)
  local e,f=F.scene('C',4); f.started=true; local p=e.run; p.aiPenalties=true; local inc=e.incidents; inc.neutral=false; inc.red=false; inc.formation=false; local punished=false
  F.place(f,1,-3000,100); F.place(f,4,3000,100); local a,b=F.place(f,2,0,90),F.place(f,3,12,70); a.pit=false; b.pit=false; local s=e.states[2]; s.yellow=true; s.flW=0
  for k=0,200 do
   local now=300+k*0.1; local gap=12-k*0.16; e.states[2].yellow=true
   if ok and k<20 then s.yellowOkFor=3; s.yellowOkAt=now end
   local rows={}; for j=1,4 do rows[j]={count=0,neighbors={}} end; rows[2]={count=1,neighbors={{index=3,long=gap,lat=2.5,gap=math.abs(gap)-4.5,same=true,sa=20}}}
   local x=Pen.ai(e.penalties,f,p,'C',inc,e.states,rows,now); if x then punished=true end
  end
  return punished
 end
 assert(run(false),'scene: an ordinary pass under yellow is punished'); assert(not run(true),'allowed 5 s before, the car ahead back up to speed since: not punished')
end
-- Même tour (le pilote : « il l'a relaissé passer, mais il a attendu au moins trois secondes avant de reprendre les gaz ; dès que le nez de
-- l'autre voiture est passé devant lui, il peut commencer à réaccélérer »).
tests.LOCK_LIFT_ENDS_WHEN_PLACE_IS_BACK_220W=function()
 local Pen=require('src/penalties'); local e,f=F.scene('C',4); f.started=true; local p=e.run; p.aiPenalties=true; local inc=e.incidents; inc.neutral=false; inc.red=false; inc.formation=false
 local ai=e.penalties.ai; local rows={}; for j=1,4 do rows[j]={count=0,neighbors={}} end; F.place(f,1,-3000,100); F.place(f,4,3000,100)
 local function at(gap,now) F.place(f,2,0,60); F.place(f,3,gap,70); Pen.ai(e.penalties,f,p,'C',inc,e.states,rows,now); return now<(ai.slowUntil[2] or 0) end
 ai.passed[2]=3; ai.slowAt[2]=500; ai.slowUntil[2]=505
 assert(at(-6,501),'the other car still behind: foot up'); assert(at(-1,502),'side by side, its nose behind: foot up')
 assert(not at(0.8,502.5),'its nose ahead: back on the throttle at once'); assert(not at(-6,503),'over for good')
 ai.slowAt[2]=600; ai.slowUntil[2]=605; assert(at(-6,604.9) and not at(-6,605.1),'never passed again: the set time, as before')
end
-- 23 décembre 2026 (le pilote : « beaucoup de tête-à-queue, ça fait beaucoup d'incidents ») : 7 des 10 tête-à-queue de dix courses suivent une
-- touchette ; aide coupée en pleine glissade sous 60 km/h (Lopez : 89 km/h au début, 46 au tête-à-queue).
tests.LOCK_SLIDE_AFTER_A_HIT_IS_CAUGHT_220W=function()
 local Slide=require('src/slide')
 local function run(contact,from,rate,v0,v1,seconds)
  local t=Slide.new(); local f={count=2,cars={{valid=false},{valid=true,control=true,name='A'}}}; local cmd={{},{}}; local dt=1/60; local now=100; local top,last=1,1
  local n=math.floor((seconds or 0.3)/dt)
  for k=0,n do now=now+dt; f.cars[2].slip=math.min(40,from+rate*k*dt); f.cars[2].kmh=v0+(v1-v0)*k/n; Slide.step(t,f,cmd,now,dt,true,nil,contact and {[2]=100-contact} or nil); last=cmd[2].slideGrip; top=math.max(top,last) end
  return top,last
 end
 assert(run(nil,3,60,90,90)==K.slideGrip,'no contact: the usual help'); assert(run(nil,3,34,90,90)==1,'no contact, slow drift: nothing, as before')
 assert(run(0.7,3,60,90,90)==K.slideHitGrip and K.slideHitGrip<=K.slideTotalMax,'touched 0.7 s before: more grip'); assert(run(0.7,3,40,90,90)==K.slideHitGrip,'touched: helped sooner')
 assert(run(4,3,60,90,90)==K.slideGrip,'touched 4 s before: the usual help')
 local _,last=run(0.7,3,60,89,46,0.6); assert(last==K.slideHitGrip,'slows from 89 to 46 km/h while sliding: help kept ('..tostring(last)..')')
 assert(run(0.7,3,60,50,50)==1,'below 60 km/h when it starts: nothing, as before'); _,last=run(0.7,3,60,89,20,0.6); assert(last==1,'almost stopped: handed back')
end
-- Demande du pilote du 23 décembre 2026 à 17 h 31 : « quand dans l'interface on règle les IA ou une IA manuellement ou toutes les IA sur 110, il
-- faut vraiment qu'elles soient au top : très agressive, aucune erreur, les meilleures trajectoires, les meilleurs points de freinage ».
tests.LOCK_LEVEL_110_IS_THE_VERY_BEST_220W=function()
 local D=require('src/director'); local Mis=require('src/mistakes'); local e,f=F.scene('C',4); local p=e.profiles.C; p.section_general=true; p.levelPct=100; p.paceSpreadPct=3; p.paceDriftPct=1
 E.changed(e); F.tick(e,f,0.1); local s=e.states[2]; local a=f.cars[2]; a.wet=0; p=e.run
 local function at(lv,ag,ca) s.manual=lv and {lv=lv,ag=ag or 55,ca=ca or 1.6,gr=100} or nil; local l,g,c=D.baseModifiersTest(s,p,100,a); return l,g,c,Mis.riskTest(s,p,f,100) end
 local _,g1,c1,r1=at(100); assert(math.abs(g1-D.aggrNative(55))<1e-9 and math.abs(c1-1.6)<1e-9 and r1>0 and s.top==0,'100 %: exactly the values set, mistakes possible')
 local raw=s.persona.assertiveness; local l,g2,c2,r2=at(110); assert(l>=1.08 and g2>=K.aggrCeil-1e-9 and c2<=K.topCaution+1e-9 and r2==0,'110 %: full attack, no mistake ('..l..', '..g2..', '..c2..', '..r2..')')
 assert(s.persona.assertiveness==1 and s.persona.brakeMargin<=1,'110 %: the boldest driver')
 local _,g3,c3,r3=at(105); assert(g3>g1 and g3<g2 and c3<c1 and c3>c2 and r3>0 and r3<r1,'105 %: half way')
 at(84); assert(s.top==0 and math.abs(s.persona.assertiveness-raw)<1e-9,'back below 100 %: its own character again')
 s.manual=nil; p.levelPct=110; local l4,g4,_,r4=at(nil); assert(l4>=1.08 and g4>=K.aggrCeil*0.9 and r4==0,'every AI set to 110 %: the same')
 -- Adhérence en plus (Monza, 18 h 15 : 110 % plus lent que 97 %), jusqu'à la commande ; à 100 % : aucune.
 p=e.profiles.C; for _,x in ipairs({{100,1},{105,1+K.topGrip/2},{110,1+K.topGrip}}) do p.levelPct=x[1]; E.changed(e); for _=1,3 do F.tick(e,f,1/60) end; assert(math.abs((e.commands[2].driverGrip or 1)-x[2])<1e-9,x[1]..' %: grip x'..x[2]..' ('..tostring(e.commands[2].driverGrip)..')') end; p=e.run
 p=e.profiles.C; p.levelPct=110; p.realisticPace=true; E.changed(e); for _=1,3 do F.tick(e,f,1/60) end; assert((e.commands[2].driverGrip or 1)==1,'Realistic pace: no hidden help'); p.realisticPace=false; E.changed(e); p=e.run
 a.wet=1; local _,_,cw=at(110); assert(not p.weatherAdaptation or cw>c2,'wet track: still more careful'); a.wet=0
end
-- Spa, 23 décembre 2026 à 17 h 32 (le pilote : « pour le départ à Spa il aurait pu se mettre à droite et doubler pas mal de voitures ») :
-- trajectoire à gauche, 12 m de piste à droite ; l'IA ne regardait qu'à 6 m de la trajectoire et a déboîté à gauche, dans une voiture.
tests.LOCK_START_SEES_THE_WHOLE_ROAD_220W=function()
 local D=require('src/director'); local e,f=F.scene('C',4); f.started=true; e.launchStanding=true; e.incidents.neutral=false; e.incidents.red=false; local g={offsetSign=-1}; local gate=D.gate; local s=e.states[2]; local a=f.cars[2]
 for j=1,4 do f.cars[j].width=1.9; f.cars[j].length=5; f.cars[j].name='V'..j end; a.kmh=94; a.speed=26; a.brake=0; a.gas=1; a.corner=1; a.splineLatValid=true; a.splineLat=5
 -- Bords : 12 m d'un côté de la trajectoire, 3 m de l'autre ; la voiture suivie, et une autre 22 m devant du côté des 3 m.
 local function run(wide,lone)
  a.leftWidth,a.leftAhead,a.leftAhead2=wide,wide,wide; a.rightWidth,a.rightAhead,a.rightAhead2=3,3,3; s.offset=0; s.sdKey=nil; s.sdOn=false; s.sdSide=nil; s.yellow=false; s.softStyle=nil
  for k=0,3 do D.startDodge(e,s,a,{count=lone and 1 or 2,front=1,left=false,right=false,neighbors={{index=3,long=9,lat=-0.2,gap=4,sa=15},{index=4,long=27,lat=2.6,gap=22,sa=15}}},g,f,100+k*0.1,2,3+k*0.1,0) end return s.sdOn and s.sdSide or 0 end
 local ok,err=pcall(function() D.gate=function() return 250 end
  assert(run(12)==1,'12 m of free road on one side, another car ahead on the other: takes the free side ('..run(12)..')'); assert(run(6)==-1,'no room there: the other side') end); D.gate=gate; assert(ok,err)
 -- Dernières secondes avant le premier freinage : la place à l'intérieur est cherchée (jamais avant la 2.2.0).
 local calls=0; local qs=D.queueSide; D.queueSide=function() calls=calls+1; return 0.3 end
 local ok2,err2=pcall(function()
  local e2,f2=F.scene('C',4); f2.started=true; f2.player=0; E.changed(e2); F.tick(e2,f2,0.1); e2.launchStanding=true
  local function go(past) calls=0; for _=1,10 do e2.launchStanding=true; F.place(f2,1,-3000,100); F.place(f2,4,3000,100); F.place(f2,3,14,180); F.place(f2,2,0,185); local z=e2.states[2]; z.sdKey=(e2.startedAt or 0)+(e2.launchAt or 0); z.sdPast=past; z.sdOn=false; z.startOpen=true; F.tick(e2,f2,1/60) end return calls end
  assert(go(true)>0,'last seconds before the first corner: the inside is looked for')
 end); D.queueSide=qs; assert(ok2,err2)
end
-- 23 décembre 2026 (le pilote : « deux places gagnées, quatre dépassements, c'est pauvre ») : 24 attaques sur 58 à Monza et 14 sur 28 à Spa rendues
-- « avant une courbe rapide » devant de gros freinages (258 -> 50 km/h) : allure pas encore apprise = jugée rapide.
tests.LOCK_HEAVY_BRAKING_IS_NO_FAST_BEND_220W=function()
 local D=require('src/director'); local e,f=F.scene('C',4); f.player=0; E.changed(e); F.tick(e,f,0.1); local s,a=e.states[2],F.place(f,2,1000,258); local L=f.length; e.run.multiClass=false
 for b=1,e.delta.bins do s.pace[b]=0; if s.prior then s.prior[b]=0 end end; e.delta.fleet={}; s.paceRatioCount=0
 local fl=e.fl; local count,points,known=fl.count,fl.points,fl.known; fl.count=0; fl.points={}; fl.known=nil; local fast=D.fastCornerTest
 local ok,err=pcall(function()
  assert(fast(e,s,a,f,200),'nothing known: treated as fast, as before')
  fl.count=1; fl.points={(a.spline+120/L)%1}; assert(not fast(e,s,a,f,200),'a braking point learned before the corner: not a fast bend, the attack goes on')
  fl.points={(a.spline-40/L)%1}; assert(not fast(e,s,a,f,200),'braking point just passed: same corner')
  fl.points={(a.spline+900/L)%1}; assert(fast(e,s,a,f,200),'braking point of a later corner: this one is still fast')
  fl.points={(a.spline+120/L)%1}; for b=1,e.delta.bins do s.pace[b]=230/3.6 end; assert(fast(e,s,a,f,200),'pace known, 230 km/h bend: fast whatever the braking points, the attacker goes back to its line')
 end); fl.count=count; fl.points=points; fl.known=known; assert(ok,err)
end
-- Départ lancé du 23 décembre 2026 à 17 h 42 (le pilote : « ils doivent être sur deux lignes en quinconce, pare-chocs quasiment collés, entre 20 cm
-- et 2 mètres grand maximum ») : la 2e place partie 300 m devant la tête, les quatre dernières encore 60 m l'une de l'autre au drapeau vert.
tests.LOCK_ROLLING_START_GROUPED_220W=function()
 local D=require('src/director'); local Inc=require('src/incidents')
 assert(D.rowGap({relaunchToLine=1200})==K.rollRowGap and D.rowGap({relaunchToLine=300},{corner=1})==K.rollRowTight and D.rowGap({relaunchToLine=300},{corner=0.5})==K.rollRowGap,'tighter on the last straight only')
 -- Quinconce, une par une (décision du pilote) : 0,2 à 2 m entre le pare-chocs arrière de l'une et le nez de la suivante, dans l'autre file.
 for _,len in ipairs({4.4,5,5.6}) do local nose=K.rollStagger*len-len; local own=(D.rowGap({relaunchToLine=300},{corner=1,length=len})-len)*0.5; assert(nose>=0.2 and nose<=2 and own>=0.2 and own<=2 and math.abs(nose-own)<0.45,len..' m car: one by one, '..nose..' / '..own..' m') end
 -- 2e place passée 10 m devant la tête, files pas encore écartées : elle se laisse reprendre.
 local Snap=require('src/snapshot'); local bend=Snap.bendLat; Snap.bendLat=function(a) return 0,a.x end
 local ok,err=pcall(function()
 local e,f=F.scene('C',5); f.length=5236; C.preset('Course','C',e.profiles.C); E.changed(e); f.player=0
 for i=1,5 do local a=f.cars[i]; a.position=i; a.leftWidth=6; a.rightWidth=6; a.width=1.85; a.length=5; a.player=false end
 local z={-1200,-1190,-1212,-1218,-1224}; local t=e.incidents
 for i=1,5 do F.place(f,i,z[i],70,0) end; F.tick(e,f,0.2)
 t.neutral=true; t.relaunch=true; t.formation=true; t.formationKind='rolling'; t.rollCall=true; t.relaunchTravel=0.8; t.formationKmh=100
 for _=1,30 do F.tick(e,f,1/60); for i=1,5 do F.place(f,i,z[i],70,0) end end
 assert(e.states[2].rollPlace==2 and e.commands[2].yellowLimit<=62,'2nd place ahead of the leader: drops back ('..tostring(e.commands[2].yellowLimit)..' km/h)')
 -- 18 h 35 : rangées à 4 à 6 m, l'IA d'AC garde sa distance : prudence au plus bas sur les 500 derniers mètres, jamais avant.
 assert(not e.commands[3].rollTight,'far from the line: usual care')
 for i=1,5 do z[i]=z[i]+850 end; for _=1,5 do for i=1,5 do F.place(f,i,z[i],70,0) end; t.relaunchToLine=350; F.tick(e,f,1/60) end
 assert(e.commands[3].rollTight==true and K.rollCautionTight<K.minCaution,'last straight: follows bumper to bumper'); t.formation=false; t.rollCall=false; F.tick(e,f,1/60); assert(not e.commands[3].rollTight,'after the green: usual care again')
 end); Snap.bendLat=bend; assert(ok,err)
 -- Allure de rattrapage gardée jusqu'au bout ; tête plus lente tant que le peloton est coupé.
 local e2,f2=F.scene('C',4); f2.length=5236; E.changed(e2); for i=1,4 do f2.cars[i].position=i; F.place(f2,i,-600-(i-1)*120,100,0) end; F.tick(e2,f2,0.2)
 local q=e2.incidents; q.neutral=true; q.relaunch=true; q.formation=true; q.formationKind='rolling'; q.relaunchTravel=0.9; q.relaunchToLine=750; q.formationKmh=75; q.formationShowKmh=100; q.neutralMode='fcy'; q.relaunchLeader=1; q.rollCall=true; q.rollFirst=1; q.rollCompact=false
 local function cap(i) return (Inc.cap(q,f2,i,e2.profiles.C,e2.delta,e2.states,0)) end
 q.rollSpread=120; assert(cap(3)>=125,'last 800 m: the late cars still catch up at full pace ('..cap(3)..')'); assert(cap(1)<=K.rollWaitFarKmh+1e-6,'field in pieces: the leader waits ('..cap(1)..')'); q.relaunchToLine=400; assert(cap(1)>=K.rollWaitMinKmh-1e-6,'last corners: steady pace, no accordion'); q.relaunchToLine=750
 q.rollSpread=20; assert(cap(1)>=K.rollWaitMinKmh-1e-6,'nearly grouped: as before ('..cap(1)..')')
 -- Voiture passée devant la tête en plein tour : elle se laisse reprendre ; une retardataire de presque un tour, non.
 q.rollCall=false; q.relaunchToLine=2500; q.formationKmh=100; for i=1,4 do F.place(f2,i,-2500-(i-1)*20,100,0) end; cap(3); F.place(f2,3,-2300,100,0); assert(cap(3)<=75+1e-6,'200 m ahead of the leader: drops back ('..cap(3)..')'); assert(cap(2)>=95,'behind the leader: as before ('..cap(2)..')')
 F.place(f2,3,-1500,100,0); assert(cap(3)>=95,'almost a lap behind: not slowed ('..cap(3)..')')
 -- 18 h 35 : la 3e place reculée derrière la 5e, trous réels de 8 m : groupé, jamais de tour de plus ; un vrai trou est vu.
 local A=require('src/antics'); local e3,f3=F.scene('C',5); f3.length=5236; f3.player=0; for i=1,5 do F.place(f3,i,({-200,-208,-232,-216,-224})[i],50,0); f3.cars[i].player=false end
 assert(math.abs(A.rollHole({},f3,e3.incidents,{1,2,3,4,5},5)-8)<0.01,'a car out of its place, no real hole: 8 m'); F.place(f3,3,-600,50,0); assert(A.rollHole({},f3,e3.incidents,{1,2,3,4,5},5)<=16.01,'one straggler far behind: never another lap for all the others'); for i=3,5 do F.place(f3,i,-300-i*8,50,0) end; assert(A.rollHole({},f3,e3.incidents,{1,2,3,4,5},5)>=100,'the field cut in two: seen')
 -- 19 h 23 : la 3e place, restée devant la tête dans la même file, prend sa place (sinon tout le peloton à 31 km/h) ; jamais pour un instant,
 -- ni entre deux files.
 local e4,f4=F.scene('C',4); f4.length=5236; f4.player=0; for i=1,4 do F.place(f4,i,({-305,-309,-300,-314})[i],50,0); f4.cars[i].player=false end
 local w,list={},{1,2,3,4}; A.rollSwap(w,e4,f4,list,4,K.rollSwapTime*0.5,10); assert(list[1]==1,'just ahead for a moment: nothing'); A.rollSwap(w,e4,f4,list,4,K.rollSwapTime*0.6,12)
 assert(list[1]==3 and list[3]==1 and list[2]==2 and list[4]==4,'3rd car settled ahead of the 1st: places swapped, same file'); w,list={},{1,2,3,4}; f4.cars[1].kmh=0; A.rollSwap(w,e4,f4,list,4,K.rollSwapTime*2,14); assert(list[1]==1,'a stopped car keeps its place'); f4.cars[1].kmh=50; F.place(f4,1,-400,50,0); A.rollSwap(w,e4,f4,list,4,K.rollSwapTime*2,18); assert(list[1]==1,'a car left far behind: not a swap')
end
-- Départ lancé du 23 décembre 2026 à 18 h 32 (le pilote : « les 4 ou 5 dernières voitures sont restées scotchées sur la grille, elles attendaient
-- je ne sais pas quoi ») : parties 2 m trop tôt, arrêtées derrière celle de devant, l'IA d'AC ne repart que 15 s après.
tests.LOCK_FORMATION_GRID_LEAVES_IN_ORDER_220W=function()
 local A=require('src/antics'); local e,f=F.scene('C',4); f.player=0; local t=e.antics or A.new(); for i=1,4 do t.rowDelay[i]=0; local a=f.cars[i]; a.pit=false; a.valid=true; a.splineValid=true; a.position=2*i+3 end -- une voiture par rangée, à partir de la troisième
 for i=1,4 do F.place(f,i,-8*i,0) end
 local function go(i,since,now) return A.formGo(t,e,f,i,since,now) end
 assert(go(1,1,100)==1 and go(2,1,100)==K.throttleMin and go(4,1,100)==K.throttleMin,'only the car with a free road ahead goes')
 f.cars[1].kmh=20; f.cars[1].speed=5; assert(go(2,2,101)==1 and go(3,2,101)==K.throttleMin,'the car ahead rolls: the next one goes, not the one after')
 assert(not e.commands[2].formWake,'just freed: not woken yet'); go(2,3.2,102.2); assert(e.commands[2].formWake==true,'still standing 1 s after its road is free: woken')
 f.cars[2].kmh=30; assert(go(2,4,103)==1 and not e.commands[2].formWake,'rolling: left alone')
 t.rowDelay[1]=5; assert(go(1,1,104)==K.throttleMin,'its row not called yet: waits, as before'); assert(go(4,K.formGoMax+1,140)==1,'never held for ever')
 f.cars[3].kmh=0; f.cars[4].kmh=0; f.cars[2].kmh=30; f.cars[4].position=10; t.goFree={}; assert(go(3,3,200)==1 and go(4,3,200)==1,'two cars of the same row leave together')
end
-- Départ lancé du 23 décembre 2026 à 18 h 44 (le pilote : « à partir du drapeau vert, il y a eu un petit flottement d'hésitation de la part de
-- toutes les IA ») : 50 à 60 km/h pendant 4 à 8 s, chacune tenue à l'allure de celle de devant jusqu'à la ligne.
tests.LOCK_ROLLING_GREEN_ALL_GO_220W=function()
 local D=require('src/director'); local e,f=F.scene('C',4); f.player=0; f.length=5236; E.changed(e); f.started=true
 for i=1,4 do f.cars[i].position=i; f.cars[i].width=2; f.cars[i].length=4.5; f.cars[i].player=false end
 local function place() F.place(f,1,-300,55,0); F.place(f,2,-305.7,55,0); F.place(f,3,-311.4,55,0); F.place(f,4,-3000,55,0) end
 place(); F.tick(e,f,0.1); local inc=e.incidents
 local function limit(kind) for _=1,120 do place(); inc.neutral=false; inc.red=false; inc.restart=true; inc.restartSince=e.time; for i=1,4 do inc.cars[i].restart=true; inc.cars[i].restartLast=f.cars[i].spline end; e.fl.kind=kind; e.states[3].nextPerception=0; F.tick(e,f,1/60) end return e.commands[3].yellowLimit end
 local rolling,other=limit('depart lance'),limit('relance')
 assert(rolling>=55+K.greenSlack-0.5,'green of a rolling start, 1 m behind the car of its file: free to accelerate with it ('..rolling..' km/h)'); assert(other<=56,'any other restart: as before ('..other..' km/h)')
 local a={width=2,speed=15,position=5}; local fr={cars={{kmh=60,width=2,position=4}}}
 local function cap(long,gap,lat) return D.greenCap(a,{count=1,neighbors={{index=1,long=long,gap=gap,lat=lat,same=true}}},fr) end
 assert(cap(5.5,1,0)==60+K.greenSlack and cap(14.5,10,0)>=80,'the more room, the faster'); assert(cap(0.8,0,4)<=60+K.greenSlack*0.5 and cap(0.8,0,4)>60-1e-6,'the better placed car beside: never passed before the line'); assert(cap(2.3,0,4)>=K.unlimitedSpeed,'half a length behind it: free to accelerate')
 fr.cars[1].position=6; assert(cap(0.8,0,4)>=K.unlimitedSpeed,'a car placed behind it: nothing')
end
-- Essai du 23 décembre 2026 à 18 h 47 (quatre voitures identiques) : 110 % à 1,3 s du 100 %, pas plus vite que le 103 % : l'IA ne savait pas
-- qu'elle avait plus d'adhérence, elle visait la même vitesse en virage.
tests.LOCK_LEVEL_110_AIMS_FASTER_220W=function()
 local A=require('src/applier'); local eng={run={realisticPace=false},states={{top=1},{top=0.5},{top=0}},commands={{active=true},{active=true},{active=true}}}
 local fr={started=true,wet=0}; local car={valid=true,control=true,player=false,pit=false}
 assert(math.abs(A.topHint(eng,1,car,fr)-K.topHint)<1e-9 and math.abs(A.topHint(eng,2,car,fr)-K.topHint/2)<1e-9 and A.topHint(eng,3,car,fr)==0,'110 %, 105 %, 100 %')
 assert(K.topHint<=K.topGrip+1e-9,'never told more grip than it gets')
 fr.wet=1; assert(A.topHint(eng,1,car,fr)==0,'wet track: nothing more'); fr.wet=0; car.pit=true; assert(A.topHint(eng,1,car,fr)==0,'pit lane: nothing'); car.pit=false
 eng.run.realisticPace=true; assert(A.topHint(eng,1,car,fr)==0,'Realistic pace: no hidden help'); eng.run.realisticPace=false; car.player=true; assert(A.topHint(eng,1,car,fr)==0,'never the driver')
 -- Écrit dans le jeu une fois le premier tour fini, rendu à l'arrêt.
 local writes={}; local was=physics.setAITyresHint; physics.setAITyresHint=function(i,v) writes[#writes+1]=v end
 local ok,err=pcall(function()
  local e,f=F.scene('C',3); f.player=0; local p=e.profiles.C; p.section_general=true; p.levelPct=110; p.paceSpreadPct=0; E.changed(e); for i=1,3 do F.place(f,i,i*300,150); f.cars[i].lap=3 end; F.tick(e,f,0.1)
  local a=A.new and A.new(f) or nil; if not a then return end
  a.allowed=true; A.coldHint(a,f,e); local n=#writes; assert(n>=1 and math.abs(writes[n]-(1+K.topHint))<0.011,'written: '..tostring(writes[n])); A.coldHint(a,f,e); assert(#writes==n,'written once')
  A.coldHintRelease(a,f); assert(math.abs(writes[#writes]-1)<1e-9,'given back')
 end); physics.setAITyresHint=was; assert(ok,err)
 -- Points de freinage : indice de freinage relevé, écrit une fois, rendu.
 local bw={}; local bwas=physics.setAIBrakeHint; physics.setAIBrakeHint=function(i,v) bw[#bw+1]=v end
 local ok2,err2=pcall(function() local s,c={},{index=1,id='x'}
  A.topBrake(s,c,0); assert(#bw==0,'100 %: never written'); A.topBrake(s,c,K.topHint); A.topBrake(s,c,K.topHint); assert(#bw==1 and math.abs(bw[1]-(1+K.topBrake))<1e-9,'110 %: written once')
  A.topBrake(s,c,0); assert(#bw==2 and math.abs(bw[2]-1)<1e-9 and s.brakeHint==nil,'given back') end); physics.setAIBrakeHint=bwas; assert(ok2,err2)
end
-- Six courses du 24 décembre 2026 (16 des 26 chocs appuyés après un premier incident) et décision du pilote (questionnaire) : « Oui, elle attend au bord ».
tests.LOCK_OFF_TRACK_WAITS_AT_THE_EDGE_220W=function()
 local A=require('src/applier'); local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
 local function scene(x,kmh,behind,fast) local e,f=F.scene('C',3); f.player=0; f.started=true; local p=e.profiles.C; p.incidentStop=true; p.lapseEnabled=false; p.pressureEnabled=false; E.changed(e); F.tick(e,f,0.2); e.startedAt=e.time-200
  local z,zb=1500,1500-(behind or 900); local function step(off,seconds) for _=1,math.floor(seconds*60+0.5) do z=z+kmh/216; zb=zb+(fast or 200)/216; F.place(f,1,-3000,100); local a=F.place(f,2,z,kmh,x); a.lap=3; a.offtrack=off; local b=F.place(f,3,zb,fast or 200,0); b.lap=3; F.tick(e,f,1/60) end end
  return e,f,step end
 -- Dehors à droite ou à gauche, voiture 105 km/h plus vite 120 m derrière : bord de son côté.
 for _,x in ipairs({-11,11}) do local e,f,step=scene(x,95,120); step(true,0.5); local c,cmd=e.incidents.cars[2],e.commands[2]
  assert(c.edge and cmd.edgeOffset and cmd.edgeOffset*x>0 and math.abs(math.abs(cmd.edgeOffset)-K.edgeShare)<1e-9 and not c.crawl and not c.holding,'off track: aims for its own edge ('..tostring(cmd.edgeOffset)..')')
  -- Écrit dehors, avec le bon sens, sans frein.
  local got={}; local was=physics.setAISplineOffset; physics.setAISplineOffset=function(i,v) got[#got+1]={i,v} end
  local ok,err=pcall(function() local ap=A.new(f); ap.allowed=true; A.apply(ap,f,e.commands,e.g,e.time) end); physics.setAISplineOffset=was; assert(ok,err)
  local v; for _,g in ipairs(got) do if g[1]==f.cars[2].index then v=g[2] end end; assert(v and v*x*e.runtimeG.offsetSign>0,'written off track, right side ('..tostring(v)..')')
  -- Revenue en piste avec la voiture encore derrière : toujours au bord ; passée : retour progressif.
  step(false,0.3); assert(c.edge and e.states[2].offset*x>0 and math.abs(e.states[2].offset)>0.5,'back on the track: still at the edge ('..e.states[2].offset..')')
  step(false,8); assert(not c.edge and math.abs(e.states[2].offset)<0.3,'cars gone by: back to its line ('..e.states[2].offset..')'); assert(count(e,'reste au bord')==1 and count(e,'reprend sa ligne')==1,'one line each') end
 -- Personne, ou une voiture à la même allure : comme avant.
 local e,f,step=scene(-11,95); step(true,0.5); assert(not e.incidents.cars[2].edge and e.commands[2].edgeOffset==nil,'nobody behind: nothing')
 e,f,step=scene(-11,190,60,200); step(true,0.5); assert(not e.incidents.cars[2].edge,'running wide at the same pace: nothing')
 e,f,step=scene(0,95,120); step(false,0.5); assert(not e.incidents.cars[2].edge,'on the track: nothing')
 -- Jamais plus de K.edgeMax s d'un trait.
 e,f,step=scene(-11,95,120); for _=1,12 do local b=f.cars[3]; step(true,1); end; assert(count(e,'reste au bord')<=1,'never twice for the same exit')
end
-- MaxFrames (Discord, 24 décembre 2026) : course en ligne à quatre rejointe en cours, arrivé 4e à un tour : « félicité pour un podium ».
tests.LOCK_ONLINE_FINISH_BEHIND_CARS_THAT_LEFT_220W=function()
 local L=require('src/lang')
 local function race(online,leave,first) local e,f=F.scene('C',4); f.online=online; f.player=1; f.started=true; local h=e.hud; h.session=f.session
  local function step(n) for _=1,n do e.time=e.time+0.1; require('src/hudinfo').update(h,f,e,e.time) end end
  for i=1,4 do local c=f.cars[i]; c.player=i==1; c.position=i==1 and 4 or i-1; c.lap=i==1 and 1 or 2; c.finished=false end
  step(5); assert(h.started and h.grid==4,'scene: started '..tostring(h.grid))
  if first then for i=2,4 do f.cars[i].position=i end; f.cars[1].position=1; f.cars[1].lap=5; f.cars[1].finished=true; step(3); return h end
  for i=2,4 do f.cars[i].finished=true; f.cars[i].lap=5 end; step(5)
  if leave then f.cars[2].valid=false; f.cars[3].valid=false; f.cars[4].position=1; f.cars[1].position=2 end; step(3)
  f.cars[1].lap=4; f.cars[1].finished=true; step(3); return h end
 local h=race(true,true); assert(h.finished and h.final==4,'two cars left after the finish: still fourth ('..tostring(h.final)..')')
 assert(h.recap[1]==L.recapCheer.top5 and h.recap[2]:find('4',1,true) and not h.recap[2]:find(' 2 ',1,true),'no podium: '..tostring(h.recap[1])..' / '..tostring(h.recap[2]))
 h=race(true,false); assert(h.final==4,'nobody left: fourth'); h=race(true,false,true); assert(h.final==1 and h.recap[1]==L.recapCheer.win,'first across the line: win')
 h=race(false,false); assert(h.final==4 and not h.online,'offline: place of the game')
end
-- MaxFrames (Discord, 23 décembre 2026) : course en ligne à deux voitures, pole et victoire ; panneau de fin : « P2 of 2, started P23, 21 places gained ».
tests.LOCK_ONLINE_PLACE_COUNTS_PRESENT_CARS_220W=function()
 local Snapshot=require('src/snapshot'); local ac0,ph0,ui0=ac,physics,ui; local host=require('tests/host').create(true)
 local ok,err=pcall(function()
  local s=Snapshot.new(); host.sim.isOnlineRace=true
  host.cars[1].isConnected=false; host.cars[2].isConnected=false
  host.cars[0].racePosition=23; host.cars[3].racePosition=24; host.cars[1].racePosition=1; host.cars[2].racePosition=2
  Snapshot.read(s,1/60,1); assert(s.online and s.cars[1].position==1 and s.cars[4].position==2,'start: pole of two cars ('..s.cars[1].position..', '..s.cars[4].position..')')
  host.cars[0].racePosition=2; host.cars[3].racePosition=3; Snapshot.read(s,1/60,2); assert(s.cars[1].position==1 and s.cars[4].position==2,'finish: first of two')
  host.cars[0].racePosition=0; Snapshot.read(s,1/60,3); assert(s.cars[1].position==0 and s.cars[4].position==1,'unknown place: stays unknown')
  host.sim.isOnlineRace=false; host.cars[0].racePosition=23; host.cars[3].racePosition=24; Snapshot.read(s,1/60,4); assert(s.cars[1].position==23 and s.cars[4].position==24,'offline: place of the game, unchanged')
 end); ac,physics,ui=ac0,ph0,ui0; assert(ok,err)
end
-- Qualifications F1, quatre replays du 23 et du 24 décembre 2026 : 16 tours perdus sur 16 au premier virage derrière une voiture qui freine 58 à 129 m devant.
tests.LOCK_FAR_CAR_NOT_DODGED_IN_QUALIFYING_220W=function()
 local function run(profile,gap,kmh,ahead,trouble) local e,f=F.scene(profile,4); f.player=0; f.started=true; local p=e.profiles[profile]; p.section_general=true; p.caution=2.2; p.lapseEnabled=false; p.pressureEnabled=false; E.changed(e); F.tick(e,f,0.2); e.startedAt=e.time-200
  for _=1,240 do F.place(f,1,-3000,100); F.place(f,4,3000,100); local a=F.place(f,2,1000,kmh); local b=F.place(f,3,gap and 1000+gap+4.5 or 2500,ahead or 200); a.lap=3; b.lap=3; e.states[2].flW=0; e.states[2].flDone=true; if trouble then e.incidents.cars[3].trouble=true end; F.tick(e,f,1/60) end
  return e.commands[2].caution,e.states[2].baseCaution end
 local c,base=run('Q',90,290,130); assert(base>1.9 and c<=K.farCaution+0.05,'car braking 90 m ahead: AC keeps its own caution ('..c..', set '..base..')')
 c=run('P',90,290,130); assert(c<=K.farCaution+0.05,'practice: the same ('..c..')')
 c=run('Q',20,290,130); assert(c<=K.farCaution+0.05,'closing in fast: no late dodge either ('..c..')')
 -- Partout ailleurs : exactement comme sans la règle.
 for _,x in ipairs({{'followed closely','Q',12,200,200},{'almost stopped car ahead','Q',90,290,20},{'car in trouble ahead','Q',90,290,130,true},{'track day','J',90,290,130},{'race','C',90,290,130}}) do
  local on=run(x[2],x[3],x[4],x[5],x[6]); local was=K.farCaution; K.farCaution=9; local ok,off=pcall(run,x[2],x[3],x[4],x[5],x[6]); K.farCaution=was; assert(ok,off); assert(math.abs(on-off)<1e-9,x[1]..': nothing changed ('..on..', '..off..')') end
end
-- Contrôle de la traduction du journal, 24 décembre 2026 à 6 h 57 : 268 lignes « IA retenue » avec leur fin « sortie : … » restée en français.
-- Chaque raison écrite par src/director.lua (s.qsWhy) est traduite.
local openSource=io.open
tests.LOCK_PULL_OUT_REASONS_IN_ENGLISH_220W=function()
 local J=require('src/journal'); local file=assert(openSource(package.path:match('^([^;]+)/%?%.lua')..'/src/director.lua','rb')); local text=file:read('*a'); file:close()
 local seen,n={},0; for rest in text:gmatch('s%.qsWhy=([^;]+);') do for v in rest:gmatch("'([%l ]+)'") do if not seen[v] then seen[v]=true; n=n+1 end end end
 assert(n>=6,'reasons found in the source ('..n..')')
 for v in pairs(seen) do local en=J.english('IA retenue: A derriere B pendant 2.3 s (2 m, 166 au lieu de 179 km/h, devant 172), place g 4.8 d 4.8 m, raison: autre manoeuvre 2.3 s | bords 6.0 / 6.0, virage 1.00, frein 0.00, gaz 1.00, limite 1.00, prudence 1.32, cible libre 179 km/h, freinage dans inconnu, gagne -5 m, file oui, sortie: '..v)
  assert(en:find('pull-out: ',1,true) and not en:find('sortie',1,true) and not en:find(v,1,true),v..' -> '..en:sub(-60)) end
end
-- Relecture du 24 décembre 2026 (pannes volontaires : sept branchements coupés sans qu'aucun contrôle ne le voie) : chaque règle de la nuit est
-- bien reliée au moteur.
tests.LOCK_NEW_RULES_ARE_WIRED_220W=function()
 local D=require('src/director'); local A=require('src/applier')
 local function scene(level) local e,f=F.scene('C',4); f.started=true; f.player=0; local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0; if level then p.section_general=true; p.levelPct=level; p.paceSpreadPct=0 end; E.changed(e); F.tick(e,f,0.2); e.startedAt=e.time-200; return e,f end
 local function put(e,f,gap,ka,kb,brake) F.place(f,1,-3000,100); F.place(f,4,3000,100); local b=F.place(f,3,gap+4.5,kb,0); local a=F.place(f,2,0,ka,0); a.lap=3; b.lap=3; a.brake=0; b.brake=brake or 0; local s=e.states[2]; s.flW=0; s.flDone=true; return a,b,s end
 local function patched(name,fn,go) local was=D[name]; D[name]=fn; local ok,err=pcall(go); D[name]=was; assert(ok,err) end
 -- Horloges recalées.
 local has={}; for _,k in ipairs(D.extraTimers) do has[k]=true end; for _,k in ipairs({'topBusyAt','topLeadAt','topLeadSeen','qsBackAt','wakeAt'}) do assert(has[k],k..' kept in step with the clock') end
 -- Sortie de virage transmise ; feux stop : plafond levé.
 patched('cornerExit',function() return true end,function() local e,f=scene(); put(e,f,60,150,150); F.tick(e,f,1/60); assert(e.states[2].leavingCorner==true,'corner exit handed over') end)
 patched('stopLights',function() return 0.7 end,function() local e,f=scene(); put(e,f,60,150,150); F.tick(e,f,1/60); assert(e.commands[2].brakeHard==true,'brake lights: the 60 % cap is lifted') end)
 -- Choc compté par le moteur, confiance retirée ; 110 % seulement.
 for _,level in ipairs({110,100}) do local e,f=scene(level); for k=1,6 do local a=put(e,f,0.2,180,150); a.collided=k>3; a.collidedWith=k>3 and 3 or -1; F.tick(e,f,1/60) end; local s=e.states[2]
  if level==110 then assert((s.topHit or 0)>=K.topHitKmh and s.topTrust==0,'hit seen by the engine, trust lost ('..tostring(s.topHit)..', '..tostring(s.topTrust)..')') else assert((s.topHit or 0)==0,'100 %: not concerned') end end
 -- Freinage retardé : jamais écrit derrière une voiture.
 local bw={}; local was,wasGrip=physics.setAIBrakeHint,physics.setAITyresHint; physics.setAIBrakeHint=function(_,v) bw[#bw+1]=v end; physics.setAITyresHint=function() end
 local ok,err=pcall(function() local e,f=scene(110); for i=1,4 do f.cars[i].lap=3 end; local ap=A.new(f); ap.allowed=true; for i=1,4 do e.states[i].topBusy=true end; A.coldHint(ap,f,e); assert(#bw==0,'a car ahead: braking point not moved'); e.states[2].topBusy=false; A.coldHint(ap,f,e); assert(#bw==1 and math.abs(bw[1]-(1+K.topBrake))<1e-9,'clear road: braking point moved ('..tostring(bw[1])..')') end)
 physics.setAIBrakeHint,physics.setAITyresHint=was,wasGrip; assert(ok,err)
 -- Choc imminent : le frein de la voiture de devant compte dans celui de l'app.
 patched('stopLights',function() return 0 end,function() local keep,share=K.followAll,K.leadBrakeShare; K.followAll=false
  local function top() local e,f=scene(); local m=0; for _=1,30 do put(e,f,9,150,118,0.9); F.tick(e,f,1/60); m=math.max(m,e.commands[2].brake or 0) end; return m end
  local okr,errr=pcall(function() local with=top(); K.leadBrakeShare=0; local without=top(); assert(with>without+0.1,'imminent hit: harder when the car ahead brakes ('..with..', '..without..')') end); K.followAll,K.leadBrakeShare=keep,share; assert(okr,errr) end)
end
-- Relecture du 24 décembre 2026 : voiture à côté qui cachait celle du couloir ; écart négatif pris pour un choc ; frein gardé 1,15 s de trop ;
-- frein de l'app plafonné à 60 % à l'écriture.
tests.LOCK_FOLLOW_BRAKE_EDGES_220W=function()
 local D=require('src/director')
 local function need(cars,back) local s={top=1}; local a={kmh=180,speed=50,width=2,brake=0}; local f={started=true,cars={}}; local row={count=#cars,neighbors={}}; local out=0
  for k,c in ipairs(cars) do f.cars[k]={brake=c.brake,width=2}; row.neighbors[k]={index=k,long=c.gap+4.5,gap=c.gap,lat=c.lat or 0,sa=c.sa or 0} end
  for k=1,60 do out=D.topFollow(s,a,row,f,10+k/60,true,back) end; return out end
 local ahead={gap=8,brake=0.95,sa=30}; local beside={gap=-3,brake=0,lat=2.7,sa=5}
 assert(need({ahead},true)>=0.9 and need({beside,ahead},true)>=0.9 and need({ahead,beside},true)>=0.9,'a car beside never hides the one that brakes ahead'); assert(need({{gap=-1,brake=0.9,lat=2.6,sa=15}},true)==0,'a car already beside is not one to run into')
 -- Creux d'une image dans le frein de l'autre : même freinage ; vraiment relâché : rien.
 local s={top=1}; local a={kmh=180,speed=50,width=2,brake=0}; local f={started=true,cars={{brake=0.9,width=2}}}; local row={count=1,neighbors={{index=1,long=24.5,gap=20,lat=0,sa=5}}}; local now=10
 for _=1,60 do now=now+1/60; D.topFollow(s,a,row,f,now) end; f.cars[1].brake=0; assert(D.topFollow(s,a,row,f,now+1/60)>=0.8,'one frame off the brakes: still braking'); assert(D.topFollow(s,a,row,f,now+0.2)==0,'brakes released: released too')
 -- Coup de frein modéré : seulement si l'écart se réduit déjà.
 assert(need({{gap=8,brake=0.5,sa=3}})==0,'a light dab, gap steady: nothing'); assert(need({{gap=8,brake=0.5,sa=14}})>=0.5,'a light dab, closing in: brakes')
 -- Moteur entier : pédale relâchée aussitôt, et glissade ou neutralisation.
 local function engine(set) local e,g=F.scene('C',4); g.started=true; g.player=0; local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0; E.changed(e); F.tick(e,g,0.2); e.startedAt=e.time-200
  local z=e.states[2]; local top,after=0,0
  for k=1,60 do F.place(g,1,-3000,100); F.place(g,4,3000,100); local b=F.place(g,3,24.5,200,0); local c=F.place(g,2,0,205,0); c.leftWidth=1.3; c.rightWidth=1.3; c.lap=3; c.brake=0; c.gas=1; b.brake=k>10 and k<=40 and 0.95 or 0; z.flW=0; z.flDone=true; if set then set(e,c) end
   F.tick(e,g,1/60); if k<=40 then top=math.max(top,e.commands[2].brake or 0) elseif k==51 then after=e.commands[2].brake or 0 end end
  return top,after,e end
 local top,after=engine(); assert(top>=0.9 and after<=0.05,'released within 0.2 s of the car ahead ('..top..', '..after..')'); assert(engine(function(_,c) c.slip=K.mistakeSlip end)<=K.topSlipMax+1e-9,'sliding: never full brakes'); 
 -- Neutralisation (drapeau posé juste avant le calcul : le moteur le refait à chaque image) : la règle n'est plus consultée.
 local calls,follow,step=0,D.topFollow,D.step; D.topFollow=function(...) calls=calls+1; return follow(...) end; D.step=function(e,...) e.incidents.neutral=true; return step(e,...) end
 local okn,errn=pcall(engine); D.topFollow=follow; D.step=step; assert(okn,errn); assert(calls==0,'neutralised: the app already keeps the gaps ('..calls..')')
 -- Écrit dans le jeu au-delà de 60 %, seulement quand la voiture de devant freine.
 local H=require('tests/host'); local A=require('src/applier'); local host=H.create(true); local e,fr=F.scene('J'); local ap=A.new(); assert(A.access(ap)); local seen={}; local Caps=require('src/caps'); local was=Caps.call
 Caps.call=function(c,name,i,v,...) if name=='brake' and i==1 then seen[#seen+1]=v end; return was(c,name,i,v,...) end
 local ok,err=pcall(function() for _,c in ipairs(e.commands) do c.active=false end; local c=e.commands[2]; c.active=true; c.level=1; c.offset=0; c.brake=0.95; c.brakeHard=nil; e.g.useBrakeAssist=true; A.apply(ap,fr,e.commands,e.g,10); assert(math.abs((seen[#seen] or 0)-K.brakeMax)<1e-9,'as before: '..tostring(seen[#seen])); c.brakeHard=true; A.apply(ap,fr,e.commands,e.g,10.5); assert(math.abs((seen[#seen] or 0)-0.95)<1e-9,'the car ahead brakes: written in full ('..tostring(seen[#seen])..')') end)
 Caps.call=was; assert(ok,err)
 local Slide=require('src/slide'); local t2=Slide.new(); t2.cars[1].offAt=500; Slide.rebase(t2,400); assert(t2.cars[1].offAt==100,'clock moved back: kept in step')
end
-- Formule 1 à Spa, 23 et 24 décembre 2026 : cinq tête-à-queue à deux de front dans la chicane des Combes, 2 s après « priorité au virage » (Martí et
-- Bellotto, Gilsoul et Röjsel) : celle qui cède levait seulement le pied, déjà levé au freinage ; encore à côté, 10 km/h plus vite.
tests.LOCK_THE_ONE_THAT_YIELDS_BRAKES_220W=function()
 local function run(slower,profile,follower)
  local e,f=F.scene(profile or 'C',4); e.g.offsetSign=1; e.g.sideSign=1; E.changed(e); for i=1,f.count do f.cars[i].sideDot=1 end
  F.place(f,1,-5000,100); f.started=true; F.tick(e,f,30)
  for _,i in ipairs({2,3}) do local c=f.cars[i]; c.length=5; c.axleKnown=true; c.axleFront=1.6; c.axleRear=-2; c.mirror=0; c.geomRead=true end
  F.place(f,2,0,150,-2); F.place(f,3,2,150,0); F.tick(e,f,0.3); local two,three=0,0
  for k=1,60 do
   if follower then F.place(f,1,-4.4-follower,150,-2) end; F.place(f,2,0,150-(slower or 0),-2); F.place(f,3,2,150,0)
   for _,i in ipairs({2,3}) do f.cars[i].brake=0.95; f.cars[i].yawRate=0.3 end
   F.tick(e,f,1/60); if k>30 then two=math.max(two,e.commands[2].brake or 0); three=math.max(three,e.commands[3].brake or 0) end
  end
  return two,three,e.states[2].cornerGiveTo
 end
 local two,three,to=run(); assert(to==3,'the scene: car 2 yields to car 3 ('..tostring(to)..')'); assert(two>=K.cornerGiveBrake and two<=0.5,'still beside it: brakes a little ('..two..')'); assert(three==0,'the car with the right does not ('..three..')')
 assert(run(K.cornerGiveDrop+4)==0,'already losing ground: nothing more'); assert(run(nil,nil,4)==0,'a car right behind it: never brakes in front of it'); assert(run(nil,nil,12)>=K.cornerGiveBrake,'in the pack, a car 12 m behind: still yields'); local g=K.cornerGiveBrake; K.cornerGiveBrake=0; local off=run(); K.cornerGiveBrake=g; assert(off==0,'nothing without the rule ('..off..')')
end
-- Nuit du 23 au 24 décembre 2026, sept courses à Monza : aux deux Lesmo, quatre roues dehors 8 fois sur 57 à moins de 6 m de la voiture de devant,
-- 9 fois sur 1 088 plus loin (Jæger trois fois, la voiture du pilote, Alias, Oberti).
tests.LOCK_CLOSE_BEHIND_IN_A_FAST_CORNER_220W=function()
 local D=require('src/director'); local Delta=require('src/delta'); local e,f=F.scene('C',4); f.player=0; f.started=true; E.changed(e); F.tick(e,f,0.1); local s,a=e.states[2],F.place(f,2,1000,180); local L=f.length; local now=1000; e.run.multiClass=false
 local function map(corner,straight) for b=1,e.delta.bins do s.pace[b]=(straight or 230)/3.6 end; for d=60,110,5 do s.pace[Delta.bin((a.spline+d/L)%1,e.delta.bins)]=corner/3.6 end end
 local function lift(gap,lat,exit) now=now+1; s.startOpen=false; s.leavingCorner=exit or false; return D.wakeLift(e,s,a,{front=1,neighbors={{index=3,long=gap+4.5,gap=gap,lat=lat or 0}}},f,now,e.run) end
 map(130); assert(math.abs(lift(3)-(1-K.wakeLevel))<1e-9,'3 m behind before a 130 km/h corner: aims lower'); local mid=lift(6); assert(mid<1 and mid>1-K.wakeLevel,'6 m: less ('..mid..')')
 assert(lift(9)==1,'9 m: nothing, as before'); assert(lift(3,2.5)==1,'beside it: attacks on'); assert(lift(3,0,true)==1,'corner exit: full throttle, as before')
 -- 110 % (4 h 42 : dix tête-à-queue, la plupart seules) : un peu moins dans ces virages, même sans personne devant, sortie comprise.
 s.top=1; assert(math.abs(lift(30)-(1-K.topFastEase))<1e-9,'110 %, alone: aims lower in the fast corner ('..lift(30)..')'); assert(lift(3)<1-K.topFastEase-0.02,'and more so right behind a car'); a.corner=0.4; assert(math.abs(lift(30,0,true)-(1-K.topFastEase))<1e-9,'until the end of the corner'); a.corner=1; map(70); assert(lift(30)==1,'110 %, slow corner: nothing'); map(225); assert(lift(30)==1,'110 %, straight: nothing'); s.top=0; map(130)
 map(70); assert(lift(3)==1,'slow corner: nothing'); map(225); assert(lift(3)==1,'flat out bend: nothing'); assert(K.wakeLevel<=0.05,'a few per cent, no more')
 map(185,185); assert(lift(3)==1,'a car that never exceeds 185 km/h, on a straight: nothing')
 for b=1,e.delta.bins do s.pace[b]=225/3.6 end; for d=-60,25,5 do s.pace[Delta.bin((a.spline+d/L)%1,e.delta.bins)]=(100+math.max(0,d))/3.6 end; for d=30,120,5 do s.pace[Delta.bin((a.spline+d/L)%1,e.delta.bins)]=(130+d)/3.6 end; assert(lift(3)==1,'corner already behind: accelerates, nothing')
 -- Moteur entier : niveau et prudence vraiment changés, collée seulement.
 local function engine(gap) local e2,g=F.scene('C',4); g.player=0; g.started=true; local p2=e2.profiles.C; p2.startDelay=0; p2.startRelax=0; p2.lapseEnabled=false; p2.pressureEnabled=false; E.changed(e2); F.tick(e2,g,0.2); e2.startedAt=e2.time-200; local z=e2.states[2]; local lv,ca=0,0
  for k=1,90 do F.place(g,1,-3000,100); F.place(g,4,3000,100); F.place(g,3,1000+gap+4.5,180); local c=F.place(g,2,1000,180); c.lap=3; c.corner=0.5; c.gas=0.5; z.flW=0; z.flDone=true; z.startOpen=false; for b=1,e2.delta.bins do z.pace[b]=230/3.6 end; for d=60,110,5 do z.pace[Delta.bin((c.spline+d/L)%1,e2.delta.bins)]=130/3.6 end; F.tick(e2,g,1/60) end
  return e2.commands[2].level,e2.commands[2].caution,z.baseCaution end
 local l1,c1,base=engine(3); local l2,c2=engine(20); assert(l1<l2-0.02,'level really lowered ('..l1..', '..l2..')'); assert(c1>=base*1.1 and c1>c2+0.1,'and a little more distance kept ('..c1..', '..c2..')')
 map(130); a.kmh=80; assert(lift(3)==1,'already slow: nothing'); a.kmh=180; f.started=false; assert(lift(3)==1,'before the start: nothing')
end
-- Course du 24 décembre 2026 à 0 h 15 (sec puis pluie) : « prevision pluie dans 900 s », pluie arrivée 70 s après.
tests.LOCK_RAIN_FORECAST_RIGHT_AT_ONCE_220W=function()
 local Wx=require('src/wx'); local e,f=F.scene('C',3); e.profiles.C.weatherLive=true; E.changed(e); F.tick(e,f,0.1); local w=Wx.new(); local now=500; local seen=nil
 f.wxKnown=true; f.wxCurrent=15; f.wxUpcoming=7; f.wxTransition=0; for _=1,20 do now=now+1; Wx.update(w,e,f,now) end; assert(w.forecast=='unknown','no change of weather under way: nothing announced')
 for k=1,6 do now=now+1; f.wxTransition=k/75; Wx.update(w,e,f,now); if w.forecast~='unknown' and not seen then seen=w.forecastIn end end
 for _,late in ipairs({0.5,0.9}) do local v=Wx.new(); local n2,first=900,nil; f.wxTransition=0; for _=1,5 do n2=n2+1; Wx.update(v,e,f,n2) end; for k=1,5 do n2=n2+1; f.wxTransition=(k-late)/75; Wx.update(v,e,f,n2); if v.forecast~='unknown' and not first then first=v.forecastIn end end; assert(first and math.abs(first-73)<=4,'change starting '..late..' s after a reading: right too ('..tostring(first)..' s)') end
 assert(seen and math.abs(seen-74)<=4,'75 s of transition: announced right from the start ('..tostring(seen)..' s)'); assert(math.abs(w.forecastIn-69)<=4,'and still right ('..w.forecastIn..' s)')
end
-- Quinze courses du 23 décembre 2026, 189 contacts : 82 par l'arrière au freinage, dont 30 des 52 appuyés. Toutes les IA freinent au plus tard là où
-- celle de devant a freiné, sauf quand un côté est libre (elles y vont), au premier tour et pendant une attaque.
tests.LOCK_NO_ROOM_BRAKES_WITH_THE_CAR_AHEAD_220W=function()
 local function run(half,first,state,back,lat,behind)
  local e,f=F.scene('C',4); f.started=true; f.player=0; local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0; E.changed(e); F.tick(e,f,0.2); e.startedAt=e.time-200
  local s=e.states[2]; local top=0
  for k=1,45 do
   F.place(f,1,-3000,100); F.place(f,4,3000,100); local b=F.place(f,3,24.5,200,lat or 0); local a=F.place(f,2,0,205,0); if back then s.qsOn=false; s.qsBackAt=e.time end; if behind then F.place(f,4,-behind-4.5,205,0) end; a.leftWidth=half; a.rightWidth=half; a.lap=3; a.brake=0; a.gas=1; b.brake=k>10 and 0.95 or 0
   if first then s.flW=1; s.flDone=false else s.flW=0; s.flDone=true end; if state then s.state=state; s.target=3 end
   F.tick(e,f,1/60); top=math.max(top,e.commands[2].brake or 0)
  end
  return top
 end
 assert(K.followAll and K.stopEnabled,'on by default'); assert(run(1.3)>=0.8,'no room on either side: brakes hard, no later than the car ahead ('..run(1.3)..')')
 for _,g in ipairs({14,25}) do assert(run(1.3,nil,nil,nil,nil,g)>=0.8,'a car '..g..' m behind: brakes just as hard ('..run(1.3,nil,nil,nil,nil,g)..')') end
 assert(run(7)==0,'a free side: no useless braking ('..run(7)..')'); assert(run(1.3,true)==0,'first lap pack: as before ('..run(1.3,true)..')')
 -- Plongée abandonnée (24 décembre, 0 h 05 : Lopez sur Matthews, Martí sur Isnard, 21 et 36 km/h) : elle se rabat, côté libre ou non.
 assert(run(7,nil,nil,true)>=0.8,'gave up its move and comes back behind it: brakes ('..run(7,nil,nil,true)..')'); assert(run(7,nil,nil,true,2.7)>=0.8,'still 0.7 m beside its lane'); assert(run(7,nil,nil,true,4)==0,'clearly beside it: nothing')
 K.followAll=false; local off=run(1.3); K.followAll=true; assert(off==0,'the scene does nothing without the rule ('..off..')')
end
-- Nuit du 23 au 24 décembre 2026, Monza : IA sortie large, revenue sur la piste à 100 km/h, tête-à-queue 0,5 à 1 s après (Ascari, Lesmo ; Calì,
-- Kadokawa, Gilsoul, Alias, Villard) ; aide coupée dehors, déclenchée à 20 ou 40 degrés ; et aide après une touchette plafonnée à 1,2 à l'écriture.
tests.LOCK_BACK_ON_TRACK_IS_HELPED_220W=function()
 local Slide=require('src/slide')
 local t=Slide.new(); local a={valid=true,control=true,name='A',slip=2,kmh=100}; local f={count=1,cars={a}}; local cmd={{}}; local dt=1/60; local now=100
 local function step(n,slip) for _=1,n do now=now+dt; if slip then a.slip=slip end; Slide.step(t,f,cmd,now,dt,true,nil,nil) end; return cmd[1].slideGrip end
 assert(step(30)==1,'on the track: nothing, as before'); a.offtrack=true; assert(step(60)==1,'off the track: AC drives, nothing')
 a.offtrack=false; assert(step(1)==K.slideBackGrip,'back on the track: helped from the first frame'); assert(step(60)==K.slideBackGrip,'one second later: still helped')
 local g=step(math.floor((K.slideBackTime-1-K.slideBackFade*0.5)*60)); assert(g>1.05 and g<K.slideBackGrip,'handed back smoothly ('..g..')'); assert(step(60)==1,'then nothing')
 a.offtrack=true; step(10); a.offtrack=false; step(1); for k=1,8 do now=now+dt; a.slip=3+k*0.6; Slide.step(t,f,cmd,now,dt,true,nil,nil) end
 assert(cmd[1].slideGrip==K.slideHitGrip,'a slide starting right after its return: caught as early as after a touch ('..tostring(cmd[1].slideGrip)..')')
 a.kmh=20; assert(step(1)==1,'almost stopped: nothing'); a.kmh=100; a.player=true; assert(step(1)==1,'never the driver')
 -- Écrit dans le jeu : le plafond laisse passer l'aide après une touchette.
 local H=require('tests/host'); local A=require('src/applier'); local Caps=require('src/caps'); local host=H.create(true); local e,fr=F.scene('J'); local ap=A.new(); assert(A.access(ap))
 for _,c in ipairs(e.commands) do c.active=false end; local c=e.commands[2]; c.active=true; c.levelOwned=true; c.aggressionOwned=false; c.cautionOwned=false; c.level=1; c.offset=0; e.g.levelMode='auto'; e.g.useGripBoost=false; Caps.mode(ap.caps,e.g)
 A.apply(ap,fr,e.commands,e.g,10); c.slideGrip=K.slideHitGrip; A.apply(ap,fr,e.commands,e.g,10.05); assert(math.abs(host.grips[1]-K.gripBase*K.slideHitGrip)<1e-9,'written in full: '..tostring(host.grips[1]))
end
-- Monza, 23 décembre 2026 à 21 h 34, voiture à 110 % : 265 km/h, 20 m derrière une voiture à 97 % qui freine ; elle freinait 0,5 s après, choc à
-- 44 km/h (29 km/h un tour plus tôt) ; ensuite, sortie toute seule à chaque tour, consignes du 110 % gardées après le choc.
tests.LOCK_LEVEL_110_BRAKES_WITH_THE_CAR_AHEAD_220W=function()
 local D=require('src/director'); local A=require('src/applier')
 local function scene(top,gap,lat) return {top=top},{kmh=265,speed=73.6,width=2,brake=0},{count=1,neighbors={{index=1,long=gap+4.5,gap=gap,lat=lat or 0,sa=0}}},{started=true,cars={{brake=0,width=2}}} end
 -- Poursuite complète : 5 % de freinage en plus pour elle, d'elle-même elle ne commence que 0,6 s après ; pédale amenée à K.topQuick par seconde,
 -- prise en compte par le jeu 0,05 s après (22 h : 0,2 s pour arriver à fond, 15 m de trop à 250 km/h).
 local function chase(top,gap,faster,slow)
  local s,a,row,f=scene(top,gap); local dt,now,va,vb,x=1/60,100,265/3.6,(265-(faster or 7))/3.6,gap; local least=gap; local floor=(slow or 100)/3.6; local pedal,late=0,{}
  for k=1,240 do now=now+dt; local t=(k-6)*dt
   f.cars[1].brake=t>=0 and vb>floor and 0.99 or 0; a.speed=va; a.kmh=va*3.6; row.neighbors[1].gap=x; row.neighbors[1].long=x+4.5; row.neighbors[1].sa=(va-vb)*3.6
   local need=D.topFollow(s,a,row,f,now); local own=t>=0.6 and va>100/3.6 and 0.8 or 0
   pedal=need>0 and math.min(need,pedal+K.topQuick*dt) or 0; late[#late+1]=pedal; vb=vb-14*f.cars[1].brake*dt; va=math.max(floor,va-14.7*math.max(late[#late-3] or 0,own)*dt); x=x+(vb-va)*dt; least=math.min(least,x)
  end
  return least
 end
 assert(chase(0,20)<0,'the scene hits without the rule ('..chase(0,20)..' m)'); for _,g in ipairs({8,12,20,30}) do assert(chase(1,g)>0.5,g..' m behind at 265 km/h: no hit ('..chase(1,g)..' m left)') end
 assert(chase(1,30)<16,'30 m behind: not braked far too early ('..chase(1,30)..' m left)')
 assert(chase(1,60,18)>0.5,'60 m behind, 18 km/h faster (lap 2, hit at 42 km/h): no hit ('..chase(1,60,18)..' m left)'); assert(chase(1,20,7,47)>0.5,'20 m behind, same queue: '..chase(1,20,7,47)); assert(chase(1,40,7,47)>0.5,'the queue is down to 47 km/h, brakes released: no hit ('..chase(1,40,7,47)..' m left)')
 -- Pas plus tôt que l'endroit où l'autre a freiné : le temps qui les sépare.
 local s,a,row,f=scene(1,20); D.topFollow(s,a,row,f,10); assert(s.topBusy,'a car ahead in its lane'); f.cars[1].brake=0.99; assert(D.topFollow(s,a,row,f,10.02)==0 and D.topFollow(s,a,row,f,10.15)==0,'not before the place where the other one braked')
 assert(D.topFollow(s,a,row,f,10.4)>=0.9,'then as hard as needed'); s,a,row,f=scene(1,20,2.6); f.cars[1].brake=0.99; D.topFollow(s,a,row,f,10); assert(D.topFollow(s,a,row,f,11)==0 and not s.topBusy,'beside its path: attacks on')
 s,a,row,f=scene(0,20); f.cars[1].brake=0.99; D.topFollow(s,a,row,f,10); assert(D.topFollow(s,a,row,f,11)==0 and not s.topBusy,'100 % and below: nothing changes')
 -- Confiance dans les consignes du 110 %.
 local e={raceGen=1}; local fr={started=true,session=2,wet=0}; local car={}; s={top=1}; D.topTrust(e,s,car,{},fr); assert(s.topTrust==1,'intact')
 s.topHit=3; D.topTrust(e,s,car,{},fr); assert(s.topTrust==1,'a brush: nothing'); s.topHit=29; D.topTrust(e,s,car,{},fr); assert(s.topTrust==0,'29 km/h hit: no more extra pace asked')
 car.inPitBox=true; D.topTrust(e,s,car,{},fr); assert(s.topTrust==1,'pit stop: given back'); car.inPitBox=false; car.offtrack=true; D.topTrust(e,s,car,{},fr); D.topTrust(e,s,car,{},fr); assert(s.topTrust==K.topTrustCut,'one trip off the track: half, once')
 car.offtrack=false; D.topTrust(e,s,car,{},fr); car.offtrack=true; D.topTrust(e,s,car,{},fr); assert(s.topTrust==0,'second one: none'); e.raceGen=2; car.offtrack=false; D.topTrust(e,s,car,{},fr); assert(s.topTrust==1,'new race: given back')
 D.topTrust(e,s,car,{incident=true},fr); assert(s.topTrust==0,'accident: none')
 local eng={run={realisticPace=false},states={{top=1,topTrust=0},{top=1,topTrust=0.5}},commands={{active=true},{active=true}}}; local c={valid=true,control=true}
 assert(A.topHint(eng,1,c,fr)==0 and math.abs(A.topHint(eng,2,c,fr)-K.topHint*0.5)<1e-9,'read by the orders sent to the AI')
end
-- Banc du départ lancé du 23 décembre 2026 : au premier tour, arrivée 133 km/h plus vite sur une file presque arrêtée, à 36 m : l'app ne faisait
-- que lever le pied (règle du premier tour attentif), choc au premier virage.
tests.LOCK_FIRST_LAP_REAL_OBSTACLE_BRAKES_220W=function()
 local function run(gap,ahead)
  local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true; E.changed(e); f.started=false; F.tick(e,f,1/60); f.started=true; F.tick(e,f,1/60); e.startedAt=e.time-15; local s=e.states[2]; local top=0
  for _=1,20 do
   F.place(f,1,-3000,100); F.place(f,4,-3500,100); F.place(f,3,gap+4.4,ahead,0); local a=F.place(f,2,0,170,0); a.corner=0.9; a.brake=0; s.flW=1; s.flDone=false; s.nextPerception=0; F.tick(e,f,1/60); top=math.max(top,e.commands[2].brake or 0) end
  return top
 end
 assert(run(36,37)>=0.5,'133 km/h faster, 36 m: brakes hard ('..run(36,37)..')'); assert(run(60,130)==0,'in the pack, 40 km/h faster at 60 m: no useless braking, as before')
end
-- Remarques du pilote du 23 décembre 2026 (départ de 11 h 58) : « une grande file de voitures à gauche, toutes les IA alignées, alors qu'elles
-- auraient pu se déboîter à droite pour faire l'intérieur » ; « il faut toujours qu'elles essayent de doubler, se décalent, utilisent toute la
-- largeur de la piste ». File au freinage : 200 km/h, 8 m derrière, même vitesse.
tests.LOCK_QUEUE_TAKES_THE_INSIDE_220V=function()
 local D=require('src/director'); local e,f=F.scene('C',4); f.started=true; e.incidents.neutral=false; e.incidents.red=false; local g={offsetSign=-1}; local p=e.run or e.profile
 local gate,inside=D.gate,D.insideSideTest; local dist,turn=80,1
 local a=f.cars[2]; a.width=1.9; a.length=4.5; a.name='A'; a.kmh=200; a.speed=200/3.6; a.gas=0; a.brake=0.5; a.corner=1; a.splineLatValid=true; a.splineLat=0; a.leftWidth,a.leftAhead,a.leftAhead2=7,7,7; a.rightWidth,a.rightAhead,a.rightAhead2=7,7,7
 f.cars[3].width=1.9; f.cars[3].name='B'; f.cars[3].kmh=200; f.cars[4].width=1.9
 local s=e.states[2]; local function fresh() s.offset=0; s.zone=nil; s.yellow=false; s.qsKey=nil; s.qsOn=false; s.qsNext=0; s.lane=0; s.laneActive=false; s.startOpenOffAt=nil; s.freePace=200/3.6 end
 local function row(extra) local r={count=1,front=1,left=false,right=false,neighbors={{index=3,long=12.5,lat=0,gap=8,sa=0}}}; if extra then r.count=2; r.neighbors[2]=extra end return r end
 local function run(r,t0) for k=0,7 do D.queueSide(e,s,a,r,g,f,t0+k*0.1,2,p) end return s.qsOn,s.qsAim end
 local ok,err=pcall(function()
  D.gate=function() return dist end; D.insideSideTest=function() return turn end
  fresh(); local on,aim=run(row(),100); assert(on and aim>1.5,'inside free on that side: takes it ('..tostring(aim)..')')
  turn=-1; fresh(); on,aim=run(row(),200); assert(on and aim<-1.5,'corner the other way: the other side ('..tostring(aim)..')')
  turn=1; fresh(); on,aim=run(row({index=4,long=6,lat=-3.0,gap=1.5,sa=0}),300); assert(on and aim<-1.5,'inside already taken: another free place across the track ('..tostring(aim)..')')
  dist=900; fresh(); on=run(row(),400); assert(not on,'corner far away, same pace: stays in the tow')
  dist=80; turn=0; fresh(); on=run(row(),500); assert(not on,'no corner read: stays')
 end); D.gate=gate; D.insideSideTest=inside; assert(ok,err)
end
return tests
