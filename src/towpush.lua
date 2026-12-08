-- 2.0.8 (chantier des attaques ; décision du pilote du 5 décembre 2026) : aspiration faite par l'app.
-- Pourquoi : l'aide « aspiration » de CSP (setAssists) ne change rien pour les IA. Ni le x3 global, ni le x2 par voiture
-- n'ont bougé le gain : +9 à +10 km/h de pointe dans le sillage dans les trois courses de Spa du 5 décembre.
-- Fonctionnement :
-- - le directeur demande une accélération par IA (cmd.towPush, m/s², src/director.lua) ;
-- - ce module la convertit en force (masse de la voiture, vers l'avant, à l'horizontale) ;
-- - il l'écrit dans une structure partagée, lue à chaque pas de la physique par AdvancedIA_tow.lua. Selon la doc de
--   CSP, physics.addForce agit depuis cette tâche.
-- Sécurités :
-- - au chargement, la structure est reprise : clé d'instance 0, ce qui arrête une tâche orpheline, et forces à 0 ;
-- - un battement accompagne chaque écriture : sans battement, la tâche n'applique rien ;
-- - la tâche plafonne la force.
-- Preuve au journal : pas appliqués et impulsion appliquée (N·s), renvoyés par la tâche, à comparer à l'impulsion
-- demandée.
local K=require('src/config').K
local M={}
M.worker='AdvancedIA_tow' -- fichier à côté d'AdvancedIA.lua (même forme que l'outil CspDebug de CSP)
M.key='AdvancedIA.TowPush.v1'
M.slots=64
M.impulseWrap=65536 -- impulsion renvoyée modulo 65 536 N.s par la tâche (float : précise à 0,004 N.s près)
local function callable(f) return type(f)=='function' end
local function layout()
 local SI=ac.StructItem
 return {key=SI.key(M.key),instance=SI.int32(),beat=SI.int32(),count=SI.int32(),fx=SI.array(SI.float(),64),fz=SI.array(SI.float(),64),steps=SI.int32(),impulse=SI.float()}
end
function M.new() return {data=nil,state='idle',why=nil,instance=0,count=0,any=false,mass={},seen={},lastSteps=0,lastImpulse=0,warned=false,ended=nil} end
local function clear(t)
 local d=t.data; if not d then return end
 d.instance=0; d.count=0
 for i=0,M.slots-1 do d.fx[i]=0; d.fz[i]=0 end
 t.instance=0; t.any=false; t.count=0
end
-- Au chargement de l'app : structure reprise, tâche orpheline arrêtée, forces à 0 (aspiration coupée ou non). Sans tâche
-- physique dans CSP, aucune structure ouverte.
function M.claim(t)
 if t.data==nil then
  if not physics or not callable(physics.startPhysicsWorker) then t.state='unavailable'; t.why='physics.startPhysicsWorker absent'; return false end
  if not ac or not callable(ac.connect) or type(ac.StructItem)~='table' then t.state='unavailable'; t.why='ac.connect absent'; return false end
  local ok,d=pcall(function() return ac.connect(layout()) end)
  -- Essai du 5 décembre (Spa) : CSP rend la structure en cdata (FFI), pas en table ; la refuser coupait l'aspiration de
  -- toute la course (« aspiration de l app indisponible: cdata<struct …> »).
  local ty=type(d)
  if not ok or d==nil or ty~='cdata' and ty~='table' and ty~='userdata' then t.state='unavailable'; t.why=tostring(d):sub(1,120); return false end
  t.data=d
 end
 -- 2.0.8 (relecture) : reprise tout ou rien : une structure qui ne se laisse pas écrire n'est pas gardée (avant : gardée,
 -- puis chaque écriture échouait).
 local ok,err=pcall(function() clear(t); t.lastSteps=t.data.steps; t.lastImpulse=t.data.impulse end)
 if not ok then t.data=nil; t.state='unavailable'; t.why=tostring(err):sub(1,120); return false end
 if t.state=='running' then t.state='idle' end
 return true
end
-- Arrêt de l'app : la tâche s'arrête d'elle-même au pas suivant (clé d'instance changée).
function M.stop(t)
 if t.data then clear(t) end
 if t.state=='running' then t.state='idle' end
end
local function warn(t,log,text)
 if t.warned then return end
 t.warned=true; if log then log('WARN',text) end
end
local function start(t,log)
 if not physics or not callable(physics.startPhysicsWorker) then
  t.state='unavailable'; t.why='physics.startPhysicsWorker absent'
  warn(t,log,'aspiration de l app indisponible: '..t.why); return false
 end
 local inst=t.instance
 repeat inst=math.random(1,1000000000) until inst~=t.instance and inst~=0
 t.instance=inst; t.data.instance=inst; t.ended=nil
 local ok,err=pcall(physics.startPhysicsWorker,M.worker,inst,function(e) if t.instance==inst then t.ended=tostring(e or 'fin') end end)
 if not ok then
  clear(t); t.state='failed'; t.why=tostring(err):sub(1,160)
  warn(t,log,'aspiration de l app indisponible: '..t.why); return false
 end
 t.state='running'
 if log then log('INFO',string.format('aspiration de l app: tache physique lancee (%.2f m/s2 au plus, entre IA, en course)',K.towPushAccel)) end
 return true
end
M.startTest=start
-- Masse lue une fois par voiture (relue au changement de voiture) ; valeur par défaut si CSP ne la donne pas.
local function mass(t,car)
 local id=car.identity or car.id or car.index
 local c=t.mass[car.index]
 if c and c.id==id then return c.m end
 local m
 if ac and callable(ac.getCar) then
  local ok,v=pcall(function() local raw=ac.getCar(car.index); return raw and raw.mass end)
  if ok and type(v)=='number' and v>100 and v<5000 then m=v end
 end
 m=m or K.towPushMassDefault
 t.mass[car.index]={id=id,m=m}
 return m
end
M.massTest=mass
-- Chaque image, après update() (AdvancedIA.lua) : preuve de la tâche comptée à la minute, puis forces écrites pour toutes
-- les voitures suivies. Hors course gérée (want faux : update() pas allé au bout, pause, replay, en ligne, app coupée,
-- erreur) : forces à 0, sans battement ; la tâche n'applique plus rien.
function M.write(t,frame,commands,stats,dt,want,log)
 local d=t.data
 if not d then
  -- Aspiration indisponible (CSP sans tâche physique) : une ligne au journal à la première poussée demandée.
  if t.state=='unavailable' and not t.warned and want and commands then
   for i=1,frame.count do local cmd=commands[i]; if cmd and cmd.active and (cmd.towPush or 0)>0 then warn(t,log,'aspiration de l app indisponible: '..(t.why or '?')); break end end
  end
  return
 end
 local steps,imp=d.steps,d.impulse
 if stats then
  if steps>t.lastSteps then stats.towPushSteps=(stats.towPushSteps or 0)+(steps-t.lastSteps) end
  -- 2.0.8 (relecture) : cumul de la tâche tenu en double et rendu modulo M.impulseWrap (un float jamais remis à zéro
  -- perdait les petits pas après quelques heures-voitures de poussée).
  local di=(imp-t.lastImpulse)%M.impulseWrap; if di>0 then stats.towPushImpulse=(stats.towPushImpulse or 0)+di end
 end
 t.lastSteps=steps; t.lastImpulse=imp
 if t.ended~=nil then
  local why=t.ended; t.ended=nil
  if t.state=='running' then clear(t); t.state='failed'; t.why=why:sub(1,160); if log then log('WARN','aspiration de l app: tache physique arretee: '..t.why) end end
 end
 if not want or frame.online or frame.replay or frame.paused then
  if t.any then for i=0,M.slots-1 do d.fx[i]=0; d.fz[i]=0 end; t.any=false end
  return
 end
 if stats and (stats.towPushCars or 0)==0 and next(t.seen)~=nil then t.seen={} end -- 2.0.8 (relecture) : pas une table par image
 local n,any=0,false
 for i=1,frame.count do
  local car=frame.cars[i]; local cmd=commands and commands[i]
  local idx=car.index
  if type(idx)=='number' and idx>=0 and idx<M.slots then
   local fx,fz=0,0
   local acc=cmd and cmd.active and cmd.towPush or 0
   -- 2.0.8 (relecture G) : jamais sur une voiture que l'app retient elle-même (limite de vitesse, frein, retenue), posés
   -- aussi après le directeur (zones dangereuses, place à rendre, cession). Pas le plafond d'accélérateur : la remise des
   -- gaz en sortie de virage (pilotage plus fin) le tient sous 1 jusqu'à 1,4 s à chaque sortie.
   if acc>0 and (math.min(cmd.speedLimit or K.unlimitedSpeed,cmd.yellowLimit or K.unlimitedSpeed)<K.unlimitedSpeed or (cmd.brake or 0)>0 or cmd.stopHold or cmd.scPark) then acc=0 end
   if acc>0 and car.valid and car.control and not car.player and not car.safetyCar and not car.pit then
    local lx,lz=car.lx or 0,car.lz or 0; local l=math.sqrt(lx*lx+lz*lz)
    if l>0.5 then
     local f=mass(t,car)*math.min(acc,K.towPushAccel)
     fx=f*lx/l; fz=f*lz/l; any=true
     if stats then
      stats.towPush=(stats.towPush or 0)+dt; stats.towPushExpect=(stats.towPushExpect or 0)+f*dt
      if not t.seen[idx] then t.seen[idx]=true; stats.towPushCars=(stats.towPushCars or 0)+1 end
     end
    end
   end
   d.fx[idx]=fx; d.fz[idx]=fz
   if idx+1>n then n=idx+1 end
  end
 end
 for i=n,t.count-1 do d.fx[i]=0; d.fz[i]=0 end
 t.count=n; t.any=any
 if any and t.state=='idle' then start(t,log) end
 if t.state~='running' then
  if t.any then for i=0,M.slots-1 do d.fx[i]=0; d.fz[i]=0 end; t.any=false end
  return
 end
 d.count=n; d.beat=(d.beat+1)%1073741824
end
return M
