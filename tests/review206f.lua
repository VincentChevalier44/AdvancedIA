-- 2.0.6 w (passe 21, course du 26 novembre sur un circuit urbain, décisions du pilote du 26 novembre) : neutralisation
-- tenue par une voiture hors de la trajectoire encore en attente, évitement jamais pour une voiture loin de la
-- trajectoire, sortie des stands après un drapeau rouge, rentrée de la voiture de sécurité après la relance, journal de
-- l'évitement et des voitures restées à leur emplacement, évitement adouci au premier tour devant une voiture plus
-- rapide, voiture en difficulté sous drapeau rouge, voiture de sécurité doublée. Chargé par tests/extended.lua.
-- Noms LOCK_*_206 (tests/LOCKS.md).
-- 2.0.6 (passe 32, décision du pilote du 30 novembre : premier tour attentif coupé par défaut) : scènes réglées par le
-- préréglage Course : premier tour attentif coché exprès (firstLapCare=true), comme avec l'ancien défaut ; assertions
-- inchangées.
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local J=require('src/journal')
local Incidents=require('src/incidents')
local K=C.K
local tests={}
-- Constantes de la passe 21 (repli : valeurs du verrou, pour qu'il échoue proprement sur un arbre plus ancien).
local STILL,STUCK=K.redExitStill or 4,K.redBoxStuckLog or 10
tests.K_206F=function() assert(K.redExitStill==4 and K.redBoxStuckLog==10 and K.avoidLogGap==5 and K.avoidLogRate==3 and K.doubleOnTrackLat==5,'pass 21 constants') end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end

-- ---------------------------------------------------------------------------------------------------------------
-- (1) Course (règles F1 : VSC), sans drapeau rouge ni voiture de sécurité, loin du départ (comme tests/review206b.lua).
-- 2.0.6 (passe 31, décision du pilote du 30 novembre) : fonction de dépannage de CSP en service comme en jeu
-- (e.teleportCap) ; cap=false : sans elle (comportement d'avant, celui d'un CSP sans cette fonction).
local function race(n,mode,setup,cap)
 local e,f=F.scene('C',n or 4); local p=e.profiles.C
 p.neutralization=mode or 'vsc'; p.redFlagEnabled=false
 if setup then setup(e,f,p) end
 E.changed(e); e.startedAt=-1000
 if cap~=false then e.teleportCap=true end
 F.place(f,1,-6000,150); F.place(f,2,-4000,150)
 for i=3,f.count do F.place(f,i,1000*(i-2),150) end
 F.tick(e,f,1)
 return e,f,e.incidents
end
local function stop(f,i,z,x,broken) local a=F.place(f,i,z,0,x); if broken then a.engineLife=0 end; return a end

-- LOCK (D1) : VSC pour une voiture arrêtée sur la trajectoire ; elle est dépannée, une autre voiture s'est arrêtée hors de
-- la trajectoire 20 s après elle (en attente : délai d'incident majeur plus K.majorOffLineExtra s) : aucun vert tant
-- qu'elle attend (avant : vert, puis VSC de nouveau quand elle devenait majeure) ; majeure, la VSC continue ; dépannée,
-- vert après la fin de VSC ordinaire. La ligne « neutralisation: » dit la règle et la voiture.
tests.LOCK_NO_GREEN_PENDING_206=function()
 local e,f,t=race(5,nil,nil,false)
 local major=e.run.majorIncidentTime
 stop(f,3,1000,1.0,true)
 local greens,vscs,pendingAtGreen,firstPending=0,0,false,nil
 local function frames(seconds,action)
  for _=1,math.floor(seconds*60+0.5) do
   local was=t.neutral
   F.tick(e,f,1/60)
   if action then action() end
   if t.cars[4].offPending and not firstPending then firstPending=e.time end
   if was and not t.neutral then greens=greens+1; if t.cars[4].offPending or t.cars[4].incident then pendingAtGreen=true end end
   if not was and t.neutral then vscs=vscs+1 end
  end
 end
 frames(major+2)
 assert(t.neutral and t.neutralMode=='vsc' and vscs==1,'scene: VSC for the car stopped on the line')
 local line='neutralisation: vsc (sur la trajectoire : Driver_3)'
 assert(count(e,line)==1,'VSC line names the rule and the car ('..count(e,'neutralisation: vsc')..')')
 assert(J.english(line)=='neutralisation: vsc (on the AI line: Driver_3)',tostring(J.english(line)))
 -- Voiture 3 dépannée ; voiture 4 arrêtée hors de la trajectoire (3,5 m, moteur cassé : aucun essai de redémarrage).
 frames(20-(major+2))
 f.cars[3].pit=true; f.cars[3].kmh=0
 stop(f,4,2000,3.5,true)
 frames(major+K.majorOffLineExtra-2)
 assert(firstPending~=nil,'scene: the off-line car was pending')
 assert(greens==0 and t.neutral and count(e,'drapeau vert: fin de neutralisation')==0 and count(e,'fin de VSC annoncee')==0,'no green while the off-line car is pending ('..greens..' green(s))')
 frames(6)
 assert(t.neutral and greens==0 and vscs==1,'major now: the same VSC goes on ('..vscs..' VSC)')
 -- Dépannée : fin ordinaire (K.neutralClearHold s, puis fin de VSC annoncée et vert).
 f.cars[4].pit=true; f.cars[4].kmh=0
 frames(K.neutralClearHold+K.vscEnding+3)
 assert(not t.neutral and greens==1 and not pendingAtGreen and count(e,'drapeau vert: fin de neutralisation')==1 and vscs==1,'cleared: green once, no second VSC')
 -- 2.0.6 (passe 31, Q1 a, accord du pilote) : avec la fonction de dépannage de CSP, IA cassées : VSC au verdict de la
 -- première (sa raison) ; la seconde, cassée hors de la trajectoire 20 s plus tard : la même VSC continue (aucun vert),
 -- puis, dépannée : vert une fois, une seule VSC.
 local g,h,u=race(5)
 local was,vsc2,green2=false,0,0
 local function step(seconds) for _=1,math.floor(seconds*60+0.5) do was=u.neutral; F.tick(g,h,1/60); if not was and u.neutral then vsc2=vsc2+1 end; if was and not u.neutral then green2=green2+1 end end end
 stop(h,3,1000,1.0,true); step(4)
 assert(u.neutral and vsc2==1 and count(g,'neutralisation: vsc (IA hors d etat de rouler : Driver_3)')==1,'with the tow function: VSC at the verdict, its own reason')
 step(16); h.cars[3].pit=true; h.cars[3].kmh=0
 stop(h,4,2000,3.5,true); step(major+K.majorOffLineExtra)
 assert(u.neutral and green2==0 and vsc2==1,'second broken car: the same VSC goes on, no green')
 h.cars[4].pit=true; h.cars[4].kmh=0
 step(e.run.neutralizationHold+K.neutralClearHold+K.vscEnding+3)
 assert(not u.neutral and green2==1 and vsc2==1,'cleared: green once, no second VSC')
 -- 2.0.8 (série de la test2h12 : depuis la VSC raccourcie, la VSC est aussi tenue par toute IA arrêtée en piste, la scène
 -- ci-dessus ne voyait plus cette règle ; seule la FCY en dépend encore) : même scène en FCY (durée minimale réglée
 -- gardée) : aucun vert tant que la voiture hors de la trajectoire attend ; majeure, la même FCY continue ; dépannée,
 -- vert une fois, une seule FCY. Renforcement, assertions d'avant inchangées.
 local g2,h2,u2=race(5,'fcy',nil,false)
 local was3,fcy3,green3=false,0,0
 local function step3(seconds) for _=1,math.floor(seconds*60+0.5) do was3=u2.neutral; F.tick(g2,h2,1/60); if not was3 and u2.neutral then fcy3=fcy3+1 end; if was3 and not u2.neutral then green3=green3+1 end end end
 stop(h2,3,1000,1.0,true); step3(major+2)
 assert(u2.neutral and u2.neutralMode=='fcy' and fcy3==1,'FCY scene: FCY for the car stopped on the line')
 step3(20-(major+2)); h2.cars[3].pit=true; h2.cars[3].kmh=0
 stop(h2,4,2000,3.5,true); step3(major+K.majorOffLineExtra-2)
 assert(u2.cars[4].offPending and u2.neutral and green3==0,'FCY: no green while the off-line car is pending ('..green3..' green(s))')
 step3(6)
 assert(u2.neutral and green3==0 and fcy3==1,'FCY: major now, the same FCY goes on')
 h2.cars[4].pit=true; h2.cars[4].kmh=0
 step3(g2.run.neutralizationHold+K.neutralClearHold+K.vscEnding+3)
 assert(not u2.neutral and green3==1 and fcy3==1,'FCY cleared: green once, no second FCY')
end

-- ---------------------------------------------------------------------------------------------------------------
-- (2) Évitement (A2) : voiture 3 qui roule puis s'arrête (choc) à 2500 m environ, posée à o.xh m dans le repère du cap (x
-- du banc), son écart à la trajectoire lu o.lineLat m (lineLat, voiture lente, comme src/snapshot.lua) ; suiveur 2 à
-- 150 km/h, parti 450 m derrière à 6 s ; décalage o.offset tenu (sinon libre), posé à son écart réel (décalage fois la
-- demi-largeur de son côté) ; jugement des collisions en service ou non (sanContact) ; sens latéral o.sign. Piste du
-- relevé : 1 m d'un côté de la trajectoire, 11 m de l'autre.
local function avoidScene(o)
 local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true
 local p=e.profiles.C; p.sanContact=o.sanctions; p.sanPlayerContact=false
 e.g.offsetSign=o.sign; E.changed(e)
 for i=1,4 do local a=f.cars[i]; a.leftWidth=1.0; a.rightWidth=11; a.aiLevel=1.0 end
 F.tick(e,f,1/60)
 f.senseOff=true
 local s2=e.states[2]
 local zs,z2=2500,0
 local entered,episodes,wasAvoid,level,base,blame,tracked,far=nil,0,false,9,nil,nil,false,0
 for k=1,60*15 do
  local t=k/60
  local v3=t<1.5 and 150 or 0
  if t<1.5 then zs=zs+150/3.6/60 end
  if o.offset then s2.offset=o.offset end
  local off=s2.offset or 0
  local x2=off*(off*o.sign>0 and 11 or 1)
  F.place(f,1,-20000,150); F.place(f,3,zs,v3,(o.xh or 0)+(o.follow and x2 or 0)); f.cars[3].collided=t>=1.5 and t<3
  local c3=f.cars[3]; c3.lineLatValid=v3<K.offLineKmh; c3.lineLat=c3.lineLatValid and o.lineLat or 0; c3.lineDistValid=c3.lineLatValid; c3.lineDist=math.abs(c3.lineLat); c3.splineLatValid=false; c3.trackLatValid=false
  if t>=6 then z2=z2+150/3.6/60 else z2=zs-450 end
  if t>=6 and z2<zs-4.4 and math.abs(x2-f.cars[3].x)>far then far=math.abs(x2-f.cars[3].x) end
  F.place(f,2,z2,150,x2); local c2=f.cars[2]; c2.lineLatValid=false; c2.splineLatValid=false
  -- Écart du suiveur lu seulement quand le jugement des collisions est en service (src/snapshot.lua, frame.blameWanted).
  c2.trackLatValid=f.blameWanted==true; c2.trackLat=c2.trackLatValid and x2 or 0; tracked=tracked or c2.trackLatValid
  f.cars[4].valid=false
  s2.nextPerception=0; F.tick(e,f,1/60)
  blame=f.blameWanted==true
  local cmd=e.commands[2]; local lv=cmd.level*(cmd.levelScale or 1)
  if t<6 then base=lv end
  local avoid=s2.state=='AVOID'
  if avoid and not wasAvoid then episodes=episodes+1; if not entered then entered=zs-z2 end end
  wasAvoid=avoid
  if t>=6 and lv<level then level=lv end
 end
 return {e=e,far=far,entered=entered,episodes=episodes,level=level,base=base,blame=blame,tracked=tracked,incident=e.incidents.cars[3].incident}
end
-- LOCK (A2) : (a) voiture arrêtée à 10,8 m de la trajectoire mais à 2 m dans le repère du cap (virage du relevé), suiveur
-- sur la trajectoire : jamais évitée, niveau gardé (avant : évitement dès 154 m) ; (b) voiture à 5,5 m de la trajectoire,
-- suiveur décalé de la moitié de son côté : côté large (11 m), il est à 5,5 m, sur elle : évitée ; côté étroit (1 m), à
-- 0,5 m : loin d'elle, jamais évitée ; (c) voiture arrêtée près de la trajectoire, suiveur qui s'écarte loin vers le côté
-- large : un seul épisode d'évitement (la cible en cours est gardée). Jugement des collisions en service (écart lu) et coupé
-- (repli sur le décalage commandé), deux sens latéraux.
tests.LOCK_AVOID_LINE_LAT_206=function()
 for _,sign in ipairs({1,-1}) do
  for _,sanctions in ipairs({true,false}) do
   local label=string.format('sign %d, contact sanctions %s',sign,sanctions and 'on' or 'off')
   local r=avoidScene({sign=sign,sanctions=sanctions,lineLat=10.8,xh=2})
   assert(r.incident and r.blame==sanctions and r.tracked==sanctions,label..': scene (incident, follower lateral read only with the sanctions on)')
   assert(r.entered==nil and r.level>=r.base-0.01,label..': (a) 10.8 m off the line: never avoided ('..tostring(r.entered)..' m, level '..string.format('%.2f / %.2f',r.level,r.base)..')')
   -- (b) Décalage +0,5 : côté droit si sign>0 (11 m : écart 5,5 m), côté gauche sinon (1 m : écart 0,5 m).
   r=avoidScene({sign=sign,sanctions=sanctions,lineLat=5.5,xh=1,follow=true,offset=0.5})
   if sign>0 then assert(r.entered~=nil,label..': (b) follower at 5.5 m, on the stopped car: avoided')
   else assert(r.entered==nil,label..': (b) follower at 0.5 m, 5 m from the stopped car: never avoided ('..tostring(r.entered)..')') end
   -- (c) Voiture arrêtée près de la trajectoire (1,5 m du côté étroit) : un seul épisode, même quand le suiveur, encore
   -- derrière elle, s'en écarte de plus de K.latPass + 1 m vers le côté large (cible de l'évitement en cours gardée).
   r=avoidScene({sign=sign,sanctions=sanctions,lineLat=-1.5*sign,xh=-1.5*sign})
   assert(r.far>K.latPass+1,label..': (c) scene: the follower moves more than K.latPass + 1 m away ('..string.format('%.1f',r.far)..' m)')
   assert(r.entered~=nil and r.entered<=160 and r.episodes==1,label..': (c) stopped on the line: avoided once ('..r.episodes..' episode(s))')
  end
 end
end

-- ---------------------------------------------------------------------------------------------------------------
-- (3) Drapeau rouge puis relance sous voiture de sécurité (car_6), comme tests/extended.lua RED_FLAG_RELAUNCH_SC : tout le
-- monde à son emplacement (joueur P1 compris), voiture de sécurité posée puis 200 m en piste : sortie des stands dans
-- l'ordre. Rend la scène, l'abscisse de la pose.
local function relaunch()
 local e,f=F.scene('C',6); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true; e.profiles.C.redFlagHold=20; e.g.safetyCarModel='car_6'; E.changed(e)
 F.place(f,6,0,0); f.cars[6].pit=true; f.cars[6].inPitBox=true
 F.block(f,{3,4,5},600); F.place(f,2,3000,120)
 for i=1,5 do f.cars[i].position=i end
 F.tick(e,f,K.redIncidentStill+1); local t=e.incidents; assert(t.red and t.safety==6,'scene: red flag')
 for i=2,5 do local a=f.cars[i]; a.pit=true; a.inPitBox=true; a.kmh=0; a.speed=0; F.place(f,i,100+i*20,0); a.pit=true; a.inPitBox=true end
 f.cars[1].pit=true; F.place(f,1,100,0); f.cars[1].pit=true; f.cars[1].inPitBox=true
 for _=1,200 do if not t.red then break end; F.tick(e,f,0.5) end
 for _=1,120 do if t.safetyPhase=='place' then break end; F.tick(e,f,0.25) end
 assert(t.neutral and t.relaunch and t.neutralMode=='sc' and t.safetyPhase=='place','scene: relaunch under the Safety Car')
 local at=e.commands[6].place*f.length
 f.cars[6].pit=false; f.cars[6].inPitBox=false; F.place(f,6,at,80); F.tick(e,f,0.1)
 F.place(f,6,at+200,80); F.tick(e,f,0.1)
 assert(t.safetyPhase=='out' and t.releaseN==5,'scene: Safety Car on track, five cars to release')
 return e,f,t,at
end
-- Image par image jusqu'à cond() (au plus seconds s) ; rend le temps écoulé.
local function untilTrue(e,f,seconds,cond) local t0=e.time; for _=1,math.floor(seconds*60+0.5) do if cond() then break end; F.tick(e,f,1/60) end; return e.time-t0 end

-- LOCK (B1) : le joueur reste immobile à son emplacement : l'IA suivante sort K.redExitStill s après son heure de sortie
-- (avant : K.redExitWaitPlayer s, 45 s) ; cette IA reste elle aussi immobile, sortie ouverte : la suivante sort
-- K.redExitStill s après (avant : K.redExitWait s, 20 s) ; une ligne chacune. Témoin : une voiture qui bouge à son
-- emplacement (elle démarre) retient la suivante comme avant (jusqu'à ce qu'elle soit passée devant son emplacement, au
-- plus K.redExitWait s).
tests.LOCK_RED_EXIT_SKIP_STILL_206=function()
 local e,f,t=relaunch()
 local from=t.releaseAt[1]
 untilTrue(e,f,60,function() return not t.gate[2] end)
 assert(not t.gate[2] and e.time-from<=STILL+0.1,'player still in its box: the next AI goes after '..STILL..' s ('..string.format('%.1f',e.time-from)..' s)')
 assert(count(e,'sortie des stands: Driver_1 ne part pas, Driver_2 sort')==1,'one line for the player not moving off')
 local opened=t.openedAt[2]
 untilTrue(e,f,40,function() return not t.gate[3] end)
 assert(e.time-opened<=STILL+0.1 and e.time-opened>=STILL-0.1,'AI released, still in its box: the next one goes after '..STILL..' s ('..string.format('%.1f',e.time-opened)..' s)')
 assert(count(e,'sortie des stands: Driver_2 ne part pas, Driver_3 sort')==1,'one line')
 assert(J.english('sortie des stands: Driver_2 ne part pas, Driver_3 sort')=='pit exit: Driver_2 does not move off, Driver_3 goes')
 -- Témoin : la voiture 3 démarre à son emplacement (8 km/h) : la voiture 4 l'attend, au plus K.redExitWait s.
 f.cars[3].kmh=8; f.cars[3].speed=8/3.6
 local opened3=t.openedAt[3]
 untilTrue(e,f,40,function() return not t.gate[4] end)
 assert(e.time-opened3>=K.redExitWait-0.1 and count(e,'sortie des stands: Driver_4 attente maximale (Driver_3)')==1 and count(e,'Driver_3 ne part pas')==0,'moving in its box: waited for as before ('..string.format('%.1f',e.time-opened3)..' s)')
end

-- Relance (scène ci-dessus) : joueur immobile à son emplacement ; voitures 2 à 4 quittent la voie des stands dès leur
-- sortie ouverte, posées en piste loin les unes des autres (la file ne se regroupe jamais) ; voiture 5, la dernière de
-- l'ordre, reste immobile à son emplacement. Rend la scène et l'instant où la dernière voiture a quitté la voie.
local SCLAP=10000/(K.scNominalKmh/3.6)
local function strung()
 local e,f,t,at=relaunch()
 local z={[2]=at+170,[3]=at-2500,[4]=at-5500}
 local out=0
 untilTrue(e,f,90,function()
  for i=2,4 do local a=f.cars[i]; if not t.gate[i] and a.inPitBox then a.inPitBox=false; a.pit=false; F.place(f,i,z[i],100); out=e.time end end
  return not t.gate[5]
 end)
 assert(not t.gate[5] and out>0,'scene: every gate open, cars 2 to 4 out')
 return e,f,t,out
end
-- LOCK (B2) : relance sous voiture de sécurité, file jamais regroupée (1 / 3 dans la file), la dernière voiture de l'ordre
-- restée immobile à son emplacement : la voiture de sécurité rentre un tour (à K.scNominalKmh) après la dernière sortie de
-- la voie des stands (avant : K.scMinOut + K.scBunchMax s après sa sortie, ici 480 s, ou jamais avant l'arrivée).
tests.LOCK_RELAUNCH_SC_IN_206=function()
 local e,f,t,out=strung()
 -- Fin de la sortie : dernière voiture sortie de la voie, ou la dernière de l'ordre immobile K.redExitStill s après
 -- l'ouverture de sa sortie.
 local done=math.max(out,t.openedAt[5]+STILL)
 untilTrue(e,f,SCLAP+60,function() return t.safetyPhase~='out' end)
 local after=e.time-done
 assert(t.safetyPhase=='in' and count(e,'voiture de securite: rentre ce tour')==1,'Safety Car in this lap')
 assert(math.abs(after-SCLAP)<=0.5,'one Safety Car lap after the end of the pit exit ('..string.format('%.0f / %.0f',after,SCLAP)..' s)')
 assert(count(e,'voiture de securite: peloton non regroupe (1 / 3 dans la file)')==1,'field not one train, said')

 -- Dernier tour atteint pendant le tour de relance, sortie des stands finie : arrivée neutralisée (elle rentre sans
 -- relance, file jusqu'au damier) ; avant : exclue pendant une relance, la voiture de sécurité rentrait et donnait le vert.
 e,f,t=strung()
 f.sessionLaps=5; f.leaderLaps=4; for i=1,5 do f.cars[i].lap=5 end
 F.tick(e,f,0.5)
 assert(t.scFinal and t.safetyPhase=='in' and count(e,'voiture de securite: dernier tour, rentre sans relance (arrivee neutralisee)')==1,'last lap during the relaunch: neutralised finish')
 assert(not t.relaunch,'the restart lap is over: an ordinary neutralisation from now on')
 f.cars[6].pit=true; F.tick(e,f,0.5)
 assert(t.neutral and count(e,'arrivee neutralisee: voiture de securite aux stands, file jusqu au damier')==1 and count(e,'drapeau vert')==0,'in the pits: single file to the flag, no green')
 -- Annulée (le meneur franchit la ligne sans damier) : vert, la relance ne reste jamais armée, l'ordre du drapeau rouge
 -- est levé une fois la reprise finie.
 f.leaderLaps=5; for i=1,5 do f.cars[i].lap=6 end
 untilTrue(e,f,Incidents.SK.finalCross+2,function() return not t.scFinal end)
 F.tick(e,f,1)
 assert(not t.scFinal and not t.neutral and not t.relaunch and count(e,'arrivee neutralisee annulee (pas de drapeau a damier au passage du meneur), relance normale')==1 and count(e,'drapeau vert')==1,'cancelled: green, no restart lap left armed')
 t.restart=false; for j=1,f.count do t.cars[j].restart=false end; F.tick(e,f,0.1)
 assert(t.redOrderN==0 and count(e,'reprise: ordre du drapeau rouge leve')==1,'red-flag order lifted')
end
-- LOCK (B3) : IA libérée encore à son emplacement K.redBoxStuckLog s après l'ouverture de sa sortie : une ligne, une
-- seule, avec ce qui la retient ; aucune ligne pour celles qui sont parties ni pour le joueur.
tests.LOCK_RED_BOX_STUCK_LOG_206=function()
 local e,f,t=strung()
 untilTrue(e,f,3*STUCK,function() return false end)
 local head='sortie des stands: Driver_5 encore a son emplacement 10 s apres l ouverture de sa sortie (0 km/h ; commandes de l app: '
 assert(count(e,head)==1 and count(e,'encore a son emplacement')==1,'one line for the AI still in its box ('..count(e,'encore a son emplacement')..')')
 local line
 for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(head,1,true) then line=r.message end end
 assert(line:find('; demande d arret AC: non ; reparation AC: non)',1,true),line)
 local en=J.english(line)
 assert(en:find('^pit exit: Driver_5 still in its pit box 10 s after its exit opened %(0 km/h; app commands: ') and en:find('; AC pit request: no; AC repair: no%)$'),tostring(en))
end

-- LOCK (A1) : un épisode d'évitement, une ligne « evitement: » (suiveur, cible, écart, écarts latéraux, part, côté), avec sa
-- règle anglaise ; aucun évitement, aucune ligne.
tests.LOCK_AVOID_LOG_206=function()
 local r=avoidScene({sign=1,sanctions=true,lineLat=-1.5,xh=-1.5})
 assert(r.episodes==1 and count(r.e,'evitement: ')==1,'one line per episode ('..count(r.e,'evitement: ')..')')
 local line
 for k=1,r.e.log.limit do local x=r.e.log[k]; if x and x.message and x.message:find('evitement: ',1,true)==1 then line=x.message end end
 assert(line:find('^evitement: Driver_2 evite Driver_3 %(%d+ m, %-?%d+%.%d m de cote dans son cap, a %-?%d+%.%d / %-1%.5 m de la trajectoire, part %d%.%d%d, cote %a+%)$'),line)
 local en=J.english(line)
 assert(en:find('^avoidance: Driver_2 avoids Driver_3 %(') and en:find('m from the AI line, share ') and (en:find('side free%)$') or en:find('side blocked%)$')),tostring(en))
 r=avoidScene({sign=1,sanctions=true,lineLat=10.8,xh=2})
 assert(r.entered==nil and count(r.e,'evitement: ')==0,'no avoidance, no line')
end

-- ---------------------------------------------------------------------------------------------------------------
-- (4) Premier tour attentif (relance), même banc que (2) : voiture 3 arrêtée sur la trajectoire, suiveur 2 ; o.followed :
-- voiture 4 à 30 m derrière lui, 20 km/h plus vite (sinon à sa vitesse). Rend le niveau écrit image par image depuis l'entrée en évitement.
local FirstLap=require('src/firstlap')
local function easedScene(followed)
 local e,f=F.scene('C',4); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true
 e.g.offsetSign=1; E.changed(e)
 for i=1,4 do local a=f.cars[i]; a.leftWidth=6; a.rightWidth=6; a.aiLevel=1.0 end
 F.tick(e,f,1/60)
 assert(FirstLap.arm(e,f,e.time,'relance'),'careful first lap armed')
 local s2=e.states[2]
 local zs,z2=2500,0
 local trace,entered,lap1={},false,false
 for k=1,60*15 do
  local t=k/60
  local v3=t<1.5 and 150 or 0
  if t<1.5 then zs=zs+150/3.6/60 end
  F.place(f,1,-20000,150); F.place(f,3,zs,v3,0); f.cars[3].collided=t>=1.5 and t<3
  if t>=6 then z2=z2+150/3.6/60 else z2=zs-450 end
  F.place(f,2,z2,150,0)
  F.place(f,4,z2-30,followed and 170 or 150,0)
  for i=2,4 do e.states[i].nextPerception=0 end
  F.tick(e,f,1/60)
  local cmd=e.commands[2]
  if s2.state=='AVOID' and not entered then entered=true; lap1=(s2.flW or 0)>0 end
  if entered and #trace<120 then trace[#trace+1]=cmd.level end
 end
 return trace,lap1,e
end
-- LOCK (point 7, décision du pilote du 26 novembre) : premier tour, évitement d'une voiture arrêtée sur la trajectoire :
-- suivi de près par une voiture plus rapide, le niveau descend en douceur (constante K.modulatorTau : moins de 40 % de la
-- coupure en 0,15 s, au lieu de plus de 55 %) jusqu'à la même coupure ; voiture derrière à la même vitesse : comme avant (K.fastModulatorTau).
tests.LOCK_AVOID_EASED_FOLLOWED_206=function()
 local free,lap1=easedScene(false)
 local eased,lap1b=easedScene(true)
 assert(lap1 and lap1b and #free>=60 and #eased>=60,'scene: careful first lap, avoidance seen ('..tostring(lap1)..tostring(lap1b)..#free..', '..#eased..')')
 local function share(tr,n) local cut=tr[1]-tr[#tr]; return cut>0 and (tr[1]-tr[n])/cut or 0,cut end
 local fs,fcut=share(free,10); local es,ecut=share(eased,10)
 assert(fcut>0.05 and math.abs(fcut-ecut)<0.03,'same level cut in the end ('..string.format('%.3f / %.3f',fcut,ecut)..')')
 assert(fs>0.55,'not followed: cut at the fast rate as before ('..string.format('%.2f',fs)..' in 0.15 s)')
 assert(es<0.4,'followed by a faster car: cut eased ('..string.format('%.2f',es)..' in 0.15 s)')
end

-- ---------------------------------------------------------------------------------------------------------------
-- (5) Drapeau rouge (voitures 5 à 7 arrêtées en travers à 600 m) ; voiture 3 endommagée qui se traîne à 32 km/h à
-- 3100 m (son allure habituelle : 200 km/h), voiture 4 saine à 70 km/h à 3400 m ; voiture 8 saine (allure habituelle
-- 200 km/h) à 70 km/h à 7000 m ; entrée des stands à 8000 m (e.pitEntry), le joueur et la voiture 9 dans la voie des
-- stands à des abscisses différentes ; voiture 2 rattrape les voitures 3 et 4. Sanctions des IA en service.
local function redScene()
 local e,f=F.scene('C',9); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true; local p=e.profiles.C; p.aiPenalties=true; E.changed(e)
 F.place(f,1,8300,0); f.cars[1].pit=true; f.cars[1].inPitBox=true; e.pitEntry=0.8
 F.block(f,{5,6,7},600)
 F.place(f,2,2900,70); F.place(f,3,3100,32); F.place(f,4,3400,70); F.place(f,8,7000,70); F.place(f,9,8600,40); f.cars[9].pit=true
 for _,i in ipairs({3,8}) do local st=e.states[i]; for b=1,#st.pace do st.pace[b]=200/3.6 end; st.paceCount=400; st.freePace=200/3.6 end
 local t=e.incidents
 for _=1,60*(K.redIncidentStill+K.passGiveBack+K.troubleTime+2) do
  F.tick(e,f,1/60)
  for _,i in ipairs({3,8}) do e.states[i].freePace=200/3.6 end
 end
 assert(t.red,'scene: red flag')
 return e,f,t
end
local function glidePast(e,f,i,z,kmh) local a=f.cars[i]; while a.z<z do F.place(f,i,a.z+0.5,kmh); for _,k in ipairs({3,8}) do e.states[k].freePace=200/3.6 end; F.tick(e,f,1/60) end end
-- LOCK (C1, décision du pilote du 26 novembre) : sous drapeau rouge, une voiture nettement en difficulté (endommagée, qui
-- se traîne) se double sans sanction ; une voiture saine doublée : sanction, dite « sous drapeau rouge » ; une voiture
-- saine qui ralentit jusqu'à l'allure de la voie des stands avant l'entrée des stands n'est jamais « en difficulte » ;
-- entrée des stands inconnue : jamais jugé sous drapeau rouge, comme avant.
tests.LOCK_RED_PASS_TROUBLE_206=function()
 local e,f,t=redScene()
 assert(t.cars[3].trouble and count(e,'voiture en difficulte: Driver_3')==1,'under red: the limping car is in trouble, one line')
 -- Voiture 8 : de 200 m à 100 m avant l'entrée, 150 -> 50 km/h, puis 50 km/h jusqu'à l'entrée (7 s sous la moitié de la
 -- limite du drapeau rouge, son allure étant connue).
 local z=7800
 while z<7995 do
  local kmh=z<7900 and 150-(z-7800) or 50
  z=z+kmh/3.6/60; F.place(f,8,z,kmh); for _,k in ipairs({3,8}) do e.states[k].freePace=200/3.6 end; F.tick(e,f,1/60)
 end
 assert(not t.cars[8].trouble and count(e,'voiture en difficulte: Driver_8')==0,'healthy car slowing for the pit entry under red: never in trouble')
 -- Même voiture, entrée des stands inconnue : jamais jugée sous drapeau rouge.
 e.pitEntry=-1; F.place(f,8,6000,50)
 for _=1,60*(K.troubleTime+1) do e.states[8].freePace=200/3.6; F.tick(e,f,1/60) end
 assert(not t.cars[8].trouble and count(e,'voiture en difficulte: Driver_8')==0,'pit entry unknown: never judged under red, as before')
 e.pitEntry=0.8
 glidePast(e,f,2,3100+10,70); F.tick(e,f,0.5)
 assert(t.red and count(e,'sanction IA: Driver_2')==0,'passing the car in trouble under red: no sanction')
 glidePast(e,f,2,3400+10,70); F.tick(e,f,0.5)
 local line='sanction IA: Driver_2 a double Driver_4 sous drapeau rouge (infraction 1 / '
 assert(t.red and count(e,line)==1 and count(e,'sous drapeau jaune')==0,'passing a healthy car under red: sanctioned, said under red flag ('..count(e,'sanction IA')..')')
 local full; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(line,1,true) then full=r.message end end
 assert(J.english(full):find('^AI sanction: Driver_2 overtook Driver_4 under red flag %(offence 1 / '),tostring(J.english(full)))
 assert(J.english('IA disqualifiee: Driver_2, 4 depassements sous drapeau (dernier sous drapeau rouge : Driver_4)')=='AI disqualified: Driver_2, 4 overtakes under flags (last under red flag: Driver_4)')
end

-- ---------------------------------------------------------------------------------------------------------------
-- (6) Voiture de sécurité doublée (scène de tests/review160s.lua) : course, car_5 voiture de sécurité posée à 1200 m,
-- voiture 2 juste derrière elle, sanctions des IA en service.
local function deployed()
 local e,f=F.scene('C',5); C.preset('Course','C',e.profiles.C); e.profiles.C.firstLapCare=true; e.profiles.C.neutralization='sc'; E.changed(e)
 e.g.safetyCarModel='car_5'; F.place(f,5,0,0); f.cars[5].pit=true; f.cars[5].inPitBox=true
 f.cars[1].pit=true; f.cars[1].inPitBox=true
 F.place(f,2,1000,120); F.place(f,3,900,120); f.cars[2].position=1; f.cars[3].position=2
 F.place(f,4,6000,0)
 for _=1,900 do F.tick(e,f,0.1); if e.incidents.safetyPhase=='place' then break end end
 F.place(f,4,6000,60); f.cars[4].pit=true
 F.place(f,5,1200,80); f.cars[5].pit=false; f.cars[5].inPitBox=false; F.tick(e,f,0.5)
 assert(e.incidents.safetyPhase=='out' and e.run.aiPenalties,'scene: Safety Car on track, AI sanctions on')
 F.place(f,2,1150,100); F.tick(e,f,0.3)
 assert(e.incidents.cars[2].scBehind,'scene: car 2 behind it')
 F.place(f,2,1210,100); F.tick(e,f,0.1)
 assert(e.incidents.cars[2].scPassed and count(e,'voiture de securite: doublee par Driver_2')==1,'scene: Safety Car passed')
 return e,f,e.incidents
end
-- LOCK (point 9, décision du pilote du 26 novembre) : voiture de sécurité doublée par une IA : aucune sanction aussitôt ;
-- place rendue dans le délai : aucune sanction ; jamais rendue : sanction à l'échéance (K.scPassedMax s), une seule.
tests.LOCK_SC_PASS_GIVE_BACK_206=function()
 local e,f,t=deployed()
 assert(count(e,'sanction IA: Driver_2')==0,'no sanction at the pass')
 F.tick(e,f,K.scPassedMax*0.5)
 F.place(f,2,1150,70); F.tick(e,f,0.1)
 assert(not t.cars[2].scPassed and count(e,'voiture de securite: place rendue par Driver_2')==1,'place given back')
 F.tick(e,f,K.scPassedMax)
 assert(count(e,'sanction IA: Driver_2')==0,'given back in time: never sanctioned')
 e,f,t=deployed()
 F.tick(e,f,K.scPassedMax-1)
 assert(count(e,'sanction IA: Driver_2')==0,'not yet at the deadline')
 F.tick(e,f,1.5)
 assert(count(e,'voiture de securite: place non rendue par Driver_2 (delai depasse)')==1 and count(e,'sanction IA: Driver_2 a double Driver_5 sous drapeau jaune (infraction 1 / ')==1,'not given back in time: sanctioned once')
 F.tick(e,f,5); assert(count(e,'sanction IA: Driver_2')==1,'only once')
end

-- ---------------------------------------------------------------------------------------------------------------
-- (7) Point 6 (décision du pilote du 26 novembre) : voiture arrêtée EN piste, côté large d'une piste dissymétrique (1 m
-- d'un côté de la trajectoire, 11 m de l'autre), règles de base (jaunes locaux), 4 s. Rend le double et le nombre de
-- lignes « zone jaune ouverte » simples et doubles.
local function onTrackYellow(sign,x)
 local e,f,t=race(4,'local'); e.g.offsetSign=sign
 local a=stop(f,3,1000,x,true); a.offtrack=false; a.leftWidth=1; a.rightWidth=11
 for _=1,4*60 do F.tick(e,f,1/60) end
 assert(t.cars[3].incident and t.cars[3].onTrack,'scene: stopped on the track ('..x..')')
 return t.cars[3].double==true,count(e,'zone jaune ouverte: Driver_3 a 1000 m (simple)'),count(e,'zone jaune ouverte: Driver_3 a 1000 m (double)')
end
-- LOCK (point 6) : en piste, à 9 et 10 m de la trajectoire, à l'intérieur de la largeur de piste (côté large de 11 m) :
-- jaune simple (avant : double, quelle que soit la distance) ; à 4,5 m : double, comme avant ; deux sens latéraux. Hors
-- piste : LOCK_DOUBLE_NEAR_EDGE_206 et LOCK_DOUBLE_OWN_SIDE_206, inchangés.
tests.LOCK_SINGLE_FAR_FROM_LINE_206=function()
 for _,sign in ipairs({1,-1}) do
  for _,x in ipairs({9,10}) do
   local double,single,doubles=onTrackYellow(sign,sign*x)
   assert(not double and single==1 and doubles==0,string.format('sign %d: stopped on the track %.0f m off the line: single yellow',sign,x))
  end
  local double,single,doubles=onTrackYellow(sign,sign*4.5)
  assert(double and doubles==1 and single==0,string.format('sign %d: 4.5 m off the line: double yellow as before',sign))
 end
end

return tests
