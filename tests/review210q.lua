-- 2.1.0 (demande d'un utilisateur, décision du pilote du 14 décembre) : gommes de qualification interdites aux IA en
-- course (K.qualTyreRace). Scènes tirées des vraies gommes de la Lotus 98T de Kunos (tyres.ini : Q « Qualifying GP86 »
-- en 0, nom court suivi d'une espace à l'avant, puis S, M, H « GP86 ») ; signalé pour toutes les F1 historiques.
-- Chargé par tests/extended.lua.
local F=require('tests/fixture')
local A=require('src/applier')
local C=require('src/config')
local K=C.K
local E=require('src/engine')
local S=require('src/snapshot')
local SV=require('src/startvar')
local Pits=require('src/pits')
local Weather=require('src/weather')
local tests={}
local SHORT={[0]='Q ',[1]='S',[2]='M',[3]='H'}
local LONG={[0]='Qualifying GP86',[1]='Soft GP86',[2]='Medium GP86',[3]='Hard GP86'}
-- Lecture des gommes par le vrai chemin (src/snapshot.lua tyres) avec les noms donnés.
local function read(a,index,short,long)
 short=short or SHORT; long=long or LONG
 local get,getLong,legal=ac.getTyresName,ac.getTyresLongName,ac.areTyresLegal
 ac.getTyresName=function(_,i) return short[i] end; ac.getTyresLongName=function(_,i) return long[i] end; ac.areTyresLegal=function() return true end
 a.compoundIndex=index
 local ok,err=pcall(S.tyres,a)
 ac.getTyresName,ac.getTyresLongName,ac.areTyresLegal=get,getLong,legal
 assert(ok,tostring(err))
 return a
end
local function car(index,position,current,short,long)
 local a={valid=true,control=true,player=false,safetyCar=false,finished=false,pit=false,kmh=0,index=index,position=position,id='lotus_98t',identity='lotus_98t#'..index}
 return read(a,current or 0,short,long)
end
local function grid(n,current,short,long)
 local frame={count=n,cars={},started=false,startIn=5}; local commands={}
 for i=1,n do frame.cars[i]=car(i-1,i,current,short,long); commands[i]={weatherManaged=false,weatherCompound=-1} end
 return frame,commands
end
local OFF={section_strategy=true,strategyStartVariety=false}
tests.LOCK_QUAL_TYRES_READ_210=function()
 assert(K.qualTyreRace==true,'on by default, no visible setting')
 local a=car(0,1,0)
 assert(a.qualTyre[0]==true and not a.qualTyre[1] and not a.qualTyre[2] and not a.qualTyre[3],'Q (trailing space) is the quali compound, S M H are not')
 assert(a.dryCompounds[0] and a.dryCompounds[1] and a.currentTyreIsDry==true,'a quali tyre stays a dry tyre (weather, journal, quali runs)')
 local b=car(0,1,0,{[0]='Q1',[1]='S'},{[0]='Qualifier',[1]='Soft'})
 assert(b.qualTyre[0]==true,'long name with qualif')
 local spaced=car(0,1,0,{[0]=' Q ',[1]='S'},{[0]='Pirelli P',[1]='Soft'})
 assert(spaced.qualTyre[0]==true,'short name Q found with spaces around it, without qualif in the name')
 local c=car(0,1,0,{[0]='QS',[1]='S'},{[0]='Quick Soft',[1]='Soft'})
 assert(not c.qualTyre[0],'a short name starting with Q is not enough')
 assert(SV.avoidQual(a,0) and not SV.avoidQual(a,1),'avoided only when another dry tyre exists')
 assert(SV.raceDry(a)==1,'the softest ranked race tyre replaces it (S)')
 local only=car(0,1,0,{[0]='Q',[1]='W'},{[0]='Qualifying',[1]='Wet'})
 assert(not SV.avoidQual(only,0) and SV.raceDry(only)==-1,'quali tyre as the only dry tyre: kept')
end
tests.LOCK_QUAL_TYRES_GRID_210=function()
 -- Course, avant le départ, variété coupée (défaut) : chaque IA en Q part en S ; aucune en S n'est touchée.
 local frame,commands=grid(6,0)
 frame.cars[4]=car(3,4,1); frame.cars[5]=car(4,5,2)
 SV.step({},frame,commands,OFF,42,true,nil,0)
 for i=1,6 do
  local want=(i==4 or i==5) and -1 or 1
  assert(commands[i].startCompound==want,'car '..i..': '..tostring(commands[i].startCompound))
  if want>=0 then assert(commands[i].startDir=='pneus qualif interdits en course' and commands[i].startPlace==i,'reason and place') end
 end
 -- Joueur, qualifications, après le départ, piste mouillée, météo qui veut une autre gomme : jamais.
 frame,commands=grid(3,0); frame.cars[1].player=true
 SV.step({},frame,commands,OFF,42,true,nil,0); assert(commands[1].startCompound==-1 and commands[2].startCompound==1,'never the player')
 frame,commands=grid(3,0); SV.step({},frame,commands,OFF,42,false,nil,0)
 for i=1,3 do assert((commands[i].startCompound or -1)<0,'qualifying: Q allowed') end
 frame,commands=grid(3,0); frame.started=true; frame.startIn=0; SV.step({},frame,commands,OFF,42,true,nil,0)
 for i=1,3 do assert((commands[i].startCompound or -1)<0,'after the start: nothing') end
 frame,commands=grid(3,0); SV.step({wet=true},frame,commands,OFF,42,true,nil,0)
 for i=1,3 do assert((commands[i].startCompound or -1)<0,'wet track: weather decides') end
 frame,commands=grid(3,0); for i=1,3 do commands[i].weatherManaged=true; commands[i].weatherCompound=3 end
 SV.step({},frame,commands,OFF,42,true,nil,0)
 for i=1,3 do assert(commands[i].startCompound==-1,'weather decision kept') end
 -- Variété allumée : jamais Q pour une IA en S, et l'IA en Q part en S (pas de second changement).
 local on={section_strategy=true,strategyStartVariety=true}
 for seed=1,200 do
  frame,commands=grid(20,1); frame.cars[7]=car(6,7,0)
  SV.step({},frame,commands,on,seed,true,nil,0)
  for i=1,20 do assert(commands[i].startCompound~=0,'variety never picks Q (seed '..seed..')') end
  assert(commands[7].startCompound==1 and commands[7].startDir=='pneus qualif interdits en course','car on Q: race tyre')
 end
 assert(SV.ranks(car(0,1,1)) and SV.ranks(car(0,1,1))[0]==nil,'S M H ranked, Q out of the ranking')
end
tests.LOCK_QUAL_TYRES_PITS_WEATHER_210=function()
 local a=car(0,1,1)
 local rule={pitCompoundChange=true}
 assert(Pits.compound(a,{},rule,{[1]=true},1)==2,'two-compound rule: next unused compound is M, never Q')
 a.compoundIndex=2
 assert(Pits.compound(a,{},rule,{[1]=true,[2]=true},2)==1,'any other compound: S, never Q')
 a.compoundIndex=0
 assert(Pits.compound(a,{},{pitCompoundChange=false},nil,0)==1,'on Q without the rule: fresh race tyres (S), not fresh Q')
 for seed=1,300 do assert(Weather.dryChoice(a,seed)~=0,'back to dry: never Q (seed '..seed..')') end
 local only=car(0,1,0,{[0]='Q',[1]='W'},{[0]='Qualifying',[1]='Wet'})
 assert(Weather.dryChoice(only,1)==0 and Pits.compound(only,{},{pitCompoundChange=false},nil,0)==0,'only dry tyre: kept')
end
tests.LOCK_QUAL_TYRES_WRITTEN_210=function()
 -- Par l'applicateur : la gomme de course posée sur la grille, une ligne de journal, une seule écriture.
 local host=require('tests/host').create(true); local e,f=F.scene('C'); local a=A.new(); assert(A.access(a))
 local lines={}; a.note=function(level,text) lines[#lines+1]=level..' '..text end
 for _,cmd in ipairs(e.commands) do cmd.active=false; cmd.weatherManaged=false; cmd.startCompound=-1 end
 host.sim.isSessionStarted=false; f.started=false
 local c=f.cars[2]; c.kmh=0; host.cars[1].speedKmh=0
 host.tyreCatalog[1]={{short='Q',name='Qualifying GP86'},{short='S',name='Soft GP86'},{short='M',name='Medium GP86'},{short='H',name='Hard GP86'}}
 host.cars[1].compoundIndex=0; c.compoundIndex=0; c.tyreNames={[0]='Q',[1]='S',[2]='M',[3]='H'}; c.tyreLongNames={[0]='Qualifying GP86',[1]='Soft GP86',[2]='Medium GP86',[3]='Hard GP86'}
 local cmd=e.commands[2]; cmd.startCompound=1; cmd.startDir='pneus qualif interdits en course'; cmd.startPlace=3
 A.apply(a,f,e.commands,e.g,1)
 assert(host.cars[1].compoundIndex==1,'race tyre fitted on the grid')
 local n=0; for _,l in ipairs(lines) do if l:find('strategie de depart: '..c.name..' part en S Soft GP86 au lieu de Q Qualifying GP86 (pneus qualif interdits en course, place 3)',1,true) then n=n+1 end end
 assert(n==1,'one line: '..table.concat(lines,' | '))
 local calls=host.calls
 for t=2,12,0.5 do A.apply(a,f,e.commands,e.g,t) end
 assert(host.calls==calls,'written once')
end
tests.LOCK_QUAL_TYRES_ENGINE_210=function()
 -- Par le moteur : course avant le départ, variété coupée, IA 2 lue en Q : commande de gomme de course posée.
 local e,f=F.scene('C',4)
 f.started=false; f.startIn=5
 for i=2,4 do read(f.cars[i],0); f.cars[i].kmh=0; f.cars[i].pit=false end
 read(f.cars[3],1)
 F.tick(e,f,0.1)
 assert(e.commands[2].startCompound==1 and e.commands[4].startCompound==1,'cars on Q: S ('..tostring(e.commands[2].startCompound)..')')
 assert((e.commands[3].startCompound or -1)<0,'car on S: unchanged')
end
-- 2.1.0 (décision du pilote du 14 décembre, course de Spa à 20:58 : voiture de sécurité appelée au premier tour pour une
-- IA au moteur cassé, dépannée en 3 s, neutralisation levée 30 s plus tard, « rappelee avant sa sortie ») : appelée et
-- présente, elle sort toujours ; levée avant sa sortie seulement au délai maximal (tests/review160y.lua SC_RECALLED_160Y).
local function count(e,text) local n=0; for i=1,e.log.limit do if e.log[i].message:find(text,1,true) then n=n+1 end end return n end
local function called()
 local e,f=F.scene('C',5); C.preset('Course','C',e.profiles.C); e.profiles.C.neutralization='sc'; E.changed(e)
 e.g.safetyCarModel='car_5'; F.place(f,5,0,0); f.cars[5].pit=true; f.cars[5].inPitBox=true
 f.cars[1].pit=true; f.cars[1].inPitBox=true
 F.place(f,2,1000,120); F.place(f,3,900,120); F.place(f,4,6000,0)
 local t=e.incidents
 for _=1,900 do F.tick(e,f,0.1); if t.safetyPhase=='call' then break end end
 assert(t.neutral and t.safetyPhase=='call','called')
 -- Sortie des stands connue, meneur à presque un tour d'elle (comme à Spa : incident à 949 m au premier tour).
 assert(e.merge,'merge state'); e.merge.spline=0
 -- IA dépannée aussitôt : plus aucun incident en piste.
 f.cars[4].pit=true; f.cars[4].inPitBox=true
 return e,f,t
end
-- 2.1.0 (décision du pilote du 15 décembre, course de Spa à 07:25 : appelée à 260 s, 90 s d'attente du meneur, sortie
-- 2,6 km devant lui, file jamais regroupée, arrivée neutralisée à 834 s : 12 min pour une épave dégagée en 3 s) : elle
-- sort après le temps d'appel sans attendre le meneur, et rentre au plus un tour (à K.scNominalKmh) après avoir la file
-- derrière elle, peloton regroupé ou non.
tests.LOCK_SC_ALWAYS_OUT_210=function()
 assert(K.scAlwaysOut==true,'on by default, no visible setting')
 local e,f,t=called()
 local since=t.safetySince
 local lifted,left=false,nil
 for _=1,(K.scCallMaxWait+5)*10 do
  F.tick(e,f,0.1)
  if not t.neutral then lifted=true; break end
  if t.safetyPhase~='call' then left=t.safetyPhase; break end
 end
 assert(not lifted,'never lifted while the Safety Car is called (track clear after '..(e.time-since)..' s)')
 assert(left=='exit','the Safety Car goes out ('..tostring(left)..')')
 assert(e.time-since<K.scCallTime+1,'out after the call time, leader far from the pit exit not awaited ('..(e.time-since)..' s)')
 assert(count(e,'voiture de securite: rappelee avant sa sortie')==0,'never recalled before going out')
 -- En piste, file derrière elle (car_2), une voiture loin derrière (car_3, jamais regroupée) : retenue tant que le tour
 -- après la file n'est pas fini, rentrée ensuite.
 local lap=f.length/(K.scNominalKmh/3.6)
 f.cars[5].pit=false; f.cars[5].inPitBox=false; F.place(f,5,3000,120); F.place(f,2,2950,120); F.place(f,3,500,120)
 t.safetyPhase='out'; t.safetyLeft=true; t.safetySince=e.time-K.scMinOut-1; t.neutralUntil=e.time-1
 F.tick(e,f,0.1)
 assert(t.safetyPhase=='out' and t.scLeadAt and math.abs(t.scLeadAt-e.time)<0.5,'queue behind it noted ('..t.safetyPhase..', '..tostring(t.scLeadAt)..')')
 F.place(f,5,3000,120); F.place(f,2,2950,120); F.place(f,3,500,120); F.tick(e,f,0.1)
 assert(t.safetyPhase=='out','not regrouped, less than one lap with the queue: still out')
 t.scLeadAt=e.time-lap-0.5; t.safetySince=e.time-K.scMinOut-1
 F.place(f,5,3000,120); F.place(f,2,2950,120); F.place(f,3,500,120); F.tick(e,f,0.1)
 assert(t.safetyPhase=='in' and count(e,'voiture de securite: rentre ce tour')==1,'one lap after the queue formed: in this lap, regrouped or not ('..t.safetyPhase..')')
 -- Interrupteur coupé : ancien comportement (levée à la durée minimale, rappelée ; regroupement attendu).
 local old=K.scAlwaysOut
 local ok,err=pcall(function()
  K.scAlwaysOut=false
  local e2,f2,t2=called()
  for _=1,(K.scCallMaxWait+5)*10 do F.tick(e2,f2,0.1); if not t2.neutral or t2.safetyPhase~='call' then break end end
  assert(not t2.neutral and count(e2,'voiture de securite: rappelee avant sa sortie')==1,'switch off: lifted before going out, as before')
 end)
 K.scAlwaysOut=old
 assert(ok,tostring(err))
 -- 2.1.0 (série du 15 décembre : version courte, l'attente pendant l'appel n'était plus vérifiée) : neutralisation déjà
 -- longue quand la voiture de sécurité est appelée (passage d'un FCY ou d'une VSC à la voiture de sécurité) : jamais
 -- levée pendant son appel, elle sort.
 local e3,f3,t3=called()
 t3.neutralSince=t3.safetySince-60; t3.neutralUntil=e3.time
 local lifted3,left3=false,nil
 for _=1,(K.scCallTime+5)*10 do
  F.tick(e3,f3,0.1)
  if not t3.neutral then lifted3=true; break end
  if t3.safetyPhase~='call' then left3=t3.safetyPhase; break end
 end
 assert(not lifted3 and left3=='exit','escalated neutralisation: never lifted during the call, the Safety Car goes out ('..tostring(left3)..')')
end
-- 2.1.0 (décision du pilote du 15 décembre, course de Spa à 07:25, 880 s : Button et Karthikeyan en « defense au freinage »
-- dans la file de la voiture de sécurité au dernier tour) : défense au freinage jamais sous neutralisation ni drapeau rouge.
local function defendScene(neutral,mates,each)
 -- Neutralisation (ou drapeau rouge) tenue après chaque mise à jour des incidents : seule la défense est jugée ici.
 local Inc=require('src/incidents'); local orig=Inc.update
 if neutral then Inc.update=function(t,...) orig(t,...); if neutral=='red' then t.red=true else t.neutral=true; t.neutralMode='sc' end end end
 -- Coéquipiers (mates) : calcul du moteur remplacé pendant la scène (2 et 3 de la même écurie).
 local origTeams=E.teamsUpdate
 if mates then E.teamsUpdate=function(x) x.teamMate=x.teamMate or {}; for k=1,K.maxCars do x.teamMate[k]=0 end; x.teamMate[2]=3; x.teamMate[3]=2 end end
 local ok,e,f=pcall(function()
  local e,f=F.scene('C',3)
  e.g.offsetSign=1; e.g.sideSign=1; E.changed(e)
  for i=1,f.count do f.cars[i].sideDot=1 end
  local z=3*f.length+1000
  F.place(f,1,z-5000,100); f.started=true; F.tick(e,f,30)
  for _,i in ipairs({2,3}) do local c=f.cars[i]; c.length=5; c.axleKnown=true; c.axleFront=1.6; c.axleRear=-2; c.mirror=0; c.geomRead=true end
  local function put()
   F.place(f,1,z-5000,100); F.place(f,3,z,250,0); F.place(f,2,z-2,250,4.2)
   f.cars[3].brake=0.95; f.cars[2].brake=0.95; f.cars[2].yawRate=0; f.cars[3].yawRate=0
   local fl=e.fl; fl.known=nil; fl.blind=nil; fl.count=0
   if each then each(e) end
  end
  put(); F.tick(e,f,0.3)
  for _=1,60 do put(); F.tick(e,f,1/60) end
  return e,f
 end)
 Inc.update=orig; E.teamsUpdate=origTeams
 assert(ok,tostring(e))
 return e,f
end
tests.LOCK_DUEL_DEFEND_SC_210=function()
 local function lines(e) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('defense au freinage: ',1,true) then n=n+1 end end return n end
 local green=defendScene(false)
 assert(lines(green)==1 and green.time<(green.states[3].duelDefUntil or 0),'green: the braking defence still works (control)')
 local sc=defendScene(true)
 assert(sc.incidents.neutral,'still neutralised')
 assert(lines(sc)==0 and sc.time>=(sc.states[3].duelDefUntil or 0),'under neutralisation: no braking defence')
 local red=defendScene('red')
 assert(lines(red)==0 and red.time>=(red.states[3].duelDefUntil or 0),'under red flag: no braking defence')
end
-- 2.1.0 (décision du pilote du 15 décembre, Barcelone 08:28 : « peloton non regroupe (1 / 15 dans la file) » à la rentrée
-- de la voiture de sécurité, Monza 08:04 : 0 / 12) : rattrapage plus franc hors de la file, allure propre moins 5 %
-- (avant 10 %) face à une voiture de sécurité à l'allure de son suiveur moins 25 % ; le joueur garde la même référence.
tests.LOCK_SC_CATCH_UP_210=function()
 assert(K.scCatchPct==5 and K.scPacePct==25,'catch-up 5 %, Safety Car 25 % ('..K.scCatchPct..', '..K.scPacePct..')')
 -- Écart de vitesse relatif d'une voiture qui recolle, à allure de référence égale : au moins 18 % (avant 13,6 %).
 local close=(1/(1+K.scCatchPct/100))/(1/(1+K.scPacePct/100))-1
 assert(close>=0.18,'closing speed at least 18 % ('..close..')')
end
-- 2.1.0 (décision du pilote du 15 décembre, course de Melbourne : voiture de sécurité « rentre ce tour », entrée des
-- stands manquée à 222 km/h, ligne franchie loin devant la file ; au vert, « reprise: 16 voiture(s) hors de la file,
-- depassement permis aussitot ») : la file est comptée depuis sa tête, jamais depuis elle.
local Inc210=require('src/incidents')
local function count210(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
local function scScene210()
 local e,f=F.scene('C',5); C.preset('Course','C',e.profiles.C); e.profiles.C.neutralization='sc'; E.changed(e)
 e.g.safetyCarModel='car_5'; F.place(f,5,0,0); f.cars[5].pit=true; f.cars[5].inPitBox=true
 f.cars[1].pit=true; f.cars[1].inPitBox=true
 F.place(f,2,1000,120); F.place(f,3,900,120); f.cars[2].position=1; f.cars[3].position=2
 F.place(f,4,6000,0)
 for _=1,900 do F.tick(e,f,0.1); if e.incidents.safetyPhase=='place' then break end end
 assert(e.incidents.neutral and e.incidents.safetyPhase=='place','safety car to be placed')
 F.place(f,4,6000,60); f.cars[4].pit=true
 F.place(f,5,1200,80); f.cars[5].pit=false; f.cars[5].inPitBox=false; F.tick(e,f,0.5)
 assert(e.incidents.safetyPhase=='out','on track')
 return e,f,e.incidents
end
tests.LOCK_SC_MISSED_PIT_RESTART_210=function()
 local e,f,t=scScene210()
 F.place(f,2,1150,100); F.place(f,3,1100,100)
 for _=1,4000 do F.tick(e,f,0.5); if t.safetyPhase=='in' then break end end
 assert(t.safetyPhase=='in','coming in this lap')
 -- Une voiture ailleurs sur le circuit (hors de la file), puis l'entrée des stands manquée : ligne franchie à pleine
 -- allure, 700 m devant la tête de la file.
 F.place(f,4,f.length-5000,100); f.cars[4].pit=false
 F.place(f,5,f.length-100,220); F.place(f,2,f.length-800,100); F.place(f,3,f.length-900,100); F.tick(e,f,0.1)
 F.place(f,5,100,220); F.tick(e,f,0.1)
 assert(not t.neutral and t.restart and count210(e,'voiture de securite: ligne franchie sans rentrer')==1,'green, line crossed without coming in')
 assert(t.cars[2].restart and t.cars[3].restart,'the queue behind its head: no overtaking until the line')
 -- Hors de la file : la voiture 4 (ailleurs sur le circuit) et le joueur (voie des stands).
 assert(not t.cars[4].restart and not t.cars[1].restart and count210(e,'reprise: 2 voiture(s) hors de la file, depassement permis aussitot')==1,'a car elsewhere on the track races at once')
 assert(count210(e,'reprise: file comptee depuis')==1,'logged')
end
-- 2.1.0 (même décision) : file étirée à sa rentrée : coupure au journal (voiture, écart, vitesse de la voiture de sécurité).
tests.LOCK_SC_QUEUE_BREAK_LOGGED_210=function()
 local e,f,t=scScene210()
 F.place(f,2,1150,100); F.place(f,3,6000,100)
 for _=1,4000 do F.tick(e,f,0.5); if t.safetyPhase=='in' then break end end
 assert(t.safetyPhase=='in' and count210(e,'voiture de securite: peloton non regroupe (1 / 2 dans la file)')==1,'not bunched, in')
 assert(count210(e,'voiture de securite: file coupee devant '..f.cars[3].name..', a ')==1 and count210(e,' m de '..f.cars[2].name..' (voiture de securite a ')==1,'break logged')
 -- Même décision (Nürburgring, coupure inexpliquée) : vitesse, limite de l'app, cible, état, voiture devant.
 assert(count210(e,'voiture de securite: coupure, '..f.cars[3].name..' a ')==1 and count210(e,', '..f.cars[2].name..' devant a ')==1 and count210(e,'(limite de l app ')==1,'break details logged')
 -- Coupure juste derrière elle.
 local e2,f2,t2=scScene210()
 F.place(f2,2,4000,100); F.place(f2,3,3900,100)
 for _=1,4000 do F.tick(e2,f2,0.5); if t2.safetyPhase=='in' then break end end
 assert(t2.safetyPhase=='in' and count210(e2,'voiture de securite: file coupee juste derriere elle, '..f2.cars[2].name..' a ')==1,'break right behind it logged')
end
-- 2.1.0 (décision du pilote du 15 décembre, course du Red Bull Ring) : places à rendre sous voiture de sécurité.
-- (1) IA qui a doublé la voiture de sécurité et roule devant elle, la voiture de sécurité ne repasse pas (retenue
-- juste derrière, lente) : sa propre règle seulement (place laissée), jamais « rend la place » ni infraction des
-- sanctions des IA au bout de K.aiGiveBackMax s.
tests.LOCK_SC_GIVE_BACK_STUCK_210=function()
 local e,f,t=scScene210()
 local sc=f.cars[5].name
 F.place(f,5,1200,60); F.place(f,2,1190,60); F.place(f,3,1100,60)
 for _=1,10 do F.tick(e,f,0.1) end
 F.place(f,2,1212,55); F.place(f,5,1200,55)
 for _=1,(K.aiGiveBackMax+10)*10 do F.tick(e,f,0.1) end
 assert(count210(e,'voiture de securite: doublee par '..f.cars[2].name)==1,'pass of the Safety Car seen')
 assert(count210(e,'rend la place a '..sc)==0 and count210(e,'a double '..sc)==0,'never owed nor sanctioned by the AI sanctions')
 assert(count210(e,'voiture de securite: retenue derriere '..f.cars[2].name..' qui l a doublee, place laissee')==1,'its own rule: place left')
 -- Comme au Red Bull Ring : la voiture de sécurité sous K.scDownKmh derrière elle (sa règle ne regarde plus).
 local e2,f2,t2=scScene210()
 F.place(f2,5,1200,60); F.place(f2,2,1190,60); F.place(f2,3,1100,60)
 for _=1,10 do F.tick(e2,f2,0.1) end
 F.place(f2,2,1212,33); F.place(f2,5,1200,33)
 for _=1,(K.aiGiveBackMax+10)*10 do F.tick(e2,f2,0.1) end
 assert(count210(e2,'rend la place a '..sc)==0 and count210(e2,'a double '..sc)==0 and (e2.penalties.ai.count[2] or 0)==0,'slow Safety Car: never owed nor sanctioned')
end
-- (2) IA qui doit une place sous neutralisation et part en tête-à-queue pendant le délai : place abandonnée, aucune
-- infraction.
tests.LOCK_OWE_PASSER_INCIDENT_210=function()
 local e,f,t=scScene210()
 F.place(f,2,1150,60); F.place(f,3,1140,70); for _=1,10 do F.tick(e,f,0.1) end
 F.place(f,3,1160,70); F.tick(e,f,0.1)
 assert(e.penalties.ai.owe[3]==2 and count210(e,'sanction IA: '..f.cars[3].name..' rend la place a '..f.cars[2].name)==1,'owes the place')
 local orig=Inc210.update
 Inc210.update=function(x,...) local r=orig(x,...); x.cars[3].incident=true; return r end
 local ok,err=pcall(function() for _=1,(K.aiGiveBackMax+5)*10 do F.tick(e,f,0.1) end end)
 Inc210.update=orig
 assert(ok,tostring(err))
 -- État des sanctions (le journal de la scène déborde : « incident termine » à chaque image).
 assert(e.penalties.ai.owe[3]==nil,'dropped: the car owing the place crashed')
 assert((e.penalties.ai.count[3] or 0)==0 and not e.penalties.ai.dq[3],'never sanctioned')
end
-- 2.1.0 (décision du pilote du 15 décembre, Imola : Ralf Schumacher en « defense au freinage » contre Trulli, son
-- 2.1.0 (décision du pilote du 16 décembre ; Laguna Seca : défense au freinage pendant que l'autre cédait, les deux
-- restés côte à côte, l'autre poussé dehors puis tête-à-queue) : jamais contre une voiture qui lui cède ; levée dès
-- qu'elle cède, une ligne au journal.
tests.LOCK_DUEL_DEFEND_YIELDER_SCENE_210=function()
 local function lines(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
 local yielder=defendScene(false,false,function(e) local s=e.states[2]; s.cornerGaveTo=3; s.cornerGiveUntil=e.time+10 end)
 assert(lines(yielder,'defense au freinage: ')==0 and yielder.time>=(yielder.states[3].duelDefUntil or 0),'car giving way alongside: no braking defence')
 local calls=0
 local lifted=defendScene(false,false,function(e) calls=calls+1; if calls==20 then local s=e.states[2]; s.cornerGaveTo=3; s.cornerGiveUntil=e.time+10 end end)
 assert(lines(lifted,'defense au freinage: ')==1,'defence started before it gave way')
 assert(lines(lifted,'defense au freinage levee: Driver_3, Driver_2 lui cede')==1,'defence lifted when it gave way')
 assert(lifted.time>=(lifted.states[3].duelDefUntil or 0),'no defence left')
end
-- coéquipier chez Toyota) : jamais contre son coéquipier, comme les autres défenses.
tests.LOCK_DUEL_DEFEND_MATE_210=function()
 assert(K.teams,'teams on')
 local function lines(e) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('defense au freinage: ',1,true) then n=n+1 end end return n end
 local rivals=defendScene(false)
 assert(lines(rivals)==1,'rivals: braking defence (control)')
 local mates=defendScene(false,true)
 assert(require('src/director').isMate(mates,3,2),'teammates in the scene')
 assert(lines(mates)==0 and mates.time>=(mates.states[3].duelDefUntil or 0),'teammate alongside: no braking defence')
end
-- 2.1.0 (décision du pilote du 15 décembre, Imola : voiture de sécurité au premier tour, Ralf Schumacher à 602 m de la
-- file, « cible de la neutralisation 160 km/h ») : allure inconnue, aucune voiture à moins de K.scWatch m devant : aucune
-- limite de rattrapage ; plus près : limite comme avant.
tests.LOCK_SC_CATCH_UNKNOWN_PACE_210=function()
 local Delta=require('src/delta')
 local e,f,t=scScene210()
 F.place(f,5,1200,110); F.place(f,2,1150,110); F.place(f,3,300,160); F.tick(e,f,0.1)
 assert(t.safetyPhase=='out','on track')
 assert(Delta.pace(e.delta,e.states,3,Delta.bin(f.cars[3].spline,e.delta.bins),false)==0,'pace unknown (first lap)')
 local far=Inc210.cap(t,f,3,e.run,e.delta,e.states,0)
 assert(far>=K.unlimitedSpeed,'far from the queue, pace unknown: no limit ('..far..')')
 -- Plus près d'une voiture de la file (150 m derrière la voiture 2, elle-même loin d'elle) : la limite d'avant.
 F.place(f,2,600,110); F.place(f,3,450,160); F.tick(e,f,0.1)
 local near=Inc210.cap(t,f,3,e.run,e.delta,e.states,0)
 assert(near<K.unlimitedSpeed and math.abs(near-(math.max(K.scNominalKmh,f.cars[5].kmh)+K.scCatchUp))<1,'within '..K.scWatch..' m of the car in front: limited as before ('..near..')')
 local lead=Inc210.cap(t,f,2,e.run,e.delta,e.states,0)
 assert(lead>=K.unlimitedSpeed,'car 2, 600 m behind the Safety Car: no limit ('..lead..')')
end
-- 2.1.0 (décision du pilote du 15 décembre, Mugello : « defense au freinage » croisée, Klien contre Fisichella puis
-- Fisichella, qui venait de lui céder le virage, contre Klien, 0,5 s après ; environ une défense sur deux dans toutes les
-- courses gardées) : une seule défend.
tests.LOCK_DUEL_DEFEND_CROSSED_210=function()
 local function lines(e) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('defense au freinage: ',1,true) then n=n+1 end end return n end
 local free=defendScene(false)
 assert(lines(free)==1 and free.states[3].duelDefVs==2,'control: car 3 defends against car 2, remembered')
 -- La voiture d'à côté (2) défend déjà contre elle (3) : la première garde la défense.
 local crossed=defendScene(false,false,function(e) e.states[2].duelDefVs=3; e.states[2].duelDefAt=e.time end)
 assert(lines(crossed)==0 and crossed.time>=(crossed.states[3].duelDefUntil or 0),'the other car already defends against it: no crossed defence')
 -- Défense de la voiture 2 contre une autre voiture : sans effet sur elle.
 local other=defendScene(false,false,function(e) e.states[2].duelDefVs=1; e.states[2].duelDefAt=e.time end)
 assert(lines(other)==1,'the other car defends against someone else: defence as usual')
 -- Elle vient de céder le virage à la voiture 2 : pas de défense contre elle.
 local ceded=defendScene(false,false,function(e) e.states[3].cornerLogTo=2; e.states[3].cornerLogAt=e.time end)
 assert(lines(ceded)==0,'just gave the corner to that car: no defence against it')
 -- Il y a plus de K.duelDefLogGap s : défense comme avant.
 local old=defendScene(false,false,function(e) e.states[2].duelDefVs=3; e.states[2].duelDefAt=e.time-K.duelDefLogGap-1; e.states[3].cornerLogTo=2; e.states[3].cornerLogAt=e.time-K.duelDefLogGap-1 end)
 assert(lines(old)==1,'long ago: defence as usual')
end
-- 2.1.0 (pilote, 15 décembre, pack F1 2026 : « bien analyser l'overtake ») : l'Overtake Mode laisse une ligne par
-- armement et un total au bilan de course ; aucun effet sur la conduite (gain et armement comme OVERTAKE_MODE_BOOST).
tests.LOCK_OVERTAKE_MODE_LOGGED_210=function()
 local RS=require('src/racestats')
 local function lap(mode,gap)
  local e,f=F.scene('C',3); e.profiles.C.overtakeMode=mode; e.profiles.C.overtakeEnabled=false; E.changed(e)
  F.place(f,2,9450,100); F.place(f,3,9450+gap,100); F.place(f,1,2000,100)
  F.tick(e,f,3,true)
  return e
 end
 local on=lap(true,24.4)
 assert(on.states[2].overtakeArmed and count210(on,'overtake mode: ')==1 and count210(on,' arme derriere ')==1,'armed at the detection point: one line')
 assert(count210(lap(false,24.4),'overtake mode: ')==0,'rule off: no line')
 assert(count210(lap(true,60),'overtake mode: ')==0,'more than a second behind: no line')
 -- Total du bilan : compté seulement pendant une course suivie.
 local t=RS.new(); RS.overtake(t); assert(t.otArm==0,'not counted before the race is followed')
 t.started=1; RS.overtake(t); RS.overtake(t); assert(t.otArm==2,'counted during the race')
 t.done=true; RS.overtake(t); assert(t.otArm==2,'not counted after the summary')
end
return tests
