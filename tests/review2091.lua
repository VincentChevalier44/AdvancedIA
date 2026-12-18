-- Beta 2.0.9.1 (blocage d'une seconde pendant la mise à jour, signalé par le pilote le 10 décembre ; décision « copie
-- étalée ») : sauvegarde et copie de la mise à jour étalées sur plusieurs images (au plus Up.stepBudget s de copie par
-- image), mêmes garde-fous que la copie d'un coup. Vrai port (src/remote.lua) sur l'imitation de CSP
-- (tests/updatefake.lua), budget à 0 : un fichier par image. Chargé par tests/extended.lua. Noms LOCK_*_2091
-- (tests/LOCKS.md).
local Up=require('src/update')
local Remote=require('src/remote')
local Fake=require('tests/updatefake')
local tests={}
-- Installation prête (paquet téléchargé, vérifié, extrait) avec un budget de copie à 0 (un fichier par image).
local function prepared(setup)
 local f=Fake.install({stepBudget=0})
 f.app('Beta 1.33',{['tracks/spa.lua']='zones'}); f.release('Beta 1.34')
 if setup then setup(f) end
 local order={}; f.order=order
 f.onRestart=function() order[#order+1]='restartApp' end
 local p=Remote.new(function() order[#order+1]='release' end)
 local u=Up.new('Beta 1.33'); Up.start(u,p,Up.recover(p))
 Up.check(u,p,0); f.flush(); f.watch(); assert(Up.install(u,p,true)); f.flush()
 assert(u.phase=='ready','prepared: '..tostring(u.phase)..' '..tostring(u.detail))
 return f,p,u
end
local function count(f,prefix,from) local n=0; for i=(from or 1),#f.calls do if f.calls[i]:sub(1,#prefix)==prefix then n=n+1 end end; return n end
local function events(u) local out=Up.take(u,{}); local text={}; for i,e in ipairs(out) do text[i]=e[1]..' '..e[2] end; return table.concat(text,'\n') end
-- Copie étalée : plusieurs images, un fichier copié dans l'app au plus par image, rien n'est écrit dans l'app pendant la
-- sauvegarde, même résultat que la copie d'un coup (manifeste en dernier, aucun rechargement, surveillance rétablie,
-- compte rendu, démarrage surveillé, redémarrage une fois à la fin).
tests.LOCK_UPDATE_SPREAD_2091=function()
 local f,p,u
 local ok,err=pcall(function()
  f,p,u=prepared()
  local frames,saving=0,0
  repeat
   local before=#f.calls
   Up.tick(u,p,true,10+frames*0.016); frames=frames+1
   assert(count(f,'move ',before+1)<=1,'frame '..frames..': at most one file placed in the app')
   if u.phase=='saving' then saving=saving+1; assert(count(f,'move ',before+1)==0 and f.files[f.work..'/installing.txt']==nil,'saving: nothing written in the app, no marker') end
   if u.phase=='placing' then assert(f.files[f.work..'/installing.txt']~=nil,'placing: marker written') ; assert(#f.order==0,'placing: app still running') end
  until u.phase~='saving' and u.phase~='placing' or frames>200
  assert(u.phase=='restarting','end: '..tostring(u.phase)..' '..tostring(u.detail))
  assert(frames>=4 and saving>=2,'spread over frames: '..frames..' (saving '..saving..')')
  local files=f.files
  assert(files[f.root..'/AdvancedIA.lua']=='main Beta 1.34' and files[f.root..'/src/ui.lua']=='ui Beta 1.34' and Up.manifestVersion(files[f.root..'/manifest.ini'])=='Beta 1.34','new version in place')
  assert(files[f.root..'/tracks/spa.lua']=='zones','other files untouched')
  assert(f.last('move ')==f.find('move manifest.ini') and f.find('move src/ui.lua')<f.find('move AdvancedIA.lua'),'manifest last, src first')
  assert(f.reloads==0,'live reloads: '..f.reloads)
  assert(f.last('pause ')==f.last('pause false') and f.last('pause false')>f.find('move manifest.ini'),'file watching resumed after the copy')
  assert(files[f.work..'/installing.txt']==nil and files[f.work..'/updated.txt']=='update Beta 1.33 -> Beta 1.34' and files[f.work..'/boot.txt']=='Beta 1.34\n0\nBeta 1.33','marker cleared, report, watched boot')
  assert(files[f.work..'/backup/AdvancedIA.lua']=='main Beta 1.33','previous version kept')
  assert(f.order[1]=='release' and f.order[2]=='restartApp' and #f.order==2 and f.restarts==1,'released and restarted once at the end')
  local text=events(u); assert(text:find('installee',1,true) and text:find('images',1,true),text)
 end)
 if f then f.restore() end; assert(ok,err)
end
-- Surveillance des fichiers de CSP rétablie seule au bout de quatre écritures (comme CSP au bout de quelques secondes ;
-- un fichier copié = copie à côté puis mise en place, moins de quatre écritures ; la copie étalée en fait bien plus) :
-- réaffirmée à chaque tranche et à chaque fichier, aucun rechargement en direct pendant la copie étalée.
tests.LOCK_UPDATE_SPREAD_WATCH_2091=function()
 local f,p,u
 local ok,err=pcall(function()
  f,p,u=prepared(function(f) f.autoResume=4 end)
  for i=1,200 do Up.tick(u,p,true,10+i*0.016); if u.phase=='restarting' or u.phase=='failed' then break end end
  assert(u.phase=='restarting',tostring(u.phase)); assert(f.reloads==0,'live reloads: '..f.reloads)
 end)
 if f then f.restore() end; assert(ok,err)
end
-- Jeu fermé au milieu de la copie dans l'app (repère posé) : au lancement suivant, la reprise finit la copie avant tout
-- autre module ; jamais un dossier mélangé.
tests.LOCK_UPDATE_SPREAD_INTERRUPTED_2091=function()
 local f,p,u
 local ok,err=pcall(function()
  f,p,u=prepared()
  local i=0
  repeat i=i+1; Up.tick(u,p,true,10+i*0.016) until u.phase=='placing' and count(f,'move ')>=2 or i>200
  assert(u.phase=='placing' and f.files[f.work..'/installing.txt']~=nil,'interrupted while placing, marker on disk')
  assert(Up.manifestVersion(f.files[f.root..'/manifest.ini'])=='Beta 1.33','manifest not copied yet')
  -- Lancement suivant (nouvelle instance de l'app) : reprise au chargement.
  f.watch()
  local p2=Remote.new(function() end); local r=Up.recover(p2)
  assert(r and r.outcome=='completed' and r.restart,'recovered: '..tostring(r and r.outcome))
  assert(f.files[f.root..'/AdvancedIA.lua']=='main Beta 1.34' and f.files[f.root..'/src/ui.lua']=='ui Beta 1.34' and Up.manifestVersion(f.files[f.root..'/manifest.ini'])=='Beta 1.34','copy finished by the recovery')
  assert(f.files[f.work..'/installing.txt']==nil,'marker cleared')
 end)
 if f then f.restore() end; assert(ok,err)
end
-- Pilote reparti pendant la sauvegarde : copie reportée à la fin de la sauvegarde, rien n'est écrit dans l'app, aucun
-- repère ; paquet gardé (nouveau clic à l'arrêt).
tests.LOCK_UPDATE_SPREAD_DRIVE_AWAY_2091=function()
 local f,p,u
 local ok,err=pcall(function()
  f,p,u=prepared()
  Up.tick(u,p,true,10); assert(u.phase=='saving','saving started')
  for i=1,200 do Up.tick(u,p,false,10+i*0.016); if u.phase~='saving' then break end end
  assert(u.phase=='available' and not Up.copying(u),'postponed: '..tostring(u.phase))
  assert(count(f,'move ')==0 and f.files[f.work..'/installing.txt']==nil and f.files[f.root..'/AdvancedIA.lua']=='main Beta 1.33','nothing copied in the app')
  assert(events(u):find('copie reportee',1,true),'said in the log')
  assert(#f.order==0 and f.restarts==0,'no restart')
 end)
 if f then f.restore() end; assert(ok,err)
end
-- Fichier de l'app verrouillé, atteint au milieu de la copie étalée : version de départ remise en place, repère levé,
-- erreur d'écriture, aucun redémarrage (l'app continue, comme avec la copie d'un coup).
tests.LOCK_UPDATE_SPREAD_FAIL_2091=function()
 local f,p,u
 local ok,err=pcall(function()
  f,p,u=prepared(function(f) f.locked[f.root..'/AdvancedIA.lua']=true end)
  for i=1,200 do Up.tick(u,p,true,10+i*0.016); if u.phase~='saving' and u.phase~='placing' then break end end
  assert(u.phase=='failed' and u.error=='write' and u.detail=='AdvancedIA.lua',tostring(u.phase)..' '..tostring(u.error)..' '..tostring(u.detail))
  assert(f.files[f.root..'/src/ui.lua']=='ui Beta 1.33' and f.files[f.root..'/AdvancedIA.lua']=='main Beta 1.33' and Up.manifestVersion(f.files[f.root..'/manifest.ini'])=='Beta 1.33','previous version back in place')
  assert(f.files[f.work..'/installing.txt']==nil and f.restarts==0 and #f.order==0,'marker cleared, no restart')
  assert(f.last('pause ')==f.last('pause false'),'file watching resumed')
  assert(not Up.copying(u),'copy over')
 end)
 if f then f.restore() end; assert(ok,err)
end
-- Budget par défaut : 6 ms de copie au plus par image ; petite copie finie en une image (comme avant).
tests.LOCK_UPDATE_SPREAD_BUDGET_2091=function()
 assert(Up.stepBudget==0.006,'budget '..tostring(Up.stepBudget))
 local f=Fake.install({stepBudget=1})
 local ok,err=pcall(function()
  f.app('Beta 1.33'); f.release('Beta 1.34')
  local p=Remote.new(function() end); local u=Up.new('Beta 1.33'); Up.start(u,p,Up.recover(p))
  Up.check(u,p,0); f.flush(); f.watch(); assert(Up.install(u,p,true)); f.flush()
  Up.tick(u,p,true,10); assert(u.phase=='restarting' and u.frames==1,'small copy in one frame: '..tostring(u.phase)..' '..tostring(u.frames))
 end)
 f.restore(); assert(ok,err)
 assert(Up.stepBudget==0.006,'budget restored')
end
-- Course du pilote du 10 décembre (Monza, 18:14:53 : « IA hors d etat de rouler: … depannee a son stand », bilan
-- « depannages 0 ») : la demande de dépannage ne dure qu'une image, le bilan ne passe que toutes les K.statPeriod s.
-- L'applicateur compte chaque dépannage fait (une fois par demande) ; le bilan les compte tous, même entre deux passages.
tests.LOCK_RACE_STATS_TOW_2091=function()
 local F=require('tests/fixture'); local A=require('src/applier')
 local host=require('tests/host').create(true); local e,f=F.scene('J'); local a=A.new(); assert(host and A.access(a))
 a.note=function() end
 for _,cmd in ipairs(e.commands) do cmd.active=false; cmd.stopHold=false; cmd.mergeHold=false end
 local cmd=e.commands[2]; cmd.recover=true; cmd.recoverUnfit=true; cmd.recoverReason='bloquee'; cmd.recoverStill=20
 A.apply(a,f,e.commands,e.g,10); A.apply(a,f,e.commands,e.g,10.016)
 assert(cmd.recoveries==1,'applier: one tow counted for one request ('..tostring(cmd.recoveries)..')')
 -- Bilan : dépannage fait entre deux passages (demande jamais vue par le bilan).
 local r,fr=F.scene('C',4); r.startedAt=-1000
 local function run(seconds) for _=1,math.floor(seconds*60+0.5) do for i=1,4 do F.place(fr,i,i*500,180) end; F.tick(r,fr,1/60) end end
 run(2)
 local t=r.raceStats
 assert(t.started and t.towed==0,'no tow yet')
 r.commands[3].recoveries=(r.commands[3].recoveries or 0)+1
 run(1)
 assert(t.towed==1,'tow between two passes counted ('..t.towed..')')
 run(1)
 assert(t.towed==1,'counted once')
 fr.finished=true; F.tick(r,fr,1/60)
 local found=false
 for k=1,r.log.limit do local row=r.log[k]; if row and row.message and row.message:find('depannages 1, abandons',1,true) then found=true end end
 assert(t.done and found,'summary: depannages 1')
end
-- Plantages « ODE INTERNAL ERROR 1 / row1_norm_fault » signalés le 10 décembre (deux joueurs, depuis la 2.0.8) :
-- chaque déplacement d'une voiture vérifié puis écrit au journal (vidé dans la même image) ; pose refusée près d'une
-- autre voiture, sans direction de trajectoire ou sur des valeurs non finies ; recalage refusé presque à la verticale ;
-- un refus écrit au plus toutes les K.moveRefuseLog s.
tests.LOCK_MOVE_GUARDS_2091=function()
 local F=require('tests/fixture'); local A=require('src/applier'); local K=require('src/config').K
 local host=require('tests/host').create(true); local e,f=F.scene('J'); local a=A.new(); assert(host and A.access(a))
 host.sim.trackLengthM=f.length
 local notes={}; a.note=function(level,text) notes[#notes+1]=level..' '..text end
 local function count(text) local n=0; for _,line in ipairs(notes) do if line:find(text,1,true) then n=n+1 end end return n end
 for _,cmd in ipairs(e.commands) do cmd.active=false; cmd.stopHold=false; cmd.mergeHold=false end
 local cmd=e.commands[2]; local index=f.cars[2].index
 -- Autre voiture sur le point visé : refus, rien d'écrit à CSP.
 F.place(f,3,0.5*f.length,0,0); f.cars[3].y=0
 cmd.place=0.5; cmd.placeFor='t1'
 A.apply(a,f,e.commands,e.g,10)
 assert(count('WARN deplacement refuse: pose de')==1 and count('(voiture trop proche)')==1 and host.positions[index]==nil,'car on the spot: refused')
 -- Place libre : posée, ligne écrite avant, journal à vider.
 F.place(f,3,0.5*f.length+80,0,0); a.flushNow=false
 A.apply(a,f,e.commands,e.g,12.1)
 assert(host.positions[index]~=nil and count('INFO deplacement: pose de')==1 and a.flushNow==true,'free spot: placed, line written, journal flushed')
 -- Pose vue sur la voiture (saut lu par l'instantané) : vérification close, les poses suivantes restent permises.
 f.cars[2].teleport=true; A.apply(a,f,e.commands,e.g,12.2); f.cars[2].teleport=false
 assert(not a.poseBroken,'seen placing: still allowed')
 -- Trajectoire sans direction au point visé.
 local was=ac.trackProgressToWorldCoordinate
 local ok,err=pcall(function()
  ac.trackProgressToWorldCoordinate=function() return vec3(0,0,5000) end
  host.positions[index]=nil; cmd.placeFor='t2'
  A.apply(a,f,e.commands,e.g,20)
  assert(host.positions[index]==nil and count('(trajectoire sans direction)')==1,'no direction: refused')
  ac.trackProgressToWorldCoordinate=function() return vec3(0/0,0,0) end
  cmd.placeFor='t3'; A.apply(a,f,e.commands,e.g,23)
  assert(host.positions[index]==nil and count('(valeurs non finies)')==1,'non-finite point: refused')
  cmd.placeFor='t4'; A.apply(a,f,e.commands,e.g,26)
  assert(host.positions[index]==nil and count('(valeurs non finies)')==1,'same refusal written once per '..K.moveRefuseLog..' s')
 end)
 ac.trackProgressToWorldCoordinate=was; assert(ok,err)
 -- Recalage sur la grille : direction presque verticale refusée, direction à plat écrite.
 cmd.place=-1
 local writes=host.positionWrites or 0
 cmd.gridSnap={id=7,x=0,y=0,z=100,lx=0,ly=1,lz=0}; A.apply(a,f,e.commands,e.g,30)
 assert((host.positionWrites or 0)==writes and count('WARN deplacement refuse: recalage de')==1,'vertical direction: refused')
 cmd.gridSnap={id=8,x=0,y=0,z=100,lx=1,ly=0,lz=0}; A.apply(a,f,e.commands,e.g,31)
 assert((host.positionWrites or 0)==writes+1 and count('INFO deplacement: recalage de')==1,'flat direction: aligned')
 -- Renvoi au stand : ligne écrite avant l'appel.
 cmd.gridSnap=nil; cmd.recover=true; cmd.recoverReason='bloquee'; cmd.recoverStill=20; a.flushNow=false
 A.apply(a,f,e.commands,e.g,32)
 assert(count('ramenee a son stand (depannage,')==1 and a.flushNow==true,'tow: line written, journal flushed')
end
-- Journaux d'un joueur du 10 décembre (deux plantages « ODE INTERNAL ERROR 1 », ancien CSP) : « repose en piste
-- demandee » jamais suivie de « reposee en piste », plantage 6 à 28 s plus tard ; l'app reposait toutes les 2 s pendant
-- 20 s. Chez le pilote : 99 reposes sur 99 vues dès la première pose. Décision du pilote (questionnaire du 10 décembre) :
-- une seule pose par demande ; pose jamais vue : plus aucune pose jusqu'au prochain lancement.
tests.LOCK_POSE_ONCE_2091=function()
 local F=require('tests/fixture'); local A=require('src/applier'); local K=require('src/config').K
 local host=require('tests/host').create(true); local e,f=F.scene('J'); local a=A.new(); assert(host and A.access(a))
 host.sim.trackLengthM=f.length
 local notes={}; a.note=function(level,text) notes[#notes+1]=level..' '..text end
 local function count(text) local n=0; for _,line in ipairs(notes) do if line:find(text,1,true) then n=n+1 end end return n end
 for _,cmd in ipairs(e.commands) do cmd.active=false; cmd.stopHold=false; cmd.mergeHold=false end
 local cmd=e.commands[2]
 local writes=host.positionWrites or 0
 -- Même demande tenue 20 s (repose du joueur : jeton inchangé, voiture jamais déplacée) : une seule écriture.
 cmd.place=0.5; cmd.placeFor='rejoin2.7'
 A.apply(a,f,e.commands,e.g,10)
 assert((host.positionWrites or 0)==writes+1 and count('INFO deplacement: pose de')==1,'first request: one placing')
 assert(not a.poseBroken and count('jamais vue')==0,'not judged before '..K.placeVerify..' s')
 for now=10.5,30,0.5 do A.apply(a,f,e.commands,e.g,now) end
 assert((host.positionWrites or 0)==writes+1,'same request: never placed again ('..((host.positionWrites or 0)-writes)..' writes)')
 assert(a.poseBroken and count('WARN deplacement: pose de')==1 and count('jamais vue sur la voiture')==1,'unseen placing: written once, placing stopped')
 -- Nouvelle demande (autre incident) : refusée, rien d'écrit à CSP.
 cmd.placeFor='rejoin2.8'; A.apply(a,f,e.commands,e.g,40)
 assert((host.positionWrites or 0)==writes+1 and count('(pose jamais vue plus tot)')==1,'later request: refused')
 -- Pose vue (autre applicateur) : jamais coupée.
 local b=A.new(); assert(A.access(b)); b.note=function() end
 local w2=host.positionWrites or 0
 cmd.placeFor='rejoin2.9'; A.apply(b,f,e.commands,e.g,50)
 f.cars[2].x=f.cars[2].x+60; A.apply(b,f,e.commands,e.g,50.3)
 for now=50.5,60,0.5 do A.apply(b,f,e.commands,e.g,now) end
 assert(not b.poseBroken and (host.positionWrites or 0)==w2+1,'seen placing: allowed, written once')
end
-- Journée circuit à la Nordschleife du 11 décembre (63 cessions, 13 passages ; côte à côte 10 à 14 s en virage, cible
-- sans limite ni levée de pied, puis 180 s sans nouvel essai) ; décision du pilote du même jour : hors course, voiture
-- écartée et attaquant engagé à sa hauteur : levée de pied aussi en virage ; attaquant encore derrière : rien en virage.
tests.LOCK_YIELD_BESIDE_LIFT_2091=function()
 local F=require('tests/fixture'); local E=require('src/engine'); local K=require('src/config').K
 local function run(behind,line)
  local e,f=F.scene('J',4); e.g.offsetSign=-1; e.g.sideSign=-1; E.changed(e)
  for i=1,4 do f.cars[i].sideDot=-1 end
  local s,fs=e.states[2],e.states[3]; local start=e.time-1
  local low=math.huge
  for k=1,4*60 do
   s.state='YIELD_HOLD'; s.target=3; s.targetSide=1; s.followers[3]=true; s.yieldStart=start; s.holdUntil=e.time+60; s.yieldDetection=100; s.yieldMargin=5
   s.yieldBlue=false; s.offset=0.3; s.base=0; s.yieldLine=line==true
   fs.state='OVT_HOLD'; fs.target=2; fs.targetSide=-1; fs.passStartAt=e.time; fs.passMinGap=10; fs.passName='x'; fs.passProgRef=10; fs.passProgTime=0; fs.abortSlow=0; fs.passStall=0; fs.lastPassTarget=2
   F.place(f,1,-5000,0); F.place(f,2,0,110); F.place(f,3,behind and -14.4 or -2,112,-2.5); F.place(f,4,3000,100)
   f.cars[2].yawRate=0.6 -- virage (indice de virage recalculé par le moteur depuis le lacet)
   s.nextPerception=0
   F.tick(e,f,1/60)
   if k>30 and k<=90 then low=math.min(low,e.commands[2].level); assert(e.frame.cars[2].corner<e.p.cornerMin,'in a corner') end
  end
  local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('leve aussi le pied en virage',1,true) then n=n+1 end end
  return low,(e.stats.yieldBesideLift or 0),n,e
 end
 local base=require('tests/fixture').scene('J',4).commands[2].level
 local low,t,n=run(false)
 assert(t>0.5 and n==1,'alongside in a corner: lift ('..t..' s), one line ('..n..')')
 local lowBehind,tb,nb=run(true)
 assert(tb==0 and nb==0,'still behind in a corner: no lift ('..tb..' s)')
 assert(low<lowBehind-0.02,'level lower alongside ('..low..') than with the attacker behind ('..lowBehind..')')
 local _,tl=run(false,true)
 assert(tl==0,'yield on the line: never ('..tl..' s)')
 assert(K.yieldBesideLift==true,'constants')
end
-- Même journée : « depassement suspendu ... apres 2 echecs (sans progres), plus de tentative pendant 180 s » ; décision du
-- pilote : nouvel essai au bout de 60 s. Hors course, échec sans progrès : au plus K.passIgnoreMaxStall s ; « cible plus
-- rapide » (boucle de la 1.54) et la course : inchangés.
tests.LOCK_PASS_STALL_WAIT_2091=function()
 local F=require('tests/fixture'); local E=require('src/engine'); local K=require('src/config').K
 assert(K.passIgnoreMaxStall==60 and K.passIgnoreMax==600)
 -- IA 2 engagée sur la voiture 3, 12 m devant à la même allure (aucun terrain gagné) : abandon « sans progrès ».
 local function fail(profile,count,faster,noYield)
  local e,f=F.scene(profile,3,function(p) p.startDelay=0; p.startRelax=0; p.blueFlagEnabled=false end); F.tick(e,f,0.2)
  F.place(f,1,-5000,100); F.place(f,2,0,100); F.place(f,3,16.4,faster and 108 or 100)
  local s=e.states[2]
  s.state='OVT_IN'; s.reason='pass'; s.since=e.time; s.target=3; s.targetSide=1; s.passStartAt=e.time; s.passMinGap=12; s.passGap0=12; s.passName='Cible'
  s.abortSlow=0; s.passStall=0; s.passAlongside=false; s.passProgRef=12; s.passProgTime=0; s.lastPassTarget=3; s.nextPerception=0
  s.passIgnore=3; s.passIgnoreCount=count; s.passIgnoreUntil=e.time+100
  local t=0
  while t<30 do if noYield then s.passYielded=false end; F.place(f,3,16.4+(faster and t*8/3.6 or 0),faster and 108 or 100); s.nextPerception=0; local r=s.reason; F.tick(e,f,1/60); t=t+1/60; if s.passIgnoreCount~=count then return (s.state=='OVT_OUT' and s.reason or r),s.passIgnoreUntil-e.time,s.passIgnoreCount end end
  return 'none',0,count
 end
 local function near(a,b) return math.abs(a-b)<1 end
 local why,hold,n=fail('J',1)
 assert(n==2 and why~='abort_slow' and near(hold,K.passIgnoreMaxStall),'track day, 2nd failure without progress: '..tostring(why)..', '..hold..' s')
 why,hold=fail('P',2); assert(why~='abort_slow' and why~='none' and near(hold,K.passIgnoreMaxStall),'practice, 3rd failure: '..hold..' s')
 why,hold=fail('J',0); assert(why~='abort_slow' and why~='none' and near(hold,K.passIgnore),'first failure unchanged: '..hold..' s')
 -- Échec sans cession de la cible pendant la tentative (drapeau effacé à chaque image) : attente de la 1.54, jamais 60 s.
 local _,holdN,nN=fail('J',1,false,true); assert(nN==2 and near(holdN,K.passIgnore*K.passIgnoreGrowth),'target never yielding: the 1.54 wait ('..holdN..' s)')
 why,hold=fail('J',1,true); assert(why=='abort_slow' and near(hold,K.passIgnore*K.passIgnoreGrowth),'target faster: the 1.54 wait is kept ('..tostring(why)..', '..hold..' s)')
end
-- Demande du pilote du 11 décembre (journée circuit à deux modèles reconnue en une seule classe) : classe choisie par
-- modèle de la session ; le motif écrit reconnaît ce modèle et gagne sur les motifs qui le reconnaissaient avant.
tests.MODEL_CLASS_SELECTOR_2091=function()
 local C=require('src/config'); local K=C.K
 assert(C.modelKey('ks_porsche_911_gt3_r_2016')=='ks_porsche_911_gt3_r_2016')
 assert(C.modelKey('RSS Formula.Hybrid 2026')=='formula','longest legal run, lower case: '..tostring(C.modelKey('RSS Formula.Hybrid 2026')))
 assert(#C.modelKey(string.rep('a',50))==K.maxPatternLength and C.modelKey('...')==nil and C.modelKey(nil)==nil)
 local function cls(text,id) return C.modelClass((C.patterns(text)),id) end
 local t=C.setModelClass('','bmw_m4_gt3',1); assert(t=='bmw_m4_gt3:1' and cls(t,'bmw_m4_gt3')==1)
 t=C.setModelClass(t,'bmw_m4_gt4',2); assert(cls(t,'bmw_m4_gt3')==1 and cls(t,'bmw_m4_gt4')==2,t)
 -- Modèle dont le dossier contient celui d'un autre : chacun garde sa classe, dans les deux ordres de choix.
 local a,b='gt3_r','gt3_r_2016'
 local t1=C.setModelClass(C.setModelClass('',a,1),b,2); local t2=C.setModelClass(C.setModelClass('',b,2),a,1)
 for _,x in ipairs({t1,t2}) do assert(cls(x,a)==1 and cls(x,b)==2,x) end
 -- Un motif libre plus large qui le reconnaissait avant : le choix du modèle gagne ; AUTO le rend au motif libre.
 t=C.setModelClass('gt3:3','bmw_m4_gt3',1); assert(cls(t,'bmw_m4_gt3')==1 and cls(t,'audi_r8_gt3')==3,t)
 t=C.setModelClass(t,'bmw_m4_gt3',nil); assert(t=='gt3:3',t)
 assert(C.setModelClass('','x_car',nil)=='','auto on an empty list')
 -- Plus de place, texte libre invalide : refusé, rien de changé.
 local full={}; for i=1,K.maxPatterns do full[i]='m'..i..':1' end; full=table.concat(full,',')
 local r,why=C.setModelClass(full,'other_car',2); assert(r==nil and why=='full')
 r=C.setModelClass(full,'m3',2); assert(r and cls(r,'m3')==2,'changing a model already listed is never refused')
 r,why=C.setModelClass('bad text!','car',1); assert(r==nil and why=='invalid')
end
-- Course du pilote du 11 décembre : trois IA sorties en doublant (décalage voulu 1,00, atteint 1,1 à 3,8 m) dans une
-- courbe prise vers 290 km/h ; décision du pilote : « dépassement rendu avant ». Courbe vue par Snapshot.turnInfo :
-- braquage à 120 m, 0,5 rad. Pas encore à côté : retour vers sa ligne ; à côté : côté gardé, niveau en moins ;
-- sous K.passCornerKmh ou sans courbe : rien ; une ligne au journal.
tests.LOCK_PASS_CORNER_2091=function()
 local F=require('tests/fixture'); local E=require('src/engine'); local K=require('src/config').K
 local Snapshot=require('src/snapshot')
 assert(K.passCorner==true and K.passCornerKmh==180 and K.passCornerTurnMin==0.35 and K.passCornerLift==0.06,'constants')
 local ti=Snapshot.turnInfo
 local function run(kmh,corner,hold)
  Snapshot.turnInfo=function() if corner then return 1,120,0.5 end return 0,nil,0 end
  local e,f=F.scene('C',4); e.g.offsetSign=-1; e.g.sideSign=-1; E.changed(e)
  for i=1,4 do f.cars[i].sideDot=-1 end
  local s=e.states[2]; s.offset=0.5
  local lowLevel=math.huge
  for k=1,60 do
   s.state=hold and 'OVT_HOLD' or 'OVT_IN'; s.reason='pass'; s.target=3; s.targetSide=1; s.base=0; s.passStartAt=e.time; s.passMinGap=12; s.passGap0=12; s.passName='Cible'
   s.abortSlow=0; s.passStall=0; s.passAlongside=hold==true; s.alongside=hold==true; s.passProgRef=12; s.passProgTime=0; s.lastPassTarget=3; s.restUntil=0
   F.place(f,1,-5000,100); F.place(f,2,0,kmh); F.place(f,3,hold and 1 or 14,kmh,hold and -3 or 0); F.place(f,4,4000,100)
   s.nextPerception=0
   F.tick(e,f,1/60)
   if k>20 then lowLevel=math.min(lowLevel,e.commands[2].level) end
  end
  local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('avant une courbe rapide',1,true) then n=n+1 end end
  return s.offset,lowLevel,n,e
 end
 local ok,err=pcall(function()
  local offC,_,nC=run(290,true)
  local offS=run(290,false)
  local offL=run(150,true)
  assert(offC<0.4 and offS>0.45,'not yet beside: back toward its line before the corner ('..offC..' vs '..offS..' without a corner)')
  assert(offL>0.45,'below K.passCornerKmh: nothing ('..offL..')')
  assert(nC==1,'one log line ('..nC..')')
  local offH,levH=run(290,true,true)
  local offH0,levH0=run(290,false,true)
  assert(math.abs(offH-offH0)<0.05,'beside: never a lateral move ('..offH..' / '..offH0..')')
  assert(levH<levH0*(1-K.passCornerLift*0.5),'beside: level lowered ('..levH..' vs '..levH0..')')
 end)
 Snapshot.turnInfo=ti
 assert(ok,err)
end
-- Même course : les IA sortaient à 70-200 m de l'endroit où elles perdaient l'arrière ; le point difficile était posé
-- là où elles s'arrêtaient (plafond en plein virage). Décision du pilote : zone placée au début de la dérive.
tests.LOCK_ONSET_SPOT_2091=function()
 local I=require('src/incidents'); local K=require('src/config').K
 assert(K.onsetZones==true and K.onsetDeg==8 and K.onsetMaxBack==400)
 local L=25221
 local t={log={limit=0},cars={}}
 local logged={}
 local c={onsetAt=10,onsetSpline=16180/L}
 local a={spline=16320/L}
 -- note() écrit au journal de t : journal factice
 local U=require('src/util'); local lg=U.newLog and U.newLog(50) or {limit=50,n=0}
 t.log=lg
 local spot=I.onsetSpot(t,c,a,L,14,5)
 assert(math.abs(spot*L-16180)<1,'start of the slide kept ('..spot*L..')')
 assert(math.abs(I.onsetSpot(t,c,a,L,10+K.onsetRecent+1,5)*L-16320)<1,'too old: where the car is')
 c.onsetSpline=15700/L; assert(math.abs(I.onsetSpot(t,c,a,L,14,5)*L-16320)<1,'too far back: where the car is')
 c.onsetSpline=16330/L; assert(math.abs(I.onsetSpot(t,c,a,L,14,5)*L-16320)<1,'ahead of the car: where the car is')
 c.onsetAt=nil; assert(I.onsetSpot(t,c,a,L,14,5)==a.spline,'no slide: where the car is')
end
-- Même course (deux classes) : six voitures de la classe la plus rapide sorties au même endroit, l'autre classe à l'aise ;
-- décision du pilote : zone par classe après deux sorties d'une même classe, -5 %, puis -10 %, au plus -15 % ; les autres
-- classes jamais ralenties ; course d'une seule classe : la règle d'avant (trois voitures).
tests.LOCK_CLASS_SPOT_2091=function()
 local I=require('src/incidents'); local K=require('src/config').K
 assert(K.hotspotClassCount==2 and K.classDangerPct[1]==0.05 and K.classDangerPct[2]==0.10 and K.classDangerPct[3]==0.15)
 local L=25221
 local function fresh() local t=I.new(); t.flatFleet=nil; return t end
 local t=fresh()
 I.hotspotNote(t,16180/L,L,100,2,false,nil,1)
 assert(t.hotspotN==0,'one car: nothing')
 I.hotspotNote(t,16200/L,L,130,5,false,nil,2)
 assert(t.hotspotN==0,'one car of each class: nothing')
 -- (trois voitures au même endroit, toutes classes, armeraient le point de toujours : la suite le vérifie à part)
 t=fresh(); I.hotspotNote(t,16180/L,L,100,2,false,nil,1); I.hotspotNote(t,18000/L,L,130,5,false,nil,2)
 I.hotspotNote(t,16190/L,L,160,7,false,nil,1)
 assert(t.hotspotN==1 and t.hotspots[1].class==1,'two cars of class 1: spot for class 1')
 assert(t.hotspotArmedN==nil or t.hotspotArmedN==0,'never kept for the circuit')
 local at=16100/L
 assert(math.abs(I.dangerCut(t,at,L,170,false,1)-0.05)<1e-9 and I.dangerCut(t,at,L,170,false,2)==0 and I.dangerCut(t,at,L,170,false,nil)==0,'class 1 only, -5 %')
 assert(I.nearHotspot(t,16190/L,L,170,1)==true and I.nearHotspot(t,16190/L,L,170,2)==false,'difficult spot for class 1 only')
 I.hotspotNote(t,16185/L,L,200,4,false,nil,1); assert(math.abs(I.dangerCut(t,at,L,210,false,1)-0.10)<1e-9,'raised to -10 %')
 I.hotspotNote(t,16185/L,L,220,6,false,nil,1); I.hotspotNote(t,16185/L,L,230,9,false,nil,1)
 assert(math.abs(I.dangerCut(t,at,L,240,false,1)-0.15)<1e-9 and t.hotspotN==1,'at most -15 %')
 -- Relecture du 14 décembre : voitures arrêtées derrière le même accident (même chaîne) : le niveau ne monte qu'une fois.
 t=fresh(); I.hotspotNote(t,16180/L,L,100,2,false,nil,1); I.hotspotNote(t,16190/L,L,160,7,false,nil,1)
 I.hotspotNote(t,16185/L,L,200,4,false,77,1); I.hotspotNote(t,16186/L,L,201,6,false,77,1); I.hotspotNote(t,16187/L,L,202,9,false,77,1)
 assert(math.abs(I.dangerCut(t,at,L,210,false,1)-0.10)<1e-9,'three cars of one chain: raised once ('..I.dangerCut(t,at,L,210,false,1)..')')
 -- Points par classe et points de toutes classes comptés à part : des points de classe ne prennent pas la place des autres.
 t=fresh(); local Lshort=3000
 for k=1,3 do local z=(200+k*700)/Lshort; I.hotspotNote(t,z,Lshort,100+k,10+k,false,nil,1); I.hotspotNote(t,z,Lshort,101+k,20+k,false,nil,1) end
 local classSpots=I.spotCount(t,true)
 I.hotspotNote(t,2900/Lshort,Lshort,300,30,false,nil,1); I.hotspotNote(t,2900/Lshort,Lshort,301,31,false,nil,2); I.hotspotNote(t,2900/Lshort,Lshort,302,32,false,nil,2)
 assert(classSpots>=1 and I.spotCount(t,false)==1,'class spots never use up the budget of the all-class spots ('..classSpots..' class, '..I.spotCount(t,false)..' plain)')
 -- Tour 3 de la relecture : deux incidents de classe 1 arment son point ; deux autres sont pris par lui ; un incident
 -- d'une autre classe au même endroit n'arme alors PAS le point de toutes classes (les autres classes ne sont pas
 -- ralenties pour les incidents de la classe 1).
 t=fresh()
 I.hotspotNote(t,16180/L,L,100,2,false,nil,1); I.hotspotNote(t,16190/L,L,160,7,false,nil,1)
 I.hotspotNote(t,16185/L,L,200,4,false,nil,1); I.hotspotNote(t,16186/L,L,220,6,false,nil,1)
 I.hotspotNote(t,16188/L,L,240,9,false,nil,2)
 assert(I.spotCount(t,true)==1 and I.spotCount(t,false)==0 and I.dangerCut(t,at,L,250,false,2)==0,'incidents taken by the class spot never arm the all-class spot ('..I.spotCount(t,false)..')')
 -- Et l'inverse : des points de toutes classes au plafond du tour ne prennent pas la place d'un point de classe.
 t=fresh()
 for k=1,3 do local z=(200+k*700)/Lshort; for c=1,3 do I.hotspotNote(t,z,Lshort,100+k*10+c,10*k+c,false,nil,c) end end
 local plain=I.spotCount(t,false)
 I.hotspotNote(t,2900/Lshort,Lshort,300,40,false,nil,4); I.hotspotNote(t,2900/Lshort,Lshort,301,41,false,nil,4)
 assert(plain==3 and I.spotCount(t,true)==1,'all-class spots at their budget: a class spot still arms ('..plain..' plain, '..I.spotCount(t,true)..' class)')
 -- Une seule classe (cls nil) : deux voitures ne suffisent pas, trois arment le point de toujours (toutes classes).
 t=fresh()
 I.hotspotNote(t,16180/L,L,100,2,false,nil,nil); I.hotspotNote(t,16190/L,L,130,7,false,nil,nil)
 assert(t.hotspotN==0,'single class: two cars are not enough')
 I.hotspotNote(t,16185/L,L,160,4,false,nil,nil)
 assert(t.hotspotN==1 and t.hotspots[1].class==nil and math.abs(I.dangerCut(t,at,L,170,false,nil)-I.DK.dangerPct[1])<1e-9,'single class: the rule of before')
 -- Multi-classe : trois voitures de classes mélangées au même endroit : le point de toujours, pour toutes les classes.
 t=fresh(); I.hotspotNote(t,16180/L,L,100,2,false,nil,1); I.hotspotNote(t,16200/L,L,130,5,false,nil,2); I.hotspotNote(t,16190/L,L,160,7,false,nil,1)
 assert(t.hotspotN==1 and t.hotspots[1].class==nil and I.dangerCut(t,at,L,170,false,2)>0,'mixed classes, three cars: spot for every class')
end
-- Même course, enchaînement réel : la voiture dérive à 200 km/h, puis s'arrête 150 m plus loin : le lieu retenu pour les
-- zones est celui de la dérive (ligne au journal) ; une voiture arrêtée sans dérive : là où elle est.
tests.LOCK_ONSET_FEED_2091=function()
 local F=require('tests/fixture'); local E=require('src/engine')
 local e,f=F.scene('C',3); E.changed(e); f.started=true; F.tick(e,f,0.2)
 for i=1,3 do f.cars[i].lap=3 end
 F.place(f,1,-5000,150); F.place(f,3,6000,150)
 for k=1,30 do F.place(f,2,1000+k*0.5,200); f.cars[2].lap=3; f.cars[2].slip=12; F.tick(e,f,1/60) end
 f.cars[2].slip=0
 for k=1,8*60 do F.place(f,2,1150,0); f.cars[2].lap=3; F.place(f,1,-5000,150); F.place(f,3,6000,150); F.tick(e,f,1/60) end
 local hit,other=0,0
 for k=1,e.log.limit do local r=e.log[k]; if r and r.message then
  if r.message:find('incident: lieu retenu pour les zones 1000 m',1,true) or r.message:find('incident: lieu retenu pour les zones 1001 m',1,true) then hit=hit+1
  elseif r.message:find('lieu retenu pour les zones',1,true) then other=other+1 end end end
 assert(hit==1 and other==0,'start of the slide kept ('..hit..', '..other..')')
 -- Relecture du 14 décembre : voiture qui fait un écart puis s'arrête derrière cet accident (même chaîne) : l'endroit où
 -- elle est, jamais son écart.
 for k=1,30 do F.place(f,2,1150,0); F.place(f,3,1050+k*0.5,150); f.cars[2].lap=3; f.cars[3].lap=3; f.cars[3].slip=12; F.tick(e,f,1/60) end
 f.cars[3].slip=0
 for k=1,8*60 do F.place(f,2,1150,0); F.place(f,3,1090,0,2.5); F.place(f,1,-5000,150); f.cars[2].lap=3; f.cars[3].lap=3; F.tick(e,f,1/60) end
 local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('lieu retenu pour les zones',1,true) then n=n+1 end end
 assert(n==1 and e.incidents.cars[3].incident==true,'follower stopped behind the accident: no slide point kept ('..n..')')
end
-- Même joueur (profil Course choisi à la main pendant les qualifications : six stop-and-go de course donnés en
-- qualifications) : contacts du joueur jugés seulement en vraie séance de course.
tests.LOCK_SANCTIONS_RACE_ONLY_2091=function()
 local F=require('tests/fixture'); local E=require('src/engine'); local S=require('src/sanctions')
 local function contacts(sessionType)
  local e,f=F.scene('C',3); e.profiles.C.section_sanctions=true; e.profiles.C.sanPlayerContact=true; E.changed(e)
  f.type=sessionType; e.g.autoProfile=false; e.g.manualProfile='C'; F.tick(e,f,0.2)
  assert(e.profile=='C','Race profile picked by hand')
  local c=e.sanctions.cars[1]; local before=c.contacts
  S.contact(e.sanctions,e,f,1,true,{},e.time)
  return c.contacts-before
 end
 assert(contacts(3)==1,'race: the player contact is judged')
 assert(contacts(2)==0 and contacts(1)==0,'qualifying or practice with the Race profile: never a race sanction')
end
-- Journal d'un joueur (12 décembre) : course de 20 tours, usure ~3 % par tour, seuil de 30 %, perte d'un arrêt apprise
-- 15,2 s, tous les arrêts pour les pneus aux tours 10 à 14 ; décisions du pilote du 14 décembre : fin de course calculée
-- (gain des pneus neufs d'ici l'arrivée sous la perte d'un arrêt : pas d'arrêt ; usure maximale jamais dépassée ; perte
-- de repli si elle n'est pas apprise) et seuil adapté à l'usure mesurée (au plus le double du réglage).
tests.LOCK_END_WEAR_2091=function()
 local F=require('tests/fixture'); local E=require('src/engine'); local K=require('src/config').K; local Strategy=require('src/strategy')
 assert(K.endWearCalc==true and K.wearAdapt==true and K.wearAdaptRef==0.015 and K.wearAdaptMax==2 and K.wearAdaptCap==0.6 and K.endPitLossFallback==25 and K.endWearFinishMax==0.8 and K.endWearFinishMax<K.strategyWearMax and K.wearRaceMult==1.8)
 local function run(o)
  local e,f=F.scene('C',4)
  e.profiles.C.strategyEnabled=true; e.profiles.C.strategyTyreWearPct=30; e.profiles.C.wearPace=o.wearPace==true; E.changed(e)
  f.sessionLaps=o.laps or 20; f.leaderLaps=o.lap; f.timedRace=false; f.sessionMinutes=0; f.started=true
  for i=1,f.count do f.cars[i].lap=o.lap; F.place(f,i,(i-1)*500,200); f.cars[i].lap=o.lap end
  e.strategy.wearTrust='trusted'
  local pl=e.pitloss; pl.laneTime=o.lane or 22; pl.frac=0.08; pl.samples=1; pl.known=o.unknown~=true
  for i=1,f.count do e.pits.cars[i].lapTime=90 end
  local a=f.cars[2]; a.wearKnown=true; a.tyreWear={o.wear,o.wear,o.wear,o.wear}; a.tyreKm={10,10,10,10}; a.tyreTemp={90,90,90,90}; a.tyreOptimum={90,90,90,90}
  a.maxFuel=110; a.fuel=100; a.fuelPerLap=2
  e.states[2].persona.strategyRisk=0.5
  F.tick(e,f,1/60)
  local c=e.strategy.cars[2]; c.lap=o.lap-1; c.lapWear=o.wear-0.03; c.wearRate=0.03; c.wearLaps=3; c.planned=false
  local keepCalc,keepAdapt=K.endWearCalc,K.wearAdapt
  if o.noCalc then K.endWearCalc=false end; if o.noAdapt then K.wearAdapt=false end
  local ok,err=pcall(function() Strategy.update(e.strategy,e,f,e.time,1/60) end)
  K.endWearCalc,K.wearAdapt=keepCalc,keepAdapt
  assert(ok,err)
  local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('reste en piste jusqu a l arrivee',1,true) then n=n+1 end end
  return c,n
 end
 -- Avant (ni calcul ni seuil adapté) : un arrêt au tour 12 (33 %).
 local c=run({lap=12,wear=0.33,noCalc=true,noAdapt=true}); assert(c.stops==1,'rule of before: one stop ('..tostring(c.stops)..')')
 -- Fin de course calculée seule : 8 tours, gain sous 15 s perdus : pas d'arrêt, une ligne.
 local n; c,n=run({lap=12,wear=0.33,noAdapt=true}); assert(c.stops==0 and n==1,'end of race worked out: stays out ('..tostring(c.stops)..', '..n..')')
 -- Arrêt peu coûteux (perte de 2 s) : l'arrêt reste.
 c,n=run({lap=12,wear=0.33,noAdapt=true,lane=9.2}); assert(c.stops==1 and n==0,'cheap stop: kept')
 -- Perte inconnue : repli K.endPitLossFallback s : pas d'arrêt.
 c=run({lap=12,wear=0.33,noAdapt=true,unknown=true}); assert(c.stops==0,'unknown loss: fallback')
 -- Usure maximale atteinte avant l'arrivée : l'arrêt reste, quoi qu'il en coûte.
 c=run({lap=12,wear=0.85,noAdapt=true,lane=70}); assert(c.stops==1,'hard wear bound: the stop stays even when it costs more than it gains')
 -- Relecture du 14 décembre : usure prévue à l'arrivée au-delà de K.endWearFinishMax (30 tours à 3 % : 93 %) : l'arrêt
 -- reste, même très coûteux ; sans cette borne, la voiture finissait à 93 % d'usure.
 c=run({laps=31,lap=1,wear=0.03,noAdapt=true,lane=70}); assert(c.stops>=1,'finish wear over the bound: the stop stays ('..tostring(c.stops)..')')
 local keepMax=K.endWearFinishMax; K.endWearFinishMax=2; local okM,cM=pcall(run,{laps=31,lap=1,wear=0.03,noAdapt=true,lane=70}); K.endWearFinishMax=keepMax
 assert(okM and cM.stops==0,'(without the bound it would stay out)')
 -- Rythme selon l'usure réglé : la perte de rythme pèse K.wearRaceMult fois plus en course (src/wear.lua) : le même arrêt
 -- (13,4 s gagnés × 1,8, plafonné comme le rythme appliqué : 18,7 s pour 14,8 s perdus) redevient rentable ; avec la
 -- perte de repli de 25 s, non.
 c=run({lap=12,wear=0.33,noAdapt=true,wearPace=true}); assert(c.stops==1,'wear pace on: the gain counts as in the race, the stop is worth it')
 c=run({lap=12,wear=0.33,noAdapt=true,wearPace=true,unknown=true}); assert(c.stops==0,'wear pace on, fallback loss: stays out')
 -- Tour 2 de la relecture : gain plafonné comme le rythme appliqué (K.wearRaceMaxLoss par tour) : 18,7 s et non 24,2 s ;
 -- un arrêt qui coûte entre les deux n'est plus jugé rentable.
 c=run({lap=12,wear=0.33,noAdapt=true,wearPace=true,lane=29}); assert(c.stops==0,'gain capped like the applied pace: the stop is not worth it')
 local keepCap=K.wearRaceMaxLoss; K.wearRaceMaxLoss=math.huge; local okC,cC=pcall(run,{lap=12,wear=0.33,noAdapt=true,wearPace=true,lane=29}); K.wearRaceMaxLoss=keepCap
 assert(okC and cC.stops==1,'(without the cap it would stop)')
 -- Seuil adapté seul : 3 % par tour, deux fois 1,5 % : seuil doublé (60 %) : pas d'arrêt au tour 12.
 c=run({lap=12,wear=0.33,noCalc=true}); assert(c.stops==0,'threshold adapted to the measured wear')
end
-- Journal d'un joueur (13 décembre, zigzags) : une IA à droite, au milieu, à gauche, puis cession à droite en 30 s ;
-- décision du pilote du 14 décembre : côté tenu 6 s (libre, avec la place, jamais vers la voiture qui arrive).
tests.LOCK_SIDE_HOLD_2091=function()
 local D=require('src/director'); local K=require('src/config').K
 assert(K.sideHold==true and K.sideHoldTime==6)
 local s={sideMemo=1,sideMemoUntil=106,state='DRIVE',zone={maxOffset=1}}
 local a={width=2,leftWidth=6,rightWidth=6}; local p={maxSideOffset=0.85}; local g={offsetSign=-1}
 local free={left=false,right=false}
 assert(D.heldSide(s,a,free,p,g,-1,nil,100)==1,'other side within 6 s: the first side is kept')
 assert(D.heldSide(s,a,free,p,g,1,nil,100)==1,'same side: unchanged')
 assert(D.heldSide(s,a,free,p,g,-1,nil,107)==-1,'after 6 s: free choice')
 assert(D.heldSide(s,a,{left=false,right=true},p,g,-1,nil,100)==-1,'kept side taken by a car: the other side')
 assert(D.heldSide(s,a,free,p,g,-1,{lat=-3},100)==-1,'never toward the car coming from behind on that side')
 s.sideMemo=0; assert(D.heldSide(s,a,free,p,g,-1,nil,100)==-1,'no memory: free choice')
 -- Retenu pendant la manœuvre, jusqu'à K.sideHoldTime s après.
 local m={state='YIELD_HOLD',targetSide=-1}; D.noteSide(m,50); assert(m.sideMemo==-1 and m.sideMemoUntil==56,'yield side noted')
 m.state='DRIVE'; m.targetSide=1; D.noteSide(m,55); assert(m.sideMemo==-1,'free driving: never noted')
 -- Par le moteur, à chaque image : une cession en cours est retenue.
 local F=require('tests/fixture'); local E=require('src/engine')
 local e,f=F.scene('C',3); E.changed(e); F.tick(e,f,0.2)
 local st=e.states[2]; st.state='YIELD_HOLD'; st.targetSide=-1; st.sideMemo=0
 F.tick(e,f,1/60); assert(st.sideMemo==-1,'noted by the engine during the yield ('..tostring(st.sideMemo)..')')
end
-- Même journal : la place d'un côté se refermait à chaque virage puis se rouvrait ; décision du pilote : place stable,
-- remontée seulement après 1,5 s continues ; descente immédiate ; conduite libre : inchangée.
tests.LOCK_BOUND_RISE_2091=function()
 local D=require('src/director'); local K=require('src/config').K
 assert(K.boundRiseHold==1.5 and K.boundStale==0.5)
 local s={}
 local clock=10
 local function at(t,b,free) clock=t; D.clock=t; D.clockState=s; return D.boundHeld(s,true,b,free) end
 -- Lue à chaque image (ici toutes les 0,1 s) jusqu'à t ; rend la dernière borne.
 local function hold(t,b) local v; local x=clock; repeat x=math.min(t,x+0.1); v=at(x,b) until x>=t-1e-9; return v end
 assert(at(10,0.1)==0.1,'first reading')
 assert(hold(11.0,0.6)==0.1 and hold(11.5,0.6)==0.1,'reopening held back')
 assert(hold(11.7,0.6)==0.6,'reopened after 1.5 s')
 assert(at(11.8,0.2)==0.2,'closing: at once')
 assert(hold(12.5,0.6)==0.2 and hold(13.0,0.1)==0.1 and hold(13.9,0.6)==0.1,'short openings between corners: never')
 assert(at(14.0,0.1)==0.1,'closed again')
 assert(at(20,0.6)==0.6,'stale reading (new manoeuvre): taken as it is')
 assert(at(20.1,0.1,true)==0.1 and at(20.2,0.6,true)==0.6,'free driving: unchanged')
 D.clock=nil; D.clockState=nil
 -- Calcul fait hors de l'image de cette voiture : jamais retenu.
 D.clock=30; D.clockState={}; assert(D.boundHeld(s,true,0.9,false)==0.9,'outside its own frame: never held'); D.clock=nil; D.clockState=nil
end
-- Même journal : le joueur en tête-à-queue (glissade, 80 km/h) percuté sans évitement ; décision du pilote : évité.
tests.LOCK_AVOID_SPIN_PLAYER_2091=function()
 local F=require('tests/fixture'); local E=require('src/engine'); local K=require('src/config').K
 assert(K.avoidSpinPlayer==true)
 local function run(spin)
  local e,f=F.scene('C',3); E.changed(e); f.started=true; F.tick(e,f,0.2)
  local s=e.states[2]; local seen=false
  for k=1,60 do
   F.place(f,1,60,80,0.3); f.cars[1].slip=spin and 40 or 0; F.place(f,2,0,150); F.place(f,3,-3000,150)
   e.incidents.cars[1].spin=spin and K.spinTime+1 or 0
   s.nextPerception=0; F.tick(e,f,1/60)
   if s.state=='AVOID' and s.target==1 then seen=true end
  end
  return seen
 end
 assert(run(true),'player spinning ahead: avoided')
 assert(not run(false),'player driving at 80 km/h ahead: not an obstacle (rule of before)')
end
-- Même journal (zigzags) : le retour vers la ligne avant une courbe rapide ne se redéploie pas aussitôt après elle
-- (deux courbes proches) : encore K.passCornerAfter s, puis le dépassement reprend.
tests.LOCK_PASS_CORNER_AFTER_2091=function()
 local F=require('tests/fixture'); local E=require('src/engine'); local K=require('src/config').K
 local Snapshot=require('src/snapshot')
 assert(K.passCornerAfter==1.5)
 local ti=Snapshot.turnInfo
 local corner=true
 Snapshot.turnInfo=function() if corner then return 1,120,0.5 end return 0,nil,0 end
 local ok,err=pcall(function()
  local e,f=F.scene('C',4); e.g.offsetSign=-1; e.g.sideSign=-1; E.changed(e)
  for i=1,4 do f.cars[i].sideDot=-1 end
  local s=e.states[2]; s.offset=0.5
  local function step(n)
   for _=1,n do
    s.state='OVT_IN'; s.reason='pass'; s.target=3; s.targetSide=1; s.base=0; s.passStartAt=e.time; s.passMinGap=12; s.passGap0=12; s.passName='Cible'
    s.abortSlow=0; s.passStall=0; s.passAlongside=false; s.alongside=false; s.passProgRef=12; s.passProgTime=0; s.lastPassTarget=3; s.restUntil=0
    F.place(f,1,-5000,100); F.place(f,2,0,290); F.place(f,3,14,290); F.place(f,4,4000,100)
    s.nextPerception=0; F.tick(e,f,1/60)
   end
  end
  step(60); local low=s.offset
  corner=false; step(45); local held=s.offset
  step(120); local back=s.offset
  assert(low<0.4,'back toward its line in the corner ('..low..')')
  assert(held<=low+0.05,'0.75 s after the corner: still held ('..held..')')
  assert(back>held+0.1,'after K.passCornerAfter s: the pass resumes ('..back..')')
 end)
 Snapshot.turnInfo=ti
 assert(ok,err)
end
return tests
