-- 2.0.6 (passe 31, course du pilote du 30 novembre à 12:13, 22 IA : IA « ne peut plus rouler » (suspension cassée) à 3,7 m
-- de la trajectoire, repartie seule 5 s plus tard, incident terminé et verdict oublié, puis au pas (16-30 km/h) devant 6 à
-- 7 voitures, jamais dépannée ; décision du pilote du 30 novembre : une IA qui ne peut plus rouler est retirée de la piste
-- aussitôt, VSC en course, puis dépannée à son stand (abandon, garée) ; une IA endommagée qui roule encore : comme avant).
-- Chargé par tests/extended.lua. Noms LOCK_*_206 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local J=require('src/journal')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
-- Course (règles F1 : VSC), sans drapeau rouge, déplacement de CSP en service (e.teleportCap, comme en jeu) : joueur à
-- -6000 m, voiture 2 à -4000 m, voiture 3 à 1000 m, voiture 4 derrière elle ; toutes à 150 km/h.
local function scene(profile,mode,count)
 local e,f=F.scene(profile or 'C',count or 4); local p=e.profiles[profile or 'C']
 p.neutralization=mode or 'vsc'; p.redFlagEnabled=false
 E.changed(e); e.startedAt=-1000; e.teleportCap=true
 F.place(f,1,-6000,150); F.place(f,2,-4000,150); F.place(f,3,1000,150)
 if f.count>=4 then F.place(f,4,-2000,150) end
 F.tick(e,f,1)
 return e,f,e.incidents
end
-- Voiture 3 à z m, kmh km/h, LAT m de la trajectoire (3,7 m, la course du 30 novembre), suspension (0,56 : cassée),
-- voiture 4 behind m derrière elle à 80 km/h (nil : loin derrière, à -2000 m) ; une image.
-- 2.0.8-test2h5 (décision du pilote du 6 décembre, accord pour adapter ce verrou) : IA cassée hors de la trajectoire : jaune
-- local seulement (LOCK_BROKEN_OFF_LINE_LOCAL_208) ; la VSC de LOCK_BROKEN_CAR_REMOVED_206 se joue sur la trajectoire.
local LAT=3.7
local BEHIND=80 -- vitesse de la voiture 4 quand elle suit (km/h)
local function frame(e,f,z,kmh,susp,behind)
 local a=F.place(f,3,z,kmh,LAT); a.damageSuspension=susp
 if f.count>=4 then if behind then F.place(f,4,z-behind,BEHIND) else F.place(f,4,-2000,150) end end
 F.tick(e,f,1/60)
 return a
end
-- Arrêtée à 1000 m jusqu'au verdict (ou à l'incident pour une voiture qui roule encore), au plus 10 s.
local function crash(e,f,susp,behind)
 local c=e.incidents.cars[3]
 for _=1,600 do frame(e,f,1000,0,susp,behind); if c.cannot or c.rejoinTries>0 then break end end
 return c
end
-- Dépannage vu par l'instantané à l'image suivante : voiture 3 à son stand (saut de position).
local function towed(e,f)
 local a=f.cars[3]; a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0; a.teleport=true
 F.tick(e,f,1/60); a.teleport=false
end

-- Scène de la course : verdict, VSC aussitôt (sur la trajectoire, 0,5 m ; 2.0.8-test2h5 : à 3,7 m, jaune local seulement,
-- LOCK_BROKEN_OFF_LINE_LOCAL_208) ; immobile puis au pas avec des voitures
-- derrière : dépannée au plus K.unfitTowMax s après le verdict ; abandon, garée ; une ligne ; fin de VSC par la règle
-- d'avant. Verdict gardé quand elle repart, se traîne et que l'incident finit (dépannage différé). Témoin : endommagée
-- mais capable de rouler : ni VSC, ni dépannage, même arrêt aux stands qu'avant. Jamais le joueur.
tests.LOCK_BROKEN_CAR_REMOVED_206=function()
 local bound=K.unfitTowMax or 3
 LAT=0.5
 local okLine,errLine=pcall(function()
 local e,f,t=scene(); local c=crash(e,f,0.56,25)
 assert(c.cannot=='suspension cassee' and count(e,'IA accidentee ne peut plus rouler: suspension cassee, Driver_3')==1,'scene: verdict')
 local at=t.now
 assert(t.neutral and t.neutralMode=='vsc','VSC declared at the verdict, on the line (0.5 m)')
 local line='neutralisation: vsc (IA hors d etat de rouler : Driver_3)'
 assert(count(e,line)==1,'own reason in the journal')
 assert(J.english(line)=='neutralisation: vsc (AI unable to drive: Driver_3)',tostring(J.english(line)))
 -- Immobile 1 s, puis au pas à 30 km/h, voiture 4 juste derrière : dépannée au plus K.unfitTowMax s après le verdict.
 local z=1000; local towAt=nil
 for n=1,math.floor((bound+1)*60) do
  local kmh=n<=60 and 0 or 30; z=z+kmh/3.6/60
  frame(e,f,z,kmh,0.56,25)
  if e.commands[3].recover then towAt=t.now; break end
 end
 assert(towAt and towAt-at<=bound+0.05,'towed within K.unfitTowMax s ('..tostring(towAt and towAt-at)..')')
 local cmd=e.commands[3]
 assert(cmd.recoverUnfit and cmd.recoverReason=='cassee' and cmd.recoverNeutral=='VSC','tow for a car unable to drive, VSC said ('..tostring(cmd.recoverReason)..')')
 assert(e.states[3].retirePending=='cassee','race, broken: retirement pending, as a broken car towed')
 assert(not e.commands[4].recover and not e.commands[1].recover,'only that car')
 -- Journal du dépannage (applicateur) : une ligne, en anglais aussi.
 do
  local A=require('src/applier'); local host=require('tests/host').create(true); local a=A.new(); assert(A.access(a))
  local notes={}; a.note=function(level,text,index) notes[#notes+1]=text end
  local saved={}; for i=1,f.count do saved[i]=e.commands[i].active; if i~=3 then e.commands[i].active=false end end
  A.apply(a,f,e.commands,e.g,t.now)
  for i=1,f.count do e.commands[i].active=saved[i] end
  local text='IA hors d etat de rouler: Driver_3 retiree de la piste (VSC, depannee a son stand)'
  local n=0; for _,s in ipairs(notes) do if s==text then n=n+1 end; assert(not s:find('IA immobile depannee',1,true),'no other tow line') end
  assert(host.teleports==1 and n==1,'towed once, one line ('..host.teleports..', '..table.concat(notes,' | ')..')')
  assert(J.english(text)=='AI unable to drive: Driver_3 removed from the track (VSC, recovered to its pit box)',tostring(J.english(text)))
 end
 -- À son stand : abandon, garée, une ligne ; plus de verdict.
 towed(e,f); F.tick(e,f,1/60)
 assert(e.states[3].retired and e.commands[3].scPark and e.commands[3].parkReason=='retired','retired, parked until the end')
 assert(count(e,'IA abandonnee: Driver_3 depannee a son stand (cassee), hors course')==1,'retirement line, as for a broken car towed')
 assert(not c.unfit,'verdict gone with the car')
 -- Fin de VSC par la règle d'avant : au plus tôt la durée minimale réglée depuis son début, K.neutralClearHold s après
 -- la piste dégagée.
 -- 2.0.8 (décision du pilote du 7 décembre, accord pour adapter cette seule assertion) : VSC sans durée minimale : fin
 -- K.neutralClearHold s après la piste dégagée (dépannée au verdict : ~13 s au lieu de 30).
 local since=t.neutralSince; local ending=nil
 for _=1,60*120 do F.tick(e,f,1/60); if t.ending then ending=t.endingUntil-(K.vscEnding or 0); break end end
 local want=towAt+(K.neutralClearHold or 10)
 assert(ending and math.abs(ending-want)<0.1,'VSC ends by the existing rule ('..tostring(ending and ending-since)..')')
 for _=1,math.floor(((K.vscEnding or 12)+1)*60) do F.tick(e,f,1/60) end
 assert(not t.neutral and count(e,'drapeau vert: fin de neutralisation')==1,'green flag ('..tostring(t.neutral)..' '..count(e,'drapeau vert')..' '..count(e,'neutralisation')..')')
 -- Verdict gardé : dépannage différé (borne levée), elle repart et se traîne à 16-30 km/h 20 s, voiture 4 juste
 -- derrière ; l'incident finit, le verdict reste, la VSC aussi ; voiture 4 partie : dépannée aussitôt.
 local old=K.unfitTowMax; K.unfitTowMax=1e6
 local ok,err=pcall(function()
  local g,h,u=scene(); local d=crash(g,h,0.56,25)
  assert(d.cannot,'scene: verdict')
  local y=1000
  for n=1,20*60 do local kmh=16+14*(n%120)/120; y=y+kmh/3.6/60; frame(g,h,y,kmh,0.56,25); assert(not g.commands[3].recover,'not towed while a car is right behind') end
  assert(count(g,'incident termine')==1 and not d.incident,'scene: incident over while crawling')
  assert(d.unfit=='suspension cassee' and u.neutral and u.neutralMode=='vsc','verdict kept while it crawls, VSC kept')
  y=y+0.5; frame(g,h,y,30,0.56,nil)
  assert(g.commands[3].recover and g.commands[3].recoverUnfit,'towed as soon as the car behind is gone')
 end)
 K.unfitTowMax=old; assert(ok,err)
 end)
 LAT=3.7; assert(okLine,errLine)
 -- Décision du pilote du 30 novembre (Q2) : IA intacte jugée incapable de repartir (essais sans effet) : dépannée au
 -- plus K.unfitTowMax s après le verdict, sans neutralisation, raison d'avant (en piste), jamais abandonnée.
 -- 2.0.8-test2h5 : sur la trajectoire (0,5 m ; hors d'elle, la règle du 6 décembre coupe déjà toute neutralisation), délai
 -- d'incident majeur au maximum du réglage (60 s) pour que le verdict tombe avant la règle d'immobilisation ordinaire.
 do
  LAT=0.5
  local g,h,u=scene(); local d=u.cars[3]
  g.profiles.C.majorIncidentTime=60; E.changed(g); g.teleportCap=true
  local seen=false
  for _=1,90*60 do frame(g,h,1000,0,0,nil); seen=seen or u.neutral; if d.cannot then break end end
  assert(tostring(d.cannot):find('^ne repart pas apres %d essai'),'scene: intact car, no restart after its attempts ('..tostring(d.cannot)..')') -- 2.0.8-test2h22 : un seul essai sur la trajectoire (décision du pilote du 7 décembre)
  local v=u.now; local tow=nil
  for _=1,math.floor((bound+1)*60) do if g.commands[3].recover then tow=u.now; break end; frame(g,h,1000,0,0,nil); seen=seen or u.neutral end
  assert(tow and tow-v<=bound+0.05 and g.commands[3].recoverUnfit and g.commands[3].recoverReason=='en piste','intact: towed within K.unfitTowMax s')
  assert(not seen and not u.neutral and count(g,'neutralisation: vsc')==0 and g.commands[3].recoverNeutral==nil,'intact: no neutralisation')
  assert(g.states[3].retirePending==nil,'intact: never retired (repaired, races again)')
  assert(v<60,'scene: verdict before the ordinary major-incident delay ('..tostring(v)..')')
  LAT=3.7
 end
 -- Joueur cassé, arrêté en piste : jamais (aucun verdict, aucun dépannage, aucune VSC).
 do
  local g,h,u=scene()
  local p=h.cars[1]
  for _=1,8*60 do F.place(h,1,3000,0,0.5); p.damageSuspension=0.9; F.tick(g,h,1/60); assert(not g.commands[1].recover,'never the player') end
  assert(not u.cars[1].unfit and not u.neutral,'player: no verdict, no VSC')
 end
 -- Témoin : endommagée (suspension 0,35) mais capable de rouler, arrêtée à 3,7 m de la trajectoire puis au pas : ni VSC,
 -- ni dépannage, arrêt aux stands pour dégâts comme avant (règle coupée : même journal pour elle, mêmes commandes).
 local function witness(on)
  local was=K.unfitTow; K.unfitTow=on
  local res
  local ok2,err2=pcall(function()
   local g,h,u=scene(); g.run.damagePit=true; g.profiles.C.damagePit=true; E.changed(g); g.teleportCap=true
   local d=crash(g,h,0.35,nil)
   assert(d.rejoinTries>0 and not d.cannot,'witness: restart requested, no verdict')
   local y=1000; local seen=false; local rec=false; local pit=false
   for n=1,15*60 do local kmh=n<=120 and 0 or 30; y=y+kmh/3.6/60; frame(g,h,y,kmh,0.35,nil); seen=seen or u.neutral; rec=rec or g.commands[3].recover; pit=pit or g.commands[3].rulePit end
   local lines={}; for k=1,g.log.limit do local r=g.log[k]; if r and r.message and r.message:find('Driver_3',1,true) then lines[#lines+1]=string.format('%.2f %s',r.time or 0,r.message) end end
   res={seen=seen,rec=rec,pit=pit,unfit=d.unfit,journal=table.concat(lines,'\n')}
  end)
  K.unfitTow=was; assert(ok2,err2); return res
 end
 local w,ref=witness(true),witness(false)
 assert(not w.seen and not w.rec and not w.unfit,'damaged car that can drive: no VSC, no tow')
 assert(w.pit,'pit call as before')
 assert(w.journal==ref.journal and w.pit==ref.pit,'same journal and pit call as with the rule off')
end

-- 2.0.8-test2h5 (courses du pilote du 6 décembre : VSC de 42 s pour une IA cassée à 3,4 m de la trajectoire, dépannée 3 s
-- plus tard ; décision du pilote du 6 décembre) : IA cassée hors de la trajectoire (3,7 m, et 3,4 m de la course) : jaune
-- local, aucune neutralisation, dépannée au plus K.unfitTowMax s après le verdict, abandon comme une IA cassée ; témoin
-- sur la trajectoire (1,5 m) : VSC comme avant.
tests.LOCK_BROKEN_OFF_LINE_LOCAL_208=function()
 local bound=K.unfitTowMax or 3
 for _,lat in ipairs({3.7,3.4}) do
  LAT=lat
  local e,f,t=scene(); local c=crash(e,f,0.56,25)
  local at=t.now
  assert(c.cannot=='suspension cassee','scene: verdict ('..lat..' m)')
  assert(not t.neutral and count(e,'neutralisation:')==0,lat..' m off the line: no neutralisation')
  local towAt=nil
  for _=1,math.floor((bound+1)*60) do frame(e,f,1000,0,0.56,25); assert(not t.neutral,'still no neutralisation'); if e.commands[3].recover then towAt=t.now; break end end
  assert(towAt and towAt-at<=bound+0.05 and e.commands[3].recoverUnfit and e.commands[3].recoverNeutral==nil,'towed within K.unfitTowMax s, no neutralisation said')
  assert(e.states[3].retirePending=='cassee','retired as a broken car')
 end
 LAT=1.5
 local e,f,t=scene(); local c=crash(e,f,0.56,25)
 LAT=3.7
 assert(c.cannot and t.neutral and t.neutralMode=='vsc','witness: on the line (1.5 m): VSC as before')
end

-- Voiture juste derrière l'endroit : dépannage attendu (règle de reprise), puis fait dès qu'elle est partie, ou à la
-- borne K.unfitTowMax s ; piste libre : à l'image du verdict.
tests.LOCK_BROKEN_CAR_NOT_TOWED_UNSAFE_206=function()
 local bound=K.unfitTowMax or 3
 -- Libre : à l'image du verdict.
 local e,f,t=scene(); local c=crash(e,f,0.56,nil)
 assert(c.cannot,'scene: verdict')
 assert(e.commands[3].recover and e.commands[3].recoverUnfit,'track clear: towed at the verdict')
 -- Voiture 4 à 15 m derrière (80 km/h) : attend ; partie après 1 s : dépannée aussitôt.
 e,f,t=scene(); c=crash(e,f,0.56,15)
 assert(c.cannot and not e.commands[3].recover,'a car right behind: the tow waits')
 local at=t.now
 for _=1,60 do frame(e,f,1000,0,0.56,15); assert(not e.commands[3].recover,'still waiting') end
 frame(e,f,1000,0,0.56,nil)
 assert(e.commands[3].recover and t.now-at<1.1,'then towed as soon as it is gone')
 -- Elle reste juste derrière : dépannée à la borne, jamais plus tard.
 e,f,t=scene(); c=crash(e,f,0.56,15); at=t.now
 local towAt=nil
 for _=1,math.floor((bound+1)*60) do frame(e,f,1000,0,0.56,15); if e.commands[3].recover then towAt=t.now; break end end
 assert(towAt and towAt-at>=bound-0.05 and towAt-at<=bound+0.05,'towed at the bound ('..tostring(towAt and towAt-at)..')')
 -- Fenêtre protégée du départ (premier tour, règle large de la reprise) : voiture lancée à 300 m derrière : attend la
 -- borne ; hors de la fenêtre, la même voiture : dépannée au verdict.
 -- 2.0.8-test2h15 (premier tour jugé comme la course, décision du pilote du 7 décembre ; adapté avec son accord) : voiture
 -- lancée à 100 m derrière (dans p.rejoinGap ; avant : 300 m, règle large du départ).
 -- 2.0.8 (série du 8 décembre) : de la règle large il ne reste que le seuil de vitesse (K.rejoinLap1Speed km/h au lieu de
 -- K.rejoinSpeed) : voiture à 20 km/h, comptée seulement dans la fenêtre du départ (avant : 80 km/h, comptée partout).
 assert(K.rejoinLap1Speed<20 and 20<K.rejoinSpeed,'scene: 20 km/h counts only in the start window')
 BEHIND=20
 e,f,t=scene(); e.startedAt=t.now; c=crash(e,f,0.56,100); at=t.now
 assert(c.cannot and t.hotspotPause and not e.commands[3].recover,'start window: a car 100 m behind, the tow waits')
 towAt=nil
 for _=1,math.floor((bound+1)*60) do frame(e,f,1000,0,0.56,100); if e.commands[3].recover then towAt=t.now; break end end
 assert(towAt and towAt-at>=bound-0.05 and towAt-at<=bound+0.05,'start window: towed at the bound ('..tostring(towAt and towAt-at)..')')
 e,f,t=scene(); c=crash(e,f,0.56,100); BEHIND=80
 assert(c.cannot and not t.hotspotPause and e.commands[3].recover,'outside the start window: the same car 100 m behind at 20 km/h, towed at the verdict')
end

-- Essais (et course en règles de base) : dépannée dès que la piste le permet, sans neutralisation ; essais : réparée à
-- son stand, jamais abandonnée ; course en règles de base : abandon comme une IA cassée dépannée.
tests.LOCK_BROKEN_CAR_OUTSIDE_RACE_206=function()
 local e,f,t=scene('P'); local c=crash(e,f,0.56,nil)
 assert(c.cannot,'scene: verdict in practice')
 local cmd=e.commands[3]
 assert(cmd.recover and cmd.recoverUnfit and cmd.recoverNeutral==nil,'practice: towed at once, no neutralisation said')
 assert(not t.neutral and count(e,'neutralisation:')==0,'practice: no VSC')
 assert(e.states[3].retirePending==nil,'practice: no retirement')
 towed(e,f); F.tick(e,f,1/60)
 assert(not e.states[3].retired and e.commands[3].pitRepair,'practice: repaired in its pit box')
 -- Course, règles de base (jaune local) : aucune neutralisation, dépannée, abandon (cassée).
 e,f,t=scene('C','local'); c=crash(e,f,0.56,nil)
 assert(e.commands[3].recover and e.commands[3].recoverUnfit and not t.neutral,'race, base rules: towed, no neutralisation')
 assert(e.states[3].retirePending=='cassee','race, base rules: retired as a broken car')
end
return tests
