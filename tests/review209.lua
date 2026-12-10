-- Beta 2.0.9 (relecture adversariale avant publication, mandat du pilote du 10 décembre : rien de cassé, aucune image
-- figée nulle part) : journal tenu ouvert, écritures par circuit sur un autre fil, lecture du circuit étalée, relevé des
-- réglages regroupé, départ (même file, drapeaux, départ lancé), 105 %, nouveaux réglages, mémoire des pilotes pleine,
-- patinage protégé, petits écarts recalés, fichier des stands lu en partie. Chargé par tests/extended.lua. Noms
-- LOCK_*_209 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local A=require('src/applier')
local Director=require('src/director')
local Drivers=require('src/drivers')
local K=C.K
local tests={}
local function near(a,b,eps) return math.abs(a-b)<=(eps or 1e-9) end
local function source(path)
 local here=debug.getinfo(1,'S').source:gsub('^@',''):gsub('tests[/\\]review209%.lua$','')
 local parts={}; for line in io.lines(here..path) do parts[#parts+1]=line end; return table.concat(parts,'\n')
end
local function count(e,text)
 local n=0
 for k=1,e.log.limit do local row=e.log[k]; if row and row.message and row.message:find(text,1,true) then n=n+1 end end
 return n
end

-- Journal (audit des saccades : ouvert puis refermé toutes les 2 s, jusqu'à 1,25 s d'image figée en jeu) : une seule
-- ouverture pour tous les lots, fichier refermé avant chaque décalage et au déchargement, rouvert après une erreur.
tests.LOCK_JOURNAL_HELD_OPEN_209=function()
 local host=require('tests/host').create(true)
 local base=ac.getFolder(ac.FolderID.Logs)..'/AdvancedIA'
 local open,opens,closes=io.open,0,0
 io.open=function(path,mode)
  local f=open(path,mode); if not f then return f end
  opens=opens+1
  local w=f.write
  return {write=function(_,text) return w(f,text) end,flush=function() end,close=function() closes=closes+1 end}
 end
 local ok,err=pcall(function()
  local a=A.new(); a.note=function() end
  assert(A.journalOpen(a),'journal opened')
  local after=opens
  for k=1,20 do assert(A.journalWrite(a,'batch '..k..'\n'),'batch '..k) end
  assert(opens==after+1,'one open for twenty batches ('..(opens-after)..')')
  assert(host.files[base..'.log']:find('batch 20',1,true),'every batch in the file')
  -- Taille limite : fichier refermé avant le décalage, nouveau fichier ouvert ensuite.
  local closed=closes
  a.journalBytes=K.journalMaxBytes-3
  assert(A.journalWrite(a,'crossing batch\n'),'crossing batch written')
  assert(closes>closed and host.files[base..'.log']=='crossing batch\n','closed before the shift, batch in the new file')
  -- Erreur d'écriture : fichier refermé, rouvert au lot suivant.
  local f=a.journalFile; a.journalFile={write=function() error('disk full') end,close=function() closes=closes+1 end}
  assert(not A.journalWrite(a,'lost\n') and a.journalFile==nil,'write error: handle dropped')
  assert(A.journalWrite(a,'back\n') and a.journalFile~=nil,'reopened on the next batch')
  -- Déchargement : fermé.
  closed=closes; A.journalClose(a); assert(a.journalFile==nil and closes==closed+1,'closed at release')
  assert(f~=nil,'handle was held between batches')
 end)
 io.open=open
 assert(ok,err)
 local main=source('AdvancedIA.lua')
 assert(main:find("Applier.journalWrite(host,'=== fin : '..Applier.clockText()..' ===\\n'); Applier.journalClose(host)",1,true),'release closes the journal after its last line')
end

-- Écritures par circuit sur un autre fil (io.saveAsync de CSP) : une seule à la fois par fichier (la dernière demandée
-- attend), échec : essai direct de repli, sans io.saveAsync : direct, comme avant.
tests.LOCK_TRACK_WRITE_ASYNC_209=function()
 local host=require('tests/host').create(true)
 local saveAsync=io.saveAsync
 local pending={}
 io.saveAsync=function(path,data,cb,ensure) assert(ensure==true,'safe write'); pending[#pending+1]={path=path,data=data,cb=cb} end
 local ok,err=pcall(function()
  local results={}
  A.trackFileWriteAsync(K.paceFolder,'t1','one',function(place,ms) results[#results+1]={place,ms} end)
  A.trackFileWriteAsync(K.paceFolder,'t1','two',function(place,ms) results[#results+1]={place,ms} end)
  A.trackFileWriteAsync(K.paceFolder,'t1','three',function(place,ms) results[#results+1]={place,ms} end)
  assert(#pending==1 and pending[1].data=='one','one write in flight per file')
  local first=table.remove(pending,1); first.cb(nil)
  assert(#results==1 and results[1][1]=='docs','first write done')
  assert(#pending==1 and pending[1].data=='three','only the latest waiting request is written next')
  local second=table.remove(pending,1); second.cb('locked')
  assert(#results==2 and results[2][1]~=nil and host.trackWrites>=1,'error: direct write as a fallback')
  -- Autre fichier : indépendant.
  A.trackFileWriteAsync(K.paceFolder,'t2','x',function() end); assert(#pending==1 and pending[1].path:find('t2',1,true),'other file not blocked')
  table.remove(pending,1).cb(nil)
  -- Sans io.saveAsync : direct.
  io.saveAsync=nil; local before=host.trackWrites or 0; local place
  A.trackFileWriteAsync(K.paceFolder,'t3','y',function(p) place=p end)
  assert(place~=nil and host.trackWrites==before+1,'old CSP: direct write as before')
 end)
 io.saveAsync=saveAsync
 assert(ok,err)
 local main=source('AdvancedIA.lua')
 assert(main:find("if released then local place,ms=Applier.trackFileWrite(K.paceFolder,key,text)",1,true),'pace memory: direct write at release')
 assert(main:find("function(place) pcall(Pacemap.written,memory,engine,place,0,bytes) end",1,true),'pace memory: never flagged slow by the other thread')
 assert(main:find("function(place) if not place then danger.dirty=true;",1,true),'danger zones: dirty again when the write fails')
end

-- Lecture du circuit (52 à 229 ms dans la première image) : panneaux, grille et entrée des stands, une image chacun,
-- appelée à chaque image, moteur prêt ou non.
tests.LOCK_TRACK_CHECK_SPREAD_209=function()
 local main=source('AdvancedIA.lua')
 assert(main:find("if host.trackCheckTrack~=track then host.trackCheckTrack=track; host.trackCheckStep=0 end",1,true),'own step counter per track')
 assert(main:find("if host.trackCheckStep==0 then Applier.trackLights(host,track); host.trackCheckStep=1; return end",1,true),'frame 1: lights')
 assert(main:find("engine.grid.nodes=Applier.gridNodes(host,track); host.trackCheckStep=2; return",1,true),'frame 2: grid')
 assert(main:find("engine.pitEntry=Applier.pitEntry(host,track); host.trackCheckedFor=track",1,true),'frame 3: pit entry')
 local n=0; for _ in main:gmatch('lightsCheck%(%)') do n=n+1 end
 assert(n==2 and main:find("\n lightsCheck()\n",1,true),'defined once, called once per frame, outside the ready test')
end

-- Fichier des stands : 28 octets lus (avant : le fichier entier, jusqu'à 1,1 Mo) ; ouverture refusée : lecture complète.
tests.LOCK_PIT_ENTRY_HEAD_209=function()
 local applier=source('src/applier.lua')
 assert(applier:find("local okRead,head=pcall(f.read,f,28); pcall(f.close,f)",1,true),'28 bytes read')
 assert(applier:find("if not okOpen or not f then return io.load(path) end",1,true),'open refused: whole file as before')
end

-- Relevé des réglages (curseur glissé : une ligne par image) : au plus un relevé par seconde, valeur finale.
tests.LOCK_SETTINGS_LOG_THROTTLE_209=function()
 local e,f=F.scene('C',3)
 for _=1,80 do F.tick(e,f,1/60) end
 local before=count(e,'reglage modifie (profil C): p.levelPct')
 local start=e.profiles.C.levelPct
 for k=1,10 do e.profiles.C.levelPct=start+k; E.changed(e); F.tick(e,f,1/60) end
 for _=1,80 do F.tick(e,f,1/60) end
 local lines=count(e,'reglage modifie (profil C): p.levelPct')-before
 assert(lines>=1 and lines<=2,'ten steps of a slider: one or two lines ('..lines..')')
 assert(count(e,'p.levelPct '..string.format('%.4g',start+9)..' -> '..string.format('%.4g',start+10))+count(e,'-> '..string.format('%.4g',start+10))>=1,'final value written')
end

-- Déboîtement au départ (relecture) : la voiture de derrière dans la même file ne bloque pas ; drapeaux : fini.
tests.LOCK_START_DODGE_REVIEW_209=function()
 local e,f=F.scene('C',4); f.started=true; e.fl=nil
 local g={offsetSign=-1}
 local a=f.cars[2]
 a.leftWidth,a.rightWidth,a.leftAhead,a.rightAhead,a.leftAhead2,a.rightAhead2=6,6,6,6,6,6
 a.width=1.9; a.length=4.5; a.kmh=60; a.speed=60/3.6; a.splineLatValid=true; a.splineLat=0; a.name='A'
 f.cars[3].width=1.9; f.cars[4].width=1.9
 local function fresh() local s=e.states[2]; s.offset=0; s.zone={maxOffset=1}; s.sdKey=nil; s.sdOn=false; s.lane=0; s.laneActive=false; s.sdPast=nil; s.softStyle=nil; return s end
 local function row(extra)
  local r={count=1,front=1,left=false,right=false,neighbors={{index=3,long=10,lat=0,gap=5.5,sa=20}}}
  if extra then r.count=2; r.neighbors[2]=extra end
  return r
 end
 -- Voiture juste derrière, dans la même file (aucun écart latéral) : déboîtement quand même.
 local s=fresh()
 local r=row({index=4,long=-6,lat=0,gap=1.5,sa=0})
 Director.startDodge(e,s,a,r,g,f,100,2,3,0); local off=Director.startDodge(e,s,a,r,g,f,100.25,2,3,0)
 assert(off and s.sdOn,'follower in the same file does not block the pull-out')
 -- Drapeau jaune : épisode fini, ligne gardée.
 s.yellow=true
 local back=Director.startDodge(e,s,a,row(),g,f,100.5,2,3,0)
 assert(not s.sdOn and back==nil and s.lane==0,'yellow flag: pull-out over, back to normal driving')
 s.yellow=nil
 -- Neutralisation : aucun nouveau déboîtement.
 s=fresh(); e.incidents.neutral=true
 Director.startDodge(e,s,a,row(),g,f,200,2,3,0); off=Director.startDodge(e,s,a,row(),g,f,200.25,2,3,0)
 e.incidents.neutral=nil
 assert(off==nil and not s.sdOn,'neutralised: no pull-out')
 -- Départ doux : aucun.
 s=fresh(); s.softStyle=true
 Director.startDodge(e,s,a,row(),g,f,300,2,3,0); off=Director.startDodge(e,s,a,row(),g,f,300.25,2,3,0)
 assert(off==nil and not s.sdOn,'soft start: no pull-out')
 -- Vrai départ arrêté seulement (tour de formation suivi d'un départ lancé : rien).
 local dir=source('src/director.lua')
 assert(dir:find("local standing=frame.started and e.launchStanding==true",1,true),'standing launch only')
 assert(not dir:find("p.raceStart~='rolling'",1,true),'no test of the setting alone (formation then rolling start)')
end

-- 105 % = 1,00 natif (relecture : 0,9975 avant) ; tableau des pilotes : même échelle à l'affichage.
tests.LOCK_AGGRESSION_SCALE_209=function()
 assert(near(Director.aggrNative(105),K.aggrCeil,1e-12) and near(Director.aggrNative(100),K.maxAggression,1e-12),'100 % = 0.95, 105 % = 1.00')
 assert(near(Director.aggrNative(110),K.aggrCeil,1e-12),'never above the ceiling')
 local ui=source('src/ui.lua')
 assert(ui:find("math.max(1e-6,K.aggrCeil-K.maxAggression)",1,true),'drivers table: 0.95-1.00 shown as 100-105 %')
end

-- Nouveaux réglages (tests complets : la paire open/nil du départ des IA fermait le bloc ouvert plus haut).
tests.LOCK_NEW_KEYS_BLOCK_209=function()
 for _,key in ipairs({'startStyle','sanContact','classNuance','startRealism','weatherLive'}) do assert(C.isNewKey(key),key..': new key') end
end

-- Mémoire des pilotes pleine : message ; import de Content Manager : IA de cette machine seulement.
tests.LOCK_DRIVERS_FULL_209=function()
 local d=Drivers.new('')
 local max=K.driverMax; K.driverMax=2
 local ok,err=pcall(function()
  local p={levelPct=95,aggressionPct=50,caution=2}
  assert(Drivers.manual(d,'A',p) and Drivers.manual(d,'B',p),'two kept')
  assert(Drivers.manual(d,'C',p)==nil,'full: refused')
 end)
 K.driverMax=max; assert(ok,err)
 local L=require('src/lang'); local EN=require('src/lang_en')
 assert(L.drivers.full:find('%d',1,true) and EN.drivers.full:find('%d',1,true),'message in both languages')
 local ui=source('src/ui.lua')
 assert(ui:find("elseif not Drivers.manual(d,name,p) then v.driverMessage=string.format(T.full,K.driverMax) end",1,true),'message when full')
 assert(source('src/drivers.lua'):find("local base=a and a.control and not a.player",1,true),'Content Manager: local AI only')
end

-- Patinage des roues (journal) : lecture protégée ; champ absent : plus jamais essayée.
tests.LOCK_WHEEL_SLIP_GUARD_209=function()
 local snap=source('src/snapshot.lua')
 assert(snap:find("local ok,diff,ratio=pcall(wheelSlipRead,index)",1,true) and snap:find("if not ok then wheelSlipOff=true; return nil end",1,true),'protected, off after a failure')
end

-- Petits écarts attendus (niveau, agressivité, prudence) recalés avec l'horloge ; clés faites une fois.
tests.LOCK_NEAR_REBASE_209=function()
 local a=A.new()
 for _,n in ipairs(A.nearFields) do a.cars[2][n..'NearAt']=50 end
 A.rebase(a,20)
 for _,n in ipairs(A.nearFields) do assert(a.cars[2][n..'NearAt']==30,n..' re-based') end
 assert(source('src/applier.lua'):find("local key=nearKeys[name]",1,true),'key built once')
end

-- Remise du profil et clic droit : même valeur de référence ; marque « modifié » comparée à cette valeur.
tests.LOCK_RESET_BASELINE_209=function()
 local ui=source('src/ui.lua')
 assert(ui:find("local d=v and resetValue(v,view,s.key,s.defaults[view]) or s.defaults[view]",1,true),'modified mark: right-click value')
 assert(ui:find("local _,name=C.presetBaseline(e.g,view,fr and fr.track,fr and fr.length)",1,true),'profile reset: same rule as the right click')
 assert(ui:find("local dv=resetValue(v,view,s.key,s.defaults[view])",1,true),'default shown in the choice: right-click value')
end

-- Départ normal : jamais pendant le premier tour attentif ; bilan du départ : départ arrêté seulement, vrai départ.
tests.LOCK_START_SUMMARY_209=function()
 local eng=source('src/engine.lua')
 assert(eng:find("if e.startDodgeLogged==false and frame.started and e.launchStanding==true and now-math.max(e.startedAt,e.launchAt or -math.huge)>=K.sdMax then",1,true),'summary of a standing start, from the real launch')
 assert(eng:find("if style=='aggressive' then text=text..string.format(', niveau du peloton %.0f %%'",1,true),'field level for the aggressive start only')
 local J=require('src/journal')
 local text=J.english('depart: bilan apres 25 s, 3 deboitement(s) (2 fini(s), 1 abandonne(s), 0 sans place), pied garde 4.2 s (cote libre), depart agressif, niveau du peloton 104 %')
 assert(text and text:find('aggressive start',1,true) and text:find('field level 104 %',1,true),'English: '..tostring(text))
 text=J.english('depart: bilan apres 25 s, 0 deboitement(s) (0 fini(s), 0 abandonne(s), 0 sans place), pied garde 0.0 s (cote libre), depart doux')
 assert(text and text:find('soft start',1,true),'English soft: '..tostring(text))
end
return tests
