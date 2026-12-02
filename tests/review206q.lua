-- 2.0.6 (passe 34, essai du pilote du 30 novembre : réglage à 110 %, 103 % dans chaque virage ; bonus de grip coché sans
-- effet ; décisions du pilote du 30 novembre) : le niveau réglé s'applique aussi en virage, vrai bonus de grip par-dessus
-- le niveau natif, ligne « meilleur tour » de chaque IA (tours vraiment roulés). Chargé par tests/extended.lua. Noms
-- LOCK_*_206 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local K=C.K
local tests={}
tests.K_206Q=function()
 assert(K.cornerLevelMax==nil and K.cornerGuardEnabled==true and K.cornerCautionMin==0.8,'corner guard: caution floor only')
 assert(K.bestLapLog==true and K.bestLapTol==1 and K.bestLapWait==2 and K.bestLapGap==0.5,'best-lap constants')
 assert(K.dangerBirthFallback==true and K.dangerKmhFromFleet==true,'birth fallback of kept zones')
 assert(K.gripBase==1.2 and K.nativeLevelMax==1.1 and C.globalDefaults.gripPerLevelPct==0.004 and C.globalDefaults.useGripBoost==false,'grip bonus defaults')
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
-- ---------------------------------------------------------------------------------------------------------------
-- (A) Niveau en virage (Affinage 1.64 o1 : plafond K.cornerLevelMax = 1,03 en virage, retiré) : réglage à 106 % et à
-- 110 %, IA en virage (a.corner sous K.passCornerC), les deux sens latéraux : niveau commandé = réglage relevé de
-- K.levelLift fois l'écart de la personnalité, borné à K.nativeLevelMax ; écrit tel quel par l'applicateur en mode natif.
local function corner(profile,pct,yaw,lat)
 local e,f=F.scene(profile,3); local p=e.profiles[profile]
 p.section_general=true; p.levelPct=pct; p.paceSpreadPct=0; p.paceDriftPct=0
 p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0
 E.changed(e); F.tick(e,f,0.2)
 for _=1,120 do
  F.place(f,1,-3000,100); F.place(f,3,3000,100); local a=F.place(f,2,0,120,lat)
  a.yawRate=yaw; a.baseLevel=1.0
  F.tick(e,f,1/60)
 end
 return e,f
end
tests.LOCK_LEVEL_CORNER_FOLLOWS_SETTING_206=function()
 local H=require('tests/host'); local A=require('src/applier'); local Caps=require('src/caps')
 for _,profile in ipairs({'Q','C'}) do
  for _,pct in ipairs({106,110}) do
   for _,lat in ipairs({0.5,-0.5}) do
    local e,f=corner(profile,pct,1.5,lat)
    local a=f.cars[2]; local s=e.states[2]; local cmd=e.commands[2]
    local tag=string.format('%s %d%% %+.1f',profile,pct,lat)
    assert(a.corner<K.passCornerC,tag..': scene: in a corner ('..a.corner..')')
    local want=math.min(K.nativeLevelMax,pct/100*K.levelLift*(1+s.persona.levelSpread))
    assert(math.abs(cmd.level-want)<0.006,tag..': corner level follows the setting ('..cmd.level..', expected '..want..')')
    assert(cmd.level>1.03+0.02,tag..': never held at 1.03 in a corner ('..cmd.level..')')
    -- Même scène en ligne droite : même niveau.
    local e2=corner(profile,pct,0,lat)
    assert(math.abs(e2.commands[2].level-cmd.level)<0.006,tag..': same level as on a straight ('..e2.commands[2].level..' / '..cmd.level..')')
    -- Écriture (mode automatique, niveau natif) : le niveau commandé, facteur des modules compris.
    H.create(true); local ap=A.new(); assert(A.access(ap))
    for k,c in ipairs(e.commands) do if k~=2 then c.active=false end end
    cmd.active=true; cmd.levelOwned=true
    local g=e.g; g.levelMode='auto'; g.useGripBoost=false; Caps.mode(ap.caps,g)
    A.apply(ap,f,e.commands,g,10)
    local written=math.min(K.nativeLevelMax,cmd.level*math.max(K.levelScaleMin,cmd.levelScale or 1))
    assert(ap.cars[2].level and math.abs(ap.cars[2].level-written)<1e-9 and ap.cars[2].level>1.05,tag..': written level '..tostring(ap.cars[2].level)..' (expected '..written..')')
   end
  end
 end
end
-- ---------------------------------------------------------------------------------------------------------------
-- (B) Bonus de grip (décision « un vrai bonus ») : mode automatique, niveau natif en service, bonus coché : grip écrit
-- K.gripBase × (1 + 0,004 × points au-dessus de 100) du niveau ÉCRIT (1,248 à 1,10 ; facteur du tour de chauffe
-- compris : sous 100 %, la base) ; niveau non tenu par l'app : aucun grip ; bonus décoché : aucune écriture de grip ;
-- mode « bonus de grip » (niveau natif refusé) inchangé ; grip de la météo multiplié.
local function gripScene(useGrip)
 local H=require('tests/host'); local A=require('src/applier'); local Caps=require('src/caps')
 local host=H.create(true); local e,f=F.scene('J')
 local a=A.new(); assert(A.access(a))
 for _,cmd in ipairs(e.commands) do cmd.active=false end
 local cmd=e.commands[2]; cmd.active=true; cmd.levelOwned=true; cmd.aggressionOwned=false; cmd.cautionOwned=false; cmd.level=1.10; cmd.offset=0
 local g=e.g; g.levelMode='auto'; g.useGripBoost=useGrip; g.gripPerLevelPct=0.004; Caps.mode(a.caps,g)
 return host,e,f,a,cmd,g,A,Caps
end
tests.LOCK_GRIP_BONUS_WITH_NATIVE_206=function()
 local host,e,f,a,cmd,g,A,Caps=gripScene(true)
 assert(a.caps.levelMode=='native','scene: native level in service')
 A.apply(a,f,e.commands,g,10)
 assert(math.abs(a.cars[2].level-1.10)<1e-9,'native level written: '..tostring(a.cars[2].level))
 assert(a.cars[2].grip and math.abs(a.cars[2].grip-1.2*1.04)<1e-9 and math.abs((host.grips[1] or 0)-1.248)<1e-9,'grip bonus on top of the native level: '..tostring(a.cars[2].grip))
 -- Niveau écrit 1,05 : 2 % de grip en plus.
 cmd.level=1.05; A.apply(a,f,e.commands,g,20)
 assert(math.abs(a.cars[2].grip-1.2*1.02)<1e-9,'proportional to the written level: '..a.cars[2].grip)
 -- Tour de chauffe (facteur 0,88) : niveau écrit sous 100 %, grip de base.
 cmd.level=1.10; cmd.levelScale=0.88; A.apply(a,f,e.commands,g,30)
 assert(math.abs(a.cars[2].level-1.10*0.88)<1e-9 and math.abs(a.cars[2].grip-1.2)<1e-9,'written level under 100 %: base grip ('..a.cars[2].grip..')')
 cmd.levelScale=1
 -- Météo : grip de la pluie multiplié (borne K.weatherGripMax).
 cmd.weatherManaged=true; cmd.weatherGrip=1.1; A.apply(a,f,e.commands,g,40)
 assert(math.abs(a.cars[2].grip-1.248*1.1)<1e-9,'weather grip multiplied: '..a.cars[2].grip)
 cmd.weatherManaged=false; cmd.weatherGrip=1
 -- Niveau rendu à AC (onglet Général sans écart ; la voiture reste pilotée par sa prudence) : grip rendu aussi.
 cmd.levelOwned=false; cmd.cautionOwned=true; A.apply(a,f,e.commands,g,50)
 assert(a.cars[2].grip==nil and math.abs(host.grips[1]-1.2)<1e-9,'level not held by the app: grip given back')
 cmd.levelOwned=true
 -- Bonus décoché en route : grip rendu une fois, plus aucune écriture.
 A.apply(a,f,e.commands,g,60); assert(a.cars[2].grip,'bonus again')
 g.useGripBoost=false; Caps.mode(a.caps,g); A.apply(a,f,e.commands,g,70)
 assert(a.cars[2].grip==nil and math.abs(host.grips[1]-1.2)<1e-9,'unticked: base restored')
 -- Décoché dès le départ : aucune écriture de grip, niveau natif inchangé.
 local host2,e2,f2,a2,cmd2,g2,A2=gripScene(false)
 for k=1,20 do cmd2.level=1+0.005*k; A2.apply(a2,f2,e2.commands,g2,10*k) end
 assert(next(host2.grips)==nil and a2.cars[2].grip==nil and math.abs(a2.cars[2].level-1.10)<1e-9,'unticked: no grip write at all')
 -- Mode « bonus de grip » (lecture écrêtée prouvée, bonus coché) : formule inchangée (niveau commandé, écriture du
 -- niveau plafonnée à 1).
 local host3,e3,f3,a3,cmd3,g3,A3,Caps3=gripScene(true)
 a3.caps.clampProven=true; Caps3.mode(a3.caps,g3); assert(a3.caps.levelMode=='grip','scene: grip mode')
 cmd3.levelScale=0.88; A3.apply(a3,f3,e3.commands,g3,10)
 assert(math.abs(a3.cars[2].level-1.10*0.88)<1e-9 and math.abs(a3.cars[2].grip-1.248)<1e-9,'grip mode unchanged: '..tostring(a3.cars[2].grip))
end
-- Témoin : bonus décoché, écritures de l'applicateur identiques image par image à la règle d'avant (grip seulement en
-- mode « bonus de grip » ou par la météo), sur des niveaux, facteurs, modes et météos variés.
tests.GRIP_UNTICKED_WITNESS_206=function()
 local host,e,f,a,cmd,g,A,Caps=gripScene(false)
 cmd.cautionOwned=true -- voiture toujours pilotée (prudence tenue) : seul le chemin du grip est comparé
 local seen=0
 for k=1,200 do
  cmd.level=0.9+0.002*k; cmd.levelScale=(k%7==0) and 0.88 or 1; cmd.levelOwned=k%11~=0
  cmd.weatherManaged=k%5==0; cmd.weatherGrip=k%5==0 and 1.05+0.001*(k%13) or 1
  a.caps.clampProven=k>100; Caps.mode(a.caps,g)
  A.apply(a,f,e.commands,g,10*k)
  local grip=K.gripBase; local owned=false
  if g.useGripBoost and a.caps.levelMode=='grip' then grip=grip*(1+math.max(0,math.min(cmd.level,K.nativeLevelMax)*100-100)*g.gripPerLevelPct); owned=true end
  if cmd.weatherManaged and cmd.weatherGrip>1 then grip=grip*cmd.weatherGrip; owned=true end
  if owned then seen=seen+1; assert(a.cars[2].grip and math.abs(a.cars[2].grip-grip)<1e-9,'frame '..k..': '..tostring(a.cars[2].grip)..' / '..grip)
  else assert(a.cars[2].grip==nil,'frame '..k..': no grip held') end
 end
 assert(seen>0,'scene: weather frames seen')
end
-- ---------------------------------------------------------------------------------------------------------------
-- (C) Ligne « meilleur tour » (décision 4) : tours vraiment roulés seulement (passage de la ligne vu au début et à la
-- fin, +1, ni stands ni trou, temps d'AC nouveau et égal à la durée mesurée à K.bestLapTol près) ; temps d'AC en retard
-- d'une image après la ligne : jamais le temps du tour d'avant ; meilleur tour réel du plateau dans le résumé.
local function lapScene(profile)
 local e,f=F.scene(profile,3); local p=e.profiles[profile]
 p.section_general=true; p.levelPct=110; p.paceSpreadPct=0; p.paceDriftPct=0
 p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0
 E.changed(e); F.tick(e,f,0.2)
 local car={lap=3,last=60.1,pit=false,hidden=false}
 local function frame()
  F.place(f,1,-3000,100); F.place(f,3,3000,100)
  local a=F.place(f,2,0,120)
  a.lap=car.lap; a.lastLap=car.last; a.pit=car.pit; a.valid=not car.hidden
  a.yawRate=(math.floor(e.time)%2==0) and 1.5 or 0
  F.tick(e,f,1/60)
 end
 local function drive(seconds) for _=1,math.floor(seconds*60+0.5) do frame() end end
 return e,f,car,frame,drive
end
local function bestLines(e) local out={}; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('meilleur tour: ',1,true)==1 then out[#out+1]=r end end; table.sort(out,function(x,y) return x.serial<y.serial end); return out end
tests.LOCK_BEST_LAP_LINE_206=function()
 for _,profile in ipairs({'P','Q','C'}) do
  local e,f,car,frame,drive=lapScene(profile)
  drive(2)
  -- Tour déjà commencé quand l'app le voit : jamais compté.
  car.lap=4; frame(); local t0=e.time; drive(60)
  car.lap=5; frame(); local d1=e.time-t0
  assert(#bestLines(e)==0,profile..': lap already in progress when first seen: not counted')
  -- Tour 5 roulé en entier ; temps d'AC du tour d'avant (60,1 s) encore lu une image après la ligne : jamais pris.
  t0=e.time; drive(60); car.lap=6; frame(); d1=e.time-t0
  frame(); assert(#bestLines(e)==0,profile..': old AC lap time never taken')
  car.last=math.floor((d1+0.2)*1000+0.5)/1000; frame()
  local lines=bestLines(e)
  assert(#lines==1 and lines[1].index==2,profile..': one line for the first real lap ('..#lines..')')
  local m=math.floor(car.last/60)
  local text=string.format('%d:%06.3f',m,car.last-m*60)
  local lv,gr,cu=lines[1].message:match('^meilleur tour: Driver_2 '..text:gsub('%.','%%.')..' %(niveau moyen en virage ([%d%.]+), grip ([%d%.]+), prudence moyenne en virage ([%d%.]+)%)$')
  assert(lv,profile..': line text: '..lines[1].message)
  local s=e.states[2]
  local want=math.min(K.nativeLevelMax,1.10*K.levelLift*(1+s.persona.levelSpread))
  assert(math.abs(tonumber(lv)-want)<0.011 and tonumber(gr)==1.2 and tonumber(cu)>=K.minCaution and tonumber(cu)<=K.maxCaution,profile..': corner means '..lv..' / '..gr..' / '..cu)
  assert(require('src/journal').english(lines[1].message):find('^best lap: Driver_2 '..text:gsub('%.','%%.')..' %(mean corner level '),profile..': English rule')
  -- Tour plus lent : pas de ligne.
  t0=e.time; drive(62); car.lap=7; frame(); car.last=e.time-t0; frame(); frame()
  assert(#bestLines(e)==1,profile..': slower lap: no line')
  -- Tour plus rapide : une ligne.
  t0=e.time; drive(50); car.lap=8; frame(); car.last=e.time-t0+0.1; frame()
  lines=bestLines(e); assert(#lines==2,profile..': faster lap: one more line')
  local best=car.last
  -- Passage aux stands pendant le tour : jamais compté, même plus rapide.
  t0=e.time; drive(10); car.pit=true; drive(1); car.pit=false; drive(29); car.lap=9; frame(); car.last=e.time-t0; frame()
  assert(#bestLines(e)==2,profile..': lap with a pit visit: not counted')
  -- Voiture absente plus de K.bestLapGap s pendant le tour : jamais comptée.
  t0=e.time; drive(10); car.hidden=true; drive(1); car.hidden=false; drive(29); car.lap=10; frame(); car.last=e.time-t0; frame()
  assert(#bestLines(e)==2,profile..': car unseen during the lap: not counted')
  -- Tours fictifs (compteur qui saute, temps sans rapport avec la durée vue) : jamais comptés.
  drive(20); car.lap=12; car.last=20; frame(); drive(20); car.lap=13; car.last=12; frame(); drive(3)
  t0=e.time; drive(30); car.lap=14; frame(); car.last=e.time-t0-3; drive(3)
  assert(#bestLines(e)==2,profile..': synthetic laps never counted')
  -- Résumé de la minute : meilleur tour réel du plateau.
  local m2=math.floor(best/60)
  local summary=require('src/journal').summary(e)
  assert(summary:find(string.format(' | meilleur tour reel : %d:%06.3f, Driver_2',m2,best-m2*60),1,true),profile..': field best in the summary')
  assert(require('src/journal').english(summary):find(' | real best lap: ',1,true),profile..': summary in English')
 end
 -- Journée circuit : aucune ligne.
 local e,f,car,frame,drive=lapScene('J')
 drive(1); car.lap=4; frame(); local t0=e.time; drive(40); car.lap=5; frame(); car.last=e.time-t0; frame()
 assert(#bestLines(e)==0,'track day: no line')
end
-- ---------------------------------------------------------------------------------------------------------------
-- (D) Suite de la passe 33 (décision du pilote du 30 novembre, Q4 a) : zone gardée née à un départ : allure de la flotte
-- à l'armement en vitesse de repli pendant le lancement de sa naissance seulement, jamais enregistrée ; allure de la
-- flotte connue plus tard dans ce lancement : prise aussi ; fenêtre du départ finie : oubliée ; zone retrouvée (déjà
-- dans le fichier) : aucun repli de naissance. LOCK_DANGER_KMH_FROM_FLEET_206 inchangé (fichier rempli par les passages
-- libres seulement).
local Incidents=require('src/incidents')
local Dangerfile=require('src/dangerfile')
local Delta=require('src/delta')
local function birthScene(fleetKmh)
 local e,f=F.scene('C',5); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=false; E.changed(e); F.tick(e,f,0.2)
 local L=f.length
 -- Premier tour : allure de la flotte connue seulement au point de l'accident (4000 m), inconnue avant lui ; aucune
 -- allure propre des voitures.
 local fl=e.delta.fleet[1]; for b=1,e.delta.bins do fl[b]=0 end
 if fleetKmh then fl[Delta.bin(4000/L,e.delta.bins)]=fleetKmh/3.6 end
 for i=2,5 do local s=e.states[i]; s.class=1; for b=1,#s.pace do s.pace[b]=0 end; s.paceCount=0 end
 return e,f,L
end
local function arm(e,L) for i=2,4 do Incidents.hotspotNote(e.incidents,4000/L,L,e.time,i,true) end end
-- Voiture 2 à 3900 m (dans l'étendue de la zone, allure inconnue à cet endroit) : plafond posé ou non, et sa valeur.
local function capAt(e,f)
 F.place(f,2,3900,200); local s=e.states[2]; local cmd=e.commands[2]
 assert(Delta.pace(e.delta,e.states,2,Delta.bin(3900/f.length,e.delta.bins),false)==0,'scene: pace unknown before the zone')
 cmd.speedLimit=K.unlimitedSpeed; s.dangerCapped=false
 E.dangerCapTest(e,2,s,e.time)
 return s.dangerCapped,cmd.speedLimit
end
tests.LOCK_DANGER_BIRTH_FALLBACK_206=function()
 local DK=Incidents.DK
 local e,f,L=birthScene(148.5)
 assert(e.incidents.hotspotPause==true,'scene: inside the start window')
 arm(e,L); F.tick(e,f,1/60)
 local z=e.danger.zones[1]
 assert(e.danger.n==1 and (z.kmh or 0)==0,'saved speed still none ('..tostring(z.kmh)..')')
 local capped,limit=capAt(e,f)
 assert(capped and math.abs(limit-148.5*(1-DK.dangerPct[1]))<0.5,'launch of birth: fleet value at arming as fallback ('..tostring(limit)..')')
 -- Jamais enregistrée.
 local text=Dangerfile.encode(e.danger,{track=f.track,layout='',length=L})
 local list=assert(Dangerfile.decode(text,f.track,'',L),'decoded')
 assert(#list==1 and (list[1].kmh or 0)==0 and list[1].birthKmh==nil,'never saved')
 -- Fin de la fenêtre du départ : repli de naissance oublié ; nouvelle fenêtre (relance) : aucun repli.
 e.startedAt=e.time-1000; F.tick(e,f,0.5)
 assert(e.incidents.hotspotPause==false and z.birthKmh==nil and not z.birth,'forgotten at the end of the start window')
 e.startedAt=e.time; F.tick(e,f,1/60); assert(e.incidents.hotspotPause==true,'scene: new start window')
 for b=1,e.delta.bins do e.delta.fleet[1][b]=0 end
 capped=capAt(e,f)
 assert(not capped,'next launch: no birth fallback')
 -- Allure de la flotte inconnue à l'armement, connue plus tard dans la même fenêtre : prise alors (sans enregistrement).
 local e2,f2,L2=birthScene(nil)
 arm(e2,L2); F.tick(e2,f2,1/60)
 local z2=e2.danger.zones[1]
 assert(e2.danger.n==1 and (z2.birthKmh or 0)==0 and not capAt(e2,f2),'fleet unknown at arming: nothing yet')
 e2.delta.fleet[1][Delta.bin(4000/L2,e2.delta.bins)]=150/3.6; F.tick(e2,f2,1/60)
 for b=1,e2.delta.bins do if b~=Delta.bin(4000/L2,e2.delta.bins) then e2.delta.fleet[1][b]=0 end end
 local c2,l2=capAt(e2,f2)
 assert(c2 and math.abs(l2-150*(1-DK.dangerPct[1]))<0.5 and (z2.kmh or 0)==0,'fleet known later in the launch: taken, not saved ('..tostring(l2)..')')
 -- Zone retrouvée (déjà gardée dans le fichier, sans vitesse) armée de nouveau : aucun repli de naissance.
 local e3,f3,L3=birthScene(148.5)
 assert(Dangerfile.loaded(e3.danger,{{spline=4000/L3,level=1,count=2,sessions=1,quiet=0,kmh=0,date=''}},'k')==1,'scene: loaded zone')
 arm(e3,L3); F.tick(e3,f3,1/60)
 assert(e3.danger.n==1 and e3.danger.zones[1].birthKmh==nil and not capAt(e3,f3),'zone found again: no birth fallback')
end
return tests
