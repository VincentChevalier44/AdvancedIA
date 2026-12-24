-- 2.0.6 l (relecture adversariale du 18 novembre, sixième tour : relecteurs Q, R et S) : verrous des corrections.
-- Noms terminés par _205. Chargé par tests/extended.lua. Chaque verrou de comportement échoue sur l'arbre d'avant cette
-- passe et passe après ; K_RULESETS_STOP_DISTANCE_205 et K_TIPS_ROUND6_205 (textes) lisent les infobulles. Les verrous
-- partagés avec la 2.0.5 (journal sans io.move) sont dans tests/review205f.lua ; Relancer (décélération, sens changé),
-- la mesure rendue à l'arrêt et la vue compacte en jeu sont des cas de tests/integration_cases.lua.
local F=require('tests/fixture')
local C=require('src/config')
local E=require('src/engine')
local B=require('src/bridge')
local Pits=require('src/pits')
local Quali=require('src/quali')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end

-- ---------------------------------------------------------------------------------------------------------------
-- Q3 : qualifications, tour lancé fini dans une zone jaune qui couvre la ligne (jaune avant ET à l'image du passage) :
-- le jaune vu à l'image du passage compte pour le tour qui finit, refait (décision 3 du pilote, Beta 1.62) ; avant :
-- relevé pour le nouveau tour, le tour fini sous jaune n'était pas refait.
tests.LOCK_QUALI_YELLOW_AT_LINE_205=function()
 local e,f=F.scene('Q',3); e.profiles.Q.qualiTraffic=true; E.changed(e); F.tick(e,f,1/60)
 local c=e.quali.cars[2]
 c.out=false; c.cool=false; c.planned=false; c.noDrop=true
 F.tick(e,f,1/60); assert(e.quali.push[2],'flying lap')
 c.pushLaps=Quali.target(e.runtimeG.seed,2)-1
 local lap=f.cars[2].lap
 for _=1,30 do e.states[2].yellow=true; F.tick(e,f,1/60) end -- 0,5 s dans la zone jaune avant la ligne
 assert(c.yellowLap==lap,'scene: yellow recorded for the lap in progress')
 e.states[2].yellow=true; f.cars[2].lap=lap+1; F.tick(e,f,1/60) -- ligne passée, toujours dans la zone
 assert(c.faultyLap==lap and count(e,'tour refait:')==1 and not c.cool,'flying lap finished under yellow not redone (yellow booked to lap '..c.yellowLap..')')
 -- Image suivante, toujours sous jaune : relevé pour le nouveau tour, comme avant.
 e.states[2].yellow=true; F.tick(e,f,1/60)
 assert(c.yellowLap==lap+1,'next frame under yellow: booked to the new lap ('..c.yellowLap..')')
end

-- ---------------------------------------------------------------------------------------------------------------
-- S1 : pont des apps compagnes : un événement d'une image (infraction au delta, fenêtre des arrêts fermée) compté une
-- fois, aussi quand le moteur s'arrête juste après (pause, fin de séance) ; avant : recompté à chaque image arrêtée.
local function bridgeOut() local o={cars={}}; for k=0,B.layout.maxCars-1 do o.cars[k]={} end; return o end
tests.LOCK_BRIDGE_EVENT_ONCE_205=function()
 local function scene(field,event,stop)
  local e,f=F.scene('C',3)
  local b=B.new('test'); local o=bridgeOut()
  B.publish(b,o,e,f); local before=o[field]
  E.step(e,f,1/60); event(e)
  B.publish(b,o,e,f); local afterEvent=o[field]
  stop(f)
  for _=1,120 do E.step(e,f,1/60); B.publish(b,o,e,f) end
  assert(afterEvent==before+1,field..': event counted ('..before..' -> '..afterEvent..')')
  assert(o[field]==afterEvent,field..': one event counted once per stopped frame ('..(o[field]-afterEvent)..' extra, guard '..tostring(e.guard)..')')
  -- Le moteur repart : plus rien à compter.
  f.paused=false; f.finished=false
  for _=1,10 do E.step(e,f,1/60); B.publish(b,o,e,f) end
  assert(o[field]==afterEvent,field..': counted again once the engine runs')
 end
 local function infraction(e) e.delta.infraction=true; e.delta.infractionKind='vsc'; e.delta.infractionValue=-0.4 end
 local function closed(e) e.pits.justClosed=true end
 scene('deltaInfraction',infraction,function(f) f.paused=true end)
 scene('pitClosedSerial',closed,function(f) f.paused=true end)
 scene('deltaInfraction',infraction,function(f) f.finished=true end)
end

-- ---------------------------------------------------------------------------------------------------------------
-- S2 : pont : durée du relais (stintFor, playerStintFor) toujours publiée après le recalage de l'horloge du moteur
-- (K.timeWrap, course de 24 heures) ; avant : -1 (« inconnu ») jusqu'à l'arrêt suivant. Jamais posé (0, avant le
-- recalage) : -1.
tests.LOCK_BRIDGE_STINT_WRAP_205=function()
 local e,f=F.scene('C',3)
 local b=B.new('test'); local o=bridgeOut()
 e.time=K.timeWrap-1
 e.pits.cars[2].lastStop=e.time-600; e.pits.cars[1].lastStop=e.time-900; e.pits.cars[3].lastStop=0
 B.publish(b,o,e,f)
 local before,beforePlayer=o.cars[1].stintFor,o.playerStintFor
 assert(before>=599 and beforePlayer>=899,'scene: stints published before the wrap')
 assert(o.cars[2].stintFor==-1,'stint never started (0): -1 ('..tostring(o.cars[2].stintFor)..')')
 for _=1,40 do E.step(e,f,1/30) end; B.publish(b,o,e,f)
 assert(e.time<K.timeWrap/2 and e.pits.cars[2].lastStop<0,'scene: engine clock re-based')
 assert(o.cars[1].stintFor>=600 and o.cars[1].stintFor<602,'AI stint published as '..tostring(o.cars[1].stintFor)..' after the engine clock wrap')
 assert(o.playerStintFor>=900 and o.playerStintFor<902,'player stint published as '..tostring(o.playerStintFor)..' after the engine clock wrap')
end

-- ---------------------------------------------------------------------------------------------------------------
-- R1 (textes) : choisir un jeu de règles, quel qu'il soit, rend l'arrêt obligatoire à la distance de la course (règle du
-- pilote, LOCK_MANDATORY_DEFAULT_BY_DISTANCE_203) : base et Endurance l'imposent au-delà de 100 km, F1 et GT ne
-- l'imposent pas en dessous ; les infobulles (FR et EN) ne disent plus le contraire.
local function ai(f) local list={}; for i=1,f.count do local a=f.cars[i]; if a.valid and a.control and not a.player and not a.safetyCar then list[#list+1]=i end end; return list end
local function raceAfterRuleSet(name,laps,length)
 local profiles={}; for _,pr in ipairs(C.profiles) do profiles[pr]=C.defaults(pr) end
 local g={mandatoryManual=true}
 assert(C.applyRules(name,profiles,g))
 local p=profiles.C; p.section_rules=true
 local e,f=F.scene('C',3)
 local run=C.distanceDefault('C',p,g,C.effective('C',p,{}))
 run.pitMessage=true; run.pitTyres=true
 f.sessionLaps=laps; f.leaderLaps=0; f.timedRace=false; f.sessionMinutes=0; f.pitWindowStart=0; f.pitWindowEnd=0; f.started=false; f.length=length
 for i=1,f.count do f.cars[i].bestLap=0; f.cars[i].lap=0 end
 local t=Pits.new()
 local function step(now) Pits.update(t,f,e.commands,run,'C',now,1,function() end,false) end
 step(100); f.started=true
 local called=false
 for lap=0,laps-1 do f.leaderLaps=lap; for i=1,f.count do f.cars[i].lap=lap end; step(101+lap); for _,i in ipairs(ai(f)) do if e.commands[i].rulePit then called=true end end end
 return called
end
tests.K_RULESETS_STOP_DISTANCE_205=function()
 -- 2.2.0 (règles F1 de la FIA, B6.3.8, décision du pilote du 21 déc. 2026 « Adapter les tests ») : en F1, deux gommes
 -- sèches sur toute course sèche, quelle que soit la distance ; base et GT Sprint gardent la distance (100 km) ; WEC : aucun arrêt imposé (décision du
 -- pilote du 21 déc. au soir, règles alignées sur les textes officiels).
 for _,name in ipairs({'base','Endurance','F1','GT'}) do
  if name=='Endurance' then assert(not raceAfterRuleSet(name,26,4615),'WEC rules, 120 km race: a mandatory stop called')
  else assert(raceAfterRuleSet(name,26,4615),name..' rules, 120 km race: no mandatory stop called') end
  if name=='F1' then assert(raceAfterRuleSet(name,8,4591),'F1 rules, 37 km race: the two-compound stop is called (FIA B6.3.8)')
  else assert(not raceAfterRuleSet(name,8,4591),name..' rules, 37 km race: a mandatory stop called') end
 end
 local en,fr=require('src/tips_en'),require('src/tips')
 local bad={}
 local function want(ok,what) if not ok then bad[#bad+1]=what end end
 want(not en.rules.base:find('no mandatory stop',1,true) and en.rules.base:find('100 km',1,true),'EN rules.base')
 want(not fr.rules.base:find('aucun arrêt obligatoire',1,true) and fr.rules.base:find('100 km',1,true),'FR rules.base')
 want(en.rules.F1:find('one stop with a change of dry compound in every dry race, whatever the distance',1,true),'EN rules.F1')
 want(fr.rules.F1:find('un arrêt avec changement de composé sec sur toute course sèche, quelle que soit la distance',1,true),'FR rules.F1')
 want(not en.ui.mandatoryStop:find('leave it off',1,true) and en.ui.mandatoryStop:find('gives it back to the race distance',1,true),'EN ui.mandatoryStop')
 want(not fr.ui.mandatoryStop:find('laissent éteint',1,true) and fr.ui.mandatoryStop:find('le rend à la distance de la course',1,true),'FR ui.mandatoryStop')
 assert(#bad==0,'tooltips that contradict the race-distance rule: '..table.concat(bad,', '))
end

-- ---------------------------------------------------------------------------------------------------------------
-- R4, R5, R7, R8 (textes) : badge DRS tel qu'il est dessiné (disponible et fermé seulement), pas de version de l'app
-- promise sur le panneau de drapeaux, aucun nom de circuit dans les deux infobulles d'exemple, boutons décrits tels
-- qu'ils agissent (graine des personnalités gardée par la remise à zéro ; seules les zones sans manœuvre copiées).
tests.K_TIPS_ROUND6_205=function()
 local en,fr=require('src/tips_en'),require('src/tips')
 local bad={}
 local function want(ok,what) if not ok then bad[#bad+1]=what end end
 want(en.settings.drsAssist:find('while DRS is available and still closed',1,true) and not en.settings.drsAssist:find('when open',1,true),'EN drsAssist')
 want(fr.settings.drsAssist:find('tant que le DRS est disponible et encore fermé',1,true) and not fr.settings.drsAssist:find('quand il est ouvert',1,true),'FR drsAssist')
 want(not en.settings.flagPanel:find('version',1,true),'EN flagPanel version')
 want(not fr.settings.flagPanel:find('version',1,true),'FR flagPanel version')
 for _,key in ipairs({'spawnMode','slowZoneKmh'}) do
  want(not en.settings[key]:find('Nordschleife',1,true) and not en.settings[key]:find('Le Mans',1,true),'EN '..key..' names a track')
  want(not fr.settings[key]:find('Nordschleife',1,true) and not fr.settings[key]:find('Le Mans',1,true),'FR '..key..' names a track')
 end
 want(en.ui.sectionReset:find('except the personality seed',1,true),'EN sectionReset seed')
 want(fr.ui.sectionReset:find('sauf la graine des personnalités',1,true),'FR sectionReset seed')
 want(en.ui.export:find('no-manoeuvre zones',1,true),'EN export')
 want(fr.ui.export:find('zones sans manœuvre',1,true),'FR export')
 assert(#bad==0,'tooltips: '..table.concat(bad,', '))
end

return tests
