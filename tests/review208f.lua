-- 2.0.8-test2h13 (course du pilote du 7 décembre sur un circuit urbain, test2h12 : après la reprise du drapeau rouge, une
-- IA sortie de son emplacement s'est arrêtée dans la voie des stands, puis quatre IA intactes libérées après elle sont
-- restées à leur emplacement jusqu'à la fin, frein serré, rien de l'app ne les retenant ; décision du pilote du
-- 7 décembre, questionnaire « Réveil puis pose en piste ») : secours de la sortie des stands (src/incidents.lua,
-- M.rescue). Chargé par tests/extended.lua. Noms LOCK_*_208 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local J=require('src/journal')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
local function line(e,text) for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then return r.message end end end
tests.K_208F=function() assert(K.redRescue==true and K.redRescueWake==10 and K.redRescuePlace==20 and K.redRescueAhead==100 and K.redRescueGap==6 and K.redRescueKmh==80 and K.redRescueMax==120,'rescue constants') end

-- Course (règles F1), voiture de sécurité car_8, joueur P1. Voitures 6 et 7 abandonnées avant le drapeau rouge, garées à
-- leur emplacement (dans la liste de sortie, comme en jeu). Drapeau rouge, tout le monde à son emplacement, relance
-- sous voiture de sécurité, posée puis 200 m en piste : sortie dans l'ordre 1 à 7. o.cap : déplacement de CSP en
-- service (défaut oui) ; o.tow : la voiture 3 vient d'être dépannée (suivie par M.towBack, src/engine.lua).
local function scene(o)
 o=o or {}
 local e,f=F.scene('C',8); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true; e.profiles.C.redFlagHold=20; e.g.safetyCarModel='car_8'; E.changed(e)
 e.positionCap=o.cap~=false; e.teleportCap=true
 F.place(f,8,0,0); f.cars[8].pit=true; f.cars[8].inPitBox=true
 for i=6,7 do local a=F.place(f,i,100+i*20,0); a.pit=true; a.inPitBox=true; e.states[i].retirePending='cassee' end
 F.block(f,{3,4,5},600); F.place(f,2,3000,120)
 for i=1,7 do f.cars[i].position=i end
 F.tick(e,f,K.redIncidentStill+1); local t=e.incidents; assert(t.red and t.safety==8,'scene: red flag')
 assert(e.states[6].retired and e.states[7].retired,'scene: cars 6 and 7 retired')
 for i=2,5 do local a=f.cars[i]; F.place(f,i,100+i*20,0); a.pit=true; a.inPitBox=true end
 F.place(f,1,100,0); f.cars[1].pit=true; f.cars[1].inPitBox=true
 for _=1,200 do if not t.red then break end; F.tick(e,f,0.5) end
 for _=1,120 do if t.safetyPhase=='place' then break end; F.tick(e,f,0.25) end
 assert(t.neutral and t.relaunch and t.neutralMode=='sc' and t.safetyPhase=='place','scene: relaunch under the Safety Car')
 local at=e.commands[8].place*f.length
 f.cars[8].pit=false; f.cars[8].inPitBox=false; F.place(f,8,at,80); F.tick(e,f,0.1)
 F.place(f,8,at+200,80); F.tick(e,f,0.1)
 assert(t.safetyPhase=='out' and t.releaseN==7,'scene: Safety Car on track, seven cars to release')
 if o.tow then local c=e.pits.cars[3]; c.backAt=e.time; c.backFree=e.time; c.backNoted=false; c.backTow=true; c.wakeAt=nil; c.wakeKicks=0 end
 return e,f,t
end
-- Image par image (60 Hz) pendant seconds s, each() après chaque image ; arrêt dès que stop() est vrai.
local function run(e,f,seconds,each,stop) for _=1,math.floor(seconds*60+0.5) do F.tick(e,f,1/60); if each then each() end; if stop and stop() then break end end end
local function opened(t,i) return t.openedAt[i]>-math.huge end
-- Voiture i : quitte la voie des stands dès sa sortie ouverte (loin devant, en piste, à 150 km/h : au-dessus de
-- K.mergeLearnKmh, la jonction n'est pas apprise à cet endroit).
local function away(f,t,i,z) local a=f.cars[i]; if not t.gate[i] and a.pit and opened(t,i) then a.pit=false; a.inPitBox=false; F.place(f,i,z,150) end end

-- LOCK (A) : IA libérée restée immobile à son emplacement : réveillée K.redRescueWake s après l'ouverture de sa sortie (une
-- ligne, puis toutes les K.scKickPeriod s), pose en piste demandée K.redRescuePlace s plus tard, posée hors de la vue du
-- joueur à un point libre K.redRescueAhead m après la hauteur de son emplacement (jonction inconnue), élan
-- K.redRescueKmh km/h ; une ligne à la pose, plus aucune commande ensuite. Une IA réveillée qui part d'elle-même n'est
-- jamais posée ; une IA retenue (réparation d'AC) attend K.redRescueWake s après la fin de la retenue ; jamais les IA
-- abandonnées ni le joueur.
tests.LOCK_RED_RESCUE_208=function()
 local e,f,t=scene()
 local wakes={0,0,0,0,0,0,0}; local placeAt={}; local placeCmd={}
 local moved4=false
 local function each()
  away(f,t,2,5000)
  for i=1,7 do local cmd=e.commands[i]; if cmd.redWake then wakes[i]=wakes[i]+1 end; if (cmd.place or -1)>=0 and not placeAt[i] then placeAt[i]=e.time; placeCmd[i]={place=cmd.place,placeFor=cmd.placeFor,placeKmh=cmd.placeKmh} end end
  -- Voiture 4 : démarre 11 s après l'ouverture de sa sortie, quitte la voie des stands 2 s plus tard.
  local o4=t.openedAt[4]
  if opened(t,4) and e.time-o4>=K.redRescueWake+1 and f.cars[4].pit then f.cars[4].kmh=8; f.cars[4].speed=8/3.6 end
  if opened(t,4) and e.time-o4>=K.redRescueWake+3 and f.cars[4].pit then f.cars[4].pit=false; f.cars[4].inPitBox=false; F.place(f,4,7000,150); moved4=true end
  -- Voiture 5 : réparation d'AC pendant 25 s après l'ouverture de sa sortie.
  local o5=t.openedAt[5]
  f.cars[5].repairingNative=opened(t,5) and e.time-o5<25 or false
 end
 run(e,f,40,each,function() return opened(t,3) end)
 local o3=t.openedAt[3]; assert(opened(t,3),'scene: exit of car 3 open')
 -- Réveil à +10 s, une ligne, puis toutes les K.scKickPeriod s ; aucune pose avant +30 s.
 run(e,f,K.redRescueWake-0.05,each)
 assert(wakes[3]==0 and count(e,'Driver_3 reveillee')==0,'no wake-up before '..K.redRescueWake..' s')
 run(e,f,0.1,each)
 assert(wakes[3]==1 and count(e,'sortie des stands: Driver_3 reveillee, immobile a son emplacement depuis 10 s (sortie ouverte depuis 10 s)')==1,'woken up at '..K.redRescueWake..' s, one line ('..wakes[3]..')')
 assert(J.english(line(e,'Driver_3 reveillee'))=='pit exit: Driver_3 woken up, stopped in its pit box for 10 s (exit open for 10 s)',tostring(J.english(line(e,'Driver_3 reveillee'))))
 run(e,f,K.redRescuePlace-0.2,each)
 assert(not placeAt[3],'no placing before '..(K.redRescueWake+K.redRescuePlace)..' s')
 assert(wakes[3]>=math.floor(K.redRescuePlace/K.scKickPeriod) and wakes[3]<=math.floor(K.redRescuePlace/K.scKickPeriod)+1,'woken up every '..K.scKickPeriod..' s ('..wakes[3]..')')
 run(e,f,0.3,each)
 assert(placeAt[3] and math.abs(placeAt[3]-o3-K.redRescueWake-K.redRescuePlace)<0.1,'placing requested at '..(K.redRescueWake+K.redRescuePlace)..' s')
 assert(count(e,'sortie des stands: Driver_3 toujours immobile apres')==1 and count(e,', pose en piste demandee')==1,'one line for the placing request')
 local want=(f.cars[3].spline+K.redRescueAhead/f.length)%1
 assert(math.abs(placeCmd[3].place-want)*f.length<1,'placed '..K.redRescueAhead..' m after its pit box (junction unknown): '..string.format('%.0f / %.0f m',placeCmd[3].place*f.length,want*f.length))
 assert(placeCmd[3].placeKmh==K.redRescueKmh and type(placeCmd[3].placeFor)=='string' and placeCmd[3].placeFor:find('rescue',1,true),'placing token and launch speed')
 -- Posée (applicateur simulé : voiture vue en piste au point commandé) : une ligne, plus aucune commande.
 local a3=f.cars[3]; a3.pit=false; a3.inPitBox=false; F.place(f,3,placeCmd[3].place*f.length,80)
 local w3=wakes[3]
 run(e,f,1,each)
 assert(count(e,'sortie des stands: Driver_3 posee en piste a ')==1,'one line when placed')
 local placed=line(e,'Driver_3 posee en piste a ')
 assert(placed:find('(tours 1 avant, 1 apres)',1,true) and J.english(placed):find('pit exit: Driver_3 placed on track at ',1,true) and J.english(placed):find('(laps 1 before, 1 after)',1,true),J.english(placed))
 assert(e.commands[3].place==-1 and not e.commands[3].redWake and wakes[3]==w3,'nothing more once placed')
 -- Voiture 4 : réveillée, partie d'elle-même : jamais posée, une ligne.
 assert(moved4 and wakes[4]>=1 and not placeAt[4] and count(e,'sortie des stands: Driver_4 repartie apres 1 reveil(s)')==1,'woken up, moved off by itself: never placed ('..wakes[4]..')')
 assert(J.english('sortie des stands: Driver_4 repartie apres 1 reveil(s)')=='pit exit: Driver_4 moved off after 1 wake-up(s)')
 -- Voiture 5 : réparation d'AC 25 s : réveil K.redRescueWake s après sa fin, pose K.redRescuePlace s plus tard.
 local o5=t.openedAt[5]; assert(opened(t,5),'scene: exit of car 5 open')
 run(e,f,25+K.redRescueWake+K.redRescuePlace+2-(e.time-o5),each)
 assert(wakes[5]>=1 and placeAt[5],'car 5 woken up and placed in the end')
 local first5=line(e,'Driver_5 reveillee')
 assert(first5 and first5:find('depuis 10 s (sortie ouverte depuis 35 s)',1,true),'woken up 10 s after AC repair ended: '..tostring(first5))
 assert(math.abs(placeAt[5]-o5-25-K.redRescueWake-K.redRescuePlace)<0.1,'placing 30 s after AC repair ended ('..string.format('%.1f',placeAt[5]-o5)..' s)')
 -- Abandonnées et joueur : jamais.
 for _,i in ipairs({1,6,7}) do assert(wakes[i]==0 and not placeAt[i] and count(e,'Driver_'..i..' reveillee')==0,'never car '..i) end
 assert(count(e,'jamais posee en piste')==0,'no retirement')
end

-- LOCK (B) : point de pose hors de la vue du joueur, libre, et à K.redRescueGap s au moins de la voiture qui arrive derrière
-- à sa vitesse (une voiture lancée ne trouve jamais une voiture posée lente devant elle) ; à l'allure de la voiture de
-- sécurité, le premier point libre. Jonction connue : K.redRescueAhead m après elle.
tests.LOCK_RED_RESCUE_PLACE_208=function()
 local function placeOf(setup)
  local e,f,t=scene()
  run(e,f,40,function() away(f,t,2,5000) end,function() return opened(t,3) end)
  if setup then setup(e,f,t) end
  local got,gotAt=nil,nil
  run(e,f,K.redRescueWake+K.redRescuePlace+5,function() away(f,t,2,5000); if setup then setup(e,f,t) end; if (e.commands[3].place or -1)>=0 and not got then got=e.commands[3].place*f.length; gotAt=e.time end end,function() return got~=nil end)
  return got,e,f,t,gotAt
 end
 local base=(160+K.redRescueAhead)
 -- Voiture 2 en piste 150 m derrière le point, lancée à 250 km/h : point repoussé à K.redRescueGap s d'elle au moins.
 local fast=placeOf(function(e,f) F.place(f,2,base-150,250) end)
 assert(fast and fast-(base-150)>=250/3.6*K.redRescueGap and fast-base<=K.scPlaceStep*K.scPlaceSteps,'fast car behind: '..tostring(fast)..' m')
 -- À l'allure de la voiture de sécurité (80 km/h), 150 m derrière : le premier point.
 local slow=placeOf(function(e,f) F.place(f,2,base-150,80) end)
 assert(slow and math.abs(slow-base)<1,'Safety Car pace behind: the first point ('..tostring(slow)..' m)')
 -- Joueur en piste 100 m derrière le point : rien tant qu'il le voit ; parti, posée.
 local seenAt
 local away1,e1,f1,t1,at1=placeOf(function(e,f,t) if not seenAt then seenAt=e.time end; local a=f.cars[1]; a.pit=false; a.inPitBox=false; if e.time-seenAt<K.redRescueWake+K.redRescuePlace+3 then F.place(f,1,base-100,150) else F.place(f,1,base+3000,150) end end)
 assert(away1 and at1-seenAt>=K.redRescueWake+K.redRescuePlace+3-0.05,'never in view of the player ('..string.format('%.1f',at1-seenAt)..' s)')
 -- Jonction connue (relevé du circuit) : K.redRescueAhead m après elle.
 local junction=200
 local j=placeOf(function(e,f) e.danger.junction=junction/f.length end)
 assert(j and math.abs(j-junction-K.redRescueAhead)<1,'junction known: '..K.redRescueAhead..' m after it ('..tostring(j)..' m)')
end

-- LOCK (C) : aucun point hors de la vue du joueur en K.redRescueMax s : abandon (garée à son stand, une ligne) ; pendant le
-- secours, M.towBack (IA dépannée) ne réveille, ne replace ni n'abandonne la même voiture. Sans déplacement de CSP :
-- réveil seul (jamais de pose ni d'abandon).
tests.LOCK_RED_RESCUE_FALLBACK_208=function()
 local e,f,t=scene({tow=true})
 local function hide() away(f,t,2,5000); local a=f.cars[1]; a.pit=false; a.inPitBox=false; F.place(f,1,(160+K.redRescueAhead)-10,150) end
 run(e,f,40,hide,function() return opened(t,3) end)
 local o3=t.openedAt[3]
 run(e,f,K.redRescueWake+K.redRescuePlace+K.redRescueMax-0.5,hide)
 assert(not e.states[3].retirePending and not e.states[3].retired and e.commands[3].place==-1,'no spot out of view: still searching')
 assert(count(e,'IA reveillee a son stand')==0 and count(e,'IA bloquee a son emplacement replacee')==0 and count(e,'IA encore aux stands')==0,'the towed-car path leaves the car to the rescue')
 run(e,f,1,hide)
 assert(e.states[3].retired and count(e,'sortie des stands: Driver_3 jamais posee en piste en 120 s (aucun point libre hors de la vue du joueur), abandon')==1,'retired after '..K.redRescueMax..' s, one line')
 assert(count(e,'IA abandonnee: Driver_3 depannee a son stand (toujours bloquee apres la reprise), hors course')==1,'retirement line')
 assert(J.english(line(e,'Driver_3 jamais posee'))=='pit exit: Driver_3 never placed on track in 120 s (no free spot out of the player view), retired')
 assert(e.time-o3>=K.redRescueWake+K.redRescuePlace+K.redRescueMax-0.1,'not before')
 -- Sans déplacement de CSP : réveil seul.
 local g,h,u=scene({cap=false})
 local wakes=0
 run(g,h,40,function() away(h,u,2,5000) end,function() return opened(u,3) end)
 run(g,h,K.redRescueWake+K.redRescuePlace+K.redRescueMax+5,function() away(h,u,2,5000); if g.commands[3].redWake then wakes=wakes+1 end; assert((g.commands[3].place or -1)<0,'never placed without the CSP function') end)
 assert(wakes>=10 and count(g,'pose en piste demandee')==0 and not g.states[3].retired,'without the CSP function: wake-ups only ('..wakes..')')
end

return tests
