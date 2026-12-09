-- 2.0.8.1 (9 décembre) : anti-glissade des IA (src/slide.lua, demande du pilote : « les glissades sont trop nombreuses »,
-- course de Spa app coupée : 14 tête-à-queue sur 1 539 dérives ; décision « anti-glissade en direct », case visible
-- cochée) et passages en piste après le drapeau (cas turconik05 du forum, src/runs.lua). Chargé par tests/extended.lua.
-- Noms LOCK_*_2081 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local S=require('src/slide')
local K=C.K
local tests={}
local DT=1/60
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
tests.K_2081D=function()
 assert(K.slideOnDeg==8 and K.slideRate==40 and K.slideRateTau==0.03 and K.slideMinKmh==60 and K.slideSpinDeg==60,'slide trigger constants')
 assert(K.slideGrip==1.2 and K.slideHold==0.6 and K.slideFade==0.6 and K.slideTotalMax==1.5 and K.slideReport==0.5,'slide grip constants')
 assert(C.globalDefaults.useSlideAssist==true,'anti-slide on by default')
 local seen=false; for _,k in ipairs(C.globalRuntimeKeys) do seen=seen or k=='useSlideAssist' end
 assert(seen,'anti-slide is a runtime global')
end
-- Une IA (index 1), dérive donnée image par image.
local function car(slip,over) local a={name='Driver_1',slip=slip,kmh=200,valid=true,control=true}; for k,v in pairs(over or {}) do a[k]=v end; return a end
local function feed(t,seq,over,now,enabled,log,cmd)
 cmd=cmd or {}
 for _,s in ipairs(seq) do now=now+DT; S.step(t,{count=1,cars={car(s,over)}},{cmd},now,DT,enabled~=false,log) end
 return cmd.slideGrip,now,cmd
end
local function ramp(from,to,perFrame) local s={}; local x=from; while x<=to+1e-9 do s[#s+1]=x; x=x+perFrame end return s end
local function hold(v,n) local s={}; for k=1,n do s[k]=v end return s end
-- Dérive qui grandit vite (60 °/s, de 4 à 12°) : adhérence ajoutée ; dérive stable à 10° (limite normale de la voiture) ou
-- qui grandit lentement (10 °/s jusqu'à 14°) : rien (Spa app coupée : 0 tête-à-queue sur 269 dérives stables à 6°).
tests.LOCK_SLIDE_TRIGGER_2081=function()
 local g=feed(S.new(),ramp(4,12,1),nil,0); assert(g==K.slideGrip,'fast-growing slide helped: '..tostring(g))
 g=feed(S.new(),hold(10,90),nil,0); assert(g==1,'steady slide at the limit left alone')
 g=feed(S.new(),ramp(6,14,10/60),nil,0); assert(g==1,'slowly growing slide left alone')
 g=feed(S.new(),ramp(1,7.5,1),nil,0); assert(g==1,'under the angle threshold: nothing')
end
-- Jamais : joueur, stands, sous K.slideMinKmh, téléportation, voiture de sécurité, arrivée, case décochée ; déjà en
-- tête-à-queue (au-delà de K.slideSpinDeg) : rendu tout de suite.
tests.LOCK_SLIDE_EXCLUSIONS_2081=function()
 for _,over in ipairs({{player=true},{pit=true},{kmh=50},{teleport=true},{safetyCar=true},{finished=true},{valid=false},{control=false}}) do
  local k,v=next(over)
  local g=feed(S.new(),ramp(4,12,1),over,0); assert(g==1,'excluded: '..k..'='..tostring(v))
 end
 local g=feed(S.new(),ramp(4,12,1),nil,0,false); assert(g==1,'box unticked: nothing')
 local t=S.new(); g=feed(t,ramp(4,12,1),nil,0); assert(g==K.slideGrip,'control: helped')
 g=feed(t,ramp(14,70,2),nil,1); assert(g==1,'already spinning: grip handed back at once')
 g=feed(t,hold(3,3),nil,1.5); assert(g==1,'caught after the spin: no leftover grip')
end
-- Tenue K.slideHold s après le dernier signe de dérive, rendue en K.slideFade s (linéaire), puis 1 ; une seule dérive
-- comptée et une seule ligne de journal (K.slideReport s après le début, avec l'angle 0,2 et 0,5 s après).
tests.LOCK_SLIDE_HOLD_FADE_LOG_2081=function()
 local e=F.scene('C',3)
 local t=S.new()
 local _,now,cmd=feed(t,ramp(4,12,1),nil,0,true,e.log)
 local c=t.cars[1]
 assert(t.count==1 and t.total==1,'one slide counted')
 assert(math.abs(c.untilT-(now+K.slideHold))<1e-9,'held from the last sign of sliding')
 assert(S.factor(c,c.untilT-0.01)==K.slideGrip,'full grip while held')
 assert(math.abs(S.factor(c,c.untilT+K.slideFade/2)-(1+(K.slideGrip-1)/2))<1e-9,'linear fade')
 assert(S.factor(c,c.untilT+K.slideFade+0.01)==1,'handed back after the fade')
 -- Rattrapée : 3°, puis la ligne du journal.
 local g
 g,now=feed(t,hold(3,math.floor(0.45/DT)),nil,now,true,e.log,cmd)
 assert(g==K.slideGrip,'still held while the car recovers')
 g,now=feed(t,hold(3,math.floor(0.9/DT)),nil,now,true,e.log,cmd)
 assert(g==1,'back to 1 once held and faded')
 assert(t.count==1,'recovery is not a new slide')
 assert(count(e,'anti-glissade: Driver_1 derive 8 deg a ')==1,'one log line per slide')
 assert(count(e,'deg 0,2 s apres, 3 deg 0,5 s apres, max 12 deg')==1,'effect measured in the line')
end
-- Moteur : case des options globales relue à chaque image (décochée : 1 partout).
tests.LOCK_SLIDE_ENGINE_SWITCH_2081=function()
 local e,f=F.scene('C',3)
 local a=f.cars[2]; a.player=false; a.pit=false; a.valid=true; a.control=true; a.kmh=200; a.teleport=false
 local now=10
 for _,s in ipairs(ramp(4,12,1)) do now=now+DT; a.slip=s; E.slideStep(e,f,now,DT) end
 assert(e.commands[2].slideGrip==K.slideGrip,'engine: helped')
 e.runtimeG.useSlideAssist=false; now=now+DT; E.slideStep(e,f,now,DT)
 assert(e.commands[2].slideGrip==1,'engine: unticked, handed back at once')
end
-- Applicateur : début de dérive écrit à l'image même (hors cadence K.writePeriod), redescente à la cadence ; produit
-- borné à K.slideTotalMax × K.gripBase ; adhérence de base rendue à la fin.
tests.LOCK_SLIDE_WRITE_2081=function()
 local H=require('tests/host'); local A=require('src/applier'); local Caps=require('src/caps')
 local host=H.create(true); local e,f=F.scene('J')
 local a=A.new(); assert(A.access(a))
 for _,cmd in ipairs(e.commands) do cmd.active=false end
 local cmd=e.commands[2]; cmd.active=true; cmd.levelOwned=true; cmd.aggressionOwned=false; cmd.cautionOwned=false; cmd.level=1; cmd.offset=0
 local g=e.g; g.levelMode='auto'; g.useGripBoost=false; Caps.mode(a.caps,g)
 A.apply(a,f,e.commands,g,10)
 assert(a.cars[2].grip==nil,'no slide: no grip written')
 cmd.slideGrip=K.slideGrip; A.apply(a,f,e.commands,g,10.05)
 assert(a.cars[2].grip and math.abs(a.cars[2].grip-K.gripBase*K.slideGrip)<1e-9 and math.abs(host.grips[1]-K.gripBase*K.slideGrip)<1e-9,'onset written at once (0,05 s after the last write)')
 cmd.slideGrip=1.1; A.apply(a,f,e.commands,g,10.10)
 assert(math.abs(a.cars[2].grip-K.gripBase*K.slideGrip)<1e-9,'fade follows the write cadence')
 A.apply(a,f,e.commands,g,10.30)
 assert(math.abs(a.cars[2].grip-K.gripBase*1.1)<1e-9,'fade written at the cadence: '..a.cars[2].grip)
 cmd.slideGrip=1; A.apply(a,f,e.commands,g,10.60)
 assert(a.cars[2].grip==nil and math.abs(host.grips[1]-K.gripBase)<1e-9,'base grip handed back')
 -- Pluie : produit borné.
 cmd.weatherManaged=true; cmd.weatherGrip=1.3; cmd.slideGrip=K.slideGrip; A.apply(a,f,e.commands,g,11)
 assert(math.abs(a.cars[2].grip-K.gripBase*K.slideTotalMax)<1e-9,'total capped: '..a.cars[2].grip)
 cmd.slideGrip=1; A.apply(a,f,e.commands,g,11.5)
 assert(math.abs(a.cars[2].grip-K.gripBase*1.3)<1e-9,'weather grip alone again')
end
-- Cas turconik05 (forum, qualifications) : journal 2.0.8, l.1872 « Marshall Pryce reste aux stands (plus assez de temps
-- avant la fin) » à 633,8 s puis l.1930 « Neel Jani, tour rapide, 1 tour(s) prevu(s) … attente 140 s » à 666,3 s : temps
-- restant lu à 0 après le drapeau, pris pour « inconnu ». Après un temps positif dans la session, 0 = séance finie.
local function runsScene(left)
 local e,f=F.scene('Q',3)
 e.profiles.Q.qualiRuns=true; E.changed(e)
 f.left=left
 -- Temps inconnu du début à la fin : nouvelle session (la scène démarre avec 1000 s restantes).
 if left==0 then f.session=(f.session or 0)+1 end
 local a=f.cars[2]
 a.id='lotus_exos'; a.tyresKnown=true; a.compoundIndex=1
 a.tyreNames={[0]='H',[1]='M',[2]='S',[3]='SS'}; a.tyreLongNames={[0]='Slick Hard',[1]='Slick Medium',[2]='Slick Soft',[3]='Slick SuperSoft'}
 a.dryCompounds={[0]=true,[1]=true,[2]=true,[3]=true}
 a.fuel=40; a.maxFuel=60; a.fuelPerLap=2.5; a.lastLap=90; a.bestLap=88
 a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0
 return e,f,a
end
local function cycle(e,f,a,leftAtReturn)
 F.tick(e,f,0.2)
 a.pit=false; a.inPitBox=false; a.kmh=150; a.speed=150/3.6; a.lap=5; F.tick(e,f,K.qualiOutGrace+1)
 a.lap=6; F.tick(e,f,0.2)
 a.lap=7; F.tick(e,f,0.2)
 f.left=leftAtReturn
 a.pit=true; F.tick(e,f,0.2); a.inPitBox=true; a.kmh=0; a.speed=0; F.tick(e,f,0.2)
end
tests.LOCK_RUNS_NO_RUN_AFTER_FLAG_2081=function()
 local e,f,a=runsScene(300)
 cycle(e,f,a,0)
 local cmd=e.commands[2]
 assert(count(e,'passage en piste: Driver_2, tour rapide')==1,'no new run after the flag')
 assert(count(e,'passage en piste: Driver_2 reste aux stands (plus assez de temps avant la fin)')==1,'stays in the box, logged once')
 assert(cmd.pitHold and not cmd.rulePit,'held in the box')
 assert(cmd.runFuelSet==-1,'no fuel for a run')
 for _=1,40 do F.tick(e,f,5) end
 assert(count(e,'passage en piste: Driver_2, tour rapide')==1,'still no run 200 s later')
 assert(cmd.pitHold,'still held 200 s later')
 -- Témoins : session sans temps connu (0 du début à la fin) : règle d'avant, nouveau passage ; temps restant encore
 -- positif : nouveau passage avec attente raccourcie.
 e,f,a=runsScene(0); cycle(e,f,a,0)
 assert(count(e,'passage en piste: Driver_2, tour rapide')==2,'unknown time all along: second run as before')
 e,f,a=runsScene(1000); cycle(e,f,a,300)
 assert(count(e,'passage en piste: Driver_2, tour rapide')==2,'time left: second run')
 -- Nouvelle session : le temps vu de la précédente est oublié.
 e,f,a=runsScene(300); cycle(e,f,a,0)
 f.session=(f.session or 0)+1; f.left=0; a.pit=true; a.inPitBox=true
 e.runs.cars[2].lanePlanned=false
 F.tick(e,f,0.2)
 assert(not e.runs.leftSeen,'new session: time seen forgotten')
end
return tests
