-- 2.0.6 k (relecture adversariale du 18 novembre, cinquième tour : relecteurs N, O et P) : verrous des corrections.
-- Noms terminés par _205. Chargé par tests/extended.lua. Chaque verrou de comportement échoue sur l'arbre d'avant cette
-- passe et passe après ; K_TIPS_RACE_205 (textes) lit les constantes citées par les infobulles. Les verrous partagés
-- avec la 2.0.5 (sortie de virage, sortie de piste pendant la mesure) sont dans tests/review205f.lua ; les trois
-- verrous du câblage de la mesure du sens latéral sont des cas de tests/integration_cases.lua.
local F=require('tests/fixture')
local C=require('src/config')
local E=require('src/engine')
local U=require('src/util')
local A=require('src/applier')
local Incidents=require('src/incidents')
local K=C.K
local tests={}
local openFile=io.open

-- ---------------------------------------------------------------------------------------------------------------
-- O2 : chevauchement en ligne droite (overlapYieldOf) borné à K.overlapYieldMax s par épisode, aussi quand l'horloge
-- du moteur est recalée (K.timeWrap, course de 24 heures) pendant l'épisode : s.ovyStart recalé ; avant : limite de
-- l'accélérateur tenue tant que l'attaquant restait là.
do
 local function overlapRebase(rebase)
  local v=300
  local e,f=F.scene('C',3); local p=e.profiles.C; p.personalLineJitter=0; p.startDelay=0; p.startRelax=0; E.changed(e)
  F.place(f,1,-5000,100); f.started=true; F.tick(e,f,40)
  local z=0; local last=1
  for k=1,60*(K.overlapYieldMax+1.5) do
   if rebase and k==30 then E.rebase(e,e.time-10) end
   z=z+v/3.6/60
   F.place(f,3,z,v,0); F.place(f,2,z-1.5,v,2.8)
   e.fl.count=1; e.fl.points={(e.frame.cars[3].spline+1500/e.frame.length)%1}
   local s2=e.states[2]; s2.state='OVT_HOLD'; s2.target=3; s2.since=s2.since or 0
   e.states[3].nextPerception=0; s2.nextPerception=0; F.tick(e,f,1/60)
   last=e.commands[3].throttleLimit or 1
  end
  return last
 end
 tests.LOCK_OVERLAP_YIELD_REBASE_205=function()
  assert(overlapRebase(false)>=1,'control: released after the cap')
  local t=overlapRebase(true)
  assert(t>=1,'clock re-based during the episode: throttle still limited after '..K.overlapYieldMax..' s ('..t..')')
 end
end

-- O2 (garde, complète LOCK_REVIEW204A_1) : champs d'état posés par « s.x=s.x or now », « s.x=s.x or e.time » ou
-- « s.x=e.time » dans les modules de conduite : recalés aussi (liste du moteur, champs facultatifs, src/priority.lua ou
-- la liste du directeur).
tests.LOCK_REBASE_OR_NOW_205=function()
 local D=require('src/director')
 local root=package.path:match('^([^;]+)/%?%.lua')
 local known={commitAt=true,heldUntil=true,diveNow=true}
 for _,k in ipairs(C.timerFields) do known[k]=true end
 for _,k in ipairs(C.optionalTimerFields) do known[k]=true end
 for _,k in ipairs(D.extraTimers) do known[k]=true end
 local missing={}
 for _,name in ipairs({'director','rear','nuance','mistakes','priority','antics','cooldown','mood','flash','signals','perception','traffic','persona','firstlap','formation','grid','wear','classes'}) do
  local file=assert(openFile(root..'/src/'..name..'.lua','rb')); local text=file:read('*a'); file:close()
  for key in text:gmatch('[^%w_]s%.([%w_]+)=s%.[%w_]+ or now[^%w_]') do if not known[key] then missing[#missing+1]=name..':'..key end end
  for key in text:gmatch('[^%w_]s%.([%w_]+)=s%.[%w_]+ or e%.time[^%w_]') do if not known[key] then missing[#missing+1]=name..':'..key end end
  for key in text:gmatch('[^%w_]s%.([%w_]+)=e%.time[^%w_]') do if not known[key] then missing[#missing+1]=name..':'..key end end
 end
 assert(#missing==0,'state timers not rebased: '..table.concat(missing,', '))
end

-- ---------------------------------------------------------------------------------------------------------------
-- P1 : recalage de 24 h (engine.lua, K.timeWrap) pendant un drapeau rouge, toutes les IA déjà à leur stand : la reprise
-- vient après redFlagHold, pas au délai maximal (t.redCalmSince recalé) ; liste des incidents du départ, du premier tour
-- et de la relance (t.pausedRecent) recalée aussi : des incidents d'avant le recalage ne font plus une zone gardée.
do
 local function tow(f,i) local a=f.cars[i]; a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0 end
 -- Drapeau rouge en course (3 IA bloquent la piste à 600 m), toutes les voitures dépannées à leur stand d'un coup : la
 -- reprise est due quand la voie des stands est calme depuis RK.calm (3 s) et que redFlagHold (20 s ici) est passé.
 local function redScene(rebaseAt,clock)
  local e,f=F.scene('C',6); e.log=U.newLog(4000,K.logRate,K.logDedup)
  if clock then e.time=clock end
  local p=e.profiles.C; C.preset('Course','C',p); p.redFlagHold=20
  E.changed(e)
  for i=2,6 do F.place(f,i,(i-1)*300,120) end
  F.block(f,{3,4,5},600)
  F.tick(e,f,K.redIncidentStill+1)
  local t=e.incidents
  assert(t.red and t.reds==1,'red flag')
  for i=1,6 do tow(f,i) end
  F.tick(e,f,rebaseAt)
  assert(t.red and t.redCalmSince~=nil,'pit lane calm, red flag still on')
  return e,f,t
 end
 tests.LOCK_RED_CALM_REBASE_205=function()
  -- Témoin : sans recalage, reprise à redFlagHold.
  do
   local e,f,t=redScene(5)
   local n=0; while t.red and n<60*30 do F.tick(e,f,1/60); n=n+1 end
   local took=t.redEnd-t.redSince
   assert(not t.red and took<25,'control: restart at the minimum suspension ('..took..' s)')
  end
  -- Horloge 30 s avant K.timeWrap : le moteur se recale tout seul pendant le calme de la voie des stands.
  local e,f,t=redScene(5,K.timeWrap-30)
  local before=e.time
  assert(before<K.timeWrap,'scene: not yet re-based')
  local n=0; while t.red and n<60*30 do F.tick(e,f,1/60); n=n+1 end
  assert(e.time<before,'scene: clock re-based')
  local took=t.redEnd-t.redSince
  assert(not t.red and took<25,'after the re-base the red flag waits for redMax instead of redFlagHold (still red after '..n..' frames)')
 end
end

tests.LOCK_PAUSED_RECENT_REBASE_205=function()
 -- Deux incidents vers 1000 m avant le recalage, un troisième 10 minutes plus tard (au-delà de K.hotspotWindow) :
 -- jamais une zone dangereuse gardée.
 local function run(rebase)
  local t=Incidents.new(); local lines={}
  t.note=function(level,text) lines[#lines+1]=text end
  local L=5000
  Incidents.hotspotNote(t,0.2,L,1000,2,true)
  Incidents.hotspotNote(t,0.2,L,1001,3,true)
  local now=1001+K.hotspotWindow+300
  if rebase then Incidents.rebase(t,K.timeWrap); now=now-K.timeWrap end
  Incidents.hotspotNote(t,0.2,L,now,4,true)
  local n=0; for _,l in ipairs(lines) do if l:find('zone dangereuse gardee',1,true) then n=n+1 end end
  return n
 end
 assert(run(false)==0,'control: stale incidents not counted')
 local b=run(true)
 assert(b==0,'incidents from before the re-base still counted as recent: '..b..' kept danger zone(s)')
end

-- ---------------------------------------------------------------------------------------------------------------
-- P2 : infobulles de la direction de course (FR et EN) avec les nombres que le code utilise (niveau du tour de
-- refroidissement, temps de cession à une voiture lancée, immobilisation du drapeau rouge, attente en journée circuit).
tests.K_TIPS_RACE_205=function()
 local fr,en=require('src/tips').settings,require('src/tips_en').settings
 local bad={}
 local function want(ok,what) if not ok then bad[#bad+1]=what end end
 local cool=string.format('%.0f',K.qualiCoolLevel*100)
 want(en.qualiCoolLaps:find('(level -'..cool..'%)',1,true),'EN qualiCoolLaps level -'..cool..'%')
 want(fr.qualiCoolLaps:find('(niveau -'..cool..' %)',1,true),'FR qualiCoolLaps niveau -'..cool..' %')
 local lead=string.format('%.0f',math.max(K.qualiYieldTime,K.qualiYieldLead))
 want(en.qualiTraffic:find('within '..lead..' s go by',1,true),'EN qualiTraffic within '..lead..' s')
 want(fr.qualiTraffic:find('derrière elle à '..lead..' s au plus',1,true),'FR qualiTraffic à '..lead..' s')
 local still=string.format('%.0f',K.redIncidentStill)
 want(en.redFlagEnabled:find('(stationary for '..still..' s;',1,true),'EN redFlagEnabled '..still..' s')
 want(fr.redFlagEnabled:find('(arrêtées depuis '..still..' s ;',1,true),'FR redFlagEnabled '..still..' s')
 local j=string.format('%.0f',K.rejoinWaitMaxJ)
 want(en.incidentStopMin:find(j..' s on a track day',1,true),'EN incidentStopMin '..j..' s on a track day')
 want(fr.incidentStopMin:find(j..' s en journée circuit',1,true),'FR incidentStopMin '..j..' s en journée circuit')
 assert(#bad==0,'tooltip numbers that differ from the code: '..table.concat(bad,'; '))
end

-- ---------------------------------------------------------------------------------------------------------------
-- N1 : un ancien journal tenu ouvert par un autre programme (Windows : ni renommé ni remplacé ; io.move de CSP rend alors
-- false) : rien n'est perdu (décision du pilote du 23 novembre), au changement de fichier à la taille limite comme au
-- lancement. Fichiers avant : .log=L0 .1=L1 .2=L2 .3=L3.
do
 local function lockedMove(held)
  local move=io.move
  io.move=function(from,to,overwrite) if from==held or to==held then return false end return move(from,to,overwrite) end
  return function() io.move=move end
 end
 local function listOf(host,base) local t={}; for path,v in pairs(host.files) do if path:sub(1,#base)==base and path:match('%.log$') then t[#t+1]=path:sub(#base+1)..'='..tostring(v):sub(1,8) end end; table.sort(t); return table.concat(t,' ') end
 -- Changement de fichier à la taille limite (journalNext), .1, .2 ou .3 tenu ouvert : L0, L1 et la part du moment gardés
 -- (le plus ancien part, comme à un changement normal) ; avant : .2 tenu, L0 remplacé ; .3 tenu, L1 remplacé.
 tests.LOCK_JOURNAL_SHIFT_HELD_205=function()
  for locked=1,3 do
   local host=require('tests/host').create(true)
   local base=ac.getFolder(ac.FolderID.Logs)..'/AdvancedIA'
   local function file(n) return host.files[base..(n==0 and '' or '.'..n)..'.log'] end
   host.files[base..'.log']='L0'; host.files[base..'.1.log']='L1'; host.files[base..'.2.log']='L2'; host.files[base..'.3.log']='L3'
   local d=A.new(); d.note=function() end
   assert(A.journalOpen(d)); assert(A.journalWrite(d,'now\n'))
   assert(file(1)=='L0' and file(2)=='L1' and file(3)=='L2','scene: launch shift')
   local restore=lockedMove(base..'.'..locked..'.log')
   d.journalBytes=K.journalMaxBytes; local ok,err=pcall(A.journalWrite,d,'next\n')
   restore()
   assert(ok,err)
   local contents={}; for path,v in pairs(host.files) do if path:sub(1,#base)==base then contents[v:sub(1,4)]=true end end
   for _,want in ipairs({'L0','L1','now\n'}) do assert(contents[want],'log content '..want..' lost (held open: .'..locked..'.log): '..listOf(host,base)) end
  end
 end
end

-- 2.0.5 g (relecture, tour 5, N) : journal du lancement (src/applier.lua journalOpen) quand un ancien journal est tenu
-- ouvert par un autre programme (Windows : ni renommé ni remplacé ; io.move de CSP rend alors faux). Aucun journal
-- précédent n'est perdu : une place restée prise n'est jamais écrasée et le journal resté en place est poursuivi
-- (jamais vidé). Avant : .1 tenu ouvert -> journal précédent vidé ; .2 ou .3 tenu ouvert -> un journal écrasé.
do
 local A=require('src/applier')
 local function run(locked)
  local host=require('tests/host').create(true)
  local base=ac.getFolder(ac.FolderID.Logs)..'/AdvancedIA'
  local function list() local t={}; for path,v in pairs(host.files) do if path:sub(1,#base)==base and path:match('%.log$') then t[#t+1]=path:sub(#base+1)..'='..tostring(v):sub(1,8) end end; table.sort(t); return table.concat(t,' ') end
  host.files[base..'.log']='L0'; host.files[base..'.1.log']='L1'; host.files[base..'.2.log']='L2'; host.files[base..'.3.log']='L3'
  local move=io.move; local held=base..'.'..locked..'.log'
  io.move=function(from,to,overwrite) if from==held or to==held then return false end return move(from,to,overwrite) end
  local d=A.new(); d.note=function() end
  local ok,err=pcall(function() assert(A.journalOpen(d)); assert(A.journalWrite(d,'now\n')) end)
  io.move=move; assert(ok,err)
  local contents={}; local written=false
  for path,v in pairs(host.files) do if path:sub(1,#base)==base then contents[v:sub(1,2)]=true; written=written or v:find('now',1,true)~=nil end end
  local wanted=locked==3 and {'L0','L1','L2','L3'} or {'L0','L1','L2'}
  for _,want in ipairs(wanted) do assert(contents[want],'previous log '..want..' lost at launch (held open: .'..locked..'.log): '..list()) end
  assert(written,'new launch written: '..list())
 end
 tests.LOCK_JOURNAL_LAUNCH_HELD_205=function() run(1); run(2); run(3) end
end

return tests
