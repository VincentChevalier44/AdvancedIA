-- 2.2.0 (relecture B du 21 décembre de la « Beta 2.2.0 » de Codex ; décision du pilote : garder sa version et la
-- corriger) : rythme réaliste coupé = conduite de la 2.1.0, y compris avec les règles F1 2026 (src/f1timing.lua arme
-- l'Overtake Mode aux points de la FIA, apport accepté ; mode MGU-K, gain de niveau de repli, Boost et mode ligne
-- droite de la 2.1.0 gardés) ; anti-glissade écrite aussi en rythme réaliste ; restitutions qui passent toujours et
-- voiture toujours libérée ; clignotants des IA avec un ancien CSP. Chargé par tests/extended.lua. Noms LOCK_*_220B
-- (tests/LOCKS.md).
local F=require('tests/fixture')
local C=require('src/config')
local E=require('src/engine')
local K=C.K
local tests={}
local function find(e,text) for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then return r.message end end end

-- Course aux règles F1 2026 : l'IA 2 à 24,4 m derrière l'IA 3 (0,88 s à 100 km/h) franchit le point de détection puis la
-- ligne (activation estimée, circuit inconnu) : Overtake Mode armé par src/f1timing.lua.
local function f1(realistic,count,setup)
 local e,f=F.scene('C',3)
 C.applyRules('F1_2026',e.profiles)
 local p=e.profiles.C
 p.realisticPace=realistic==true; p.overtakeEnabled=false; p.overtakeModeBoostPct=5
 if setup then setup(e,f,p) end
 E.changed(e)
 for i=1,3 do local a=f.cars[i]; a.mgukCount=count; a.kers=0.8; a.gas=1; a.brake=0 end
 F.place(f,1,2000,100); F.place(f,2,9450,100); F.place(f,3,9450+24.4,100)
 F.tick(e,f,22,true)
 return e,f
end

-- Rythme réaliste coupé, règles F1 2026 : armement par src/f1timing.lua, puis mode le plus haut (4 modes : mode 3) pour
-- tout le tour armé ; sans modes ou mode refusé : aucun mode, gain de niveau de repli.
tests.LOCK_F1_2026_PLAIN_PACE_OVERTAKE_220B=function()
 local e=f1(false,4)
 assert(e.run.series=='F1' and e.run.overtakeMode and not e.run.realisticPace,'F1 2026 rules, realistic pace off')
 assert(e.drsRule.timing and e.drsRule.timing.modern,'FIA activation (src/f1timing.lua)')
 assert(e.states[2].overtakeArmed,'armed at the activation point')
 assert(e.commands[2].ersMode==3,'four modes: the 2.1.0 mode (highest), '..tostring(e.commands[2].ersMode))
 assert(not e.states[3].overtakeArmed,'car ahead: not armed')
 local plain=f1(false,0)
 assert(plain.states[2].overtakeArmed and plain.commands[2].ersMode==nil,'no ERS modes: no mode asked')
 local zero=f1(false,0,function(_,_,p) p.overtakeModeBoostPct=0 end)
 assert(plain.commands[2].level>zero.commands[2].level+1e-4,'no ERS modes: level fallback ('..plain.commands[2].level..' / '..zero.commands[2].level..')')
 -- Pluie : ni mode ni gain (gardes de la 2.1.0 gardées en F1, en plus de celles de src/f1timing.lua).
 local wet,fw=f1(false,4)
 fw.wet=1; fw.rain=0.5
 for _=1,(C.K.weatherConfirm+1)*60 do F.tick(wet,fw,1/60,true); if wet.weather.wet then break end end
 F.tick(wet,fw,0.1,true)
 assert(wet.weather.wet and wet.commands[2].ersMode==nil and not wet.states[2].overtakeArmed,'rain: no Overtake Mode')
 local refused=f1(false,4,function(e) e.commands[2].ersRefused=true end)
 assert(refused.states[2].overtakeArmed and refused.commands[2].ersMode==nil,'mode refused: no mode asked')
 -- Rythme réaliste : programme nommé de la voiture seulement (apport de Codex gardé).
 local real=f1(true,4)
 assert(real.states[2].overtakeArmed and real.commands[2].ersMode==nil,'realistic pace: named attack program only (none here)')
end

-- Rythme réaliste coupé, règles F1 2026 : Boost des IA (défense contre le joueur qui se rapproche) et mode ligne droite
-- par la densité de l'air, comme en 2.1.0 ; coupés en rythme réaliste.
tests.LOCK_F1_2026_PLAIN_PACE_BOOST_AERO_220B=function()
 local function scene(realistic)
  local e,f=F.scene('C',3)
  C.applyRules('F1_2026',e.profiles)
  e.profiles.C.realisticPace=realistic; e.profiles.C.overtakeEnabled=false; E.changed(e)
  for i=1,3 do local a=f.cars[i]; a.mgukCount=4; a.kers=0.8; a.gas=1; a.brake=0; a.drsPresent=true; a.drsAvailable=false; a.drsActive=false end
  F.place(f,1,1000,100); F.place(f,2,1500,100); F.place(f,3,3000,100)
  F.tick(e,f,30,true)
  F.place(f,2,5000,100); F.place(f,1,5000-12-4.4,120); e.states[2].nextPerception=0
  F.tick(e,f,0.5,true)
  return e,f
 end
 local e=scene(false)
 assert(e.run.series=='F1','F1 2026 rules')
 assert(e.states[2].boostUntil and e.commands[2].ersMode==3 and e.commands[2].ersTag=='boost','defence boost as in 2.1.0')
 assert(find(e,'aero ligne droite: Driver_3 simulee'),'straight mode as in 2.1.0')
 local r=scene(true)
 assert(not r.states[2].boostUntil and not find(r,'aero ligne droite:'),'realistic pace: no boost, no straight mode')
end

-- Rythme réaliste : la retenue de l'anti-glissade (src/slide.lua, grip x K.slideGrip) atteint toujours l'applicateur ;
-- src/surface.lua n'y ajoute qu'un lever de pied.
tests.LOCK_SLIDE_GRIP_REALISTIC_220B=function()
 local e,f=F.scene('C',3); e.profiles.C.realisticPace=true; E.changed(e)
 for i=1,3 do f.cars[i].slip=0; f.cars[i].gas=1; f.cars[i].brake=0 end
 F.place(f,1,100,150); F.place(f,2,3000,150); F.place(f,3,6000,150)
 F.tick(e,f,1,true)
 assert(e.run.realisticPace,'realistic pace on')
 f.cars[2].slip=12; F.tick(e,f,1/60,true)
 assert(math.abs((e.commands[2].slideGrip or 1)-K.slideGrip)<1e-9,'slide grip kept: '..tostring(e.commands[2].slideGrip))
 assert(K.slideGrip==1.2,'x1.2')
end

-- Restitution : passe toujours (capacités bloquées pendant la lecture, lecture ratée au déchargement) et libère toujours
-- la voiture (mode MGU-K sans capacité, indice de pneus d'une voiture passée au joueur, voiture de sécurité retenue).
tests.LOCK_RELEASE_NEVER_STRANDED_220B=function()
 local H=require('tests/host'); local A=require('src/applier'); local Caps=require('src/caps')
 H.create(true)
 local hints={}
 local was=physics.setAITyresHint
 physics.setAITyresHint=function(index,value) hints[#hints+1]={index=index,value=value} end
 local function run()
  local e,f=F.scene('C',3); local a=A.new(); assert(A.access(a))
  local car=f.cars[2]; local id=car.identity or car.id
  local function own(s)
   s.owned=true; s.reset=false; s.id=id; s.offset=0; s.offsetReset=true; s.originalLevel=car.aiLevel or 1; s.originalAggression=car.aiAggression or 0.5
  end
  -- Restitution forcée malgré le blocage des écritures (lecture en cours) ; écriture ordinaire refusée.
  a.caps.blocked=true
  assert(not Caps.call(a.caps,'level',car.index,0.9),'blocked: ordinary write refused')
  assert(Caps.restoreCall(a.caps,'level',car.index,0.9),'blocked: restore goes through')
  a.caps.blocked=false
  -- Mode MGU-K demandé (rebâti par la reprise) sans capacité : abandonné, voiture libérée.
  local s=a.cars[2]; own(s); s.ersSent=3; s.ersOrig=1
  a.caps.ers.available=false; a.caps.ers.reason='missing'
  A.restore(a,f,false,10,true)
  assert(s.ersSent==nil and not s.owned,'ERS capability missing: car released')
  -- Indice de pneus froids d'une voiture passée au joueur : rendu tenté, effacé, voiture libérée.
  own(s); s.coldHint=0.85; s.coldBase=1; s.coldBaseId=id; car.player=true; car.control=false
  A.restore(a,f,false,11,true)
  assert(s.coldHint==nil,'cold hint cleared at the final restore')
  car.player=false; car.control=true
  own(s); s.coldHint=0.85; s.coldBase=1; s.coldBaseId=id
  A.restore(a,f,false,12,true)
  assert(s.coldHint==nil and not s.owned and hints[#hints].index==car.index and hints[#hints].value==1,'cold hint given back, car released')
  -- Voiture de sécurité retenue dont l'attente refuse la restitution : libérée quand même.
  own(s); s.scHeld=true; s.scDelay=true; s.scStop=nil
  local port=a.caps.port.write
  a.caps.port.write=function(name,index,value,extra) if name=='startDelay' or name=='stop' then return true,false end return port(name,index,value,extra) end
  A.restore(a,f,false,13,true)
  a.caps.port.write=port
  assert(not s.owned,'Safety Car hold refused: car released anyway')
  -- Déchargement après une lecture ratée : pas bloqué hors ligne ; bloqué en ligne.
  assert(A.context(a,f,false,true) and not a.blocked,'unload after a failed read: restore allowed')
  f.online=true; assert(not A.context(a,f,false,true) and a.blocked,'online: blocked'); f.online=false
  assert(not A.context(a,f,false,false),'ordinary frame after a failed read: blocked')
 end
 local ok,err=pcall(run)
 physics.setAITyresHint=was
 assert(ok,err)
end

-- Clignotants des IA : CSP ancien dont ac.setTargetCar ne renvoie rien : clignotants envoyés comme en 2.1.0 ; refus
-- explicite (false) : rien.
tests.LOCK_TURN_SIGNALS_OLD_CSP_220B=function()
 local A=require('src/applier'); local S=require('src/signals')
 require('tests/host').create(true)
 local rec={calls={},target=0,answer=nil}
 ac.setTargetCar=function(index) rec.target=index; return rec.answer end
 ac.setTurningLights=function(mode) rec.calls[#rec.calls+1]={index=rec.target,mode=mode} end
 local ok,err=pcall(function()
  local e,f=F.scene('J',3); local a=A.new(); assert(A.access(a))
  for i=1,3 do e.commands[i].signal=0 end
  e.commands[2].signal=S.RIGHT
  A.apply(a,f,e.commands,e.g,10)
  assert(#rec.calls==1 and rec.calls[1].index==1 and rec.calls[1].mode==S.RIGHT and rec.target==0,'nil answer: signal sent')
  rec.answer=false; local n=#rec.calls
  A.apply(a,f,e.commands,e.g,10.02)
  assert(#rec.calls==n,'explicit refusal: nothing sent')
 end)
 ac.setTargetCar=nil; ac.setTurningLights=nil
 assert(ok,err)
end

-- Empreintes de référence (tests/golden.lua, journée circuit 30 IA) : identiques à la 2.1.0 seulement si les classes
-- reconnues sont relues APRÈS la conduite de l'image (comme en 2.1.0 ; Codex les relisait avant : une IA reclassée
-- changeait d'allure apprise une image plus tôt) et si, rythme réaliste coupé, la sortie des stands ne relance pas
-- l'horloge des moments d'inattention (Codex : Persona.refresh la relançait à chaque arrêt). Course réglée (30 IA, FCY) :
-- identique seulement sans la file VSC/FCY de Codex (meneur d'allure), gardée pour le rythme réaliste.
tests.LOCK_GOLDEN_ORDER_210_220B=function()
 local here=debug.getinfo(1,'S').source:gsub('^@',''):gsub('tests[/\\]review220b%.lua$','')
 local function read(name) local t={}; for line in io.lines(here..name) do t[#t+1]=line end; return table.concat(t,'\n') end
 local eng=read('src/engine.lua')
 local drive=eng:find('local ok,err=pcall(drive,e,first,last,dt,now)',1,true)
 local cls=eng:find('if e.run.multiClass and Classes.update(e.classes,frame.cars,e.states,frame.count,e.run,now,frame.roster) then',1,true)
 local bal=eng:find(' Classes.balance(e.classes,frame.cars,e.states,frame.count,e.run,now)',1,true)
 assert(drive and cls and bal and drive<cls and cls<bal,'classes read after the drive step, before the balance (2.1.0 order)')
 local _,n=eng:gsub('Classes%.update%(',''); assert(n==1,'one class update per frame')
 -- File VSC/FCY de Codex (meneur d'allure) : rythme réaliste seulement ; coupé, la file de la 2.1.0.
 assert(read('src/director.lua'):find(' local paceLine=p.realisticPace and e.incidents.neutral and not e.incidents.red and not e.incidents.formation',1,true),'VSC/FCY pace line: realistic pace only')
 -- Sortie des stands : horloge des inattentions gardée (2.1.0) ; rythme réaliste : relancée (Codex).
 local function pitOut(realistic)
  local e,f=F.scene('C',2); e.profiles.C.realisticPace=realistic; E.changed(e)
  F.place(f,1,100,150); F.place(f,2,3000,150); F.tick(e,f,1,true)
  local s=e.states[2]; s.lapseAt=e.time+777
  f.cars[2].pit=true; F.tick(e,f,0.5,true); f.cars[2].pit=false; F.tick(e,f,0.5,true)
  assert(s.stint==1,'stint counted at the pit exit')
  return s.lapseAt-e.time
 end
 local plain=pitOut(false)
 assert(plain>775 and plain<777,'realistic pace off: lapse timer kept ('..plain..')')
 local real=pitOut(true)
 assert(real<775,'realistic pace on: timer restarted ('..real..')')
end

return tests
