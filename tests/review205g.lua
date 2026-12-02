-- 2.0.6 g (relecture adversariale du 18 novembre, deuxième tour : relecteurs G et H, décisions du pilote du 23 novembre) :
-- verrous des corrections. Noms terminés par _205. Chargé par tests/extended.lua. Chaque verrou de comportement échoue
-- sur l'arbre d'avant cette passe et passe après.
--
-- Banc cinématique S du tour de formation, de la grille et des feux : copie de celui de tests/review205c.lua (IA qui
-- suivent les limites, retenues et freins de l'app ; le joueur suit une fonction).
local F=require('tests/fixture')
local C=require('src/config')
local E=require('src/engine')
local K=C.K
local Convoy=require('src/convoy')
local CK=Convoy.CK
local S={}
function S.count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
function S.log(e,words)
 local out=''
 for k=1,e.log.limit do local r=e.log[(e.log.head+k-1)%e.log.limit+1]; if r and r.message and r.time>-math.huge then
  local hit=not words; if words then for _,w in ipairs(words) do if r.message:find(w,1,true) then hit=true end end end
  if hit then out=out..' | '..string.format('%.1f ',r.time)..r.message:sub(1,200) end end end
 return out
end
-- o: n cars (1 = player), L, raceStart, grid after the line (o.after m), o.setup(e,f), o.realism
function S.new(o)
 o=o or {}
 local n=o.n or 6; local L=o.L or 5000
 local sim={n=n,L=L,z={},v={},x={},frozen={},o=o,snapFor={}}
 local nodes={}
 for k=1,n do nodes[k]={spline=((-(10+(k-1)*8)+(o.after or 0))/L)%1,lateral=k%2==1 and -0.5 or 0.5} end
 local e,f=F.scene('C',n); C.preset('Course','C',e.profiles.C); e.profiles.C.raceStart=o.raceStart or 'formation'; e.profiles.C.startRealism=o.realism==true; f.length=L
 if o.profile then o.profile(e.profiles.C) end
 for i=1,n do f.cars[i].position=i; sim.z[i]=-(10+(i-1)*8)+(o.after or 0); sim.v[i]=0; sim.x[i]=(i%2==1) and -3 or 3; local a=F.place(f,i,sim.z[i],0,sim.x[i]); a.lx=0; a.lz=1 end
 E.changed(e); e.gridCaps=true; e.grid.nodes=nodes; F.tick(e,f,1/60)
 f.started=false; F.tick(e,f,1/60)
 for i=1,n do e.incidents.cars[i].moved=false; e.incidents.cars[i].halt=0 end
 f.started=true; f.time=0; F.tick(e,f,1/60)
 sim.e=e; sim.f=f; sim.nodes=nodes
 return sim
end
-- one frame; o.player(sim,t) returns the player's target speed (m/s) ; sim.frozen[i] : car does not move
function S.step(sim)
 local e,f=sim.e,sim.f
 for i=1,sim.n do
  local a=f.cars[i]
  if not sim.frozen[i] and not a.pit then
   local cmd=e.commands[i]; local limit
   if i==1 then limit=(sim.playerSpeed and sim.playerSpeed(sim)) or 0
   else limit=math.min(cmd.speedLimit or K.unlimitedSpeed,cmd.yellowLimit or K.unlimitedSpeed,sim.top or 250)/3.6; if cmd.stopHold then limit=0 end end
   local v=sim.v[i]
   if i~=1 and ((cmd.brake or 0)>=K.brakeMax or cmd.stopHold) then v=math.max(0,v-12/60)
   elseif v>limit then v=math.max(limit,v-(4+8*((i~=1) and (cmd.brake or 0) or 1))/60) else v=math.min(limit,v+4/60) end
   sim.v[i]=v; sim.z[i]=sim.z[i]+v/60
  elseif sim.frozen[i] then sim.v[i]=0 end
  local b=F.place(f,i,sim.z[i],sim.v[i]*3.6,sim.x[i]); b.lx=0; b.lz=1
  -- world coordinates wrap with the lap (the fixture keeps z growing): poses are compared in world coordinates
  b.z=(sim.z[i]+sim.L*0.5)%sim.L-sim.L*0.5
  -- applier emulation: exact re-seat on the grid place (CSP convention learnt in game: opposite heading, 0.49 m ahead)
  local snap=e.commands[i].gridSnap
  if snap and sim.snapFor[i]~=snap.id and not sim.noSnap then
   sim.snapFor[i]=snap.id; sim.snaps=(sim.snaps or 0)+1
   local wz=snap.z+0.49*(-snap.lz)
   local lap=math.floor((sim.z[i]+sim.L*0.5)/sim.L)
   sim.z[i]=lap*sim.L+wz; sim.x[i]=snap.x+0.49*(-snap.lx)
  end
 end
 f.time=f.time+1/60
 F.tick(e,f,1/60)
 if sim.each then sim.each(sim) end
end
function S.run(sim,seconds,stop) for _=1,math.floor(seconds*60+0.5) do S.step(sim); if stop and stop(sim) then return true end end return false end
local G=require('src/grid')
local tests={}

-- 2.0.6 g (relecture, deuxième tour, relecteur G constat 2) : départ lancé, la tête du peloton s'arrête en piste pendant
-- l'appel des files : le meneur remplacé garde l'appel (avant : distance à la ligne inconnue une image, appel retombé une
-- image : file stricte réarmée, ses limites appliquées une image aux voitures en deux files, ligne « file stricte »
-- écrite une seconde fois).
tests.LOCK_ROLL_CALL_LEADER_SWAP_205=function()
 local sim=S.new({n=8,raceStart='rolling',realism=true}); local e=sim.e; local inc=e.incidents
 sim.playerSpeed=function() return 100/3.6 end
 local seen=false; local drops=0; local prevCall=false; local swapped=false; local first=0
 sim.each=function(s)
  local call=inc.rollCall==true
  if call and not seen and (inc.relaunchToLine or 1e9)<1000 then seen=true; first=inc.relaunchLeader; s.frozen[inc.relaunchLeader]=true end
  if seen and inc.relaunchLeader~=first then swapped=true end
  if seen and inc.formation and prevCall and not call then drops=drops+1 end
  prevCall=call
 end
 S.run(sim,500,function(s) return not inc.formation end)
 assert(seen,'scene: roll call reached')
 assert(swapped,'scene: the leader was replaced')
 assert(drops==0,'roll call dropped '..drops..' time(s) while the formation lap went on; "file stricte" lines: '..S.count(e,'tour de formation: file stricte'))
 assert(S.count(e,'tour de formation: file stricte')==1,'"file stricte" line written '..S.count(e,'tour de formation: file stricte')..' times')
end
-- 2.0.6 g (relecture, deuxième tour, relecteur G constat 5) : tour de formation, une IA ne quitte jamais sa place (la
-- file ne l'attend plus, formStuck) : la tête ne ralentit plus pour l'attendre ; elle ralentit seulement le temps que les
-- voitures retenues derrière elle recollent (avant : la tête roulait à K.formationWaitMult fois l'allure du tour tout le
-- tour, « file etiree » pour une voiture qui ne viendra jamais). Témoin : personne d'immobile, rien ne change.
local function stuckRun(frozen)
 local sim=S.new({n=6}); if frozen then sim.frozen[frozen]=true end
 sim.playerSpeed=function() return 80/3.6 end
 local slowLate,slowFrames,lapLate=0,0,false
 sim.each=function(s)
  local inc=s.e.incidents
  if inc.formation and s.e.time>30 and s.e.time<150 and inc.formationSlowFrom then slowFrames=slowFrames+1 end
  if inc.formation and s.e.time>=140 and s.e.time<150 then lapLate=true; if inc.formationSlowFrom then slowLate=slowLate+1 end end
 end
 S.run(sim,150)
 return slowLate,slowFrames,lapLate,S.count(sim.e,'file etiree'),S.count(sim.e,'la file ne l attend plus'),sim
end
tests.LOCK_FORMATION_STUCK_NO_WAIT_205=function()
 local late0,frames0,lap0,strung0=stuckRun(nil)
 assert(lap0 and late0==0 and frames0==0 and strung0==0,string.format('control: head slowed %d frames (%d after 140 s), %d strung line(s), lap running at 140 s %s',frames0,late0,strung0,tostring(lap0)))
 local late,frames,lap,strung,stuck,sim=stuckRun(3)
 assert(stuck==1,'scene: the stuck car is set aside ('..stuck..' line(s))')
 assert(lap,'scene: the formation lap still runs at 140 s')
 assert(sim.e.incidents.cars[3].formStuck==true,'scene: car 3 still marked stuck')
 assert(late==0,string.format('head still slowed for the stuck car after 140 s: %d frames (slowed %d frames from 30 s, %d strung line(s))',late,frames,strung))
end
-- 2.0.6 g (relecture, deuxième tour, relecteur H constat F1) : essais ou qualifications relancés au même indice (le
-- fichier d'entrée remet engine.session=-1) : une IA gardée à son stand à la fin de la session (plus le temps d'un
-- passage) repart de zéro dans la nouvelle session (avant : gardée à son stand toute la nouvelle session).
do
 local function tyres(a)
  a.id='lotus_exos'; a.tyresKnown=true; a.compoundIndex=1
  a.tyreNames={[0]='H',[1]='M',[2]='S',[3]='SS'}; a.tyreLongNames={[0]='Slick Hard',[1]='Slick Medium',[2]='Slick Soft',[3]='Slick SuperSoft'}
  a.dryCompounds={[0]=true,[1]=true,[2]=true,[3]=true}
  a.fuel=40; a.maxFuel=60; a.fuelPerLap=2.5; a.lastLap=90; a.bestLap=88
 end
 tests.LOCK_RUNS_RESTART_205=function()
  local e,f=F.scene('Q',3)
  e.profiles.Q.qualiRuns=true; E.changed(e)
  local a=f.cars[2]; tyres(a)
  F.tick(e,f,0.2)
  f.left=60 -- une minute avant le drapeau : aucun passage ne tient (tour de 90 s)
  a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0
  F.tick(e,f,0.5)
  assert(e.runs.cars[2].stay==true,'scene: stay expected at the end of the session')
  assert(e.commands[2].pitHold==true,'scene: held in its box at the end of the session')
  -- Session relancée par le joueur (même indice) : comme AdvancedIA.lua session()
  E.reset(e,e.time,true); e.session=-1
  f.left=1000; f.time=0; a.lap=0; a.lastLap=0; a.bestLap=0
  F.tick(e,f,5)
  local c=e.runs.cars[2]
  assert(c.stay~=true and c.run==1,'stay kept across the restart (stay '..tostring(c.stay)..', lanePlanned '..tostring(c.lanePlanned)..', phase '..tostring(c.phase)..')')
  assert(not e.commands[2].pitHold,'AI still held in its box after the restart')
  F.tick(e,f,200)
  assert(e.runs.cars[2].stay~=true and not e.commands[2].pitHold,'AI held in its box 200 s into the new session')
 end
end
-- 2.0.6 g (relecture, deuxième tour, relecteur H constat F2) : delta d'une neutralisation (FCY) quand le moteur s'arrête :
-- damier, app coupée, onglets décochés : effacé de l'overlay et du pont (avant : le dernier delta restait affiché à côté
-- du damier et publié deltaOn) ; en pause : gardé.
do
 local B=require('src/bridge')
 local function neutral()
  local e,f=F.scene('C',3); e.profiles.C.neutralization='fcy'; e.profiles.C.yellowEnabled=false; E.changed(e)
  F.place(f,3,6000,0); local n=0; while not e.incidents.neutral and n<400 do F.tick(e,f,0.5); n=n+1 end
  F.tick(e,f,1)
  assert(e.delta.value~=nil and e.delta.kind=='fcy','scene: delta shown under FCY')
  return e,f
 end
 local function stopped(how,guard)
  local e,f=neutral(); local b=B.new('t'); local out={}
  how(e,f)
  for _=1,600 do E.step(e,f,1/60) end
  B.publish(b,out,e,f)
  assert(e.guard==guard,'scene: guard '..tostring(e.guard)..' instead of '..guard)
  assert(e.delta.value==nil and e.delta.kind=='' and out.deltaOn==false,guard..': delta of the neutralisation still shown ('..tostring(e.delta.value)..', '..tostring(e.delta.kind)..') and published (deltaOn '..tostring(out.deltaOn)..') 10 s after the engine stopped')
 end
 tests.LOCK_DELTA_ENGINE_STOP_205=function()
  stopped(function(e) e.g.enabled=false end,'disabled')
  stopped(function(e) for _,group in ipairs(C.sections) do e.profiles.C['section_'..group]=false end; E.changed(e) end,'nosections')
  stopped(function(e,f) f.finished=true; f.cars[1].finished=true end,'finished')
  -- Pause : delta gardé.
  local e,f=neutral(); local value,kind=e.delta.value,e.delta.kind
  f.paused=true
  for _=1,600 do E.step(e,f,1/60) end
  assert(e.guard=='paused','scene: paused ('..tostring(e.guard)..')')
  assert(e.delta.value==value and e.delta.kind==kind,'paused: delta not kept ('..tostring(e.delta.value)..', '..tostring(e.delta.kind)..')')
  f.paused=false
 end
end
-- 2.0.6 g (relecture, deuxième tour, relecteur H constat F3) : multi-classe, zone d'attaque 150 m devant, une IA de la
-- classe plus rapide derrière une IA de la classe plus lente : elle n'attend pas la zone (exception « classe plus lente »
-- de src/zonelearn.lua, jamais appliquée avant : classes lues sur les voitures de l'image) ; témoin : même classe, attente.
do
 local Z=require('src/zones')
 local function user(kind,from,to) return {kind=kind,source='user',from=from,to=to,noYield=false,noOvertake=false,maxOffset=1,note=''} end
 local function list(...) local zones={...}; zones.learnt={}; return Z.index(zones) end
 tests.LOCK_ZONE_WAIT_CLASS_205=function()
  local e,f=F.scene('C',3)
  e.profiles.C.multiClass=true; E.changed(e)
  e.zones=list(user('attack',0.015,0.06))
  F.tick(e,f,0.1)
  F.front(e,f,20,15)
  local function classes() e.states[2].class=1; e.states[2].classified=true; e.states[3].class=2; e.states[3].classified=true end
  classes()
  for _=1,30 do classes(); F.tick(e,f,1/60) end
  assert(e.run.multiClass==true,'scene: multi-class on')
  assert(e.states[2].classified and e.states[3].classified and e.states[2].class<e.states[3].class,'scene: classes kept')
  assert(e.states[2].zone.passWait==nil,'a faster-class car waits for the attack zone behind a slower-class car (passWait='..tostring(e.states[2].zone.passWait)..')')
  -- Témoin : même scène, même classe : l'attente est normale.
  local e2,f2=F.scene('C',3)
  e2.profiles.C.multiClass=true; E.changed(e2)
  e2.zones=list(user('attack',0.015,0.06))
  F.tick(e2,f2,0.1)
  F.front(e2,f2,20,15)
  F.tick(e2,f2,0.5)
  assert(e2.states[2].zone.passWait==true,'same class: waits for the zone')
 end
end
-- 2.0.6 g (relecture, deuxième tour, relecteur H constat F4) : fichier de préréglages abîmé (longue suite d'espaces
-- suivie d'un caractère) lu en temps linéaire (avant : 22 s pour une ligne de 64 Ko, jeu figé pendant l'import) ; au-delà
-- de K.maxPresets préréglages gardés, les sections suivantes sont comptées ignorées sans être décodées.
tests.LOCK_PRESETFILE_LINEAR_205=function()
 local PF=require('src/presetfile')
 local Presets=require('src/presets')
 local text='[AdvancedIA]\nformat='..K.presetFileFormat..'\nx='..string.rep(' ',65536)..'y\n'
 local t0=os.clock(); local doc=PF.parse(text); local dt=os.clock()-t0
 assert(doc,'file still accepted')
 assert(dt<1,string.format('64 KB whitespace line parsed in %.2f s',dt))
 -- Coupe aux deux bouts inchangée (espaces, tabulations, retour chariot).
 local doc2=assert(PF.parse('[AdvancedIA]\r\nformat='..K.presetFileFormat..'  \t\r\n  [preset.1] \r\n\tname = p1 \t\r\nprofile=C\r\n'))
 assert(doc2.sections['preset.1'] and doc2.sections['preset.1'].name=='p1' and doc2.sections['preset.1'].profile=='C','spaces trimmed at both ends')
 local parts={'[AdvancedIA]','format='..K.presetFileFormat}
 for k=1,K.maxPresets+5 do parts[#parts+1]='[preset.'..k..']'; parts[#parts+1]='name=p'..k; parts[#parts+1]='profile=C' end
 local decode=Presets.decode; local calls=0
 Presets.decode=function(...) calls=calls+1; return decode(...) end
 local ok,st=pcall(PF.prepare,assert(PF.parse(table.concat(parts,'\n'))),C.validateGlobals(C.globalDefaults))
 Presets.decode=decode
 assert(ok,st)
 assert(#st.presets==K.maxPresets and st.skipped==5,'presets kept '..#st.presets..', skipped '..st.skipped)
 assert(calls==K.maxPresets,'preset sections decoded: '..calls..' (kept '..K.maxPresets..')')
end
-- 2.0.6 g (relecture, deuxième tour, relecteur H constat F5) : pont, annonce de sanction d'une IA : à chaque numéro
-- nouveau, les textes publiés sont ceux de cette sanction, que l'overlay reprenne les messages d'AC ou non (avant, option
-- coupée : numéro nouveau avec des textes vides, ou ceux d'une annonce plus ancienne).
do
 local B=require('src/bridge')
 local S=require('src/sanctions')
 local H=require('src/hudinfo')
 local function publish(b,out,e,f) H.update(e.hud,f,e,e.time); B.publish(b,out,e,f) end
 local function run(overlayMessages)
  local e,f=F.scene('C',3)
  e.g.overlayMessages=overlayMessages
  local b=B.new('test'); local out={}
  S.aiNotice(e.sanctions,'aiSanction','texte 1','stopgo','Driver_2',10,'pit speed')
  publish(b,out,e,f)
  local s1,t1,c1=out.aiSerial,out.aiTitle,out.aiCode
  S.aiNotice(e.sanctions,'aiBlackFlag','texte 2','blackFlag','Driver_3','wrong way')
  publish(b,out,e,f)
  return s1,t1,c1,out.aiSerial,out.aiTitle,out.aiBlack,out.aiCode,out.aiShort,e
 end
 tests.LOCK_BRIDGE_AI_NOTICE_205=function()
  local s1,t1,c1,s2,t2,black,c2,short2,e=run(true)
  assert(s2~=s1 and t1=='Driver_2' and t2=='Driver_3' and black==true,'overlay messages on: serial '..tostring(s1)..' -> '..tostring(s2)..', titles '..tostring(t1)..' / '..tostring(t2))
  assert(c2==e.hud.aiCode and t2==e.hud.aiTitle and short2==e.hud.aiShort,'overlay messages on: same texts as the overlay')
  local o1,u1,d1,o2,u2,black2,d2=run(false)
  assert(o2~=o1,'overlay messages off: serial advances')
  assert(u1=='Driver_2' and d1==c1,'overlay messages off: first notice published with its texts (title '..tostring(u1)..')')
  assert(u2=='Driver_3' and black2==true and d2==c2,'overlay messages off: the serial advances but the published text is not the one of this sanction (title '..tostring(u2)..', black '..tostring(black2)..')')
 end
end
-- 2.0.6 g (décision du pilote du 23 novembre, « repli de la protection de la grille ») : protection du renvoi aux stands
-- donnée disponible, mais le jeu ramène quand même à son stand une IA tenue à sa place : la protection est jugée sans
-- effet pour le reste de la session (une ligne, une fois), la grille reprend les bornes de la 1.63 (feux au plus tard
-- GK.stillMax moins la séquence des feux après la première IA immobile, extinction au plus tard GK.stillMax après elle) ;
-- l'applicateur ne la repose plus ; une nouvelle session la rend. Témoin : personne n'est ramené, la grille attend comme
-- avant la voiture encore loin de sa place.
do
 local A=require('src/applier')
 local GK=G.GK
 -- Joueur et IA 2, 3 à leur place, IA 4 à 300 m qui roule encore ; protection reposée à chaque image comme par
 -- l'applicateur (vraie si disponible et pas jugée sans effet).
 local function grid(sendBack)
  local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C); e.profiles.C.redRestart='standing'; E.changed(e); e.gridCaps=true
  for i=1,4 do f.cars[i].position=i; F.place(f,i,-(K.gridFirst+(i-1)*K.gridPitch)-200,60) end
  G.retireGuard=true; F.tick(e,f,0.2); local t=e.incidents; t.standing='grid'; G.retireGuard=true; F.tick(e,f,0.1)
  for i=1,3 do F.place(f,i,-(K.gridFirst+(i-1)*K.gridPitch),0) end
  F.place(f,4,-(K.gridFirst+3*K.gridPitch)-300,20)
  local first,lightsAt,sentAt=nil,nil,nil
  for _=1,60*16 do
   G.retireGuard=not G.guardVoid
   F.tick(e,f,1/60)
   first=first or G.firstStill(e.grid,f)
   if sendBack and first and not sentAt and e.time-first>=2 then sentAt=e.time; f.cars[2].pit=true; f.cars[2].inPitBox=true; f.cars[2].kmh=0; f.cars[2].speed=0 end
   if t.standing=='lights' and not lightsAt then lightsAt=e.time end
   if t.standing~='grid' and t.standing~='lights' then break end
  end
  return e,f,t,first,lightsAt,sentAt
 end
 local function lines(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
 tests.LOCK_GRID_GUARD_FALLBACK_205=function()
  local keep=G.retireGuard
  local ok,err=pcall(function()
   local seq=K.lightStep*(K.gridLights-1)+K.lightsOutMin
   -- Témoin : personne n'est ramené : la grille attend encore la voiture qui roule (protection active).
   local e0,_,t0,first0,lights0=grid(false)
   assert(first0 and not lights0 and t0.standing=='grid','control: the protected grid still waits for the late car ('..tostring(t0.standing)..')')
   assert(not G.guardVoid and lines(e0,'sans effet')==0 and lines(e0,'protegees du renvoi aux stands, tenue sans limite de temps')==1,'control: protection kept')
   -- Une IA tenue à sa place ramenée à son stand par le jeu.
   local e,f,t,first,lightsAt,sentAt=grid(true)
   assert(sentAt,'scene: AI sent back to its pit')
   assert(lines(e,'ramenee aux stands par AC (a l arret depuis')==1,'scene: sent back while held')
   assert(lightsAt and lightsAt<=first+GK.stillMax-seq-GK.lightsMargin+0.05,string.format('lights %s s after the first still AI (1.63 bound %.1f s)',tostring(lightsAt and lightsAt-first),GK.stillMax-seq-GK.lightsMargin))
   assert(G.guardVoid==true,'protection not marked ineffective')
   assert(lines(e,'grille: protection du renvoi aux stands sans effet, feux sans attendre')==1,'line written '..lines(e,'grille: protection du renvoi aux stands sans effet, feux sans attendre')..' time(s)')
   assert(t.standing~='grid' and t.standing~='lights' or e.grid.outAt<=first+GK.stillMax+1e-6,'lights out later than the 1.63 bound')
   assert(t.standing=='go' or t.standing=='none','lights out within the 16 s of the scene ('..tostring(t.standing)..')')
   -- L'applicateur ne la repose plus ; une nouvelle session la rend.
   require('tests/host').create(true)
   physics.preventAIFromRetiring=function() end
   local a=A.new(); assert(A.access(a))
   A.apply(a,f,e.commands,e.g,e.time); assert(G.retireGuard==false,'applier sets the protection again in the same session')
   f.session=(f.session or 0)+1; F.tick(e,f,1/60)
   assert(G.guardVoid==false,'mark kept into the next session')
   A.apply(a,f,e.commands,e.g,e.time+0.02); assert(G.retireGuard==true,'protection available again in the next session')
  end)
  G.retireGuard=keep; G.guardVoid=false; if physics then physics.preventAIFromRetiring=nil end
  assert(ok,err)
 end
end
-- 2.0.6 g (décision du pilote du 23 novembre, « appels adaptés » ; simulation du relecteur B, tests/exp_s2_field.lua de
-- la première relecture : src/pits.lua seul, tour de 100 s, une IA appelée entre aux stands à son passage suivant à
-- l'entrée, appel reçu au moins 300 m avant) : course de 5 tours, 19 IA en peloton (1 s d'écart), fenêtre courte : chaque
-- IA fait son arrêt obligatoire (avant : 3 sur 19, trois IA au plus appelées en même temps) ; jamais plus de
-- K.pitConcurrentMax appelées à la fois. Fenêtre large (40 tours, 20 à 95 %) : mêmes appels qu'avant, aux mêmes instants.
do
 local Pits=require('src/pits')
 -- Appels d'une fenêtre large relevés sur l'arbre d'avant la décision (voiture@instant, s).
 local WIDE='15@1100.25 7@1200.25 18@1200.25 3@1300.25 4@1500.25 9@1700.25 10@1900.00 17@2000.00 12@2100.00 8@2200.00 5@2400.00 6@2400.00 16@2400.00 14@2600.00 19@2600.00 13@2800.00 11@2900.00 2@3300.00 20@3300.00'
 local function simulate(count,laps,openPct,closePct,gap)
  local e,f=F.scene('C',count)
  local p=C.defaults('C'); p.section_rules=true; p.mandatoryStops=1; p.pitWindowOpenPct=openPct; p.pitWindowClosePct=closePct
  local run=C.distanceDefault('C',p,{mandatoryManual=true},C.effective('C',p,{})); run.pitMessage=false
  f.sessionLaps=laps; f.timedRace=false; f.sessionMinutes=0; f.pitWindowStart=0; f.pitWindowEnd=0; f.started=true; f.length=5000
  local t=Pits.new()
  local lapTime,dt=100,0.25
  local entry,react=0.95,300/5000
  local s,phase,phaseAt,armed={}, {}, {}, {}
  for i=1,count do s[i]=-(i-1)*(gap or 1)/lapTime; phase[i]='track'; phaseAt[i]=0; armed[i]=false end
  local now=0
  local calls,maxCalled={},0
  t.note=function(_,text,i) if text:find('arret demande: obligatoire',1,true) then calls[#calls+1]=string.format('%d@%.2f',i or -1,now) end end
  while true do
   now=now+dt
   local lead=0
   for i=1,count do
    local a=f.cars[i]
    if phase[i]=='track' then
     local before=s[i]%1
     s[i]=s[i]+dt/lapTime
     local after=s[i]%1
     if i>1 and e.commands[i].rulePit and after<entry-react and s[i]>0 then armed[i]=true end
     if not e.commands[i].rulePit then armed[i]=false end
     if armed[i] and before<entry and after>=entry then phase[i]='in'; phaseAt[i]=now; armed[i]=false end
    elseif phase[i]=='in' then s[i]=s[i]+dt/lapTime*0.3; if now-phaseAt[i]>=12 then phase[i]='box'; phaseAt[i]=now end
    elseif phase[i]=='box' then if now-phaseAt[i]>=8 then phase[i]='out'; phaseAt[i]=now end
    elseif phase[i]=='out' then s[i]=s[i]+dt/lapTime*0.3; if now-phaseAt[i]>=10 then phase[i]='track' end end
    a.pit=phase[i]~='track'; a.inPitBox=phase[i]=='box'; a.kmh=phase[i]=='box' and 0 or phase[i]=='track' and 180 or 60; a.speed=a.kmh/3.6
    a.lap=math.max(0,math.floor(s[i])); a.spline=s[i]%1; a.splineValid=true
    if a.lap>lead then lead=a.lap end
   end
   f.leaderLaps=math.min(laps,lead)
   Pits.update(t,f,e.commands,run,'C',now,1,nil,false,nil,false,false)
   Pits.ignored(t,f,e.commands,false)
   local called=0; for i=2,count do if e.commands[i].rulePit and not f.cars[i].pit then called=called+1 end end
   if called>maxCalled then maxCalled=called end
   if lead>=laps then break end
  end
  local done,total=0,0
  for i=2,count do total=total+1; if t.cars[i].windowStops>=1 then done=done+1 end end
  return done,total,table.concat(calls,' '),maxCalled,t.open,t.close
 end
 tests.LOCK_PIT_CALLS_SHORT_WINDOW_205=function()
  -- Fenêtre courte : 5 tours, 20 à 70 %.
  local done,total,calls,maxCalled,open,close=simulate(20,5,20,70,1)
  assert(done==total,string.format('5 laps, window %.0f to %.0f %%, %d AI in a pack: only %d made the mandatory stop (at most %d called at once; calls %s)',open*100,close*100,total,done,maxCalled,calls))
  assert(maxCalled<=K.pitConcurrentMax,'more than K.pitConcurrentMax called at once: '..maxCalled)
  -- Fenêtre large : mêmes appels qu'avant (trois au plus à la fois, mêmes voitures aux mêmes instants).
  local d2,t2,c2,m2=simulate(20,40,20,95,1)
  assert(d2==t2 and m2<=K.pitConcurrent,'wide window: '..d2..' of '..t2..' served, at most '..m2..' called at once')
  assert(c2==WIDE,'wide window: calls changed: '..c2)
  -- Fenêtre large où la limite mord : 20 tours, 5 à 95 %, meneur au tour 16 (2,5 tours restants), 7 IA qui doivent
  -- l'arrêt et le veulent toutes : trois appelées, comme avant ; au dernier tour de la fenêtre : toutes.
  local function race(leaderLaps,openPct,closePct)
   local e,f=F.scene('C',8); local p=e.profiles.C
   p.mandatoryStops=1; p.pitWindowOpenPct=openPct; p.pitWindowClosePct=closePct; E.changed(e)
   f.sessionLaps=20; f.leaderLaps=0; f.timedRace=false
   for i=2,8 do local a=f.cars[i]; a.tyresKnown=true; a.compoundIndex=0; a.dryCompound=0; a.dryCompounds={[0]=true,[1]=true}; F.place(f,i,(i-2)*500,150) end
   f.leaderLaps=leaderLaps; F.tick(e,f,1)
   local n=0; for i=2,8 do if e.commands[i].rulePit then n=n+1 end end
   return n,e.pits.state
  end
  local n,state=race(16,5,95)
  assert(state=='open' and n==K.pitConcurrent,'wide window, 2.5 laps left, 7 AI owing: '..n..' called at once ('..state..')')
  local n2,state2=race(15,25,75)
  assert(state2=='open' and n2==7,'last lap of the window, 7 AI owing: '..n2..' called at once ('..state2..')')
 end
end
return tests
