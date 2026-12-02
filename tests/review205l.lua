-- 2.0.6 m (relecture adversariale du 18 novembre, septième tour : relecteur T ; décision du pilote du 24 novembre) :
-- verrou de l'applicateur pour le sens latéral d'écriture de chaque décalage (s.offsetSign). Chargé par
-- tests/extended.lua. Relancer qui change le sens (mesure aussitôt, rechargement) et Relancer sans changement de sens
-- sont des cas de tests/integration_cases.lua (LOCK_OFFSET_WRITTEN_SIGN_205, LOCK_SIGN_RERUN_OFFTRACK_SAME_SIGN_205).
local A=require('src/applier')
local C=require('src/config')
local H=require('tests/host')
local K=C.K
local tests={}
-- Banc : décalages écrits notés par indice, stockage de la partie en mémoire.
local function bench()
 H.create(true)
 local offsets={}
 physics.setAISplineOffset=function(i,v) offsets[i]=v; return true end
 physics.allowed=function() return true end
 local stored={}
 ac.store=function(key,value) stored[key]=value end; ac.load=function(key) return stored[key] end
 local a=A.new(); assert(A.access(a)); a.note=function() end
 return a,offsets,stored
end
local function gOf(sign) local g={}; for k,v in pairs(C.globalDefaults) do g[k]=v end; g.offsetSign=sign; g.sideSign=sign; return g end
-- IA (indice 0) qui roule vers +z ; voisin (joueur, indice 1) à côté d'elle, côté gauche du repère de Perception.occupancy
-- (x négatif) ou droit (x positif), ou loin.
local function scene()
 local ai={index=0,valid=true,control=true,player=false,pit=false,inPitBox=false,offtrack=false,identity='ai',id='ai',name='ai',kmh=150,speed=41,aiLevel=1,aiAggression=0.5,
  damageBody=0,damageSuspension=0,engineLife=K.engineLifeNew,x=0,z=0,lx=0,lz=1,length=4.5,spline=0.5,splineValid=true}
 local nb={index=1,valid=true,control=false,player=true,pit=false,inPitBox=false,offtrack=false,identity='me',id='me',name='me',kmh=150,speed=41,aiLevel=1,aiAggression=0.5,
  damageBody=0,damageSuspension=0,engineLife=K.engineLifeNew,x=0,z=1000,lx=0,lz=1,length=4.5,spline=0.6,splineValid=true}
 return {count=2,online=false,replay=false,paused=false,session=0,cars={ai,nb}},ai,nb
end
local function command(active,offset)
 return {active=active,offset=offset,level=1,aggression=0.5,caution=1,brake=0,speedLimit=K.unlimitedSpeed,yellowLimit=K.unlimitedSpeed,stopHold=false,recover=false,flashEvent=0,
  rulePit=false,pitHold=false,pitCompound=-1,pitVisit=0,scPark=false,parkReason='sc',scSpeed=K.unlimitedSpeed,mistakeId=0,fuelTarget=-1,fuelLaps=0,fuelSet=-1,pitRepair=false,
  startDelay=-1,startDelayFor='',levelScale=1,throttleLimit=1,wearId=0,levelOwned=false,aggressionOwned=false,cautionOwned=false}
end
-- Une image dans l'ordre du fichier d'entrée : restitution en attente, puis commandes.
local function step(a,frame,cmds,g,t) A.restore(a,frame,true,t); A.apply(a,frame,cmds,g,t) end

-- T constat 1 (décision du pilote du 24 novembre) : un décalage écrit sous le sens 1, puis le sens devenu -1 (nouvelle
-- mesure) pendant que l'IA est hors piste : à son retour, le côté du retour est jugé avec le sens d'écriture (gardé
-- tant qu'une voiture y est, rendu ensuite) ; même chose après le point de reprise (rechargement) ; tour de décélération
-- écrit lui aussi avec son sens ; ligne d'une version plus ancienne (sans la colonne) : sens courant.
tests.LOCK_OFFSET_WRITTEN_SIGN_APPLIER_205=function()
 local a,offsets,stored=bench(); local frame,ai,nb=scene(); local g1,g2=gOf(1),gOf(-1)
 local t=0; local function tick(g,cmd) t=t+1/60; step(a,frame,{cmd,command(false,0)},g,t) end
 for _=1,3 do tick(g1,command(true,0.4)) end
 local s=a.cars[1]
 assert(offsets[0]==0.4 and s.offset==0.4,'scene: offset written under sign 1 ('..tostring(offsets[0])..')')
 -- Hors piste, puis sens changé : décalage gardé par AC, applicateur au sens -1.
 ai.offtrack=true; for _=1,3 do tick(g2,command(false,0)) end
 assert(a.offsetSign==-1 and offsets[0]==0.4,'scene: off the track, sign now -1, offset held')
 A.checkpoint(a,frame,true); local row=stored['humanai:recovery']
 -- Retour en piste, voisin du côté du retour à 0 (canonique +0,4 : gauche) : gardé ; voisin parti : rendu.
 local function rejoin(x,app,label)
  ai.offtrack=false
  for _=1,30 do nb.x=x; nb.z=0; nb.spline=0.5; t=t+1/60; step(app,frame,{command(false,0),command(false,0)},g2,t)
   assert(offsets[0]==0.4,label..': offset given back towards the car alongside (side judged with the current sign)') end
  nb.z=1000; nb.spline=0.6; t=t+1/60; step(app,frame,{command(false,0),command(false,0)},g2,t)
  assert(offsets[0]==0 and not app.cars[1].owned,label..': offset not given back once the side is free ('..tostring(offsets[0])..')')
 end
 rejoin(-2.5,a,'written sign')
 -- Point de reprise : sens d'écriture relu par une nouvelle instance.
 local b=A.new(); assert(A.access(b)); b.note=a.note; stored['humanai:recovery']=row; A.recover(b,frame)
 assert(b.cars[1].owned and b.cars[1].offset==0.4 and b.cars[1].offsetSign==1,'written sign not read back from the checkpoint: '..tostring(b.cars[1].offsetSign))
 offsets[0]=0.4; ai.offtrack=true; t=t+1/60; step(b,frame,{command(false,0),command(false,0)},g2,t)
 rejoin(-2.5,b,'after a reload')
 -- Tour de décélération : écrit avec le sens du moment, gardé.
 local c=A.new(); assert(A.access(c)); c.note=a.note
 local cool={cars={}}; for i=1,K.maxCars do cool.cars[i]={on=false,cap=0,offset=0} end
 cool.cars[1]={on=true,cap=120,offset=0.3}
 A.cooldown(c,frame,cool,g1,t)
 assert(offsets[0]==0.3 and c.cars[1].offsetSign==1,'cool-down offset not marked with its sign: '..tostring(c.cars[1].offsetSign))
 -- Ligne d'une version plus ancienne (19 colonnes) : sens inconnu, la restitution prend le sens courant (-1 : canonique
 -- -0,4, voisin à droite gardé).
 stored['humanai:recovery']='0\n1,ai,1,0.5,0.4,0,0,0,0,0,0,0,0,0,0,0,0,-1,0'
 local d=A.new(); assert(A.access(d)); d.note=a.note; A.recover(d,frame)
 assert(d.cars[1].owned and d.cars[1].offset==0.4 and d.cars[1].offsetSign==nil,'older row: sign unknown ('..tostring(d.cars[1].offsetSign)..')')
 offsets[0]=0.4; ai.offtrack=true; t=t+1/60; step(d,frame,{command(false,0),command(false,0)},g2,t)
 rejoin(2.5,d,'older row, current sign')
end
return tests
