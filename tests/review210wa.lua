-- Relecture du 14 décembre (tour 1, tests du câblage) : la conduite (src/director.lua, coéquipiers de src/engine.lua).
-- Chaque test passe par le vrai déroulement (scène du moteur, images jouées par F.tick) et échoue quand on retire l'appel
-- dans le moteur ; les fonctions d'aide seules ont leurs verrous dans tests/review2091.lua et tests/review210.lua.
-- Noms LOCK_*_WIRE_210 (tests/LOCKS.md). À charger par tests/extended.lua. Repris au tour 2 (place de la décision tenue
-- comme le mouvement, courbe rapide jugée une fois sur un seuil absolu, côté tenu dit au départ réel de la manœuvre).
-- Repris au tour 3 (courbe rapide jugée aussi sur l'approche, zone de freinage après une courbe, retour d'une cession
-- sans borne tenue, côté tenu jamais dit pour une cession sur la ligne). Repris au tour 4 (courbe rapide : verdict relu
-- à chaque lecture, extinction toujours avec le maintien, sonde plus longue, règle tenue jusqu'à la sortie ; dépassement
-- armé du côté tenu dit au déboîtement ; classe lente prévisible jamais dite).
-- Repris au tour 6 (courbe rapide refaite sur une seule règle : virage jugé une fois, en ligne droite, à son point de
-- braquage) : scènes du relecteur sur une route imitée. Tour 7 (courbe douce de l'autre côté, maintien court devant
-- une zone de freinage, allumage sur le seul virage jugé) ; deux tests LIMIT_ bornent des limites acceptées.
-- Tour 8 (extinction devant un autre virage seulement en vraie ligne droite ; virage gardé avec ses deux points).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local D=require('src/director')
local Snapshot=require('src/snapshot')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
-- Écuries de la scène à quatre voitures (2 et 3 coéquipiers, 1 et 4 aussi) : dossiers posés, puis relus par le moteur
-- lui-même au bout de K.teamPeriod s (Engine.teamsUpdate appelé à chaque image).
local function teams(e,f)
 f.cars[2].id='team_a'; f.cars[3].id='team_a'; f.cars[1].id='team_b'; f.cars[4].id='team_b'
 F.tick(e,f,K.teamPeriod+0.1)
 assert(e.teamMate and e.teamMate[2]==3 and e.teamMate[3]==2,'teammates read by the engine itself within K.teamPeriod s')
end

-- 1. Côté tenu, appel de la cession (yieldTrigger). Journée circuit, côté de cession « auto » (à l'écart du suiveur) :
-- l'IA 2 cède au suiveur 3 (0,5 m d'un côté), il passe, puis le suiveur 4 arrive 0,5 m de l'autre côté : dans les
-- K.sideHoldTime s, elle garde le côté de la première cession, une ligne, un compte ; 7 s plus tard : choix libre ;
-- suiveur déjà décalé de 1,5 m de ce côté : jamais vers lui ; côté sans K.sideMinRoom m de place : l'autre.
-- Tour 2 de la relecture : la ligne et le compte sont écrits au départ réel de la cession (M.sideKeptNote), plus par
-- M.heldSide : o.slow : seconde cession refusée 2 s (« trop lent » : IA 2 à 15 km/h) alors que le côté est tenu à chaque
-- image, puis le suiveur change de côté et l'IA repart : cession du même côté par le choix ordinaire.
local function yieldTwice(wait,x2,more,o)
 o=o or {}
 local e,f=F.scene('J',4); local p=e.profiles.J; p.personalLineJitter=0; p.yieldSide='auto'; p.lapseEnabled=false; E.changed(e); F.tick(e,f,0.2)
 local s=e.states[2]; s.persona.laneBias=0
 local line='cote tenu: Driver_2 garde le cote de sa manoeuvre precedente'
 local kmh2,kmh4,x4,marked=100,130,x2,0
 local function frames(n,x3,z3,z4,stop)
  for k=1,n do
   F.place(f,1,-5000,100); F.place(f,2,1000,kmh2); F.place(f,3,1000+z3,130,x3); F.place(f,4,1000+z4,kmh4,x4)
   s.nextPerception=0; F.tick(e,f,1/60)
   if s.sideHeldAt==e.time then marked=marked+1 end
   if stop and stop() then return k end
  end
  return nil
 end
 assert(frames(600,0.5,-45-4.4,-3000,function() return s.state=='YIELD_HOLD' end),'scene: first yield')
 local side1=s.targetSide
 assert(frames(900,0.5,40,-3000,function() return s.state=='DRIVE' end),'scene: first yield over')
 local ended=e.time
 if wait then frames(wait*60,0.5,400,-3000) end
 -- o.tight : le côté de la première cession n'a plus que 1,2 m de piste (moins de K.sideMinRoom m de décalage permis).
 if o.tight then local a=f.cars[2]; if side1*e.g.offsetSign>0 then a.rightWidth=1.2 else a.leftWidth=1.2 end end
 local refused
 if o.slow then
  kmh2,kmh4=15,45
  local started=frames(120,0.5,400,-45-4.4,function() return F.yielding(s.state) end)
  refused={started=started,marked=marked,kept=s.sideKept or 0,lines=count(e,line)}
  kmh2,kmh4,x4=100,130,-x2
 end
 assert(frames(600,0.5,400,-45-4.4,function() return F.yielding(s.state) end),'scene: second yield')
 local late=e.time-ended
 if more then frames(more*60,0.5,400,-45-4.4) end
 return side1,s.targetSide,s.sideKept or 0,count(e,line),late,s.target,refused
end
tests.LOCK_SIDE_HOLD_YIELD_WIRE_210=function()
 assert(K.sideHold==true and K.sideHoldTime==6 and K.sideMinRoom==1 and K.sideFollowerLat==1 and K.speedMinYield==20)
 local a,b,kept,lines,late,target=yieldTwice(nil,-0.5,3)
 assert(a~=0 and target==4 and late<K.sideHoldTime,'scene: second yield to car 4 within the hold time ('..late..' s)')
 assert(b==a,'yield again within 6 s: the side of the first yield is kept ('..a..' then '..b..')')
 assert(kept==1 and lines==1,'one line, counted once for the whole manoeuvre ('..kept..', '..lines..')')
 a,b,kept,lines,late=yieldTwice(7,-0.5)
 assert(late>K.sideHoldTime and b==-a and kept==0 and lines==0,'7 s later: free choice, nothing written ('..a..' then '..b..', '..lines..')')
 a,b,kept,lines=yieldTwice(nil,0.5)
 assert(b==a and kept==0 and lines==0,'same side chosen anyway: nothing kept, nothing written')
 a,b,kept,lines=yieldTwice(nil,-1.5)
 assert(b==-a and kept==0 and lines==0,'follower already 1.5 m on that side: never toward it')
 a,b,kept,lines=yieldTwice(nil,-0.5,nil,{tight=true})
 assert(b==-a and kept==0 and lines==0,'kept side without K.sideMinRoom m of room: the other side ('..a..' then '..b..')')
 -- Cession refusée après que le côté a été tenu : ni ligne ni compte ; la cession qui part ensuite de ce côté par le
 -- choix ordinaire (suiveur passé de l'autre côté) n'est pas comptée non plus.
 local r
 a,b,kept,lines,late,target,r=yieldTwice(nil,-0.5,nil,{slow=true})
 assert(r.started==nil and r.marked>=30,'scene: yield refused (too slow) while the side is held by the decision ('..r.marked..' frames)')
 assert(r.kept==0 and r.lines==0,'yield refused: no line, no count ('..r.kept..', '..r.lines..')')
 assert(late<K.sideHoldTime and b==a and kept==0 and lines==0,'yield starting later on that side by the ordinary choice: not counted ('..kept..', '..lines..')')
end

-- 1 bis. Dépassement puis cession dans les K.sideHoldTime s (journée circuit) : l'IA 2 double la voiture 3, se rabat,
-- puis le suiveur 4 arrive du côté qui ferait choisir l'autre côté. Côté de cession « auto » : elle garde le côté du
-- dépassement, une ligne, un compte. Tour 3 de la relecture : cession « sur la ligne » (p.yieldSide « line » : elle ne
-- s'écarte pas) : côté tenu par la décision, mais ni ligne ni compte ; tour 4 : classe lente « prévisible » : pareil.
local function passThenYield(yieldSide,x4)
 local e,f=F.scene('J',4); local p=e.profiles.J
 p.personalLineJitter=0; p.yieldSide=yieldSide; p.overtakeSide='auto'; p.lapseEnabled=false; p.pressureEnabled=false
 E.changed(e); F.tick(e,f,0.2)
 local s=e.states[2]; s.persona.laneBias=0
 local marked,kmh2,z3,z4=0,130,20+4.4,-3000
 local function frames(n,stop)
  for k=1,n do
   F.place(f,1,-5000,100); F.place(f,2,1000,kmh2); F.place(f,3,1000+z3,100,0.2); F.place(f,4,1000+z4,130,x4)
   s.nextPerception=0; F.tick(e,f,1/60)
   if s.sideHeldAt==e.time then marked=marked+1 end
   if stop and stop() then return k end
  end
  return nil
 end
 assert(frames(600,function() return F.passing(s.state) end),'scene: pass'); local side1=s.targetSide
 z3=-60; assert(frames(900,function() return s.state=='DRIVE' end),'scene: pass over')
 local ended=e.time
 kmh2,z3,z4=100,-600,-45-4.4
 assert(frames(400,function() return F.yielding(s.state) end),'scene: yield after the pass')
 return side1,s.targetSide,s.sideKept or 0,count(e,'cote tenu: Driver_2 garde le cote de sa manoeuvre precedente'),marked,e.time-ended,s.yieldLine==true
end
tests.LOCK_SIDE_HOLD_LINE_WIRE_210=function()
 local a,b,kept,lines,marked,late,line=passThenYield('auto',-0.5)
 assert(a~=0 and late<K.sideHoldTime and not line,'scene: yield within the hold time ('..late..' s)')
 assert(b==a and kept==1 and lines==1,'yield after a pass: the side of the pass is kept, one line, counted once ('..a..' then '..b..', '..kept..', '..lines..')')
 a,b,kept,lines,marked,late,line=passThenYield('line',0.5)
 assert(late<K.sideHoldTime and line,'scene: yield on the line within the hold time ('..late..' s)')
 assert(kept==0 and lines==0,'yield on the line (the car does not move aside): no line, no count ('..kept..', '..lines..')')
 assert(marked>=1,'scene: the side was held by the decision of that yield ('..marked..')')
 -- Tour 4 : course multi-classe, classe lente « prévisible » (p.predictableSlowClass : elle garde sa ligne) : jamais
 -- dite non plus ; règle décochée (témoin) : elle s'écarte du côté tenu, une ligne, un compte.
 local function classYield(rule)
  local e,f=F.scene('C',4); local p=e.profiles.C
  p.personalLineJitter=0; p.lapseEnabled=false; p.defenseEnabled=false; p.multiClass=true; p.classPatterns='car_2:2,car_3:1,car_4:1'; p.predictableSlowClass=rule
  E.changed(e); F.tick(e,f,0.2)
  local s=e.states[2]; s.persona.laneBias=0
  local held=0
  local function frames(n,z3,z4,stop)
   for k=1,n do
    F.place(f,1,-5000,100); F.place(f,2,1000,100); F.place(f,3,1000+z3,125,0.5); F.place(f,4,1000+z4,125,-0.5)
    s.nextPerception=0; F.tick(e,f,1/60)
    if s.sideHeldAt==e.time then held=held+1 end
    if stop and stop() then return k end
   end
   return nil
  end
  assert(frames(600,-60-4.4,-3000,function() return s.state=='YIELD_HOLD' end),'scene: first class yield'); local side1=s.targetSide
  assert(frames(900,40,-3000,function() return s.state=='DRIVE' end),'scene: first class yield over')
  local ended=e.time
  assert(frames(600,400,-60-4.4,function() return F.yielding(s.state) end),'scene: second class yield')
  assert(s.yieldClass==true and e.time-ended<K.sideHoldTime and s.targetSide==side1,'scene: class yield within the hold time, on the kept side')
  return s.sideKept or 0,count(e,'cote tenu: Driver_2 garde le cote de sa manoeuvre precedente'),held
 end
 kept,lines=classYield(false)
 assert(kept==1 and lines==1,'slower class moving aside on the kept side: one line, counted once ('..kept..', '..lines..')')
 kept,lines,marked=classYield(true)
 assert(kept==0 and lines==0,'predictable slower class (keeps its line): no line, no count ('..kept..', '..lines..')')
 assert(marked>=1,'scene: the side was held by the decision of that yield ('..marked..')')
end

-- 2. Côté tenu, appel du dépassement. Journée circuit, côtés « auto » : l'IA 2 double la voiture 3 (0,2 m d'un côté),
-- se rabat, puis rattrape la voiture 4 (0,2 m de l'autre côté) : elle garde le côté du premier dépassement ; la décision
-- est relue à chaque image de la confirmation : une seule ligne, un seul compte, au départ réel. Voiture devant déjà
-- écartée de ce côté d'au moins K.nearLine m : jamais vers elle. 7 s plus tard : choix libre. blocked : le joueur roule
-- 2,5 m de ce côté, 40 m devant (couloir pris) : côté tenu par la décision, dépassement refusé : ni ligne ni compte ;
-- dépassement parti de l'autre côté faute de place : pareil.
local function passTwice(wait,x2,blocked,memoWidth,profile,pull)
 local e,f=F.scene(profile or 'J',4); local p=e.profiles[profile or 'J']
 p.personalLineJitter=0; p.yieldSide='auto'; p.overtakeSide='auto'; p.lapseEnabled=false; p.pressureEnabled=false; p.yieldEnabled=false
 E.changed(e); F.tick(e,f,0.2)
 local s=e.states[2]; s.persona.laneBias=0
 local line='cote tenu: Driver_2 garde le cote de sa manoeuvre precedente'
 local z1,x1,marked=-5000,0,0
 local function frames(n,z3,z4,stop)
  for k=1,n do
   F.place(f,1,1000+z1,100,x1); F.place(f,2,1000,130); F.place(f,3,1000+z3,100,0.2); F.place(f,4,1000+z4,100,x2)
   s.nextPerception=0; F.tick(e,f,1/60)
   if s.sideHeldAt==e.time then marked=marked+1 end
   if stop and stop() then return k end
  end
  return nil
 end
 assert(frames(600,20+4.4,3000,function() return F.passing(s.state) end),'scene: first pass')
 local side1=s.targetSide
 assert(frames(900,-60,3000,function() return s.state=='DRIVE' end),'scene: first pass over')
 local ended=e.time
 if wait then frames(wait*60,-600,3000) end
 if blocked then
  -- (Voiture 0,2 m d'un côté : écart latéral du signe opposé ; le côté tenu est celui où x est du signe de -0,2 × x2.)
  z1,x1=40+4.4,x2>0 and 2.5 or -2.5
  local started=frames(240,-600,20+4.4,function() return F.passing(s.state) end)
  return side1,started,s.sideKept or 0,count(e,line),marked,e.stats.passCorridor or 0
 end
 -- memoWidth : largeur de piste (m) laissée du côté du premier dépassement.
 if memoWidth then local a=f.cars[2]; if side1*e.g.offsetSign>0 then a.rightWidth=memoWidth else a.leftWidth=memoWidth end end
 local n=frames(600,-600,20+4.4,function() return F.passing(s.state) end)
 assert(n,'scene: second pass')
 if pull then
  -- Dépassement armé dans le sillage (course), puis déboîtement : pull='same' : cible rattrapée à 8 m, il déboîte du côté
  -- prévu ; pull='other' : la cible s'écarte de 2,5 m du côté prévu, il prend le côté qu'elle libère (l'autre).
  local armed={state=s.state,side=s.targetSide,kept=s.sideKept or 0,lines=count(e,line),arm=s.sideHeldArm}
  local gap=20
  if pull=='same' then gap=8 else x2=2.5*s.targetSide end
  local out=frames(300,-600,gap+4.4,function() return s.state=='OVT_IN' end)
  frames(30,-600,gap+4.4)
  return side1,s.targetSide,s.sideKept or 0,count(e,line),armed,out,s.reason
 end
 return side1,s.targetSide,s.sideKept or 0,count(e,line),e.time-ended,s.target,marked,s.state
end
tests.LOCK_SIDE_HOLD_PASS_WIRE_210=function()
 assert(K.nearLine==0.3 and K.inviteLat==2 and K.sideMinRoom==1 and K.passMinRoom==1.2)
 local a,b,kept,lines,late,target,marked,state0=passTwice(nil,-0.2)
 assert(a~=0 and target==4 and late<K.sideHoldTime and state0=='OVT_IN','scene: second pass on car 4 within the hold time, started in OVT_IN ('..late..' s, '..tostring(state0)..')')
 assert(b==a,'pass again within 6 s: the side of the first pass is kept ('..a..' then '..b..')')
 assert(marked>=10,'scene: side held by the decision on every frame of the confirmation ('..marked..' frames)')
 assert(kept==1 and lines==1,'decision read every frame: one line, counted once, at the real start ('..kept..', '..lines..')')
 a,b,kept,lines,late=passTwice(7,-0.2)
 assert(late>K.sideHoldTime and b==-a and kept==0 and lines==0,'7 s later: free choice ('..a..' then '..b..')')
 -- Garde-fou de la relecture : voiture devant déjà 0,8 m de ce côté (sous K.inviteLat : pas une invitation).
 a,b,kept,lines=passTwice(nil,-0.8)
 assert(b==-a and kept==0 and lines==0,'car ahead already 0.8 m on the kept side: never toward it ('..a..' then '..b..')')
 -- Dépassement refusé (couloir pris plus loin de ce côté) après que le côté a été tenu : ni ligne ni compte.
 local started
 a,started,kept,lines,marked=passTwice(nil,-0.2,true)
 assert(started==nil and marked>=60,'scene: pass refused while the side is held by the decision ('..tostring(started)..', '..marked..' frames)')
 assert(kept==0 and lines==0,'pass refused: no line, no count ('..kept..', '..lines..')')
 -- Côté tenu par la décision (1,1 m de décalage permis : au moins K.sideMinRoom), mais sans la place d'un dépassement
 -- (K.passMinRoom) : le dépassement part de l'autre côté : ni ligne ni compte.
 a,b,kept,lines,late,target,marked=passTwice(nil,-0.2,nil,3.07)
 assert(marked>=10 and b==-a,'scene: side held by the decision, pass started on the other side for room ('..marked..' frames, '..a..' then '..b..')')
 assert(kept==0 and lines==0,'pass started on the other side: no line, no count ('..kept..', '..lines..')')
 -- Tour 3 de la relecture : en course, le dépassement part armé dans le sillage (OVT_ARM : le côté se décide au
 -- déboîtement) : côté tenu par la décision, ni ligne ni compte ; hors course (cas du début), il part en OVT_IN : compté.
 local state
 a,b,kept,lines,late,target,marked,state=passTwice(nil,-0.2,nil,nil,'C')
 assert(state=='OVT_ARM' and b==a and marked>=5 and late<K.sideHoldTime,'scene: race, second pass armed in the wake, side held by the decision ('..tostring(state)..', '..marked..' frames)')
 assert(kept==0 and lines==0,'race, pass armed: no line, no count ('..kept..', '..lines..')')
 -- Tour 4 : le dépassement armé du côté tenu est dit quand il déboîte de ce côté, une ligne et un compte ; s'il
 -- déboîte de l'autre côté (cible qui s'écarte du côté prévu) : rien.
 local armed,out,why
 a,b,kept,lines,armed,out,why=passTwice(nil,-0.2,nil,nil,'C','same')
 assert(armed.state=='OVT_ARM' and armed.kept==0 and armed.lines==0 and armed.arm==a,'race, armed on the kept side: nothing said yet, side remembered ('..tostring(armed.arm)..')')
 assert(out and b==a,'scene: pull-out on the kept side ('..tostring(why)..', '..b..')')
 assert(kept==1 and lines==1,'race, pull-out on the kept side: one line, counted once ('..kept..', '..lines..')')
 a,b,kept,lines,armed,out,why=passTwice(nil,-0.2,nil,nil,'C','other')
 assert(armed.state=='OVT_ARM' and armed.arm==a and out and b==-a,'scene: armed on the kept side, pull-out on the other side ('..tostring(why)..', '..a..' then '..b..')')
 assert(kept==0 and lines==0,'race, pull-out on the other side: no line, no count ('..kept..', '..lines..')')
end

-- 3. Place latérale tenue (M.reachable pour le mouvement, M.room pour la décision : même borne). Piste qui se resserre
-- puis se rouvre (6 m) pendant une manœuvre jouée par le moteur : en cession et en défense, le décalage ne remonte
-- qu'après K.boundRiseHold s, et la place lue par la décision (lever de pied de la cession) est tenue pareil ; en
-- évitement et en dépassement (jusqu'au bord coupé ou non), il remonte tout de suite ; en conduite libre, la décision
-- d'un dépassement lit la place du moment.
local function squeeze(mode)
 local e,f=F.scene(mode=='defend' and 'C' or 'J',4); local p=e.p
 p.personalLineJitter=0; p.lapseEnabled=false
 if mode~='yield' then p.yieldEnabled=false; p.pressureEnabled=false end
 E.changed(e); F.tick(e,f,0.2)
 local s=e.states[2]; s.persona.laneBias=0; s.persona.assertiveness=1
 local a=f.cars[2]; local o={gap=45}
 local function frames(n,w,stop)
  for k=1,n do
   F.place(f,1,6000,100); F.place(f,4,3000,100)
   if mode=='yield' then F.place(f,2,1000,100); F.place(f,3,1000-o.gap-4.4,130,0)
   elseif mode=='avoid' then F.place(f,2,1000,100); F.place(f,3,1060,0,0); f.cars[3].stopped=10
   elseif mode=='defend' then F.place(f,2,1000,150); F.place(f,3,1000-8-4.4,158,0.8); for i=1,4 do f.cars[i].lap=3 end
   else F.place(f,2,1000,130); F.place(f,3,1000+20+4.4,100,0) end
   a.leftWidth=w; a.rightWidth=w; s.nextPerception=0; F.tick(e,f,1/60)
   if stop and stop() then return k end
  end
  return nil
 end
 -- Place (m) lue par les décisions du côté de la manœuvre, à l'image qui vient d'être jouée (heure et voiture de l'image
 -- remises pour la lecture, comme pendant le pas de cette voiture).
 local function room()
  local keepState=D.clockState; D.clockState=s
  local r=D.room(s,f.cars[2],e.run,(s.targetSide~=0 and s.targetSide or s.offset)*e.g.offsetSign>0)
  D.clockState=keepState
  return r
 end
 return e,f,s,frames,o,room
end
tests.LOCK_BOUND_RISE_WIRE_210=function()
 assert(K.boundRiseHold==1.5 and K.boundStale==0.5 and K.passToEdge==true and K.sideMinRoom==1 and K.yieldCapGapOff==40 and K.passMinRoom==1.2)
 local hold=math.floor(K.boundRiseHold*60+0.5)
 -- Cession : mouvement tenu, et place de la décision tenue pareil. Côté resserré à 1,05 m (0,125 m de décalage permis),
 -- suiveur à 30 m (lever de pied de la cession, qui exige K.sideMinRoom m de place lue par M.room).
 local tight=1.05; local low=(tight-1.85*0.5)/tight
 local e,f,s,frames,o,room=squeeze('yield')
 assert(frames(600,6,function() return s.state=='YIELD_HOLD' end),'scene: yield held'); o.gap=30; frames(60,6)
 assert(math.abs(s.offset)>low+0.3 and s.yieldCap~=nil,'scene: yield offset reached, lift of the yield on ('..s.offset..')')
 frames(150,tight); assert(math.abs(s.offset)<low+0.03 and s.yieldCap==nil,'side closing: followed at once, no lift without room to move aside ('..s.offset..')')
 frames(hold-10,6)
 assert(F.yielding(s.state) and math.abs(s.offset)<low+0.01,'yield, side reopened for 1.3 s: movement still held ('..s.offset..')')
 assert(s.yieldCap==nil,'yield, side reopened for 1.3 s: the decision reads the same held room, no lift yet')
 assert(room()<K.sideMinRoom,'yield: M.room held like the movement ('..room()..' m)')
 frames(70,6)
 assert(F.yielding(s.state) and math.abs(s.offset)>low+0.15 and s.yieldCap~=nil,'yield, after K.boundRiseHold s: the offset comes back, lift on again ('..s.offset..')')
 assert(room()>0.8*6,'yield, after K.boundRiseHold s: M.room reopened ('..room()..' m)')
 -- Évitement et dépassement : tout de suite.
 local narrow=(1.5-1.85*0.5)/1.5 -- borne d'un côté de 1,5 m pour une voiture de 1,85 m
 for _,mode in ipairs({'avoid','pass','pass sans bord'}) do
  local keep=K.passToEdge; if mode=='pass sans bord' then K.passToEdge=false end
  local ok,err=pcall(function()
   e,f,s,frames,o,room=squeeze(mode)
   local function there() if mode=='avoid' then return s.state=='AVOID' end return s.state=='OVT_IN' or s.state=='OVT_HOLD' end
   assert(frames(600,6,there),mode..': scene'); frames(120,6)
   assert(there() and math.abs(s.offset)>narrow+0.05,mode..': scene, offset beyond the narrow bound ('..s.offset..')')
   frames(90,1.5); assert(there() and math.abs(s.offset)<narrow+0.03,mode..': side closing followed ('..s.offset..')')
   frames(40,6); assert(there() and math.abs(s.offset)>narrow+0.05,mode..': side reopened for 0.7 s: the offset is back already ('..s.offset..')')
   assert(room()>0.8*6,mode..': M.room is the room of the moment ('..room()..' m)')
  end)
  K.passToEdge=keep
  assert(ok,err)
 end
 -- Conduite libre, décision d'un dépassement (elle lit M.room à chaque image) : sans place (1,05 m de chaque côté), pas
 -- de départ ; piste rouverte : départ tout de suite, jamais retenu K.boundRiseHold s.
 e,f,s,frames=squeeze('pass')
 frames(120,tight)
 assert(s.state=='DRIVE' and (e.stats.passNoRoom or 0)>=1,'free driving, no room on either side: no pass ('..s.state..')')
 local n=frames(hold,6,function() return F.passing(s.state) end)
 assert(n and n<=10,'free driving, side reopened: the pass starts at once ('..tostring(n)..' frames)')
 -- Défense : tenue (piste resserrée dès avant la défense, rouverte 0,5 s après son début ; la défense dure K.defenseTime s).
 local chance=K.defenseChance; K.defenseChance=1
 local ok,err=pcall(function()
  local function defend(reopen)
   e,f,s,frames,o,room=squeeze('defend')
   local w=1.2; local bound=(w-1.85*0.5)/w
   assert(frames(120,w,function() return s.state=='DEFEND' end),'scene: defence')
   frames(30,w); frames(84,reopen and 6 or w)
   assert(s.state=='DEFEND' and s.reason=='attacker','scene: still defending after 1.9 s ('..s.state..')')
   return math.abs(s.offset),bound,room()
  end
  local held,bound,heldRoom=defend(true)
  local closed=defend(false)
  assert(closed<bound+0.01,'scene: narrow side, defence offset at the bound ('..closed..')')
  assert(held<bound+0.01,'defence, side reopened for 1.4 s: still held ('..held..' for a bound of '..bound..')')
  assert(heldRoom<bound*6+0.05,'defence: M.room held like the movement ('..heldRoom..' m)')
 end)
 K.defenseChance=chance
 assert(ok,err)
end

-- 3 bis. Tour 3 de la relecture : en YIELD_OUT (retour d'une cession), la place du moment (heldStates : YIELD_IN,
-- YIELD_HOLD, DEFEND). Journée circuit, côté de cession réglé à droite ; l'IA 2 cède au suiveur 3, il passe ; le côté
-- droit se resserre (1,05 m) juste avant le retour, puis se rouvre quand le retour commence et que le suiveur 4 arrive :
-- M.room lue en entier tout de suite, et la nouvelle cession décidée pendant le retour reste du côté réglé (avec une
-- borne encore tenue, la décision lisait « pas de place à droite » et partait à gauche).
tests.LOCK_BOUND_YIELD_OUT_WIRE_210=function()
 assert(K.boundRiseHold==1.5 and K.sideMinRoom==1)
 -- narrowFor : images de côté droit resserré juste avant le retour (nil : jamais) ; outAfter : images entre le passage
 -- du suiveur et le début du retour, mesurées par un premier passage sans resserrement.
 local function run(narrowFor,outAfter)
  local e,f=F.scene('J',4); local p=e.profiles.J; p.personalLineJitter=0; p.lapseEnabled=false; E.changed(e); F.tick(e,f,0.2)
  assert(p.yieldSide=='right' and e.g.offsetSign==1,'scene: yield side set to the right')
  -- (Ligne de l'IA un rien à droite : le retour vise ce côté, comme le fait la variation de ligne en jeu.)
  local s=e.states[2]; s.persona.laneBias=0.05
  local a=f.cars[2]; local z3,z4=-45-4.4,3000
  local function frames(n,right,stop)
   for k=1,n do
    F.place(f,1,6000,100); F.place(f,2,1000,100); F.place(f,3,1000+z3,130,0); F.place(f,4,1000+z4,z4<0 and 130 or 100,0)
    a.leftWidth=6; a.rightWidth=right; s.nextPerception=0; F.tick(e,f,1/60)
    if stop and stop() then return k end
   end
   return nil
  end
  assert(frames(600,6,function() return s.state=='YIELD_HOLD' end),'scene: first yield'); frames(30,6)
  assert(s.targetSide==1,'scene: yield to the right')
  z3=40
  local n
  if narrowFor then
   frames(outAfter-narrowFor-1,6); frames(narrowFor,1.05)
   assert(s.state=='YIELD_HOLD' and s.wbHeldR~=nil and s.wbHeldR<0.05,'scene: right side closed just before the return, bound held ('..tostring(s.wbHeldR)..')')
   n=frames(1,6,function() return s.state=='YIELD_OUT' end)
   assert(n==1 and math.abs(s.offset)>0.4,'scene: return started with the side reopened ('..s.state..', '..s.offset..')')
  else n=frames(600,6,function() return s.state=='YIELD_OUT' end) end
  -- Place lue par la décision à droite, à l'image du début du retour.
  local keepState=D.clockState; D.clockState=s; local room=D.room(s,a,e.run,true); D.clockState=keepState
  z4=-45-4.4
  local drive=false
  local again=frames(math.floor(K.boundRiseHold*60)-5,6,function() if s.state=='DRIVE' then drive=true end; return s.state=='YIELD_IN' end)
  local side,target,off0=s.targetSide,s.target,math.abs(s.offset)
  frames(60,6)
  return n,room,again,drive,side,target,off0,math.abs(s.offset)
 end
 local outAfter=run(nil)
 assert(outAfter and outAfter>30,'scene: frames before the return ('..tostring(outAfter)..')')
 local _,room,again,drive,side,target,off0,off1=run(10,outAfter)
 assert(room>0.8*6,'YIELD_OUT, side just reopened: M.room read in full at once ('..room..' m)')
 assert(again and not drive and target==4,'scene: new yield to car 4 decided during the return, before K.boundRiseHold s ('..tostring(again)..')')
 assert(side==1,'new yield decided during the return: still on the set side, never swapped by a held bound ('..side..')')
 assert(off1>off0+0.1,'new yield decided during the return: it moves aside at once, from the room of the moment ('..off0..' -> '..off1..')')
end

-- 4 a et d. Coéquipiers, défense (« if judged and not mate ») : attaquant 8 m derrière, 0,8 m de côté, +8 km/h, tirage
-- de la défense à 1. Sans écurie : défense lancée (témoin) ; coéquipier : jamais, une ligne et un compte par paire et
-- par tour ; coéquipier qui lui prend un tour (aucune défense à juger) : ni ligne ni compte.
local function defence(mates,lapAhead)
 local e,f=F.scene('C',4); e.p.personalLineJitter=0; E.changed(e); F.tick(e,f,1/60)
 local s=e.states[2]; s.persona.assertiveness=1
 if mates then teams(e,f) end
 local defended=false
 local function frames(n,lap)
  for _=1,n do
   F.place(f,1,6000,100); F.place(f,4,3000,100); F.place(f,2,1000,150); F.place(f,3,1000-8-4.4,158,0.8)
   for i=1,4 do f.cars[i].lap=lap end; if lapAhead then f.cars[3].lap=lap+1 end
   s.nextPerception=0; F.tick(e,f,1/60)
   if s.state=='DEFEND' then defended=true end
  end
 end
 frames(120,3)
 local line1,n1=count(e,'coequipiers: Driver_2 ne se defend pas contre Driver_3'),e.stats.mateNoDefence or 0
 frames(60,4)
 return defended,line1,n1,e.stats.mateNoDefence or 0,count(e,'defense: Driver_2 couvre Driver_3')
end
tests.LOCK_TEAM_DEFENCE_WIRE_210=function()
 assert(K.teams==true and K.teamPeriod==5)
 local chance=K.defenseChance; K.defenseChance=1
 local ok,err=pcall(function()
  local defended,line,n,_,said=defence(false)
  assert(defended and said==1 and line==0 and n==0,'no teams: the defence starts, nothing said about teammates')
  local n2
  defended,line,n,n2,said=defence(true)
  assert(not defended and said==0,'teammate attacking: never a defence')
  assert(line==1 and n==1,'one line, counted once for the pair on that lap ('..line..', '..n..')')
  assert(n2==2,'next lap: counted once more ('..n2..')')
  defended,line,n,n2=defence(true,true)
  assert(not defended and line==0 and n==0 and n2==0,'teammate lapping it (no defence to judge): no line, no count ('..line..', '..n2..')')
 end)
 K.defenseChance=chance
 assert(ok,err)
end

-- 4 b. Coéquipiers, couverture de l'intérieur (défense anticipée, scène de tests/review164dc.lua, tirage à 1) :
-- suiveur aligné 15 m derrière, 250 m avant le freinage : couverture sans écurie (témoin), jamais devant son coéquipier.
tests.LOCK_TEAM_COVER_WIRE_210=function()
 local chance=K.coverChance; K.coverChance=1
 local saved=Snapshot.turnAhead; Snapshot.turnAhead=function() return 1 end
 local ok,err=pcall(function()
  local function run(mates)
   local e,f=F.scene('C',4); local p=e.profiles.C
   p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.defenseEnabled=true; p.startDelay=0; p.startRelax=0
   p.towBreakEnabled=false; p.slipstreamEnabled=false
   E.changed(e)
   local s=e.states[2]; local z=3*f.length+1000
   F.place(f,1,z-5000,100); F.place(f,4,z-7000,100); F.place(f,2,z,250); F.place(f,3,z-3000,250)
   F.tick(e,f,1/60)
   if mates then teams(e,f) end
   local m=e.aero; assert(m and m.bins>0,'aero map')
   local r=math.floor(250*m.bins/f.length+0.5)
   for b=1,m.bins do m.seen[b]=K.towMapSeen; m.st[b]=1; m.run[b]=r end
   local covered=false
   for _=1,30 do
    F.place(f,1,z-5000,100); F.place(f,4,z-7000,100); F.place(f,2,z,250); F.place(f,3,z-15-4.4,270,0)
    e.states[3].state='DRIVE'; s.nextPerception=0; m.at=e.time
    F.tick(e,f,1/60)
    if s.state=='DEFEND' and s.reason=='cover' then covered=true end
   end
   return covered,count(e,'defense anticipee:'),e.stats.defenceCover or 0
  end
  local covered,lines,n=run(false)
  assert(covered and lines==1 and n==1,'no teams: the inside is covered')
  covered,lines,n=run(true)
  assert(not covered and lines==0 and n==0,'teammate behind: never covered ('..lines..', '..n..')')
 end)
 K.coverChance=chance; Snapshot.turnAhead=saved
 assert(ok,err)
end

-- 4 c. Coéquipiers, attaque plus douce : dépassement lancé par le moteur sur la voiture 3 ; agressivité commandée
-- (lissée sur quelques images) × K.mateAggression quand la cible est son coéquipier.
tests.LOCK_TEAM_ATTACK_WIRE_210=function()
 assert(K.mateAggression==0.8)
 local function run(mates)
  local e,f=F.scene('C',4); local p=e.profiles.C; p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.defenseEnabled=false
  E.changed(e); F.tick(e,f,0.2)
  local s=e.states[2]
  local function put(gap) F.place(f,1,6000,100); F.place(f,4,3000,100); F.place(f,2,1000,130); F.place(f,3,1000+gap+4.4,100,0.2); for i=1,4 do f.cars[i].lap=3 end end
  put(800)
  if mates then teams(e,f) end
  for _=1,180 do put(20); s.nextPerception=0; F.tick(e,f,1/60) end
  assert(F.passing(s.state) and s.target==3,'scene: pass on car 3 ('..s.state..')')
  return e.commands[2].aggression
 end
 local rival,mate=run(false),run(true)
 assert(math.abs(mate/rival-K.mateAggression)<0.02,'attack on a teammate: aggression x '..K.mateAggression..' ('..rival..' -> '..mate..')')
end

-- 5. Dépassement rendu avant une courbe rapide (scène de LOCK_PASS_CORNER_2091 : IA 2 à 290 km/h, décalée de 0,5).
-- o.turn(k) : remplace Snapshot.turnInfo (nil : la vraie lecture ; k : image) ; o.state : état de l'IA 2 ; o.pace : allure
-- apprise partout (km/h, ou fonction de l'image) ; o.beside : cible vraiment à sa hauteur ; o.off0 : décalage de départ ;
-- o.kmh : vitesse (ou fonction de l'image) ; o.slowAt, o.slowKmh : vitesse changée à partir de cette image ; o.at : image
-- où la règle et le décalage sont relevés en plus de la fin (res.onAt, res.offAt) ; o.paceMap(d,k) : allure apprise (km/h,
-- 0 : inconnue) d m devant la voiture (négatif : derrière elle), par case de 25 m.
local function corner(o)
 local ti=Snapshot.turnInfo
 local frame=0
 if o.turn then Snapshot.turnInfo=function() return o.turn(frame) end end
 local res
 local ok,err=pcall(function()
  local e,f=F.scene('C',4); e.g.offsetSign=-1; e.g.sideSign=-1; E.changed(e)
  for i=1,4 do f.cars[i].sideDot=-1 end
  local s=e.states[2]; s.offset=o.off0 or 0.5
  local low=math.huge; local onAt,offAt
  for k=1,(o.frames or 60) do
   frame=k
   local kmh=type(o.kmh)=='function' and o.kmh(k) or o.slowAt and k>=o.slowAt and o.slowKmh or o.kmh or 290
   s.state=o.state or 'OVT_IN'; s.reason='pass'; s.target=3; s.targetSide=1; s.base=0; s.passStartAt=e.time; s.passMinGap=12; s.passGap0=12; s.passName='Cible'
   s.abortSlow=0; s.passStall=0; s.passAlongside=o.beside==true; s.passProgRef=12; s.passProgTime=0; s.lastPassTarget=3; s.restUntil=0
   local pace=type(o.pace)=='function' and o.pace(k) or o.pace
   if pace then for b=1,e.delta.bins do s.pace[b]=pace/3.6 end end
   if o.paceMap then local n,L=e.delta.bins,f.length; for b=1,n do local c=(b-0.5)/n*L; s.pace[b]=(o.paceMap(c<=L/2 and c or c-L,k) or 0)/3.6 end end
   F.place(f,1,-5000,100); F.place(f,2,0,kmh); F.place(f,3,o.beside and 1 or 14,kmh,o.beside and -3 or 0); F.place(f,4,4000,100)
   s.nextPerception=0
   F.tick(e,f,1/60)
   if k>20 then low=math.min(low,e.commands[2].level) end
   if k==o.at then onAt=s.passCornerOn==true; offAt=s.offset end
  end
  res={off=s.offset,level=low,last=e.commands[2].level,lines=count(e,'avant une courbe rapide'),stat=e.stats.passCorner or 0,on=s.passCornerOn==true,onAt=onAt,offAt=offAt,alongside=s.alongside==true,e=e}
 end)
 Snapshot.turnInfo=ti
 assert(ok,err)
 return res
end
local function bend() return 1,120,0.5 end
local function straight() return 0,nil,0 end
-- 5 a. Courbe « rapide » (H.fastCorner dans H.passCorner). Tour 2 de la relecture : seuil absolu (allure apprise la plus
-- basse au braquage d'au moins K.passCornerPaceKmh km/h ; inconnue : rapide) ; tour 3 : et part de l'allure d'approche ;
-- tour 6 : jugé une fois par virage (son point de braquage), il ne dépend que de l'endroit : même verdict à 290 puis à
-- 214 km/h (comparé à la vitesse du moment, il basculait de « lent » à « rapide » au freinage pour 150 km/h apprise).
tests.LOCK_PASS_CORNER_FAST_WIRE_210=function()
 assert(K.passCornerPaceKmh==150 and K.passCornerPaceSpan==50 and K.passCornerPaceStep==25 and K.passCornerKmh==180 and K.passCornerPeriod==0.25)
 assert(K.passCornerPaceShare==0.7 and K.passCornerApproach==200 and K.paceBinMeters==50 and K.passCornerSame==50)
 local free=corner({turn=straight})
 assert(free.off>0.45 and not free.on and free.lines==0,'scene: no corner, the pass goes on ('..free.off..')')
 local r=corner({turn=bend})
 assert(r.on and r.off<0.4 and r.lines==1 and r.stat==1,'pace unknown: fast corner, back toward its line ('..r.off..')')
 r=corner({turn=bend,pace=160})
 assert(r.on and r.off<0.4 and r.lines==1 and r.stat==1,'pace learnt at 160 km/h in the corner: fast corner ('..r.off..')')
 r=corner({turn=bend,pace=100})
 assert(not r.on and r.off>0.45 and r.lines==0 and r.stat==0,'pace learnt at 100 km/h in the corner (hairpin): the rule stays off ('..r.off..')')
 -- Tour 3 de la relecture : et pas un virage pris après un gros freinage : allure du virage d'au moins
 -- K.passCornerPaceShare de la plus haute allure apprise des K.passCornerApproach m d'avant le braquage (braquage à
 -- 120 m : virage appris à partir de 100 m devant, approche de 100 m derrière à 100 m devant la voiture).
 local function learnt(cornerKmh,approach) return function(d) if d>=100 then return cornerKmh end return approach(d) end end
 r=corner({turn=bend,paceMap=learnt(190,function() return 320 end)})
 assert(not r.on and r.off>0.45 and r.stat==0,'corner learnt at 190 km/h after an approach at 320 (0.59): a braking zone, the rule stays off ('..r.off..')')
 r=corner({turn=bend,paceMap=learnt(190,function() return 250 end)})
 assert(r.on and r.off<0.4 and r.stat==1,'corner learnt at 190 km/h after an approach at 250 (0.76): fast corner ('..r.off..')')
 r=corner({turn=bend,paceMap=learnt(190,function() return 0 end)})
 assert(r.on and r.off<0.4 and r.stat==1,'approach unknown: the absolute threshold alone, fast corner ('..r.off..')')
 r=corner({turn=bend,paceMap=learnt(190,function(d) return d<-25 and d>-100 and 320 or 250 end)})
 assert(not r.on and r.stat==0,'highest approach pace 150 to 200 m before the turn-in: still read, braking zone')
 r=corner({turn=bend,paceMap=learnt(190,function(d) return d<-100 and 320 or 250 end)})
 assert(r.on and r.stat==1,'higher pace more than K.passCornerApproach m before the turn-in: not read, fast corner')
 -- Le défaut du tour 1 : allure apprise de 150 km/h, approche à 290 km/h puis freinage à 214 km/h (à partir de la
 -- demi-seconde) : même endroit, même verdict : rapide dès l'approche et encore au freinage ; 140 km/h : lent du début
 -- à la fin.
 r=corner({turn=bend,pace=150,slowAt=31,slowKmh=214,frames=120,at=30})
 assert(r.onAt==true and r.on and r.lines==1 and r.stat==1,'150 km/h learnt, 290 then 214 km/h: fast from the approach on, one episode ('..tostring(r.onAt)..', '..r.stat..')')
 r=corner({turn=bend,pace=140,slowAt=31,slowKmh=214,frames=120,at=30})
 assert(r.onAt==false and not r.on and r.stat==0,'140 km/h learnt, 290 then 214 km/h: never a fast corner')
 -- Tour 6 (une seule règle) : un virage = son point de braquage sur la piste ; jugé une fois, voiture en ligne droite,
 -- verdict gardé pour lui. Vu d'abord sous K.passCornerKmh (règle éteinte), carte d'allure changée ensuite : le premier
 -- verdict reste, dans les deux sens.
 local function speed(k) return k<=30 and 170 or 290 end
 r=corner({turn=bend,kmh=speed,pace=function(k) return k<=30 and 160 or 100 end,frames=90,at=30})
 assert(r.onAt==false and r.on,'judged fast at first sight: stays fast for this corner')
 r=corner({turn=bend,kmh=speed,pace=function(k) return k<=30 and 100 or 160 end,frames=90,at=30})
 assert(r.onAt==false and not r.on and r.stat==0,'judged slow at first sight: stays slow for this corner, never switched on later')
 -- Oublié dès qu'il n'y a plus de virage visible : le virage suivant est jugé pour lui-même.
 r=corner({turn=function(k) if k>30 and k<=60 then return 0,nil,0 end return 1,120,0.5 end,pace=function(k) return k<=30 and 100 or 160 end,frames=120,at=30})
 assert(r.onAt==false and r.on,'not fast, then no corner in view, then a fast corner: judged for itself, rule on')
 -- Autre virage : point de braquage à plus de K.passCornerSame m du premier : jugé de nouveau ; à 25 m : le même.
 local function far(d) return function(k) if k<=30 then return 1,100,0.5 end return 1,d,0.5 end end
 r=corner({turn=far(175),pace=function(k) return k<=30 and 100 or 160 end,frames=90,at=30})
 assert(r.onAt==false and r.on,'turn-in point 75 m further (another corner): judged again, fast')
 r=corner({turn=far(125),pace=function(k) return k<=30 and 100 or 160 end,frames=90,at=30})
 assert(r.onAt==false and not r.on,'turn-in point 25 m further (within K.passCornerSame): the same corner, verdict kept')
end
-- 5 b et c. « À côté » = une voiture vraiment à sa hauteur (s.alongside, relu par le moteur à chaque image), jamais le
-- seul état OVT_HOLD ; IA déjà sur sa ligne (OVT_ARM) : ni ligne ni compte.
tests.LOCK_PASS_CORNER_BESIDE_WIRE_210=function()
 assert(K.passCornerLift==0.06)
 local r=corner({turn=bend,state='OVT_HOLD'})
 assert(not r.alongside,'scene: target 14 m ahead, not alongside')
 assert(r.off<0.4,'OVT_HOLD but still behind its target: back toward its line ('..r.off..')')
 assert(count(r.e,'revient sur sa ligne avant une courbe rapide')==1 and r.stat==1,'said as a return to its line, counted once')
 local free=corner({turn=straight,state='OVT_HOLD'})
 assert(free.off>0.45,'scene: without a corner the offset is kept ('..free.off..')')
 assert(math.abs(r.level-free.level)<1e-6,'not alongside: no lift ('..r.level..' / '..free.level..')')
 -- (Niveau commandé lissé sur quelques secondes : comparé au bout de 4 s.)
 local b=corner({turn=bend,state='OVT_HOLD',beside=true,frames=240}); local b0=corner({turn=straight,state='OVT_HOLD',beside=true,frames=240})
 assert(b.alongside and math.abs(b.off-b0.off)<0.05,'really alongside: side kept ('..b.off..' / '..b0.off..')')
 assert(math.abs(b.last/b0.last-(1-K.passCornerLift))<0.005,'really alongside: level x (1 - K.passCornerLift) ('..b0.last..' -> '..b.last..')')
 assert(count(b.e,'leve le pied a cote de sa cible avant une courbe rapide')==1 and b.stat==1,'said as a lift, counted once')
 -- Attente dans le sillage, déjà sur sa ligne : la règle est allumée, rien à rendre.
 local arm=corner({turn=bend,state='OVT_ARM',off0=0})
 assert(arm.on and arm.lines==0 and arm.stat==0,'already on its line: no line, no count ('..arm.lines..', '..arm.stat..')')
 local armOff=corner({turn=bend,state='OVT_ARM',off0=0.5})
 assert(armOff.lines==1 and armOff.stat==1,'off its line in the same state: one line, counted')
end
-- 5 e. Avec la vraie lecture Snapshot.turnInfo (trajectoire IA imitée : ligne droite de S m puis cap tourné de theta rad).
-- Virage minimal K.passCornerTurnMin : 0,3 rad (vu par la sonde, sous le seuil) : rien ; 0,5 rad : rendu. Distance
-- max(K.passCornerAheadMin, vitesse x K.passCornerTime) : braquage à 175 m, 190 km/h (158 m) : rien ; à 150 m : rendu ;
-- règle allumée, IA ralentie à 25 km/h (21 m) : braquage à 25 m encore devant (K.passCornerAheadMin), à 50 m : plus.
tests.LOCK_PASS_CORNER_TURNINFO_WIRE_210=function()
 assert(K.passCornerTurnMin==0.35 and K.passCornerTime==3 and K.passCornerAheadMin==40 and K.passCornerKmh==180 and K.duelTurnMin==0.2 and K.duelTurnAhead==200 and K.passCornerTurning==0.03)
 local savedTo,savedVec=ac.trackProgressToWorldCoordinateTo,rawget(_G,'vec3')
 local L=10000 -- longueur de la piste de tests/fixture.lua
 local function track(theta,S)
  ac.trackProgressToWorldCoordinateTo=function(p,r) local d=p*L
   if d<=S then r.x=0; r.y=0; r.z=d else r.x=(d-S)*math.sin(theta); r.y=0; r.z=S+(d-S)*math.cos(theta) end
  end
 end
 local ok,err=pcall(function()
  rawset(_G,'vec3',function() return {x=0,y=0,z=0} end)
  track(0.5,100)
  local turn,dist,total=Snapshot.turnInfo(0,L)
  assert(turn~=0 and dist==100 and math.abs(total-0.5)<1e-6,'scene: the real probe reads the bend ('..tostring(dist)..' m, '..total..' rad)')
  local r=corner({})
  assert(r.on and r.off<0.4 and r.lines==1,'0.5 rad 100 m ahead: pass pulled back ('..r.off..')')
  track(0.3,100)
  turn,dist,total=Snapshot.turnInfo(0,L); assert(turn~=0 and math.abs(total-0.3)<1e-6,'scene: 0.3 rad seen by the probe')
  r=corner({})
  assert(not r.on and r.off>0.45 and r.lines==0,'0.3 rad (under K.passCornerTurnMin): nothing ('..r.off..')')
  track(0.5,175)
  r=corner({kmh=190})
  assert(not r.on and r.off>0.45,'turn-in 175 m ahead at 190 km/h (3 s = 158 m): too far, nothing ('..r.off..')')
  r=corner({})
  assert(r.on and r.off<0.4,'same bend at 290 km/h (3 s = 242 m): pulled back ('..r.off..')')
  track(0.5,150)
  r=corner({kmh=190})
  assert(r.on and r.off<0.4,'turn-in 150 m ahead at 190 km/h: pulled back ('..r.off..')')
  -- Braquage dans les 50 m (premier ou deuxième segment de la sonde) : la voiture « tourne déjà » (tour 6) : la règle
  -- ne s'allume plus si près, voiture posée là sans approche.
  track(0.5,25)
  local _,_,_,_,turning=Snapshot.turnInfo(0,L)
  assert(math.abs(turning)>=K.passCornerTurning,'scene: a bend 25 m ahead reads as already turning ('..tostring(turning)..')')
  r=corner({})
  assert(not r.on and r.off>0.45,'placed 25 m before the turn-in, already turning: never switched on there ('..r.off..')')
 end)
 ac.trackProgressToWorldCoordinateTo=savedTo; rawset(_G,'vec3',savedVec)
 assert(ok,err)
 -- Distance minimale K.passCornerAheadMin (lecture remplacée : voiture en ligne droite) : règle allumée à 290 km/h,
 -- puis IA à 25 km/h (3 s = 21 m) : braquage à 25 m encore devant, à 50 m : plus.
 local r=corner({turn=function() return 1,25,0.5 end,slowAt=31,slowKmh=25,frames=90})
 assert(r.on,'slowed down 25 m before the turn-in: the corner is still ahead (K.passCornerAheadMin)')
 r=corner({turn=function() return 1,50,0.5 end,slowAt=31,slowKmh=25,frames=90})
 assert(not r.on,'slowed down 50 m before the turn-in: no longer ahead')
end

-- 5 g. Tours 3 à 7 de la relecture : règle allumée, puis en ligne droite le virage visible est un autre, jugé pas
-- rapide (zone de freinage après la courbe à fond) : règle éteinte avec le maintien court K.passCornerAfterNext (0,4 s :
-- la fin de la courbe reste couverte, le dépassement reprend au freinage) ; virage suivant rapide : la règle reste
-- allumée, un seul épisode ; plus de virage du tout : éteinte avec le maintien K.passCornerAfter (1,5 s).
-- (Lecture toutes les K.passCornerPeriod s : le changement de l'image 31 est lu à l'image 31.)
tests.LOCK_PASS_CORNER_NEXT_WIRE_210=function()
 assert(K.passCornerAfter==1.5 and K.passCornerAfterNext==0.4 and K.passCornerPeriod==0.25)
 local function turns(second) return function(k) if k<=30 then return 1,100,0.5 end if second then return 1,second,0.5 end return 0,nil,0 end end
 local function paces(second) return function(k) return k<=30 and 160 or second end end
 local r=corner({turn=turns(175),pace=paces(100),frames=50,at=30})
 assert(r.onAt==true and r.offAt<0.4,'scene: fast corner, pass pulled back ('..tostring(r.offAt)..')')
 assert(not r.on and r.off<r.offAt,'a braking zone follows: rule off, pass still held 0.3 s later ('..r.offAt..' -> '..r.off..')')
 local held=r.off
 r=corner({turn=turns(175),pace=paces(100),frames=110,at=30})
 assert(not r.on and r.off>held+0.1,'a braking zone follows: the pass has resumed 1.3 s later, after K.passCornerAfterNext s ('..held..' -> '..r.off..')')
 r=corner({turn=turns(175),pace=paces(160),frames=180,at=30})
 assert(r.onAt==true and r.on and r.off<=r.offAt and r.stat==1,'another fast corner follows: the rule stays on, one episode ('..r.offAt..' -> '..r.off..', '..r.stat..')')
 r=corner({turn=turns(nil),pace=paces(160),frames=110,at=30})
 assert(r.onAt==true and not r.on and r.off<0.02,'no corner any more: off, still held 1.3 s later by K.passCornerAfter ('..r.offAt..' -> '..r.off..')')
 r=corner({turn=turns(nil),pace=paces(160),frames=180,at=30})
 assert(not r.on and r.off>0.1,'no corner any more: the pass resumes after K.passCornerAfter s ('..r.off..')')
end

-- 5 h. Tour 4 de la relecture (constat du tour 3 corrigé). Avec la vraie lecture Snapshot.turnInfo, voiture qui avance
-- sur une trajectoire IA imitée : ligne droite de S1 m, courbe rapide de rayon R1 sur A1 rad, ligne droite de G m, puis
-- virage lent de rayon R2 du même côté (nil : rien). Allure apprise : straight en ligne droite, corner dans la courbe,
-- slow à partir de 25 m avant le virage lent (o.paceAt(m) : autre carte d'allure) ; o.kmh : vitesse, ou fonction de la
-- position. Rend où la règle s'allume et s'éteint (m) et le décalage au braquage, à la sortie de la courbe, à l'entrée
-- du virage lent, le plus grand dans la courbe passé ses 0,15 premiers rad, et le plus petit dans la courbe.
local function drive(o)
 local L=10000
 local S1,R1,A1,G,R2,A2=o.S1,o.R1,o.A1,o.G or 0,o.R2,1.5
 local e1=S1+R1*A1; local s2=e1+G
 local function line(p,r)
  local d=(p%1)*L; r.y=0
  if d<=S1 then r.x=0; r.z=d; return end
  if d<=e1 then local th=(d-S1)/R1; r.x=R1*(1-math.cos(th)); r.z=S1+R1*math.sin(th); return end
  local x1,z1=R1*(1-math.cos(A1)),S1+R1*math.sin(A1)
  if d<=s2 or not R2 then local u=d-e1; r.x=x1+u*math.sin(A1); r.z=z1+u*math.cos(A1); return end
  local x2,z2=x1+G*math.sin(A1),z1+G*math.cos(A1)
  local th=math.min((d-s2)/R2,A2); local h=A1+th
  local x,z=x2+R2*math.cos(A1)-R2*math.cos(h),z2-R2*math.sin(A1)+R2*math.sin(h)
  local u=math.max(0,d-s2-R2*A2); r.x=x+u*math.sin(h); r.z=z+u*math.cos(h)
 end
 local savedTo,savedVec=ac.trackProgressToWorldCoordinateTo,rawget(_G,'vec3')
 ac.trackProgressToWorldCoordinateTo=line; rawset(_G,'vec3',function() return {x=0,y=0,z=0} end)
 local res={e1=e1,s2=s2,maxIn=0,minIn=math.huge}
 local ok,err=pcall(function()
  local e,f=F.scene('C',4); e.g.offsetSign=-1; e.g.sideSign=-1; E.changed(e)
  for i=1,4 do f.cars[i].sideDot=-1 end
  local s=e.states[2]; s.offset=o.off0 or 0.5
  local z=0; local stop=o.stop or R2 and s2+20 or e1+50
  while z<stop do
   local kmh=type(o.kmh)=='function' and o.kmh(z) or o.kmh
   z=z+kmh/3.6/60
   s.state='OVT_IN'; s.reason='pass'; s.target=3; s.targetSide=1; s.base=0; s.passStartAt=e.time; s.passMinGap=12; s.passGap0=12; s.passName='Cible'
   s.abortSlow=0; s.passStall=0; s.passAlongside=false; s.passProgRef=12; s.passProgTime=0; s.lastPassTarget=3; s.restUntil=0
   local n=e.delta.bins
   for b=1,n do local c=(b-0.5)/n*L; s.pace[b]=(o.paceAt and o.paceAt(c) or (c>=S1 and c<e1) and o.corner or (R2 and c>=s2-25 and c<s2+200) and o.slow or o.straight)/3.6 end
   F.place(f,1,-5000,100); F.place(f,2,z,kmh); F.place(f,3,z+14,kmh); F.place(f,4,5000,100)
   s.nextPerception=0
   F.tick(e,f,1/60)
   local on=s.passCornerOn==true
   if on and not res.litAt then res.litAt=z end
   if res.litAt and not on and not res.offAt then res.offAt=z end
   if not res.atTurn and z>=S1 then res.atTurn=math.abs(s.offset) end
   if not res.atExit and z>=e1 then res.atExit=math.abs(s.offset) end
   if R2 and not res.atSlow and z>=s2 then res.atSlow=math.abs(s.offset) end
   if z>=S1+R1*0.15 and z<e1 then res.maxIn=math.max(res.maxIn,math.abs(s.offset)) end
   if z>=S1 and z<e1 then res.minIn=math.min(res.minIn,math.abs(s.offset)) end
  end
 end)
 ac.trackProgressToWorldCoordinateTo=savedTo; rawset(_G,'vec3',savedVec)
 assert(ok,err)
 return res
end
tests.LOCK_PASS_CORNER_HELD_TO_EXIT_WIRE_210=function()
 assert(K.passCornerLook==200 and K.passCornerTime==3 and K.passCornerAfter==1.5 and K.centerEpsilon==0.03 and K.passCornerStartRad==0.05)
 -- Scène du constat du tour 3 : 200 km/h, courbe de 200 m de rayon (de 100 à 280 m), épingle 90 m plus loin. Tour 6 :
 -- la règle tient tant que la voiture tourne ; elle s'éteint à la sortie (voiture de nouveau en ligne droite, épingle
 -- jugée pas rapide), avec le maintien : décalage nul à la sortie de la courbe ; le dépassement ne reprend donc qu'au
 -- bout du maintien, à l'entrée de l'épingle (changement voulu : avant, il avait repris avant elle). Sans l'épingle
 -- (témoin) : pareil à la sortie.
 local r=drive({S1=100,R1=200,A1=0.9,G=90,R2=30,kmh=200,straight=250,corner=200,slow=80})
 assert(r.litAt and r.offAt and r.offAt>r.e1-30 and r.offAt<r.s2,'hairpin 90 m after the fast corner: rule on to the exit of the corner, off before the hairpin ('..tostring(r.offAt)..')')
 assert(r.atExit<0.02 and r.maxIn<0.02,'hairpin 90 m after the fast corner: pass held back until the exit of the corner (offset '..r.atExit..' at the exit)')
 r=drive({S1=100,R1=200,A1=0.9,kmh=200,straight=250,corner=200})
 assert(r.litAt and r.atExit<0.02 and r.maxIn<0.02,'control, no hairpin: held back until the exit ('..r.atExit..')')
 -- Courbes de 300 à 600 m de rayon à 290 km/h, dépassement déployé (0,8) : la sonde portée à vitesse x
 -- K.passCornerTime + K.passCornerLook m, et la fenêtre comptée jusqu'au braquage lui-même (tour 5 : quatrième valeur
 -- de Snapshot.turnInfo, pas le point des 0,2 rad, 0,2 x rayon plus loin), allument la règle 2,5 s avant le braquage :
 -- la voiture est revenue sur sa ligne avant le braquage et rien n'est redéployé avant la sortie.
 for _,radius in ipairs({300,400,500,600}) do
  r=drive({S1=500,R1=radius,A1=1.0,kmh=290,straight=300,corner=280,off0=0.8})
  local lead=(500-(r.litAt or 500))/(290/3.6)
  assert(r.litAt and lead>=2.3,radius..' m radius at 290 km/h: rule on '..string.format('%.1f',lead)..' s before the turn-in')
  assert(r.atTurn<K.centerEpsilon,radius..' m radius at 290 km/h: back on its line before the turn-in (offset '..r.atTurn..')')
  assert(r.atExit<0.02 and r.maxIn<0.02,radius..' m radius at 290 km/h: nothing redeployed in the corner ('..r.maxIn..', '..r.atExit..' at the exit)')
 end
 -- Longue courbe de 400 m de rayon (600 m d'arc) : la règle tient tant qu'un bout de virage reste visible : jamais
 -- éteinte bien avant la sortie, aucun redéploiement dans la courbe.
 r=drive({S1=500,R1=400,A1=1.5,kmh=290,straight=300,corner=280,off0=0.8})
 assert(r.litAt and r.offAt and r.offAt>r.e1-100,'long 400 m radius corner: rule on until the last 100 m ('..tostring(r.offAt)..' for an exit at '..r.e1..')')
 assert(r.atExit<0.02 and r.maxIn<0.02,'long 400 m radius corner: nothing redeployed before the exit ('..r.maxIn..')')
end

-- Route imitée pour la vraie lecture Snapshot.turnInfo (scènes du relecteur des tours 5 et 6) : o.segs : tronçons
-- {len=m, R=rayon signé (nil : ligne droite)} ; o.pace(d) : allure apprise (km/h) à d m ; o.kmh(d) : vitesse de la
-- voiture (défaut : l'allure apprise) ; de o.from à o.to m ; o.off0 : décalage de départ ; o.noPass(d) : la voiture
-- n'est pas en dépassement à cet endroit (conduite libre ; au retour, états de la courbe remis à zéro comme le fait le
-- moteur au départ d'un dépassement). Rend les relevés image par image et des lectures : off(d) décalage à d m,
-- low(a,b) et high(a,b) plus petit et plus grand décalage de a à b m, lit(a,b) premier endroit où la règle est allumée
-- de a à b m (nil : jamais).
local function road(o)
 local L=10000
 local xs,zs={},{}
 do
  local x,z,h=0,0,0; local si,segEnd=1,o.segs[1].len
  for m=0,L do
   xs[m]=x; zs[m]=z
   while o.segs[si] and m>=segEnd do si=si+1; if o.segs[si] then segEnd=segEnd+o.segs[si].len end end
   local sg=o.segs[si]
   if sg and sg.R then h=h+1/sg.R end
   x=x+math.sin(h); z=z+math.cos(h)
  end
 end
 local savedTo,savedVec=ac.trackProgressToWorldCoordinateTo,rawget(_G,'vec3')
 ac.trackProgressToWorldCoordinateTo=function(p,r) local dd=(p%1)*L; local m=math.floor(dd); local fr=dd-m; local m2=math.min(L,m+1); r.x=xs[m]+(xs[m2]-xs[m])*fr; r.y=0; r.z=zs[m]+(zs[m2]-zs[m])*fr end
 rawset(_G,'vec3',function() return {x=0,y=0,z=0} end)
 local rows={}
 local ok,err=pcall(function()
  local e,f=F.scene('C',4); e.g.offsetSign=-1; e.g.sideSign=-1; E.changed(e)
  for i=1,4 do f.cars[i].sideDot=-1 end
  local s=e.states[2]; s.offset=o.off0 or 0.5
  local n=e.delta.bins
  local d=o.from; local was=false
  while d<o.to do
   local kmh=(o.kmh or o.pace)(d)
   if o.noPass and o.noPass(d) then s.state='DRIVE'; s.target=0; s.restUntil=e.time+5; was=true
   else
    if was then was=false; s.passCornerOn=false; s.passCornerNew=false; s.passCornerSpot=nil; s.passCornerFast=nil end
    s.state='OVT_IN'; s.reason='pass'; s.target=3; s.targetSide=1; s.base=0; s.passStartAt=e.time; s.passMinGap=12; s.passGap0=12; s.passName='Cible'
    s.abortSlow=0; s.passStall=0; s.passAlongside=false; s.passProgRef=12; s.passProgTime=0; s.lastPassTarget=3; s.restUntil=0
   end
   for b=1,n do s.pace[b]=o.pace((b-0.5)/n*L)/3.6 end
   F.place(f,1,-5000,100); F.place(f,2,d,kmh); F.place(f,3,d+14,kmh); F.place(f,4,d+4000,100)
   for i=1,4 do f.cars[i].lap=3 end
   s.nextPerception=0
   F.tick(e,f,1/60)
   rows[#rows+1]={d=d,off=math.abs(s.offset),on=s.passCornerOn==true}
   d=d+kmh/3.6/60
  end
 end)
 ac.trackProgressToWorldCoordinateTo=savedTo; rawset(_G,'vec3',savedVec)
 assert(ok,err)
 local r={rows=rows}
 function r.off(d) for _,q in ipairs(rows) do if q.d>=d then return q.off end end return rows[#rows].off end
 function r.low(a,b) local v=math.huge; for _,q in ipairs(rows) do if q.d>=a and q.d<b and q.off<v then v=q.off end end return v end
 function r.high(a,b) local v=0; for _,q in ipairs(rows) do if q.d>=a and q.d<b and q.off>v then v=q.off end end return v end
 function r.lit(a,b) for _,q in ipairs(rows) do if q.d>=a and q.d<b and q.on then return q.d end end return nil end
 function r.unlit(a,b) for _,q in ipairs(rows) do if q.d>=a and q.d<b and not q.on then return q.d end end return nil end
 return r
end

-- 5 i. Tour 5 de la relecture, avec la vraie lecture Snapshot.turnInfo et une voiture qui avance (dépassement déployé
-- à 0,8). (1) Ligne droite à 300 km/h, freinage sur 150 m, virage de 200 m de rayon appris à 190 km/h : pas une courbe
-- rapide (0,63 de l'allure d'approche) ; le verdict « pas rapide » est gardé tant qu'un virage reste visible
-- (s.passCornerNo) : la règle ne s'allume ni à l'approche ni dans le virage (la fenêtre d'approche glissait hors de la
-- zone de freinage, la règle s'allumait 50 m après le braquage et ramenait la voiture au milieu du virage).
-- (2) Petite courbe à fond de 0,25 rad (600 m de rayon) puis épingle du même côté 200 m plus loin : le changement de cap
-- n'est compté que sur K.duelTurnAhead m après le point des 0,2 rad : la petite courbe reste sous
-- K.passCornerTurnMin, la règle ne s'allume pas pour elle.
tests.LOCK_PASS_CORNER_NOT_FAST_WIRE_210=function()
 assert(K.passCornerPaceShare==0.7 and K.passCornerTurnMin==0.35 and K.duelTurnAhead==200 and K.duelTurnMin==0.2)
 local function braking(z) if z<350 then return 300 end if z<500 then return 300-(z-350)/150*110 end return 190 end
 local r=drive({S1=500,R1=200,A1=1.0,kmh=braking,paceAt=braking,off0=0.8})
 assert(r.litAt==nil,'corner learnt at 190 km/h after a straight at 300: the rule never goes on, on the approach or in the corner ('..tostring(r.litAt)..' m)')
 assert(r.minIn>0.75 and r.atExit>0.75,'and the pass is never pulled back in the middle of the corner (offset '..r.minIn..')')
 r=drive({S1=500,R1=600,A1=0.25,G=200,R2=30,kmh=290,straight=300,corner=290,slow=80,off0=0.8})
 assert(r.litAt==nil and r.atTurn>0.75 and r.minIn>0.75,'flat-out 0.25 rad bend, hairpin 200 m further: not one corner of 0.35 rad, the rule stays off ('..tostring(r.litAt)..' m, offset '..r.minIn..')')
end

-- 5 j. Tour 6 (une seule règle), scènes du relecteur avec la vraie lecture Snapshot.turnInfo (route imitée, dépassement
-- déployé à 0,8) : ce que le code tient.
tests.LOCK_PASS_CORNER_ROAD_WIRE_210=function()
 assert(K.passCornerTurning==0.03 and K.passCornerSame==50 and K.centerEpsilon==0.03)
 -- Virage limite : freinage de 300 à V km/h sur 150 m, virage de 250 m de rayon sur 1,2 rad à V (part de l'allure
 -- d'approche autour de 0,7) : jugé une fois, avant le freinage : jamais allumée (décalage gardé du début à la fin du
 -- virage), ou allumée avant le freinage (voiture sur sa ligne au braquage) ; dans les deux cas, aucun mouvement
 -- latéral dans le virage.
 local kept,pulled=0,0
 for V=198,218,2 do
  local e1=1000+250*1.2
  local function pace(d) if d<850 then return 300 elseif d<1000 then return 300-(d-850)/150*(300-V) elseif d<e1 then return V else return V+math.min(80,(d-e1)*0.2) end end
  local r=road({segs={{len=1000},{len=250*1.2,R=250},{len=5000}},pace=pace,from=400,to=e1+100,off0=0.8})
  local lit=r.lit(400,e1)
  assert(r.high(1000,e1)-r.low(1000,e1)<0.02,V..' km/h: no lateral move inside the corner ('..r.low(1000,e1)..' to '..r.high(1000,e1)..')')
  if lit then pulled=pulled+1; assert(lit<850 and r.off(1000)<K.centerEpsilon,V..' km/h: switched on before the braking zone, on its line at the turn-in ('..lit..' m, '..r.off(1000)..')')
  else kept=kept+1; assert(r.low(400,e1)>0.75,V..' km/h: never on, pass kept ('..r.low(400,e1)..')') end
 end
 assert(kept>=2 and pulled>=2,'scene: both verdicts met across the borderline ('..kept..' kept, '..pulled..' pulled back)')
 -- Virage lent (230 m de rayon à 200 km/h après un freinage : pas rapide) puis courbe rapide (350 m de rayon à
 -- 235 km/h) 120 m plus loin, du même côté ou de l'autre : jamais allumée pour le virage lent ; allumée dans la ligne
 -- droite qui suit ; voiture sur sa ligne au braquage de la courbe rapide, rien dans la courbe.
 for _,opposite in ipairs({false,true}) do
  local a0=1000; local a1=a0+230*0.8; local c0=a1+120; local c1=c0+350
  local function pace(d) if d<850 then return 300 elseif d<a0 then return 300-(d-850)/150*100 elseif d<a1 then return 200 elseif d<c0 then return 200+(d-a1)/120*35 elseif d<c1 then return 235 else return 250 end end
  local r=road({segs={{len=a0},{len=230*0.8,R=230},{len=120},{len=350,R=opposite and -350 or 350},{len=4000}},pace=pace,from=500,to=c1+100,off0=0.8})
  assert(r.lit(500,a1-20)==nil and r.low(500,a1-20)>0.75,'slow corner then fast one 120 m further: never on for the slow corner')
  assert(r.lit(a1-20,c0)~=nil,'slow corner then fast one 120 m further: on in the straight between them')
  assert(r.off(c0)<K.centerEpsilon and r.high(c0,c1)<K.centerEpsilon,'slow corner then fast one 120 m further: on its line at the turn-in of the fast corner ('..r.off(c0)..')')
 end
 -- Dépassement fini devant une épingle (90 km/h), conduite libre, puis dépassement qui commence 150 m avant une courbe
 -- rapide (400 m de rayon à 290 km/h) : rien de l'épingle ne reste : jugée, allumée, voiture sur sa ligne au braquage.
 do
  local h0=1000; local h1=h0+40*1.6; local c0=2100; local c1=c0+280
  local function pace(d) if d<880 then return 280 elseif d<h0 then return 280-(d-880)/120*190 elseif d<h1 then return 90 elseif d<c0 then return math.min(290,90+(d-h1)*0.35) else return 290 end end
  local r=road({segs={{len=h0},{len=40*1.6,R=-40},{len=c0-h1},{len=280,R=400},{len=4000}},pace=pace,kmh=function(d) return math.max(90,pace(d)) end,from=700,to=c1+100,noPass=function(d) return d>=h0-10 and d<c0-150 end,off0=0.8})
  assert(r.lit(700,h0)==nil,'hairpin: never on before it')
  assert(r.lit(c0-150,c0)~=nil and r.off(c0)<K.centerEpsilon and r.high(c0,c1)<K.centerEpsilon,'pass started 150 m before a fast corner: on at once, on its line at the turn-in ('..r.off(c0)..')')
 end
 -- Allumage seulement en ligne droite : courbe jugée rapide abordée sous K.passCornerKmh (170 km/h), la voiture
 -- repasse 180 km/h une fois dedans : la règle ne s'allume pas dans la courbe, le décalage n'y bouge pas.
 do
  local e1=1000+300*0.9
  local r=road({segs={{len=1000},{len=300*0.9,R=300},{len=4000}},pace=function() return 250 end,kmh=function(d) return d<1040 and 170 or 200 end,from=600,to=e1,off0=0.8})
  assert(r.lit(600,e1)==nil and r.low(600,e1)>0.75,'fast corner entered under K.passCornerKmh: never switched on inside it ('..tostring(r.lit(600,e1))..')')
 end
 -- Pareil dans une courbe plus douce (500 m de rayon : changement de cap par segment sous K.passCornerTurningOpp, mais du
 -- même côté que le virage visible : la voiture y tourne).
 do
  local e1=1000+500*0.9
  local r=road({segs={{len=1000},{len=500*0.9,R=500},{len=4000}},pace=function() return 250 end,kmh=function(d) return d<1040 and 170 or 200 end,from=600,to=e1,off0=0.8})
  assert(r.lit(600,e1)==nil and r.low(600,e1)>0.75,'gentler fast corner entered under K.passCornerKmh: never switched on inside it ('..tostring(r.lit(600,e1))..')')
 end
end

-- 5 k. Tour 7 de la relecture : allumage seulement si le point des 0,2 rad appartient au virage jugé (à moins de
-- K.passCornerOneSpan m de son repère). Petite courbe à fond de grand rayon (1000 m, 0,22 rad, 300 km/h : sous
-- K.passCornerTurning, la voiture y est tenue pour « en ligne droite ») puis épingle du même côté 250 m plus loin : la
-- règle ne s'allume pas (au tour 6 : allumée une lecture dans la courbe, voiture ramenée de 0,79 à 0,13 puis redéployée).
tests.LOCK_PASS_CORNER_WIDE_BEND_WIRE_210=function()
 assert(K.passCornerOneSpan==190)
 local endK=1000+1000*0.22; local slow=endK+250
 local function pace(d) if d<slow-110 then return 300 elseif d<slow then return 300-(d-(slow-110))/110*210 elseif d<slow+56 then return 90 else return 200 end end
 local r=road({segs={{len=1000},{len=220,R=1000},{len=250},{len=56,R=40},{len=3000}},pace=pace,kmh=function(d) return math.max(100,pace(d)) end,from=500,to=slow,off0=0.8})
 assert(r.lit(500,slow)==nil and r.low(500,slow)>0.75,'flat-out 0.22 rad bend of 1000 m radius, hairpin 250 m further: the rule stays off, the pass is not pulled back in the bend (on at '..tostring(r.lit(500,slow))..' m, offset down to '..r.low(500,slow)..')')
end

-- 5 l. Tour 7 : courbe douce de l'autre côté avant la courbe rapide (400 m de rayon à 290 km/h). Dans la courbe douce
-- (bend de signe contraire au virage visible, sous K.passCornerTurningOpp), la voiture compte comme en ligne droite et
-- le virage suivant est repéré par son point des 0,2 rad : jugé et allumé sans attendre la ligne droite. À 80 m et
-- plus : voiture sur sa ligne au braquage ; plus près : bornes du comportement mesuré (limite acceptée).
tests.LOCK_PASS_CORNER_OPPOSITE_BEND_WIRE_210=function()
 assert(K.passCornerTurningOpp==0.06 and K.centerEpsilon==0.03)
 -- {rayon de la courbe douce, angle, {écart (m) -> décalage permis au braquage}} ; mesuré : 600 m : 0,17 à 0 m, nul dès
 -- 40 m ; 500 m : 0,29 à 0 m, 0,07 à 40 m, nul dès 80 m.
 for _,c in ipairs({{600,0.25,{[0]=0.23,[40]=K.centerEpsilon,[80]=K.centerEpsilon,[140]=K.centerEpsilon}},{500,0.30,{[0]=0.35,[40]=0.12,[80]=K.centerEpsilon,[140]=K.centerEpsilon}}}) do
  for _,G in ipairs({0,40,80,140}) do
   local k0=1000; local k1=k0+c[1]*c[2]; local c0=k1+G; local c1=c0+400*0.7
   local r=road({segs={{len=k0},{len=k1-k0,R=-c[1]},{len=G},{len=c1-c0,R=400},{len=4000}},pace=function() return 290 end,from=400,to=c1+50,off0=0.8})
   local tag='bend of '..c[1]..' m radius, fast corner '..G..' m further: '
   assert(r.lit(400,c0)~=nil,tag..'rule on before the turn-in')
   assert(r.off(c0)<c[3][G],tag..'offset '..r.off(c0)..' at the turn-in (bound '..c[3][G]..')')
   assert(r.high(c0+60,c1)<K.centerEpsilon and r.off(c1)<K.centerEpsilon,tag..'nothing left past the first 0.15 rad, nothing redeployed before the exit ('..r.high(c0+60,c1)..')')
  end
 end
 -- Dans l'autre sens (courbe douce à droite, courbe rapide à gauche) : pareil (le signe de la courbe en cours compte).
 local r=road({segs={{len=1000},{len=150,R=600},{len=80},{len=280,R=-400},{len=4000}},pace=function() return 290 end,from=400,to=1560,off0=0.8})
 assert(r.lit(400,1150)~=nil and r.off(1230)<K.centerEpsilon and r.high(1230,1510)<K.centerEpsilon,'mirrored: rule on inside the gentle bend, car on its line at the turn-in ('..r.off(1230)..')')
end

-- 5 m. Tour 7 : courbe rapide (400 m de rayon à 270 km/h, de 1000 à 1280 m) suivie d'un virage lent (freinage sur ses
-- 110 derniers mètres). Même côté, de 40 à 150 m : la règle s'éteint quand la voiture se remet droite (7 à 18 m avant la
-- sortie), maintien court : décalage nul à la sortie de la courbe, dépassement repris dans les 40 m qui suivent (il ne
-- couvre plus la zone de freinage : à l'épingle le dépassement est redéployé). Côté opposé : nul à la sortie à partir
-- de 80 m ; plus près, borne du comportement mesuré (0,13 à 20 m, 0,05 à 40 m, 0,03 à 60 m : limite acceptée).
tests.LOCK_PASS_CORNER_BRAKING_AFTER_WIRE_210=function()
 assert(K.passCornerAfterNext==0.4)
 local e1=1000+400*0.7
 local function run(G,opposite)
  local slow=e1+G
  local function pace(d) if d<1000 then return 300 elseif d<slow-110 then return 270 elseif d<slow then return 270-(d-(slow-110))/110*180 elseif d<slow+56 then return 90 else return 200 end end
  local r=road({segs={{len=1000},{len=280,R=400},{len=G},{len=56,R=opposite and -40 or 40},{len=3000}},pace=pace,kmh=function(d) return math.max(100,pace(d)) end,from=600,to=slow+10,off0=0.8})
  local back; for _,q in ipairs(r.rows) do if q.d>=e1-60 and q.off>K.centerEpsilon then back=q.d; break end end
  return r,slow,back
 end
 for _,G in ipairs({40,60,80,110,150}) do
  local r,slow,back=run(G,false)
  local tag='slow corner '..G..' m after the fast one, same side: '
  assert(r.lit(600,1000)~=nil and r.off(1000)<K.centerEpsilon,tag..'scene: rule on, car on its line at the turn-in')
  assert(r.high(1060,e1)<0.02 and r.off(e1)<0.02,tag..'nothing redeployed before the exit of the fast corner ('..r.off(e1)..')')
  assert(back and back>=e1 and back<=e1+40,tag..'pass resumed within 40 m of the exit ('..tostring(back)..' m for an exit at '..e1..')')
  assert(r.lit(slow-5,slow+10)==nil and r.off(slow)>0.5,tag..'rule off and pass redeployed at the hairpin ('..r.off(slow)..')')
 end
 -- Courbe rapide plus douce (500 m de rayon à 280 km/h : changement de cap par segment sous K.passCornerTurningOpp, mais
 -- du même côté que le virage visible) : la voiture y tourne, rien n'y est rejugé : nul jusqu'à la sortie.
 for _,G in ipairs({60,110}) do
  local e5=1000+500*0.7; local slow=e5+G
  local function pace(d) if d<1000 then return 300 elseif d<slow-110 then return 280 elseif d<slow then return 280-(d-(slow-110))/110*190 elseif d<slow+56 then return 90 else return 200 end end
  local r=road({segs={{len=1000},{len=350,R=500},{len=G},{len=56,R=40},{len=3000}},pace=pace,kmh=function(d) return math.max(100,pace(d)) end,from=600,to=slow+10,off0=0.8})
  assert(r.off(1000)<K.centerEpsilon and r.high(1075,e5)<0.02 and r.off(e5)<0.02,'500 m radius, slow corner '..G..' m after, same side: nothing redeployed before the exit ('..r.high(1075,e5)..', '..r.off(e5)..' at the exit)')
  assert(r.off(slow)>0.5,'500 m radius, slow corner '..G..' m after: pass redeployed at the hairpin ('..r.off(slow)..')')
 end
 for G,bound in pairs({[20]=0.17,[40]=0.08,[60]=0.06,[80]=0.02,[110]=0.02,[150]=0.02}) do
  local r,slow=run(G,true)
  assert(r.off(e1)<bound and r.high(1060,e1)<bound,'slow corner '..G..' m after the fast one, opposite side: offset '..r.off(e1)..' at the exit of the fast corner (bound '..bound..')')
  assert(r.lit(slow-5,slow+10)==nil,'slow corner '..G..' m after the fast one, opposite side: rule off at the hairpin')
 end
end

-- 5 n. Tour 8 de la relecture. (1) Courbe rapide plus douce (500 et 600 m de rayon à 290 km/h) suivie d'un virage lent
-- de l'autre côté, 150 et 250 m plus loin : l'extinction « autre virage jugé pas rapide » exige la vraie ligne droite
-- (l'exception de la courbe douce de l'autre côté ne sert qu'au jugement et à l'allumage) : règle tenue jusqu'à la
-- sortie (avant : rendue jusqu'à 120 m avant la sortie, 0,26 à 0,38 de décalage à la sortie).
tests.LOCK_PASS_CORNER_OPPOSITE_SLOW_AFTER_WIRE_210=function()
 assert(K.passCornerTurning==0.03 and K.passCornerTurningOpp==0.06)
 for _,R in ipairs({500,600}) do for _,G in ipairs({150,250}) do
  local e1=1000+R*0.7; local slow=e1+G
  local function pace(d) if d<1000 then return 300 elseif d<slow-110 then return 290 elseif d<slow then return 290-(d-(slow-110))/110*200 elseif d<slow+56 then return 90 else return 200 end end
  local r=road({segs={{len=1000},{len=R*0.7,R=R},{len=G},{len=56,R=-40},{len=3000}},pace=pace,kmh=function(d) return math.max(100,pace(d)) end,from=600,to=slow+10,off0=0.8})
  local tag=R..' m radius at 290 km/h, slow corner '..G..' m after on the other side: '
  local lit=r.lit(600,1000)
  assert(lit and r.off(1000)<K.centerEpsilon,tag..'scene: rule on, car on its line at the turn-in')
  local out=r.unlit(lit,slow)
  assert(out and out>e1-50,tag..'rule held to the exit of the fast corner (off at '..tostring(out)..' m for an exit at '..e1..')')
  assert(r.off(e1)<=0.05 and r.high(1075,e1)<=0.05,tag..'offset '..r.off(e1)..' at the exit')
  assert(r.off(slow)>0.5,tag..'pass redeployed at the hairpin ('..r.off(slow)..')')
 end end
end
-- (2) Virage limite (freinage de 150 m de 300 à V km/h, 250 m de rayon) abordé après une dérive de 0,06 rad vers
-- l'extérieur sur 90 m, finie 150 m avant le braquage : le virage est gardé avec ses deux points (braquage et point des
-- 0,2 rad) : le passage de la courbe douce à la ligne droite ne le fait pas rejuger : jugé une fois, jamais d'allumage
-- suivi d'une extinction devant le virage, aucun mouvement latéral dans le virage.
tests.LOCK_PASS_CORNER_DRIFT_BORDER_WIRE_210=function()
 assert(K.passCornerSame==50)
 local kept,pulled=0,0
 local e1=1000+250*1.2
 for V=200,208,2 do
  local function pace(d) if d<850 then return 300 elseif d<1000 then return 300-(d-850)/150*(300-V) elseif d<e1 then return V else return V+math.min(80,(d-e1)*0.2) end end
  local r=road({segs={{len=760},{len=90,R=-1500},{len=150},{len=250*1.2,R=250},{len=5000}},pace=pace,from=300,to=e1+50,off0=0.8})
  local lit=r.lit(300,e1)
  assert(r.high(1000,e1)-r.low(1000,e1)<0.02,V..' km/h: no lateral move inside the corner ('..r.low(1000,e1)..' to '..r.high(1000,e1)..')')
  if lit then
   pulled=pulled+1
   local out=r.unlit(lit,e1)
   assert(lit<850 and (out==nil or out>e1-100),V..' km/h: switched on before the braking zone, never off before the corner ('..lit..', '..tostring(out)..')')
   assert(r.off(1000)<K.centerEpsilon,V..' km/h: on its line at the turn-in ('..r.off(1000)..')')
  else kept=kept+1; assert(r.low(300,e1)>0.75,V..' km/h: never on, pass kept ('..r.low(300,e1)..')') end
 end
 assert(kept>=1 and pulled>=1,'scene: both verdicts met across the borderline ('..kept..' kept, '..pulled..' pulled back)')
end

-- (3) Petite courbe à fond (0,25 rad, 600 m de rayon, 300 km/h) puis épingle de l'autre côté 120 ou 200 m plus loin :
-- dans la petite courbe (courbe douce de l'autre côté), seul le point des 0,2 rad dit si le virage visible est le même :
-- l'épingle est jugée pour elle-même (pas rapide) : jamais allumée, dépassement gardé partout (avant : le verdict de la
-- petite courbe restait collé à l'épingle, règle allumée 28 m dans la petite courbe, voiture ramenée à 0,14).
tests.LOCK_PASS_CORNER_BEND_THEN_OPPOSITE_HAIRPIN_WIRE_210=function()
 for _,G in ipairs({120,200}) do
  local endK=1000+600*0.25; local slow=endK+G
  local function pace(d) if d<slow-110 then return 300 elseif d<slow then return 300-(d-(slow-110))/110*210 elseif d<slow+56 then return 90 else return 200 end end
  local r=road({segs={{len=1000},{len=150,R=600},{len=G},{len=56,R=-40},{len=3000}},pace=pace,kmh=function(d) return math.max(100,pace(d)) end,from=500,to=slow,off0=0.8})
  assert(r.lit(500,slow)==nil and r.low(500,slow)>0.78,'flat-out 0.25 rad bend, hairpin the other way '..G..' m further: never on, pass kept everywhere (on at '..tostring(r.lit(500,slow))..' m, offset down to '..r.low(500,slow)..')')
 end
end

-- LIMITES acceptées par le pilote (tour 7) : ces deux tests bornent le comportement mesuré, pour qu'une régression se
-- voie ; ce ne sont pas des propriétés voulues.
-- Limite 1 : virage lent collé du même côté, 30 m après la courbe rapide : il n'y a jamais 50 m de ligne droite devant
-- la voiture entre les deux, l'épingle n'est jamais jugée : la règle reste allumée dans l'épingle (mesuré : éteinte 29 m
-- après son entrée à 200 km/h, 37 m à 180 km/h ; l'épingle fait 45 m) ; rien n'est redéployé dans la courbe rapide.
tests.LIMIT_PASS_CORNER_GLUED_SLOW_210=function()
 for _,v in ipairs({200,180}) do
  local r=drive({S1=300,R1=200,A1=0.9,G=30,R2=30,kmh=v,straight=v+50,corner=v,slow=80,stop=700})
  assert(r.litAt and r.atExit<0.02 and r.maxIn<0.02,v..' km/h: rule on, nothing redeployed in the fast corner ('..tostring(r.atExit)..')')
  assert(r.offAt and r.offAt<=r.s2+45,v..' km/h: rule off before the end of the hairpin ('..tostring(r.offAt)..' m for a hairpin from '..r.s2..' to '..(r.s2+45)..')')
 end
end
-- Limite 2 : virage lent (230 m de rayon à 200 km/h après un freinage) puis courbe rapide (350 m de rayon à 235 km/h)
-- à moins de 120 m : la courbe rapide est jugée trop tard (il faut 50 m de ligne droite devant la voiture, ou une
-- courbe de l'autre côté assez douce) : décalage au braquage mesuré 0,12 à 90 m, 0,34 à 60 m, 0,56 à 30 m (0,21 encore
-- après 0,15 rad), nul ensuite ; à 0 m du même côté : jamais allumée, dépassement gardé dans toute la courbe, sans
-- mouvement latéral ; à 0 m de l'autre côté : 0,66 au braquage, 0,32 après 0,15 rad, nul à mi-courbe.
tests.LIMIT_PASS_CORNER_SLOW_THEN_FAST_210=function()
 local function run(G,opposite)
  local a0=1000; local a1=a0+230*0.8; local c0=a1+G; local c1=c0+350
  local function pace(d) if d<850 then return 300 elseif d<a0 then return 300-(d-850)/150*100 elseif d<a1 then return 200 elseif d<c0 then return 200+(d-a1)/math.max(1,G)*35 elseif d<c1 then return 235 else return 250 end end
  return road({segs={{len=a0},{len=230*0.8,R=230},{len=G},{len=350,R=opposite and -350 or 350},{len=4000}},pace=pace,from=500,to=c1+50,off0=0.8}),a1,c0,c1
 end
 for _,opposite in ipairs({false,true}) do
  -- {écart, borne au braquage, borne après 0,15 rad}
  for _,c in ipairs({{90,0.18,K.centerEpsilon},{60,0.40,K.centerEpsilon},{30,0.62,0.26}}) do
   local r,a1,c0,c1=run(c[1],opposite)
   local tag='slow corner then fast one '..c[1]..' m further ('..(opposite and 'opposite' or 'same')..' side): '
   assert(r.lit(500,a1-20)==nil,tag..'never on for the slow corner')
   assert(r.off(c0)<c[2] and r.high(c0+52,c1)<c[3],tag..'offset '..r.off(c0)..' at the turn-in (bound '..c[2]..'), '..r.high(c0+52,c1)..' past 0.15 rad (bound '..c[3]..')')
   assert(r.high(c0+175,c1)<K.centerEpsilon and r.off(c1)<K.centerEpsilon,tag..'on its line from mid-corner to the exit')
  end
 end
 local r,a1,c0,c1=run(0,false)
 assert(r.lit(500,c1)==nil and r.high(c0,c1)-r.low(c0,c1)<0.02,'fast corner right after the slow one, same side: never on, no lateral move in the fast corner ('..r.low(c0,c1)..' to '..r.high(c0,c1)..')')
 r,a1,c0,c1=run(0,true)
 assert(r.lit(500,a1-40)==nil and r.off(c0)<0.72 and r.high(c0+52,c1)<0.37,'fast corner right after the slow one, opposite side: offset '..r.off(c0)..' at the turn-in, '..r.high(c0+52,c1)..' past 0.15 rad')
 assert(r.high(c0+175,c1)<K.centerEpsilon and r.off(c1)<K.centerEpsilon,'fast corner right after the slow one, opposite side: on its line from mid-corner to the exit')
end

-- 5 f. Verdict du virage effacé au départ de chaque dépassement : verdict « pas rapide » laissé pour ce virage par la
-- tentative d'avant (posé à la main), dépassement lancé par le moteur lui-même, allure inconnue : rejugé, règle allumée.
tests.LOCK_PASS_CORNER_START_WIRE_210=function()
 local ti=Snapshot.turnInfo
 Snapshot.turnInfo=bend
 local ok,err=pcall(function()
  local e,f=F.scene('J',4); local p=e.profiles.J
  p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.yieldEnabled=false
  E.changed(e); F.tick(e,f,0.2)
  local s=e.states[2]; s.persona.laneBias=0
  s.passCornerSpot=(1000+120)/f.length; s.passCornerSpotD=s.passCornerSpot; s.passCornerFast=false
  local started,on
  for k=1,300 do
   F.place(f,1,-5000,100); F.place(f,2,1000,230); F.place(f,3,1000+20+4.4,200,0.2); F.place(f,4,4000,100)
   s.nextPerception=0; F.tick(e,f,1/60)
   if not started and F.passing(s.state) then started=k end
   if started and s.passCornerOn and not on then on=k end
  end
  assert(started and s.target==3,'scene: pass started by the engine')
  assert(on and on-started<=K.passCornerPeriod*60+1,'verdict left by the attempt before forgotten at the start: judged again, rule on ('..tostring(on)..')')
 end)
 Snapshot.turnInfo=ti
 assert(ok,err)
end

-- 5 d. Nouvelle session (remise à zéro faite par le moteur, M.reset) : états de la 2.0.9.1 oubliés. Cession jouée par le
-- moteur sur une piste resserrée puis rouverte (côté noté, place tenue) ; courbe rapide, côté tenu par une décision
-- ou par un dépassement armé et cible qui a cédé posés à la main ; puis la session change : tout est effacé, et une nouvelle cession dans les 6 s ne garde plus l'ancien côté.
tests.LOCK_RESET_2091_WIRE_210=function()
 local e,f=F.scene('J',4); local p=e.profiles.J; p.personalLineJitter=0; p.yieldSide='auto'; p.lapseEnabled=false; E.changed(e); F.tick(e,f,0.2)
 local s=e.states[2]; s.persona.laneBias=0
 local a=f.cars[2]
 local function frames(n,w,z3,z4,stop)
  for k=1,n do
   F.place(f,1,-5000,100); F.place(f,2,1000,100); F.place(f,3,1000+z3,130,0.5); F.place(f,4,1000+z4,130,-0.5)
   a.leftWidth=w; a.rightWidth=w; s.nextPerception=0; F.tick(e,f,1/60)
   if stop and stop() then return k end
  end
  return nil
 end
 assert(frames(600,6,-45-4.4,-3000,function() return s.state=='YIELD_HOLD' end),'scene: yield')
 local side1=s.targetSide
 frames(60,1.5,-45-4.4,-3000); frames(20,6,-45-4.4,-3000)
 local held=side1*e.g.offsetSign>0 and s.wbHeldR or s.wbHeldL; local since=side1*e.g.offsetSign>0 and s.wbSinceR or s.wbSinceL
 assert(s.sideMemo==side1 and s.sideMemoUntil>e.time and held~=nil and since~=nil,'scene: side noted, bound held by the engine')
 s.passCornerOn=true; s.passCornerNew=true; s.passCornerOffAt=e.time; s.passYielded=true; s.passIgnoreSlow=true
 s.sideHeldAt=e.time; s.sideHeldArm=1; s.passCornerSpot=0.5; s.passCornerSpotD=0.51; s.passCornerFast=false -- tours 2, 4, 6 et 8 de la relecture
 f.session=f.session+1
 frames(1,6,400,-3000)
 assert(s.sideMemo==0 and s.sideMemoUntil==nil,'new session: kept side forgotten')
 assert(s.wbHeldR==nil and s.wbHeldL==nil and s.wbSinceR==nil and s.wbSinceL==nil and s.wbAtR==nil and s.wbAtL==nil,'new session: held bounds forgotten')
 assert(s.passCornerOn==false and s.passCornerNew==false and s.passCornerOffAt==nil,'new session: fast corner forgotten')
 assert(s.passCornerSpot==nil and s.passCornerSpotD==nil and s.passCornerFast==nil,'new session: corner in view and its verdict forgotten')
 assert(s.sideHeldAt==nil and s.sideHeldArm==nil,'new session: side held by a decision, or by an armed pass, forgotten')
 assert(s.passYielded==false and s.passIgnoreSlow==false,'new session: yielded target and faster target forgotten')
 -- Conséquence : le suiveur 4 arrive de l'autre côté dans les 6 s : choix libre, rien d'écrit.
 local t0=e.time
 assert(frames(360,6,400,-45-4.4,function() return F.yielding(s.state) end),'scene: yield in the new session')
 assert(e.time-t0<K.sideHoldTime and s.targetSide==-side1 and count(e,'cote tenu:')==0,'new session: the old side is not kept ('..side1..' then '..s.targetSide..')')
end

-- 6. Cône de l'aspiration, second usage : la poussée de l'app (cmd.towPush). Scène de LOCK_APP_TOW_208 : meneur IA 2 à
-- 250 km/h, suiveur IA 3 à gap m derrière, x m de côté, point de freinage connu 400 m devant. À 10 m (cône de 0,8 m) :
-- alignée ou à 0,7 m : poussée ; à 1 m de côté (sous K.towLat) : aucune, à aucune image ; à 25 m (cône de 1,1 m), 1 m de
-- côté : poussée.
local function towPush(gap,x)
 local e,f=F.scene('C',3); local p=e.profiles.C
 p.personalLineJitter=0; p.lapseEnabled=false; p.pressureEnabled=false; p.defenseEnabled=false; p.startDelay=0; p.startRelax=0
 p.towBreakEnabled=false; p.slipstreamEnabled=false
 E.changed(e)
 local saved=Snapshot.turnAhead; Snapshot.turnAhead=function() return 0 end
 local cmd=e.commands[3]; local last,any=0,false
 local ok,err=pcall(function()
  local z=3*f.length+1000
  local function put() F.place(f,1,z-5000,100); F.place(f,2,z,250); F.place(f,3,z-gap-4.4,250,x); f.cars[2].brake=0; f.cars[3].brake=0 end
  put(); F.tick(e,f,1/60)
  local m=e.aero; assert(m and m.bins>0,'aero map')
  local r=math.floor(400*m.bins/f.length+0.5)
  local bp=(f.cars[3].spline+400/f.length)%1
  for b=1,m.bins do m.seen[b]=K.towMapSeen; m.st[b]=1; m.run[b]=r end
  for _=1,40 do
   put(); local s=e.states[3]; s.state='DRIVE'; s.nextPerception=0; m.at=e.time
   local fl=e.fl; fl.known=nil; fl.blind=nil; fl.count=1; fl.points[1]=bp
   F.tick(e,f,1/60); last=cmd.towPush or 0; if last>0 then any=true end
  end
 end)
 Snapshot.turnAhead=saved
 assert(ok,err)
 return last,any
end
tests.LOCK_TOW_PUSH_CONE_WIRE_210=function()
 assert(K.towCone==true and K.towConeBase==0.6 and K.towConeSlope==0.02 and K.towLat==1.2 and K.towPushAccel==0.7 and K.towPushFull==20 and K.towPushRange==35)
 local last=towPush(10,0); assert(math.abs(last-K.towPushAccel)<1e-9,'10 m, aligned: full push ('..last..')')
 last=towPush(10,0.7); assert(math.abs(last-K.towPushAccel)<1e-9,'10 m, 0.7 m aside (cone of 0.8 m): full push ('..last..')')
 for _,x in ipairs({1.0,-1.0}) do
  local l,any=towPush(10,x); assert(l==0 and not any,'10 m, 1 m aside ('..x..'): out of the wake, never a push ('..l..')')
 end
 last=towPush(25,1.0); assert(last>0 and last<K.towPushAccel,'25 m, 1 m aside (cone of 1.1 m): push, lower with the gap ('..last..')')
 last=towPush(25,1.15); assert(last==0,'25 m, 1.15 m aside: out of the wake ('..last..')')
end

-- 7 a. Dépassement raté hors course, attente bornée à K.passIgnoreMaxStall s seulement après une cession de la cible :
-- remises à zéro de s.passIgnoreSlow (par paire) et de s.passYielded (par tentative). Tentatives de la scène de
-- LOCK_PASS_STALL_WAIT_2091 enchaînées dans le même moteur, l'attente de l'échec précédent laissée passer.
local function stallScene()
 local e,f=F.scene('J',4); local p=e.profiles.J; p.personalLineJitter=0; p.lapseEnabled=false; p.blueFlagEnabled=false; E.changed(e); F.tick(e,f,0.2)
 return e,f,e.states[2]
end
-- Tentative engagée 12 m derrière target à la même allure (elle lui cède, puis aucun terrain gagné) ; faster : la cible
-- repart 8 km/h plus vite. Rend la raison de la fin, l'attente posée et le compte des échecs.
local function stallFail(e,f,s,target,faster)
 local other=target==3 and 4 or 3
 local at=s.passIgnoreAt
 F.place(f,1,-5000,100); F.place(f,2,1000,100); F.place(f,target,1016.4,faster and 108 or 100); F.place(f,other,5000,100)
 s.state='OVT_IN'; s.reason='pass'; s.since=e.time; s.target=target; s.targetSide=1; s.passStartAt=e.time; s.passMinGap=12; s.passGap0=12; s.passName='Cible'
 s.abortSlow=0; s.passStall=0; s.passAlongside=false; s.passProgRef=12; s.passProgTime=0; s.lastPassTarget=target; s.nextPerception=0
 local t=0
 while t<30 do
  F.place(f,target,1016.4+(faster and t*8/3.6 or 0),faster and 108 or 100); s.nextPerception=0
  F.tick(e,f,1/60); t=t+1/60
  if s.passIgnoreAt~=at then return s.reason,s.passIgnoreUntil-e.time,s.passIgnoreCount end
 end
 return 'none',0,s.passIgnoreCount
end
local function stallRest(e,f,sec) for _=1,sec*60 do F.place(f,1,-5000,100); F.place(f,2,1000,100); F.place(f,3,4000,100); F.place(f,4,7000,100); F.tick(e,f,1/60) end end
tests.LOCK_PASS_STALL_FLAGS_WIRE_210=function()
 assert(K.passIgnore==45 and K.passIgnoreGrowth==4 and K.passIgnoreMaxStall==60 and K.passIgnoreStrict==2)
 local long=K.passIgnore*K.passIgnoreGrowth
 local function near(a,b) return math.abs(a-b)<1 end
 -- Témoin : deux échecs « sans progrès » de suite sur une cible qui cède : attente bornée.
 local e,f,s=stallScene()
 local why,hold,n=stallFail(e,f,s,3)
 assert(why=='abort_noprogress' and n==1 and near(hold,K.passIgnore) and s.passYielded==true,'scene: first failure after a yield ('..tostring(why)..', '..hold..' s)')
 stallRest(e,f,K.passIgnore+1)
 why,hold,n=stallFail(e,f,s,3)
 assert(why=='abort_noprogress' and n==2 and near(hold,K.passIgnoreMaxStall),'second failure on a car that yielded: at most 60 s ('..tostring(why)..', '..hold..' s)')
 -- Paire qui a déjà eu un échec « cible plus rapide » : attente de la 1.54, même après une cession.
 e,f,s=stallScene()
 why,hold,n=stallFail(e,f,s,3,true)
 assert(why=='abort_slow' and n==1,'scene: target faster ('..tostring(why)..')')
 stallRest(e,f,K.passIgnore+1)
 why,hold,n=stallFail(e,f,s,3)
 assert(why=='abort_noprogress' and n==2 and s.passYielded==true and near(hold,long),'pair with a target-faster failure: the 1.54 wait is kept ('..tostring(why)..', '..hold..' s)')
 -- Autre cible ensuite : le « cible plus rapide » de l'ancienne paire ne la suit pas.
 stallRest(e,f,long+1)
 why,hold,n=stallFail(e,f,s,4)
 assert(why=='abort_noprogress' and n==1 and near(hold,K.passIgnore),'scene: first failure on another car ('..tostring(why)..', '..hold..' s)')
 stallRest(e,f,K.passIgnore+1)
 why,hold,n=stallFail(e,f,s,4)
 assert(why=='abort_noprogress' and n==2 and near(hold,K.passIgnoreMaxStall),'new pair: the old target-faster failure is forgotten, at most 60 s ('..tostring(why)..', '..hold..' s)')
 -- Tentative suivante lancée par le moteur lui-même sur une cible qui ne cède plus (allure apprise : l'attaquant est plus
 -- lent ici, cession refusée) : la cession de la tentative d'avant ne compte plus : attente de la 1.54.
 e,f,s=stallScene()
 why,hold,n=stallFail(e,f,s,3)
 assert(why=='abort_noprogress' and n==1 and s.passYielded==true,'scene: first failure after a yield')
 stallRest(e,f,K.passIgnore+1)
 for b=1,e.delta.bins do e.states[2].pace[b]=90/3.6; e.states[3].pace[b]=110/3.6 end
 local started
 for k=1,600 do
  F.place(f,1,-5000,100); F.place(f,4,5000,100); F.place(f,2,1000,130); F.place(f,3,1000+20+4.4,100); s.nextPerception=0; F.tick(e,f,1/60)
  if F.passing(s.state) then started=k; break end
 end
 assert(started and s.target==3 and s.reason=='pass','scene: new attempt started by the engine')
 local fresh=s.passYielded==false
 local at=s.passIgnoreAt; local t=0
 while t<30 and s.passIgnoreAt==at do
  F.place(f,1,-5000,100); F.place(f,4,5000,100); F.place(f,2,1000,103); F.place(f,3,1016.4,100); s.nextPerception=0; F.tick(e,f,1/60); t=t+1/60
  assert(not F.yielding(e.states[3].state),'scene: the target never yields this time')
 end
 assert(s.reason=='abort_noprogress' and s.passIgnoreCount==2 and near(s.passIgnoreUntil-e.time,long),'target never yielding in this attempt: the 1.54 wait ('..tostring(s.reason)..', '..(s.passIgnoreUntil-e.time)..' s)')
 assert(fresh,'new attempt: the yield of the attempt before was forgotten at its start')
end

-- 7 b. Joueur en tête-à-queue évité seulement après K.spinTime s de glissade (compteur tenu par src/incidents.lua, lu
-- par le moteur) : une glissade brève (0,3 ou 0,5 s) n'est jamais évitée ; tenue : évitée à partir de K.spinTime s.
tests.LOCK_AVOID_SPIN_TIME_WIRE_210=function()
 assert(K.avoidSpinPlayer==true and K.spinTime==0.6 and K.slipDegrees==35)
 local function run(slide,kmh)
  local e,f=F.scene('C',3); E.changed(e); f.started=true; F.tick(e,f,0.2)
  local s=e.states[2]; local first
  for k=1,150 do
   F.place(f,1,1060,kmh or 80,0.3); f.cars[1].slip=k<=slide and 40 or 0; F.place(f,2,1000,150); F.place(f,3,-3000,150)
   s.nextPerception=0; F.tick(e,f,1/60)
   if s.state=='AVOID' and s.target==1 and not first then first=k end
  end
  return first
 end
 assert(run(0)==nil,'player driving at 80 km/h: not an obstacle')
 assert(run(18)==nil,'slide of 0.3 s: not avoided')
 assert(run(30)==nil,'slide of 0.5 s: not avoided')
 local first=run(150)
 assert(first and first>=K.spinTime*60-1e-6 and first<=K.spinTime*60+2,'slide held: avoided from K.spinTime s on, not before ('..tostring(first)..' frames)')
 -- Joueur au pas (20 km/h, sous la vitesse d'obstacle) : même durée exigée avant de le tenir pour une voiture en travers
 -- (plus tard, une voiture qui se traîne devient un obstacle par ses propres règles : seule la première seconde est jugée).
 first=run(18,20)
 assert(first==nil or first>60,'crawling player, slide of 0.3 s: not avoided as a spinning car ('..tostring(first)..')')
 first=run(150,20)
 assert(first and first>=K.spinTime*60-1e-6 and first<=K.spinTime*60+2,'crawling player, slide held: avoided from K.spinTime s on ('..tostring(first)..' frames)')
end

-- 7 c. Freinage du tour de sortie, borne haute : tour de sortie posé par le moteur (arrêt à son emplacement puis sortie
-- de la voie des stands, src/strategy.lua) ; au freinage, prudence × K.outLapBrake exactement (ni moins, ni plus) par
-- rapport au même passage sans tour de sortie (réglage coupé) ; hors freinage : inchangée.
tests.LOCK_OUTLAP_BRAKE_BOUND_WIRE_210=function()
 assert(K.outLapBrake==1.1)
 local function run(enabled,brake)
  local e,f=F.scene('C',3); local p=e.profiles.C; p.outLapEnabled=enabled; p.personalLineJitter=0; p.lapseEnabled=false; E.changed(e); f.started=true; F.tick(e,f,0.2)
  local a=f.cars[2]
  for _=1,60 do F.place(f,1,-3000,150); F.place(f,3,4000,150); F.place(f,2,500,0); a.lap=3; a.pit=true; a.inPitBox=true; F.tick(e,f,1/60) end
  a.pit=false; a.inPitBox=false
  for _=1,300 do F.place(f,1,-3000,150); F.place(f,3,4000,150); F.place(f,2,1000,150); a.lap=3; a.brake=brake; e.states[2].nextPerception=0; F.tick(e,f,1/60) end
  assert(e.commands[2].active,'scene: car driven again after its stop')
  return e.commands[2].caution,e.strategy.cars[2].outLap==true
 end
 local cold,out=run(true,0.8); local hot,none=run(false,0.8)
 assert(out and not none,'scene: out-lap set by the engine after the stop')
 assert(math.abs(cold/hot-K.outLapBrake)<0.002,'braking on the out-lap: caution x K.outLapBrake, no more ('..hot..' -> '..cold..')')
 local coldFree=run(true,0); local hotFree=run(false,0)
 assert(math.abs(coldFree/hotFree-1)<0.002,'off the brakes: caution unchanged ('..hotFree..' -> '..coldFree..')')
end
-- Tour 2 de la relecture (src/incidents.lua) : le début de la dérive n'est plus retenu pour une voiture qui s'arrête
-- derrière un accident encore en cours, sauf si elle part elle-même en tête-à-queue. Scène de LOCK_ONSET_FEED_2091 :
-- l'IA 2 dérive à 1000 m et s'arrête à 1150 m ; l'IA 3 fait un écart à 1050 m derrière elle, puis part en tête-à-queue
-- (glissade tenue, vitesse perdue) : son début de dérive est retenu ; simple arrêt après l'écart (témoin) : jamais.
tests.LOCK_ONSET_SPUN_BEHIND_WIRE_210=function()
 assert(K.onsetZones==true and K.onsetMinBack==20 and K.hotspotMeters==100)
 local function run(spin)
  local e,f=F.scene('C',3); E.changed(e); f.started=true; F.tick(e,f,0.2)
  for i=1,3 do f.cars[i].lap=3 end
  F.place(f,1,-5000,150); F.place(f,3,6000,150)
  for k=1,30 do F.place(f,2,1000+k*0.5,200); f.cars[2].lap=3; f.cars[2].slip=12; F.tick(e,f,1/60) end
  f.cars[2].slip=0
  for _=1,8*60 do F.place(f,2,1150,0); f.cars[2].lap=3; F.place(f,1,-5000,150); F.place(f,3,6000,150); F.tick(e,f,1/60) end
  assert(e.incidents.cars[2].incident==true and count(e,'incident: lieu retenu pour les zones')==1,'scene: first accident, its slide point kept')
  for k=1,30 do F.place(f,2,1150,0); F.place(f,3,1050+k*0.5,150); f.cars[2].lap=3; f.cars[3].lap=3; f.cars[3].slip=12; F.tick(e,f,1/60) end
  for k=1,50 do F.place(f,2,1150,0); F.place(f,3,1065+k*0.5,150-k*2.5); f.cars[2].lap=3; f.cars[3].lap=3; f.cars[3].slip=spin and 60 or 12; F.tick(e,f,1/60) end
  f.cars[3].slip=0
  for _=1,8*60 do F.place(f,2,1150,0); F.place(f,3,1090,0,2.5); F.place(f,1,-5000,150); f.cars[2].lap=3; f.cars[3].lap=3; F.tick(e,f,1/60) end
  assert(e.incidents.cars[3].incident==true,'scene: second car in an incident behind the first')
  return count(e,'incident: tete-a-queue'),count(e,'incident: lieu retenu pour les zones 1050 m')+count(e,'incident: lieu retenu pour les zones 1051 m'),count(e,'incident: lieu retenu pour les zones')
 end
 local spun,kept,all=run(true)
 assert(spun==1,'scene: the second car spins')
 assert(kept==1 and all==2,'spin right behind an accident: its own slide point is kept ('..kept..', '..all..')')
 spun,kept,all=run(false)
 assert(spun==0 and kept==0 and all==1,'swerve then stop behind the accident: the place where it stands ('..kept..', '..all..')')
end
return tests
