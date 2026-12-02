-- 2.0.6 i (relecture adversariale du 18 novembre, troisième tour : relecteurs J, K et L) : verrous des corrections.
-- Noms terminés par _205. Chargé par tests/extended.lua. Chaque verrou de comportement échoue sur l'arbre d'avant cette
-- passe et passe après, sauf LOCK_PROBE_FRAME_KEPT_205 (trou de verrou : il protège une garde déjà là, prouvé par son
-- mutant). Les trois verrous de la fenêtre et de l'overlay (L1 à L3) sont des cas de tests/integration_cases.lua.
-- 2.0.6 j (quatrième tour : relecteur M) : ajoutés en fin de module ; LOCK_GRID_GUARD_LIGHTS_FLOOR_205 est un trou de
-- verrou (passe aussi sur l'arbre d'avant, prouvé par son mutant), LOCK_JOURNAL_HELD_PART_KEPT_205 un comportement.
-- LOCK_OVERLAY_EDGE_LINE_205 (trou de verrou aussi) est un cas de tests/integration_cases.lua.
local F=require('tests/fixture')
local C=require('src/config')
local E=require('src/engine')
local G=require('src/grid')
local A=require('src/applier')
local K=C.K
local GK=G.GK
local tests={}

-- ---------------------------------------------------------------------------------------------------------------
-- J1 : protection de la grille jugée sans effet pendant les feux (première IA tenue renvoyée par le jeu une fois les
-- feux allumés) : l'extinction revient à la borne de la 1.63 (GK.stillMax après la première IA immobile), comme quand
-- c'est arrivé pendant la grille (LOCK_GRID_GUARD_FALLBACK_205).
-- Protection donnée disponible ; joueur et IA 2, 3 en place, IA 4 arrivée 3,5 s après la première IA immobile, IA 5
-- après 5 s (grille pleine : feux tout de suite, minutage protégé). Le jeu renvoie l'IA 2 à son stand 7 s après son
-- arrêt (le délai du journal du pilote) : la protection saute pendant les feux.
local function guardGrid()
 local e,f=F.scene('C',5); C.preset('Course','C',e.profiles.C); e.profiles.C.redRestart='standing'; E.changed(e); e.gridCaps=true
 for i=1,5 do f.cars[i].position=i; F.place(f,i,-(K.gridFirst+(i-1)*K.gridPitch)-200,60) end
 G.retireGuard=true; F.tick(e,f,0.2); local t=e.incidents; t.standing='grid'; G.retireGuard=true; F.tick(e,f,0.1)
 for i=1,3 do F.place(f,i,-(K.gridFirst+(i-1)*K.gridPitch),0) end
 F.place(f,4,-(K.gridFirst+3*K.gridPitch)-300,20); F.place(f,5,-(K.gridFirst+4*K.gridPitch)-400,20)
 local first,lightsAt,sentAt,trip,held4,outTime=nil,nil,nil,nil,nil,nil
 local placed={}
 for _=1,60*20 do
  G.retireGuard=not G.guardVoid
  F.tick(e,f,1/60)
  first=first or G.firstStill(e.grid,f)
  if first and not placed[4] and e.time-first>=3.5 then placed[4]=true; F.place(f,4,-(K.gridFirst+3*K.gridPitch),0) end
  if first and not placed[5] and e.time-first>=5 then placed[5]=true; F.place(f,5,-(K.gridFirst+4*K.gridPitch),0) end
  held4=held4 or e.grid.heldAt[4]
  if first and not sentAt and e.time-first>=7 then sentAt=e.time; f.cars[2].pit=true; f.cars[2].inPitBox=true; f.cars[2].kmh=0; f.cars[2].speed=0 end
  if G.guardVoid and not trip then trip=t.standing end
  if t.standing=='lights' and not lightsAt then lightsAt=e.time end
  if t.standing~='grid' and t.standing~='lights' then outTime=e.time; break end
 end
 return first,lightsAt,sentAt,trip,held4,outTime
end
tests.LOCK_GRID_GUARD_LIGHTS_205=function()
 local keep=G.retireGuard
 local ok,err=pcall(function()
  local first,lightsAt,sentAt,trip,held4,outTime=guardGrid()
  assert(lightsAt and sentAt and lightsAt<sentAt and outTime,'scene: lights before the send-back, lights out within 20 s')
  assert(trip=='lights','scene: guard tripped during the lights ('..tostring(trip)..')')
  assert(held4,'scene: AI 4 held')
  assert(outTime-first<=GK.stillMax+0.05,string.format('lights %.2f s, out %.2f s after the first still AI (1.63 bound %d s); AI 4 still for %.2f s at the extinction',lightsAt-first,outTime-first,GK.stillMax,outTime-held4))
  -- Jamais avant la fin de la séquence des feux.
  assert(outTime-lightsAt>=K.lightStep*(K.gridLights-1)+K.lightsOutMin-0.05,string.format('lights out %.2f s after the lights came on (sequence %.2f s)',outTime-lightsAt,K.lightStep*(K.gridLights-1)+K.lightsOutMin))
 end)
 G.retireGuard=keep; G.guardVoid=false
 assert(ok,err)
end

-- ---------------------------------------------------------------------------------------------------------------
-- J2 : pont, annonce de sanction d'une IA : numéro et textes publiés de la même image. Ordre réel d'une image :
-- HudInfo.update (lit le numéro), Sanctions.update (peut annoncer), puis AdvancedIA.lua publie le pont. Deux annonces
-- dans deux images de suite : chaque numéro avec ses propres textes (avant : numéro une image en retard, la première
-- annonce jamais publiée avec son numéro, la seconde deux fois).
tests.LOCK_BRIDGE_AI_NOTICE_ORDER_205=function()
 local B=require('src/bridge'); local S=require('src/sanctions'); local H=require('src/hudinfo')
 local res={}
 for _,om in ipairs({true,false}) do
  local e,f=F.scene('C',3); e.g.overlayMessages=om
  local b=B.new('test'); local out={}
  local seen={}
  local last=nil
  local function frameStep(notice)
   H.update(e.hud,f,e,e.time)
   if notice then notice() end
   B.publish(b,out,e,f)
   if out.aiSerial~=last then last=out.aiSerial; seen[#seen+1]=tostring(out.aiSerial)..'='..tostring(out.aiTitle) end
  end
  frameStep(nil)
  frameStep(function() S.aiNotice(e.sanctions,'aiSanction','texte 1','stopgo','Driver_2',10,'pit speed') end)
  frameStep(function() S.aiNotice(e.sanctions,'aiBlackFlag','texte 2','blackFlag','Driver_3','wrong way') end)
  frameStep(nil); frameStep(nil)
  res[#res+1]=(om and 'on: ' or 'off: ')..table.concat(seen,' ')
 end
 local txt=table.concat(res,' | ')
 assert(not txt:find('1=Driver_3',1,true) and txt:find('1=Driver_2',1,true) and txt:find('2=Driver_3',1,true),'serial / text pairs seen by a reader keyed on aiSerial: '..txt)
end

-- ---------------------------------------------------------------------------------------------------------------
-- J3 : re-base de 24 h : yieldRefStart (copie de yieldStart, référence du suiveur de la cession) recalé avec elle
-- (avant : référence remise à zéro au milieu de la cession).
tests.LOCK_REBASE_YIELD_REF_205=function()
 local e,f=F.scene('C',3)
 local s=e.states[2]
 s.yieldStart=700; s.yieldRefStart=700; s.yieldFollowRef=150
 E.rebase(e,400)
 assert(s.yieldRefStart==s.yieldStart,'yieldRefStart '..tostring(s.yieldRefStart)..' / yieldStart '..tostring(s.yieldStart)..' after the re-base: follower reference reset mid-episode')
 assert(s.yieldFollowRef==150,'follower reference kept')
end

-- ---------------------------------------------------------------------------------------------------------------
-- J4 : journal à sa taille limite, déplacement du fichier du moment refusé (tenu ouvert par un autre programme) : les
-- fichiers plus anciens ne sont pas décalés (avant : .1 vidé, un ancien journal perdu pour rien) ; changement normal :
-- aucun fichier de passage laissé.
tests.LOCK_JOURNAL_REFUSED_KEEPS_OLDER_205=function()
 local host=require('tests/host').create(true)
 local base=ac.getFolder(ac.FolderID.Logs)..'/AdvancedIA'
 local function file(n) return host.files[base..(n==0 and '' or '.'..n)..'.log'] end
 local function count() local n=0; for path in pairs(host.files) do if path:sub(1,#base)==base and path:match('%.log$') then n=n+1 end end return n end
 host.files[base..'.log']='L0'; host.files[base..'.1.log']='L1'; host.files[base..'.2.log']='L2'; host.files[base..'.3.log']='L3'
 local d=A.new(); d.note=function() end
 assert(A.journalOpen(d)); assert(A.journalWrite(d,'now\n'))
 -- Après le décalage du lancement : .1=L0 .2=L1 .3=L2.
 assert(file(1)=='L0' and file(2)=='L1' and file(3)=='L2','scene: launch shift')
 local move=io.move
 io.move=function(from,to,r) if from==base..'.log' then return false end return move(from,to,r) end
 local ok,err=pcall(function()
  d.journalBytes=K.journalMaxBytes; A.journalWrite(d,'next\n')
  assert(file(1)=='L0' and file(2)=='L1' and file(3)=='L2',string.format('refused switch: older logs shifted anyway: .1=%s .2=%s .3=%s',tostring(file(1)),tostring(file(2)),tostring(file(3))))
  assert(d.journalPath==nil and (file(0) or ''):sub(1,4)=='now\n','refused switch: current file kept, journal stopped')
 end)
 io.move=move
 if not ok then error(err,0) end
 -- Changement accepté : décalage habituel, rien d'autre sur le disque.
 local a=A.new(); a.note=function() end
 assert(A.journalOpen(a)); assert(A.journalWrite(a,'A\n'))
 local zero,one,two=file(0),file(1),file(2)
 a.journalBytes=K.journalMaxBytes; assert(A.journalWrite(a,'B\n'))
 assert(file(0)=='B\n' and file(1)==zero and file(2)==one and file(3)==two and count()==4,'accepted switch: usual shift, four files at most, no file left aside')
end

-- ---------------------------------------------------------------------------------------------------------------
-- J6 (trou de verrou) : voiture sous la sonde du niveau rendue dans l'image : son niveau dans l'image reste celui lu dans
-- le jeu (verdict de la sonde), jamais le niveau d'origine écrit par la restitution ; les autres voitures prennent le
-- niveau d'origine.
tests.LOCK_PROBE_FRAME_KEPT_205=function()
 local host=require('tests/host').create(true); local e,f=F.scene('J'); local a=A.new(); assert(A.access(a))
 local car=f.cars[2]; local s=a.cars[2]
 s.owned=true; s.id=car.identity or car.id; s.originalLevel=0.9; s.originalAggression=0.4; s.level=1.0; s.aggression=0.7
 car.aiLevel=K.probeLevel; car.aiAggression=0.7
 a.caps.probeIndex=2
 A.restore(a,f,false,1)
 assert(s.level==nil,'scene: level given back')
 assert(math.abs(car.aiLevel-K.probeLevel)<1e-9,string.format('probed car: frame level replaced by the level of origin (%.4f, probe %.4f)',car.aiLevel,K.probeLevel))
 assert(math.abs(car.aiAggression-0.4)<1e-9,'aggression of origin put back in the frame')
 -- Témoin : une autre voiture (pas sondée) reprend son niveau d'origine dans l'image.
 local e2,f2=F.scene('J'); local b=A.new(); assert(A.access(b)); local c2=f2.cars[2]; local s2=b.cars[2]
 s2.owned=true; s2.id=c2.identity or c2.id; s2.originalLevel=0.9; s2.originalAggression=0.4; s2.level=1.0; s2.aggression=0.7
 c2.aiLevel=1.0; c2.aiAggression=0.7; b.caps.probeIndex=3
 A.restore(b,f2,false,1)
 assert(math.abs(c2.aiLevel-0.9)<1e-9,'control: level of origin in the frame')
end

-- ---------------------------------------------------------------------------------------------------------------
-- J7 : course au temps, fenêtre ouverte, plus de K.pitConcurrent IA qui doivent l'arrêt : durée de tour de référence
-- (une table et un tri) calculée une fois par image (avant : deux) ; même nombre d'IA appelées en même temps.
tests.LOCK_PITS_ONE_REFLAP_TIMED_205=function()
 local Pits=require('src/pits')
 local e,f=F.scene('C',12)
 local p=C.defaults('C'); p.section_rules=true; p.mandatoryStops=1; p.pitWindowOpenPct=20; p.pitWindowClosePct=95
 local run=C.distanceDefault('C',p,{mandatoryManual=true},C.effective('C',p,{}))
 f.sessionLaps=0; f.timedRace=true; f.sessionMinutes=30; f.left=900; f.pitWindowStart=0; f.pitWindowEnd=0; f.started=true
 local t=Pits.new(); t.note=function() end
 for i=1,f.count do t.cars[i].lapTime=90+i*0.1 end
 for k=1,5 do Pits.update(t,f,e.commands,run,'C',100+k/60,1,nil,false) end
 for i=1,f.count do t.cars[i].lapTime=90+i*0.1 end
 assert(t.state=='open' and t.total-t.done>K.pitConcurrent,'scene: window open, '..tostring(t.total-t.done)..' AI owing the stop ('..tostring(t.state)..')')
 local refLap=Pits.refLap; local calls=0
 Pits.refLap=function(...) calls=calls+1; return refLap(...) end
 local ok,err=pcall(function() for k=1,60 do Pits.update(t,f,e.commands,run,'C',101+k/60,1,nil,false) end end)
 Pits.refLap=refLap; assert(ok,err)
 assert(calls==60,'timed race, window open, 60 frames: '..calls..' reference-lap computations (one per frame expected)')
end

-- ---------------------------------------------------------------------------------------------------------------
-- K : en ligne, voiture déconnectée ou place vide du serveur (isConnected / isActive faux) : non valable et pas
-- conduite, mais pas comptée dans les données rejetées (avant : une de plus par voiture absente à chaque image) ; une
-- voiture illisible l'est toujours, même juste après une absence.
tests.LOCK_SNAPSHOT_ABSENT_NOT_REJECTED_205=function()
 local host=require('tests/host').create(true); local Snapshot=require('src/snapshot'); local f=Snapshot.new()
 host.sim.isOnlineRace=true
 host.cars[2].isConnected=false; host.cars[3].isActive=false
 for k=0,59 do Snapshot.read(f,1/60,k/60,false) end
 assert(not f.cars[3].valid and not f.cars[4].valid and f.cars[2].valid,'absent cars still not valid')
 assert(not f.cars[3].control and not f.cars[4].control,'absent cars not driven')
 assert(f.invalid==0,'absent cars counted as rejected data: '..tostring(f.invalid))
 -- Voiture illisible : toujours comptée.
 host.cars[2].isConnected=true; host.cars[2].position=nil
 Snapshot.read(f,1/60,1,false)
 assert(not f.cars[3].valid and f.invalid==1,'unreadable car counted: '..tostring(f.invalid))
 -- Voiture lue après une déconnexion puis illisible : la marque d'absence ne cache jamais l'échec.
 host.cars[2].position={x=0,y=0,z=0}; host.cars[2].isConnected=false; Snapshot.read(f,1/60,1+1/60,false)
 host.cars[2].isConnected=true; host.cars[2].look=nil; Snapshot.read(f,1/60,1+2/60,false)
 assert(f.invalid==2,'unreadable car after an absence counted: '..tostring(f.invalid))
end
-- ---------------------------------------------------------------------------------------------------------------
-- 2.0.6 j (relecture, tour 4, M1 ; trou de verrou) : extinction ramenée par la protection sautée pendant les feux,
-- jamais avant la fin de la séquence des feux. Feux allumés longtemps après la première IA immobile (IA 5 en place 14 s
-- après elle ; la grille attend jusqu'à GK.stillMaxGuarded avec la protection), IA 2 renvoyée 1 s après l'allumage :
-- première IA immobile + GK.stillMax déjà passé, l'extinction attend quand même la fin de la séquence (sans ce plancher :
-- extinction au deuxième feu).
local function guardGridLate(late,sendAfterLights)
 local e,f=F.scene('C',5); C.preset('Course','C',e.profiles.C); e.profiles.C.redRestart='standing'; E.changed(e); e.gridCaps=true
 for i=1,5 do f.cars[i].position=i; F.place(f,i,-(K.gridFirst+(i-1)*K.gridPitch)-200,60) end
 G.retireGuard=true; F.tick(e,f,0.2); local t=e.incidents; t.standing='grid'; G.retireGuard=true; F.tick(e,f,0.1)
 for i=1,3 do F.place(f,i,-(K.gridFirst+(i-1)*K.gridPitch),0) end
 F.place(f,4,-(K.gridFirst+3*K.gridPitch)-300,20); F.place(f,5,-(K.gridFirst+4*K.gridPitch)-400,20)
 local first,lightsAt,sentAt,trip,outTime=nil,nil,nil,nil,nil
 local placed={}
 for _=1,60*40 do
  G.retireGuard=not G.guardVoid
  F.tick(e,f,1/60)
  first=first or G.firstStill(e.grid,f)
  if first and not placed[4] and e.time-first>=3.5 then placed[4]=true; F.place(f,4,-(K.gridFirst+3*K.gridPitch),0) end
  if first and not placed[5] and e.time-first>=late then placed[5]=true; F.place(f,5,-(K.gridFirst+4*K.gridPitch),0) end
  if t.standing=='lights' and not lightsAt then lightsAt=e.time end
  if lightsAt and not sentAt and e.time-lightsAt>=sendAfterLights then sentAt=e.time; f.cars[2].pit=true; f.cars[2].inPitBox=true; f.cars[2].kmh=0; f.cars[2].speed=0 end
  if G.guardVoid and not trip then trip=t.standing end
  if t.standing~='grid' and t.standing~='lights' then outTime=e.time; break end
 end
 return first,lightsAt,sentAt,trip,outTime
end
tests.LOCK_GRID_GUARD_LIGHTS_FLOOR_205=function()
 local keep=G.retireGuard
 local ok,err=pcall(function()
  local first,lightsAt,sentAt,trip,outTime=guardGridLate(14,1)
  assert(lightsAt and sentAt and outTime,'scene: lights, send-back, lights out ('..tostring(lightsAt)..','..tostring(sentAt)..','..tostring(outTime)..')')
  assert(trip=='lights' or trip=='go','scene: guard tripped during the lights ('..tostring(trip)..')')
  assert(sentAt<outTime,'scene: send-back before the extinction')
  assert(lightsAt-first>GK.stillMax-K.lightStep*(K.gridLights-1),string.format('scene: lights %.2f s after the first still AI',lightsAt-first))
  assert(outTime-lightsAt>=K.lightStep*(K.gridLights-1)+K.lightsOutMin-0.05,string.format('lights out %.2f s after the lights came on (sequence %.2f s); lights %.2f s after first',outTime-lightsAt,K.lightStep*(K.gridLights-1)+K.lightsOutMin,lightsAt-first))
 end)
 G.retireGuard=keep; G.guardVoid=false
 assert(ok,err)
end

-- ---------------------------------------------------------------------------------------------------------------
-- 2.0.6 j (relecture, tour 4, M3 ; décision du pilote du 23 novembre : ne jamais rien perdre) : part d'un changement
-- précédent restée en AdvancedIA.next.log (dernier renommage refusé) : jamais écrasée au changement suivant ; le journal
-- s'arrête alors à sa taille limite avec l'avis de taille, comme quand un déplacement est refusé, sans ligne de
-- changement ni décalage des fichiers plus anciens (avant : cette part remplacée par le fichier du moment, perdue).
tests.LOCK_JOURNAL_HELD_PART_KEPT_205=function()
 local host=require('tests/host').create(true)
 local base=ac.getFolder(ac.FolderID.Logs)..'/AdvancedIA'
 local function file(n) return host.files[base..(n==0 and '' or '.'..n)..'.log'] end
 local function list() local t={}; for path,v in pairs(host.files) do if path:sub(1,#base)==base and path:match('%.log$') then t[#t+1]=path:sub(#base+1)..'='..tostring(v):sub(1,8) end end; table.sort(t); return table.concat(t,' ') end
 host.files[base..'.log']='L0'; host.files[base..'.1.log']='L1'; host.files[base..'.2.log']='L2'; host.files[base..'.3.log']='L3'
 local notes={}
 local d=A.new(); d.note=function(level,text) notes[#notes+1]=tostring(level)..' '..tostring(text) end
 assert(A.journalOpen(d)); assert(A.journalWrite(d,'now\n'))
 assert(file(1)=='L0' and file(2)=='L1' and file(3)=='L2','scene: launch shift')
 host.files[base..'.next.log']='PART1'; notes={}
 d.journalBytes=K.journalMaxBytes; A.journalWrite(d,'next\n')
 local notice='=== journal limite a '..K.journalMaxBytes..' octets pour ce lancement ===\n'
 assert(host.files[base..'.next.log']=='PART1','part left aside lost at the next switch: '..list())
 assert(file(1)=='L0' and file(2)=='L1' and file(3)=='L2','older logs shifted anyway: '..list())
 assert(d.journalPath==nil and file(0)=='now\n'..notice,'journal not stopped at the cap with the size notice, current file kept: '..list())
 assert(#notes==0,'switch line written: '..table.concat(notes,' | '))
end
return tests
