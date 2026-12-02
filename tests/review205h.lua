-- 2.0.6 h (relecture adversariale du 18 novembre, deuxième tour : relecteur I, banc de vie tests/life205.lua ; décision du
-- pilote du 23 novembre sur la taille du journal) : verrous des corrections. Noms terminés par _205. Chargé par
-- tests/extended.lua. Chaque verrou de comportement échoue sur l'arbre d'avant cette passe et passe après.
local F=require('tests/fixture')
local C=require('src/config')
local E=require('src/engine')
local A=require('src/applier')
local K=C.K
local tests={}
-- Lecture des fichiers de l'app avant toute imitation du jeu (tests/host.lua remplace io.open par le dossier des journaux).
local openFile=io.open
local root=package.path:match('^([^;]+)/%?%.lua')

-- ---------------------------------------------------------------------------------------------------------------
-- Banc de vie (tests/life205.lua, toute l'app contre le jeu imité de tests/host.lua) lancé dans un jeu de modules neuf :
-- les modules src/ déjà chargés ne voient rien de la partie (état de module, journal, constantes), et tout est rendu
-- ensuite (modules, globales, fonctions de io, os, ac, physics, ui, script) : les tests suivants retrouvent l'état d'avant.
local source
local function appSource()
 if not source then local f=assert(openFile(root..'/AdvancedIA.lua','rb')); source=f:read('*a'); f:close() end
 return source
end
local function life(cfg)
 local loaded={}; for name,mod in pairs(package.loaded) do loaded[name]=mod end
 local globals={}; for key,value in pairs(_G) do globals[key]=value end
 local fields={}
 for _,name in ipairs({'io','os','ac','physics','ui','script'}) do
  local t=rawget(_G,name); if type(t)=='table' then local copy={}; for key,value in pairs(t) do copy[key]=value end; fields[name]={t,copy} end
 end
 for name in pairs(loaded) do
  if type(name)=='string' and (name:sub(1,4)=='src/' or name=='tests/life205' or name=='tests/life205_scen') then package.loaded[name]=nil end
 end
 local ok,out=pcall(function() return require('tests/life205').run(appSource(),cfg) end)
 for name in pairs(package.loaded) do if loaded[name]==nil then package.loaded[name]=nil end end
 for name,mod in pairs(loaded) do package.loaded[name]=mod end
 for _,pair in pairs(fields) do
  local t,copy=pair[1],pair[2]
  for key in pairs(t) do if copy[key]==nil then t[key]=nil end end
  for key,value in pairs(copy) do t[key]=value end
 end
 for key in pairs(_G) do if globals[key]==nil then rawset(_G,key,nil) end end
 for key,value in pairs(globals) do rawset(_G,key,value) end
 if not ok then error(out,0) end
 return out
end

-- ---------------------------------------------------------------------------------------------------------------
-- I1 : niveau et agressivité « d'origine » d'une IA remplacés par les valeurs de l'app quand la voiture est rendue à AC et
-- reprise dans la même image.
-- LOCK_CALIB_ORIGINAL_LEVEL_205 (review 2.0.5 round 2, reviewer I). The lateral-sign measure is running when the race
-- is restarted: in that frame the applier gives the measured car back to AC (level and aggression of origin written)
-- and AdvancedIA.lua claims it again for the measure with the level and aggression read at the start of the frame,
-- i.e. the values the app had written. Those become the car's « originals »: written back to AC at the unload and used
-- as the base level of the car for the rest of the launch.
tests.LOCK_CALIB_ORIGINAL_LEVEL_205=function()
 local cfg={profile='C',cars=10,frames=40000,dt=1/30,base='allon',player='drive',scenario='std',classes=2,seed=205,profiles={'J','P','Q','C'},sc=true,
  keepSessionPreset=false,conv={offset=-1,side=-1,provisional=true},world='rh',script='awk',sessions={'C','P','Q','C'},moment='calib',target=1,cb='after',
  spawn='track',id='lock/calib-claim',set={firstLapCare=true}} -- 2.0.6 (passe 32) : premier tour attentif coché exprès (ancien défaut)
 local out=life(cfg)
 assert(out:find('"moment":%d'),'the measure must be running at the restart (scenario not reached)')
 assert(not out:find('"release_residue"',1,true),'level or aggression of the app left in the game after the unload: '..(out:match('"k":"release_residue".-"v":"[^"]*"') or ''))
end
-- LOCK_PROBE_ORIGINAL_LEVEL_205 (review 2.0.5 round 2, reviewer I). The script is reloaded without its unload callback
-- (Lua state lost, as after a script error) in the middle of a track day. The new instance recovers the cars it held
-- (humanai:recovery), gives them back to AC in its first frame, and in that very frame the level probe (Caps.probe)
-- starts on the first AI with the level read at the start of the frame: the value the previous instance had written.
-- AdvancedIA.lua then takes it as the car's level of origin: written back to AC at the unload.
tests.LOCK_PROBE_ORIGINAL_LEVEL_205=function()
 for _,action in ipairs({'reload-hard','reload-hard-twice'}) do
  local cfg={profile='J',cars=10,frames=60000,dt=1/30,base='allon',player='drive',scenario='std',classes=2,seed=205,profiles={'J','P','Q','C'},sc=true,
   keepSessionPreset=false,conv={offset=-1,side=-1},world='rh',script='life',sessions={'J','C'},moment='quiet',action=action,id='lock/probe-claim'}
  local out=life(cfg)
  assert(not out:find('"release_residue"',1,true),action..': level or aggression of the app left in the game after the unload: '..(out:match('"k":"release_residue".-"v":"[^"]*"') or ''))
 end
end
-- Copie de tests/review205f.lua de la version 2.0.5 (N/rv205/b205), texte inchangé.
-- Relecture du 18 novembre, tour 2 (constat I1) : une voiture rendue au jeu (niveau et agressivité d'origine écrits)
-- puis reprise dans la même image (mesure du sens latéral, sonde du niveau) garde ses vraies valeurs d'origine ;
-- avant : l'image du moment portait encore les valeurs de l'app, prises pour celles d'origine.
tests.LOCK_RESTORE_FRAME_ORIGINALS_205=function()
 local A=require('src/applier')
 local host=require('tests/host').create(true); local e,f=F.scene('J'); local a=A.new(); assert(A.access(a))
 local car=f.cars[2]; local s=a.cars[2]
 s.owned=true; s.id=car.identity or car.id; s.originalLevel=0.964; s.originalAggression=0.38; s.level=1.0074; s.aggression=0.7643
 car.aiLevel=1.0074; car.aiAggression=0.7643
 A.restore(a,f,false,1)
 assert(not s.owned,'car given back')
 assert(math.abs(car.aiLevel-0.964)<1e-9 and math.abs(car.aiAggression-0.38)<1e-9,string.format('frame keeps the app values after the restore: level %.4f, aggression %.4f',car.aiLevel,car.aiAggression))
 -- Reprise dans la même image, comme la mesure du sens latéral (AdvancedIA.lua) : les valeurs d'origine sont les vraies.
 if not s.owned then s.owned=true; s.originalLevel=car.aiLevel; s.originalAggression=car.aiAggression end
 assert(math.abs(s.originalLevel-0.964)<1e-9 and math.abs(s.originalAggression-0.38)<1e-9,'claimed again in the same frame: true originals kept')
 -- Voiture rendue dans la voie des stands (laneRelease, restitution des seules voitures en attente) : même règle.
 local e2,f2=F.scene('J'); local b=A.new(); assert(A.access(b)); local c2=f2.cars[2]; local s2=b.cars[2]
 s2.owned=true; s2.id=c2.identity or c2.id; s2.originalLevel=0.9; s2.originalAggression=0.4; s2.level=1.0; s2.aggression=0.8; s2.offset=0; s2.offsetReset=true
 c2.aiLevel=1.0; c2.aiAggression=0.8; c2.pit=true
 A.restore(b,f2,true,5)
 assert(math.abs(c2.aiLevel-0.9)<1e-9 and math.abs(c2.aiAggression-0.4)<1e-9,string.format('pit lane: frame keeps the app values: level %.4f, aggression %.4f',c2.aiLevel,c2.aiAggression))
end

-- ---------------------------------------------------------------------------------------------------------------
-- I2 : PANIC après le drapeau à damier arrête le tour de décélération.
-- LOCK_PANIC_COOLDOWN_205 (review 2.0.5 round 2, reviewer I). PANIC pressed after the chequered flag: the guard stays
-- « finished » (it is tested before « panic » in Engine.step), so AdvancedIA.lua kept running the cool-down lap
-- (coolStep: race allowed) and kept writing top speeds (and offsets) to the finished AI while the panel said PANIC.
-- Switching the app off (globals.enabled=false) does stop it.
tests.LOCK_PANIC_COOLDOWN_205=function()
 local cfg={profile='C',cars=10,frames=60000,dt=1/30,base='allon',player='drive',scenario='std',classes=2,seed=205,profiles={'J','P','Q','C'},sc=true,
  keepSessionPreset=false,conv={offset=-1,side=-1},world='rh',script='life',sessions={'C','P','Q','C'},moment='finished',action='panic',raceLaps=2,
  id='lock/panic-cooldown'}
 local out=life(cfg)
 assert(out:find('"moment":%d'),'the race must be finished when PANIC is pressed (scenario not reached)')
 assert(not out:find('panic: top speed',1,true),'top speed of the cool-down lap still written 8 s after PANIC: '..(out:match('"field":"panic: top speed".-"v":"[^"]*"') or ''))
end

-- ---------------------------------------------------------------------------------------------------------------
-- I3 : quatre repères du directeur recalés avec l'horloge qu'ils copient (re-base de 24 h).
-- LOCK_REBASE_MARKERS_205 (review 2.0.5 round 2, reviewer I). Four fields of the director copy a timer that the 24 h
-- re-base (Engine.rebase, K.timeWrap) shifts, and are later compared with it for equality ; they were not shifted
-- themselves, so the equality broke at the re-base: an attack push in progress was started again (pushFor/passStartAt),
-- the turn of the corner measured again (cornerTurnAt/cornerEntryAt), one queue cap counted twice
-- (yieldQueueStart/yieldStart), and the smoothed lateral rate of every neighbour restarted from zero
-- (radarLatAt[j]/radarLatFrame).
tests.LOCK_REBASE_MARKERS_205=function()
 local e,f=F.scene('C',3)
 local s=e.states[2]
 s.passStartAt=500; s.pushFor=500
 s.cornerEntryAt=600; s.cornerTurnAt=600
 s.yieldStart=700; s.yieldQueueStart=700
 s.radarLatFrame=800; s.radarLatAt={[1]=800,[3]=800}; s.radarLatPrev={[1]=1,[3]=1}; s.radarLatRate={[1]=0,[3]=0}; s.radarLatOpen={[1]=0,[3]=0}
 E.rebase(e,400)
 local bad={}
 if s.pushFor~=s.passStartAt then bad[#bad+1]='pushFor '..tostring(s.pushFor)..' / passStartAt '..tostring(s.passStartAt) end
 if s.cornerTurnAt~=s.cornerEntryAt then bad[#bad+1]='cornerTurnAt '..tostring(s.cornerTurnAt)..' / cornerEntryAt '..tostring(s.cornerEntryAt) end
 if s.yieldQueueStart~=s.yieldStart then bad[#bad+1]='yieldQueueStart '..tostring(s.yieldQueueStart)..' / yieldStart '..tostring(s.yieldStart) end
 if s.radarLatAt[1]~=s.radarLatFrame or s.radarLatAt[3]~=s.radarLatFrame then bad[#bad+1]='radarLatAt '..tostring(s.radarLatAt[1])..', '..tostring(s.radarLatAt[3])..' / radarLatFrame '..tostring(s.radarLatFrame) end
 assert(#bad==0,'markers broken by the re-base: '..table.concat(bad,' ; '))
end

-- ---------------------------------------------------------------------------------------------------------------
-- Décision du pilote du 23 novembre : journal à sa taille limite (K.journalMaxBytes) poursuivi dans un nouveau fichier,
-- avec le décalage du lancement (AdvancedIA.log, .1 à .3), au lieu de s'arrêter ; une ligne INFO au changement ; rien
-- de perdu autour ; la place prise reste bornée par les fichiers gardés. Sans déplacement possible : arrêt comme avant.
tests.LOCK_JOURNAL_ROTATE_AT_CAP_205=function()
 assert(K.journalMaxBytes==4194304 and K.journalKeep==3,'cap 4 MiB, three previous files kept')
 local host=require('tests/host').create(true)
 local base=ac.getFolder(ac.FolderID.Logs)..'/AdvancedIA'
 local function file(n) return host.files[base..(n==0 and '' or '.'..n)..'.log'] end
 local function count() local n=0; for path in pairs(host.files) do if path:sub(1,#base)==base and path:match('%.log$') then n=n+1 end end return n end
 host.files[base..'.log']='launch0'; host.files[base..'.1.log']='launch1'; host.files[base..'.2.log']='launch2'; host.files[base..'.3.log']='launch3'
 local a=A.new(); local notes={}
 a.note=function(level,text,index) notes[#notes+1]=level..' '..text end
 assert(A.journalOpen(a) and a.journalPath==base..'.log','journal opened')
 assert(file(0)=='' and file(1)=='launch0' and file(2)=='launch1' and file(3)=='launch2' and count()==4,'launch rotation as before')
 local function batch(tag) local lines={}; for k=1,40 do lines[k]=string.format('%s line %02d\n',tag,k) end; return table.concat(lines) end
 local A1,B1,C1=batch('A'),batch('B'),batch('C')
 assert(A.journalWrite(a,A1) and file(0)==A1,'first batch written')
 -- Fichier plein (compteur de taille porté à la limite) : le lot suivant passe dans un nouveau fichier, en entier.
 a.journalBytes=K.journalMaxBytes-#B1+1
 assert(A.journalWrite(a,B1),'batch that crosses the cap written')
 assert(a.journalPath==base..'.log','journal still open after the cap')
 assert(file(1)==A1 and file(0)==B1,'old file shifted to .1 untouched, crossing batch whole in the new file: '..tostring(#(file(0) or ''))..' bytes')
 assert(file(2)=='launch0' and file(3)=='launch1' and count()==4,'older files shifted the same way, the oldest dropped, four files at most')
 assert(a.journalBytes==#B1,'size counted again from the new file')
 assert(#notes==1 and notes[1]=='INFO journal: suite dans un nouveau fichier (4 Mo atteints)','one INFO line at the switch: '..table.concat(notes,' | '))
 do local text,rule=require('src/journal').english(notes[1]:sub(6)); assert(rule~=nil and text=='session log: continued in a new file (4 MB reached)','English rule of the line: '..tostring(text)) end
 assert(A.journalWrite(a,C1) and file(0)==B1..C1 and #notes==1,'next batch appended to the new file, no other line')
 -- Toute une longue course : chaque limite atteinte décale encore ; jamais plus de quatre fichiers.
 for k=1,5 do a.journalBytes=K.journalMaxBytes; assert(A.journalWrite(a,batch('R'..k)) and file(0)==batch('R'..k) and count()==4,'rotation '..k) end
 assert(file(1)==batch('R4') and file(2)==batch('R3') and file(3)==batch('R2') and #notes==6,'the three previous parts kept, one line per switch')
 local notice='=== journal limite a '..K.journalMaxBytes..' octets pour ce lancement ===\n'
 -- Fichier vide (lot plus gros que la limite) : jamais décalé ; avis de taille et arrêt, comme avant. (Rechargement de
 -- l'app dans le même lancement : le fichier du moment est poursuivi, sa taille relue à 0 par le jeu imité.)
 local b=A.new(); b.note=a.note; assert(A.journalOpen(b) and b.journalBytes==0); local before0,before1=file(0),file(1)
 assert(A.journalWrite(b,string.rep('x',K.journalMaxBytes+1)) and b.journalPath==nil and file(1)==before1 and count()==4,'empty file never shifted')
 assert(file(0)==before0..notice and #notes==6,'size notice written, no switch line')
 -- Sans déplacement possible (ancienne version de CSP) : avis de taille et arrêt, comme avant.
 local c=A.new(); c.note=a.note; assert(A.journalOpen(c)); assert(A.journalWrite(c,A1))
 local move=io.move; io.move=nil
 local ok,err=pcall(function()
  c.journalBytes=K.journalMaxBytes; local kept=file(0)
  A.journalWrite(c,B1)
  assert(c.journalPath==nil and file(0)==kept..notice and #notes==6,'no move: size notice and stop')
 end)
 io.move=move
 if not ok then error(err,0) end
 -- Déplacement refusé par le système (fichier tenu ouvert par un autre programme) : le fichier du moment n'est jamais
 -- rouvert pour écriture (il serait vidé) ; avis de taille et arrêt, son contenu gardé.
 local d=A.new(); d.note=a.note; assert(A.journalOpen(d)); assert(A.journalWrite(d,A1))
 io.move=function(from,to) if from==base..'.log' then return false end return move(from,to) end
 ok,err=pcall(function()
  d.journalBytes=K.journalMaxBytes; local kept=file(0)
  A.journalWrite(d,B1)
  assert(d.journalPath==nil and file(0)==kept..notice and #notes==6,'move refused: current file kept, size notice and stop')
 end)
 io.move=move
 if not ok then error(err,0) end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Banc (tests/host.lua) : zones dangereuses gardées vraiment écrites puis relues (avant : écriture refusée par le jeu
-- imité, « zones dangereuses: enregistrement impossible » dans chaque partie du banc qui en armait une).
tests.DANGER_FILE_HOST_ROUNDTRIP_205=function()
 local host=require('tests/host').create(true)
 local DFm=require('src/dangerfile'); local DF=DFm.DF
 local t=DFm.new(); t.n=1; t.zones[1]={spline=0.25,level=2,count=3,sessions=1,quiet=0,kmh=88.5,date='2026-11-23'}
 local text=DFm.encode(t,{track='toy',layout='',length=1000})
 assert(A.trackFileWrite(DF.folder,'toy',text)=='docs','danger zones written under Documents')
 assert((host.dangerWrites or 0)==1 and (host.trackWrites or 0)==0,'counted apart from the zones and pace files')
 local read=A.trackFileRead(DF.folder,'toy',DF.maxBytes); assert(read==text,'read back')
 local list=DFm.decode(read,'toy','',1000)
 assert(list and #list==1 and math.abs(list[1].spline-0.25)<1e-9 and list[1].level==2 and list[1].count==3,'same zone decoded')
end

return tests
