-- 2.0.5 a (journal d'un joueur du 18 novembre, Beta 2.0.4 : qualifications à deux classes sur un circuit court et
-- sinueux, 25 dépassements lancés pour 1 réussi ; à la hauteur de la voiture qui cède, l'attaquant n'a que 3 km/h
-- d'avance en moyenne, la manœuvre est abandonnée « sans progres ») : passage franc qui n'aboutit pas. Noms terminés
-- par _205. Chargé par tests/extended.lua.
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local K=C.K
local tests={}
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end
-- Voiture 2 qui cède (écartée) à la voiture 3, attaquant engagé, tenues dans cet état (le banc ne déplace pas les
-- voitures). Renvoie le niveau commandé à chaque image, la part de niveau retirée à chaque image, la scène et l'état.
local function run(o)
 o=o or {}
 local e,f=F.scene(o.profile or 'Q',4); e.g.offsetSign=-1; e.g.sideSign=-1; E.changed(e)
 for i=1,4 do f.cars[i].sideDot=-1 end
 local s,fs=e.states[2],e.states[3]; local start=e.time-1
 local levels,stuck={},{}
 for k=1,(o.seconds or 9)*60 do
  s.state='YIELD_HOLD'; s.target=3; s.targetSide=1; s.followers[3]=true; s.yieldStart=start; s.holdUntil=e.time+60; s.yieldDetection=100; s.yieldMargin=5
  s.yieldBlue=o.blue==true; s.offset=0.3; s.base=0; s.yieldLine=o.line==true
  if not o.leaveAt or k<=o.leaveAt*60 then
   fs.state='OVT_HOLD'; fs.target=2; fs.targetSide=-1; fs.passStartAt=e.time; fs.passMinGap=10; fs.passName='x'; fs.passProgRef=10; fs.passProgTime=0; fs.abortSlow=0; fs.passStall=0; fs.lastPassTarget=2
  else fs.state='DRIVE'; fs.target=0; fs.restUntil=e.time+10 end
  -- Attaquant à sa hauteur (2 m derrière le nez, 2,5 m à côté) ou 10 m derrière elle ; virage (corner 0,1) ou ligne droite.
  F.place(f,1,-5000,0); F.place(f,2,0,110); F.place(f,3,o.behind and -14.4 or -2,112,-2.5)
  if o.third then F.place(f,4,-9,110) else F.place(f,4,3000,100) end
  f.cars[2].corner=o.straight and 1 or 0.1
  s.nextPerception=0
  F.tick(e,f,1/60)
  levels[k]=e.commands[2].level; stuck[k]=s.frankStuck or 0
 end
 return levels,stuck,e,s
end

tests.K_205A=function()
 assert(K.frankStuckAfter==2 and K.frankStuckRate==0.04 and K.frankStuckMax==0.18 and K.frankStuckDecay==2.5) -- 2.0.5 c : 2,5 (2 avant)
end

-- L'attaquant engagé reste à la hauteur de la voiture qui cède, dans une suite de virages : rien pendant
-- K.frankStuckAfter s (un côte à côte bref ne change rien), puis elle lève progressivement davantage, jusqu'à
-- K.frankStuckMax de niveau en moins ; avant : aucun lever de pied en virage hors course, l'attaquant ne finissait pas.
tests.LOCK_FRANK_STUCK_205=function()
 local levels,stuck,e,s=run()
 assert(s.frankLift==true,'frank lift in place (passer committed, car off the line)')
 assert(stuck[math.floor(1.5*60)]==0,'nothing during a short side by side: '..stuck[math.floor(1.5*60)])
 for k=2,#stuck do assert(stuck[k]>=stuck[k-1]-1e-9,'never eases while the passer is still alongside (frame '..k..')') end
 local mid=stuck[math.floor(4.5*60)]
 assert(mid>0.05 and mid<K.frankStuckMax,'progressive: '..mid..' after 4.5 s')
 assert(math.abs(stuck[#stuck]-K.frankStuckMax)<1e-9,'bounded: '..stuck[#stuck])
 assert((e.stats.frankStuck or 0)==1 and count(e,'leve davantage le pied')==1,'counted and logged once per episode')
 -- Le niveau commandé baisse vraiment, virages compris : même scène sans la mesure (K.frankStuckMax à 0).
 local keep=K.frankStuckMax; K.frankStuckMax=0
 local ok,base=pcall(run); K.frankStuckMax=keep; assert(ok,base)
 local last=#levels
 assert(math.abs(base[math.floor(1.5*60)]-levels[math.floor(1.5*60)])<1e-9,'same level before the delay')
 assert(levels[last]<=base[last]*(1-K.frankStuckMax)+0.005,'level really lowered in the corner: '..levels[last]..' (without: '..base[last]..')')
 assert(levels[last]>=base[last]*(1-K.frankStuckMax)-0.005,'never more than K.frankStuckMax: '..levels[last])
end

-- Gardes : jamais avec l'attaquant derrière elle (le lever de pied franc ordinaire suffit), jamais pour une cession
-- « line » (voiture restée sur la trajectoire : règle « jamais ralentir sur la ligne en virage »), jamais avec une autre
-- voiture collée derrière elle, jamais pour une cession ordinaire en course ; cession prioritaire en course : oui.
tests.LOCK_FRANK_STUCK_GUARDS_205=function()
 local function never(o,why) local _,stuck,e=run(o); for k=1,#stuck do assert(stuck[k]==0,why..' (frame '..k..')') end; assert((e.stats.frankStuck or 0)==0 and count(e,'leve davantage le pied')==0,why..': nothing logged') end
 never({behind=true},'passer behind, not alongside')
 never({line=true},'line yield: the car stays on the racing line')
 never({third=true},'another car close behind in its lane')
 never({profile='C'},'race, ordinary yield')
 local _,stuck=run({profile='C',blue=true})
 assert(math.abs(stuck[#stuck]-K.frankStuckMax)<1e-9,'race, priority yield: same help')
 local _,straight=run({straight=true})
 assert(math.abs(straight[#straight]-K.frankStuckMax)<1e-9,'on a straight too')
end

-- L'attaquant n'est plus à sa hauteur (passé, ou manœuvre abandonnée) : le niveau est rendu en moins de 2 s.
tests.LOCK_FRANK_STUCK_RELEASE_205=function()
 local _,stuck=run({leaveAt=6,seconds=9})
 assert(stuck[6*60]>0.1,'lifting more while alongside: '..stuck[6*60])
 for k=6*60+2,#stuck do assert(stuck[k]<=stuck[k-1]+1e-9,'eases once the passer is gone (frame '..k..')') end
 assert(stuck[8*60]==0,'given back within 2 s: '..stuck[8*60])
 -- 2.0.5 c (relecture) : attaquant resté 15 s à sa hauteur (le cas même de la mesure), puis parti : le lever de pied
 -- diminue dès la première image et le niveau est rendu en moins de 2 s aussi (avant : entier pendant 4 s de plus, rendu
 -- après 6,5 s : le temps passé à sa hauteur n'était pas borné).
 local _,long=run({leaveAt=15,seconds=18})
 assert(math.abs(long[15*60]-K.frankStuckMax)<1e-9,'full extra lift after 15 s alongside: '..long[15*60])
 assert(long[15*60+2]<long[15*60],'eases from the first frames after the passer left: '..long[15*60+2])
 for k=15*60+2,#long do assert(long[k]<=long[k-1]+1e-9,'eases once the passer is gone, after 15 s alongside (frame '..k..')') end
 assert(long[17*60]==0,'alongside 15 s then gone: given back within 2 s: '..long[17*60])
end
return tests
