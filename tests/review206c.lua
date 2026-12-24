-- 2.0.6 s (passe 16, étude 14 du 25 novembre, décisions du pilote du 25 novembre : « à fond jusqu'au premier freinage »,
-- lignes calculées par l'app) : aspiration relevée dès le lancement, chaque IA dans sa file ; attaque du côté intérieur
-- du prochain virage. Chargé par tests/extended.lua. Noms LOCK_*_206 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local K=C.K
local tests={}

-- Départ arrêté (préréglage Course, premier tour attentif, attente 2 s) : voiture 2 sur la place décalée (+5,5 m), voiture
-- 3 dans la même file gap m derrière ; feu vert, puis les deux à 220 km/h en ligne droite pendant 3 s. point : point de
-- freinage appris à point m devant la voiture 3 à la fin (carte des lignes droites : autant de ligne droite devant). Rend le moteur, l'état de la voiture 3 et le temps d'aspiration
-- relevée de la dernière seconde.
-- beside : voiture à hauteur à 2,6 m, côté libre de la file (aucune place pour passer).
local function launch(sign,gap,point,beside)
 local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C)
 local p=e.profiles.C; p.firstLapCare=true; p.startDelay=2; p.startRelax=25; p.personalLineJitter=0
 E.changed(e); E.configure(e); e.g.offsetSign=sign
 f.started=false
 F.place(f,1,-3000,0); F.place(f,2,0,0,5.5); F.place(f,3,-gap-4.4,0,5.5)
 for i=2,3 do f.cars[i].leftWidth=7.5; f.cars[i].rightWidth=7.5 end
 F.tick(e,f,2)
 f.started=true
 local z=0; local v=220; local before
 local zEnd=3*v/3.6
 for k=1,180 do
  z=z+v/3.6/60
  F.place(f,2,z,v,5.5); F.place(f,3,z-gap-4.4,v,5.5); if beside then F.place(f,1,z-gap-4.4,v,2.9) end
  if k==2 then e.fl.count=1; e.fl.points[1]=((zEnd-gap-4.4+point)/f.length)%1 end
  -- Carte des lignes droites apprise : point m de ligne droite devant partout (pas recalculée pendant la scène).
  local m=e.aero; local r=math.floor(point*m.bins/f.length+0.5)
  for b=1,m.bins do m.seen[b]=K.towMapSeen; m.st[b]=1; m.run[b]=r end
  m.at=e.time+K.towMapPeriod-0.1
  if k==120 then before=e.stats.towBoost or 0 end
  e.states[3].nextPerception=0; F.tick(e,f,1/60)
 end
 return e,e.states[3],(e.stats.towBoost or 0)-before
end

-- LOCK (décision du pilote du 25 novembre) : au lancement, aligné dans l'aspiration de la voiture de devant, point de
-- freinage loin devant : aspiration relevée (avant : jamais au premier tour) ; toujours dans sa file (place de la grille
-- tenue) ; hors de portée de l'aspiration : rien ; point de freinage à 1,6 s devant pendant le lancement : aucune
-- anticipation du premier tour attentif (avant : prudence montée vers ×K.firstLapBrakeCaution).
tests.LOCK_START_TOW_LAUNCH_206=function()
 for _,sign in ipairs({1,-1}) do
  local e,s,boost=launch(sign,12,600)
  assert(e.fl.on and s.flW==1 and not s.startBraked and not s.startAhead,sign..': careful first lap armed, launch not ended')
  assert(boost>0.9,sign..': in the tow at 12 m: boost applied ('..string.format('%.2f',boost)..' s of the last second)')
  -- 2.2.0 (décision du pilote du 23 décembre, questionnaire « Oui, l'adapter » : départ validé en jeu à 11 h 47, elle passe entre les
  -- deux files dès qu'il y a la place) : elle garde sa file quand il n'y a pas la place de passer.
  local eb,sb=launch(sign,12,600,true)
  assert(not sb.sdOn and not sb.qsOn and sb.laneActive and sb.lane~=0 and math.abs(eb.commands[3].offset-sb.lane)<1e-6,sign..': no room beside the car ahead: still in its file ('..eb.commands[3].offset..')')
  local _,_,far=launch(sign,60,600)
  assert(far==0,sign..': 60 m behind (out of the tow): no boost')
  local e2,s2=launch(sign,12,100)
  assert((s2.flCare or 0)==0 and (e2.stats.flCare or 0)==0 and (s2.flFactor or 1)==1,sign..': braking point 1.6 s ahead during the launch: no anticipation')
 end
end

-- LOCK (lignes calculées par l'app) : géométrie du prochain virage lue sur la trajectoire IA (src/snapshot.lua
-- M.turnInfo) : ligne droite de 100 m puis virage de 120 m de rayon, dans les deux sens : même sens que M.turnAhead
-- (verrou LOCK_DUEL_TURN_SIGN_164), braquage vers 100 m, plus de 0,6 rad de changement de cap ; courbe de 400 m de rayon :
-- moins de 0,6 rad ; ligne droite, piste illisible : 0. Largeurs devant (M.sidesAhead) : lues, illisibles : nil.
tests.LOCK_TURN_INFO_206=function()
 local Snapshot=require('src/snapshot')
 local savedVec,savedTo,savedSides=rawget(_G,'vec3'),ac.trackProgressToWorldCoordinateTo,ac.getTrackAISplineSides
 local L=5000
 local function bend(side,R,S) -- S m de ligne droite (cap +z), puis virage de rayon R, centre du côté side
  return function(p,r) local s=p*L
   if s<=S then r.x=0; r.y=0; r.z=s else local th=(s-S)/R; r.x=side*(R-R*math.cos(th)); r.y=0; r.z=S+R*math.sin(th) end
  end
 end
 local ok,err=pcall(function()
  rawset(_G,'vec3',function() return {x=0,y=0,z=0} end)
  for _,side in ipairs({1,-1}) do
   ac.trackProgressToWorldCoordinateTo=bend(side,120,100)
   local turn,dist,total=Snapshot.turnInfo(0,L)
   assert(turn~=0 and turn==Snapshot.turnAhead(0,L),'side '..side..': same sign as turnAhead ('..turn..')')
   assert(dist and math.abs(dist-100)<=25,'side '..side..': turn-in near 100 m ('..tostring(dist)..')')
   assert(total>=0.6,'side '..side..': real corner ('..string.format('%.2f',total)..' rad)')
   ac.trackProgressToWorldCoordinateTo=bend(side,400,100)
   local _,_,kink=Snapshot.turnInfo(0,L)
   assert(kink<0.6,'side '..side..': 400 m radius is a kink ('..string.format('%.2f',kink)..' rad)')
  end
  ac.trackProgressToWorldCoordinateTo=function(p,r) r.x=0; r.y=0; r.z=p*L end
  local t0,d0,a0=Snapshot.turnInfo(0,L); assert(t0==0 and d0==nil and a0==0,'straight: nothing')
  ac.trackProgressToWorldCoordinateTo=function() error('missing') end
  local t1,d1,a1=Snapshot.turnInfo(0,L); assert(t1==0 and d1==nil and a1==0,'no track data: nothing')
  assert(Snapshot.turnInfo(0/0,L)==0 and Snapshot.turnInfo(0,0)==0,'bad input: nothing')
  ac.getTrackAISplineSides=function() return {x=3,y=5} end
  local l,r=Snapshot.sidesAhead(0.2,120,L); assert(l==3 and r==5,'widths ahead read ('..tostring(l)..', '..tostring(r)..')')
  ac.getTrackAISplineSides=function() error('missing') end
  l,r=Snapshot.sidesAhead(0.3,120,L); assert(l==nil and r==nil,'widths unreadable: nil')
 end)
 rawset(_G,'vec3',savedVec); ac.trackProgressToWorldCoordinateTo=savedTo; ac.getTrackAISplineSides=savedSides
 assert(ok,err)
end

-- Course (ou profil donné), côté de dépassement « auto » : attaquant (voiture 2, 210 km/h) 15 m derrière une cible plus
-- lente de 10 km/h, presque sur la même ligne (o.lat, 0,1 m par défaut) ; géométrie du prochain virage remplacée : sens
-- turn, braquage à o.dist m (120), changement de cap o.total rad (1,0), largeur au braquage o.width m (6) de chaque côté.
-- Rend le côté visé au départ de la tentative (nil : aucune), le moteur et l'état de l'attaquant.
local function attack(sign,turn,o)
 o=o or {}
 local Snapshot=require('src/snapshot')
 local savedT,savedS=Snapshot.turnInfo,Snapshot.sidesAhead
 local profile=o.profile or 'C'
 local e,f=F.scene(profile,3); e.startedAt=-100; e.g.offsetSign=sign; e.g.sideSign=sign
 local p=e.profiles[profile]; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.startDelay=0; p.startRelax=0
 p.overtakeSide=o.side or 'auto' -- réglage par défaut « gauche » ; « auto » : préréglage Course
 E.changed(e)
 for i=1,f.count do f.cars[i].sideDot=sign; f.cars[i].leftWidth=6; f.cars[i].rightWidth=6 end
 Snapshot.turnInfo=function() return turn,o.dist or 120,o.total or 1.0 end
 Snapshot.sidesAhead=function() local w=o.width or 6; return w,w end
 local s=e.states[2]; local side
 local ok,err=pcall(function()
  local z=2000; local gap=15
  for _=1,600 do
   z=z+210/3.6/60; gap=gap-10/3.6/60
   F.place(f,2,z,210,0); F.place(f,3,z+gap+4.4,200,o.lat or 0.1); F.place(f,1,-4000,100)
   s.nextPerception=0; F.tick(e,f,1/60)
   if s.target==3 and s.targetSide~=0 and (s.state=='OVT_ARM' or s.state=='OVT_IN' or s.state=='OVT_HOLD') then side=s.targetSide; break end
  end
 end)
 Snapshot.turnInfo=savedT; Snapshot.sidesAhead=savedS
 assert(ok,err)
 return side,e,s
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end

-- LOCK (décision du pilote du 25 novembre : lignes calculées par l'app ; DESIGN_B Q1 : en course, tous les tours) : en
-- course, cible presque sur la même ligne, virage proche (braquage à 120 m) avec de la place à l'intérieur : attaque du
-- côté intérieur, dans les deux sens de virage et les deux repères ; au journal et compté. Règle d'avant (même côté que
-- la règle coupée) : place à l'intérieur 1,5 m, virage à 800 m, pli de ligne droite (0,3 rad), cible déjà écartée de
-- 1,5 m, côté réglé (gauche), hors course, règle coupée. Côté intérieur occupé : l'autre côté (passSide).
tests.LOCK_PASS_INSIDE_206=function()
 local D=require('src/director')
 local J=require('src/journal')
 for _,sign in ipairs({1,-1}) do
  for _,turn in ipairs({1,-1}) do
   local inside=turn>0 and -1 or 1
   local side,e=attack(sign,turn)
   assert(side==inside,'sign '..sign..', turn '..turn..': attacks on the inside ('..tostring(side)..')')
   assert((e.stats.passInside or 0)>=1 and count(e,'prend l interieur du virage (120 m avant le braquage)')>=1,'sign '..sign..', turn '..turn..': logged and counted')
   local function old(o)
    local on=attack(sign,turn,o)
    K.insideEnabled=false; local ok,off=pcall(attack,sign,turn,o); K.insideEnabled=true
    assert(ok,off)
    return on==off,on,off
   end
   for name,o in pairs({['inside room 1.5 m']={width=1.5},['corner 800 m ahead']={dist=800},['kink']={total=0.3},
     ['target 1.5 m aside']={lat=1.5},['fixed side (left)']={side='left'},['not a race']={profile='J'}}) do
    local same,on,off=old(o)
    assert(same,'sign '..sign..', turn '..turn..', '..name..': old rule ('..tostring(on)..' / '..tostring(off)..')')
   end
   -- 2.0.6 (passe 19, campagne de mutation) : cible déjà écartée de 1,5 m : jamais comptée ni écrite comme une attaque par
   -- l'intérieur (écartée vers l'extérieur, la règle d'avant donne aussi l'intérieur : seuls le compteur et le journal
   -- le distinguent ; écartée vers l'intérieur, la garde de la passe 17 suffit déjà).
   local _,e15,s15=attack(sign,turn,{lat=1.5})
   assert(not s15.insideUsed and (e15.stats.passInside or 0)==0 and count(e15,'prend l interieur')==0,'sign '..sign..', turn '..turn..', target 1.5 m aside: never counted nor logged as the inside rule')
  end
 end
 -- Côté choisi par passSide : intérieur libre, intérieur occupé (l'autre côté), hors course (ignoré).
 local p={overtakeSide='auto',yieldSide='auto'}; local g={offsetSign=1}
 local s={persona={personalSide=1,assertiveness=0.5}}; local other={yawRate=0}
 for _,inside in ipairs({1,-1}) do
  local front={lat=0.1*inside*-1,index=3,gap=12,sa=10}
  assert(D.passSideTest(p,'C',s,front,{left=false,right=false},other,g,nil,inside)==inside,inside..': inside free: inside')
  local row={left=inside<0,right=inside>0}
  assert(D.passSideTest(p,'C',s,front,row,other,g,nil,inside)==-inside,inside..': inside occupied: outside')
  assert(D.passSideTest(p,'P',s,front,{left=false,right=false},other,g,nil,inside)==-inside,inside..': practice: old rule (away from the target)')
 end
 -- Relu au plus toutes les K.insidePeriod s ; hors course ou côté réglé : 0 sans lecture.
 local Snapshot=require('src/snapshot'); local savedT,savedS=Snapshot.turnInfo,Snapshot.sidesAhead
 local reads=0
 Snapshot.turnInfo=function() reads=reads+1; return 1,120,1.0 end; Snapshot.sidesAhead=function() return 6,6 end
 local ok,err=pcall(function()
  local e={fl={points={},count=0}}; local a={splineValid=true,spline=0.4,speed=60}; local frame={length=5000}
  local st={}; local front={index=3}
  assert(D.insideSideTest(e,st,a,front,frame,{overtakeSide='auto'},'C',{offsetSign=1},10)==-1,'inside read')
  D.insideSideTest(e,st,a,front,frame,{overtakeSide='auto'},'C',{offsetSign=1},10.2)
  assert(reads==1,'cached for K.insidePeriod s ('..reads..' reads)')
  D.insideSideTest(e,st,a,front,frame,{overtakeSide='auto'},'C',{offsetSign=1},10+K.insidePeriod)
  assert(reads==2,'read again after K.insidePeriod s')
  assert(D.insideSideTest(e,{},a,front,frame,{overtakeSide='auto'},'J',{offsetSign=1},10)==0,'not a race: none')
  assert(D.insideSideTest(e,{},a,front,frame,{overtakeSide='left'},'C',{offsetSign=1},10)==0,'fixed side: none')
  assert(reads==2,'no read outside races or with a fixed side')
 end)
 Snapshot.turnInfo=savedT; Snapshot.sidesAhead=savedS
 assert(ok,err)
 assert(J.english('depassement: J. Smith prend l interieur du virage (120 m avant le braquage)')=='overtake: J. Smith takes the inside of the corner (120 m before turn-in)','journal in English')
end

return tests
