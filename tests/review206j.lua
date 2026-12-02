-- 2.0.6 (passe 25b, course du pilote du 28 novembre, décisions du pilote du 28 novembre) : classes reconnues sur les
-- mêmes endroits, « suiveur perdu » nommé et jamais sur une absence passagère, pas de retour vers la trajectoire devant
-- une voiture qui arrive derrière. Chargé par tests/extended.lua. Noms LOCK_*_206 (tests/LOCKS.md).
local F=require('tests/fixture')
local E=require('src/engine')
local C=require('src/config')
local Classes=require('src/classes')
local K=C.K
local tests={}
tests.K_206J=function()
 assert(K.classSameBins==true and K.yieldLostGrace==true and K.yieldPathGuard==true and K.yieldPathTime==3 and K.yieldPathMargin==2,'pass 25b constants')
end
local function count(e,text) local n=0; for k=1,e.log.limit do local r=e.log[k]; if r and r.message and r.message:find(text,1,true) then n=n+1 end end return n end

-- ---------------------------------------------------------------------------------------------------------------
-- (1) Course du 28 novembre : « classes reconnues: 1 = 1 voiture(s), la plus rapide ... (262 km/h) ; 2 = 19 voiture(s)
-- ... (238 km/h) » dans un plateau d'une seule classe (mêmes temps au tour). Ici : 20 voitures, même allure à chaque
-- endroit (profil en dents de scie de 80 à 300 km/h) ; une voiture n'a appris que les endroits au-dessus de 200 km/h
-- (avant : sa moyenne 250 km/h contre 221, seule en classe 1). Une classe. Témoin : deux modèles à 15 % d'écart, tous
-- endroits appris (ou le plus rapide seulement ses endroits rapides) : deux classes.
local function field(speedOf,learnt)
 local bins=400; local cars,states={},{}
 for i=1,20 do
  cars[i]={valid=true,id='car'..i}
  local s={pace={},paceCount=0,paceMean=0,class=2,classified=false,classCandidate=0,classCycles=0}
  local sum,n=0,0
  for b=1,bins do
   local v=(80+220*((b*37)%100)/99)/3.6*speedOf(i)
   if learnt and not learnt(i,v) then v=0 end
   s.pace[b]=v; if v>0 then sum=sum+v; n=n+1 end
  end
  s.paceCount=n; s.paceMean=sum/math.max(1,n); states[i]=s
 end
 local t=Classes.new(); local p={classGapPct=8,classPatterns=''}
 Classes.update(t,cars,states,20,p,0); Classes.update(t,cars,states,20,p,100)
 return states
end
tests.LOCK_CLASS_SINGLE_FIELD_206=function()
 local same=function() return 1 end
 local st=field(same,function(i,v) return i~=1 or v*3.6>=200 end)
 assert(st[1].paceMean*3.6>st[2].paceMean*3.6*1.08,'scene: the skewed car looks more than 8 % faster on its own bins')
 for i=1,20 do assert(st[i].classified and st[i].class==st[1].class,'single-class field: one class (car '..i..' class '..tostring(st[i].class)..')') end
 st=field(same,function(i,v) return i>10 or v*3.6<=150 end)
 for i=1,20 do assert(st[i].class==st[1].class,'half the field learnt only the slow bins: still one class') end
 -- Témoins : deux modèles à 15 % d'écart (voitures 1 à 10 plus rapides).
 local two=function(i) return i<=10 and 1.15 or 1 end
 st=field(two)
 assert(st[1].class==1 and st[20].class==2,'two models 15 % apart: two classes')
 st=field(two,function(i,v) return i~=1 or v*3.6>=230 end)
 assert(st[1].class==1 and st[2].class==1 and st[20].class==2,'two models, one fast car with only its fast bins: still in the fast class')
 -- Règle coupée : comme avant (seule en classe 1).
 local was=K.classSameBins; K.classSameBins=false
 local ok,err=pcall(function() local s2=field(same,function(i,v) return i~=1 or v*3.6>=200 end); assert(s2[1].class==1 and s2[2].class==2,'rule off: as before') end)
 K.classSameBins=was; assert(ok,err)
end

-- ---------------------------------------------------------------------------------------------------------------
-- Scène de cession en course : IA 2 (classe 2) devant, IA 3 (classe 1) 40 m derrière, 15 km/h plus vite, ligne droite.
local function yieldScene()
 local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C); E.changed(e)
 for i=1,3 do f.cars[i].leftWidth=12; f.cars[i].rightWidth=12 end
 F.place(f,1,-3000,150); F.place(f,2,1000,200); F.place(f,3,960,215)
 F.tick(e,f,0.2)
 assert(e.run.multiClass==true,'scene: multi-class')
 for i=2,3 do local s=e.states[i]; s.classified=true; s.manualClass=false; s.class=i==3 and 1 or 2 end
 e.classes.nextAt=math.huge
 local s=e.states[2]
 for _=1,240 do F.tick(e,f,1/60); if s.state=='YIELD_HOLD' or s.state=='YIELD_IN' then break end end
 assert(s.state=='YIELD_IN' or s.state=='YIELD_HOLD','scene: class yield started ('..s.state..')')
 assert(s.yieldClass==true and s.target==3,'scene: class yield to car 3')
 return e,f,s
end
local function lostLine(e,cause) return count(e,'cession finie: Driver_2 -> Driver_3 : suiveur perdu ('..cause..')') end
-- (2) Même course : « cession finie ... suiveur perdu apres 2.9 s » alors que la voiture qui doublait arrivait encore
-- (24-36 m, +40 à +90 km/h). Cession tenue depuis 1,5 s (tenue minimale passée, tenue après le suiveur 0,2 s) ; suiveur
-- absent de la perception 0,6 s (avant : perdu aussitôt, cession finie 0,2 s plus tard) : cession gardée ; absent plus de
-- K.targetLostGrace s : perdue, ligne « suiveur perdu (absent de la perception) » ; reculé hors de portée : « (au-dela de
-- la detection) ».
tests.LOCK_YIELD_LOST_CLOSING_206=function()
 local e,f,s=yieldScene()
 s.persona.holdAfter=0.2; F.tick(e,f,1.5)
 assert(s.state=='YIELD_IN' or s.state=='YIELD_HOLD','scene: yield still held after 1.5 s ('..s.state..')')
 f.cars[3].offtrack=true; F.tick(e,f,0.6); f.cars[3].offtrack=false
 F.tick(e,f,1.0)
 assert(s.state=='YIELD_IN' or s.state=='YIELD_HOLD','missing for 0.6 s while closing: yield kept ('..s.state..', '..tostring(s.reason)..')')
 assert(count(e,'cession finie: ')==0,'no end line')
 f.cars[3].offtrack=true; F.tick(e,f,K.targetLostGrace+3)
 assert(s.state=='YIELD_OUT' or s.state=='DRIVE','missing longer than the grace: lost ('..s.state..')')
 assert(lostLine(e,'absent de la perception')==1,'end line names the test: absent from perception')
 -- Hors de portée de la détection.
 local e2,f2,s2=yieldScene()
 F.place(f2,3,1000-s2.yieldDetection*K.lostRange-60,215); F.tick(e2,f2,4)
 assert(lostLine(e2,'au-dela de la detection')>=1 and lostLine(e2,'absent de la perception')==0,'end line names the test: beyond the detection range')
 -- Hors course (règle d'avant) : une absence suffit toujours (pas de délai).
 assert(K.yieldLostGrace==true)
end

-- ---------------------------------------------------------------------------------------------------------------
-- (3) Même course : la voiture qui cédait est revenue vers la trajectoire (8,9 -> 1,6 m en 0,8 s) en travers de la voiture
-- 24 m derrière, 70 à 90 km/h plus vite : contact, tête-à-queue. Cession finie (YIELD_OUT), voiture à 6 m de côté,
-- voiture derrière à 30 m dans la ligne, 50 km/h plus vite : décalage gardé, une ligne ; témoins : voiture derrière qui
-- ne se rapproche pas, ou au-delà du chemin du retour (de l'autre côté de la ligne) : retour comme avant ; règle coupée :
-- retour comme avant ; au bout de 2 fois la durée maximale : retour.
local function outScene(behindKmh,behindX,started)
 local e,f=F.scene('C',3); C.preset('Course','C',e.profiles.C); E.changed(e)
 for i=1,3 do f.cars[i].leftWidth=12; f.cars[i].rightWidth=12 end
 F.place(f,1,-3000,150); F.place(f,2,1000,200,6); F.place(f,3,970,behindKmh,behindX or 0)
 F.tick(e,f,0.2)
 local s=e.states[2]
 s.state='YIELD_OUT'; s.reason='lost'; s.since=e.time; s.yieldStart=e.time-(started or 3); s.target=3; s.base=0; s.offset=0.5; s.filtered=0.5; s.targetSide=1
 for j=1,K.maxCars do s.followers[j]=false end
 return e,f,s
end
local function after(e,f,s,seconds) local lowest=s.offset; for _=1,math.floor(seconds*60) do F.tick(e,f,1/60); if s.offset<lowest then lowest=s.offset end end return lowest end
tests.LOCK_YIELD_OUT_WAITS_CLOSING_206=function()
 local e,f,s=outScene(250)
 local low=after(e,f,s,1)
 assert(low>=0.49 and s.state=='YIELD_OUT','closing car behind in the return path: offset kept ('..string.format('%.3f',low)..', '..s.state..')')
 assert(count(e,'cession: Driver_2 garde son ecart, Driver_3 arrive derriere (')==1,'one line')
 F.tick(e,f,K.logDedup+1); assert(s.state=='YIELD_OUT' and count(e,'cession: Driver_2 garde son ecart')==1,'one line per yield')
 -- Témoins.
 local e2,f2,s2=outScene(200); assert(after(e2,f2,s2,1)<0.45,'car behind not closing: back to the line as before')
 local e3,f3,s3=outScene(250,-9); assert(after(e3,f3,s3,1)<0.45,'closing car beyond the return path (other side of the line): back as before')
 local e4,f4,s4=outScene(250,0,2*e.run.yieldMaxHold+1); assert(after(e4,f4,s4,1)<0.45,'past twice the maximum yield time: back as before')
 local was=K.yieldPathGuard; K.yieldPathGuard=false
 local ok,err=pcall(function() local e5,f5,s5=outScene(250); assert(after(e5,f5,s5,1)<0.45,'rule off: back as before') end)
 K.yieldPathGuard=was; assert(ok,err)
end
return tests
