-- 2.2.0 (reprise de la version de Codex, décision du pilote du 21 décembre : garder sa version et la corriger) : verrous
-- des corrections du domaine A (réglages par défaut, préréglages, jeux de règles, migration, arrêts, carburant).
-- Apports gardés : Q1/Q2/Q3 et SQ sur choix du joueur seulement, règles F1 2026 de la FIA (deux gommes sèches sur
-- toute la course, Overtake Mode), options d'AC rendues. Le reste revient au comportement de la 2.1.0. Chargé par
-- tests/extended.lua. Noms LOCK_*_220A (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local Sport=require('src/regulations')
local TyreRule=require('src/tyrepolicy')
local Pits=require('src/pits')
local K=C.K
local tests={}
local builtins={'Nordschleife','Circuit','Essais','Qualifications','Course','Endurance'}
-- Rythme réaliste : seulement une option du joueur. Ni les défauts, ni un préréglage, ni la migration ne l'allument ;
-- les préréglages gardent les valeurs de la 2.1.0 (maintien après dégagement 10 s, classe lente non imposée, maintien
-- de ligne au départ coupé en course, Essais 97 % / 6 %, Qualifications et Course sans niveau imposé).
tests.LOCK_REALISTIC_PACE_OFF_220A=function()
 for _,x in ipairs(C.profiles) do assert(C.defaults(x).realisticPace==false,'default realisticPace '..x) end
 for _,name in ipairs(builtins) do for _,x in ipairs(C.profiles) do
  local p=C.preset(name,x,{})
  assert(p.realisticPace==false,'preset '..name..' on '..x..' turned realisticPace on')
  assert(p.yellowHold==10,'preset '..name..' on '..x..': yellowHold '..tostring(p.yellowHold))
  if name~='Endurance' then assert(p.predictableSlowClass==false,'preset '..name..' on '..x..' forced predictableSlowClass') end
 end end
 assert(C.preset('Course','C',{}).startLaneHold==false,'race preset: start lane hold off (decision 1.27)')
 local es=C.preset('Essais','P',{}); assert(es.levelPct==97 and es.paceSpreadPct==6,'Essais 97/6: '..es.levelPct..'/'..es.paceSpreadPct)
 local q=C.preset('Qualifications','Q',{}); local d=C.defaults('Q')
 assert(q.levelPct==d.levelPct and q.paceSpreadPct==d.paceSpreadPct,'Qualifications: no level imposed')
 local r=C.preset('Course','C',{}); local dc=C.defaults('C')
 assert(r.levelPct==dc.levelPct and r.paceSpreadPct==dc.paceSpreadPct,'Course: no level imposed')
 -- Migration d'une sauvegarde 2.1.0 (révision 24) ou plus ancienne : rien d'allumé.
 for _,rev in ipairs({0,3,23,24}) do
  local g=C.validateGlobals(C.globalDefaults); g.dataRevision=rev; g.presetsUsed=true
  local profiles={}; for _,x in ipairs(C.profiles) do profiles[x]=C.defaults(x); profiles[x].configured=true end
  C.migrate(g,profiles,{})
  for _,x in ipairs(C.profiles) do
   assert(profiles[x].realisticPace==false,'migration from '..rev..' turned realisticPace on ('..x..')')
   assert(profiles[x].yellowHold==10,'migration from '..rev..' changed yellowHold ('..x..')')
  end
 end
end
-- Jeux de règles : valeurs de la 2.1.0 hors apports (base vide, F1 1993 avec ravitaillement, F1 2027 avec ses +3 %,
-- GT et Endurance avec BoP, relais de 50 min en Endurance). Choisir un jeu ne touche ni au départ ni à la surcouche
-- Endurance ni à la nuance des classes.
tests.LOCK_RULE_SETS_210_VALUES_220A=function()
 local base=Sport.presets.base; local n=0; for _ in pairs(base) do n=n+1 end
 assert(n==0,'base rule set is empty')
 assert(Sport.presets.F1_1993 and Sport.presets.F1_1993.pitFuel=='refuel','F1 1993: refuelling')
 assert(Sport.presets.F1_1994==nil,'no F1 1994 copy of F1 1993')
 -- Décision du pilote du 21 déc. (soir) : gain de la 2.1.0 rendu à 2026 (2 %), 2027 inchangé (3 %).
 assert(Sport.presets.F1_2026.overtakeModeBoostPct==2 and Sport.presets.F1_2027.overtakeModeBoostPct==3,'Overtake Mode gain: 2 % in 2026, 3 % in 2027')
 assert(Sport.presets.GT.bopEnabled==true and Sport.presets.GT.pitWindowOpenPct==42 and Sport.presets.GT.pitWindowClosePct==58,'GT 2.1.0 values')
 assert(Sport.presets.Endurance.bopEnabled==true and Sport.presets.Endurance.maxStintMin==50,'Endurance 2.1.0 values')
 for _,set in ipairs({'F1','F1_2026','GT','Endurance','base'}) do
  local profiles={}; for _,x in ipairs(C.profiles) do profiles[x]=C.preset(C.recommended[x] or 'Course',x,{}) end
  profiles.C.raceStart='rolling'; profiles.C.classNuance=true; profiles.C.enduranceOverlay=true
  C.applyRules(set,profiles)
  assert(profiles.C.raceStart=='rolling','rule set '..set..' overwrote raceStart')
  assert(profiles.C.classNuance==true and profiles.C.enduranceOverlay==true,'rule set '..set..' turned off class nuance / endurance overlay')
 end
end
-- Préréglage de la journée circuit : toutes les variantes Kunos de la Nordschleife (nordschleife, endurance,
-- endurance_cup, touristenfahrten) prennent le préréglage Nordschleife, comme en 2.1.0.
tests.LOCK_NORDSCHLEIFE_LAYOUTS_220A=function()
 for _,layout in ipairs({'nordschleife','endurance','endurance_cup','touristenfahrten',''}) do
  assert(C.trackDayPreset('ks_nordschleife',20800,layout)=='Nordschleife','layout '..layout)
 end
 assert(C.trackDayPreset('ks_red_bull_ring',4300,'layout_gp')=='Circuit','other tracks: Circuit')
end
-- Q1/Q2/Q3 (et Hyperpole) : jamais par la migration ; une sauvegarde 2.1.0 aux règles F1 garde des qualifications
-- classiques. Seul un choix explicite du joueur (jeu de règles choisi) les active.
tests.LOCK_MIGRATION_NO_QUALI_FORMAT_220A=function()
 for _,rev in ipairs({0,2,24}) do
  local g=C.validateGlobals(C.globalDefaults); g.dataRevision=rev; g.presetsUsed=true
  local profiles={}; for _,x in ipairs(C.profiles) do profiles[x]=C.defaults(x); profiles[x].configured=true end
  -- Valeurs exactes du jeu F1 2026 de la 2.1.0 (sauvegarde 2.1.0), sans identifiant de jeu.
  local old={neutralization='vsc',mandatoryStops=1,pitWindowOpenPct=20,pitWindowClosePct=95,pitCompoundChange=true,redFlagWork=true,overtakeMode=true,rulesDrsLaps=0,pitFuel='plan',redRestart='standing'}
  for _,x in ipairs(C.ruleProfiles) do
   local p=profiles[x]
   for _,s in ipairs(C.ruleSchema) do local v=old[s.key]; if v==nil then v=s.defaults[x] end; p[s.key]=v end
   p.sport=''
  end
  C.migrate(g,profiles,{})
  for _,x in ipairs(C.ruleProfiles) do assert((profiles[x].sport or '')=='','migration from '..rev..' set a rule set id on '..x) end
  local run=C.effective('Q',profiles.Q,g); C.distanceDefault('Q',profiles.Q,g,run,nil)
  assert(run.format==nil,'migration from '..rev..': qualifying format '..tostring(run.format))
 end
 -- Sauvegarde d'avant la 1.4 (révision 2) aux règles F1 de l'époque : reprise aux valeurs F1 de la 2.1.0, sans identifiant.
 local g2=C.validateGlobals(C.globalDefaults); g2.dataRevision=2; g2.presetsUsed=true
 local old2={neutralization='vsc',mandatoryStops=1,pitWindowOpenPct=20,pitWindowClosePct=80,pitCompoundChange=true,overtakeMode=true}
 local pr2={}; for _,x in ipairs(C.profiles) do pr2[x]=C.defaults(x); pr2[x].configured=true end
 for _,x in ipairs(C.ruleProfiles) do local p=pr2[x]; for k,v in pairs(old2) do p[k]=v end; p.sport='' end
 C.migrate(g2,pr2,{})
 for _,x in ipairs(C.ruleProfiles) do assert((pr2[x].sport or '')=='' and pr2[x].mandatoryStops==1,'pre-1.4 F1 save: 2.1.0 values without a rule set id ('..x..')') end
 local run2=C.effective('Q',pr2.Q,g2); C.distanceDefault('Q',pr2.Q,g2,run2,nil)
 assert(run2.format==nil,'pre-1.4 F1 save: qualifying format '..tostring(run2.format))
 -- Choix explicite : F1 2026 choisi par le joueur, format des qualifications actif en Q.
 local g=C.validateGlobals(C.globalDefaults)
 local profiles={}; for _,x in ipairs(C.profiles) do profiles[x]=C.defaults(x) end
 C.applyRules('F1_2026',profiles)
 local run=C.effective('Q',profiles.Q,g); C.distanceDefault('Q',profiles.Q,g,run,nil)
 -- Décision du pilote du 24 décembre 2026 (questionnaire, inverse celle du 21) : allumé par le préréglage Qualifications ; décoché : qualifications libres.
 assert(profiles.Q.qualiFormat==true and run.format~=nil,'F1 2026 chosen, qualifying preset: official format (owner, 24 Dec 2026)')
 profiles.Q.qualiFormat=false
 run=C.effective('Q',profiles.Q,g); C.distanceDefault('Q',profiles.Q,g,run,nil)
 assert(run.format==nil,'official format unticked: free qualifying')
 profiles.Q.qualiFormat=true
 run=C.effective('Q',profiles.Q,g); C.distanceDefault('Q',profiles.Q,g,run,nil)
 assert(run.format~=nil,'explicit F1 2026 choice and official format asked: qualifying format available')
end
-- Arrêt obligatoire selon la distance : GT Sprint et base, comme en 2.1.0 ; WEC : aucun arrêt imposé par le règlement
-- (décision du pilote du 21 déc. au soir, règles alignées sur les textes officiels) ; F1 : règle des deux gommes de
-- la FIA (article B6.3.8) sur toute course, pas de seuil de distance.
tests.LOCK_DISTANCE_STOP_NON_F1_220A=function()
 local g={mandatoryManual=false}
 for _,set in ipairs({'Endurance','GT','base'}) do
  local profiles={}; for _,x in ipairs(C.profiles) do profiles[x]=C.defaults(x) end
  C.applyRules(set,profiles); local p=profiles.C; p.section_rules=true
  local run=C.distanceDefault('C',p,g,C.effective('C',p,g))
  if set=='Endurance' then assert(run.mandatoryByDistance~=true and run.mandatoryStops==0,'WEC: no mandatory stop')
  else assert(run.mandatoryByDistance==true and run.mandatoryStops==1,set..': distance stop rule on') end
 end
 local profiles={}; for _,x in ipairs(C.profiles) do profiles[x]=C.defaults(x) end
 C.applyRules('F1',profiles); local p=profiles.C; p.section_rules=true
 local run=C.distanceDefault('C',p,g,C.effective('C',p,g))
 assert(run.mandatoryByDistance~=true,'F1: no distance stop rule')
 -- Sauvegarde 2.1.0 aux règles F1 (valeurs exactes, sans identifiant) : reconnue « F1 », règle de la distance de la 2.1.0.
 local legacy={neutralization='vsc',mandatoryStops=1,pitWindowOpenPct=20,pitWindowClosePct=95,pitCompoundChange=true,redFlagWork=true,pitFuel='plan',redRestart='standing'}
 local q=C.preset('Course','C',{}); for _,s in ipairs(C.ruleSchema) do local v=legacy[s.key]; if v==nil then v=s.defaults.C end; q[s.key]=v end
 q.sport=''; q.section_rules=true
 assert(C.ruleCategory('C',q,C.switchKeys)=='F1' and C.closestRuleCategory('C',q,C.switchKeys)=='F1','2.1.0 F1 save still shown as F1')
 local r2=C.distanceDefault('C',q,g,C.effective('C',q,g))
 assert(r2.mandatoryByDistance==true and not r2.tyreRule and r2.format==nil,'2.1.0 F1 save: 2.1.0 distance rule, no two-compound rule')
end
-- Règle des deux gommes (F1, fenêtre 0-100 %) : l'arrêt d'une IA compte quand il est fait, même gomme illisible ou
-- changement refusé par AC ; jamais rappelée à chaque tour ensuite, jamais mise hors classement pour ça.
tests.LOCK_TYRE_STOP_COUNTED_UNKNOWN_220A=function()
 for _,known in ipairs({false,true}) do
  local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C); C.applyRules('F1',e.profiles); E.changed(e)
  f.sessionLaps=20; f.leaderLaps=8
  local a=f.cars[2]; a.tyresKnown=known; a.compoundIndex=0; a.dryCompounds={[0]=true,[1]=true}
  if known then a.tyreNames={[0]='S',[1]='M'}; a.dryList={0,1} end
  F.tick(e,f,0.5)
  assert(e.pits.tyreRule,'two-compound rule active')
  a.pit=true; a.inPitBox=true; a.kmh=0; F.tick(e,f,2)
  -- AC remonte le même composé (changement refusé) ou composé illisible.
  a.inPitBox=false; a.kmh=60; F.tick(e,f,1); a.pit=false; a.kmh=180; F.tick(e,f,1)
  assert(e.pits.cars[2].windowStops==1,'stop counted when made (tyresKnown='..tostring(known)..')')
  local calls=0
  for lap=9,19 do f.leaderLaps=lap; a.lap=lap; F.tick(e,f,1); if e.commands[2].rulePit then calls=calls+1 end end
  assert(calls==0,'recalled '..calls..' time(s) after a counted stop (tyresKnown='..tostring(known)..')')
  assert(e.pits.cars[2].windowStops==1,'never taken back')
  a.finished=true; assert(TyreRule.verdict(e,a,2)=='','no disqualification after a counted stop')
 end
end
-- Hors classement pour les pneus : seulement sur preuve (gommes connues depuis le départ, pneus réellement changés
-- par AC à un arrêt, toujours une seule gomme sèche) ; sinon rien, ni sanction ni « à vérifier ».
tests.LOCK_TYRE_DQ_PROVEN_ONLY_220A=function()
 -- Owner's decision of 21 Dec 2026 (« Joueur seul, sur preuve »): only the player, only on proof; never an AI car.
 local function scene(over,player)
  local c={identity='x',windowStops=0,startObserved=true,catalog=true,unknownStart=false,unverified=false,setPending=false,lastCompound=0,usedCount=1,setVisits=1,wetUsed=false,noSecondDry=false}
  for k,v in pairs(over or {}) do c[k]=v end
  local e={pits={tyreRule=true,waived=false,cars={[2]=c}},run={tyreRule=true,mandatoryStops=1,aiPenalties=true,playerPenalties=true},g={enabled=true},incidents={red=false}}
  local a={identity='x',finished=true,compoundIndex=0,pit=false,teleport=false,player=player and true or false}
  return TyreRule.verdict(e,a,2)
 end
 assert(scene(nil,false)=='' and scene({setVisits=0},false)=='','an AI car is never disqualified for its tyres')
 assert(scene(nil,true)=='dq','player, proven: one dry compound after a stop')
 assert(scene({setVisits=0},true)=='dq','player who never stopped, compounds read from the start: out of the rule')
 assert(scene({unverified=true},true)=='','compound unreadable at some point: nothing')
 assert(scene({catalog=false},true)=='','unknown compound catalogue: nothing')
 assert(scene({unknownStart=true},true)=='','start not observed: nothing')
 assert(scene({setPending=true},true)=='','stop evidence pending: nothing')
 assert(scene({windowStops=1},true)=='','stop counted: nothing')
 assert(scene({usedCount=2},true)=='' and scene({wetUsed=true},true)=='' and scene({noSecondDry=true},true)=='','rule met or exempt: nothing')
end
-- Appel prioritaire de fin de fenêtre (fenêtre courte, grand plateau) : jamais plus de K.pitConcurrentMax IA appelées
-- à la fois (LOCK_PIT_CALLS_SHORT_WINDOW_205 ne passait pas par ce chemin).
tests.LOCK_PIT_PRIORITY_CAP_220A=function()
 local count,laps=30,5
 local e,f=F.scene('C',count)
 local p=C.defaults('C'); p.section_rules=true; p.mandatoryStops=1; p.pitWindowOpenPct=20; p.pitWindowClosePct=70
 local run=C.distanceDefault('C',p,{mandatoryManual=true},C.effective('C',p,{})); run.pitMessage=false
 f.sessionLaps=laps; f.timedRace=false; f.sessionMinutes=0; f.pitWindowStart=0; f.pitWindowEnd=0; f.started=true; f.length=5000
 local t=Pits.new()
 for i=1,count do local a=f.cars[i]; a.lap=3; a.spline=0.05+0.02*i; a.splineValid=true; a.pit=false; a.kmh=180 end
 f.leaderLaps=3
 local maxCalled=0
 for step=1,40 do
  for i=1,count do f.cars[i].spline=math.min(0.99,0.05+0.02*i+step*0.01) end
  Pits.update(t,f,e.commands,run,'C',step*0.25,1,nil,false,nil,false,false)
  local called=0; for i=2,count do if e.commands[i].rulePit and not f.cars[i].pit then called=called+1 end end
  if called>maxCalled then maxCalled=called end
 end
 assert(maxCalled>=K.pitConcurrent,'last lap of the window: calls made ('..maxCalled..')')
 assert(maxCalled<=K.pitConcurrentMax,'last lap of the window, 29 AI owing: '..maxCalled..' called at once (at most '..K.pitConcurrentMax..')')
end
-- Sans ravitaillement (F1 depuis 2010, carburant « plan ») : réservoir trop court pour l'arrivée, l'arrêt donne le
-- carburant qui manque et la stratégie prévoit l'arrêt ; un plein qui tient n'ajoute rien. Jamais de panne sèche
-- provoquée par l'app.
tests.LOCK_NO_REFUEL_NEVER_DRY_220A=function()
 local e,f=F.scene('C',3); C.applyRules('F1',e.profiles); E.changed(e); F.tick(e,f,0.1)
 local p=e.run; assert(p.noRefuel==true and p.pitFuel=='plan','F1: no refuelling, race fuel planned')
 local t=Pits.new()
 f.started=true; f.sessionLaps=30; f.timedRace=false; f.fuelRate=1
 for i=1,3 do local a=f.cars[i]; a.fuel=8; a.maxFuel=100; a.fuelPerLap=2; a.lap=10; a.pit=false end
 for i=1,3 do e.commands[i].rulePit=i==2 end
 Pits.fuel(t,f,e.commands,p,'C',100,false)
 local need=20*2
 assert(e.commands[2].fuelTarget>=need,'short tank: fuel to the finish given ('..e.commands[2].fuelTarget..' L)')
 f.cars[2].fuel=60; Pits.fuel(t,f,e.commands,p,'C',100,false)
 assert(e.commands[2].fuelTarget==60,'enough to finish: nothing added')
 -- Stratégie : 25 tours à faire, 4 L à bord, 3 L par tour : arrêt carburant prévu.
 local s,fs=F.scene('C',3); C.applyRules('F1',s.profiles); s.profiles.C.strategyEnabled=true; E.changed(s)
 fs.sessionLaps=30; fs.leaderLaps=5; fs.timedRace=false; fs.sessionMinutes=0; fs.started=true; fs.fuelRate=1
 for i=1,fs.count do fs.cars[i].lap=5 end
 s.strategy.wearTrust='trusted'
 local a=fs.cars[2]; s.states[2].persona.strategyRisk=0.5; a.fuel=4; a.maxFuel=60; a.fuelPerLap=3
 F.tick(s,fs,K.strategyRetry+0.2)
 local c=s.strategy.cars[2]
 assert(c.planned and c.limit=='fuel' and c.stops>=1,'no refuelling rule, short tank: fuel stop planned ('..tostring(c.stops)..', '..tostring(c.limit)..')')
end
-- Jeux de règles de la 2.1.0 (GT, Endurance) : aucune série attachée, donc ni fermeture des stands au tour (WEC), ni
-- équipages, comme en 2.1.0 ; FCY à 80 km/h fixes en revanche (WEC 14.5.1, SRO 39.4, décision du pilote du 21 déc. au soir) ; les jeux ajoutés par Codex (GT Endurance, Macau, Le Mans) gardent
-- les leurs. Choisir un jeu de règles n'allume pas non plus les programmes d'essais réalistes (option du joueur).
tests.LOCK_RULE_SET_210_IDS_NO_SERIES_220A=function()
 local function run(set,profile)
  local profiles={}; for _,x in ipairs(C.profiles) do profiles[x]=C.defaults(x) end
  C.applyRules(set,profiles); local p=profiles[profile or 'C']; p.section_rules=true
  return C.distanceDefault(profile or 'C',p,{mandatoryManual=true},C.effective(profile or 'C',p,{}))
 end
 for _,set in ipairs({'GT','Endurance','base'}) do
  local r=run(set); assert(r.series==nil and r.fcyLimit==(set~='base' and 80 or nil),set..': series '..tostring(r.series)..', FCY limit '..tostring(r.fcyLimit))
 end
 assert(run('LeMans').series=='WEC' and run('GT_Endurance').series=='GT','added sets keep their series')
 -- Décision du pilote du 24 décembre 2026 (questionnaire, inverse celle du 21) : format officiel allumé par le préréglage Qualifications, jamais avec les règles de base.
 assert(run('Endurance','Q').format=='wec' and run('base','Q').format==nil,'qualifying preset: the format of the rule set chosen, none with the base rules (owner, 24 Dec 2026)')
 do local profiles={}; for _,x in ipairs(C.profiles) do profiles[x]=C.defaults(x) end
  C.applyRules('Endurance',profiles); local p=profiles.Q; p.section_rules=true; p.qualiFormat=false
  assert(C.distanceDefault('Q',p,{mandatoryManual=true},C.effective('Q',p,{})).format==nil,'unticked: free qualifying, whatever the rule set') end
 do
  local profiles={}; for _,x in ipairs(C.profiles) do profiles[x]=C.defaults(x) end
  C.applyRules('Endurance',profiles); local p=profiles.Q; p.section_rules=true; p.qualiFormat=true
  assert(C.distanceDefault('Q',p,{mandatoryManual=true},C.effective('Q',p,{})).format=='wec','Endurance chosen and official format asked: Hyperpole format')
 end
 -- Essais, mêmes valeurs, jeu F1 choisi ou non : mêmes programmes (rythme réaliste coupé).
 local differ=0
 for seed=1,30 do
  local programs={}
  for k,sport in ipairs({'F1',''}) do
   local e,f=F.scene('P',3); C.applyRules('F1',e.profiles)
   e.profiles.P.sport=sport; e.profiles.P.qualiRuns=true; e.profiles.P.realisticPace=false
   e.runtimeG.seed=seed; e.g.seed=seed; E.changed(e)
   f.left=3000; f.time=10
   local a=f.cars[2]; a.tyresKnown=true; a.compoundIndex=1; a.tyreNames={[0]='H',[1]='M',[2]='S'}; a.dryCompounds={[0]=true,[1]=true,[2]=true}
   a.fuel=40; a.maxFuel=60; a.fuelPerLap=2.5; a.lastLap=90; a.bestLap=88; a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0
   F.tick(e,f,0.1)
   programs[k]=e.runs.cars[2].program
  end
  assert(programs[2]~='','practice programme drawn')
  if programs[1]~=programs[2] then differ=differ+1 end
 end
 assert(differ==0,'F1 rule set changed '..differ..' practice programme(s) without the realistic pace option')
end
return tests
