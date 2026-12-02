-- 2.0.5 d (relecture adversariale du 18 novembre, deuxième passe : conduite des IA, textes, tests) : verrous des
-- corrections. Noms terminés par _205. Chargé par tests/extended.lua. Chaque verrou échoue sur l'arbre d'avant cette
-- passe et passe après.
local F=require('tests/fixture')
local C=require('src/config')
local E=require('src/engine')
local K=C.K
local tests={}

-- Journée circuit, cession « tenir la trajectoire » (yieldSide='line') : la voiture 2, lente, garde sa trajectoire pour
-- la voiture 3, plus rapide, 12 m derrière ; trajectoire près d'un bord (côté large donné). Le passage doit partir, du
-- côté large, quel que soit le côté nominal de la cession et le sens latéral de l'installation.
do
 local function run(wideRight,sign,over)
  local e,f=F.scene('J',3); local p=e.p
  p.yieldSide='line'; p.overtakeSide=over or 'auto'; p.multiClass=false; e.g.offsetSign=sign; e.g.sideSign=sign; E.changed(e)
  local narrow=over and 1.2 or 3 -- côté réglé : côté étroit sans la place de passer
  for i=1,3 do f.cars[i].sideDot=sign; f.cars[i].leftWidth=wideRight and narrow or 9; f.cars[i].rightWidth=wideRight and 9 or narrow end
  local s,fs=e.states[2],e.states[3]
  local yielded,passed,side=false,false,0
  for _=1,12*60 do
   F.place(f,1,-5000,0); F.place(f,2,0,100); F.place(f,3,-16.4,103)
   -- Cession « line » en place, comme src/director.lua la laisse : côté nominal = « droite » de l'interface (repli).
   s.state='YIELD_HOLD'; s.target=3; s.targetSide=sign<0 and -1 or 1; s.followers[3]=true; s.yieldStart=e.time-1; s.holdUntil=e.time+60; s.yieldDetection=100; s.yieldMargin=5
   s.yieldLine=true; s.yieldBlue=false; s.yieldOrdinary=true; s.offset=0; s.base=0
   s.nextPerception=0; fs.nextPerception=0
   F.tick(e,f,1/60)
   if F.yielding(s.state) and s.yieldLine then yielded=true end
   if F.passing(fs.state) and fs.target==2 then passed=true; side=fs.targetSide; break end
  end
  return yielded,passed,side
 end
 tests.LOCK_LINE_YIELD_PASS_EITHER_SIDE_205=function()
  for _,sign in ipairs({-1,1}) do
   for _,wideRight in ipairs({true,false}) do
    local yielded,passed,side=run(wideRight,sign)
    assert(yielded,'scene: line yield')
    assert(passed,'sign '..sign..', wide side '..(wideRight and 'right' or 'left')..': no pass on a car that holds its line for the passer')
    assert((side*sign>0)==wideRight,'sign '..sign..': pass on the wide side ('..side..')')
    -- Côté de dépassement réglé (préférence) : du côté étroit, l'autre côté est pris, même si c'est le côté nominal de
    -- la cession « line ».
    for _,over in ipairs({'left','right'}) do
     local y2,p2,s2=run(wideRight,sign,over)
     assert(y2 and p2,'sign '..sign..', wide side '..(wideRight and 'right' or 'left')..', overtake side '..over..': no pass')
     assert((s2*sign>0)==wideRight,'sign '..sign..', overtake side '..over..': pass on the wide side ('..s2..')')
    end
   end
  end
 end
end

-- Course, drapeau bleu, côté « auto » : la voiture 2 (un tour de retard) est rattrapée par une voiture déjà décalée de
-- 2,5 m du côté interne +1, qui est aussi le côté large. Elle ne s'écarte jamais vers le côté où l'autre est déjà.
do
 local function run(followerX,wideX,sign,player)
  local e,f=F.scene('C',3); local p=e.p
  p.blueFlagEnabled=true; p.blueFlagSide='auto'; p.classNuance=false; p.rearAwareness=false; e.g.offsetSign=sign; e.g.sideSign=sign; E.changed(e); e.startedAt=-1000
  local s=e.states[2]
  for _=1,6*60 do
   local a=F.place(f,2,0,150); local b
   if player then b=F.place(f,1,-34.4,170,followerX); F.place(f,3,-5000,0) else F.place(f,1,-5000,0); b=F.place(f,3,-34.4,170,followerX) end
   a.lap=1; b.lap=2
   -- Côté interne +1 = côté de x>0 sur cette ligne droite ; écrit = interne × sens ; écrit > 0 = largeur de droite.
   local wideRight=(wideX>0 and 1 or -1)*sign>0
   for i=2,3 do f.cars[i].leftWidth=wideRight and 4 or 9; f.cars[i].rightWidth=wideRight and 9 or 4 end
   s.nextPerception=0
   F.tick(e,f,1/60)
   if F.yielding(s.state) then return s.targetSide,s end
  end
  return 0,s
 end
 tests.LOCK_BLUE_SIDE_NOT_TOWARDS_PLAYER_205=function()
  for _,sign in ipairs({-1,1}) do
   local side,s=run(2.5,1,sign,true)
   assert(side~=0 and s.target==1,'scene: blue-flag yield to the player')
   assert(side==-1,'sign '..sign..': the lapped AI moves to the side where the player already is (side '..side..')')
  end
 end
 tests.LOCK_BLUE_SIDE_NOT_TOWARDS_FOLLOWER_205=function()
  for _,sign in ipairs({-1,1}) do
   local side=run(2.5,1,sign)
   assert(side~=0,'scene: blue-flag yield')
   assert(side==-1,'sign '..sign..': the lapped car moves to the side where the lapping car already is (side '..side..')')
   -- Voiture qui double restée sur la trajectoire : le côté large est toujours pris (affinage 1.63 inchangé).
   local wide=run(0,1,sign)
   assert(wide==1,'sign '..sign..': lapping car on the line: the wide side is still taken (side '..wide..')')
  end
 end
end

-- Journée circuit « tenir la trajectoire » avec les classes (yieldSide='line', multiClass) : une cession à une classe
-- plus rapide quitte la trajectoire ; son côté est celui du drapeau bleu (avant : toujours le repli « droite »).
do
 local function run(blueSide,lat)
  local e,f=F.scene('J',3); local p=e.p
  p.multiClass=true; p.yieldSide='line'; p.blueFlagSide=blueSide; p.classNuance=false; E.changed(e)
  local s,fs=e.states[2],e.states[3]
  for _=1,6*60 do
   s.class=2; s.classified=true; fs.class=1; fs.classified=true
   F.place(f,1,-5000,0); F.place(f,2,0,150); F.place(f,3,-34.4,175,lat or 0)
   s.nextPerception=0
   F.tick(e,f,1/60)
   if F.yielding(s.state) then return s end
  end
  return s
 end
 tests.LOCK_CLASS_YIELD_SIDE_LINE_205=function()
  -- Banc : offsetSign=1, « gauche » de l'interface = côté interne -1, « droite » = +1.
  local s=run('left')
  assert(F.yielding(s.state) and s.yieldClass==true and s.yieldLine==false,'scene: class yield that leaves the line ('..s.state..')')
  assert(s.targetSide==-1,'class yield with yieldSide=line and blueFlagSide=left goes to side '..s.targetSide)
  local s2=run('right'); assert(F.yielding(s2.state) and s2.targetSide==1,'blueFlagSide=right: side '..s2.targetSide)
  -- « auto » : à l'opposé du suiveur, déjà décalé de 1,5 m du côté interne +1.
  local s3=run('auto',1.5); assert(F.yielding(s3.state) and s3.targetSide==-1,'auto: away from the follower, got '..s3.targetSide)
 end
end

-- Ligne « defense » du journal : le côté dit est celui qui est écrit au jeu (côté interne × sens latéral ; valeur
-- écrite négative = gauche), sur toutes les installations (avant : côté interne pris pour le côté du jeu).
do
 local function defended(sign)
  for lap=1,25 do
   local e,f=F.scene('C',3); e.p.personalLineJitter=0; e.g.offsetSign=sign; e.g.sideSign=sign; E.changed(e)
   for i=1,3 do f.cars[i].sideDot=sign end
   F.tick(e,f,1/60)
   local s=e.states[2]; s.persona.assertiveness=1
   for i=1,3 do f.cars[i].lap=lap end
   F.place(f,1,-5000,100); F.place(f,2,0,150); F.place(f,3,-8-4.4,158,0.8)
   s.nextPerception=0
   for _=1,60 do F.tick(e,f,1/60); if s.state=='DEFEND' then return e,s end end
  end
 end
 tests.LOCK_DEFENSE_LOG_SIDE_205=function()
  for _,sign in ipairs({-1,1}) do
   local e,s=defended(sign); assert(e,'scene: defence')
   local line
   for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('defense: Driver_2 couvre Driver_3',1,true) then line=r.message end end
   assert(line,'defence logged')
   local want=s.targetSide*sign<0 and 'gauche' or 'droit'
   assert(line:find('cote '..want..' (',1,true),'sign '..sign..': side written '..(s.targetSide*sign)..' said as: '..line)
  end
 end
end

-- Remise à zéro d'une IA (téléportation, sortie des stands, changement de session) : rien ne reste d'un dépassement ou
-- d'une cession interrompus, ni du lever de pied franc et de son prolongement.
tests.LOCK_RESET_CLEARS_ATTEMPT_205=function()
 local D=require('src/director')
 local e=F.scene('P',3); local s=e.states[2]
 s.state='OVT_HOLD'; s.target=3; s.passStartAt=e.time-4; s.passName='Driver_3'; s.passMinGap=3; s.pWant=0.6; s.pPeak=0.55; s.pPeakM=3.3; s.pBound=0.6; s.frankFor=3; s.frankAt=e.time-4
 s.yWant=0.65; s.yPeak=0.6; s.yPeakM=3; s.yBound=0.5; s.frankLift=true; s.frankBeside=6; s.frankStuck=0.16
 D.reset(s,e.time,false)
 local left={}
 for _,key in ipairs({'passStartAt','pWant','pPeak','pPeakM','pBound','frankFor','frankAt','yWant','yPeak','yPeakM','yBound','frankLift','frankBeside','frankStuck'}) do
  local v=s[key]; if v~=nil and v~=false and v~=0 and v~=-math.huge then left[#left+1]=key..'='..tostring(v) end
 end
 assert(#left==0,'fields of the interrupted attempt survive the reset: '..table.concat(left,', '))
 assert(s.towing==false and s.urgency==0,'the rest of the reset unchanged')
end

-- 2.0.5 a, lever de pied prolongé : il ne survit pas à ses conditions. Même banc que tests/review205a.lua (la voiture 2
-- s'écarte pour la voiture 3 engagée à sa hauteur), plus : o.leaveAt (l'attaquant renonce), o.thirdAt (une troisième
-- voiture collée 9 m derrière dans sa file), o.newYieldAt (nouvelle cession, sur la trajectoire, à la voiture 4).
do
 local function run(o)
  local e,f=F.scene('Q',4); e.g.offsetSign=-1; e.g.sideSign=-1; E.changed(e)
  for i=1,4 do f.cars[i].sideDot=-1 end
  local s,fs=e.states[2],e.states[3]; local start=e.time-1
  local levels,stuck={},{}
  for k=1,o.seconds*60 do
   local t=k/60
   if o.newYieldAt and t>o.newYieldAt then
    s.state='YIELD_IN'; s.target=4; s.targetSide=1; for j=1,4 do s.followers[j]=false end; s.followers[4]=true
    s.yieldStart=e.time-0.1; s.holdUntil=e.time+60; s.yieldDetection=100; s.yieldMargin=5; s.yieldBlue=false; s.offset=0; s.filtered=0; s.base=0; s.yieldLine=false
    fs.state='DRIVE'; fs.target=0; fs.restUntil=e.time+60
    F.place(f,1,-5000,0); F.place(f,2,0,110); F.place(f,3,3000,112); F.place(f,4,-19.4,112)
   else
    s.state='YIELD_HOLD'; s.target=3; s.targetSide=1; s.followers[3]=true; s.yieldStart=start; s.holdUntil=e.time+60; s.yieldDetection=100; s.yieldMargin=5
    s.yieldBlue=false; s.offset=0.3; s.base=0; s.yieldLine=false
    if not o.leaveAt or t<=o.leaveAt then
     fs.state='OVT_HOLD'; fs.target=2; fs.targetSide=-1; fs.passStartAt=e.time; fs.passMinGap=10; fs.passName='x'; fs.passProgRef=10; fs.passProgTime=0; fs.abortSlow=0; fs.passStall=0; fs.lastPassTarget=2
    else fs.state='DRIVE'; fs.target=0; fs.restUntil=e.time+60 end
    F.place(f,1,-5000,0); F.place(f,2,0,110); F.place(f,3,-2,112,-2.5)
    if o.thirdAt and t>o.thirdAt then F.place(f,4,-9,110) else F.place(f,4,3000,100) end
   end
   f.cars[2].corner=0.1
   s.nextPerception=0
   F.tick(e,f,1/60)
   levels[k]=e.commands[2].level; stuck[k]=s.frankStuck or 0
  end
  return levels,stuck,s
 end
 local function at(t) return math.floor(t*60+0.5) end
 -- Même scène avec et sans le lever prolongé (K.frankStuckMax à zéro le temps de la scène de référence).
 local function both(o)
  local keep=K.frankStuckMax
  local levels,stuck,s=run(o)
  K.frankStuckMax=0; local ok,base=pcall(run,o); K.frankStuckMax=keep; assert(ok,base)
  return levels,base,stuck,s
 end
 -- L'attaquant reste 20 s à sa hauteur puis renonce : 4 s après, le niveau est celui de la scène de référence.
 tests.LOCK_FRANK_STUCK_BOUNDED_205=function()
  local levels,base=both({leaveAt=20,seconds=30})
  assert(levels[at(19)]<base[at(19)]-0.1,'scene: the car lifts more while the passer is alongside')
  assert(levels[at(24)]>=base[at(24)]-0.005,'4 s after the passer left the level is still lowered: '..levels[at(24)]..' instead of '..base[at(24)])
  -- Cette passe : le prolongement ne vaut que tant que le lever de pied franc tient : rendu 2 s après (rampe du niveau comprise).
  assert(levels[at(22)]>=base[at(22)]-0.005,'2 s after the passer left the level is still lowered: '..levels[at(22)]..' instead of '..base[at(22)])
 end
 -- Une troisième voiture se colle 9 m derrière dans sa file : le lever de pied franc cesse (sa règle), son prolongement aussi.
 tests.LOCK_FRANK_STUCK_THIRD_205=function()
  local levels,base,_,s=both({thirdAt=12,seconds=18})
  assert(levels[at(11)]<base[at(11)]-0.1,'scene: the car lifts more before the third car arrives')
  assert(s.frankLift==false,'frank lift itself stops')
  assert(levels[at(14)]>=base[at(14)]-0.005,'2 s after a third car is glued behind, the car still lifts more: '..levels[at(14)]..' instead of '..base[at(14)])
 end
 -- Le reste d'un épisode ne s'applique pas à la cession suivante (sur la trajectoire, en virage, personne à sa hauteur).
 tests.LOCK_FRANK_STUCK_NEXT_YIELD_205=function()
  local levels,base,stuck=both({newYieldAt=20,seconds=24})
  assert(stuck[at(19)]>0,'scene: extra lift during the first yield')
  for _,t in ipairs({22,23}) do
   local k=at(t)
   assert(levels[k]>=base[k]-0.005,'new yield on the racing line in a corner, nobody alongside, '..t..' s: level '..levels[k]..' instead of '..base[k])
  end
 end
end

-- Tour de décélération : IA arrivée (voiture 2), une voiture encore en course 60 m derrière, trajectoire près d'un bord
-- (2 m d'un côté, 9 m de l'autre). La valeur écrite au jeu (CSP : négative = bord gauche, positive = bord droit) va du
-- côté large, quel que soit le sens latéral de l'installation (avant : côté étroit quand le sens vaut -1).
tests.LOCK_COOLDOWN_WIDE_SIDE_205=function()
 local A=require('src/applier'); local Cooldown=require('src/cooldown')
 for _,sign in ipairs({-1,1}) do
  for _,wideRight in ipairs({true,false}) do
   local host=require('tests/host').create(true); local e,f=F.scene('C',3); e.runtimeG.offsetSign=sign; e.runtimeG.sideSign=sign
   for i=1,3 do f.cars[i].sideDot=sign end
   local a=A.new(); assert(A.access(a))
   local car=F.place(f,2,0,150); car.finished=true; car.leftWidth=wideRight and 2 or 9; car.rightWidth=wideRight and 9 or 2
   F.place(f,3,-60,200)
   local t=Cooldown.new()
   for k=1,300 do Cooldown.step(t,f,e.states,e.delta.bins,true,1/60,nil,e.runtimeG); A.cooldown(a,f,t,e.runtimeG,10+k/60) end
   local written=host.offsets[car.index] or 0
   assert(math.abs(math.abs(written)-K.coolOffset)<1e-6,'scene: offset written ('..written..')')
   assert((written>0)==wideRight,'offsetSign '..sign..', wide side '..(wideRight and 'right' or 'left')..': the finished car is sent to the narrow side, 2 m wide (written '..written..')')
  end
 end
end

-- Perception sur la ligne droite des stands : la voiture 2 à 200 km/h, la voiture 3 sur la trajectoire 60 m devant à
-- 120 km/h, et des voitures garées dans leurs stands entre les deux (une tous les 4 m, 12 m sur le côté). Trente
-- voitures dans la session, les autres ailleurs sur le tour.
do
 local function run(parked)
  local n=30
  local e,f=F.scene('Q',n)
  F.place(f,1,-3000,100); F.place(f,2,0,200); F.place(f,3,60,120)
  for k=1,n-3 do
   if k<=parked then local a=F.place(f,3+k,4+k*4,0,12); a.pit=true else F.place(f,3+k,1000+k*300,150) end
  end
  e.states[2].nextPerception=0
  F.tick(e,f,1/60)
  local row=e.perception.rows[2]
  return row.front>0 and row.neighbors[row.front] or nil
 end
 -- Trente voitures en piste, une tous les 15 m : voisins de la voiture i (triés).
 local function neighbours(i)
  local e,f=F.scene('Q',30)
  for k=1,30 do F.place(f,k,(k-2)*15,150) end
  e.states[i].nextPerception=0
  F.tick(e,f,1/60)
  local row=e.perception.rows[i]; local list={}
  for j=1,row.count do list[#list+1]=row.neighbors[j].index end; table.sort(list)
  return table.concat(list,',')
 end
 -- 2.0.6 g (relecture, deuxième tour, relecteur G constat 3) : voiture 40 m derrière, à travers la ligne (ordre
 -- circulaire), avec des voitures garées aux stands : toujours perçue (terme circulaire compté sur les voitures classées).
 local function wrapBehind(parked)
  local n=30
  local e,f=F.scene('Q',n)
  F.place(f,1,3000,100); F.place(f,2,10,150); F.place(f,3,-30,150)
  for k=1,n-3 do
   if k<=parked then local a=F.place(f,3+k,200+k*4,0,12); a.pit=true else F.place(f,3+k,1000+k*300,150) end
  end
  e.states[2].nextPerception=0
  F.tick(e,f,1/60)
  local row=e.perception.rows[2]
  for j=1,row.count do if row.neighbors[j].index==3 then return true,row.count end end
  return false,row.count
 end
 tests.LOCK_PERCEPTION_PIT_STRAIGHT_205=function()
  for _,parked in ipairs({0,4,8,12,20}) do
   local front=run(parked)
   assert(front and front.index==3,parked..' cars parked in the pit lane: the car 60 m ahead on the racing line is not perceived')
  end
  -- Aucune voiture aux stands : mêmes voisins qu'avant (rang = ordre sur le tour).
  assert(neighbours(2)=='1,3,4,5,6,7,8,9,10,24,25,26,27,28','no car in the pits: neighbours of car 2 unchanged ('..neighbours(2)..')')
  assert(neighbours(15)=='1,7,8,9,10,11,12,13,14,16,17,18,19,20,21,22,23','no car in the pits: neighbours of car 15 unchanged ('..neighbours(15)..')')
  for _,parked in ipairs({0,8,12,16}) do
   local seen,count=wrapBehind(parked)
   assert(seen,parked..' cars parked: the car 40 m behind across the start line is not perceived ('..count..' neighbours)')
  end
 end
end

-- Journal : lever de pied prolongé (2.0.5 a) écrit dans le résumé de la minute, à côté des compteurs du passage franc
-- (avant : compté, jamais écrit) ; ligne du sens provisoire sans la raison « installation neuve » (elle est écrite aussi
-- après une réparation ou une nouvelle mesure demandée) ; traductions sans mot français.
tests.LOCK_FRANK_STUCK_SUMMARY_205=function()
 local J=require('src/journal')
 local e=F.scene('Q',3)
 e.stats.frankStuck=1
 local line=J.summary(e)
 assert(line:find('passages francs 0, levers de pied francs 0, levers prolonges 1',1,true),'counter in the minute summary: '..tostring(line:match('passages francs[^|]*')))
 assert(J.english(line):find('frank passes 0, frank lifts 0, extended lifts 1',1,true),'translated: '..tostring(J.english(line):match('frank passes[^|]*')))
 -- Sans aucun des trois compteurs : rien d'écrit, comme avant.
 local e2=F.scene('Q',3); assert(not J.summary(e2):find('passages francs',1,true),'nothing written without any of the three counters')
end
tests.LOCK_SIGN_PROVISIONAL_LINE_205=function()
 local J=require('src/journal')
 local e,f=F.scene('Q',3)
 e.g.offsetSign=-1; e.g.sideSign=-1; e.g.signProvisional=true; E.changed(e)
 f.type=3; f.session=1; F.tick(e,f,0.1) -- nouvelle session, nouveau profil : la ligne du sens latéral est réécrite
 local found
 for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find('sens lateral: -1 / -1',1,true) then found=r.message end end
 assert(found=='sens lateral: -1 / -1 provisoire (convention d AC, pas encore confirme par la mesure)','line written while the direction is provisional: '..tostring(found))
 local _,rule=J.english(found,true); local text=J.english(found)
 assert(rule~=nil and text=='lateral direction: -1 / -1 provisional (AC convention, not yet confirmed by the measurement)','English rule: '..tostring(text))
 assert(not text:find('new installation',1,true) and not text:find('never measured',1,true),'no wrong reason')
end

return tests
