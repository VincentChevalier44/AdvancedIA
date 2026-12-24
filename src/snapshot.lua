local U=require('src/util')
local K=require('src/config').K
local TrackFile=require('src/trackfile') -- Beta 1.61 : clé des fichiers par circuit
local M={power=require('src/f1timing'),tyreRules=require('src/tyrepolicy')}
local function hexByte(c) return string.format('%02x',string.byte(c)) end
-- Beta 1.60 (lot 3) : Content Manager écrit le niveau et l'agressivité de la liste des engagés à la fin du nom du pilote
-- (« G. Tsaknis (100%, 100%) », parfois coupé par AC : « P. Müller (100% »). L'app applique ensuite ses propres valeurs :
-- ce suffixe est faux. Nom sans ce suffixe, ou nil s'il n'en porte pas (nom laissé tel quel).
-- 2.0.6 v (rapport d'un joueur du 25 novembre) : aussi le niveau seul, complet (« Pilote (87%) »), nombre qui suit le
-- niveau écrit par l'app ; second retour vrai pour cette forme et pour un suffixe coupé par AC (« Pilote (87% »,
-- « Pilote (8 ») : identité faite du nom sans ce suffixe ; forme complète à deux valeurs : faux (nom brut).
local function stripName(name)
 -- Relecture (N4) : suffixe de Content Manager seulement après une espace (« Team(2) » reste un nom).
 local base=name:match('^(.-)%s+%(%d+%%,%s*%d+%%%)$')
 local single=false
 if not base then base=name:match('^(.-)%s+%(%d+%%%)$'); single=base~=nil end
 if not base then base=name:match('^(.-)%s+%(%d[%d%%,%s]*$'); single=base~=nil end
 if base and base~='' then return base,single end
 return nil,false
end
-- Beta 1.57 (Ved, Overtake : CSP 0.3.0-preview212, « en ligne » hors connexion) : une version de CSP plus ancienne n'a
-- pas tous les champs d'ac.getSim() et d'ac.getCar() ; lire un champ absent d'une structure FFI lève une erreur, et un
-- seul champ absent faisait échouer toute la lecture (session suspendue pour toujours, voitures jamais lues). Au premier
-- échec, chaque champ connu est essayé une fois sous protection ; les absents sont retenus pour tout le lancement et lus
-- ensuite comme absents (valeur neutre) par une vue de la structure, sans protection à chaque image. Version complète :
-- aucune vue, lecture directe comme avant.
local simFields={'isOnlineRace','isAltOnlineRace','isReplayActive','isReplayOnlyMode','isPaused','isInMainMenu','isSessionStarted',
 'isSessionFinished','raceSessionType','currentSessionIndex','trackLengthM','currentSessionTime','gameTime','timeToSessionStart',
 'sessionTimeLeft','rainWetness','rainIntensity','rainWater','carsCount','pitsSpeedLimit','raceFlagType','pitWindowStartTime',
 'pitWindowEndTime','time','leaderLapCount','fuelConsumptionRate','mechanicalDamageRate'}
local carFields={'position','look','speedKmh','side','isConnected','isActive','isUserControlled','isAIControlled','isRemote',
 'physicsAvailable','isInPit','isInPitlane','compoundIndex','isAIUsingRainTyres','drsPresent','drsAvailable','drsActive',
 'currentPenaltyType','currentPenaltyParameter','fuel','maxFuel','fuelPerLap','wheelsOutside','splinePosition','lapCount',
 'isLapValid','currentSector','lapTimeMs','bestLapTimeMs','previousLapTimeMs','brake','gas','aiLevel','aiAggression','velocity',
 'isRaceFinished','racePosition','highBeams','headlightsActive','lowBeams','flashingLightsActive','hornActive','aabbSize','wheels','waterTemperature','kersCharge'}
-- Beta 1.59 : champ du journal détaillé seulement (demande d'arrêt d'AC), hors de la liste des champs des voitures.
local requestingKnown=nil
local function readRequesting(raw) return raw.isRequestingPitStop end
local function requestingPit(raw)
 if requestingKnown==nil then local ok,value=pcall(readRequesting,raw); requestingKnown=ok; return ok and value==true end
 return requestingKnown and raw.isRequestingPitStop==true
end
-- 2.0.6 x (passe 22, course du 27 novembre : IA endommagées à 30 km/h pendant des minutes, sans limite de l'app ;
-- décision du pilote du 27 novembre, diagnostic d'abord) : retraite de l'IA par CSP (isRetired), lue sous protection une
-- seule fois par lancement, comme isRequestingPitStop, et seulement pour une IA surveillée par le moteur (lente) ; champ
-- illisible ou absent : nil (le journal dit « indisponible »).
-- 2.0.8-test2h12 (diagnostic des moteurs d'IA) : vie du moteur, régime et limiteur lus avec les lectures lentes (toutes
-- les SLOW.period s par IA), chacun sous protection : champ absent ou illisible (CSP ancien), vie -1 (diagnostic muet),
-- régime et limiteur 0 ; la lecture de la voiture reste intacte.
local function readLife(a,raw) a.engineLeft=U.number(raw.engineLifeLeft,0,1e6,-1) end
local function readRpm(a,raw) a.rpm=U.number(raw.rpm,0,100000,0) end
local function readLimiter(a,raw) a.rpmLimiter=U.number(raw.rpmLimiter,0,100000,0) end
local function engineDiagRead(a,raw)
 if not pcall(readLife,a,raw) then a.engineLeft=-1 end
 if not pcall(readRpm,a,raw) then a.rpm=0 end
 if not pcall(readLimiter,a,raw) then a.rpmLimiter=0 end
end
local retiredKnown=nil
local function readRetired(raw) return raw.isRetired end
local function cspRetired(raw)
 if retiredKnown==nil then local ok,value=pcall(readRetired,raw); retiredKnown=ok and type(value)=='boolean'; if retiredKnown then return value end; return nil end
 if not retiredKnown then return nil end
 return raw.isRetired==true
end
-- Sans eux, rien à lire de la session : une vraie erreur de lecture (garde « online », genre « read »).
local essentialSim={'carsCount','currentSessionIndex','isOnlineRace','isReplayActive','isPaused'}
local safe={}
local function fieldOf(raw,name) return raw[name] end
local function viewMeta(kind) return {__index=function(t,k) if safe[kind].missing[k] then return nil end return rawget(t,'raw')[k] end} end
-- État par structure : champs absents (ensemble et liste), vue active, essai déjà fait ; vues réutilisées.
function M.resetFields()
 safe.sim={missing={},list={},on=false,probed=false}; safe.car={missing={},list={},on=false,probed=false}
 safe.simView=setmetatable({},viewMeta('sim')); safe.carViews={}; safe.carMeta=viewMeta('car'); safe.serial=(safe.serial or 0)+1
end
M.resetFields()
-- Champs essayés une fois : vrai si un nouveau champ absent a été trouvé (la vue s'active).
local function probe(kind,raw,names)
 local st=safe[kind]; local found=false
 st.probed=true
 for _,name in ipairs(names) do
  if not st.missing[name] and not pcall(fieldOf,raw,name) then st.missing[name]=true; st.list[#st.list+1]=name; found=true end
 end
 if found then st.on=true; safe.serial=safe.serial+1 end
 return found
end
local function simGet()
 local r=ac.getSim()
 if r~=nil and safe.sim.on then safe.simView.raw=r; return safe.simView end
 return r
end
local function carGet(index)
 local raw=ac.getCar(index)
 if raw==nil or not safe.car.on then return raw end
 local view=safe.carViews[index]
 if not view then view=setmetatable({},safe.carMeta); safe.carViews[index]=view end
 view.raw=raw
 return view
end
-- Champs absents pour le journal et le diagnostic ; numéro de version de la liste (changé à chaque nouveau champ).
-- Champ absent de certaines versions de CSP : lu sous protection, sans fermeture créée à chaque image.
local function collidedWith(raw) return raw.collidedWith end
-- Dégâts d'une IA à son emplacement (Beta 1.20) : carrosserie (somme des quatre côtés, km/h), suspension la plus
-- touchée (0 à 1), vie du moteur (1000 : neuf) ; réparation faite par AC lui-même (journal). Lus sous protection.
-- Carrosserie, suspension, moteur, boîte : une seule lecture pour les IA et le joueur (aucune table créée).
local function damageValues(raw)
 local d,sd=raw.damage,raw.suspensionDamage
 return d and U.number(d[0],0,1000,0)+U.number(d[1],0,1000,0)+U.number(d[2],0,1000,0)+U.number(d[3],0,1000,0) or 0,
  sd and math.max(U.number(sd[0],0,1,0),U.number(sd[1],0,1,0),U.number(sd[2],0,1,0),U.number(sd[3],0,1,0)) or 0,
  U.number(raw.engineLifeLeft,0,K.engineLifeNew,K.engineLifeNew),U.number(raw.gearboxDamage,0,1,0)
end
-- 2.0.6 (passe 35b) : service d'AC à l'emplacement (plein, pneus : isRefueling, isChangingTyres), lu à part comme la
-- demande d'arrêt, essayé une seule fois par lancement, seulement pour une IA à son emplacement ; vrai (ou nombre non
-- nul) : en cours ; illisible ou absent : faux (src/runs.lua n'attend alors que la réparation d'AC, a.repairingNative).
local serviceKnown=nil
local function readService(raw) return raw.isRefueling,raw.isChangingTyres end
local function serving(v) return v==true or type(v)=='number' and v~=0 end
local function nativeService(raw)
 if serviceKnown==false then return false,false end
 local ok,fuel,tyres=pcall(readService,raw)
 if serviceKnown==nil then serviceKnown=ok end
 return ok and (serving(fuel) or serving(tyres)),ok and serving(tyres)
end
local function lastValid(raw) return raw.isLastLapValid end
local function sizeRead(a)
 local size=carGet(a.index).aabbSize
 a.lengthKnown=size~=nil and U.finite(size.z) and size.z>=K.minLength and size.z<=K.maxLength
 a.length=a.lengthKnown and size.z or K.length
 a.width=size and U.finite(size.x) and size.x>=K.minWidth and size.x<=K.maxWidth and size.x or K.width
end
local function damageRead(a,raw)
 a.damageBody,a.damageSuspension,a.engineLife,a.damageGearbox=damageValues(raw); a.repairingNative=raw.isRepairing==true
end
-- Dégâts du joueur (Beta 1.32, drapeau noir à disque orange) : rangés à part (ceux des IA ne sont lus qu'à leur
-- emplacement), avec le taux de dégâts mécaniques de la session (0 : dégâts désactivés).
local function playerDamage(s,a)
 local raw=carGet(a.index)
 s.playerBody,s.playerSuspension,s.playerEngine,s.playerGearbox=damageValues(raw)
 local blown=false; local wheels=raw.wheels
 if wheels then for w=0,3 do local wheel=wheels[w]; if wheel and wheel.isBlown==true then blown=true end end end
 s.playerBlown=blown; s.damageRate=U.number(simGet().mechanicalDamageRate,0,1000,1); s.playerDamageSlot=a.slot
end
local function consumption(index)
 local ini=ac.INIConfig.carData(index,'fuel_cons.ini')
 return ini and ini:get('FUEL_EVAL','KM_PER_LITER',0) or 0
end
function M.new()
 local s={readConsumption=consumption,cars={},count=0,player=0,errors=0,invalid=0,track='',layout='',trackKey='',trackName='',patch='',conflict='',metaAt=-1,session=-1,
  online=true,onlineKind='',readError='',missingSim='',missingCar='',replay=false,paused=false,menu=false,started=false,finished=false,length=0,time=0,startIn=0,left=0,wet=0,rain=0,water=0,type=1,stamp=-1,configType=0,configTrackDay=false,configSession=-1,
  flag=0,fuelRate=1,pitWindowStart=0,pitWindowEnd=0,simTime=0,sessionLaps=0,sessionMinutes=0,timedRace=false,extraLap=false,leaderLaps=0,
  playerDamageSlot=0,playerDamageAt=-1,playerBody=0,playerSuspension=0,playerEngine=1000,playerGearbox=0,playerBlown=false,damageRate=1}
 for i=1,K.maxCars do s.cars[i]={slot=i,index=i-1,valid=false,control=false,player=false,pit=false,offtrack=false,
 x=0,y=0,z=0,lx=0,lz=1,speed=0,kmh=0,yaw=0,corner=1,cornerYaw=1,spline=0,splineValid=false,lap=0,lapValid=false,
 length=K.length,width=K.width,brake=0,gas=0,gear=0,rpm=0,rpmLimiter=0,engineLeft=-1,aiLevel=1,aiAggression=0.5,stopped=0,slip=0,leftWidth=0,rightWidth=0,leftScale=1,rightScale=1,leftAhead=0,rightAhead=0,leftAhead2=0,rightAhead2=0,trackLat=0,trackLatValid=false,trackLatAge=math.huge,
 highBeams=false,headlightsActive=false,lowBeams=false,flashingLightsActive=false,hornActive=false,
 id='',name='',skin='',skinKnown=false,skinSafety=false,position=0,teleport=false,previousX=0,previousZ=0,initialized=false} end
 return s
end
local function vector(v) return v and U.finite(v.x) and U.finite(v.z) and math.abs(v.x)<10000000 and math.abs(v.z)<10000000 end
-- Point de la trajectoire IA (maintien de ligne au départ), alloué une fois.
local laneVec
local function laneProbe()
 if laneVec==nil then local ok,v=pcall(function() return vec3() end); laneVec=ok and v or false end
 return laneVec
end
-- Beta 1.64, lot 1 : essieux et rétroviseur d'une voiture (m le long du cap, depuis sa position) : essieux pris sur la
-- position des roues (raw.wheels), rétroviseur K.duelMirrorLead m devant les yeux du pilote (raw.driverEyesPosition,
-- estimation déclarée), sinon à K.duelMirrorShare de l'empattement derrière l'essieu avant. Valeurs invraisemblables :
-- géométrie inconnue (règle du nez). Lu avec les métadonnées tant que la géométrie de cette voiture est inconnue.
local along={0,0,0,0}
local function axleRead(a)
 local raw=carGet(a.index)
 local pos,look,w=raw.position,raw.look,raw.wheels
 if not (vector(pos) and vector(look) and w) then return end
 local n=math.sqrt(look.x*look.x+look.z*look.z); if n<0.1 then return end
 local lx,lz=look.x/n,look.z/n; local px,pz=pos.x,pos.z
 for k=0,3 do
  local wheel=w[k]; local p=wheel and wheel.position
  if not vector(p) then return end
  along[k+1]=(p.x-px)*lx+(p.z-pz)*lz
 end
 local f,r=(along[1]+along[2])*0.5,(along[3]+along[4])*0.5; local base=f-r
 if not (U.finite(f) and U.finite(r)) or base<K.duelBaseMin or base>K.duelBaseMax or math.abs(f)>a.length or math.abs(r)>a.length then return end
 local eyes=raw.driverEyesPosition; local m=eyes and U.finite(eyes.z) and eyes.z+K.duelMirrorLead or nil
 a.mirrorEstimated=not m or m<=r or m>=f
 if a.mirrorEstimated then m=f-K.duelMirrorShare*base end
 a.axleFront=f; a.axleRear=r; a.mirror=m; a.axleKnown=true
end
M.axleRead=axleRead
-- Beta 1.59.1 : longueur du circuit de la lecture en cours (sens de la piste d'une voiture lente).
local trackLength=0
-- Beta 1.63 (coût, AUDIT_FPS cause 2) : largeurs de la piste (ac.getTrackAISplineSides) gardées par circuit dans une
-- table à pas d'un mètre (WIDTHS.maxBins points au plus : pas plus grand sur un très long circuit), remplie à la
-- demande puis interpolée entre les deux points voisins ; écart avec une lecture directe négligeable. Point illisible :
-- lecture directe, comme avant. Table oubliée quand la longueur du circuit change.
local WIDTHS={length=0,fn=nil,bins=0,step=1,maxBins=30000,L={},R={},ok={},direct=0,reads=0,EL=nil,ER=nil,eff=false,fill=0,bad=false,check='',checkShare=0,checkTotal=0}
M.WIDTHS=WIDTHS
local function widthPoint(b)
 local st=WIDTHS.ok[b]
 if st==nil then
  local good,sides=pcall(ac.getTrackAISplineSides,(b-1)/WIDTHS.bins); WIDTHS.reads=WIDTHS.reads+1
  if good and sides then WIDTHS.L[b]=U.number(sides.x,0,100,0); WIDTHS.R[b]=U.number(sides.y,0,100,0); st=true else st=false end
  WIDTHS.ok[b]=st
 end
 return st
end
-- Largeurs gauche et droite à la position spline (0..1) ; nil, nil si la table ne peut pas servir.
local function sidesAt(spline)
 if trackLength<=0 then return nil,nil end
 -- Fonction de CSP remplacée (bancs d'essai) : table refaite.
 -- Circuit ou fonction de lecture changés : table refaite d'abord (bornes oubliées).
 if WIDTHS.length~=trackLength or WIDTHS.fn~=ac.getTrackAISplineSides then
  WIDTHS.length=trackLength; WIDTHS.fn=ac.getTrackAISplineSides; WIDTHS.bins=math.min(WIDTHS.maxBins,math.max(1,math.floor(trackLength+0.5))); WIDTHS.step=trackLength/WIDTHS.bins
  WIDTHS.L={}; WIDTHS.R={}; WIDTHS.ok={}; WIDTHS.EL=nil; WIDTHS.ER=nil; WIDTHS.eff=false; WIDTHS.fill=0; WIDTHS.bad=false; WIDTHS.check=''; WIDTHS.checkShare=0; WIDTHS.checkTotal=0
 end
 local n=WIDTHS.bins
 local x=(spline%1)*n; local b0=math.floor(x); local f=x-b0
 local i0=b0%n+1; local i1=(b0+1)%n+1
 if not widthPoint(i0) or not widthPoint(i1) then return nil,nil end
 local L,R=WIDTHS.L,WIDTHS.R
 local l,r=L[i0]+(L[i1]-L[i0])*f,R[i0]+(R[i1]-R[i0])*f
 -- 2.0.7 (K.sideCap) : largeurs bornées aux marches (calculées une fois la table pleine), puis largeurs annoncées.
 local EL,ER=WIDTHS.EL,WIDTHS.ER
 if K.sideCap and WIDTHS.eff and EL then return EL[i0]+(EL[i1]-EL[i0])*f,ER[i0]+(ER[i1]-ER[i0])*f,l,r end
 return l,r,l,r
end
M.sidesAtTest=function(spline,length) local keep=trackLength; trackLength=length; local l,r=sidesAt(spline); trackLength=keep; return l,r end
local function readSides(spline)
 local l,r,rl,rr=sidesAt(spline)
 if l then return l,r,rl,rr end
 WIDTHS.direct=WIDTHS.direct+1
 local ok,sides=pcall(ac.getTrackAISplineSides,spline)
 if ok and sides then local x,y=U.number(sides.x,0,100,0),U.number(sides.y,0,100,0); return x,y,x,y end
 return 0,0,0,0
end
-- 2.0.7 (K.sideCap, décision du pilote du 3 décembre) : largeur annoncée qui fait une marche (entrée des stands comptée
-- dans la largeur de certains circuits) : bornée à la largeur d'avant la marche, qui regagne K.sideGrow m par m jusqu'à
-- rejoindre l'annoncée. Marche : plus de K.sideStep m gagnés sur K.sideStepRun m au plus, et tenue K.sideStepHold m
-- (les points de sa rampe déjà passés sont bornés aussi).
-- Deux tours de calcul : une borne ouverte en fin de tour se poursuit au début du suivant.
-- Incrementally limit sudden widening (pit walls, junctions). The original
-- two complete scans could cost an entire frame on the Nordschleife. Widths
-- lie in [0,100] m. Even a cap starting at zero can therefore affect at
-- most ceil(100 / growth) subsequent samples before it expires.
local function capSide(W,n,step,first,last,E,cap,run,hold)
 for b=first,last do
  local w=W[b]; local low=w
  for d=1,run do local v=W[(b-1-d)%n+1]; if v<low then low=v end end
  if w-low>K.sideStep then
   local held=true
   for d=1,hold-1 do if W[(b-1+d)%n+1]-low<=K.sideStep then held=false; break end end
   if held then
    cap=cap and math.min(cap,low) or low
    if E then
     for d=1,run-1 do local j=(b-1-d)%n+1; if E[j] and E[j]>cap then E[j]=cap end end
    end
   end
  end
  if cap then cap=cap+K.sideGrow*step; if cap>=w then cap=nil end end
  if E then E[b]=cap and math.min(cap,w) or w end
 end
 return cap
end

-- 2.2.0 (alerte sur la largeur de la ligne des IA, une fois le tour entier lu) : 'default' quand les deux côtés valent
-- K.sideDefaultWidth m (1,5 m, fichier de ligne sans bords) sur au moins K.sideDefaultShare du tour ; 'wide' quand la
-- médiane de bord à bord dépasse K.sideWideTotal m ; '' sinon. Les IA se décalent dans ces bords : défaut du circuit.
function M.sideCheck(w)
 local n=w.bins
 if n<=1 then w.check=''; return w.check end
 -- Médiane par paliers de 0,5 m (0 à 200 m) : une seule passe, sans tri de tout le tour.
 local same,hist=0,{}
 for k=0,400 do hist[k]=0 end
 for b=1,n do
  local l,r=w.L[b] or 0,w.R[b] or 0
  if math.abs(l-K.sideDefaultWidth)<=K.sideDefaultTol and math.abs(r-K.sideDefaultWidth)<=K.sideDefaultTol then same=same+1 end
  local k=math.max(0,math.min(400,math.floor((l+r)*2)))
  hist[k]=hist[k]+1
 end
 local half,acc,median=(n+1)/2,0,0
 for k=0,400 do acc=acc+hist[k]; if acc>=half then median=k/2; break end end
 w.checkShare=same/n; w.checkTotal=median
 w.check=w.checkShare>=K.sideDefaultShare and 'default' or w.checkTotal>K.sideWideTotal and 'wide' or ''
 return w.check
end
-- Table remplie en fond (K.sideFillPerFrame points par image) ; bornes calculées une fois pleine. Point illisible :
-- aucune borne (largeurs annoncées, comme avant).
local function sideFill()
 if not K.sideCap or trackLength<=0 or not ac.getTrackAISplineSides then return end
 local w=WIDTHS
 if w.length~=trackLength or w.fn~=ac.getTrackAISplineSides then sidesAt(0) end
 if w.eff then return end
 if w.bad then
  w.retry=w.retry-1
  if w.retry>0 then return end
  w.bad=false; w.ok[w.retryBin]=nil
 end
 local n,step=w.bins,w.step
 if n<=1 then return end
 local b=w.fill
 if b==0 then
  w.run=math.max(1,math.floor(K.sideStepRun/step+0.5))
  w.hold=math.max(1,math.floor(K.sideStepHold/step+0.5))
  w.head=math.min(n,math.max(2,w.hold))
  local reach=K.sideGrow>0 and math.ceil(100/(K.sideGrow*step))+2 or n
  w.tail=reach+w.run
  if w.head+w.tail>=n then w.tail=0 end
  w.done=0; w.EL=nil; w.ER=nil
 end
 local stop=math.min(n,b+K.sideFillPerFrame)
 -- Read both sides of the seam first, then advance only as far as the
 -- forward lookahead permits. Each native sample is still read just once.
 while b<stop do
  b=b+1
  local k=b<=w.head and b or b<=w.head+w.tail and n-w.tail+(b-w.head) or b-w.tail
  if not widthPoint(k) then
   w.fill=b-1; w.bad=true; w.retry=120; w.retryBin=k
   return
  end
 end
 w.fill=b
 if not w.EL then
  if w.tail==0 and b<n or b<w.head+w.tail then return end
  w.EL={}; w.ER={}
  local first=w.tail==0 and 1 or n-w.tail+1+w.run
  w.capL=capSide(w.L,n,step,first,n,nil,nil,w.run,w.hold)
  w.capR=capSide(w.R,n,step,first,n,nil,nil,w.run,w.hold)
 end
 local last=b==n and n or b-w.tail-w.hold+1
 if last>w.done then
  w.capL=capSide(w.L,n,step,w.done+1,last,w.EL,w.capL,w.run,w.hold)
  w.capR=capSide(w.R,n,step,w.done+1,last,w.ER,w.capR,w.run,w.hold)
  w.done=last
 end
 w.eff=w.done==n
 if w.eff then M.sideCheck(w) end
end
M.sideFill=sideFill
-- Part du décalage écrit gardée d'un côté : largeur bornée sur largeur annoncée, ici et un peu devant (la plus petite).
local function sideScale(e,raw,en,rawn)
 local k=1
 if raw>0 and e<raw then k=e/raw end
 if en and rawn and rawn>0 and en<rawn and en/rawn<k then k=en/rawn end
 return k
end
-- Parts gardées gauche et droite d'une voiture à la position spline roulant à speed m/s (largeurs bornées l, r et
-- annoncées rl, rr à sa position) : 1, 1 sans bornes.
local function sideScales(spline,speed,l,r,rl,rr)
 if not (K.sideCap and WIDTHS.eff and trackLength>0) then return 1,1 end
 local d=(speed or 0)*K.sideNearTime
 local nl,nr,nrl,nrr
 if d>=K.sideNearMin then nl,nr,nrl,nrr=sidesAt((spline+d/trackLength)%1) end
 return sideScale(l,rl,nl,nrl),sideScale(r,rr,nr,nrr)
end
-- Bancs d'essai (tests/review207b.lua) : remplissage en fond et parts gardées sur un circuit de longueur length.
M.sideFillTest=function(length,frames) local keep=trackLength; trackLength=length; for _=1,frames do sideFill() end; trackLength=keep end
M.sideScalesTest=function(spline,speed,length)
 local keep=trackLength; trackLength=length
 local l,r,rl,rr=sidesAt(spline); local ls,rs=1,1
 if l then ls,rs=sideScales(spline,speed,l,r,rl,rr) end
 trackLength=keep; return ls,rs,l,r,rl,rr
end
-- Beta 1.60 : jugement des collisions en service pour la lecture en cours (écart latéral de toutes les voitures).
local blameWanted=false
-- Affinage 1.62 (coût, AUDIT_FPS cause 1) : sens latéral de la voiture (raw.side, une référence cdata par voiture) lu
-- seulement quand l'hôte en a besoin (recherche ou mesure du sens latéral, src/calibration.lua) ; vrai par défaut.
M.sideWanted=true
local sideWanted=true
-- Affinage 1.62 (coût) : collision lue sous protection une seule fois par lancement (comme isRequestingPitStop) ; ensuite
-- lecture directe, ou valeur neutre sur un CSP sans ce champ.
local collidedKnown=nil
local function collidedValue(raw)
 if collidedKnown==nil then local ok,value=pcall(collidedWith,raw); collidedKnown=ok; return ok and value or nil end
 return collidedKnown and raw.collidedWith or nil
end
-- Beta 1.63 (coût, AUDIT_FPS cause 1d) : champs lents des IA (gomme, carburant, meilleur et dernier tour) relus
-- SLOW.period s au plus tard, décalés d'une voiture à l'autre ; aussitôt au changement de tour, dans la voie des stands,
-- pour le joueur et pour une voiture non pilotée par l'IA (valeurs d'avant gardées entre deux). Pneus pluie, arrivée et
-- place restent lus à chaque image (ils changent sans changement de tour ni passage aux stands).
local SLOW={period=0.1,groups=6}
M.SLOW=SLOW
local function readCar(a,index,dt,lane)
 a.valid=false; a.control=false; a.player=false; a.teleport=false; a.absent=false
 local raw=carGet(index)
 -- Champs vectoriels lus une fois : chaque lecture d'un champ structuré d'une cdata crée une référence (déchet).
 local position,look=raw and raw.position,raw and raw.look
 -- Affinage 1.62 (coût) : chaque champ lu une seule fois par image (avant : vitesse lue cinq fois, roues hors piste,
 -- spline, tours… plusieurs fois) ; valeurs et ordre des tests inchangés.
 local kmh=raw and raw.speedKmh
 if not raw or not vector(position) or not vector(look) or not U.finite(kmh) then return false end
 local norm=math.sqrt(look.x*look.x+look.z*look.z)
 if norm<0.1 or kmh<0 or kmh>1000 then return false end
 local x,z=position.x,position.z
 -- Relecture du lot 3 (S10) : une image très longue n'est pas une téléportation : saut d'au moins 1,5 fois le chemin
 -- parcouru à la vitesse lue pendant dt (une voiture lancée à 300 km/h fait 8 m en 0,1 s).
 local jump=math.max(K.teleport,K.teleportPath*kmh/3.6*(dt or 0))
 local moved=(x-a.previousX)^2+(z-a.previousZ)^2
 a.teleport=a.initialized and moved>jump*jump; a.moved2=a.initialized and moved or 0 -- 2.0.8 (relecture t3) : saut relu par Engine.skipPasses
 a.previousX=x; a.previousZ=z; a.x=x; a.z=z; a.y=U.number(position.y,-10000,10000,0)
 local lx,lz=look.x/norm,look.z/norm; local yaw=math.atan2(lx,lz)
 local angular=a.initialized and U.wrap(yaw-a.yaw)/math.max(0.001,dt) or 0
 a.yawRate=U.ema(a.yawRate or 0,angular,dt,K.yawTau); a.yaw=yaw; a.lx=lx; a.lz=lz
 -- 2.0.4 : pente du cap (recalage exact sur la grille, src/grid.lua).
 local ly=U.number(look.y,-1000,1000,0); a.ly=U.clamp(ly/math.max(1e-6,math.sqrt(look.x*look.x+ly*ly+look.z*look.z)),-1,1)
 if sideWanted then
  local side=raw.side
  a.sideDot=side and U.finite(side.x) and U.finite(side.z) and (-side.x*lz+side.z*lx) or 0
 else a.sideDot=0 end
 a.kmh=kmh; a.speed=U.ema(a.speed,kmh/3.6,dt,K.speedTau)
 if not a.initialized or a.teleport then a.speed=kmh/3.6; a.yawRate=0 end
 -- 2.0.6 i (relecture, tour 3) : voiture déconnectée ou absente (en ligne seulement, SDK : place vide du serveur) : non
 -- valable, mais lue sans erreur (pas comptée dans les données rejetées).
 a.initialized=true; a.absent=raw.isConnected==false or raw.isActive==false; a.valid=not a.absent
 local player=raw.isUserControlled==true
 a.player=player
 local control=raw.isAIControlled==true and not player and not raw.isRemote and raw.physicsAvailable~=false
 a.control=control
 a.autopilot=raw.isAIControlled==true and not raw.isRemote and raw.physicsAvailable~=false
 local inPit=raw.isInPit==true
 a.pit=inPit or raw.isInPitlane==true
 a.inPitBox=inPit
 -- Beta 1.58 : demande d'arrêt d'AC (journal détaillé, arrivée à l'emplacement). Beta 1.59 (relecture) : lue à part,
 -- essayée une seule fois par lancement : sur un CSP sans ce champ, elle n'envoie plus toutes les lectures des voitures par
 -- le chemin des champs absents.
 a.requestingPit=requestingPit(raw)
 if inPit then a.servingNative,a.changingTyres=nativeService(raw)
 else a.servingNative=false; a.changingTyres=false end
 local laps=raw.lapCount
 local slowAge=a.slowAge
 local slow=player or not control or a.pit or slowAge==nil or slowAge>=SLOW.period or laps~=a.slowLaps
 if slow then a.slowAge=slowAge==nil and SLOW.period*(index%SLOW.groups)/SLOW.groups or 0; a.slowLaps=laps
 else a.slowAge=slowAge+(dt or 0) end
 if slow then
  local compound=raw.compoundIndex
  a.compoundIndex=U.finite(compound) and compound>=0 and math.floor(compound) or nil
 end
 local rainTyres=raw.isAIUsingRainTyres
 a.nativeRainTyres=rainTyres==true
 a.currentTyreIsDry=a.compoundIndex~=nil and a.dryCompounds~=nil and a.dryCompounds[a.compoundIndex]==true
 -- DRS natif d'AC (zones du circuit, règle de la seconde) : seulement lu, pour le bip et le panneau du joueur.
 a.drsPresent=raw.drsPresent==true; a.drsAvailable=raw.drsAvailable==true; a.drsActive=raw.drsActive==true
 -- Pénalité native d'AC en cours (renseignée pour la voiture du joueur seulement) : reprise par le panneau.
 a.penaltyType=player and math.floor(U.number(raw.currentPenaltyType,0,16,0)) or 0
 a.penaltyParam=player and math.floor(U.number(raw.currentPenaltyParameter,-1,100000,0)) or 0
 -- Carburant (litres ; -1 inconnu) et estimation d'AC par tour (0 tant qu'elle n'est pas disponible). 2.2.0 (relecture du
 -- 22 déc.) : du joueur aussi, pour la ligne de session de l'overlay (jamais affiché avant).
 if control or player then
  if slow then a.fuel=U.number(raw.fuel,0,10000,-1); a.maxFuel=U.number(raw.maxFuel,0,10000,-1); a.fuelPerLap=U.number(raw.fuelPerLap,0,1000,0) end
 else a.fuel=-1; a.maxFuel=-1; a.fuelPerLap=0 end
 -- Dégâts lus seulement à l'emplacement ; un champ absent laisse la voiture valide, sans dégât connu.
 -- Beta 1.24 : aussi sur une IA lente ou arrêtée (voiture cassée à évacuer aussitôt).
 -- Beta 1.28 : aussi sur une IA anormalement lente surveillée par le moteur (diagnostic).
 if not (control and (inPit or kmh<K.damageReadSpeed or a.watchDamage or a.damageScan) and pcall(damageRead,a,raw)) then a.damageBody=0; a.damageSuspension=0; a.engineLife=K.engineLifeNew; a.repairingNative=false; a.damageGearbox=0 end
 a.cspRetired=false; if control and a.watchDamage==true then a.cspRetired=cspRetired(raw) end
 -- 2.0.6 (passe 35) : retraite de CSP lue aussi pour une IA dépannée qu'on attend en piste (src/engine.lua, M.towBack),
 -- dans un champ à part (a.cspRetired garde son sens : IA surveillée en piste, abandons oubliés à la course suivante).
 a.towRetired=nil; if control and a.towWatch==true then a.towRetired=cspRetired(raw) end
 a.nativeRainTyresKnown=type(rainTyres)=='boolean'
 local outside=raw.wheelsOutside
 local outsideOK=U.finite(outside)
 a.offtrack=not outsideOK or outside>2
 local spline=raw.splinePosition
 a.splineValid=U.finite(spline) and spline>=0 and spline<=1
 a.spline=a.splineValid and spline or 0
 a.lapValid=U.finite(laps) and laps>=0 and laps%1==0
 a.lap=a.lapValid and laps or 0
 -- Beta 1.42 : roues hors des limites (0 à 4), validité du tour en cours, secteur et temps du tour (sanctions des IA).
 -- Affinage 1.64 o1 : roues dehors lues aussi pour « erreur devant » (sortie large, 1 ou 2 roues dehors) ; 2.0.6 g
 -- (relecture) : une première affectation, réécrite ici sans lecture entre les deux, supprimée.
 a.wheelsOut=outsideOK and math.max(0,math.min(4,math.floor(outside))) or 0
 local sector=raw.currentSector
 a.lapNowValid=raw.isLapValid~=false; a.sector=U.finite(sector) and math.max(0,math.floor(sector)) or 0
 a.lapTimeMs=U.number(raw.lapTimeMs,0,1e9,0)
 -- Meilleur et dernier tour (Beta 1.25, overlay et récapitulatif de course), en secondes ; 0 : aucun.
 if slow then
  a.bestLap=U.number(raw.bestLapTimeMs,0,1e8,0)/1000
  a.lastLap=U.number(raw.previousLapTimeMs,0,1e8,0)/1000
  if a.lastValidityLap~=a.lap or a.lastValidityId~=a.identity then
   local ok,valid=pcall(lastValid,raw)
   a.lastLapValid=not ok or valid~=false
   a.lastValidityLap=a.lap; a.lastValidityId=a.identity
  end
 end
 -- Beta 1.52 : longueur et largeur (raw.aabbSize) lues avec les métadonnées (sizeRead, toutes les K.metaPeriod s),
 -- plus à chaque image.
 a.brake=U.number(raw.brake,0,1,0); a.gas=U.number(raw.gas,0,1,0)
 -- 2.0.8-test2g : rapport engagé (diagnostic des IA restées aux stands, src/engine.lua, M.towBack).
 a.gear=U.number(raw.gear,-1,20,0)
 -- 2.0.8-test2h12 (moteurs d'IA cassés sans choc sur les circuits urbains ; décision du pilote du 7 décembre : diagnostic
 -- d'abord) : vie du moteur, régime et limiteur des IA (src/damagepit.lua, M.engineDiag) ; -1 : vie inconnue.
 if not control then a.rpm=0; a.engineLeft=-1 elseif slow then engineDiagRead(a,raw) end
 a.aiLevel=U.number(raw.aiLevel,0,2,K.defaultLevel); a.aiAggression=U.number(raw.aiAggression,0,1,K.defaultAggression)
 a.stopped=0
 a.slip=0
 local velocity=raw.velocity
 a.verticalSpeed=velocity and U.number(velocity.y,-100,100,nil) or nil
 if vector(velocity) and a.speed>1 then a.slip=math.abs(U.wrap(math.atan2(velocity.x,velocity.z)-yaw))*180/math.pi end
 a.finished=raw.isRaceFinished==true
 -- Position au classement de la course (CSP) ; 0 si inconnue.
 local place=raw.racePosition
 a.position=U.finite(place) and place>=1 and math.floor(place) or 0
 local collided=collidedValue(raw)
 a.collided=U.finite(collided) and collided>=0
 -- Voiture touchée (Beta 1.24) : 0 = décor, sinon numéro de la voiture plus 1, soit sa case dans la liste.
 a.collidedWith=a.collided and math.floor(collided) or -1
 -- Affinage 1.62 (coût) : feux et klaxon lus pour le joueur seulement (et la première voiture, place du joueur quand un
 -- mode ne publie pas isUserControlled) : seuls lecteurs, l'apprentissage et l'appel de phares du joueur (src/flash.lua,
 -- src/engine.lua) ; les appels de phares entre IA sont commandés par l'app, jamais lus.
 if player or index==0 then
  a.highBeams=raw.highBeams==true; a.headlightsActive=raw.headlightsActive==true; a.lowBeams=raw.lowBeams==true
  a.flashingLightsActive=raw.flashingLightsActive==true; a.hornActive=raw.hornActive==true
 else a.highBeams=false; a.headlightsActive=false; a.lowBeams=false; a.flashingLightsActive=false; a.hornActive=false end
 a.leftWidth=0; a.rightWidth=0; a.leftScale=1; a.rightScale=1
 if a.splineValid and ac.getTrackAISplineSides then
  local rl,rr
  a.leftWidth,a.rightWidth,rl,rr=readSides(a.spline)
  -- 2.0.7 (K.sideCap) : largeurs bornées aux marches pour tout le jugement ; part gardée du décalage écrit (src/applier.lua)
  -- pour qu'il reste en mètres sur la largeur annoncée, ici et K.sideNearTime s devant à sa vitesse (au moins
  -- K.sideNearMin m ; à l'arrêt ou au pas, ici seulement : grille, voie lente).
  a.leftScale,a.rightScale=sideScales(a.spline,a.speed,a.leftWidth,a.rightWidth,rl,rr)
 end
 -- Beta 1.60 : largeurs K.reachLook1 et K.reachLook2 s plus loin (K.reachLookMin m au moins par pas), pour les IA
 -- pilotées : la borne de décalage du grand côté (src/director.lua, M.reachable) se referme avant que la trajectoire
 -- ne traverse la piste. Lecture manquée : 0, la borne reste celle d'avant.
 -- Relecture (coût) : relues toutes les K.reachLookPeriod s par voiture, décalées d'une voiture à l'autre (une image
 -- par indice, six groupes) ; la dernière lecture reste valable entre deux.
 if a.control and a.leftWidth>0 and a.rightWidth>0 and trackLength>0 then
  a.aheadAge=a.aheadAge==nil and K.reachLookPeriod-(index%6)*K.reachLookStagger or a.aheadAge+dt
  if a.aheadAge>=K.reachLookPeriod then
   a.aheadAge=0
   a.leftAhead=0; a.rightAhead=0; a.leftAhead2=0; a.rightAhead2=0
   local d1=math.max(a.speed*K.reachLook1,K.reachLookMin); local d2=math.max(a.speed*K.reachLook2,K.reachLookMin*2)
   a.leftAhead,a.rightAhead=readSides((a.spline+d1/trackLength)%1)
   a.leftAhead2,a.rightAhead2=readSides((a.spline+d2/trackLength)%1)
  end
 else a.leftAhead=0; a.rightAhead=0; a.leftAhead2=0; a.rightAhead2=0; a.aheadAge=nil end
 -- Écart à la trajectoire IA (m, repère latéral interne : positif à droite), lu seulement pendant le départ.
 a.splineLat=0; a.splineLatValid=false
 -- Beta 1.59.1 : voiture lente ou arrêtée hors des stands, dans toutes les sessions (src/incidents.lua) : distance à la
 -- trajectoire IA (m ; voiture arrêtée hors piste loin de la trajectoire, dégagée) et écart latéral selon le sens de la
 -- PISTE (m ; drapeau rouge, piste vraiment bloquée : l'écart du départ suit le cap de la voiture, faux pour une voiture
 -- en travers). Sens de la piste : second point K.lineAheadMeters m plus loin.
 local prevDist,prevDistValid,prevLat,prevLatValid=a.lineDist,a.lineDistValid,a.lineLat,a.lineLatValid
 a.lineDist=0; a.lineDistValid=false; a.lineLat=0; a.lineLatValid=false
 local slow=not a.pit and a.kmh<K.offLineKmh
 -- Beta 1.60 (relecture : deux lectures par voiture lente et par image, grille entière arrêtée avant les feux) : voiture
 -- qui n'a pas bougé de K.lineStill m depuis sa dernière lecture réussie : valeurs gardées, aucune lecture.
 local still=slow and prevDistValid==true and prevLatValid==true and a.lineX~=nil and math.abs(x-a.lineX)<K.lineStill and math.abs(z-a.lineZ)<K.lineStill
 if still then a.lineDist=prevDist; a.lineDistValid=true; a.lineLat=prevLat; a.lineLatValid=prevLatValid; slow=false end
 -- Beta 1.60 (relecture : le jugement des collisions lisait l'écart du départ, jamais mesuré hors du départ ni pour le
 -- joueur) : écart latéral selon le sens de la piste (a.trackLat, m) pour TOUTE voiture hors des stands, joueur
 -- compris, quand le jugement est en service (s.blameWanted, src/engine.lua) ; relu toutes les K.blameLatPeriod s par
 -- voiture, la dernière valeur restant valable entre deux lectures.
 local trackDue=false
 -- 2.0.8.1 d (B, src/director.lua rejoinThreat) : aussi toute voiture hors piste (plus de deux roues dehors), jugement des
 -- collisions coupé ou non.
 -- Voiture hors piste presque arrêtée : jamais relue (coût ; arrêtée : obstacle ordinaire, LINE_READ_CACHED_WHEN_STILL_160M2).
 if (blameWanted or a.offtrack and a.kmh>=K.rejoinThreatMinKmh*0.5) and not a.pit and a.splineValid then
  -- Relecture (coût) : premières lectures décalées d'une voiture à l'autre (une image par indice, six groupes).
  if a.trackLatAge==nil or a.trackLatAge==math.huge then a.trackLatAge=K.blameLatPeriod-(index%6)*K.reachLookStagger else a.trackLatAge=a.trackLatAge+dt end
  trackDue=a.trackLatAge>=K.blameLatPeriod
 else a.trackLatValid=false; a.trackLatAge=math.huge; a.trackLatRateValid=false end
 if (lane and a.control or slow or trackDue) and a.splineValid then
  local probe=laneProbe()
  if probe and pcall(ac.trackProgressToWorldCoordinateTo,a.spline,probe) and U.finite(probe.x) and U.finite(probe.z) then
   if lane and a.control then a.splineLat=(x-probe.x)*lz-(z-probe.z)*lx; a.splineLatValid=true end
   if slow or trackDue then
    local px,pz=probe.x,probe.z
    if slow then a.lineDist=math.sqrt((x-px)^2+(z-pz)^2); a.lineDistValid=true; a.lineX=x; a.lineZ=z end
    local step=trackLength and trackLength>0 and K.lineAheadMeters/trackLength or 0
    local lat=nil
    if step>0 and pcall(ac.trackProgressToWorldCoordinateTo,(a.spline+step)%1,probe) and U.finite(probe.x) and U.finite(probe.z) then
     local tx,tz=probe.x-px,probe.z-pz; local n=math.sqrt(tx*tx+tz*tz)
     if n>K.lineAheadMeters*0.5 and n<K.lineAheadMeters*2 then lat=((x-px)*tz-(z-pz)*tx)/n end
    end
    if slow and lat then a.lineLat=lat; a.lineLatValid=true end
    if trackDue then
     -- 2.0.8.1 d (B) : vitesse latérale dans le repère de la piste (m/s) entre deux lectures à moins de K.rejoinRateAge s.
     local age=a.trackLatAge
     a.trackLatRateValid=lat~=nil and a.trackLatValid==true and age>0 and age<=K.rejoinRateAge
     a.trackLatRate=a.trackLatRateValid and (lat-a.trackLat)/age or 0
     a.trackLatValid=lat~=nil; a.trackLat=lat or 0; a.trackLatAge=0
    end
   end
  elseif trackDue then a.trackLatValid=false; a.trackLatRateValid=false end
 end
 return a.valid
end
-- Beta 1.61 (tranche E, réglage weatherLive) : prévision météo de CSP (type en cours, type à venir, transition de 0 à 1),
-- lue sous protection une fois par K.wxPeriod s au plus, et seulement quand le réglage est en service (M.wxWanted, posé par
-- l'hôte) ; lecture ratée (champs absents, CSP plus ancien) : prévision inconnue, nouvel essai K.wxRetry s plus tard.
M.wxWanted=false
local wxAt,wxRetryAt=-math.huge,-math.huge
local function wxFields() local c=ac.getSim().weatherConditions; return c.currentType,c.upcomingType,c.transition end
local function wxRead(s)
 if not M.wxWanted then return end
 if math.abs(s.time-wxAt)<K.wxPeriod then return end
 if s.wxKnown==false and math.abs(s.time-wxRetryAt)<K.wxRetry then return end
 wxAt=s.time
 local ok,cur,upc,tr=pcall(wxFields)
 if ok and type(tr)=='number' and tonumber(upc)~=nil then
  s.wxKnown=true; s.wxCurrent=tonumber(cur) or -1; s.wxUpcoming=tonumber(upc); s.wxTransition=U.number(tr,0,1,0)
 else wxRetryAt=s.time; s.wxKnown=false; s.wxCurrent=-1; s.wxUpcoming=-1; s.wxTransition=-1 end
end
M.wxRead=wxRead
-- Affinage 1.64 s1 : voiture suivie par la caméra (créneau 1..n, 0 : aucune) ; champ lu sous protection.
local function focusedCar(r) return r.focusedCar end
local function simRead(s)
 local r=simGet()
 -- Missing fields read as their defaults, as in 2.1.0 (older CSP builds; the read itself is protected in M.read).
 local okFocus,focus=pcall(focusedCar,r); s.focus=okFocus and math.floor(U.number(focus,-1,K.maxCars-1,-1))+1 or 0
 s.online=r.isOnlineRace==true or r.isAltOnlineRace==true
 -- Beta 1.57 (Ved, Overtake : « en ligne » hors connexion) : genre de la suspension, pour l'affichage et le journal
 -- seulement (s.online reste le seul drapeau qui suspend) : vraie course en ligne, mode alt-online d'un script New
 -- Modes de CSP (annoncé même hors connexion), ou lecture impossible (M.read).
 s.onlineKind=r.isOnlineRace==true and 'online' or r.isAltOnlineRace==true and 'alt' or ''
 s.replay=r.isReplayActive==true or r.isReplayOnlyMode==true
 -- Le menu setup/garage n'arrête pas la session : seules les fenêtres en dépendent, le moteur continue.
 s.paused=r.isPaused==true; s.menu=s.paused or r.isInMainMenu==true
 s.started=r.isSessionStarted==true; s.finished=r.isSessionFinished==true
 s.type=U.number(r.raceSessionType,0,20,1); s.session=U.number(r.currentSessionIndex,0,1000,0)
 s.length=U.number(r.trackLengthM,0,1000000,0)
 s.time=U.number(r.currentSessionTime,0,1e12,0)/1000
 s.stamp=U.number(r.gameTime,0,1e12,-1)
 s.startIn=U.number(r.timeToSessionStart,-1e9,1e9,0)/1000
 s.left=U.number(r.sessionTimeLeft,0,1e12,0)/1000
 s.wet=U.number(r.rainWetness,0,1,0)
 s.rain=U.number(r.rainIntensity,0,1,0); s.water=U.number(r.rainWater,0,1,0)
 wxRead(s)
 s.count=math.floor(U.number(r.carsCount,0,K.maxCars,0))
 -- Relecture 2.0.4 (E5) : nombre réel de voitures de la session (au-delà de K.maxCars : voitures ignorées, dit au journal).
 s.countAll=math.floor(U.number(r.carsCount,0,1000000,0))
 -- 1.42 SANCTIONS : vitesse limite des stands (excès de vitesse des IA) ; nombre de secteurs (dernier secteur : tour
 -- suivant invalidé aussi), lu une fois par session.
 s.pitsSpeedLimit=U.number(r.pitsSpeedLimit,10,400,K.sanPitLimitDefault)
 if s.sectorsSession~=s.session or s.sectorsLength~=s.length then
  s.sectorsSession=s.session; s.sectorsLength=s.length
  local ok,n=pcall(function() return #r.lapSplits end); s.sectorCount=ok and U.number(n,0,64,0) or 0
  -- Beta 1.56 : pénalités d'AC (lecture seule, une fois par session) : vos limites de piste gérées par l'app préviennent
  -- d'une double sanction. Champ absent : inconnu (nil).
  local okP,pen=pcall(function() return r.penaltiesEnabled end); s.penaltiesEnabled=okP and type(pen)=='boolean' and pen or nil
  local okT,out=pcall(function() return r.allowedTyresOut end); s.allowedTyresOut=okT and U.finite(out) and math.floor(out) or nil
 end
end
-- Drapeau, fenêtre d'arrêt et tours du leader (1.3.0), lus à part : un champ indisponible les laisse neutres.
local function raceRead(s)
 local r=simGet()
 s.flag=math.floor(U.number(r.raceFlagType,0,64,0))
 s.pitWindowStart=U.number(r.pitWindowStartTime,0,1e13,0); s.pitWindowEnd=U.number(r.pitWindowEndTime,0,1e13,0)
 s.simTime=U.number(r.time,0,1e13,0); s.leaderLaps=math.floor(U.number(r.leaderLapCount,0,100000,0))
 -- Consommation de carburant de la session (0 : coupée, rien à gérer) ; champ absent : comptée.
 s.fuelRate=U.number(r.fuelConsumptionRate,0,100,1)
end
local conflictPeriod=30
local function conflictingApp(app)
 if type(app)~='table' then return nil end
 local name=tostring(app.name or ''):sub(1,K.metadataLength)..' '..tostring(app.title or ''):sub(1,K.metadataLength)
 local id=name:lower():gsub('[^%w]','')
 if id:find('realistictrackday',1,true) or id:find('fullsendai',1,true) or id:find('aiwhisperer',1,true) or id:find('verve',1,true) then return name:lower():gsub('^%s+',''):gsub('%s+$','') end
 return nil
end
-- Beta 1.42 : usure, distance virtuelle et températures des pneus, eau et batterie d'une IA (une fois par seconde) ;
-- tables créées une fois par voiture.
-- 2.1.0 (axe 6, sonde) : eau sous les roues (épaisseur la plus forte des quatre, m). Relecture du 14 décembre : lue à
-- part, essayée une seule fois par lancement : sur un CSP sans ce champ, la lecture échoue ici et jamais dans celle de
-- l'usure (sinon l'usure des pneus de toutes les IA devenait inconnue).
local wheelWaterOff=false
local function wheelWaterRead(a,wheels)
 local water=-1
 for w=0,3 do local wheel=wheels[w]; if wheel then water=math.max(water,U.number(wheel.waterThickness,0,1,0)) end end
 a.wheelWater=water
end
local function wheelWater(a,wheels) if wheelWaterOff or not pcall(wheelWaterRead,a,wheels) then wheelWaterOff=true; a.wheelWater=-1 end end
-- 2.1.0 (pilote, 15 décembre : Overtake Mode des IA) : mode de déploiement MGU-K et nombre de modes, lus à part (champ
-- absent d'une version de CSP : plus jamais relu, mode inconnu -1, aucun mode).
local ersKnown=nil
local function ersFields(raw) return raw.mgukDelivery,raw.mgukDeliveryCount end
local function ersRead(a,raw)
 if ersKnown==false then a.mguk=-1; a.mgukCount=0; a.attackProgram=nil; return end
 local ok,mode,count=pcall(ersFields,raw); ersKnown=ok
 a.mguk=ok and U.number(mode,-1,64,-1) or -1; a.mgukCount=ok and math.floor(U.number(count,0,64,0)) or 0
 if a.mgukCount~=a.programCount or a.programCar~=a.id then
  a.programCount=a.mgukCount; a.programCar=a.id
  a.attackProgram=M.power.program(ac,a.index,a.mgukCount)
 end
end
local function wearRead(a)
 local raw=carGet(a.index)
 -- 2.1.0 : mode MGU-K et batterie lus même sans roues lisibles.
 if raw then ersRead(a,raw); a.kers=U.number(raw.kersCharge,0,1,-1) end
 local wheels=raw and raw.wheels
 if not wheels then a.wearKnown=false; return end
 if not a.tyreWear then a.tyreWear={0,0,0,0}; a.tyreKm={0,0,0,0}; a.tyreTemp={0,0,0,0}; a.tyreOptimum={0,0,0,0} end
 for w=1,4 do
  local wheel=wheels[w-1]
  if wheel then
   a.tyreWear[w]=U.number(wheel.tyreWear,0,1,0); a.tyreKm[w]=U.number(wheel.tyreVirtualKM,0,100000,0)
   a.tyreTemp[w]=U.number(wheel.tyreCoreTemperature,-50,400,0); a.tyreOptimum[w]=U.number(wheel.tyreOptimumTemperature,0,400,0)
  end
 end
 a.waterTemp=U.number(raw.waterTemperature,-50,300,-1); a.wearKnown=true
 wheelWater(a,wheels)
end
-- 2.1.0 (patinage au départ, journal, src/antics.lua) : écart de vitesse pneu/piste le plus fort des quatre roues
-- (speedDifference d'AC, m/s ; au départ, ce sont les roues motrices, quelle que soit la transmission), et le taux de
-- glissement (slipRatio) le plus fort. nil si AC ne donne pas l'écart. 2.0.9 (relecture) : lecture protégée ; champ
-- absent sur un ancien CSP : plus jamais essayée de tout le lancement.
local wheelSlipOff=false
local function wheelSlipRead(index)
 local raw=carGet(index)
 local wheels=raw and raw.wheels
 if not wheels then return nil end
 local diff,ratio=nil,nil
 for w=0,3 do
  local wheel=wheels[w]
  local d=wheel and tonumber(wheel.speedDifference)
  if d and d==d and math.abs(d)<1000 then diff=math.max(diff or 0,math.abs(d)) end
  local r=wheel and tonumber(wheel.slipRatio)
  if r and r==r and math.abs(r)<1000 then ratio=math.max(ratio or 0,math.abs(r)) end
 end
 return diff,ratio
end
function M.maxWheelSlip(index)
 if wheelSlipOff then return nil end
 local ok,diff,ratio=pcall(wheelSlipRead,index)
 if not ok then wheelSlipOff=true; return nil end
 return diff,ratio
end
local function tyres(a)
 a.raceDry=nil; a.raceChoices=nil
 a.tyreTread=nil -- 2.1.0 : refait avec les gommes de la voiture
 a.tyresID=a.identity or ''; a.tyresKnown=false; a.dryCompound=-1; a.wetCompound=-1; a.interCompound=-1; a.dryCompounds={}; a.dryList={}; a.tyreNames={}; a.tyreLongNames={}; a.dryPrimary={}; a.tyreClass={}; a.qualTyre={}
 if not ac.getTyresName then return end
 local any=false; local primary={}
 for index=0,K.maxTyreCompounds-1 do
  local ok,short=pcall(ac.getTyresName,a.index,index)
  if not ok or type(short)~='string' or short=='' then break end
  local name=short
  if ac.getTyresLongName then local good,long=pcall(ac.getTyresLongName,a.index,index,false); if good and type(long)=='string' then name=name..' '..long; a.tyreLongNames[index]=long end end
  a.tyreNames[index]=short; name=name:lower(); any=true
  local legal=true
  if ac.areTyresLegal then local good,allowed=pcall(ac.areTyresLegal,short); if good and allowed==false then legal=false end end
  if legal then
   if short:upper()=='I' or short:upper()=='INT' or name:find('intermediate',1,true) or name:find('intermedia',1,true) then a.interCompound=index; a.tyreClass[index]='intermediaire'
   elseif short:upper()=='W' or name:find('wet',1,true) or name:find('rain',1,true) or name:find('pluie',1,true) then a.wetCompound=index; a.tyreClass[index]='pluie'
   else
    a.tyreClass[index]='sec'
    -- 2.1.0 (demande d'un utilisateur, décision du pilote du 14 décembre) : gomme de qualification (nom court Q, QU ou
    -- QUAL, espaces coupés, ou nom contenant « qualif ») : gardée parmi les gommes sèches (qualifications, pneu sec),
    -- jamais choisie en course tant qu'une autre gomme sèche existe (src/startvar.lua, src/pits.lua, src/weather.lua).
    local code=short:gsub('^%s+',''):gsub('%s+$',''):upper()
    if code=='Q' or code=='QU' or code=='QUAL' or name:find('qualif',1,true) then a.qualTyre[index]=true end
    -- 2.1.0 (axe 6) : pneu sculpté (route, semi-slick, toutes saisons) : drapeau à part, jamais retiré des gommes sèches.
    if K.treadTyres and (name:find('street',1,true) or name:find('semi',1,true) or name:find('road',1,true) or name:find('all season',1,true) or name:find('all-season',1,true) or name:find('allseason',1,true)) then a.tyreTread=a.tyreTread or {}; a.tyreTread[index]=true end
    a.dryCompounds[index]=true; a.dryList[#a.dryList+1]=index; if a.dryCompound<0 or index==a.compoundIndex then a.dryCompound=index end
    if not primary[short:upper()] then primary[short:upper()]=true; a.dryPrimary[#a.dryPrimary+1]=index end
   end
  else a.tyreClass[index]='non autorise' end
 end
 a.tyresKnown=any
 if any then M.tyreRules.catalogue(a) end
 a.currentTyreIsDry=a.compoundIndex~=nil and a.dryCompounds[a.compoundIndex]==true
end
-- Beta 1.55 : lecture des gommes exposée aux tests (classes retenues).
M.tyres=tyres
-- Beta 1.57 : texte d'erreur de CSP ou de Lua pour le journal : une ligne, sans dossier (seul le nom du fichier reste),
-- au plus K.readErrorChars caractères.
function M.cleanError(err)
 -- Chemin d'un fichier Lua avant « fichier:ligne: » (espaces permis, « Assetto Corsa »), puis tout autre dossier.
 local text=tostring(err or ''):gsub('[\r\n]+',' '):gsub('%a:[\\/][^:]*[\\/]([^\\/:]+:)','%1'):gsub('%S*[\\/]','')
 if #text>K.readErrorChars then text=text:sub(1,K.readErrorChars) end
 return text
end
-- Métadonnées d'une voiture (identifiant, nom, taille, livrée, usure) : une tranche de n voitures à partir de s.metaNext.
local function metaCars(s,n)
 local last=math.min(s.count,(s.metaNext or 1)+n-1)
 for i=s.metaNext or 1,last do
  local a=s.cars[i]
  local oldID,oldName=a.id,a.name
  local idOK,id=pcall(ac.getCarID,a.index); if idOK and type(id)=='string' then a.id=id:sub(1,K.metadataLength) end
  -- Beta 1.60 (lot 3) : nom brut gardé (identité de la voiture, inchangée) ; nom affiché sans le suffixe de Content
  -- Manager (le moteur y ajoute le niveau et l'agressivité appliqués, src/engine.lua).
  local oldRaw=a.rawName or oldName
  local nameOK,name=pcall(ac.getDriverName,a.index)
  if nameOK and type(name)=='string' then
   name=name:sub(1,K.metadataLength)
   if name~=a.rawName then
    local base,single=stripName(name)
    a.rawName=name; a.cmSuffix=base~=nil; a.baseName=base or name; a.name=a.baseName; a.nameLv=nil; a.nameAg=nil
    -- 2.0.6 v (rapport d'un joueur du 25 novembre : « Pilote (87%) » puis « (86%) ») : nom de l'identité sans le niveau
    -- seul ; avant : nom brut, identité nouvelle à chaque point de niveau écrit par l'app (voiture reprise comme une
    -- autre : niveau d'origine pris dans la valeur écrite, cliquet jusqu'à 30 % ou 110 %, jamais rendu). Suffixe coupé
    -- par AC aussi (décision du 26 novembre : un niveau seul coupé suit aussi le niveau écrit). Forme complète à deux
    -- valeurs de Content Manager (fixe) et nom sans suffixe : nom brut, comme avant.
    a.idName=single and base or name
   end
  end
  if a.id~=oldID then s.roster=(s.roster or 0)%K.counterMax+1 end
  if a.id~=oldID or (a.rawName or a.name)~=oldRaw then a.identity=(a.id..'\0'..(a.idName or a.rawName or a.name)):gsub('.',hexByte) end
  if not pcall(sizeRead,a) then a.length=K.length; a.width=K.width; a.lengthKnown=false end
 -- Beta 1.64, lot 1 : essieux lus tant qu'ils sont inconnus pour cette voiture (nouvelle identité : relus).
 if a.axleId~=a.identity then a.axleKnown=false; a.axleId=a.identity end
 if not a.axleKnown and a.lengthKnown then pcall(axleRead,a) end
 a.geomRead=true
  -- Livrée (dossier du skin) : une livrée « safety » désigne la voiture de sécurité parmi celles du modèle.
  local skinOK,skin=pcall(ac.getCarSkinID,a.index)
  -- 2.1.0 (coéquipiers) : écurie déclarée par le skin (ui_skin.json, champ team), nil si illisible.
  local teamOK,team=pcall(ac.getDriverTeam,a.index); if teamOK and type(team)=='string' then a.team=team:sub(1,K.metadataLength) end
  if a.valid and (a.control or a.player) and not pcall(wearRead,a) then a.wearKnown=false end
  if skinOK and type(skin)=='string' and (skin~=a.skin or not a.skinKnown) then a.skin=skin:sub(1,K.metadataLength); a.skinKnown=true; a.skinSafety=a.skin:lower():find(K.safetySkinPattern,1,true)~=nil end
 end
 s.metaNext=last+1
end
-- Affinage 1.62 (mesure fine, AUDIT_FPS §7) : horloge de l'hôte (secondes, nil sans chronomètre) et coût cumulé des
-- sous-postes de la lecture : 1 session, 2 voitures, 3 métadonnées, 4 gommes ; remis à zéro par l'hôte (journal).
M.clock=nil
M.cost={0,0,0,0}
local function tick(i,at)
 if not at then return nil end
 local now=M.clock(); if not now then return nil end
 M.cost[i]=M.cost[i]+(now-at); return now
end
-- 2.2.0 (MaxFrames, 23 décembre, course en ligne à deux voitures : pole et victoire, « arrivé 2e sur 2, parti 23e, 21 places gagnées ») : en ligne, la
-- place de CSP compte aussi les places vides du serveur. Place refaite parmi les voitures présentes, dans le même ordre. Hors ligne : place de CSP.
local ranks={}
function M.presentRanks(s)
 for i=1,s.count do local a=s.cars[i]; ranks[i]=a.valid and a.position or 0 end
 for i=1,s.count do
  if ranks[i]>0 then local p=1; for j=1,s.count do if ranks[j]>0 and ranks[j]<ranks[i] then p=p+1 end end; s.cars[i].position=p end
 end
end
function M.read(s,dt,now,light)
 local at=M.clock and M.clock() or nil
 -- Affinage 2.0.2 : réglage « aspiration » d'AC (ac.getAssists, CSP 0.3.0-preview247 ou plus), lu une fois, protégé.
 if s.towAssist==nil then local got,assists=pcall(ac.getAssists); s.towAssist=got and type(assists)=='table' and tonumber(assists['slipstream']) or false end
 -- Affinage 2.0.2 f : valeur écrite par Content Manager (cfg/assists.ini, SLIPSTREAM) lue une fois aussi, pour le journal :
 -- ac.getAssists rend l'aide de la voiture du joueur, les IA ne la reçoivent pas (replays du 15 novembre : x3 au fichier,
 -- même gain d'aspiration des IA qu'en x1).
 if s.towAssistFile==nil then
  s.towAssistFile=false
  pcall(function()
   local text=io.load(ac.getFolder(ac.FolderID.Cfg)..'/assists.ini')
   local v=nil
   if type(text)=='string' then for line in text:gmatch('[^%c]+') do v=v or line:match('^%s*SLIPSTREAM%s*=%s*([%d%.]+)') end end
   s.towAssistFile=tonumber(v) or false
  end)
 end
 local ok,err=pcall(simRead,s)
 -- Beta 1.57 : premier échec : champs de la session essayés un par un (version de CSP plus ancienne), puis relecture
 -- par la vue ; seul un champ essentiel absent reste une erreur de lecture.
 if not ok and not safe.sim.probed then
  local got,r=pcall(ac.getSim)
  if got and r~=nil and probe('sim',r,simFields) then ok,err=pcall(simRead,s) end
 end
 -- Champs absents recopiés dans l'instantané (journal, diagnostic) seulement quand la liste change.
 if s.fieldsSerial~=safe.serial then s.fieldsSerial=safe.serial; s.missingSim=table.concat(safe.sim.list,', '); s.missingCar=table.concat(safe.car.list,', ') end
 if safe.sim.on then for _,name in ipairs(essentialSim) do if safe.sim.missing[name] then ok=false; err='champ de CSP essentiel absent: '..name; break end end end
 -- Beta 1.57 : lecture impossible, toujours suspendue comme une session en ligne, mais nommée (texte de l'erreur sans
 -- chemin, raccourci).
 if not ok then s.online=true; s.onlineKind='read'; s.readError=M.cleanError(err); s.count=0; s.player=0; s.lightPlayer=0; s.errors=math.min(K.counterMax,s.errors+1); return false end
 if not pcall(raceRead,s) then
  -- Beta 1.57 : même essai champ par champ si la session a pu être lue sans lui.
  local retried=false
  if not safe.sim.probed then local got,r=pcall(ac.getSim); if got and r~=nil and probe('sim',r,simFields) then retried=pcall(raceRead,s) end end
  if not retried then s.flag=0; s.pitWindowStart=0; s.pitWindowEnd=0; s.errors=math.min(K.counterMax,s.errors+1) end
 end
 -- Beta 1.52 : première lecture toujours complète (place du joueur connue avant toute lecture légère).
 at=tick(1,at)
 if light and not s.playerSlot then light=false end
 if not light and s.lightLast then s.metaAt=-1; s.configSession=-1 end
 s.lightLast=light==true
 s.player=0
 trackLength=s.length; blameWanted=s.blameWanted==true; sideWanted=M.sideWanted~=false
 if not light then sideFill() end
 s.sideCheck=WIDTHS.eff and WIDTHS.check or ''; s.sideShare=WIDTHS.checkShare; s.sideTotal=WIDTHS.checkTotal
 if not light then for i=1,s.count do
  local a=s.cars[i]; local good,result=pcall(readCar,a,i-1,dt,s.laneWanted)
  -- Beta 1.57 : premier échec d'une voiture : champs des voitures essayés un par un, puis relecture par la vue.
  if not good and not safe.car.probed then
   local got,raw=pcall(ac.getCar,i-1)
   if got and raw~=nil and probe('car',raw,carFields) then good,result=pcall(readCar,a,i-1,dt,s.laneWanted) end
  end
  if not good or not result then a.valid=false; a.control=false; if not (good and a.absent) then s.invalid=math.min(K.counterMax,s.invalid+1) end end
  if a.player and a.valid then s.player=i end
 end
 if s.online then M.presentRanks(s) end
 -- L'indice zéro est réservé au joueur si un mode ne publie pas isUserControlled.
 s.playerFallback=s.player==0 and s.count>0
 if s.playerFallback then s.player=1; s.cars[1].player=true; s.cars[1].control=false end
 s.playerSlot=s.player; s.lightPlayer=0
 -- 2.2.0 (décision du pilote du 22 décembre ; demandé par deux joueurs le 28 novembre) : voiture du joueur conduite par le
 -- pilote automatique d'AC depuis K.chauffeurTime s : une IA comme les autres (allure, dépassements, deltas, voiture de
 -- sécurité, jaunes, sanctions). s.player vaut alors 0 (aucun humain en piste) et s.view garde sa place, pour l'overlay et le
 -- pont. Un humain reprend le volant : rendue à la même image. Arrivée franchie sous pilote automatique : elle reste une IA comme les
 -- autres, tour de décélération compris (demande du pilote du 23 décembre : « il faut que le pilote automatique fasse la même chose »).
 local me=s.player>0 and s.cars[s.player] or nil
 if K.chauffeur and me and me.valid and me.autopilot and (not me.finished or (s.autoFor or 0)>=K.chauffeurTime) and not s.online and not s.replay then s.autoFor=(s.autoFor or 0)+(dt or 0) else s.autoFor=0 end
 s.view=0
 if s.autoFor>=K.chauffeurTime then me.player=false; me.control=true; s.view=s.player; s.player=0 end
 else
  s.view=0
  -- Beta 1.52 : lecture légère (rien à piloter ni à rendre) : seule la voiture du joueur est relue (place trouvée à la
  -- dernière lecture complète), dans s.lightPlayer (s.player reste à 0 : le moteur et l'overlay, qui n'ont pas les
  -- autres voitures, font comme avant) ; les autres sont marquées invalides. Avant : la mise à jour se croyait en
  -- conduite aux stands, et le pont publiait les voitures d'une image ancienne comme valides.
  local k=s.playerSlot; s.lightPlayer=0
  for i=1,s.count do if i~=k then local a=s.cars[i]; a.valid=false; a.control=false end end
  if k>0 and k<=s.count then
   local a=s.cars[k]; local good,result=pcall(readCar,a,k-1,dt,false)
   if good and result and (a.player or s.playerFallback) then s.lightPlayer=k; if s.playerFallback then a.player=true; a.control=false end
   else a.valid=false; a.control=false end
  end
 end
 at=tick(2,at)
 if not light and s.player>0 and now>=s.playerDamageAt then
  s.playerDamageAt=now+K.playerDamagePeriod
  if not pcall(playerDamage,s,s.cars[s.player]) then s.playerDamageSlot=0 end
 end
 -- Affinage 1.61 (coût en jeu) : passe complète (première lecture, changement de session)
 -- dans la même image ; relecture périodique par tranches de K.metaCarsPerFrame voitures (suite dans les images suivantes).
 local metaFull=s.metaAt<0 or s.configSession~=s.session
 if now>=s.metaAt or s.configSession~=s.session then
  s.metaAt=now+K.metaPeriod
  -- race.ini est fixe pendant le processus : relu au changement de session, ou de nouveau après un échec.
  if s.configSession~=s.session then
   s.configType=0; s.configTrackDay=false
   local configOK,kind,name=pcall(function()
    if not ac.INIConfig or not ac.INIConfig.raceConfig then return 0,'' end
    local config=ac.INIConfig.raceConfig(); local section='SESSION_'..s.session
    return config:get(section,'TYPE',0),config:get(section,'NAME','')
   end)
   if configOK then
    s.configSession=s.session
    if U.finite(kind) and kind>=1 and kind<=7 then s.configType=kind end
    -- Content Manager nomme « Track Day » la session de son mode Journée circuit.
    if type(name)=='string' then s.configTrackDay=name:sub(1,K.metadataLength):lower():gsub('[^%w]',''):find('trackday',1,true)~=nil end
   end
  end
  -- Relecture 164d : tour supplémentaire d'une course au temps (distance de la course sprint, src/pits.lua).
  local sessionOK,laps,minutes,timed,extra=pcall(function()
   if not ac.getSession then return 0,0,false,false end
   local info=ac.getSession(s.session); if not info then return 0,0,false,false end
   return info.laps,info.durationMinutes,info.isTimedRace,info.hasAdditionalLap
  end)
  if sessionOK then s.sessionLaps=math.floor(U.number(laps,0,100000,0)); s.sessionMinutes=U.number(minutes,0,100000,0); s.timedRace=timed==true; s.extraLap=extra==true end
  local patchOK,patch=pcall(ac.getPatchVersion); if patchOK and type(patch)=='string' then s.patch=patch:sub(1,K.metadataLength) end
  local trackOK,track=pcall(ac.getTrackID); if trackOK and type(track)=='string' then s.track=track end
  -- Beta 1.61 : tracé du circuit et clé des fichiers par circuit (src/trackfile.lua) ; clé vide : rien n'est lu ni écrit.
  local layoutOK,layout=pcall(ac.getTrackLayout); s.layout=layoutOK and type(layout)=='string' and layout or ''
  s.trackKey=TrackFile.key(s.track,s.layout) or ''
  if s.drsTrack~=s.track or s.drsLayout~=s.layout then
   if s.drsTrack then WIDTHS.length=-1 end
   s.drsTrack=s.track; s.drsLayout=s.layout; s.drsZones=M.power.zones(ac)
  end
  -- Beta 1.39 : nom affiché du circuit (en-tête de la fenêtre) ; l'identifiant reste pour le diagnostic.
  local nameOK,name=pcall(ac.getTrackName); if nameOK and type(name)=='string' then s.trackName=name:sub(1,K.metadataLength) end
  s.metaNext=1
  if not light then metaCars(s,metaFull and s.count or K.metaCarsPerFrame) end
  -- Affinage 1.62 (coût, AUDIT_FPS cause 8) : fenêtres des apps (jusqu'à 256, noms recopiés et convertis) cherchées au
  -- changement de session puis toutes les conflictPeriod s, plus à chaque relecture des métadonnées (chaque seconde) ;
  -- l'avertissement garde sa valeur entre deux recherches.
  local scan=metaFull or now>=(s.conflictAt or -math.huge)
  if scan then s.conflictAt=now+conflictPeriod; s.conflict='' end
  if scan and ac.getAppWindows then
   local appsOK,apps=pcall(ac.getAppWindows)
   if appsOK and type(apps)=='table' then
    for j=1,math.min(#apps,K.maxAppWindows) do
     local good,name=pcall(conflictingApp,apps[j])
     if good and name then s.conflict=name; break end
    end
   end
  end
 elseif not light and s.metaNext and s.metaNext<=s.count then metaCars(s,K.metaCarsPerFrame) end
 at=tick(3,at)
 local budget=K.tyreCatalogBudget
 if not light then for i=1,s.count do
  local a=s.cars[i]
  -- Beta 1.49 : le joueur aussi (noms de ses composés : arrêt obligatoire F1, stratégie des stands).
  if a.valid and (a.control or a.player) and a.tyresID~=(a.identity or '') and budget>0 then tyres(a); budget=budget-1 end
 end end
 tick(4,at)
 return true
end
function M.zones(track)
 if type(track)~='string' or #track>128 or not track:match('^[%w_%-]+$') then return nil,'track' end
 if not ac.FolderID or ac.FolderID.ScriptOrigin==nil then return nil,'path' end
 local ok,root=pcall(ac.getFolder,ac.FolderID.ScriptOrigin)
 if not ok or type(root)~='string' or #root==0 then return nil,'path' end
 local readOK,data=pcall(ac.readDataFile,root..'/tracks/'..track..'.lua')
 -- Fichier absent : CSP rend une chaîne vide ; ce n'est pas une erreur de syntaxe.
 if readOK and data=='' then return nil,'absent' end
 if not readOK or type(data)~='string' or #data>K.maxZoneBytes then return nil,'read' end
 return data
end
-- Dossiers de content/cars (base des voitures), noms sûrs seulement ; liste vide si l'API est absente.
-- Chaîne JSON qui suit la première clé "name" : guillemets et barres échappés, \uXXXX converti en UTF-8 ; nil si elle
-- est trop longue, mal formée ou contient une demi-paire UTF-16.
local jsonEscapes={b=' ',f=' ',n=' ',r=' ',t=' '}
local function utf8Char(code)
 if code<0x80 then return string.char(code) end
 if code<0x800 then return string.char(0xC0+math.floor(code/64),0x80+code%64) end
 return string.char(0xE0+math.floor(code/4096),0x80+math.floor(code/64)%64,0x80+code%64)
end
local function jsonName(data)
 local _,i=data:find('"name"%s*:%s*"')
 if not i then return nil end
 local out,n={},0; i=i+1
 while i<=#data and n<=K.carNameMax do
  local c=data:sub(i,i)
  if c=='"' then return table.concat(out) end
  if c=='\\' then
   i=i+1; local e=data:sub(i,i)
   if e=='u' then
    local code=tonumber(data:sub(i+1,i+4),16)
    if not code or #data:sub(i+1,i+4)<4 or code>=0xD800 and code<=0xDFFF then return nil end
    c=utf8Char(code); i=i+4
   else c=jsonEscapes[e] or e end
  end
  n=n+1; out[n]=c; i=i+1
 end
 return nil
end
-- Nom d'une voiture tel que Content Manager l'affiche (ui/ui_car.json), sinon le nom de son dossier.
local function carName(root,folder)
 if type(io.load)~='function' then return folder end
 local ok,data=pcall(io.load,root..'/'..folder..'/ui/ui_car.json')
 local name=ok and type(data)=='string' and jsonName(data)
 if name and name:find('%S') and not name:find('%c') then return name end
 return folder
end
-- Voitures installées (content/cars) : dossier, nom affiché et clé de recherche, triées par nom affiché. Beta 1.39 :
-- lues par étapes (347 dossiers lus d'un coup figeaient la fenêtre 2,2 s en jeu) : dossiers listés au premier pas, puis
-- au plus K.carReadMax noms affichés par pas, et pas au-delà de K.carReadBudget s lues par clock(arg) (au moins un ;
-- sans horloge, le nombre seul) ; triées à la fin.
-- Beta 1.64, lot 1 (duel au virage, src/priority.lua) : sens du prochain virage devant un point de la trajectoire IA,
-- côté du centre du virage dans le repère latéral d'une voiture qui suit la piste (1 ou -1) ; 0 : inconnu ou ligne droite.
-- Points tous les K.duelTurnStep m sur K.duelTurnAhead m ; premier changement de cap d'au moins K.duelTurnMin rad par
-- rapport au premier segment. Aucune table créée : points rangés dans une table allouée une fois.
local turnPts={}
local turnVec
function M.turnAhead(spline,length)
 -- Sonde allouée une fois, gardée seulement quand vec3 existe (tests : réessayée).
 if not turnVec then local ok,v=pcall(function() return vec3() end); if ok and v then turnVec=v end end
 local probe=turnVec
 if not probe or not length or length<=0 or not U.finite(spline) then return 0 end
 local n=math.floor(K.duelTurnAhead/K.duelTurnStep)+1
 for k=0,n-1 do
  if not pcall(ac.trackProgressToWorldCoordinateTo,(spline+k*K.duelTurnStep/length)%1,probe) or not U.finite(probe.x) or not U.finite(probe.z) then return 0 end
  turnPts[2*k+1]=probe.x; turnPts[2*k+2]=probe.z
 end
 local hx,hz=turnPts[3]-turnPts[1],turnPts[4]-turnPts[2]
 if hx*hx+hz*hz<1 then return 0 end
 for k=2,n-1 do
  local x,z=turnPts[2*k+1]-turnPts[2*k-1],turnPts[2*k+2]-turnPts[2*k]
  local cross,dot=hx*z-hz*x,hx*x+hz*z
  if math.abs(math.atan2(cross,dot))>=K.duelTurnMin then return cross>0 and 1 or -1 end
 end
 return 0
end
-- 2.0.6 s (passe 16, étude 14, décision du pilote du 25 novembre : lignes calculées par l'app) : comme M.turnAhead
-- (mêmes points, même sens, même seuil), plus la distance (m) du début du segment où le changement de cap atteint
-- K.duelTurnMin rad (le braquage, à K.duelTurnStep m près) et le plus grand changement de cap atteint dans ce sens sur
-- la fenêtre (rad, par rapport au premier segment). Illisible ou ligne droite : 0, nil, 0. M.turnAhead garde son
-- propre code (les tests remplacent l'une ou l'autre).
function M.turnInfo(spline,length,ahead)
 if not turnVec then local ok,v=pcall(function() return vec3() end); if ok and v then turnVec=v end end
 local probe=turnVec
 if not probe or not length or length<=0 or not U.finite(spline) then return 0,nil,0 end
 -- 2.0.9.1 (tour 4 de la relecture) : ahead : portée de la sonde (m) ; absente : K.duelTurnAhead, comme avant.
 local n=math.floor((ahead or K.duelTurnAhead)/K.duelTurnStep)+1
 for k=0,n-1 do
  if not pcall(ac.trackProgressToWorldCoordinateTo,(spline+k*K.duelTurnStep/length)%1,probe) or not U.finite(probe.x) or not U.finite(probe.z) then return 0,nil,0 end
  turnPts[2*k+1]=probe.x; turnPts[2*k+2]=probe.z
 end
 local hx,hz=turnPts[3]-turnPts[1],turnPts[4]-turnPts[2]
 if hx*hx+hz*hz<1 then return 0,nil,0 end
 -- 2.0.9.1 (tour 5 de la relecture) : quatrième valeur : distance (m) où le cap commence à tourner (K.passCornerStartRad),
 -- le braquage lui-même ; le point des K.duelTurnMin rad est 0,2 x rayon plus loin (120 m pour 600 m de rayon).
 -- Tour 6 : cinquième valeur : changement de cap du premier segment au suivant (rad, signé comme turn) : la voiture tourne
 -- déjà, et de quel côté.
 local turn,dist,total,start,bend=0,nil,0,nil,0
 for k=2,n-1 do
  local x,z=turnPts[2*k+1]-turnPts[2*k-1],turnPts[2*k+2]-turnPts[2*k]
  local angle=math.atan2(hx*z-hz*x,hx*x+hz*z)
  if k==2 then bend=angle end
  if start==nil and math.abs(angle)>=K.passCornerStartRad then start=(k-1)*K.duelTurnStep end
  if turn==0 and math.abs(angle)>=K.duelTurnMin then turn=angle>0 and 1 or -1; dist=(k-1)*K.duelTurnStep end
  -- Sonde allongée (ahead) : le plus grand changement de cap n'est compté que sur K.duelTurnAhead m après ce point (une
  -- petite courbe puis une épingle du même côté 200 m plus loin ne font pas un seul virage).
  if turn~=0 and angle*turn>total and (ahead==nil or (k-1)*K.duelTurnStep<=dist+K.duelTurnAhead) then total=angle*turn end
 end
 if turn==0 then return 0,nil,0,nil,bend end
 return turn,dist,total,start,bend
end
-- 2.2.0 : plus petit rayon (m) de la courbe devant, lu sur la ligne jusqu'à dist+100 m, cap mesuré sur trois segments de
-- K.duelTurnStep m ; illisible ou presque droit (plus de 1500 m) : nil.
function M.bendRadius(spline,length,dist)
 if not turnVec then local ok,v=pcall(function() return vec3() end); if ok and v then turnVec=v end end
 local probe=turnVec
 if not probe or not length or length<=0 or not U.finite(spline) or not dist then return nil end
 local n=math.floor((dist+100)/K.duelTurnStep)+2; local step=K.duelTurnStep
 for k=0,n-1 do
  if not pcall(ac.trackProgressToWorldCoordinateTo,(spline+k*step/length)%1,probe) or not U.finite(probe.x) or not U.finite(probe.z) then return nil end
  turnPts[2*k+1]=probe.x; turnPts[2*k+2]=probe.z
 end
 local best=0
 for k=4,n-1 do
  local hx,hz=turnPts[2*k-5]-turnPts[2*k-7],turnPts[2*k-4]-turnPts[2*k-6]
  local x,z=turnPts[2*k+1]-turnPts[2*k-1],turnPts[2*k+2]-turnPts[2*k]
  best=math.max(best,math.abs(math.atan2(hx*z-hz*x,hx*x+hz*z)))
 end
 local r=best>0 and 3*step/best or math.huge
 return r<=1500 and r or nil
end
-- 2.1.0 (Imola, 16 déc., décision du pilote) : chicane devant ? Cap (rad, par rapport au premier segment, signé comme
-- turn) mesuré tous les K.duelTurnStep m jusqu'à dist+gap m ; retourne de combien il revient en sens inverse après son
-- plus grand changement, dans les gap m qui suivent le braquage (dist) : Villeneuve et Tamburello à Imola 0,7-1,1 rad,
-- Abbey et Copse à Silverstone moins de 0,2. Illisible : 0. Mêmes points que M.turnInfo (table allouée une fois).
function M.reverseAfter(spline,length,dist,turn,gap)
 if not turnVec then local ok,v=pcall(function() return vec3() end); if ok and v then turnVec=v end end
 local probe=turnVec
 if not probe or not length or length<=0 or not U.finite(spline) or not dist or turn==0 then return 0 end
 local n=math.floor((dist+gap)/K.duelTurnStep)+2
 for k=0,n-1 do
  if not pcall(ac.trackProgressToWorldCoordinateTo,(spline+k*K.duelTurnStep/length)%1,probe) or not U.finite(probe.x) or not U.finite(probe.z) then return 0 end
  turnPts[2*k+1]=probe.x; turnPts[2*k+2]=probe.z
 end
 local hx,hz=turnPts[3]-turnPts[1],turnPts[4]-turnPts[2]
 if hx*hx+hz*hz<1 then return 0 end
 local peak,back=-math.huge,0
 for k=2,n-1 do
  local d=(k-1)*K.duelTurnStep
  if d>=dist then
   local x,z=turnPts[2*k+1]-turnPts[2*k-1],turnPts[2*k+2]-turnPts[2*k]
   local angle=math.atan2(hx*z-hz*x,hx*x+hz*z)*turn
   if angle>peak then peak=angle end
   if peak-angle>back then back=peak-angle end
  end
 end
 return back
end
-- 2.0.6 s (passe 16) : largeurs gauche et droite de la piste (m, de part et d'autre de la trajectoire IA) meters m devant
-- la position spline (table des largeurs, sinon lecture directe) ; nil, nil si illisibles.
function M.sidesAhead(spline,meters,length)
 if not length or length<=0 or not U.finite(spline) or not U.finite(meters) then return nil,nil end
 local at=(spline+meters/length)%1
 local l,r=sidesAt(at)
 if l then return l,r end
 local ok,sides=pcall(ac.getTrackAISplineSides,at)
 if ok and sides then return U.number(sides.x,0,100,0),U.number(sides.y,0,100,0) end
 return nil,nil
end
-- Beta 2.0.4 (tour de formation, src/antics.lua) : courbure de la piste (1/m) autour de la voiture a et
-- K.formWeaveLook s devant elle (la plus forte des deux), et écart latéral réel de la voiture à la trajectoire (m) ;
-- points tous les K.formWeaveProbe m. Illisible : -1, nil.
local bendVec
local b1,b2,b3,b4,b5,b6={0,0},{0,0},{0,0},{0,0},{0,0},{0,0}
local function bendPoint(spline,out)
 if not pcall(ac.trackProgressToWorldCoordinateTo,spline%1,bendVec) or not U.finite(bendVec.x) or not U.finite(bendVec.z) then return false end
 out[1]=bendVec.x; out[2]=bendVec.z; return true
end
local function heading(p,q) return math.atan2(q[2]-p[2],q[1]-p[1]) end
local function bendOf(p,q,r,step) return math.abs(U.wrap(heading(q,r)-heading(p,q)))/step end
function M.bendLat(a,length)
 -- Sonde allouée une fois, gardée seulement quand vec3 existe (tests : réessayée).
 if not bendVec then local ok,v=pcall(function() return vec3() end); if ok and v then bendVec=v end end
 if not bendVec or not length or length<=0 or not a.splineValid or not U.finite(a.spline) then return -1,nil end
 local step=K.formWeaveProbe/length; local look=math.max(step,(a.speed or 0)*K.formWeaveLook/length); local sp=a.spline
 if not (bendPoint(sp-step,b1) and bendPoint(sp,b2) and bendPoint(sp+step,b3) and bendPoint(sp+look,b4) and bendPoint(sp+look+step,b5) and bendPoint(sp+look+2*step,b6)) then return -1,nil end
 local bend=math.max(bendOf(b1,b2,b3,K.formWeaveProbe),bendOf(b4,b5,b6,K.formWeaveProbe))
 local tx,tz=b3[1]-b2[1],b3[2]-b2[2]; local n=math.sqrt(tx*tx+tz*tz)
 if n>K.formWeaveProbe*0.5 and U.finite(a.x) and U.finite(a.z) then return bend,((a.x-b2[1])*tz-(a.z-b2[2])*tx)/n end
 return bend,nil
end
-- 2.1.0 (retour à la ligne avant le freinage, src/director.lua M.lineReturn) : écart latéral de la voiture à la
-- trajectoire IA (m, positif à droite, même repère que l'écart du départ), sens pris entre le point de la voiture et
-- celui K.lineAheadMeters m plus loin ; nil si illisible. Lu seulement à la demande (deux appels). Sonde allouée une fois.
local lineVec
function M.lineLat(a,length)
 if not lineVec then local ok,v=pcall(function() return vec3() end); if ok and v then lineVec=v end end
 if not lineVec or not length or length<=0 or not a.splineValid or not U.finite(a.spline) or not U.finite(a.x) or not U.finite(a.z) then return nil end
 if not pcall(ac.trackProgressToWorldCoordinateTo,a.spline%1,lineVec) or not U.finite(lineVec.x) or not U.finite(lineVec.z) then return nil end
 local px,pz=lineVec.x,lineVec.z
 if not pcall(ac.trackProgressToWorldCoordinateTo,(a.spline+K.lineAheadMeters/length)%1,lineVec) or not U.finite(lineVec.x) or not U.finite(lineVec.z) then return nil end
 local tx,tz=lineVec.x-px,lineVec.z-pz; local n=math.sqrt(tx*tx+tz*tz)
 if n<K.lineAheadMeters*0.5 or n>K.lineAheadMeters*2 then return nil end
 return ((a.x-px)*tz-(a.z-pz)*tx)/n
end
-- 2.0.8.1 (lever avant au premier tour, src/director.lua M.coldInsideCap) : position de la voiture sur la largeur de la
-- piste (ac.worldCoordinateToTrack : -1 bord gauche, +1 bord droit) ; nil si illisible. Sonde allouée une fois.
local acrossVec
function M.trackAcross(a)
 if not acrossVec then local ok,v=pcall(function() return vec3() end); if ok and v then acrossVec=v end end
 if not acrossVec or not ac.worldCoordinateToTrack or not U.finite(a.x) or not U.finite(a.z) then return nil end
 acrossVec.x=a.x; acrossVec.y=U.finite(a.y) and a.y or 0; acrossVec.z=a.z
 local ok,tp=pcall(ac.worldCoordinateToTrack,acrossVec)
 if ok and tp and U.finite(tp.x) then return tp.x end
 return nil
end
function M.carLoader() return {folders={},list={},read=0,started=false,done=false,root=''} end
local function byName(a,b) return a.sort<b.sort or a.sort==b.sort and a.id<b.id end
function M.carStep(loader,clock,arg)
 if loader.done then return true end
 local ok=pcall(function()
  local folders=loader.folders
  if not loader.started then
   loader.started=true
   if not io or type(io.scanDir)~='function' or not ac.getFolder or not ac.FolderID or not ac.FolderID.ContentCars then loader.done=true; return end
   local root=ac.getFolder(ac.FolderID.ContentCars)
   if type(root)~='string' then loader.done=true; return end
   loader.root=root
   io.scanDir(root,'*',function(name,attributes)
    -- Attributs : structure FFI de CSP, lue directement (pas une table Lua).
    if type(name)=='string' and attributes~=nil and attributes.isDirectory==true and #folders<K.maxCarList and name:match('^[%w_%-%.]+$') then folders[#folders+1]=name end
   end)
   return
  end
  local started=clock and clock(arg); local list=loader.list
  for _=1,K.carReadMax do
   local i=loader.read+1; local folder=folders[i]
   if not folder then break end
   local name=carName(loader.root,folder)
   list[i]={id=folder,name=name,key=(name..' '..folder):lower(),sort=name:lower()}
   loader.read=i
   local now=started and clock(arg)
   if now and now-started>=K.carReadBudget then break end
  end
  if loader.read>=#folders then table.sort(list,byName); loader.done=true end
 end)
 if not ok then loader.list={}; loader.done=true end
 return loader.done
end
local function menuVisible() local sim=simGet(); return sim.isPaused==true or sim.isInMainMenu==true end
function M.menu()
 local ok,visible=pcall(menuVisible)
 return ok and visible==true
end
M.stripName=stripName
M.wheelWaterTest=function(a,wheels,reset) if reset then wheelWaterOff=false end; wheelWater(a,wheels) end -- 2.1.0 : tests
return M
