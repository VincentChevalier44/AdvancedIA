-- 2.0.6 r (passe 15, étude 14 du 25 novembre, décisions du pilote du 25 novembre : « moins de neutralisations partout »,
-- valeurs proposées) : incident majeur seulement pour une voiture qui bloque la trajectoire des IA ou plusieurs voitures
-- immobilisées en piste, jamais pendant les essais de redémarrage de l'app hors de la trajectoire ; voiture de sécurité
-- à partir de 3 voitures ou d'une immobilisation longue ; fin de neutralisation 10 s après la piste dégagée ; double jaune
-- pour une voiture arrêtée juste au-delà du bord. Chargé par tests/extended.lua. Noms LOCK_*_206 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local J=require('src/journal')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
-- Course (règles F1 par défaut : VSC), sans drapeau rouge ni voiture de sécurité sur la grille, loin du départ : joueur à
-- -6000 m, voiture 2 à -4000 m, les autres réparties devant à 150 km/h.
-- 2.0.6 (passe 31, décision du pilote du 30 novembre) : fonction de dépannage de CSP en service comme en jeu
-- (e.teleportCap) ; cap=false : sans elle (comportement d'avant, celui d'un CSP sans cette fonction).
local function race(n,mode,setup,cap)
 local e,f=F.scene('C',n or 4); local p=e.profiles.C
 p.neutralization=mode or 'vsc'; p.redFlagEnabled=false
 if setup then setup(e,f,p) end
 E.changed(e); e.startedAt=-1000
 if cap~=false then e.teleportCap=true end
 F.place(f,1,-6000,150); F.place(f,2,-4000,150)
 for i=3,f.count do F.place(f,i,1000*(i-2),150) end
 F.tick(e,f,1)
 return e,f,e.incidents
end
-- Voiture i arrêtée en piste à z m, à x m de la trajectoire (lue comme en jeu, tests/fixture.lua F.sense) ; broken :
-- moteur cassé (aucun essai de redémarrage).
local function stop(f,i,z,x,broken) local a=F.place(f,i,z,0,x); if broken then a.engineLife=0 end; return a end
-- Image par image ; tow : une IA dépannée (commande de l'app, jamais pendant ses essais de redémarrage, comme
-- src/applier.lua) quitte la piste à l'image suivante, comme en jeu. Rend vrai si une neutralisation a été vue.
local function watch(e,f,seconds,tow)
 local seen=false
 for _=1,math.floor(seconds*60+0.5) do
  F.tick(e,f,1/60)
  seen=seen or e.incidents.neutral
  if tow then for i=2,f.count do if e.commands[i].recover and not e.incidents.cars[i].rejoining and not f.cars[i].pit then f.cars[i].pit=true; f.cars[i].kmh=0 end end end
 end
 return seen
end

tests.K_206B=function()
 assert(K.majorLineLat==2.0 and K.majorOffLineExtra==30,'pass 15 constants (item 1)')
end

-- (A) Seule, hors de la trajectoire : jaune local (double, sur l'asphalte), aucune neutralisation au délai réglé ; incident
-- majeur K.majorOffLineExtra s plus tard ; deux voitures : incident majeur au délai réglé, où qu'elles soient.
tests.LOCK_NEUTRAL_OFF_LINE_206=function()
 local extra=K.majorOffLineExtra or 30
 local e,f,t=race(nil,nil,nil,false); stop(f,3,1000,3.5,true)
 local major=e.run.majorIncidentTime
 local seen=watch(e,f,20)
 local c=t.cars[3]
 assert(c.incident and c.onTrack and c.still>=19,'scene: stopped on the asphalt for 20 s ('..string.format('%.1f',c.still)..')')
 assert(not seen and not t.neutral,'off the line (3.5 m): no neutralisation at 20 s')
 assert(c.double and c.zoneDouble,'local double yellow kept')
 local line='pas de neutralisation: Driver_3 arretee hors de la trajectoire (3.5 m), jaune local'
 assert(count(e,line)==1,'said once per incident ('..count(e,'pas de neutralisation')..')')
 assert(J.english(line)=='no neutralisation: Driver_3 stopped off the line (3.5 m), local yellow',tostring(J.english(line)))
 seen=watch(e,f,major+extra-1-c.still)
 assert(not seen,'still no neutralisation just before majorIncidentTime + K.majorOffLineExtra s ('..string.format('%.1f',c.still)..')')
 watch(e,f,2)
 assert(t.neutral and t.neutralMode=='vsc','off the line, still there: major incident K.majorOffLineExtra s later')
 assert(count(e,'pas de neutralisation')==1,'never said twice')
 -- Deux voitures hors de la trajectoire (des deux côtés) : incident majeur au délai réglé.
 e,f,t=race(nil,nil,nil,false); stop(f,3,1000,3.5,true); stop(f,4,2000,-3.5,true)
 assert(not watch(e,f,major-0.5),'two cars: not before the set delay')
 watch(e,f,1)
 assert(t.neutral and t.neutralMode=='vsc' and count(e,'pas de neutralisation')==0,'two cars stopped on track: VSC at the set delay, no off-line line')
 -- Règles de base (jaune local) : jamais la ligne.
 e,f,t=race(4,'local',nil,false); stop(f,3,1000,3.5,true); watch(e,f,20)
 assert(not t.neutral and count(e,'pas de neutralisation')==0,'base rules: no line')
 -- 2.0.6 (passe 31, décision du pilote du 30 novembre, Q1 a, accord du pilote) : avec la fonction de dépannage de CSP
 -- (comme en jeu), une IA cassée hors de la trajectoire est jugée hors d'état de rouler : VSC au verdict, sa raison,
 -- jamais la ligne « pas de neutralisation » ; deux IA cassées : VSC au verdict ; règles de base : aucune neutralisation,
 -- aucune ligne, dépannée.
 -- 2.0.8-test2h5 (courses du pilote du 6 décembre : VSC de 42 s pour une IA cassée à 3,4 m de la trajectoire, dépannée 3 s
 -- plus tard ; décision du pilote du 6 décembre, règle C ; partie adaptée avec l'accord du pilote du 6 décembre au soir,
 -- questionnaire « une et deux voitures ») : hors de la trajectoire, une IA
 -- cassée n'est plus neutralisée : jaune local, dépannée, jamais la ligne « pas de neutralisation » ; deux IA cassées hors
 -- de la trajectoire : de même (avant : VSC au verdict ; sur la trajectoire, la VSC reste : LOCK_BROKEN_CAR_REMOVED_206).
 e,f,t=race(); stop(f,3,1000,3.5,true)
 assert(not watch(e,f,4) and not t.neutral,'broken, off the line, with the tow function: no neutralisation (owner decision of 6 Dec)')
 assert(count(e,'neutralisation:')==0 and e.commands[3].recover,'towed, no neutralisation line')
 e,f,t=race(); stop(f,3,1000,3.5,true); stop(f,4,2000,-3.5,true)
 assert(not watch(e,f,4) and count(e,'neutralisation:')==0 and e.commands[3].recover and e.commands[4].recover,'two broken cars off the line: towed, no neutralisation')
 e,f,t=race(4,'local'); stop(f,3,1000,3.5,true)
 assert(not watch(e,f,20) and count(e,'pas de neutralisation')==0 and e.commands[3].recover,'base rules: no neutralisation, no line, towed')
end

-- (A) Sur la trajectoire, ou écart inconnu : VSC au délai réglé, comme avant (aussi pendant les essais de redémarrage).
-- Comportement inchangé : passe aussi sur l'arbre d'avant (N/rv4).
tests.LOCK_NEUTRAL_ON_LINE_206=function()
 local function check(x,broken,unknown,label)
  local e,f,t=race(nil,nil,nil,not broken); local a=stop(f,3,1000,x,broken)
  if unknown then f.senseOff=true; a.lineLatValid=false; a.splineLatValid=false; a.trackLatValid=false; a.lineDistValid=false end
  local major=e.run.majorIncidentTime
  assert(not watch(e,f,major-0.5),label..': not before the set delay')
  watch(e,f,1)
  assert(t.neutral and t.neutralMode=='vsc',label..': VSC at the set delay')
  assert(count(e,'pas de neutralisation')==0,label..': no off-line line')
  return e,t
 end
 check(0.5,true,false,'0.5 m from the line')
 check(K.majorLineLat or 2,true,false,'exactly K.majorLineLat m')
 check(-1.5,true,false,'other side, 1.5 m')
 check(3.5,true,true,'unknown lateral')
 local _,t=check(0.5,false,false,'on the line while the app restarts it')
 -- 2.0.8-test2h22 (« Dégager en 6 s », adapté avec l'accord du pilote du 7 décembre) : sur la trajectoire, un seul essai puis
 -- le verdict, avant le délai réglé ; au banc personne ne la dépanne : la VSC tombe au délai, verdict déjà rendu (avant :
 -- essais encore en cours à la VSC). En jeu, elle est dépannée avant le délai.
 assert(t.cars[3].cannot and not t.cars[3].rejoining and t.cars[3].rejoinTries==1,'scene: one restart attempt, verdict before the VSC ('..tostring(t.cars[3].cannot)..')')
 -- 2.0.8 (série du 8 décembre) : là où le dégagement rapide ne joue pas (départ, premier tour : comme K.trackClear coupé),
 -- les essais sont encore en cours au délai réglé : sur la trajectoire, la VSC tombe quand même (contrôle d'avant le 7 décembre).
 local clear=K.trackClear; K.trackClear=false
 local ok,err=pcall(function()
  local _,t2=check(0.5,false,false,'on the line, attempts still running')
  assert(t2.cars[3].rejoining and not t2.cars[3].cannot,'scene: attempts still running at the VSC')
 end)
 K.trackClear=clear; assert(ok,err)
 -- 2.0.6 (passe 31, Q1 a, accord du pilote) : avec la fonction de dépannage de CSP, une IA cassée sur la trajectoire (ou
 -- écart inconnu) : VSC au verdict, sans attendre le délai réglé, avec sa raison.
 for _,x in ipairs({0.5,-1.5}) do
  local e,f,u=race(); stop(f,3,1000,x,true)
  assert(watch(e,f,4) and u.neutralMode=='vsc' and count(e,'neutralisation: vsc (IA hors d etat de rouler : Driver_3)')==1,x..' m, broken, with the tow function: VSC at the verdict')
 end
 local e,f,u=race(); local a=stop(f,3,1000,3.5,true)
 f.senseOff=true; a.lineLatValid=false; a.splineLatValid=false; a.trackLatValid=false; a.lineDistValid=false
 assert(watch(e,f,4) and u.neutralMode=='vsc','unknown lateral, broken, with the tow function: VSC at the verdict')
end

-- (B) Hors de la trajectoire, essais de redémarrage de l'app en cours : jamais d'incident majeur pendant les essais
-- (au plus K.rejoinMaxTime s), puis dépannée au verdict ; jamais de VSC, seule ou à deux.
tests.LOCK_NEUTRAL_REJOIN_206=function()
 -- 2.0.8-test2h22 (décision du pilote du 7 décembre, « Dégager en 6 s » ; adapté avec son accord du même jour) : à moins de
 -- K.rejoinPlaceLat m de la trajectoire, une IA intacte n'a plus qu'un essai en course : scènes à 6 m (avant : 3,5 m),
 -- tous les contrôles inchangés.
 local e,f,t=race(); stop(f,3,1000,6)
 assert(not watch(e,f,16),'off the line, restarting: no VSC at 16 s')
 local c=t.cars[3]
 assert(c.rejoining and c.rejoinTries>=2 and not c.cannot,'scene: restart attempts running ('..c.rejoinTries..')')
 assert(not watch(e,f,50,true),'never a VSC for it')
 assert(f.cars[3].pit and count(e,'IA accidentee ne peut plus rouler: ne repart pas apres 3 essai(s), Driver_3')==1,'verdict, then towed')
 -- Deux voitures hors de la trajectoire, toutes deux en essais : aucune VSC, puis dépannées.
 e,f,t=race(); stop(f,3,1000,6); stop(f,4,2000,-6)
 assert(not watch(e,f,20),'two cars off the line, restarting: no VSC at 20 s')
 assert(t.cars[3].rejoining and t.cars[4].rejoining,'scene: both restarting')
 assert(not watch(e,f,50,true) and f.cars[3].pit and f.cars[4].pit,'both towed after their verdict, never a VSC')
 -- Grâce bornée : essais qui ne finissent jamais (K.rejoinGap énorme) : incident majeur une fois K.rejoinMaxTime s
 -- d'essais passées.
 local gap=K.rejoinGap; K.rejoinGap=1e6
 local ok,err=pcall(function()
  e,f,t=race(); stop(f,3,1000,6); stop(f,4,2000,-6)
  assert(not watch(e,f,K.rejoinStill+K.rejoinMaxTime-2),'bounded grace: none before K.rejoinMaxTime s of attempts')
  watch(e,f,4)
  assert(t.neutral and t.cars[3].rejoining and t.cars[4].rejoining,'bounded grace: VSC once K.rejoinMaxTime s of attempts are over')
 end)
 K.rejoinGap=gap
 assert(ok,err)
end

-- Course avec la voiture de sécurité sur la grille (voiture 7, garée à son stand) et l'escalade en service.
local function scRace(mode)
 return race(7,mode,function(e,f,p) p.safetyCarEscalation=true; e.g.safetyCarModel='sc_car'; f.cars[7].id='sc_car' end)
end
local function parkSc(f) F.place(f,7,9000,0); f.cars[7].pit=true; f.cars[7].inPitBox=true end

tests.K_206B_ESCALATE=function()
 assert(K.scEscalateCars==3 and K.scEscalateTime==60 and K.neutralClearHold==10,'pass 15 constants (item 2)')
end

-- (C) Voiture de sécurité en escalade : 3 voitures immobilisées en piste, ou une immobilisation de majorIncidentTime +
-- 60 s sous VSC ; depuis les règles de base (jaune local), seulement sur le nombre de voitures.
tests.LOCK_SC_ESCALATE_THREE_206=function()
 local e,f,t=scRace(); parkSc(f); F.tick(e,f,1/60)
 assert(t.safety==7,'scene: safety car on the grid')
 local major=e.run.majorIncidentTime
 stop(f,3,1000,0,true); stop(f,4,2000,0.5,true)
 watch(e,f,major+1)
 assert(t.neutral and t.neutralMode=='vsc' and not t.escalated,'two cars stopped on the line: VSC')
 watch(e,f,25)
 assert(t.neutralMode=='vsc' and not t.escalated and t.safetyPhase~='call','two cars stopped on the line for 40 s: VSC kept')
 stop(f,5,3000,0,true)
 assert(not watch(e,f,0) and not t.escalated)
 watch(e,f,major-0.5); assert(t.neutralMode=='vsc' and not t.escalated,'third car: not before the set delay')
 watch(e,f,1)
 assert(t.neutral and t.neutralMode=='sc' and t.escalated and t.safetyPhase=='call','third car stopped: safety car called')
 assert(count(e,'neutralisation: sc (escalade apres vsc, 3 voiture(s) immobilisee(s) en piste')==1,'escalation logged with 3 cars')
 -- Une seule voiture, immobilisée longtemps sous VSC : voiture de sécurité à majorIncidentTime + K.scEscalateTime s.
 e,f,t=scRace(); parkSc(f); F.tick(e,f,1/60)
 stop(f,3,1000,0,true)
 watch(e,f,major+(K.scEscalateTime or 60)-1)
 assert(t.neutral and t.neutralMode=='vsc' and not t.escalated,'long stop: VSC, no safety car before majorIncidentTime + 60 s ('..string.format('%.1f',t.cars[3].still)..')')
 watch(e,f,2)
 assert(t.neutralMode=='sc' and t.escalated,'long stop: safety car')
 -- Règles de base : une voiture immobilisée 90 s, jamais la voiture de sécurité ; trois voitures : aussitôt.
 e,f,t=scRace('local'); parkSc(f); F.tick(e,f,1/60)
 stop(f,3,1000,0,true)
 assert(not watch(e,f,90) and not t.escalated,'base rules, one car stopped 90 s: no safety car')
 stop(f,4,2000,0,true); stop(f,5,3000,0,true)
 watch(e,f,major+1)
 assert(t.neutral and t.neutralMode=='sc' and t.escalated,'base rules, three cars stopped: safety car directly')
end

-- (D) Fin de neutralisation : K.neutralClearHold s après le dernier incident majeur, au moins la durée minimale réglée
-- depuis son début ; jamais plus tôt qu'une fin déjà fixée (escalade, relance).
-- 2.0.8 (décision du pilote du 7 décembre, accord pour adapter ce verrou) : VSC : sans la durée minimale réglée, fin
-- K.neutralClearHold s après la piste dégagée ; FCY : comme avant (témoin ajouté).
tests.LOCK_NEUTRAL_CLEAR_END_206=function()
 local clear=K.neutralClearHold or 10
 -- Rend le début de la VSC, le moment du dépannage et celui de l'annonce de fin.
 local function run(towAfter,before,cap)
  local e,f,t=race(nil,nil,nil,cap==true); local hold=e.run.neutralizationHold
  if before then before(e,f,t) end
  stop(f,3,1000,0,true)
  local n=0
  while not (t.neutral and t.cars[3].still>=e.run.majorIncidentTime) and n<60*30 do F.tick(e,f,1/60); n=n+1 end
  assert(t.neutral and t.neutralMode=='vsc','scene: VSC for the stopped car')
  local since=t.neutralSince
  local major=t.now
  watch(e,f,towAfter)
  local towed=t.now; f.cars[3].pit=true
  local ending=nil
  for _=1,60*200 do F.tick(e,f,1/60); if t.ending then ending=t.endingUntil-K.vscEnding; break end end
  assert(ending,'VSC ending announced')
  return since,major,towed,ending,hold
 end
 local since,major,towed,ending,hold=run(14)
 assert(math.abs(ending-(towed+clear))<0.05,'towed 14 s into the VSC: ending K.neutralClearHold s after the track is clear, no minimum time (2.0.8) ('..string.format('%.2f / %.2f, towed at %.2f',ending-since,hold,towed-since)..')')
 since,major,towed,ending,hold=run(25)
 assert(math.abs(ending-(towed+clear))<0.05,'towed 25 s into the VSC: ending K.neutralClearHold s after the track is clear ('..string.format('%.2f, towed at %.2f',ending-since,towed-since)..')')
 -- Fin déjà fixée plus loin (comme par une escalade ou une relance) : jamais raccourcie.
 since,major,towed,ending=run(10,function(e,f,t) t.neutral=true; t.neutralMode='vsc'; t.relaunch=false; t.ending=false; t.neutralSince=t.now; t.neutralUntil=t.now+120 end)
 assert(math.abs(ending-(since+120))<0.05,'an end already set further is kept ('..string.format('%.2f',ending-since)..')')
 -- 2.0.6 (passe 31, Q1 a, Q3 a, accord du pilote) : avec la fonction de dépannage de CSP, la VSC commence au verdict de
 -- l'IA cassée (plus tôt) ; même règle de fin : au plus tôt la durée minimale depuis son début, K.neutralClearHold s après
 -- la piste dégagée ; une fin déjà fixée plus loin est gardée ; dépannée par l'app au verdict : fin à la durée minimale.
 for _,after in ipairs({14,25}) do
  since,major,towed,ending,hold=run(after,nil,true)
  assert(math.abs(ending-(towed+clear))<0.05,'with the tow function, towed '..after..' s in: same end rule ('..string.format('%.2f',ending-since)..')')
 end
 since,major,towed,ending=run(10,function(e,f,t) t.neutral=true; t.neutralMode='vsc'; t.relaunch=false; t.ending=false; t.neutralSince=t.now; t.neutralUntil=t.now+120 end,true)
 assert(math.abs(ending-(since+120))<0.05,'with the tow function: an end already set further is kept')
 local e,f,t=race(); local hold=e.run.neutralizationHold; stop(f,3,1000,0,true)
 local n=0
 while not e.commands[3].recover and n<60*10 do F.tick(e,f,1/60); n=n+1 end
 assert(t.neutral and e.commands[3].recover,'scene: VSC and tow at the verdict')
 local since0=t.neutralSince; f.cars[3].pit=true
 local ending0=nil
 for _=1,60*200 do F.tick(e,f,1/60); if t.ending then ending0=t.endingUntil-K.vscEnding; break end end
 assert(ending0 and math.abs(ending0-(since0+clear))<0.05,'towed at the verdict: VSC ending K.neutralClearHold s later, no minimum time (2.0.8)')
 assert(hold>clear,'witness: minimum time longer than the clear hold')
 -- 2.0.8 : FCY inchangé : dépannée 14 s après son début, fin à la durée minimale réglée depuis son début (témoin).
 local e2,f2,t2=race(nil,'fcy',nil,false); local hold2=e2.run.neutralizationHold
 stop(f2,3,1000,0,true)
 n=0
 while not (t2.neutral and t2.cars[3].still>=e2.run.majorIncidentTime) and n<60*30 do F.tick(e2,f2,1/60); n=n+1 end
 assert(t2.neutral and t2.neutralMode=='fcy','scene: FCY for the stopped car')
 local since2=t2.neutralSince
 watch(e2,f2,14); f2.cars[3].pit=true
 local over=nil
 for _=1,60*200 do F.tick(e2,f2,1/60); if not t2.neutral then over=t2.now; break end end
 assert(over and math.abs(over-(since2+hold2))<0.05,'FCY towed 14 s in: ends at its minimum time from the start, as before ('..string.format('%.2f',(over or 0)-since2)..')')
end

-- 2.0.8 (décision du pilote du 7 décembre ; course de Madrid du 6 décembre, journal : « neutralisation: vsc (IA hors d etat
-- de rouler : Renaud Neuville (103%, 77%)) » et « retiree de la piste (VSC, depannee a son stand) » à 618,8 s, « fin de VSC
-- annoncee » à 648,8 s, drapeau vert à 660,9 s : 42 s pour une piste dégagée dès le début) : fin de VSC annoncée
-- K.neutralClearHold s après le dépannage, vert K.vscEnding s plus tard (22 s).
tests.LOCK_VSC_CLEARED_SHORT_208=function()
 local e,f,t=race(); stop(f,3,1000,0.5,true)
 local function at(text) local best=nil; for k=1,e.log.limit do local r=e.log[k]; if r and r.message==text and (best==nil or r.time<best) then best=r.time end end return best end
 watch(e,f,50,true)
 local start=at('neutralisation: vsc (IA hors d etat de rouler : Driver_3)')
 assert(start and count(e,'IA abandonnee: Driver_3 depannee a son stand (cassee), hors course')==1,'scene: VSC and tow at the verdict, as in Madrid')
 local ending,green=at('fin de VSC annoncee'),at('drapeau vert: fin de neutralisation')
 assert(ending and math.abs(ending-start-K.neutralClearHold)<0.1,'VSC ending announced K.neutralClearHold s after the tow ('..string.format('%.2f',(ending or 0)-start)..')')
 assert(green and math.abs(green-start-K.neutralClearHold-K.vscEnding)<0.1,'green flag 22 s after the start, not 42 ('..string.format('%.2f',(green or 0)-start)..')')
 assert(e.run.neutralizationHold==30 and K.neutralClearHold+K.vscEnding<e.run.neutralizationHold+K.vscEnding,'witness: minimum time setting untouched (30 s)')
end

tests.K_206B_DOUBLE=function() assert(K.doubleNearEdge==1.5,'pass 15 constant (item 3)') end

-- (F) Double jaune pour une voiture arrêtée hors piste juste au-delà du bord (largeur de la piste du banc : 6 m de chaque
-- côté de la trajectoire) ; plus loin, écart ou largeur inconnus : jaune simple, comme avant ; en piste : double, comme avant.
tests.LOCK_DOUBLE_NEAR_EDGE_206=function()
 local nearEdge=K.doubleNearEdge or 1.5
 local function yellow(x,offtrack,setup)
  local e,f,t=race(4,'local'); local a=stop(f,3,1000,x,true); a.offtrack=offtrack
  if setup then setup(f,a) end
  watch(e,f,4)
  local c=t.cars[3]
  assert(c.incident and c.zoneOpen,'scene: yellow zone open ('..tostring(x)..')')
  local z
  for k=1,t.zoneCount do if t.zones[k].slot==3 then z=t.zones[k] end end
  assert(z and z.onTrack==c.double,'zone carries the double flag')
  return c.double,count(e,'zone jaune ouverte: Driver_3 a 1000 m (double)')
 end
 for _,side in ipairs({1,-1}) do
  local double,lines=yellow(side*(6+nearEdge-0.2),true)
  assert(double and lines==1,side..': stopped just beyond the edge: double yellow')
  double=yellow(side*(6+0.5),true); assert(double,side..': half a metre beyond the edge: double yellow')
  double=yellow(side*(6+nearEdge+1),true); assert(not double,side..': further out: single yellow as before')
  double=yellow(side*3,false); assert(double,side..': on the asphalt: double as before')
 end
 local double=yellow(6.5,true,function(f,a) f.senseOff=true; a.lineLatValid=false; a.splineLatValid=false; a.trackLatValid=false end)
 assert(not double,'unknown lateral: single yellow as before')
 -- Largeurs inconnues (0) : jaune simple, même à 1 m de la trajectoire (aucun bord connu à comparer).
 double=yellow(1,true,function(f,a) a.leftWidth=0; a.rightWidth=0 end)
 assert(not double,'unknown track width: single yellow as before')
end

return tests
