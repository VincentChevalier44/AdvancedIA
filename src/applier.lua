local ffi=require('ffi')
local U=require('src/util')
local C=require('src/config')
local Caps=require('src/caps')
local GridMod=require('src/grid')
local Lights=require('src/lights')
local Perception=require('src/perception')
local Presets=require('src/presets')
local TowPush=require('src/towpush') -- 2.0.8 : aspiration faite par l'app
local Drivers=require('src/drivers') -- 2.1.0 : réglages pilote par pilote
local K=C.K
local M={}
M.Signals=require('src/signals')
M.Lineuse=require('src/lineuse') -- 2.2.0 : lignes d'IA alternatives
-- 2.0.7 (K.sideCap, décision du pilote du 3 décembre) : décalage écrit ramené à la largeur bornée aux marches de la
-- largeur annoncée (src/snapshot.lua, a.leftScale / a.rightScale ; 1 ailleurs) : il reste en mètres quand la largeur
-- annoncée d'un côté saute (entrée des stands). Écrit positif : côté droit (même repère que src/director.lua, M.reachable).
local function sideScaled(car,offset)
 if not K.sideCap then return offset end
 if offset>0 then return offset*(car.rightScale or 1) elseif offset<0 then return offset*(car.leftScale or 1) end
 return offset
end
local setters={line='setAISpline',level='setAILevel',aggression='setAIAggression',caution='setAICaution',offset='setAISplineOffset',grip='setExtraAIGrip',speed='setAITopSpeed',rain='setAIRainTyres',tyres='setAITyres',pit='setAIPitStopRequest',
 stop='setAIStopCounter',flag='overrideRacingFlag',park='setAINoInput',teleport='teleportCarTo',penalty='setCarPenalty',drs='allowCarDRS',drsActive='setCarDRS',air='setAirDensityMultiplier',brakeMistake='setAIBrakeMistake',tractionMistake='setAITractionMistake',fuel='overrideAIRequestedFuel',startDelay='setAITimeToStart',awake='awakeCar',noRetire='preventAIFromRetiring',position='setCarPosition',velocity='setCarVelocity',repairBody='setCarBodyDamage',repairSuspension='setSuspensionDamage',repairEngine='setCarEngineLife',fuelSet='setCarFuel',throttle='setAIThrottleLimit',tyreKm='setTyresVirtualKM',ers='setMGUKDelivery'}
local windowIDs={'main'}
-- Événements de l'applicateur vers le journal du moteur (relié par le fichier d'entrée).
local function note(a,level,text,index) if a.note then a.note(level,text,index) end end
-- 2.1.0 (décision du pilote du 15 décembre : « vrai mode 3 + sonde ») : Overtake Mode des IA, mode de déploiement MGU-K
-- demandé par le directeur (cmd.ersMode) pendant le tour armé, mode d'avant rendu ensuite. Sonde au journal : mode et
-- batterie au début ; à la fin, mode relu juste avant le retour (prouve qu'AC a gardé le mode pendant le tour) et batterie.
local function batteryText(k) return k and k>=0 and string.format('%.0f%%',k*100) or '?' end
local function ersApply(a,s,car,mode,now,tag,cmd)
 if not a.caps.ers.available then
  -- Capability gone: one forced restore (refused when missing), then nothing left to give back.
  if s.ersSent~=nil then Caps.restoreCall(a.caps,'ers',car.index,s.ersOrig or 0); s.ersSent=nil; s.ersForce=false; a.recoveryDirty=true end
  return
 end
 if mode then
  if s.ersSent==mode then
   -- Silverstone (16 déc., décision du pilote « cumuler les essais ») : Boosts de 0,1-1,4 s, jamais 2 s d'affilée : temps
   -- de réécriture relu différent compté d'un Boost ou d'un Overtake à l'autre (seulement au-delà de K.ersCheck s après
   -- l'écriture : au moins une lecture lente), jamais pour une voiture qui a relu le mode écrit une seule fois.
   if cmd and (car.mguk or -1)>=0 then
    local dt=math.min(math.max(now-(s.ersSeenAt or now),0),0.5); s.ersSeenAt=now
    if car.mguk==mode then cmd.ersAccepted=true
    elseif not cmd.ersAccepted and now-(s.ersWriteAt or now)>=K.ersCheck then cmd.ersMiss=(cmd.ersMiss or 0)+dt end
   end
   if cmd and not cmd.ersAccepted and (cmd.ersMiss or 0)>=K.ersRefuse and (car.mguk or -1)>=0 and car.mguk~=mode then
    -- Melbourne (16 déc., RSS : mode relu 2 à chaque fin malgré la réécriture, batterie remontée à 100 %) : la voiture
    -- gère elle-même son mode. Refus noté une fois, mode d'avant rendu, plus jamais écrit pour elle (cmd.ersRefused :
    -- Overtake par gain de niveau, pas de Boost, src/director.lua).
    cmd.ersRefused=true
    note(a,'INFO',string.format('mode MGU-K refuse: %s relu %d apres %.1f s de reecriture, retour au mode %d, boost coupe',car.name~='' and car.name or car.id,car.mguk,cmd.ersMiss,s.ersOrig or 0),car.index+1)
    if Caps.restoreCall(a.caps,'ers',car.index,s.ersOrig or 0) then
     s.ersSent=nil; s.ersForce=false; a.recoveryDirty=true
    end
    return
   end
   -- Course RSS du 15 décembre (63 passages, « mode relu 2 » à chaque fin) : mode remis par AC ou par la voiture. Relu
   -- différent au moins K.ersCheck s après l'écriture (une lecture lente au moins, src/snapshot.lua) : réécrit à chaque
   -- image jusqu'à la fin du tour armé, noté une fois.
   if not s.ersForce and (car.mguk or -1)>=0 and car.mguk~=mode and now-(s.ersWriteAt or now)>=K.ersCheck then
    s.ersForce=true; s.ersForceAt=now
    note(a,'INFO',string.format('%s: %s mode remis a %d apres %.1f s, reecrit a chaque image',s.ersTag or 'overtake mode',car.name~='' and car.name or car.id,car.mguk,now-(s.ersWriteAt or now)),car.index+1)
   end
   if s.ersForce then Caps.call(a.caps,'ers',car.index,mode) end
   return
  end
  if s.ersSent==nil then s.ersOrig=(car.mguk or -1)>=0 and car.mguk or 0; s.ersKers=car.kers; s.ersAt=now; s.ersSeenAt=now; s.ersForce=false; s.ersTag=tag or 'overtake mode' end
  if Caps.call(a.caps,'ers',car.index,mode) then
   s.ersSent=mode; s.ersWriteAt=now; a.recoveryDirty=true
   note(a,'INFO',string.format('%s: %s mode MGU-K %d -> %d (batterie %s)',s.ersTag,car.name~='' and car.name or car.id,s.ersOrig,mode,batteryText(car.kers)),car.index+1)
  end
 elseif s.ersSent~=nil then
  local read=car.mguk or -1
  if Caps.restoreCall(a.caps,'ers',car.index,s.ersOrig) then
   note(a,'INFO',string.format('%s: %s fin apres %.1f s, mode relu %d%s, retour au mode %d, batterie %s -> %s',s.ersTag or 'overtake mode',car.name~='' and car.name or car.id,now-(s.ersAt or now),read,s.ersForce and ' (reecrit)' or '',s.ersOrig,batteryText(s.ersKers),batteryText(car.kers)),car.index+1)
   s.ersSent=nil; s.ersForce=false; a.recoveryDirty=true
  end
 end
end
-- Résultat mémorisé par fonction cdata (son type ne change jamais) : ni texte du type ni motif à chaque appel.
local callableCdata=setmetatable({},{__mode='k'})
local function callable(f)
 if type(f)=='function' then return true end
 if type(f)~='cdata' or f==nil then return false end
 local known=callableCdata[f]
 if known==nil then local name=tostring(ffi.typeof(f)); known=not name:find('[',1,true) and name:match('%b()%s*>$')~=nil; callableCdata[f]=known end
 return known
end
M.callable=callable
local function nativeClock()
 -- Compteur Windows en lecture seule, sans chargement de DLL.
 pcall(ffi.cdef,'int QueryPerformanceCounter(int64_t*); int QueryPerformanceFrequency(int64_t*);')
 local counter,frequency=ffi.C.QueryPerformanceCounter,ffi.C.QueryPerformanceFrequency
 local buffer=ffi.new('int64_t[1]')
 if frequency(buffer)==0 or tonumber(buffer[0])<=0 then return nil end
 local scale=tonumber(buffer[0])
 return {read=function() if counter(buffer)==0 then return nil end return tonumber(buffer[0])/scale end,source='compteur Windows',failures=0}
end
-- Beta 1.41 (journaux du 3 novembre : « cout non mesure » à chaque résumé, CSP n'expose pas le compteur Windows) : repli
-- sur os.preciseClock s'il avance pendant une image (vérifié une fois, au lancement), sinon os.clock (pas d'une
-- milliseconde : la moyenne reste juste, le maximum est arrondi à la milliseconde).
local function osClock()
 if type(os)~='table' then return nil end
 local precise=os.preciseClock
 if callable(precise) then
  local first=precise(); local spin=0
  for k=1,K.clockProbeLoops do spin=spin+k%7 end
  if type(first)=='number' and spin>=0 and precise()>first then return {read=precise,source='os.preciseClock',failures=0} end
 end
 if callable(os.clock) then return {read=os.clock,source='os.clock (1 ms)',failures=0} end
 return nil
end
M.osClock=osClock
local function initClock()
 local ok,timer=pcall(nativeClock)
 if ok and timer then return timer end
 local fallback,clock=pcall(osClock)
 return fallback and clock or nil
end
local function present(name)
 -- Beta 1.64 : clignotants des IA par la voiture cible (src/signals.lua).
 if name=='turnSignals' then return callable(ac.setTargetCar) and callable(ac.setTurningLights) end
 local controls=name=='brake' or name=='flash'
 return controls and callable(ac.overrideCarControls) or not controls and physics~=nil and callable(physics[setters[name]])
end
-- Seul le frein est imposé : les autres champs reçoivent la valeur neutre documentée par le SDK
-- (direction et pédales d'origine, rapport, mode MGU-H et KERS conservés), quelle que soit leur valeur initiale.
local function setBrake(controls,value)
 controls.combineAxis=true; controls.steer=math.huge; controls.gas=0; controls.handbrake=0; controls.clutch=1; controls.requestedGearIndex=0; controls.mguhMode=-1; controls.kers=-1
 controls.brake=value
end
-- Appel de phares d'une IA : mêmes valeurs neutres, frein additionnel en cours conservé, impulsion d'une image.
local function setFlash(controls,brake) setBrake(controls,brake); controls.headlightsFlash=true end
-- 2.0.4 : IA tenue à sa place de la grille : frein et volant droit (direction imposée à zéro).
local function setBrakeStraight(controls,value) setBrake(controls,value); controls.steer=0 end
-- Beta 1.64 : clignotants d'une IA (value : 0 aucun, 1 gauche, 2 droite, 3 détresse), voiture cible rendue au joueur
-- (extra : index AC du joueur, 0 sans joueur) dans le même appel, même en cas d'erreur.
local function turnSignals(index,value,back)
 local selected,targeted=pcall(ac.setTargetCar,index)
 if not selected or targeted==false then pcall(ac.setTargetCar,back or 0); return false end
 local ok,result=pcall(ac.setTurningLights,value)
 local returned,accepted=pcall(ac.setTargetCar,back or 0)
 if not returned or accepted==false then pcall(ac.setTargetCar,0) end
 if not ok then error(result) end
 return result~=false
end
local lineFrom={source=nil,hints=nil} -- ligne et consignes d'origine du circuit (linesOpen)
local function write(name,index,value,extra)
 if name=='turnSignals' then local ok,done=pcall(turnSignals,index,value,extra); return ok and done~=false,not ok and done or nil end -- voiture cible refusée par CSP : un échec, à retenter
 if name=='brake' or name=='flash' then
  local ok,controls=pcall(ac.overrideCarControls,index)
  if not ok or not controls then return false end
  return pcall(name=='flash' and setFlash or extra==true and setBrakeStraight or setBrake,controls,value)
 end
 local f=physics and physics[setters[name]]
 if not callable(f) then return false end
 if name=='flag' then return pcall(f,value) end -- Drapeau du joueur : sans indice de voiture.
 -- Pénalité du joueur : coupure des gaz pendant value secondes, sans indice de voiture.
 if name=='penalty' then return pcall(f,extra or ac.PenaltyType and ac.PenaltyType.SlowDown or K.penaltySlowDown,value) end
 if name=='offset' then return pcall(f,index,value,extra) end
 -- Ligne d'une IA (2.2.0) : fichier, ou nil pour la ligne du circuit ; refus de CSP (false) : un échec.
 -- Relecture de la nuit du 23 déc. : anciennes versions de CSP, qui n'acceptent pas nil : le fichier du circuit lui-même ; et les
 -- consignes de vitesse du circuit (ai_hints.ini) sont données avec la ligne, sinon l'IA les perdait.
 if name=='line' then
  local ok,taken
  if value~=nil then if lineFrom.hints then ok,taken=pcall(f,index,value,lineFrom.hints) else ok,taken=pcall(f,index,value) end
  else ok,taken=pcall(f,index,nil); if (not ok or taken==false) and lineFrom.source then ok,taken=pcall(f,index,lineFrom.source) end end
  return ok and taken~=false,not ok and taken or nil
 end
 if name=='position' then return pcall(f,index,value,extra) end -- position, puis direction
 if name=='tractionMistake' then return pcall(f,index,value,extra) end -- durée, puis sévérité (multiplicateur des gaz)
 if name=='fuel' then return pcall(f,index,value,extra) end -- litres demandés, puis tours avant un arrêt natif
 if name=='tyreKm' then return pcall(f,index,value,extra) end -- Beta 1.42 : roue (0 à 3), puis distance virtuelle (km)
 -- Réparations (Beta 1.20) : carrosserie à value sur ses quatre côtés ; suspensions des quatre roues (défaut du SDK).
 if name=='repairBody' then return pcall(function() return f(index,vec4(value,value,value,value)) end) end
 if name=='repairSuspension' then return pcall(f,index,nil,value) end
 return pcall(f,index,value)
end
function M.new()
 local a={lineuse=M.Lineuse.new(),cars={},allowed=false,errors=0,rejected=0,stores={},dirtyAt=0,dirty=false,lastSave=-math.huge,recoveryDirty=false,storageErrors=0,
  port={present=present,write=write},releaseToken=nil,sessionToken=nil,safety={left=false,right=false,nearest=0},offsetSign=0,aiFunctions={},presets={},presetStores={},menuVisible=false,menuLast=nil,
  flagOverride=false,flagValue=0,flagAt=-math.huge,trackLights=nil,trackLightsSource='',trackLightsFor=nil,laneNoted={}}
 for i=1,K.maxCars do a.cars[i]={owned=false,reset=false,level=nil,aggression=nil,caution=nil,offset=0,brake=0,grip=nil,
  originalLevel=1,originalAggression=0.5,lastWrite=-math.huge,id='',readAt=0,speed=nil,offsetReset=true,rainHint=nil,originalRain=false,pitRequest=false,weatherAt=-math.huge,tyreAt=-math.huge,rainAt=-math.huge,rainLogged=false,
  levelAt=-math.huge,recovered=false,drsBlocked=false,drsAt=-math.huge,stop=false,stopAt=-math.huge,flashEvent=0,flashPulses=0,flashAt=-math.huge,pitAt=-math.huge,tyreVisit=-1,repairVisit=-1,teleportAt=-math.huge,startDelayFor='',placeFor='',placeAt=-math.huge,launchPending=false,launchAt=-math.huge,fuelRequested=-1,fuelSetFor='',fuelBoxed=false,fuelBefore=-1,parked=false,parkAt=-math.huge,teleported=false,redTeleported=false} end
 a.caps=Caps.new(a.port); a.clipboard=M.clipboard
 -- 2.0.8 : aspiration faite par l'app ; structure partagée reprise dès le chargement (tâche orpheline arrêtée).
 a.tow=TowPush.new(); pcall(TowPush.claim,a.tow)
 local ok,timer=pcall(initClock); if ok then a.timer=timer end
 pcall(function()
  if type(physics)=='table' then
   for name,f in pairs(physics) do
    if type(name)=='string' and name:find('AI',1,true) and callable(f) and #a.aiFunctions<K.maxCapabilities then a.aiFunctions[#a.aiFunctions+1]=name end
   end
   table.sort(a.aiFunctions)
  end
 end)
 return a
end
function M.clock(a)
 local timer=a.timer
 if not timer then return nil end
 local ok,result=pcall(timer.read)
 if not ok or type(result)~='number' then
  timer.failures=timer.failures+1; if timer.failures>=K.capabilityFailures then a.timer=nil end
  return nil
 end
 -- Source du chronomètre au journal, une fois (le journal est relié après la création de l'applicateur).
 if not timer.announced and a.note then timer.announced=true; note(a,'INFO','cout par image mesure par: '..timer.source,-1) end
 timer.failures=0; return result
end
-- One permission decision per snapshot, shared by normal writes and restoration.
function M.context(a,frame,valid,final)
 a.allowed=false; a.caps.blocked=true
 a.offline=valid and frame and frame.online==false and frame.replay==false and (frame.count or 0)>0 or false
 -- Unload: restoring never depends on the last read; only an online session (last known frame) blocks it.
 if final and frame and frame.online~=true then a.offline=true end
 a.blocked=not a.offline or (not final and frame.paused~=false)
 return not a.blocked
end
function M.access(a)
 a.allowed=false
 if a.blocked then return false end
 if not physics or not callable(physics.allowed) then return false end
 local ok,allowed=pcall(physics.allowed); a.allowed=ok and allowed==true; a.caps.blocked=not a.allowed
 if not ok then a.errors=a.errors+1 end
 return a.allowed
end
function M.openStore(a)
 local layout={}; for k,v in pairs(C.globalDefaults) do layout[k]=v end
 local ok,store=pcall(ac.storage,layout,'humanai:g:'); if ok then a.stores.g=store end
 local valid,g,errors=pcall(C.validateGlobals,ok and store or C.globalDefaults)
 if not valid then g=C.validateGlobals(C.globalDefaults); errors=1 end
 a.storageErrors=errors+(ok and 0 or 1)
 local profiles={}
 for _,p in ipairs(C.profiles) do
  local defaults=C.defaults(p); local good,s=pcall(ac.storage,defaults,'humanai:p:'..p..':')
  if good then a.stores[p]=s end
  local accepted,normalized,n=pcall(C.validate,p,good and s or defaults)
  profiles[p]=accepted and normalized or defaults
  a.storageErrors=a.storageErrors+(accepted and n or 1)+(good and 0 or 1)
 end
 -- Beta 1.52 : préréglages personnels lus avant la migration (indépendants des réglages globaux), qui les reçoit.
 for i=1,K.maxPresets do
  local opened,slot=pcall(ac.storage,Presets.layout(),'humanai:custom:'..i..':')
  if opened then
   a.presetStores[i]=slot
   local good,entry,errors=pcall(Presets.decode,slot)
   if good then a.presets[i]=entry; if entry and errors>0 then a.storageErrors=a.storageErrors+errors end end
  end
 end
 -- 2.1.0 (src/drivers.lua) : réglages pilote par pilote, un seul texte hors des profils (préréglages et migration
 -- ne le touchent pas) ; entrée illisible ignorée et comptée.
 local opened,store=pcall(ac.storage,{list=''},'humanai:drivers:')
 if opened then a.stores.drivers=store end
 local read,drivers,errors=pcall(function() local d=Drivers.new(opened and store.list or ''); return d,d.errors end)
 a.drivers=read and drivers or Drivers.new('')
 a.storageErrors=a.storageErrors+(read and errors or 1)+(opened and 0 or 1)
 -- Données 1.2.0 : migration unique, sauvegardée à la première occasion.
 local migrated,upgraded,fresh,restored,provisional,repaired=pcall(C.migrate,g,profiles,a.presets)
 if migrated and upgraded then a.upgraded=upgraded; a.firstInstall=fresh==true; a.signsRestored=restored==true; a.signsProvisional=provisional==true; a.signsRepaired=type(repaired)=='string' and repaired or nil; a.dirty=true; a.dirtyAt=0 end
 return g,profiles
end
function M.savePreset(a,entry)
 local at
 for i=1,K.maxPresets do if a.presets[i] and a.presets[i].name==entry.name then at=i; break end end
 if not at then for i=1,K.maxPresets do if not a.presets[i] then at=i; break end end end
 if not at or not a.presetStores[at] then return false end
 local values=Presets.encode(entry)
 local ok=pcall(function()
  a.presetStores[at].name=''
  for key,value in pairs(values) do if key~='name' then a.presetStores[at][key]=value end end
  a.presetStores[at].name=entry.name
 end)
 if ok then a.presets[at]=entry end
 return ok
end
function M.deletePreset(a,index)
 if not U.finite(index) or index%1~=0 or index<1 or index>K.maxPresets or not a.presets[index] or not a.presetStores[index] then return false end
 local ok=pcall(function() a.presetStores[index].name='' end)
 if ok then a.presets[index]=nil end
 return ok
end
-- Options CSP de gui.ini, section [HIDE] (« Hide race flags » : HIDE_RACE_FLAGS) : true ou false, nil si illisible.
local function readOption(key)
 return ac.INIConfig.cspModule(ac.CSPModuleID.GUI):get('HIDE',key,false)
end
-- Beta 1.40 : option masquée par l'app et pas encore relue par CSP : la valeur appliquée par CSP reste celle d'avant
-- (a.cspFrozen, src/cspgui.lua) ; jamais celle du fichier, que CSP n'applique pas encore.
local function readRaceFlagsHidden(a)
 local frozen=a.cspFrozen and a.cspFrozen('HIDE_RACE_FLAGS')
 if frozen~=nil then return frozen end
 return readOption('HIDE_RACE_FLAGS')
end
function M.readFlagsHidden(a)
 local ok,value=pcall(readRaceFlagsHidden,a)
 if ok and type(value)=='boolean' then a.raceFlagsHidden=value elseif ok and type(value)=='number' then a.raceFlagsHidden=value~=0 else a.raceFlagsHidden=nil end
end
-- Visibilité des menus (pause, setup) : la fenêtre suit au changement seulement (plus de fermeture périodique depuis la
-- 1.64 i1, la fenêtre pouvant être ouverte en jeu par le joueur ; le 3e argument des appelants est ignoré).
function M.menu(a,visible)
 a.menuVisible=visible
 local changed=visible~=a.menuLast
 if changed then
  a.menuLast=visible
  -- Relue à chaque ouverture du menu (réglage CSP modifiable en cours de partie).
  if visible then M.readFlagsHidden(a) end
  -- Affinage 1.64 i1 (décision du pilote) : la fenêtre s'ouvre seule dans les menus pause/setup et se referme à leur
  -- sortie, sauf si le joueur l'avait ouverte lui-même en jeu (barre des apps d'AC) : elle reste alors ouverte. En jeu,
  -- elle n'est plus jamais refermée par l'app (fermée par défaut au premier passage hors menu).
  if visible then a.openInGame=M.windowOpenInGame()
  elseif a.openInGame then a.openInGame=false; return end
  -- 2.1.0 (promesse à un joueur, Overtake du 9 décembre) : en ligne, l'app ne commande rien : la fenêtre ne s'ouvre plus
  -- seule dans les menus (écran des stands, pause) ; toujours ouvrable à la main (barre des apps, icône de l'écran des
  -- réglages). a.onlineSession : partie en ligne lue (AdvancedIA.lua, src/snapshot.lua onlineKind), jamais une simple
  -- erreur de lecture.
  if visible and a.onlineSession then return end
  if callable(ac.setWindowOpen) then pcall(ac.setWindowOpen,'main',visible) end
 end
end
-- Affinage 1.64 i1 : fenêtre de réglages ouverte (lecture seule de CSP ; faux si la fonction manque ou échoue).
function M.windowOpenInGame()
 if not callable(ac.isWindowOpen) then return false end
 local ok,opened=pcall(ac.isWindowOpen,windowIDs[1])
 return ok and opened==true
end
-- Beta 1.14 : fenêtre de réglages ramenée une fois à la taille compacte (target) si elle est plus large. Renvoie true
-- quand c'est fait ou impossible (fonction ou fenêtre absente : noté au journal), pour ne jamais réessayer.
function M.compactWindow(a,target)
 if not callable(ac.accessAppWindow) then return true end
 local ok,w=pcall(ac.accessAppWindow,'IMGUI_LUA_AdvancedIA_main')
 if not ok or not w then note(a,'WARN','fenetre de reglages introuvable: taille laissee telle quelle',-1); return true end
 local good,size=pcall(function() return w:size() end)
 if good and size and size.x>target.x+1 then
  local done=pcall(function() w:resize(target) end)
  note(a,'INFO',string.format('fenetre de reglages %s: %.0f x %.0f -> %.0f x %.0f',done and 'compactee' or 'non compactee',size.x,size.y,target.x,target.y),-1)
 end
 return true
end
-- 2.0.2 j : taille du texte de la fenêtre changée par le joueur : fenêtre agrandie (jamais réduite) à la taille compacte
-- multipliée par l'échelle, pour que le texte grossisse sans rien couper. Renvoie true si fait ou impossible.
-- 2.0.8-test2g : id : fenêtre visée ('main' par défaut, 'game' : fenêtre de la barre des apps en jeu).
function M.scaleWindow(a,target,scale,id)
 if not callable(ac.accessAppWindow) or type(scale)~='number' or type(target)~='table' and type(target)~='cdata' then return true end
 local ok,w=pcall(ac.accessAppWindow,'IMGUI_LUA_AdvancedIA_'..(id=='game' and 'game' or 'main'))
 if not ok or not w then return true end
 local good,size=pcall(function() return w:size() end)
 if not good or not size then return true end
 local tx,ty=math.max(size.x,target.x),math.max(size.y,target.y)
 if tx>size.x+1 or ty>size.y+1 then
  -- Taille visée : vecteur fourni par l'interface (taille compacte x échelle), jamais réduit sous la taille actuelle.
  local done=pcall(function() target.x=tx; target.y=ty; w:resize(target) end)
  note(a,'INFO',string.format('fenetre de reglages %s pour le texte x%.1f: %.0f x %.0f -> %.0f x %.0f',done and 'agrandie' or 'non agrandie',scale,size.x,size.y,tx,ty),-1)
 end
 return true
end
function M.baselines(a,frame)
 for i=1,frame.count do
  local car,s=frame.cars[i],a.cars[i]; local known=s.owned and s.id==(car.identity or car.id)
  car.baseLevel=known and s.originalLevel or car.aiLevel; car.baseAggression=known and s.originalAggression or car.aiAggression
 end
end
function M.dirty(a,now) a.dirtyAt=now+K.saveDelay; a.dirty=true end
-- 2.0.9 (relecture) : clés des horloges faites une fois (avant : concaténées à chaque appel), recalées par M.rebase.
local nearKeys=setmetatable({},{__index=function(t,k) local v=k..'NearAt'; t[k]=v; return v end})
M.nearFields={'level','aggression','caution'}
function M.rebase(a,amount)
 if a.dirty then a.dirtyAt=a.dirtyAt-amount end
 a.lastSave=a.lastSave-amount
 a.caps.probeAt=a.caps.probeAt-amount
 if a.flagAt>-math.huge then a.flagAt=a.flagAt-amount end
 for i=1,K.maxCars do
  local s=a.cars[i]; s.lastWrite=s.lastWrite-amount; s.readAt=s.readAt-amount; s.weatherAt=s.weatherAt-amount; s.tyreAt=s.tyreAt-amount; s.rainAt=s.rainAt-amount; s.levelAt=s.levelAt-amount
  s.pitAt=s.pitAt-amount; s.stopAt=s.stopAt-amount; s.parkAt=s.parkAt-amount; s.teleportAt=s.teleportAt-amount; s.flashAt=s.flashAt-amount; s.drsAt=s.drsAt-amount
  if U.finite(s.unparkKickAt) then s.unparkKickAt=s.unparkKickAt-amount end -- 2.0.9.1
  if s.refusedLog then for key,v in pairs(s.refusedLog) do s.refusedLog[key]=v-amount end end -- relecture du 14 décembre
  if U.finite(s.placeAt) then s.placeAt=s.placeAt-amount end; if s.poseCheck then s.poseCheck=s.poseCheck-amount end; if U.finite(s.launchAt) then s.launchAt=s.launchAt-amount end; if U.finite(s.scKickAt) then s.scKickAt=s.scKickAt-amount end
  -- Beta 1.52 : sortie du stand de la voiture de sécurité chronométrée aussi après un recalage du temps.
  if U.finite(s.scReleasedAt) then s.scReleasedAt=s.scReleasedAt-amount end
  -- 2.0.9 (relecture) : petits écarts attendus (field) recalés aussi.
  for _,n in ipairs(M.nearFields) do local k=nearKeys[n]; if U.finite(s[k]) then s[k]=s[k]-amount end end
 end
 -- Beta 1.52 : relecture de « Hide race flags » et drapeau resté affiché, recalés aussi (la fenêtre hors menu suit
 -- l'horloge des images de AdvancedIA.lua, jamais recalée).
 if U.finite(a.hiddenReadAt) then a.hiddenReadAt=a.hiddenReadAt-amount end
 if U.finite(a.flagLeftoverAt) then a.flagLeftoverAt=a.flagLeftoverAt-amount end
end
function M.save(a,g,profiles,now,replay,force)
 -- 2.1.0 : un réglage pilote par pilote changé (src/drivers.lua) compte comme un réglage changé.
 local drivers=a.drivers
 if drivers and drivers.dirty and a.stores.drivers and not a.dirty then a.dirty=true; a.dirtyAt=now end
 if replay or not a.dirty or not force and (now<a.dirtyAt or now-a.lastSave<K.saveDelay) then return end
 local valid=C.validateGlobals(g)
 local ok=pcall(function()
  if a.stores.g then for k in pairs(C.globalDefaults) do a.stores.g[k]=valid[k] end end
  if drivers and drivers.dirty and a.stores.drivers then a.stores.drivers.list=Drivers.encode(drivers.map); drivers.dirty=false end
  for _,p in ipairs(C.profiles) do
   local v=C.validate(p,profiles[p]); local store=a.stores[p]
   if store then for k in pairs(v) do store[k]=v[k] end end
  end
 end)
 if ok then a.lastSave=now; a.dirtyAt=0; a.dirty=false else a.errors=math.min(K.counterMax,a.errors+1) end
end
-- final : déchargement de l'app, sans image suivante. Restitution aussi en pause, en replay, aux stands et hors piste ;
-- seul l'offset reste soumis à la piste et à l'occupation, jamais d'après des positions de replay.
-- Stratégie pluie native rendue à son état d'origine.
local function restoreRain(a,s,car)
 if s.rainHint~=nil and Caps.restoreCall(a.caps,'rain',car.index,s.originalRain) then s.rainHint=nil; a.recoveryDirty=true end
end
-- Livrée d'origine rendue à une voiture habillée en voiture de sécurité (elle ne l'est plus, ou l'app se décharge).
-- off : app coupée, voitures plus lues (car.valid faux) : dernière voiture connue à cette place.
local function restoreSkin(s,car,off)
 if not s.skinOriginal then return end
 local original=s.skinOriginal; s.skinOriginal=nil; s.skinApplied=nil
 if (car.valid or off and (car.id or '')~='') and callable(ac.findNodes) and callable(ac.getFolder) then
  pcall(function() ac.findNodes('carRoot:'..car.index):applySkin(ac.getFolder(ac.FolderID.ContentCars)..'/'..car.id..'/skins/'..original) end)
 end
end
-- 2.2.0 (décision du pilote du 22 déc.) : app coupée par son interrupteur : livrée rendue aussitôt, plus seulement au déchargement.
function M.releaseSkins(a,frame) for i=1,frame.count do local s=a.cars[i]; if s and s.skinOriginal then restoreSkin(s,frame.cars[i],true) end end end
-- Beta 1.58 (MJFox, Overtake) : une voiture gardée par l'app n'est plus commandée dans la voie des stands (arrivée, arrêt,
-- fin de session) ; ses dernières valeurs y restaient (décalage, vitesse limitée, prudence…) et l'envoyaient dans le mur.
-- Rendue à AC dans la voie : décalage ramené à 0 par une rampe courte (une file, aucun voisin à ménager), puis niveau,
-- agressivité, prudence, grip et vitesse d'origine. La demande d'arrêt, l'accélérateur et le frein gardent leur chemin ;
-- une voiture garée, retenue ou de sécurité (tenue exprès) n'est pas touchée ; la propriété reste (reprise à la sortie).
local function laneRelease(a,s,car,now,i)
 if not now or s.parked or s.stop or s.scHeld or i==a.caps.probeIndex or i==a.calibrationIndex then s.laneAt=nil; return end
 local dt=s.laneAt and math.max(0,math.min(K.laneReleaseStep,now-s.laneAt)) or 0; s.laneAt=now
 local released=false
 if s.offset~=0 or not s.offsetReset then
  local step=K.laneReleaseRate*dt; local value=math.abs(s.offset)<=step+K.offsetEpsilon and 0 or s.offset-U.sign(s.offset)*step
  if (value~=s.offset or value==0) and Caps.restoreCall(a.caps,'offset',car.index,value,false) then
   -- Point de reprise marqué une fois, au retour à 0 (pas à chaque pas de la rampe).
   released=released or s.offset~=0; s.offset=value; s.offsetReset=value==0; if value==0 then s.offsetSign=nil; a.recoveryDirty=true end
  end
 end
 if s.speed~=nil and Caps.restoreCall(a.caps,'speed',car.index,K.unlimitedSpeed) then s.speed=nil; released=true; a.recoveryDirty=true end
 -- 2.0.5 (relecture, tour 2) : valeurs rendues remises aussi dans l'image du moment (voir M.restore).
 if s.level~=nil and Caps.restoreCall(a.caps,'level',car.index,s.originalLevel) then s.level=nil; car.aiLevel=s.originalLevel; a.recoveryDirty=true end
 if s.aggression~=nil and Caps.restoreCall(a.caps,'aggression',car.index,s.originalAggression) then s.aggression=nil; car.aiAggression=s.originalAggression; a.recoveryDirty=true end
 if s.caution~=nil and Caps.restoreCall(a.caps,'caution',car.index,K.defaultCaution) then s.caution=nil; a.recoveryDirty=true end
 if s.grip~=nil and Caps.restoreCall(a.caps,'grip',car.index,K.gripBase) then s.grip=nil; a.recoveryDirty=true end
 -- Une ligne par voiture et par session, seulement pour un décalage ou une vitesse limitée restés (les valeurs dangereuses).
 if released then
  local key=(car.finished and 'f:' or 'p:')..(car.identity or car.id or tostring(i))
  if not a.laneNoted[key] then
   a.laneNoted[key]=true
   note(a,'INFO',string.format(car.finished and 'voiture rendue a AC apres l arrivee: %s' or 'voiture rendue a AC dans la voie des stands: %s',car.name~='' and car.name or car.id),i)
  end
 end
end

-- Auxiliary controls belong to an entry, never to its replacement in a slot.
local function clearAux(s)
 s.ersSent=nil; s.ersForce=false; s.ersOrig=nil; s.air=nil; s.coldHint=nil; s.coldBase=nil; s.coldBaseId=nil
 s.throttle=nil; s.scHeld=false; s.parked=false; s.stop=false; s.pitRequest=false; s.fuelRequested=-1; s.line=nil; s.lineKind=nil; s.lineSent=nil; s.lineAt=nil; s.linePlace=nil
end
local function releaseSafetyCar(a,s,car)
 -- These two counters are independent. If CSP rejects one, retain the
 -- outstanding release across the next tick and the recovery checkpoint.
 if s.scDelay~=false then s.scDelay=a.caps.startDelay.reason~='missing' and not Caps.restoreCall(a.caps,'startDelay',car.index,0) end
 if s.scStop~=false then s.scStop=a.caps.stop.reason~='missing' and not Caps.restoreCall(a.caps,'stop',car.index,0) end
 s.scHeld=s.scDelay or s.scStop
 if not s.scHeld then s.scHoldAt=-math.huge end
 a.recoveryDirty=true
end
-- keepParked : fin de session, les voitures garées restent garées (rendues à la session suivante ou au déchargement).
function M.restore(a,frame,pendingOnly,now,final,keepParked)
 if not a.allowed or frame.online or not final and (frame.replay or frame.paused) then for i=1,K.maxCars do if a.cars[i].owned then a.cars[i].reset=true end end; return end
 if not pendingOnly and a.flagOverride and Caps.restoreCall(a.caps,'flag',-1,K.flagNone) then a.flagOverride=false; a.flagValue=K.flagNone; a.recoveryDirty=true; M.flagReleased(a); note(a,'INFO','panneaux lumineux du circuit: rendus a AC (commandes rendues)',-1) end
 if final then M.releaseBlackFlag(a) end
 -- 2.0.8.1 : liste de prudence vidée ; 2.2.0 (relecture du 22 déc.) : à toute restitution complète (app coupée, séance
 -- finie), plus seulement au déchargement : une voiture rendue à AC n'y est plus.
 if (final or not pendingOnly) and (a.cautionList or '')~='' then local due=a.cautionAt; M.publishCaution(a,frame,now or 0,true); a.cautionAt=due end
 if not pendingOnly then M.coldHintRelease(a,frame) end -- 2.0.8.1 pneus froids : indice de grip rendu (arrêt de l'app, restitution finale)
 if not pendingOnly then M.releaseDrs(a,frame) end
 -- Beta 1.64 : clignotants des IA éteints.
 if not pendingOnly then M.Signals.release(a,frame,Caps) end
 for i=1,frame.count do
  local car=frame.cars[i]; local s=a.cars[i]
  if final then restoreSkin(s,car) end
  -- Attente de sortie des stands en cours (essais, qualifications) : annulée à la restitution, l'IA part aussitôt.
  if not pendingOnly and s.startDelayFor~='' and car.valid then
   if car.player or not car.control or not car.inPitBox or s.delayID~=(car.identity or car.id)
     or Caps.restoreCall(a.caps,'startDelay',car.index,0) then
    s.startDelayFor=''; s.delayID=nil
   end
  end
  if s.owned and (not pendingOnly or s.reset) then
   s.reset=true
   if s.line and car.valid and s.id==(car.identity or car.id) then M.Lineuse.drop(a.lineuse,a,s,car,Caps,s.offset) end
   if car.valid and s.id~=(car.identity or car.id) then clearAux(s); s.owned=false; s.reset=false; s.offset=0; s.offsetSign=nil; s.recovered=false; a.recoveryDirty=true end
   if s.owned and car.valid and car.player then M.handBack(a,s,car,frame,i,now,final) end
   local mine=s.owned and car.valid and car.control and not car.player and (car.identity or car.id)==s.id
   if mine and s.stop and Caps.restoreCall(a.caps,'stop',car.index,0) then s.stop=false; a.recoveryDirty=true end
   if mine and s.parked and not keepParked and Caps.restoreCall(a.caps,'park',car.index,false) then s.parked=false; s.parkAt=-math.huge; a.recoveryDirty=true end
   -- Beta 1.50 : voiture de sécurité retenue par l'attente d'AC : attente levée à la restitution.
   if mine and s.scHeld and not keepParked then releaseSafetyCar(a,s,car) end
   -- Frein additionnel relâché aussi hors conduite (stands, hors piste) : seule écriture de frein admise aux stands.
   if mine and s.brake~=0 and Caps.restoreCall(a.caps,'brake',car.index,0) then s.brake=0; a.recoveryDirty=true end
   if mine and (final or not car.offtrack) then
    restoreRain(a,s,car)
    -- Dans la voie des stands, l'annulation attend la sortie : false bloquerait l'arrêt en cours (SDK).
    if s.pitRequest and (final or not car.pit) and Caps.restoreCall(a.caps,'pit',car.index,false) then s.pitRequest=false; a.recoveryDirty=true end
   end
   -- Demande de carburant rendue à AC (math.huge : plus de remplacement).
   if mine and s.fuelRequested>=0 and Caps.restoreCall(a.caps,'fuel',car.index,math.huge) then s.fuelRequested=-1; s.fuelLogged=nil; a.recoveryDirty=true end
   local driving=mine and not car.pit and not car.offtrack
   -- Beta 1.63 : tour de décélération en cours (M.cooldown) : plafond et décalage laissés à ce tour.
   local cool=s.cooling and not final and not car.pit
   if driving or final and mine then
    local good=s.offsetReset==true and s.offset==0
    -- Beta 1.52 : au déchargement (aucune image ne suit), décalage rendu à 0 sans condition (aux stands, hors piste, en
    -- replay ou voisin trop près) : sinon AC le gardait jusqu'à la fin de la partie.
    if not good and final then good=Caps.restoreCall(a.caps,'offset',car.index,0,false); s.offsetReset=good
    -- 2.0.6 o (relecture, tour 9, V) : voiture de la mesure du sens latéral en cours (a.calibrationIndex) : son décalage
    -- est rendu par la mesure (Calibration.cancel, côté du retour jugé sur son déplacement mesuré) ; avant : aussi ici,
    -- jugé avec le sens courant (s.offsetSign vide pour la mesure), vers une voiture à côté quand ce sens provisoire
    -- était faux.
    elseif not good and driving and not frame.replay and not cool and i~=a.calibrationIndex then
     Perception.occupancy(frame.cars,frame.count,i,a.g or C.globalDefaults,a.safety)
     -- 2.0.6 m (relecture, tour 7, T) : côté du retour jugé avec le sens latéral sous lequel ce décalage a été écrit
     -- (s.offsetSign) ; sens courant s'il est inconnu (décalage de la mesure, point de reprise d'une version plus
     -- ancienne) ; avant : sens courant toujours, faux après une nouvelle mesure qui l'a changé (retour à 0 vers une
     -- voiture à côté).
     local sign=s.offsetSign or a.offsetSign
     local canonical=s.offset*(sign==0 and 1 or sign)
     local safe=not (canonical>0 and a.safety.left or canonical<0 and a.safety.right)
     if sign==0 then safe=not a.safety.left and not a.safety.right end
     if safe then good=Caps.restoreCall(a.caps,'offset',car.index,0,false); s.offsetReset=good end
    end
    -- 2.0.5 (relecture, tour 2 : séance changée pendant la mesure du sens latéral, ou script rechargé) : niveau et
    -- agressivité d'origine remis aussi dans l'image du moment, lue avant cette écriture : une reprise de la voiture
    -- dans la même image (mesure, sonde du niveau) prenait sinon les valeurs de l'app pour celles d'origine, les
    -- rendait au jeu au déchargement et s'en servait de base. Jamais pour la voiture sondée (verdict de la sonde).
    if s.level~=nil then if Caps.restoreCall(a.caps,'level',car.index,s.originalLevel) then s.level=nil; if i~=a.caps.probeIndex then car.aiLevel=s.originalLevel end else good=false end end
    if s.aggression~=nil then if Caps.restoreCall(a.caps,'aggression',car.index,s.originalAggression) then s.aggression=nil; car.aiAggression=s.originalAggression else good=false end end
    if s.caution~=nil then if Caps.restoreCall(a.caps,'caution',car.index,K.defaultCaution) then s.caution=nil else good=false end end
    if s.grip~=nil then if Caps.restoreCall(a.caps,'grip',car.index,K.gripBase) then s.grip=nil else good=false end end
    if s.brake~=0 then good=false end
    if s.speed~=nil then if cool then good=false elseif Caps.restoreCall(a.caps,'speed',car.index,K.unlimitedSpeed) then s.speed=nil else good=false end end
    if s.throttle~=nil then if Caps.restoreCall(a.caps,'throttle',car.index,1) or not a.caps.throttle.available then s.throttle=nil else good=false end end
    -- A control whose capability is gone cannot be given back: dropped, the car is always released. The cold-tyre
    -- hint (M.coldHint, M.coldHintRelease) and the Safety Car hold (releaseSafetyCar) never keep a car, as in 2.1.0.
    if s.ersSent~=nil then
     if Caps.restoreCall(a.caps,'ers',car.index,s.ersOrig or 0) or not a.caps.ers.available then s.ersSent=nil; s.ersForce=false; a.recoveryDirty=true else good=false end
    end
    if s.air~=nil then if Caps.restoreCall(a.caps,'air',car.index,1) or not a.caps.air.available then s.air=nil; a.recoveryDirty=true else good=false end end
    if s.rainHint~=nil or s.pitRequest or s.stop or s.parked or s.fuelRequested>=0 then good=false end
    if good then s.owned=false; s.reset=false; s.offset=0; s.offsetSign=nil; s.level=nil; s.aggression=nil; s.caution=nil; s.grip=nil; s.brake=0; s.speed=nil; s.recovered=false; s.restoredAt=now; s.justRestored=true; a.recoveryDirty=true end
   end
  end
  -- Beta 1.58 : voiture gardée dans la voie des stands (pas au déchargement, traité ci-dessus) : rendue à AC.
  if not final and s.owned and car.valid and car.control and not car.player and car.pit and (car.identity or car.id)==s.id then laneRelease(a,s,car,now,i)
  else s.laneAt=nil end
 end
end
local function send(a,s,name,index,value,epsilon)
 if not U.finite(value) then a.rejected=a.rejected+1; return false end
 local old=s[name]
 if old==nil or math.abs(value-old)>=epsilon then
  if Caps.call(a.caps,name,index,value) then if old==nil then a.recoveryDirty=true end; s[name]=value; return true end
 end
 return false
end
-- 2.1.0 (signalé par le pilote le 10 décembre : niveau 110 % réglé, 109 % écrit pour quelques IA) : sous le seuil
-- epsilon, la valeur écrite pouvait rester pour toujours juste à côté de la cible (lissage qui s'en approche par petits
-- pas). Un petit écart qui dure K.readbackPeriod s est maintenant écrit lui aussi (now fourni par l'appelant).
local function field(a,s,name,index,owned,value,epsilon,original,now)
 if owned~=false then
  if a.caps[name].available then
   local old=s[name]
   local key=nearKeys[name]
   if now and old~=nil and U.finite(value) and math.abs(value-old)<epsilon and math.abs(value-old)>1e-6 then
    if not s[key] then s[key]=now elseif now-s[key]>=K.readbackPeriod then send(a,s,name,index,value,0); s[key]=nil end
   else
    if send(a,s,name,index,value,epsilon) or now then s[key]=nil end
   end
  end
 elseif s[name]~=nil and Caps.restoreCall(a.caps,name,index,original) then s[name]=nil; a.recoveryDirty=true end
end
-- 2.2.0 (relecture de la nuit du 23 décembre) : voiture du joueur conduite par l'app puis reprise. Toutes les restitutions ordinaires
-- exigent une IA : rien n'était rendu, ni la densité d'air, ni le mode MGU-K, ni un frein du radar en cours. Un humain au volant :
-- tout ce qui agit sur sa voiture est remis à neutre dans la même image. AC toujours au volant (arrivée franchie, app coupée) :
-- réglages d'IA compris. Écritures directes, hors du compte des échecs (elles ne coupent jamais une fonction pour les autres).
function M.handBack(a,s,car,frame,i,now,final)
 if (car.identity or car.id)~=s.id then return end
 local auto=car.autopilot==true; local kind=auto and 'auto' or 'human'
 if s.handed==kind then return end
 local port,left,more=a.caps.port,false,false
 local function back(name,value,extra,free)
  if not port.present(name) then return true end
  local ok=port.write(name,car.index,value,extra); if not ok and not free then left=true end; return ok or free==true
 end
 -- Ce qui agit sur la voiture d'un humain.
 if s.brake~=0 and back('brake',0) then s.brake=0 end
 if s.air~=nil and back('air',1) then s.air=nil end
 if s.ersSent~=nil and back('ers',s.ersOrig or 0) then s.ersSent=nil; s.ersForce=false end
 if s.parked and back('park',false) then s.parked=false; s.parkAt=-math.huge end
 -- Réglages d'IA : rendus aussi (limite de vitesse d'une VSC relue plus tard par le pilote automatique, déplacement attendu par une
 -- nouvelle mesure du sens latéral) ; un refus de CSP, un humain au volant, est sans suite (free).
 local free=not auto
 if s.stop and back('stop',0,nil,free) then s.stop=false; s.stopAt=-math.huge end
 if s.throttle~=nil and back('throttle',1,nil,free) then s.throttle=nil end
 if s.speed~=nil and back('speed',K.unlimitedSpeed,nil,free) then s.speed=nil end
 if s.grip~=nil and back('grip',K.gripBase,nil,free) then s.grip=nil end
 if s.caution~=nil and back('caution',K.defaultCaution,nil,free) then s.caution=nil end
 if s.level~=nil and back('level',s.originalLevel,nil,free) then s.level=nil end
 if s.aggression~=nil and back('aggression',s.originalAggression,nil,free) then s.aggression=nil end
 if s.rainHint~=nil and back('rain',s.originalRain,nil,free) then s.rainHint=nil end
 if s.fuelRequested>=0 and back('fuel',math.huge,nil,free) then s.fuelRequested=-1; s.fuelLogged=nil end
 if s.pitRequest then if auto and car.pit then more=true elseif back('pit',false,nil,free) then s.pitRequest=false end end
 -- Déplacement : AC toujours au volant, retour en douceur et jamais vers une voiture à côté (comme M.restore).
 if s.offset~=0 then
  -- Au déchargement (final), aucune image ne suit : d'un coup. Sinon même vitesse de retour que laneRelease, au temps réel.
  local step=0; local pace=0
  if auto and not final then local dt=now and s.laneAt and math.max(0,math.min(K.laneReleaseStep,now-s.laneAt)) or 0; s.laneAt=now; pace=K.laneReleaseRate*dt end
  if auto and not final and math.abs(s.offset)>pace+K.offsetEpsilon then
   Perception.occupancy(frame.cars,frame.count,i,a.g or C.globalDefaults,a.safety)
   local sense=s.offsetSign or a.offsetSign; local canonical=s.offset*(sense==0 and 1 or sense)
   more=true; step=canonical>0 and a.safety.left or canonical<0 and a.safety.right; step=step and s.offset or s.offset-U.sign(s.offset)*pace
  end
  if step~=s.offset and back('offset',step,false,free) then s.offset=step end
 end
 if s.offset==0 then s.offsetReset=true end
 if more and not left then return end
 s.handTries=(s.handTries or 0)+1
 if not left or s.handTries>=K.handTries then
  s.handed=kind; s.handTries=0; a.recoveryDirty=true; if not left then s.owned=false; s.reset=false; s.offsetSign=nil end
  note(a,left and 'WARN' or 'INFO',left and 'voiture rendue: remise a neutre incomplete' or auto and 'voiture rendue a AC: reglages de l app remis a neutre' or 'volant repris par le joueur: reglages de l app remis a neutre',car.index+1)
 end
end
local function claim(a,s,car,now)
 if s.owned and s.id==(car.identity or car.id) then return end
 -- Beta 1.52 : autre voiture dans l'emplacement (déjà prise une fois) : sorties de la voiture de sécurité comptées pour
 -- la précédente oubliées.
 if s.id~='' and s.id~=(car.identity or car.id) then clearAux(s); s.scEscapes=nil; s.runFuelVisit=nil end
 s.id=car.identity or car.id
 if s.restoredAt~=now then s.originalLevel=car.aiLevel; s.originalAggression=car.aiAggression end
 s.owned=true; s.recovered=false; a.recoveryDirty=true
 s.offset=0; s.offsetSign=nil; s.level=nil; s.aggression=nil; s.caution=nil; s.brake=0; s.grip=nil; s.speed=nil; s.offsetReset=true
 s.rainHint=nil; if s.restoredAt~=now then s.originalRain=car.nativeRainTyres==true end; s.pitRequest=false; s.weatherAt=-math.huge; s.tyreAt=-math.huge; s.stop=false; s.stopAt=-math.huge
 s.rainAt=-math.huge; s.rainLogged=false
 s.pitAt=-math.huge; s.tyreVisit=-1
end
local function weather(a,s,car,cmd,now)
 if not car.valid or not car.control or car.player or car.offtrack then return end
 if cmd.weatherManaged and (not s.reset or car.pit) then
  claim(a,s,car,now)
  -- Tant que l'état natif correspond déjà à la décision, la stratégie pluie de CSP n'est pas forcée.
  local native=car.nativeRainTyresKnown and s.rainHint==nil and car.nativeRainTyres==cmd.weatherRain
  if a.caps.rain.available and s.rainHint~=cmd.weatherRain and not native and Caps.call(a.caps,'rain',car.index,cmd.weatherRain) then s.rainHint=cmd.weatherRain; s.rainAt=now+K.rainReassertGap; a.recoveryDirty=true end
  -- Beta 1.55 (essais du 9 novembre à Imola : IA vues en pneus pluie sur piste sèche) : consigne « sec » déjà donnée mais
  -- drapeau pluie de CSP revenu : consigne redonnée, au plus une fois par K.rainReassertGap s, notée une fois par voiture.
  if s.rainHint==false and not cmd.weatherRain and car.nativeRainTyresKnown and car.nativeRainTyres and now>=s.rainAt and a.caps.rain.available then
   s.rainAt=now+K.rainReassertGap
   if Caps.call(a.caps,'rain',car.index,false) and not s.rainLogged then s.rainLogged=true; note(a,'INFO','pneus pluie de CSP revenus sur piste seche: consigne sec redonnee',car.index+1) end
  end
  -- Gomme inadaptée dans la voie des stands : changée aussitôt, même en roulant (les IA apparaissent souvent aux stands
  -- en intermédiaires sur piste sèche et repartent avant le contrôle suivant).
  local lane=car.pit and cmd.weatherCompound>=0 and car.compoundIndex~=cmd.weatherCompound
  if not car.pit then s.weatherLaneNoted=nil end
  if now>=s.weatherAt or lane then
   s.weatherAt=now+K.weatherPeriod
   if cmd.weatherCompound>=0 and (car.pit or cmd.weatherGrid and car.kmh<=K.tyreStopSpeed) and car.compoundIndex~=cmd.weatherCompound and now>=s.tyreAt and a.caps.tyres.available then
    local before=car.compoundIndex
    if Caps.call(a.caps,'tyres',car.index,cmd.weatherCompound) then
     s.tyreAt=now+K.tyreWriteGap
     local names=car.tyreNames or {}
     -- Fusion 1.61 (Zandvoort, 11 novembre : cinq lignes en 25 s pour la même voiture) : une ligne par passage aux
     -- stands et par gomme demandée ; la consigne, elle, reste redonnée tant que la gomme montée n'a pas changé.
     local laneKey=car.pit and cmd.weatherCompound or nil
     if laneKey==nil or s.weatherLaneNoted~=laneKey then s.weatherLaneNoted=laneKey
     note(a,'INFO',string.format('pneus adaptes a la meteo %s: %s -> %s (%s)',car.inPitBox and 'aux stands' or car.pit and 'dans la voie des stands' or 'a l arret au depart',
      tostring(names[before] or before),tostring(names[cmd.weatherCompound] or cmd.weatherCompound),cmd.weatherRain and 'pluie' or 'sec'),car.index+1)
     end
    end
   end
  end
 elseif s.owned and s.id==(car.identity or car.id) then
  restoreRain(a,s,car)
 end
end
-- Nom d'une gomme pour le journal : nom court et nom long (Beta 1.24).
local function tyreLabel(car,index)
 if index==nil then return '?' end
 return ((car.tyreNames and car.tyreNames[index]) or '?')..((car.tyreLongNames and car.tyreLongNames[index]) and ' '..car.tyreLongNames[index] or '')
end
-- Demande de passage aux stands, seul arbitre de la météo et des règles. Elle reste active dans la voie des stands
-- jusqu'à l'arrêt ; false n'est envoyé que pour une demande de l'app, car il bloquerait aussi un arrêt natif (SDK).
-- Beta 1.59 (strategyStartVariety, src/startvar.lua) : gomme de départ variée, posée une fois par voiture et par session,
-- à l'arrêt sur la grille, avant le départ.
local function startTyre(a,s,car,cmd,now)
 local target=cmd.startCompound or -1
 if target<0 or not car.valid or not car.control or car.player or car.pit or (car.kmh or 0)>K.tyreStopSpeed or not a.caps.tyres.available then return end
 local id=car.identity or car.id
 if s.startId==id and s.startSession==a.session and s.startGen==a.sessionGen then return end
 if car.compoundIndex==target then s.startId=id; s.startSession=a.session; s.startGen=a.sessionGen; return end
 if now<s.tyreAt then return end
 claim(a,s,car,now)
 local before=car.compoundIndex
 if Caps.call(a.caps,'tyres',car.index,target) then
  s.tyreAt=now+K.tyreWriteGap; s.startId=id; s.startSession=a.session; s.startGen=a.sessionGen
  note(a,'INFO',string.format('strategie de depart: %s part en %s au lieu de %s (%s, place %s)',car.name or '',tyreLabel(car,target),tyreLabel(car,before),cmd.startDir or '',(cmd.startPlace or 0)>0 and tostring(cmd.startPlace) or '?'),car.index+1)
 end
end
local function pitRequest(a,s,car,cmd,now)
 if not car.valid or not car.control or car.player or car.offtrack then return end
 local managed=(cmd.weatherManaged or cmd.rulePit) and (not s.reset or car.pit)
 if managed then
  claim(a,s,car,now)
  if now>=s.pitAt then
   s.pitAt=now+K.weatherPeriod
   if (cmd.weatherManaged and cmd.weatherPit or cmd.rulePit) and a.caps.pit.available then
    if not car.pit and Caps.call(a.caps,'pit',car.index,true) then s.pitRequest=true; a.recoveryDirty=true end
   -- Beta 1.58 : servie dans ce passage de la voie et sortie de l'emplacement (cmd.laneServed, pits.lua) : demande levée
   -- dans la voie aussi (l'arrêt est fait ; restée active, AC ramenait la voiture à son emplacement en boucle).
   elseif s.pitRequest and (not car.pit or cmd.laneServed) and Caps.restoreCall(a.caps,'pit',car.index,false) then s.pitRequest=false; a.recoveryDirty=true end
  end
 elseif s.pitRequest and s.owned and s.id==(car.identity or car.id) and (not car.pit or cmd.laneServed) and Caps.restoreCall(a.caps,'pit',car.index,false) then s.pitRequest=false; a.recoveryDirty=true end
 -- Arrêt réglementaire : un train de pneus par passage à l'emplacement. Une autre voiture dans l'emplacement de la
 -- liste (changement de pilote ou de voiture) repart de zéro.
 if s.tyreVisit>=0 and s.id~=(car.identity or car.id) then s.tyreVisit=-1 end
 if cmd.pitCompound>=0 and car.inPitBox and car.kmh<=K.tyreStopSpeed and s.tyreVisit~=cmd.pitVisit and now>=s.tyreAt and a.caps.tyres.available then
  claim(a,s,car,now)
  -- Journal (Beta 1.24) : gomme posée et gomme d'avant, avec leurs noms (variantes d'adhérence d'un même mod).
  if Caps.call(a.caps,'tyres',car.index,cmd.pitCompound) then s.tyreVisit=cmd.pitVisit; s.tyreAt=now+K.tyreWriteGap; note(a,'INFO',string.format('pneus poses: composé %d (%s), avant %s (%s)',cmd.pitCompound,tyreLabel(car,cmd.pitCompound),tostring(car.compoundIndex or '?'),tyreLabel(car,car.compoundIndex)),car.index+1) end
 end
 -- Réparations (Beta 1.20) : une fois par passage à l'emplacement, voiture arrêtée ; seuls les dégâts lus sont réparés.
 if s.repairVisit>=0 and s.id~=(car.identity or car.id) then s.repairVisit=-1 end
 if cmd.pitRepair and car.inPitBox and car.kmh<=K.tyreStopSpeed and s.repairVisit~=cmd.pitVisit then
  claim(a,s,car,now); s.repairVisit=cmd.pitVisit
  local damage,worn,life=car.damageBody or 0,car.damageSuspension or 0,car.engineLife or K.engineLifeNew
  local body=damage>0 and Caps.call(a.caps,'repairBody',car.index,0)
  local suspension=worn>0 and Caps.call(a.caps,'repairSuspension',car.index,0)
  local engine=life<K.engineLifeNew and Caps.call(a.caps,'repairEngine',car.index,K.engineLifeNew)
  -- Journal (Beta 1.23) : seulement si quelque chose a été réparé (sans dégât lu à l'arrêt : déjà réparé par AC).
  if body or suspension or engine then
   note(a,'INFO',string.format('reparations: carrosserie %.0f km/h%s, suspensions %.2f%s, moteur %.0f%s ; reparation AC en cours: %s',damage,body and ' (reparee)' or '',
    worn,suspension and ' (reparees)' or '',life,engine and ' (neuf)' or '',car.repairingNative and 'oui' or 'non'),car.index+1)
  end
 end
 -- Carburant demandé à l'arrêt forcé (écrit avant l'emplacement, au litre près), rendu à AC sans demande de l'app.
 if cmd.fuelTarget>=0 and a.caps.fuel.available then
  local liters=math.floor(cmd.fuelTarget+0.5)
  if liters~=s.fuelRequested and not car.inPitBox then
   claim(a,s,car,now)
   if Caps.call(a.caps,'fuel',car.index,liters,cmd.fuelLaps) then
    s.fuelRequested=liters; a.recoveryDirty=true
    -- Beta 1.47 : au journal seulement quand la demande change d'au moins K.fuelLogStep L (avant : une ligne par litre).
    if not s.fuelLogged or math.abs(liters-s.fuelLogged)>=K.fuelLogStep then
     s.fuelLogged=liters
     note(a,'INFO',string.format('carburant demande: %d L (%.1f L a bord), %d tour(s) avant un arret natif',liters,car.fuel or -1,cmd.fuelLaps),car.index+1)
    end
   end
  end
 elseif s.fuelRequested>=0 and s.owned and s.id==(car.identity or car.id) and not car.inPitBox and Caps.restoreCall(a.caps,'fuel',car.index,math.huge) then s.fuelRequested=-1; s.fuelLogged=nil; a.recoveryDirty=true end
 -- Plein de course avant le départ (sans ravitaillement prévu) : une fois par voiture et par session.
 -- Beta 1.52 : clé avec le numéro de passage de nextSession (une course recommencée garde le même indice de session).
 local fuelKey=cmd.fuelSet>=0 and (car.identity or car.id)..'|'..(a.session or 0)..'|'..(a.sessionGen or 0)
 if fuelKey and s.fuelSetFor~=fuelKey and a.caps.fuelSet.available then
  claim(a,s,car,now)
  if Caps.call(a.caps,'fuelSet',car.index,cmd.fuelSet) then s.fuelSetFor=fuelKey; note(a,'INFO',string.format('carburant au depart: %.1f L (%.1f L avant)',cmd.fuelSet,car.fuel or -1),car.index+1) end
 end
 -- Beta 1.59 : carburant d'un passage en piste (essais et qualifications, src/runs.lua), posé une fois par passage à
 -- l'emplacement, voiture arrêtée (le tour en cours, à l'arrêt, n'est pas un tour lancé).
 if s.runFuelVisit and s.id~=(car.identity or car.id) then s.runFuelVisit=nil end
 if (cmd.runFuelSet or -1)>=0 and car.inPitBox and car.kmh<=K.tyreStopSpeed and s.runFuelVisit~=cmd.runFuelVisit and a.caps.fuelSet.available then
  claim(a,s,car,now)
  if Caps.call(a.caps,'fuelSet',car.index,cmd.runFuelSet) then s.runFuelVisit=cmd.runFuelVisit; note(a,'INFO',string.format('carburant du passage: %.1f L (%.1f L avant)',cmd.runFuelSet,car.fuel or -1),car.index+1) end
 end
 -- Journal : carburant à l'entrée et à la sortie de l'emplacement (sens de la demande vérifié en jeu).
 if car.inPitBox and not s.fuelBoxed then s.fuelBoxed=true; s.fuelBefore=car.fuel or -1
 elseif not car.inPitBox and s.fuelBoxed then
  s.fuelBoxed=false
  if s.fuelRequested>=0 then note(a,'INFO',string.format('carburant: %.1f L avant l arret, %.1f L apres (demande %d L)',s.fuelBefore,car.fuel or -1,s.fuelRequested),car.index+1) end
 end
end
-- Essais et qualifications (Beta 1.22) : attente native d'AC à l'emplacement avant la sortie, écrite une fois par
-- voiture et par tirage ; 0 l'annule (voiture sortie de son emplacement avant son tour), où qu'elle soit.
local function startDelay(a,s,car,cmd)
 local wait=cmd.startDelay or -1
 if wait<0 or s.startDelayFor==cmd.startDelayFor or not car.valid or not car.control or car.player or wait>0 and not car.inPitBox then return end
 if Caps.call(a.caps,'startDelay',car.index,wait) then
  s.startDelayFor=cmd.startDelayFor; s.delayID=wait>0 and (car.identity or car.id) or nil
  if wait==0 then note(a,'WARN','sortie des stands etalee: attente annulee (voiture sortie de son emplacement)',car.index+1) end
 end
end
-- 2.0.9.1 (deux joueurs, 10 décembre : « ODE INTERNAL ERROR 1 / assertion !row1_norm_fault » après un moment de
-- roulage avec des IA, depuis la 2.0.8, jamais en 2.0.6 ; dumps sans la mémoire Lua : cause non prouvée ; décision du
-- pilote : enquête et garde-fous) : chaque déplacement d'une voiture par l'app (pose, élan, renvoi au stand, recalage
-- sur la grille) est d'abord vérifié (valeurs finies, direction de la trajectoire définie au point visé, aucune autre
-- voiture à moins de K.moveClear m du point de pose), puis écrit au journal, vidé sur le disque dans la même image
-- (a.flushNow, AdvancedIA.lua) : après un plantage, la dernière ligne dit quel déplacement l'a précédé.
local function finite3(v) return v~=nil and U.finite(v.x) and U.finite(v.y) and U.finite(v.z) end
local function carLabel(car) return car.name~='' and car.name or tostring(car.index) end
local function moveNote(a,car,text) note(a,'INFO',text,car.index+1); a.flushNow=true end
local function noted(a,car,text) moveNote(a,car,text); return true end
-- Refus : une ligne par voiture, genre et raison au plus toutes les K.moveRefuseLog s.
local function moveRefused(a,s,car,kind,why,now)
 s.refusedLog=s.refusedLog or {}
 local key=kind..'|'..why
 if now<(s.refusedLog[key] or -math.huge) then return end
 s.refusedLog[key]=now+K.moveRefuseLog
 note(a,'WARN',string.format('deplacement refuse: %s de %s (%s)',kind,carLabel(car),why),car.index+1); a.flushNow=true
end
-- Autre voiture (joueur compris) à moins de K.moveClear m du point visé, en trois dimensions.
local function crowded(a,car,pos)
 local frame=a.frame
 if not frame then return false end
 local r2=K.moveClear*K.moveClear
 for j=1,frame.count do
  local o=frame.cars[j]
  if o~=car and o.valid and U.finite(o.x) and U.finite(o.z) then
   local dy=(o.y or pos.y)-pos.y
   if (o.x-pos.x)^2+(o.z-pos.z)^2+dy*dy<r2 then return true end
  end
 end
 return false
end
-- Direction de la trajectoire de l'IA au point visé (CSP aligne la voiture posée sans direction sur elle) : deux points à
-- K.moveTangent m de part et d'autre, assez écartés à plat et finis.
local function lineDefined(progress,length)
 if not U.finite(length) or length<=0 then return false end
 local d=K.moveTangent/length
 local ok1,p1=pcall(ac.trackProgressToWorldCoordinate,(progress-d)%1)
 local ok2,p2=pcall(ac.trackProgressToWorldCoordinate,(progress+d)%1)
 if not ok1 or not ok2 or not finite3(p1) or not finite3(p2) then return false end
 return (p2.x-p1.x)^2+(p2.z-p1.z)^2>=(K.moveTangent*0.5)^2
end
-- Répartition sur le circuit (Beta 1.26) : IA posée sur la trajectoire de l'IA à la progression voulue, alignée par CSP
-- sur cette trajectoire (direction absente), attente native d'AC annulée d'abord ; élan de K.spreadSpeed km/h donné
-- ensuite, une fois le saut de position vu, dans l'axe réel de la voiture (jamais de glissade, jamais arrêtée en
-- piste) ; nouvel essai toutes les K.spreadRetry s tant que le moteur la demande (pas encore à sa place).
-- 2.0.9.1 (journaux d'un joueur du 10 décembre : deux plantages « ODE INTERNAL ERROR 1 » quelques secondes après une
-- repose en piste jamais vue sur la voiture, nouvelle pose toutes les K.spreadRetry s ; ancien CSP) : une seule pose par
-- demande (jeton cmd.placeFor) ; nouvel essai seulement après un refus des garde-fous. Pose vérifiée sur la voiture :
-- pas de saut vu ni de déplacement de plus de K.placeMoved m dans les K.placeVerify s : plus aucune pose jusqu'au
-- prochain lancement (a.poseBroken ; AdvancedIA.lua : secours et repose en piste coupés, dépannage comme en 2.0.6).
-- 2.2.0 (journal d'un joueur du 23 décembre, CSP 0.2.11 : une seule pose, jamais vue, puis « ODE INTERNAL ERROR 1 » 8 s plus tard ; quatrième
-- cas du même genre) : CSP d'avant le champ isAIUsingRainTyres : aucune pose du tout, dépannage au stand comme sans cette fonction.
function M.oldPatch(a,frame)
 if a.patchSeen==nil and ac.getPatchVersion then
  local ok,text=pcall(ac.getPatchVersion); local good,code=pcall(function() return ac.getPatchVersionCode() end); a.patchSeen=ok and tostring(text) or '?'
  note(a,'INFO',string.format('version de CSP: %s (%s)',a.patchSeen,good and tostring(code) or '?'))
 end
 if a.poseBroken or not frame or not (frame.missingCar or ''):find('isAIUsingRainTyres',1,true) then return end
 a.poseBroken=true; note(a,'INFO','deplacement: version de CSP trop ancienne pour reposer une voiture en piste, depannage au stand')
end
local function poseChecked(a,s,car,now)
 if not s.poseCheck then return end
 if not car.valid or car.teleport or (car.x-s.poseCheckX)^2+(car.z-s.poseCheckZ)^2>K.placeMoved*K.placeMoved then s.poseCheck=nil; return end
 if now<s.poseCheck then return end
 s.poseCheck=nil
 if a.poseBroken then return end
 a.poseBroken=true; a.flushNow=true
 note(a,'WARN',string.format('deplacement: pose de %s jamais vue sur la voiture, plus aucune pose jusqu au prochain lancement',carLabel(car)),car.index+1)
end
local function place(a,s,car,cmd,now)
 poseChecked(a,s,car,now)
 if s.launchPending and car.valid and (car.teleport or now>=s.launchAt) then
  s.launchPending=false
  -- Beta 1.48 : voiture de sécurité posée en piste : son élan propre (cmd.placeKmh).
  local kmh=s.launchKmh or K.spreadSpeed
  -- 2.0.8-test2h19 (relecture, constat 1) : pose de moins de K.teleport m (jamais vue comme un saut par l'instantané) :
  -- élan donné aussi quand la voiture est lue à plus de K.placeMoved m de l'endroit d'où elle a été posée.
  local moved=s.placeX~=nil and (car.x-s.placeX)^2+(car.z-s.placeZ)^2>K.placeMoved*K.placeMoved
  s.placeX=nil; s.placeZ=nil
  if (car.teleport or moved) and car.kmh<kmh then
   local v=vec3(car.lx,0,car.lz)*(kmh/3.6)
   if not finite3(v) then moveRefused(a,s,car,'elan','valeurs non finies',now)
   else moveNote(a,car,string.format('deplacement: elan de %s a %.0f km/h',carLabel(car),kmh)); Caps.call(a.caps,'velocity',car.index,v) end
  end
 end
 if (cmd.place or -1)<0 or not car.valid or not car.control or car.player then return end
 if s.placeFor==cmd.placeFor or now<s.placeAt then return end
 s.placeAt=now+K.spreadRetry
 if a.poseBroken then moveRefused(a,s,car,'pose','pose jamais vue plus tot',now); return end
 local ok,pos=pcall(ac.trackProgressToWorldCoordinate,cmd.place)
 if not ok or not pos then if not a.placeWarned then a.placeWarned=true; note(a,'WARN','repartition: position sur le circuit indisponible',car.index+1) end return end
 if not finite3(pos) then moveRefused(a,s,car,'pose','valeurs non finies',now); return end
 if not lineDefined(cmd.place,a.frame and a.frame.length) then moveRefused(a,s,car,'pose','trajectoire sans direction',now); return end
 if crowded(a,car,pos) then moveRefused(a,s,car,'pose','voiture trop proche',now); return end
 s.placeFor=cmd.placeFor; s.placeAt=-math.huge
 Caps.call(a.caps,'startDelay',car.index,0)
 local fromX,fromZ=car.x,car.z
 moveNote(a,car,string.format('deplacement: pose de %s a %.0f m (%.0f km/h avant)',carLabel(car),cmd.place*((a.frame and a.frame.length) or 0),car.kmh or 0))
 if Caps.call(a.caps,'position',car.index,pos,nil) then s.launchPending=true; s.launchAt=now+K.spreadLaunchWait; s.launchKmh=cmd.placeKmh; s.placeX=fromX; s.placeZ=fromZ
  s.poseCheck=now+K.placeVerify; s.poseCheckX=fromX; s.poseCheckZ=fromZ
 elseif not a.placeWarned then a.placeWarned=true; note(a,'WARN','repartition: placement des IA indisponible (CSP)',car.index+1) end
end
-- IA accidentée retenue par impulsions courtes du compteur d'arrêt natif : un rechargement ou une coupure
-- la libère d'elle-même ; 0 la relâche dès que la piste derrière est libre.
local function hold(a,s,car,cmd,now)
 if not car.valid or not car.control or car.player then return end
 -- Beta 1.41 : retenue au bout de la voie des stands (sortie, module merge), seule exception à la règle D12 avec la
 -- retenue à l'emplacement.
 if cmd.stopHold and not car.pit or cmd.pitHold and car.inPitBox or cmd.mergeHold and car.pit and not car.inPitBox then
  -- Retenue en cours : une restitution en attente (voiture sortie de la conduite, hors piste) est annulée, sinon elle
  -- lèverait l'arrêt à chaque image.
  claim(a,s,car,now); s.reset=false
  if now-s.stopAt>=K.stopPulsePeriod and a.caps.stop.available and Caps.call(a.caps,'stop',car.index,K.stopPulse) then
   if not s.stop then a.recoveryDirty=true end; s.stop=true; s.stopAt=now
  end
 elseif s.stop and Caps.restoreCall(a.caps,'stop',car.index,0) then s.stop=false; s.stopAt=-math.huge; a.recoveryDirty=true end
 -- 2.0.8.1 : IA hors piste tenue au pas devant le trafic (src/incidents.lua, c.crawl) : allure maximale écrite aussi hors
 -- piste (la conduite n'écrit rien hors piste) ; rendue une fois à la fin (la conduite réécrit sa propre limite).
 local crawl=U.number(cmd.crawlKmh,0,K.unlimitedSpeed,K.unlimitedSpeed)
 if crawl<K.unlimitedSpeed and not car.pit and a.caps.speed.available then
  claim(a,s,car,now); s.reset=false; s.crawl=true; send(a,s,'speed',car.index,crawl,K.levelEpsilon)
 elseif s.crawl then
  s.crawl=false
  if s.speed~=nil and Caps.restoreCall(a.caps,'speed',car.index,K.unlimitedSpeed) then s.speed=nil; a.recoveryDirty=true end
 end
end
-- Drapeau du joueur imposé (ac.FlagType) : wanted vrai ou faux (jaune natif du HUD, préférence d'origine), ou une
-- valeur des panneaux lumineux du circuit (Beta 1.32 ; reason : sa raison au journal ; now : tenue minimale).
-- Changement écrit aussitôt vers plus important, vers moins important ou rendu à AC après K.lightsHold s (les
-- configurations des circuits ignorent un état trop bref) ; sans now, aussitôt.
local function flagText(value,reason) return string.format('panneaux lumineux du circuit: %s (%s)',Lights.names[value] or tostring(value),reason~='' and reason or 'drapeau du HUD') end
-- Beta 1.34 : drapeau voulu mais non écrit (capacité absente ou en échec, drapeau natif d'AC à respecter) : noté une
-- fois par valeur et par cause, pour que la vérification en jeu dise pourquoi les panneaux restent éteints.
-- Beta 1.35 : aucune chaîne construite tant que la même cause dure (comparaison de la valeur, de la cause et de son
-- détail) ; oublié à chaque nouvelle session.
local function unwritten(a,value,cause,detail,lights)
 if a.flagBlocked and a.flagBlockedValue==value and a.flagBlockedCause==cause and a.flagBlockedDetail==detail then return end
 a.flagBlocked=true; a.flagBlockedValue=value; a.flagBlockedCause=cause; a.flagBlockedDetail=detail
 note(a,'INFO',string.format('%s: %s voulu, non ecrit (%s %s)',lights and 'panneaux lumineux du circuit' or 'drapeau HUD du joueur',Lights.names[value] or tostring(value),cause,tostring(detail)),-1)
end
-- Rouge (5, le drapeau noir de l'affichage d'AC) écrit seulement avec les drapeaux d'AC masqués : réglage de CSP relu
-- au moment d'écrire (au plus toutes les K.flagsHiddenRead s), jamais une valeur périmée.
local function redHidden(a,now)
 local t=now or 0
 if t>=(a.hiddenReadAt or -math.huge) then
  a.hiddenReadAt=t+K.flagsHiddenRead
  local ok,value=pcall(readRaceFlagsHidden,a)
  if ok and type(value)=='boolean' then a.raceFlagsHidden=value elseif ok and type(value)=='number' then a.raceFlagsHidden=value~=0 end
 end
 return a.raceFlagsHidden==true
end
-- Drapeau natif libre : aucun, ou le drapeau de départ d'AC, qu'AC peut tenir longtemps (toute la session en hotlap) ;
-- en 1.32, seul « aucun » l'était et un départ tenu bloquait les panneaux toute la course sans rien dire.
local function nativeFree(f) return f==K.flagNone or f==K.flagStart end
-- Beta 1.47 (Monza, 4 novembre, 17:26) : après « rendus a AC » à la relance d'une session, CSP affichait encore le rouge
-- écrit par l'app (5, le noir d'AC) ; l'app le prenait pour un drapeau noir natif : plus rien n'était écrit (« drapeau
-- natif 5 ») et l'overlay restait sur le drapeau noir. Après une restitution, une valeur affichée égale à la dernière
-- écrite par l'app est la sienne : restitution renvoyée (Beta 1.52 : toutes les K.flagLeftoverDelay s, avant : toutes
-- les 60 images, K.flagLeftoverTries fois), jamais lue comme un drapeau natif ; au bout des essais, laissée à AC (un vrai
-- drapeau noir d'AC reste donc respecté) ; oubliée dès que la valeur affichée change.
function M.flagReleased(a)
 if a.flagLast and a.flagLast~=K.flagNone and a.flagLast~=K.flagStart then a.flagLeftover=true; a.flagLeftoverTries=0; a.flagLeftoverAt=nil end
end
function M.flagMine(a,frame) return a.flagOverride or a.flagLeftover==true and frame.flag==a.flagLast end
-- clock : temps du moteur (le premier envoi attend K.flagLeftoverDelay s) ; sans lui, renvoi à chaque appel.
local function leftover(a,frame,value,clock)
 if not a.flagLeftover then return end
 if frame.flag~=a.flagLast then a.flagLeftover=false; return end
 if value~=K.flagNone then return end
 if clock~=nil then
  if a.flagLeftoverAt==nil then a.flagLeftoverAt=clock+K.flagLeftoverDelay end
  if clock<a.flagLeftoverAt then return end
  a.flagLeftoverAt=clock+K.flagLeftoverDelay
 end
 a.flagLeftoverTries=(a.flagLeftoverTries or 0)+1
 if a.flagLeftoverTries==1 then note(a,'INFO',string.format('panneaux lumineux du circuit: drapeau %d de l app encore affiche apres restitution, restitution renvoyee',a.flagLast),-1) end
 Caps.restoreCall(a.caps,'flag',-1,K.flagNone)
 -- Au bout des essais : AC garde sa dernière valeur tant qu'il ne la change pas lui-même (blanc, 6, resté affiché à Spa
 -- le 4 novembre à 11:24) ; le drapeau de départ d'AC (celui qu'AC tient en course) est écrit puis rendu : jamais un
 -- rouge ou un noir laissé à l'écran.
 if a.flagLeftoverTries>=K.flagLeftoverTries then
  a.flagLeftover=false
  if Caps.call(a.caps,'flag',-1,K.flagStart) then Caps.restoreCall(a.caps,'flag',-1,K.flagNone) end
  -- 2.0.6 x (passe 22, course du 27 novembre : quatre avertissements, chaque fois le jaune, sans effet ; décision du pilote du
  -- 27 novembre) : le jaune resté affiché est une information ; tout autre drapeau reste un avertissement.
  note(a,a.flagLast==K.flagCaution and 'INFO' or 'WARN',string.format('panneaux lumineux du circuit: drapeau %d toujours affiche apres %d restitutions, remplace par le drapeau de depart d AC',a.flagLast,a.flagLeftoverTries),-1)
  a.flagLast=K.flagStart
 end
end
-- Beta 1.52 : clock, temps du moteur donné à chaque appel (now n'est donné qu'avec les panneaux), pour le drapeau de
-- l'app resté affiché.
function M.flag(a,frame,wanted,reason,now,hold,clock)
 if not a.allowed or frame.online or frame.replay or frame.paused then return end
 local value=wanted==true and K.flagCaution or type(wanted)=='number' and wanted or K.flagNone
 local lights=reason~=nil and reason~=''
 -- Tenue réglée dans la section Panneaux lumineux (Beta 1.37) ; K.lightsHold sans réglage.
 local held=now==nil or now-a.flagAt>=(hold or K.lightsHold)
 local cap=a.caps.flag
 if value==K.flagStop and lights and not redHidden(a,now) then value=K.flagCaution end
 if value==K.flagNone then a.flagBlocked=nil end
 leftover(a,frame,value,clock or now)
 if value~=K.flagNone and not a.flagOverride then
  -- Jamais par-dessus un drapeau natif (bleu, blanc, damier, noir, pénalité) : sur le jaune natif, seulement le jaune ou
  -- le rouge.
  local free=nativeFree(frame.flag) or a.flagLeftover==true and frame.flag==a.flagLast
   or frame.flag==K.flagCaution and (value==K.flagCaution or value==K.flagStop)
  if not cap.available then unwritten(a,value,'capacite',cap.reason,lights)
  elseif not free then unwritten(a,value,'drapeau natif',frame.flag,lights)
  elseif Caps.call(a.caps,'flag',-1,value) then
   a.flagOverride=true; a.flagValue=value; a.flagAt=now or -math.huge; a.recoveryDirty=true; a.flagBlocked=nil; a.flagLast=value; a.flagEver=true; a.flagLeftover=false
   note(a,'INFO',lights and flagText(value,reason) or 'drapeau HUD du joueur: jaune',-1)
  else unwritten(a,value,'echec:',cap.error,lights) end
 elseif value~=K.flagNone and a.flagOverride and value~=a.flagValue then
  if held or (Lights.rank[value] or 0)>(Lights.rank[a.flagValue] or 0) then
   if Caps.call(a.caps,'flag',-1,value) then a.flagValue=value; a.flagAt=now or -math.huge; a.flagBlocked=nil; a.flagLast=value; a.flagEver=true; note(a,'INFO',flagText(value,reason or ''),-1)
   else unwritten(a,value,cap.available and 'echec:' or 'capacite',cap.available and cap.error or cap.reason,lights) end
  end
 elseif value==K.flagNone and a.flagOverride and held and Caps.restoreCall(a.caps,'flag',-1,K.flagNone) then
  a.flagOverride=false; a.flagValue=K.flagNone; a.flagAt=now or -math.huge; a.recoveryDirty=true; M.flagReleased(a)
  note(a,'INFO',now and 'panneaux lumineux du circuit: rendus a AC' or 'drapeau HUD du joueur: rendu a AC',-1)
 end
end
-- Capacités en échec (Beta 1.34) : première erreur et coupure (après K.capabilityFailures échecs) notées une fois
-- par capacité et par lancement ; jusque-là, un échec ne laissait aucune trace.
function M.reportCaps(a)
 local caps=a.caps
 for _,name in ipairs(Caps.names) do
  local cap=caps[name]
  if cap.failures>0 and not cap.noted then cap.noted=true; note(a,'WARN',string.format('capacite %s: echec (%s)',name,cap.error),-1) end
  if cap.reason=='failures' and not cap.notedOff then cap.notedOff=true; note(a,'WARN',string.format('capacite %s: coupee apres %d echecs',name,cap.failures),-1) end
 end
end
-- Places de la grille du circuit (Beta 1.34) : nœuds AC_START_0.. du modèle 3D ; abscisse sur la piste et position
-- latérale normalisée (+1 à droite), une fois par circuit, rien d'écrit. nil si CSP ne les donne pas.
local function gridNode(k)
 local ref=ac.findNodes('AC_START_'..k)
 if not ref or not callable(ref.size) or ref:size()<1 then return nil end
 local m=ref:getWorldTransformationRaw(); if not m then return nil end
 local p=ac.worldCoordinateToTrack(m.position)
 return p and U.finite(p.x) and U.finite(p.z) and {spline=p.z%1,lateral=p.x} or nil
end
function M.gridNodes(a,track)
 if a.gridNodesFor==track then return a.gridNodes end
 a.gridNodesFor=track; a.gridNodes=nil
 if not callable(ac.findNodes) or not callable(ac.worldCoordinateToTrack) then return nil end
 local list={}
 for k=0,K.maxCars-1 do
  local ok,slot=pcall(gridNode,k)
  if not ok or not slot then break end
  list[#list+1]=slot
 end
 if #list>0 then a.gridNodes=list end
 return a.gridNodes
end
-- Panneaux lumineux du circuit (Beta 1.32) : configuration du circuit (ext_config.ini du circuit et de sa variante,
-- fichiers inclus voisins) et celles de CSP (config/tracks/<circuit>.ini, loaded/<circuit>.ini), une fois par
-- circuit. Détecté : une section active s'allume sur une condition lue sur FLAG_TYPE. Rien d'écrit.
local function folder(id) if not ac.FolderID or not ac.FolderID[id] then return nil end local ok,root=pcall(ac.getFolder,ac.FolderID[id]); return ok and type(root)=='string' and root~='' and root or nil end
-- Beta 1.41 (Melbourne, layout_f1_2026 : « [INCLUDE: ../../common/...] » ignorées, panneaux non détectés) : fichiers
-- inclus résolus comme CSP, par rapport au dossier du fichier qui les inclut (segments « .. » résolus), « common/... »
-- dans la configuration des circuits de CSP, « extension/... » aussi depuis le dossier d'AC ; seulement dans le dossier
-- du circuit ou dans la configuration de CSP (jamais un chemin absolu ni une sortie de ces dossiers).
local function normalPath(path)
 local parts={}
 for part in path:gsub('/','\\'):gmatch('[^\\]+') do
  if part=='..' then if #parts<=1 then return nil end; parts[#parts]=nil
  elseif part~='.' then parts[#parts+1]=part end
 end
 return #parts>0 and table.concat(parts,'\\') or nil
end
local function inside(path,roots) local low=path:lower(); for _,r in ipairs(roots) do if low:sub(1,#r)==r then return true end end return false end
local function lightsLoad(path)
 local ok,text=pcall(io.load,path)
 if ok and type(text)=='string' and text~='' and #text<=K.lightsBytes then return text end
 return nil
end
local function lightsRead(track)
 if type(track)~='string' or track=='' or not track:match('^[%w_%-%.]+$') or track:find('..',1,true) or not io or type(io.load)~='function' then return nil,'' end
 local tracks,config=folder('ContentTracks'),folder('ExtCfgSys')
 local root=folder('Root') or tracks and tracks:match('^(.*)\\[Cc][Oo][Nn][Tt][Ee][Nn][Tt]\\[Tt][Rr][Aa][Cc][Kk][Ss]$') or config and config:match('^(.*)\\[Ee][Xx][Tt][Ee][Nn][Ss][Ii][Oo][Nn]\\[Cc][Oo][Nn][Ff][Ii][Gg]$')
 local okLayout,layout=pcall(ac.getTrackLayout); if not okLayout or type(layout)~='string' or not layout:match('^[%w_%-%.]*$') or layout:find('..',1,true) then layout='' end
 local list,roots={},{}
 if tracks then
  list[#list+1]=tracks..'\\'..track..'\\extension\\ext_config.ini'
  if layout~='' then list[#list+1]=tracks..'\\'..track..'\\'..layout..'\\extension\\ext_config.ini' end
  local r=normalPath(tracks..'\\'..track); if r then roots[#roots+1]=r:lower()..'\\' end
 end
 if config then
  list[#list+1]=config..'\\tracks\\'..track..'.ini'; list[#list+1]=config..'\\tracks\\loaded\\'..track..'.ini'
  local r=normalPath(config); if r then roots[#roots+1]=r:lower()..'\\' end
 end
 -- Conditions communes de CSP (RACING_FLAG) : définitions seulement, jamais une section allumée à elles seules.
 local out={defs={},uses={},includes={}}; local found,seen='',{}
 local info={read=0,bytes=0,missing=0,outside=0,limit=0}
 if config then local text=lightsLoad(config..'\\tracks\\common\\conditions.ini'); if text then Lights.scan(text,{defs=out.defs,uses={},includes={}}) end end
 -- File : fichiers à lire ; chaque inclusion forme un groupe de chemins possibles (le premier lu suffit).
 local queue,groups={},{}
 for _,path in ipairs(list) do queue[#queue+1]={path=normalPath(path) or path} end
 local k=1
 while k<=#queue and found=='' do
  local item=queue[k]; k=k+1
  local g=item.group; local key=item.path:lower()
  if g and g.hit then g.pending=g.pending-1
  elseif seen[key]~=nil then if g then g.pending=g.pending-1; g.tried=true; g.hit=seen[key] end
  elseif info.read<K.lightsFiles and info.bytes<K.lightsTotalBytes then
   local text=lightsLoad(item.path)
   seen[key]=text~=nil
   if g then g.pending=g.pending-1; g.tried=true; g.hit=text~=nil end
   if text then
    info.read=info.read+1; info.bytes=info.bytes+#text
    local before=#out.includes
    Lights.scan(text,out)
    if Lights.equipped(out) then found=item.path:match('[^\\]+\\[^\\]+$') or item.path end
    local dir=item.path:match('^(.*)\\[^\\]+$') or ''
    for n=before+1,#out.includes do
     local name=(out.includes[n]:gsub('/','\\'))
     local group={pending=0,hit=false}; groups[#groups+1]=group
     if not name:find(':',1,true) and name:sub(1,1)~='\\' then
      local low=name:lower(); local candidates
      if low:find('^common\\') then candidates={config and config..'\\tracks\\'..name}
      else candidates={dir..'\\'..name,low:find('^extension\\') and root and root..'\\'..name or nil} end
      for c=1,2 do
       local p=candidates[c] and normalPath(candidates[c])
       if p and inside(p,roots) then group.pending=group.pending+1; queue[#queue+1]={path=p,group=group} end
      end
     end
    end
   end
  end
 end
 -- Diagnostic (journal, circuit non détecté) : inclusions jamais lues, et pourquoi.
 for _,g in ipairs(groups) do
  if not g.hit then
   if g.pending>0 then info.limit=info.limit+1 elseif g.tried then info.missing=info.missing+1 else info.outside=info.outside+1 end
  end
 end
 return Lights.equipped(out),found,info
end
function M.trackLights(a,track)
 if a.trackLightsFor==track then return a.trackLights end
 a.trackLightsFor=track
 local ok,detected,source,info=pcall(lightsRead,track)
 if ok then a.trackLights=detected; a.trackLightsSource=source or '' else a.trackLights=nil; a.trackLightsSource='' end
 -- Beta 1.41 : non détecté, ce qui a été lu (texte construit une fois par circuit).
 a.trackLightsDetail=ok and detected==false and type(info)=='table' and string.format(' (%d fichier(s) lu(s), inclusions non lues : %d introuvable(s), %d hors du circuit et de CSP, %d au-dela de la limite)',info.read,info.missing,info.outside,info.limit) or ''
 M.readFlagsHidden(a)
 return a.trackLights
end
-- Beta 2.0.4 (pilote, 17 novembre : départs avortés à l'entrée des stands) : entrée des stands du circuit, premier point
-- de la trajectoire des stands (ai/pit_lane.ai de la variante, sinon du circuit : en-tête de quatre entiers, puis x, y, z
-- en flottants de 32 bits) ramené à l'abscisse de la piste ; une fois par circuit. Inconnue (fichier absent ou
-- illisible, fonctions de CSP absentes) : -1, rien ne change.
local function float32(b,o)
 local b1,b2,b3,b4=b:byte(o,o+3)
 if not b4 then return nil end
 local sign=b4>=128 and -1 or 1; local ex=(b4%128)*2+math.floor(b3/128); local mant=(b3%128)*65536+b2*256+b1
 if ex==255 then return nil end
 if ex==0 then return sign*mant*2^-149 end
 return sign*(1+mant/8388608)*2^(ex-127)
end
M.float32=float32
local function pitEntryRead(track)
 if type(track)~='string' or not track:match('^[%w_%-%.]+$') or track:find('..',1,true) or not io or type(io.load)~='function' or not callable(ac.worldCoordinateToTrackProgress) or not vec3 then return -1 end
 local tracks=folder('ContentTracks'); if not tracks then return -1 end
 local okLayout,layout=pcall(ac.getTrackLayout); if not okLayout or type(layout)~='string' or not layout:match('^[%w_%-%.]*$') or layout:find('..',1,true) then layout='' end
 local list={}
 if layout~='' then list[#list+1]=tracks..'\\'..track..'\\'..layout..'\\ai\\pit_lane.ai' end
 list[#list+1]=tracks..'\\'..track..'\\ai\\pit_lane.ai'
 for _,path in ipairs(list) do
  -- 2.0.9 (audit des saccades : fichier entier lu, jusqu'à 1,1 Mo, pour 28 octets) : début du fichier seulement.
  -- Ouverture refusée (dossier interdit, ancien CSP) : lecture complète, comme avant.
  local ok,data=pcall(function()
   local okOpen,f=false,nil
   if type(io.open)=='function' then okOpen,f=pcall(io.open,path,'rb') end
   if not okOpen or not f then return io.load(path) end
   local okRead,head=pcall(f.read,f,28); pcall(f.close,f)
   if okRead and type(head)=='string' then return head end
   return io.load(path)
  end)
  if ok and type(data)=='string' and #data>=28 then
   local x,y,z=float32(data,17),float32(data,21),float32(data,25)
   if x and y and z and U.finite(x) and U.finite(y) and U.finite(z) then
    local okP,progress=pcall(ac.worldCoordinateToTrackProgress,vec3(x,y,z))
    if okP and type(progress)=='number' and U.finite(progress) and progress>=0 and progress<=1 then return progress%1 end
   end
  end
 end
 return -1
end
function M.pitEntry(a,track)
 if a.pitEntryFor==track then return a.pitEntrySpline end
 a.pitEntryFor=track
 local ok,v=pcall(pitEntryRead,track); a.pitEntrySpline=ok and type(v)=='number' and v or -1
 return a.pitEntrySpline
end
-- Double appel de phares visible, jamais aux stands ; rien à restituer (impulsions d'une image).
local function flash(a,s,car,cmd,now)
 local event=cmd.flashEvent or 0
 if event~=s.flashEvent then s.flashEvent=event; s.flashPulses=K.aiFlashPulses; s.flashAt=now end
 if s.flashPulses>0 and now>=s.flashAt then
  if car.valid and car.control and not car.player and not car.pit and a.caps.flash.available and Caps.call(a.caps,'flash',car.index,s.brake or 0) then
   s.flashPulses=s.flashPulses-1; s.flashAt=now+K.aiFlashInterval
  else s.flashPulses=0 end
 end
end
-- Voiture de sécurité : ramenée une fois à son stand si elle est en piste, garée sans pilote par impulsions,
-- rendue à l'IA dès qu'elle est libérée.
-- Dossier de la livrée « safety » du modèle (content/cars/<modèle>/skins), cherché une fois par modèle.
local function safetySkin(a,model)
 a.skinFolders=a.skinFolders or {}
 if a.skinFolders[model]==nil then
  a.skinFolders[model]=false
  pcall(function()
   local root=ac.getFolder(ac.FolderID.ContentCars)..'/'..model..'/skins'
   io.scanDir(root,'*',function(name,attributes)
    if not a.skinFolders[model] and type(name)=='string' and attributes~=nil and attributes.isDirectory==true and name:lower():find(K.safetySkinPattern,1,true) then a.skinFolders[model]={path=root..'/'..name,name=name} end
   end)
  end)
 end
 return a.skinFolders[model]
end
local function safety(a,s,car,cmd,now,started)
 if not car.valid or not car.control or car.player then return end
 -- Voiture de sécurité sans sa livrée (grille tirée au sort) : la livrée « safety » du modèle lui est appliquée, une fois.
 local identity=car.identity or car.id
 if cmd.scSkin and s.skinApplied~=identity and callable(ac.findNodes) then
  s.skinApplied=identity
  local skin=safetySkin(a,car.id)
  if skin then
   local ok=pcall(function() ac.findNodes('carRoot:'..car.index):applySkin(skin.path) end)
   if ok and car.skin~='' then s.skinOriginal=car.skin end
   note(a,ok and 'INFO' or 'WARN',ok and 'voiture de securite: livree '..skin.name..' appliquee' or 'voiture de securite: livree '..skin.name..' non appliquee',car.index+1)
  end
 elseif not cmd.scSkin and s.skinOriginal then restoreSkin(s,car) end
 if cmd.scPark or cmd.scSpeed<K.unlimitedSpeed then claim(a,s,car,now) end
 if cmd.scPark then
  -- Beta 1.52 : garage en cours : une restitution en attente (changement de session, reprise après un rechargement) est
  -- annulée, comme pour la retenue (hold) ; sinon elle rendait la voiture puis la regarait (ou la retenait) à chaque
  -- image : quatre écritures natives, une ligne au journal et un point de reprise par image.
  s.reset=false
  -- Ramenée à son emplacement depuis la piste comme depuis la voie des stands (jamais garée en travers) ; de nouveau si
  -- elle en ressort (Beta 1.22 : garée sans pilote, une IA peut quitter son emplacement, Content Manager la placer en
  -- piste), au plus toutes les K.parkReturnPeriod s.
  if not car.inPitBox and not cmd.scHideWait and now>=s.teleportAt and a.caps.teleport.available and noted(a,car,string.format('deplacement: %s ramenee a son stand (garage, %.0f km/h avant)',carLabel(car),car.kmh or 0)) and Caps.call(a.caps,'teleport',car.index,'PIT') then s.teleported=true; s.teleportAt=now+K.parkReturnPeriod; note(a,'INFO',cmd.parkReason=='dq' and 'IA disqualifiee: ramenee a son stand' or cmd.parkReason=='retired' and 'IA abandonnee: ramenee a son stand' or cmd.parkReason=='spare' and 'voiture de securite en reserve: ramenee a son stand' or 'voiture de securite: ramenee a son stand',car.index+1) end
  -- Relecture : une IA disqualifiée n'est garée qu'aux stands (ramenée par le moteur si le déplacement échoue).
  -- Beta 1.48 : voiture de sécurité (ou de réserve) garée seulement à son emplacement (jamais en travers de la piste
  -- après un retour au stand manqué), sauf retour au stand impossible (CSP) ; IA disqualifiée : aux stands.
  local out=cmd.parkReason=='dq' or cmd.parkReason=='retired'
  local where=out and (car.pit or car.inPitBox) or not out and (car.inPitBox or not a.caps.teleport.available)
  -- Beta 1.50 : voiture de sécurité en service retenue à son emplacement par l'attente native d'AC (départ différé de
  -- K.scHoldTime s, freinage forcé de K.scHoldStop s, renouvelés toutes les K.scHoldPeriod s), jamais garée sans pilote : libérée, elle
  -- repart d'elle-même par la voie des stands (garée sans pilote, elle n'en sortait jamais). Garée sans pilote seulement
  -- après K.scEscapeMax sorties de son emplacement malgré l'attente.
  local held=cmd.parkReason=='sc' and (s.scEscapes or 0)<K.scEscapeMax
  -- Beta 1.52 : garée sans pilote à une session précédente (sorties comptées, oubliées à chaque session) ou par une
  -- version d'avant : levée d'abord, puis retenue par l'attente d'AC ; levée refusée : garée comme avant.
  if held and s.parked then
   if Caps.restoreCall(a.caps,'park',car.index,false) then s.parked=false; s.parkAt=-math.huge; a.recoveryDirty=true else held=false end
  end
  if held then
   if car.inPitBox then
    if now>=(s.scHoldAt or -math.huge) or s.scHoldAt-now>K.scHoldPeriod then
     s.scHoldAt=now+K.scHoldPeriod
     s.scDelay=Caps.call(a.caps,'startDelay',car.index,K.scHoldTime) or s.scHeld and s.scDelay~=false
     s.scStop=Caps.call(a.caps,'stop',car.index,K.scHoldStop) or s.scHeld and s.scStop~=false
     if not s.scHeld and (s.scDelay or s.scStop) then s.scHeld=true; a.recoveryDirty=true; note(a,'INFO','voiture de securite: retenue a son emplacement (attente d AC), prete a sortir par la voie des stands',car.index+1) end
    end
   -- 2.0.6 x (passe 22, courses du 26 et du 27 novembre : « a quitte son emplacement malgre l attente (1 / 2) » au
   -- placement de la grille par le jeu, avant le départ ; décision du pilote du 27 novembre) : hors de son emplacement
   -- sans être dans la voie des stands, session pas encore commencée : placée sur la grille par le jeu, ramenée à son
   -- stand (plus haut) sans compter de sortie.
   elseif s.scHeld and not (started==false and not car.pit) then
    s.scHeld=false; s.scEscapes=(s.scEscapes or 0)+1
    note(a,'WARN',string.format('voiture de securite: a quitte son emplacement malgre l attente (%d / %d)%s',s.scEscapes,K.scEscapeMax,s.scEscapes>=K.scEscapeMax and ', garee sans pilote desormais' or ''),car.index+1)
   elseif s.scHeld then s.scHeld=false
   end
  elseif now>=s.parkAt and a.caps.park.available and where and Caps.call(a.caps,'park',car.index,true) then
   if not s.parked then a.recoveryDirty=true; note(a,'INFO',cmd.parkReason=='dq' and 'IA disqualifiee: garee jusqu a la fin de la session' or cmd.parkReason=='retired' and 'IA abandonnee: garee jusqu a la fin de la session' or cmd.parkReason=='spare' and 'voiture de securite en reserve: garee sans pilote' or 'voiture de securite: garee sans pilote',car.index+1) end; s.parked=true; s.parkAt=now+K.parkPeriod
  end
 else
  -- Beta 1.52 : retenue levée sans libération (scPark retombé sans scRelease) : attente native de K.scHoldTime s et
  -- freinage forcé rendus à AC (avant : laissés posés, la voiture restait à son emplacement).
  if s.scHeld then releaseSafetyCar(a,s,car) end
  s.teleported=false; s.teleportAt=-math.huge; s.scHoldAt=-math.huge
  if s.parked and Caps.restoreCall(a.caps,'park',car.index,false) then
   s.parked=false; s.parkAt=-math.huge; a.recoveryDirty=true
   -- 2.0.9.1 (journaux d'un joueur, 11 décembre : IA retirées en qualifications, libérées à la course suivante mais restées
   -- au point mort sur la grille, gaz ouverts ; décision du pilote du 14 décembre) : libérée, elle est aussi réveillée, sans
   -- freinage forcé ; une fois la course lancée (jamais avant les feux), tant qu'elle n'a pas roulé : réveil et départ
   -- immédiat toutes les K.scKickPeriod s, au plus K.unparkKickMax fois (comme la voiture de sécurité libérée).
   if K.unparkWake then
    Caps.call(a.caps,'stop',car.index,0); Caps.call(a.caps,'awake',car.index)
    s.unparkPending=true; s.unparkKicks=0; s.unparkKickAt=now+K.scKickPeriod
    note(a,'INFO',string.format('IA liberee: %s reveillee (attentes levees)',carLabel(car)),car.index+1)
   end
  end
  if s.unparkPending then
   if (car.kmh or 0)>=K.unparkMovedKmh then s.unparkPending=false
   -- Relecture du 14 décembre : jamais dès la première image après les feux (elle part souvent seule) ni pendant une
   -- retenue de l'app (arrêt, emplacement, sortie étalée) : premier réveil K.scKickPeriod s après.
   elseif not started or cmd.pitHold or cmd.stopHold or (cmd.startDelay or -1)>0 then s.unparkKickAt=now+K.scKickPeriod
   elseif now>=s.unparkKickAt then
    s.unparkKickAt=now+K.scKickPeriod; s.unparkKicks=s.unparkKicks+1
    Caps.call(a.caps,'stop',car.index,0); Caps.call(a.caps,'startDelay',car.index,0); Caps.call(a.caps,'awake',car.index)
    if s.unparkKicks==1 then note(a,'INFO',string.format('IA liberee: %s encore immobile apres le depart, reveil et depart immediat',carLabel(car)),car.index+1) end
    if s.unparkKicks>=K.unparkKickMax then s.unparkPending=false end
   end
  end
  -- Beta 1.25 : libérée mais encore à son emplacement (en course, elle n'en sortait jamais seule) : réveillée, départ
  -- immédiat, aucun freinage forcé, aucun arrêt demandé, toutes les K.scKickPeriod s tant qu'elle y reste ; sa sortie
  -- est notée.
  if cmd.scRelease and car.inPitBox then
   if now>=(s.scKickAt or -math.huge) then
    s.scKickAt=now+K.scKickPeriod
    if not s.scReleasedAt then s.scReleasedAt=now; s.scKicks=0; Caps.call(a.caps,'pit',car.index,false) end
    -- Correctif 1.63 (Imola, 13 novembre) : toute retenue levée à chaque relance (départ différé, freinage forcé,
    -- garée sans pilote, retenue de l'app), réveillée ; chaque relance notée.
    if s.parked and Caps.restoreCall(a.caps,'park',car.index,false) then s.parked=false; s.parkAt=-math.huge; a.recoveryDirty=true end
    Caps.call(a.caps,'awake',car.index); Caps.call(a.caps,'startDelay',car.index,0); Caps.call(a.caps,'stop',car.index,0)
    s.scKicks=(s.scKicks or 0)+1
    note(a,'INFO',string.format('voiture de securite: liberee a son emplacement, attentes levees et reveil (%d)',s.scKicks),car.index+1)
   end
  elseif cmd.scRelease and s.scReleasedAt then
   note(a,'INFO',string.format('voiture de securite: sortie de son stand apres %.1f s',now-s.scReleasedAt),car.index+1); s.scReleasedAt=nil
  elseif not cmd.scRelease then s.scReleasedAt=nil; s.scKickAt=-math.huge end
 end
 -- Aucune commande dans la voie des stands (règle D12) : le limiteur natif s'y applique déjà.
 -- Garée, sa limite reste posée (sans effet à l'arrêt) jusqu'à la restitution générale.
 if cmd.scSpeed<K.unlimitedSpeed and not car.pit then send(a,s,'speed',car.index,cmd.scSpeed,K.levelEpsilon)
 -- Beta 1.60 : voiture de sécurité à son allure libre : limite d'allure rendue à AC (elle restait posée à 80 km/h).
 elseif car.safetyCar and not cmd.scPark and not car.pit and s.speed~=nil and Caps.restoreCall(a.caps,'speed',car.index,K.unlimitedSpeed) then s.speed=nil; a.recoveryDirty=true end
end
-- Dépannage : une IA immobile en piste est ramenée une seule fois jusqu'à son stand (jamais le joueur).
local function recover(a,s,car,cmd)
 if not cmd.recover then s.redTeleported=false; return end
 if car.valid and car.control and not car.player and not car.pit and not s.redTeleported and a.caps.teleport.available then
  moveNote(a,car,string.format('deplacement: %s ramenee a son stand (depannage, %.0f km/h avant)',carLabel(car),car.kmh or 0))
  if Caps.call(a.caps,'teleport',car.index,'PIT') then
   s.redTeleported=true
   -- 2.0.9.1 : dépannages faits, comptés par le bilan de course (src/racestats.lua).
   cmd.recoveries=(cmd.recoveries or 0)+1
   -- Relecture : une IA lente et endommagée roule encore (jamais « immobile ») ; le déplacement la répare.
   -- 2.0.6 (passe 31) : IA jugée hors d'état de rouler (arrêtée ou roulant au pas) : une ligne par dépannage.
   if cmd.recoverUnfit then note(a,'INFO',cmd.recoverNeutral and string.format('IA hors d etat de rouler: %s retiree de la piste (%s, depannee a son stand)',car.name,cmd.recoverNeutral) or string.format('IA hors d etat de rouler: %s retiree de la piste (depannee a son stand)',car.name),car.index+1)
   elseif cmd.recoverReason=='lente et endommagee' then note(a,'INFO',string.format('IA lente et endommagee depannee a son stand, reparee par le deplacement (lente depuis %.0f s)',cmd.recoverStill or 0),car.index+1)
   -- Correctif 1.64 : IA encore en incident en piste au délai maximal du drapeau rouge (elle peut rouler au pas).
   elseif cmd.recoverReason=='delai maximal' then note(a,'INFO',string.format('IA encore en piste au delai maximal du drapeau rouge depannee a son stand (en incident depuis %.0f s)',cmd.recoverStill or 0),car.index+1)
   else note(a,'INFO',string.format('IA immobile depannee a son stand (%s, immobile depuis %.0f s)',cmd.recoverReason or '?',cmd.recoverStill or 0),car.index+1) end
   return true
  end
 end
end
-- Beta 1.63 : IA accidentée qui peut encore rouler (src/incidents.lua, rejoin) : pas de dépannage tant qu'elle essaie
-- de repartir ; chaque redémarrage demandé est servi une fois (attente d'AC après un incident levée, voiture réveillée).
-- Une attente posée par l'app elle-même (retenue) n'est jamais levée ici.
function M.rejoin(a,frame,incidents,commands)
 if not a.allowed or frame.online or frame.replay or frame.paused then return end
 for i=1,frame.count do
  local c=incidents.cars[i]; local cmd=commands[i]; local s=a.cars[i]; local car=frame.cars[i]
  if c.rejoining then cmd.recover=false end
  local id=c.rejoinId or 0
  if id~=(s.rejoinServed or 0) then
   s.rejoinServed=id
   if car.valid and car.control and not car.player and not car.pit and not s.stop and not s.parked then
    Caps.call(a.caps,'stop',car.index,0); Caps.call(a.caps,'awake',car.index)
   end
  end
 end
end
-- Beta 1.63 : tour de décélération après le drapeau à damier (src/cooldown.lua) : plafond d'allure et décalage vers le
-- côté libre d'une IA arrivée ; rendus dès qu'elle n'y a plus droit (voie des stands : M.restore, laneRelease ; fin de
-- course, nouvelle session). La restitution ne touche ni à son plafond ni à son décalage pendant ce tour (s.cooling).
function M.cooldown(a,frame,t,g,now)
 if not a.allowed or frame.online or frame.replay or frame.paused then return end
 for i=1,frame.count do
  local c=t.cars[i]; local s=a.cars[i]; local car=frame.cars[i]
  -- 2.0.8-test2h4 : session finie, IA posée à son stand par le jeu (src/cooldown.lua, c.park) : garée
  -- sans pilote ; gardée par la restitution de fin de session (keepParked), rendue à la session suivante ou au déchargement.
  -- 2.0.8 (relecture de la test2h7, point 3) : comme une IA abandonnée (Beta 1.22 : garée sans pilote, une IA peut
  -- quitter son emplacement) : garage renouvelé toutes les K.parkPeriod s à son emplacement ; sortie de son
  -- emplacement (relâchée par le jeu) : ramenée à son stand, au plus toutes les K.parkReturnPeriod s (avant : garée une
  -- seule fois, relâchée elle repartait se traîner en piste).
  if s.line and car.valid then M.Lineuse.drop(a.lineuse,a,s,car,Caps,s.offset) end
  if c.park and car.valid and car.control and not car.player then
   if car.inPitBox then
    if a.caps.park.available and (not s.parked or now>=(s.finishParkAt or -math.huge) or s.finishParkAt-now>K.parkPeriod) then
     claim(a,s,car,now); s.finishParkAt=now+K.parkPeriod
     if Caps.call(a.caps,'park',car.index,true) and not s.parked then s.parked=true; a.recoveryDirty=true end
    end
   elseif s.parked and a.caps.teleport.available and (now>=(s.finishReturnAt or -math.huge) or s.finishReturnAt-now>K.parkReturnPeriod) then
    claim(a,s,car,now); s.finishReturnAt=now+K.parkReturnPeriod
    moveNote(a,car,string.format('deplacement: %s ramenee a son stand (apres l arrivee, %.0f km/h avant)',carLabel(car),car.kmh or 0))
    if Caps.call(a.caps,'teleport',car.index,'PIT') then
     note(a,'INFO',string.format('apres l arrivee: %s sortie de son stand, ramenee et garee',car.name~='' and car.name or tostring(car.index)),car.index+1)
    end
   end
  end
  -- Une voiture à la fois (K.coolHomeGap s) : la première de la file dégage la route, les suivantes repartent souvent seules.
  if c.on and c.home and car.valid and car.control and not car.player and not car.pit and a.caps.teleport.available and (now>=(a.coolHomeAt or -math.huge) or (a.coolHomeAt or 0)-now>K.coolHomeGap) and (now>=(s.finishReturnAt or -math.huge) or s.finishReturnAt-now>K.parkReturnPeriod) then
   claim(a,s,car,now); s.finishReturnAt=now+K.parkReturnPeriod; a.coolHomeAt=now+K.coolHomeGap
   moveNote(a,car,string.format('deplacement: %s ramenee a son stand (arretee en piste apres l arrivee)',carLabel(car)))
   Caps.call(a.caps,'teleport',car.index,'PIT')
  end
  if c.on and car.valid and car.control and not car.player and not car.pit then
   local first=not s.cooling
   claim(a,s,car,now); s.cooling=true
   -- 2.0.6 p (relecture, tour 10, W) : tour de décélération qui commence sur un décalage de l'app encore tenu : sa rampe
   -- part de ce décalage, dans le repère interne (valeur écrite × sens de l'écriture, sens courant s'il est inconnu) ;
   -- avant : de 0, soit un aller vers la ligne puis un retour vers l'extérieur devant une voiture encore en course.
   -- Jamais pour la voiture de la mesure du sens latéral ni sans sens latéral, ni pour un décalage écrit sous un autre sens
   -- que le sens courant (la valeur écrite changerait de signe : saut à travers la ligne ; la retenue ci-dessous s'applique).
   if first and s.offset~=0 and g.offsetSign~=0 and (s.offsetSign==nil or s.offsetSign==g.offsetSign) and i~=a.calibrationIndex then
    local k=K.sideCap and (s.offset>0 and car.rightScale or s.offset<0 and car.leftScale) or 1
    c.offset=U.clamp(s.offset/(k and k>0 and k or 1)*(s.offsetSign or g.offsetSign),-1,1)
   end
   if a.caps.speed.available then send(a,s,'speed',car.index,c.cap,K.levelEpsilon) end
   -- 2.0.6 o (relecture, tour 9, V) : voiture de la mesure du sens latéral en cours (attente de la remise à zéro, côté du
   -- retour pris) : son décalage reste à la mesure, le plafond d'allure est servi ; avant : 0 écrit à chaque image, vers
   -- la voiture à côté.
   if g.offsetSign~=0 and a.caps.offset.available and i~=a.calibrationIndex then
    local offset=sideScaled(car,U.clamp(c.offset,-1,1)*g.offsetSign)
    -- 2.0.6 m (relecture, tour 7, T) : sens latéral de l'écriture gardé (s.offsetSign, voir M.restore).
    local move=math.abs(offset-s.offset)>=K.offsetEpsilon
    -- 2.0.6 o (relecture, tour 9, V) : décalage de l'app encore tenu au passage de la ligne (le tour de décélération part de
    -- 0) : gardé tant qu'une voiture est du côté où cette écriture le ramènerait, jugé comme à la restitution (sens de
    -- l'écriture s.offsetSign, sens courant s'il est inconnu) ; avant : 0 écrit aussitôt, vers la voiture à côté.
    if move and s.offset~=0 then
     local d=offset*g.offsetSign-s.offset*(s.offsetSign or g.offsetSign)
     Perception.occupancy(frame.cars,frame.count,i,g,a.safety)
     if d<0 and a.safety.left or d>0 and a.safety.right then move=false end
    end
    if move and Caps.call(a.caps,'offset',car.index,offset,false) then
     if offset~=0 and s.offsetSign~=nil and s.offsetSign~=g.offsetSign then a.recoveryDirty=true end
     s.offset=offset; s.offsetSign=offset~=0 and g.offsetSign or nil; s.offsetReset=offset==0
    end
   end
  elseif s.cooling then
   s.cooling=nil; s.reset=true
   if s.speed~=nil and car.valid and car.control and not car.player and Caps.restoreCall(a.caps,'speed',car.index,K.unlimitedSpeed) then s.speed=nil; a.recoveryDirty=true end
  end
 end
end
-- Drapeau noir du joueur levé (déchargement, désactivation, nouvelle session) ; jamais pendant une simple pause des
-- commandes (recalibration, sécurité).
function M.releaseBlackFlag(a)
 if a.blackFlag and Caps.restoreCall(a.caps,'penalty',-1,0,ac.PenaltyType and ac.PenaltyType.ReleaseBlackFlag or K.penaltyReleaseBlackFlag) then
  a.blackFlag=false; note(a,'INFO','drapeau noir leve',-1)
 end
end
-- Pénalité du joueur décidée par le moteur : écrite une seule fois par décision ; une écriture refusée est retentée à
-- l'image suivante tant que la capacité reste disponible (trois échecs la désactivent).
function M.penalty(a,frame,t)
 if t.requestId==(a.penaltyServed or 0) then return end
 if not a.allowed or frame.online or frame.replay or frame.paused or frame.player==0 then return end
 -- Beta 1.56 : coupure des gaz des limites de piste remplacée par du temps (pas écrite à temps) : jamais écrite ensuite.
 if t.cancelled==t.requestId then a.penaltyServed=t.requestId; a.penaltyHeld=nil; return end
 -- 2.2.0 (courses en jeu du 22 déc.) : AC exige que sa coupure des gaz soit purgée « avant la fin du tour en cours », sinon
 -- drapeau noir : donnée à 313 m de la ligne, elle disqualifiait le joueur 6 s plus tard. Trop près de la ligne pour la
 -- purger : elle attend le tour suivant ; course finie entre-temps : jamais écrite.
 if t.kind~='dq' then
  local me=frame.cars and frame.cars[frame.player]
  if me and me.finished then a.penaltyServed=t.requestId; a.penaltyHeld=nil; note(a,'INFO','penalite sans effet: course finie avant de pouvoir la purger',frame.player); return end
  -- Relecture de la nuit du 23 déc. : vitesse plancher (dernier virage lent avant la ligne) ; et, une fois retenue, elle attend que
  -- le compteur de tours change : la ligne d'arrivée n'est pas toujours à la position 0 de la trajectoire.
  -- Écrite au plus tard K.penaltyPast m après la position 0 (compteur de tours resté à 0 au départ), et retenue sur un tiers du
  -- tour au plus (très petit circuit).
  local held=me~=nil and a.penaltyHeld==t.requestId; local past=held and (me.spline or 1)<0.5 and me.spline*(frame.length or 0)>K.penaltyPast
  local same=me and me.lapValid and held and a.penaltyHeldLap==me.lap and not past
  if me and me.splineValid and (frame.length or 0)>0 and (same or (1-me.spline)*frame.length<math.min(frame.length/3,((me.speed or 0)>=1 and math.max(me.speed,K.penaltyFloor) or 0)*(t.seconds+K.penaltyReact))) then
   if a.penaltyHeld~=t.requestId then a.penaltyHeld=t.requestId; a.penaltyHeldLap=me.lap; note(a,'INFO',string.format('penalite retenue: ligne a %.0f m, purge au tour suivant',(1-me.spline)*frame.length),frame.player) end
   return
  end
  a.penaltyHeld=nil
 end
 local written
 if t.kind=='dq' then
  written=Caps.call(a.caps,'penalty',-1,-1,ac.PenaltyType and ac.PenaltyType.BlackFlag or K.penaltyBlackFlag)
  if written then a.blackFlag=true; note(a,'INFO','drapeau noir applique',frame.player) end
 else
  written=Caps.call(a.caps,'penalty',-1,t.seconds)
  if written then note(a,'INFO',string.format('penalite appliquee: coupure des gaz %.0f s',t.seconds),frame.player) end
 end
 if written or not a.caps.penalty.available then a.penaltyServed=t.requestId end
 -- Beta 1.56 : dernière décision réellement écrite (src/sanctions.lua : coupure des gaz confirmée, sinon du temps).
 if written then a.penaltyWritten=t.requestId end
end
-- Bip « DRS disponible » : fichier son de l'app, joué sans effet 3D ; un événement par bip, le précédent libéré.
local function disposeBeep(a) if a.beepEvent then pcall(function() a.beepEvent:dispose() end); a.beepEvent=nil end end
function M.beep(a,frame,d,muted)
 if d.beepId==(a.beepServed or 0) then return end
 a.beepServed=d.beepId
 if muted then return end
 if frame.online or frame.replay or frame.paused or not ac.AudioEvent or not callable(ac.dirname) then return end
 disposeBeep(a)
 local ok,event=pcall(ac.AudioEvent.fromFile,{filename=ac.dirname()..'/'..K.drsBeepFile,use3D=false,loop=false},false)
 -- Même niveau quelle que soit la caméra (CSP réduit par défaut à 25 % un son d'app entendu depuis le cockpit), sur le
 -- canal principal : seul le volume général du jeu s'applique.
 local function play()
  event.cameraInteriorMultiplier=1; event.cameraExteriorMultiplier=1; event.cameraTrackMultiplier=1; event.volume=d.volume or 1
  if event.setVolumeChannel and ac.AudioChannel then event:setVolumeChannel(ac.AudioChannel.Main) end
  event:start()
 end
 if ok and event and pcall(play) then a.beepEvent=event
 else
  if ok and event then a.beepEvent=event; disposeBeep(a) end
  if not a.beepFailed then a.beepFailed=true; note(a,'WARN','bip DRS: son indisponible',-1) end
 end
end
-- Bips du temps delta : fichier son de l'app, un seul événement créé une fois et relancé à chaque bip (jusqu'à
-- plusieurs par seconde), même niveau quelle que soit la caméra, canal principal.
function M.deltaBeep(a,frame,d,muted)
 if d.beepId==(a.deltaServed or 0) then return end
 a.deltaServed=d.beepId
 if muted then return end
 if frame.online or frame.replay or frame.paused or a.deltaFailed or not ac.AudioEvent or not callable(ac.dirname) then return end
 if not a.deltaEvent then
  local ok,event=pcall(ac.AudioEvent.fromFile,{filename=ac.dirname()..'/'..K.deltaBeepFile,use3D=false,loop=false},false)
  if ok and event then a.deltaEvent=event
   pcall(function() if event.setVolumeChannel and ac.AudioChannel then event:setVolumeChannel(ac.AudioChannel.Main) end end)
  else a.deltaFailed=true; note(a,'WARN','bip delta: son indisponible',-1); return end
 end
 local event=a.deltaEvent
 local function play()
  event.cameraInteriorMultiplier=1; event.cameraExteriorMultiplier=1; event.cameraTrackMultiplier=1; event.volume=d.volume or 1
  if event.stop then event:stop() end
  event:start()
 end
 if not pcall(play) then a.deltaFailed=true; pcall(function() event:dispose() end); a.deltaEvent=nil; note(a,'WARN','bip delta: son indisponible',-1) end
end
-- DRS coupé par les règles de course (toutes les voitures, joueur compris), rendu dès que la règle le permet ; une
-- instance précédente arrêtée net (repère ;D de la reprise) : tout est rendu une fois. Sans commandes (app inactive,
-- aucune voiture suivie) : tout est rendu.
function M.drs(a,frame,commands,now)
 if not a.allowed or frame.online or frame.replay or frame.paused then return end
 if a.drsRelease and frame.count>0 then
  local failed=false
  for i=1,frame.count do if not Caps.restoreCall(a.caps,'drs',frame.cars[i].index,false) then failed=true end end
  a.drsRelease=failed; a.recoveryDirty=true
 end
 local any=false
 for i=1,frame.count do
  local car=frame.cars[i]; local s=a.cars[i]; local cmd=commands and commands[i]
  local want=cmd~=nil and cmd.drsBlock==true
  if want~=s.drsBlocked then
   if want then if Caps.call(a.caps,'drs',car.index,true) then s.drsBlocked=true; a.recoveryDirty=true end
   elseif Caps.restoreCall(a.caps,'drs',car.index,false) then s.drsBlocked=false; a.recoveryDirty=true end
  end
  any=any or s.drsBlocked
  -- DRS des IA : ouverture demandée par le moteur au plus une fois par seconde par voiture ; fermeture au freinage
  -- aussitôt (quelques essais par seconde au plus).
  local open=cmd and cmd.drsWant
  if open~=nil and car.valid and car.control and not car.player and now>=s.drsAt+(open and K.drsAiRetry or K.drsAiCloseRetry) then
   if Caps.call(a.caps,'drsActive',car.index,open) then s.drsAt=now end
  end
 end
 a.drsAny=any
end
local function releaseDrs(a,frame)
 local pending=false
 for i=1,frame.count do
  local s=a.cars[i]
  if s.drsBlocked and Caps.restoreCall(a.caps,'drs',frame.cars[i].index,false) then s.drsBlocked=false; a.recoveryDirty=true end
  pending=pending or s.drsBlocked
 end
 a.drsAny=pending
end
M.releaseDrs=releaseDrs
-- 2.0.8 : aspiration faite par l'app (src/towpush.lua) : forces écrites à chaque image, tâche physique arrêtée à la
-- fermeture de l'app.
-- 2.0.8 (relecture) : écriture protégée : une erreur coupe l'aspiration seule (une ligne au journal), jamais le moteur.
function M.towPush(a,frame,commands,stats,dt,want,log)
 local t=a.tow; if not t then return end
 local ok,err=pcall(TowPush.write,t,frame,commands,stats,dt,want,log)
 if not ok then a.tow=nil; pcall(TowPush.stop,t); if log then pcall(log,'WARN','aspiration de l app: tache physique arretee: '..tostring(err):sub(1,160)) end end
end
function M.towStop(a) if a.tow then TowPush.stop(a.tow) end end
-- Overlay en jeu (Beta 1.25) : case de session d'AC (tour, temps restant, RACE OVER) masquée ou rendue ; taille de
-- l'écran ; messages d'AC écoutés et, sur demande, masqués. Un Disposable de CSP s'appelle pour être annulé.
function M.sessionBox(hide) return callable(ac.disableExtraHUDElements) and pcall(ac.disableExtraHUDElements,'sessionTime',hide)==true end
function M.screen()
 if not callable(ac.getUI) then return nil end
 local ok,s=pcall(ac.getUI)
 if ok and s and s.windowSize and U.finite(s.windowSize.x) and s.windowSize.x>0 then return s.windowSize end
 return nil
end
function M.listenMessages(fn)
 if not callable(ac.onMessage) then return nil end
 local ok,d=pcall(ac.onMessage,fn); return ok and d or nil
end
function M.blockMessages()
 if not callable(ac.blockSystemMessages) then return nil end
 local ok,d=pcall(ac.blockSystemMessages,'.'); return ok and d or nil
end
function M.dispose(d) if type(d)=='function' or callable(d) then pcall(d) end end
-- 2.0.6 (passe 30) : canal partagé des apps de la suite (ac.onSharedEvent, ac.broadcastSharedEvent de CSP), protégé :
-- fonction absente ou en erreur : nil (aucune écoute) ou false (rien d'envoyé).
function M.listenShared(channel,fn)
 if not callable(ac.onSharedEvent) then return nil end
 local ok,d=pcall(ac.onSharedEvent,channel,fn); return ok and d or nil
end
function M.broadcastShared(channel,text)
 if not callable(ac.broadcastSharedEvent) then return false end
 return (pcall(ac.broadcastSharedEvent,channel,text))
end
-- Refonte Racing 26 (Beta 1.35) : polices livrées avec l'app (fonts/, licence OFL) et icône de l'en-tête. Dossier des
-- polices relatif à l'app (« fonts ») s'il est complet, sinon nil (Segoe UI, noté une fois au journal) ; chemin
-- complet de l'icône, ou nil.
local fontFiles={'barlow/Barlow-Regular.ttf','barlow/Barlow-SemiBold.ttf','barlowcondensed/BarlowCondensed-SemiBold.ttf',
 'barlowcondensed/BarlowCondensed-Bold.ttf','barlowcondensed/BarlowCondensed-ExtraBoldItalic.ttf','jetbrainsmono/JetBrainsMono-Medium.ttf'}
local function scriptFolder()
 if not callable(ac.getFolder) or not ac.FolderID or not ac.FolderID.ScriptOrigin then return nil end
 local ok,dir=pcall(ac.getFolder,ac.FolderID.ScriptOrigin)
 return ok and type(dir)=='string' and dir~='' and dir or nil
end
-- Beta 2.0.1 : polices dans fonts2/ (dossier jamais livré avant). L'app en cours garde ses polices ouvertes (DirectWrite) :
-- la mise à jour en jeu ne peut pas remplacer un fichier de police déjà chargé (1.62 -> 2.0.0 refusée pour cette
-- raison). Un fichier chargé en continu ne change donc jamais à un chemin déjà livré (tests/assets_check.py) ; de
-- nouvelles polices vont dans un nouveau dossier, l'ancien fonts/ reste tel quel chez les joueurs.
M.fontFolder='fonts2'
function M.fontDir(a)
 local dir=scriptFolder()
 local ok,present=pcall(function()
  if not dir or not io or type(io.fileExists)~='function' then return false end
  for _,file in ipairs(fontFiles) do if not io.fileExists(dir..'/'..M.fontFolder..'/'..file) then return false end end
  return true
 end)
 if ok and present==true then return M.fontFolder end
 if a then note(a,'WARN','polices de l interface absentes (fonts2/) : Segoe UI',-1) end
 return nil
end
-- 2.0.8 (section WHK Racing) : page web ouverte dans le navigateur (adresses https seulement).
function M.openURL(url)
 if os and callable(os.openURL) and type(url)=='string' and url:sub(1,8)=='https://' then pcall(os.openURL,url); return true end
 return false
end
-- 2.1.0 : fichier supprimé (repère de remise des tailles) ; faux si impossible.
function M.deleteFile(path)
 if not io or type(io.deleteFile)~='function' or type(path)~='string' then return false end
 local ok,done=pcall(io.deleteFile,path); return ok and done~=false
end
function M.appFile(name)
 local dir=scriptFolder()
 if not dir or not io or type(io.fileExists)~='function' then return nil end
 local ok,present=pcall(io.fileExists,dir..'/'..name)
 return ok and present==true and dir..'/'..name or nil
end
-- Journal de session sur disque (Documents/Assetto Corsa/logs) : un fichier par lancement du jeu, trois précédents
-- conservés. Un rechargement de l'app dans le même lancement (repère dans ac.store) poursuit le même fichier.
-- 2.0.6 h (décision du pilote du 23 novembre) : décalage des fichiers gardés (AdvancedIA.log devient .1, .1 devient .2…),
-- le même au lancement et quand le journal atteint sa taille limite (journalNext).
local function journalShift(base)
 -- 2.0.5 g (relecture, tour 5, N) : une place restée prise (fichier tenu ouvert par un autre programme, déplacement
 -- refusé) n'est jamais écrasée par le fichier suivant : décalage arrêté là ; seul le plus ancien est remplacé.
 -- 2.0.6 n (relecture, tour 8) : déplacement qui lève une erreur traité comme un déplacement refusé (pcall, comme la
 -- 2.0.5) : au lancement, le journal est quand même ouvert (fichier précédent poursuivi) ; avant : aucun journal.
 for n=K.journalKeep-1,1,-1 do local from,to=base..'.'..n..'.log',base..'.'..(n+1)..'.log'; if io.fileExists(from) and (n==K.journalKeep-1 or not io.fileExists(to)) then pcall(io.move,from,to,true) end end
 if io.fileExists(base..'.log') and not io.fileExists(base..'.1.log') then pcall(io.move,base..'.log',base..'.1.log',true) end
end
-- 2.0.9 (audit des saccades : journal ouvert puis refermé toutes les 2 s, images figées jusqu'à 1,25 s en jeu quand
-- Windows retient le fichier) : fichier tenu ouvert (a.journalFile), vidé à chaque lot, refermé au déchargement, avant
-- chaque décalage et après une erreur (rouvert au lot suivant).
function M.journalClose(a)
 local f=a.journalFile; a.journalFile=nil
 if f then pcall(f.close,f) end
end
function M.journalOpen(a)
 M.journalClose(a)
 a.journalPath=nil; a.journalBytes=0; a.journalBase=nil
 local ok=pcall(function()
  if not io or type(io.open)~='function' or not ac.getFolder or not ac.FolderID or not ac.FolderID.Logs then return end
  local root=ac.getFolder(ac.FolderID.Logs)
  if type(root)~='string' or root=='' then return end
  local base=root..'/AdvancedIA'
  local continued=M.loadText(K.journalMarker)=='1' and type(io.fileExists)=='function' and io.fileExists(base..'.log')
  local shifted=not continued and type(io.fileExists)=='function' and type(io.move)=='function'
  if shifted then journalShift(base) end
  -- 2.0.5 g (relecture, tour 5, N) : fichier précédent resté en place après le décalage (déplacement refusé) : poursuivi,
  -- jamais vidé ; sans décalage possible (ancien CSP) : comme avant.
  local append=continued or shifted and io.fileExists(base..'.log')
  local f=io.open(base..'.log',append and 'a' or 'w'); if not f then return end
  if append and f.seek then a.journalBytes=tonumber(f:seek('end')) or 0 end
  f:close(); a.journalPath=base..'.log'; a.journalBase=base; M.storeText(K.journalMarker,'1')
 end)
 return ok and a.journalPath~=nil
end
function M.clockText()
 if not os or type(os.date)~='function' then return '----------' end
 local ok,text=pcall(os.date,'%Y-%m-%d %H:%M:%S')
 return ok and type(text)=='string' and text or '----------'
end
-- 2.0.6 h (décision du pilote du 23 novembre : la fin d'une longue course manquait au journal) : taille limite atteinte,
-- le journal continue dans un nouveau fichier, avec le décalage du lancement (AdvancedIA.log, puis .1 à .3) : la place
-- prise sur le disque reste bornée par les fichiers gardés ; le lot qui dépasse est écrit en entier dans le nouveau
-- fichier. Jamais pour un fichier vide (lot plus gros que la limite) ni sans le nom posé par M.journalOpen ; décalage
-- ou ouverture impossible : arrêt comme avant, avec l'avis de taille ; fichier du moment pas déplacé (tenu ouvert par un
-- autre programme) : jamais rouvert pour écriture, il serait vidé.
local function journalNext(a)
 M.journalClose(a)
 local base=a.journalBase
 if type(base)~='string' or a.journalPath~=base..'.log' or not (a.journalBytes>0) or type(io.fileExists)~='function' or type(io.move)~='function' then return false end
 -- 2.0.6 i (relecture, tour 3) : fichier du moment mis de côté d'abord (déplacement refusé : rien n'est décalé, aucun
 -- fichier plus ancien perdu), puis décalage et remise en .1.
 -- 2.0.6 k (relecture, tour 5, N) : .1 pas libéré par le décalage (fichier tenu ouvert) : part du moment remise en place
 -- et arrêt à la taille limite, comme quand le premier déplacement est refusé ; aucun fichier récent écrasé (au plus le
 -- plus ancien est supprimé, 2.0.6 l : relecture, tour 6, Q).
 local held=base..'.next.log'
 -- 2.0.6 j (relecture, tour 4 ; décision du pilote du 23 novembre : ne jamais rien perdre) : part d'un changement
 -- précédent restée de côté (dernier renommage refusé) : jamais écrasée ; arrêt à la taille limite avec l'avis de
 -- taille, comme quand un déplacement est refusé.
 if io.fileExists(held) then return false end
 local ok=pcall(function() io.move(base..'.log',held,true); if io.fileExists(base..'.log') or not io.fileExists(held) then error('journal') end; journalShift(base); if io.fileExists(base..'.1.log') then io.move(held,base..'.log',true); error('journal') end; io.move(held,base..'.1.log',true); local f=io.open(base..'.log','w'); if not f then error('journal') end; f:close() end)
 if not ok then return false end
 a.journalBytes=0
 note(a,'INFO',string.format('journal: suite dans un nouveau fichier (%d Mo atteints)',math.floor(K.journalMaxBytes/1048576+0.5)),-1)
 return true
end
function M.journalWrite(a,text)
 if not a.journalPath or type(text)~='string' or text=='' then return false end
 local full=a.journalBytes+#text>K.journalMaxBytes
 if full and journalNext(a) then full=false end
 if full then text='=== journal limite a '..K.journalMaxBytes..' octets pour ce lancement ===\n' end
 -- Relecture 2.0.4 (F2) : le fichier est refermé même si l'écriture échoue (disque plein, fichier verrouillé).
 local ok=pcall(function()
  if not a.journalFile then a.journalFile=io.open(a.journalPath,'a') end
  local f=a.journalFile; f:write(text); if f.flush then f:flush() end
 end)
 if not ok then M.journalClose(a) end
 if ok then a.journalBytes=a.journalBytes+#text else a.journalFailures=(a.journalFailures or 0)+1 end
 if full or not ok and a.journalFailures>=K.capabilityFailures or a.journalBytes>=K.journalMaxBytes and not a.journalBase then a.journalPath=nil; M.journalClose(a) end
 return ok
end
-- Beta 1.56 (décision du pilote, option coupée par défaut) : rapport de course en CSV à côté du journal
-- (logs/AdvancedIA-race.csv), K.sanReportKeep fichiers gardés (.csv puis .1.csv à .4.csv, rotation comme le journal),
-- au plus K.sanReportMaxBytes octets (lignes en trop laissées de côté). Renvoie vrai et le nom du fichier, ou faux et
-- la raison (jamais un chemin complet).
-- 2.0.8-test2h23 : fichier de bilan des courses (logs/K.statsFile.csv) : une ligne ajoutée par course, en-tête à la
-- création ; recommencé au-delà de K.statsMaxBytes octets. Renvoie vrai et le nom du fichier, ou faux et la raison.
function M.statsAppend(_,header,row)
 if type(header)~='string' or type(row)~='string' or row=='' then return false,'bilan vide' end
 local date=M.clockText()
 local line=row:gsub('{date}',function() return date end)
 local name,f=nil,nil
 local ok,err=pcall(function()
  if not io or type(io.open)~='function' or not ac.getFolder or not ac.FolderID or not ac.FolderID.Logs then error('fichiers indisponibles',0) end
  local root=ac.getFolder(ac.FolderID.Logs)
  if type(root)~='string' or root=='' then error('dossier des journaux inconnu',0) end
  local path=root..'/'..K.statsFile..'.csv'
  local size=-1
  local r=io.open(path,'r'); if r then size=r:seek('end') or 0; r:close() end
  local fresh=size<=0 or size>K.statsMaxBytes
  f=io.open(path,fresh and 'w' or 'a'); if not f then error('ouverture impossible',0) end
  if fresh then f:write(header,'\n') end
  f:write(line,'\n'); f:close(); f=nil; name=K.statsFile..'.csv'
 end)
 if f then pcall(f.close,f) end
 if ok and name then return true,name end
 return false,tostring(err or 'ouverture impossible'):sub(1,80)
end
function M.reportWrite(a,lines)
 if type(lines)~='table' or #lines==0 then return false,'rapport vide' end
 local parts,size={},0
 -- En-tête : date de l'écriture (src/sanctions.lua n'a pas accès à l'horloge).
 local date=M.clockText()
 for k=1,#lines do
  local row=(k==1 and (tostring(lines[k]):gsub('{date}',function() return date end)) or tostring(lines[k]))..'\n'
  if size+#row>K.sanReportMaxBytes then break end
  parts[#parts+1]=row; size=size+#row
 end
 local name,f=nil,nil
 local ok,err=pcall(function()
  if not io or type(io.open)~='function' or not ac.getFolder or not ac.FolderID or not ac.FolderID.Logs then error('fichiers indisponibles',0) end
  local root=ac.getFolder(ac.FolderID.Logs)
  if type(root)~='string' or root=='' then error('dossier des journaux inconnu',0) end
  local base=root..'/'..K.sanReportFile
  if type(io.fileExists)=='function' and type(io.move)=='function' then
   for n=K.sanReportKeep-2,1,-1 do local from=base..'.'..n..'.csv'; if io.fileExists(from) then io.move(from,base..'.'..(n+1)..'.csv',true) end end
   if io.fileExists(base..'.csv') then io.move(base..'.csv',base..'.1.csv',true) end
  end
  f=io.open(base..'.csv','w'); if not f then error('ouverture impossible',0) end
  f:write(table.concat(parts)); f:close(); f=nil; name=K.sanReportFile..'.csv'
 end)
 -- Relecture 2.0.4 (F2) : fichier refermé si l'écriture a échoué.
 if f then pcall(f.close,f) end
 if ok and name then return true,name end
 a.reportFailures=(a.reportFailures or 0)+1
 return false,tostring(err or 'ouverture impossible'):sub(1,80)
end
function M.storeText(key,text)
 if not ac.store then return false end
 local ok,result=pcall(ac.store,key,text)
 return ok and result~=false
end

local function writeHint(fn,index,value)
 if not callable(fn) then return false end
 local ok,result=pcall(fn,index,value)
 return ok and result~=false
end
function M.restoreCold(a,s,car,force)
 if not car or not car.valid and not force or not s.coldHint then return false end
 if s.coldBaseId~=(car.identity or car.id) then
  s.coldHint=nil; s.coldBase=nil; s.coldBaseId=nil; a.recoveryDirty=true
  return false
 end
 if force then
  if a.allowed then writeHint(physics and physics.setAITyresHint,car.index,s.coldBase or 1) end
  s.coldHint=nil; a.recoveryDirty=true
  return true
 end
 if not car.control or car.player or not a.allowed or a.caps and a.caps.blocked then return false end
 if not writeHint(physics and physics.setAITyresHint,car.index,s.coldBase or 1) then return false end
 s.coldHint=nil; a.recoveryDirty=true
 return true
end
local function coldFactor(car)
 if not car.wearKnown or not car.tyreTemp or not car.tyreOptimum then return 1 end
 local total=0
 for j=1,4 do
  local t,opt=car.tyreTemp[j],car.tyreOptimum[j]
  if not U.finite(t) or not U.finite(opt) or opt<30 or opt>160 or t<=0 then return 1 end
  total=total+math.max(0,opt-t)
 end
 return 1-0.045*U.clamp((total/4-8)/42,0,1)
end
-- 2.0.8.1 (demande de SuperHUD, accord du pilote du 9 décembre) : prudence écrite par l'app pour chaque IA (celle que
-- CSP applique, sans lecture possible), publiée dans ac.store (K.cautionKey) au plus toutes les K.cautionPeriod s et
-- seulement quand la liste change : « v=1;stamp=<n>;c=<index AC>:<prudence>,… », stamp + 1 à chaque écriture ; voiture
-- non gérée (joueur, rendue à AC, stands) absente ; liste vide quand plus rien n'est écrit (aussi à la restitution finale).
-- Lecture seule pour les autres apps ; AdvancedIA n'en dépend jamais.
-- 2.0.8.1 (départs du pilote du 9 décembre : tête-à-queue au premier virage sur pneus froids ; décision du pilote :
-- « au premier tour, les pneus peuvent être froids : un peu moins de vitesse de passage » ; 0,85 retenu après les essais
-- à 0,90, 0,95 et 0,85) : en course, jusqu'au premier tour bouclé, indice de grip supposé par l'IA d'AC ([TYRES] HINT
-- d'ai.ini, physics.setAITyresHint) écrit à K.coldHintFactor fois sa valeur d'origine (lue une fois par voiture) ; rendu
-- dès la ligne franchie, à l'arrêt de l'app et à la restitution finale (M.coldHintRelease, appelé par M.restore).
local function fileHint(car)
 local base=1
 if ac.INIConfig~=nil and callable(ac.INIConfig.carData) then
  local ok,ini=pcall(ac.INIConfig.carData,car.index,'ai.ini')
  if ok and ini~=nil and callable(ini.get) then local okv,v=pcall(ini.get,ini,'TYRES','HINT',1); if okv then base=U.number(tonumber(v),0.1,5,1) end end
 end
 return base
end
-- 2.2.0 (Monza, 23 décembre à 18 h 47, quatre voitures identiques : 110 % à 1,3 s au tour du 100 %, pas plus vite que le 103 % : adhérence en
-- plus donnée à la voiture, jamais annoncée à l'IA) : au-dessus de 100 % de niveau (s.top, src/director.lua), même indice relevé de
-- K.topHint à 110 % : l'IA vise la vitesse de passage que cette adhérence permet. Moins sur le mouillé, jamais en rythme réaliste.
-- 2.2.0 (Monza, 23 décembre à 19 h 25 : 110 % à 0,3 s seulement du 103 % ; le pilote : « les meilleurs points de freinage ») : indice de freinage de
-- l'IA d'AC ([PEDALS] BRAKE_HINT d'ai.ini, physics.setAIBrakeHint) relevé de K.topBrake à 110 %, dans la même mesure que l'adhérence
-- annoncée (more, M.topHint) ; valeur d'origine rendue quand le niveau redescend, aux stands et à l'arrêt de l'app.
function M.topBrake(s,car,more)
 local setter=physics and physics.setAIBrakeHint
 if not callable(setter) then return end
 local id=car.identity or car.id
 if s.brakeId~=id then s.brakeId=id; s.brakeBase=nil; s.brakeHint=nil end
 local want=more>0 and 1+K.topBrake*more/K.topHint or 1
 if want==1 and s.brakeHint==nil then return end
 if s.brakeBase==nil then
  s.brakeBase=1
  if ac.INIConfig~=nil and callable(ac.INIConfig.carData) then
   local ok,ini=pcall(ac.INIConfig.carData,car.index,'ai.ini')
   if ok and ini~=nil and callable(ini.get) then local okv,v=pcall(ini.get,ini,'PEDALS','BRAKE_HINT',1); if okv then s.brakeBase=U.number(tonumber(v),0.1,5,1) end end
  end
 end
 local v=s.brakeBase*want
 if s.brakeHint==nil or math.abs(s.brakeHint-v)>0.005 then if writeHint(setter,car.index,v) then s.brakeHint=want~=1 and v or nil end end
end
function M.topHint(eng,i,car,frame)
 local s=eng.states and eng.states[i]; local top=s and s.top or 0
 if top<=0 or eng.run.realisticPace or not frame.started or not (eng.commands[i] and eng.commands[i].active) or not car.valid or not car.control or car.player or car.pit then return 0 end
 return K.topHint*top*(s.topTrust or 1)*(1-U.clamp(frame.wet or 0,0,1)) -- confiance : src/director.lua, M.topTrust
end
-- 2.2.0 (relecture du 22 déc.) : ai.ini lu à l'avance, une voiture par image avant le départ (a.hintFile) ; avant, tout le
-- plateau était lu à l'image du feu vert (une saccade de 52 ms relevée). Valeur et image d'écriture inchangées.
function M.coldHint(a,frame,eng)
 if not K.coldHint or not a.allowed or a.caps and a.caps.blocked or frame.online or frame.replay or frame.paused then return end
 local setter=physics and physics.setAITyresHint
 if not callable(setter) then return end
 local race=eng.profile=='C' and frame.started and not (eng.incidents and eng.incidents.formation)
 local files=a.hintFile; if not files then files={}; a.hintFile=files end
 local ahead=eng.profile=='C' and not race
 for i=1,frame.count do
  local car=frame.cars[i]; local s=a.cars[i]
  -- Autre voiture à cette place : indice d'origine relu.
  local id=car.identity or car.id
  if s.coldHint~=nil and car.valid and s.coldBaseId~=id then M.restoreCold(a,s,car) end
  if s.coldHint==nil and s.coldBaseId~=id then s.coldBase=nil end
  if ahead and id~=nil and files[id]==nil and car.valid and car.control and not car.player then files[id]=fileHint(car); ahead=false end
  -- 2.1.0 (décision du pilote du 10 décembre, revue le même jour) : comme en 2.0.8.1, case « Premier tour attentif »
  -- cochée ou non ; seule l'agressivité au départ module la valeur.
  local lapOne=race and car.valid and car.control and not car.player and not car.pit and (car.lap or 0)<1+(eng.lapBase and eng.lapBase[i] or 0)
   and eng.commands[i] and eng.commands[i].active
  local measured=eng.run.realisticPace and lapOne and coldFactor(car) or nil
  if measured==1 or eng.run.realisticPace and s.reset then lapOne=false end
  local more=M.topHint(eng,i,car,frame); M.topBrake(s,car,eng.states and eng.states[i] and eng.states[i].topBusy and 0 or more) -- jamais retardé derrière une voiture
  if lapOne and (s.coldHint==nil or measured and math.abs(s.coldHint-(s.coldBase or 1)*measured)>0.008) then
   if s.coldBase==nil then
    s.coldBase=id~=nil and files[id] or fileHint(car); s.coldBaseId=id
   end
   -- 2.1.0 : de K.coldHintFactor (départ prudent, défaut) à K.coldHintBold (départ le plus agressif).
   -- Départ rapide (2.1.0) : de là vers 1,00.
   local bold,rush=C.startBoldness(eng.run),C.startRush(eng.run)
   local f=K.coldHintFactor+(K.coldHintBold-K.coldHintFactor)*bold
   f=f+(1-f)*rush
   local v=s.coldBase*(measured or f)*(1+more)
   local first=s.coldHint==nil
   if writeHint(setter,car.index,v) then
    s.coldHint=v
    if first then a.recoveryDirty=true; note(a,'INFO',string.format('premier tour: pneus froids, %s, indice de grip %.2f -> %.2f jusqu a la ligne (audace du depart %.2f, depart rapide %.2f)',car.name or '?',s.coldBase,v,bold,rush),i) end
   end
  elseif not lapOne and more>0 then
   if s.coldBase==nil then s.coldBase=id~=nil and files[id] or fileHint(car); s.coldBaseId=id end
   local v=s.coldBase*(1+more)
   if s.coldHint==nil or math.abs(s.coldHint-v)>0.005 then
    local first=s.coldHint==nil
    if writeHint(setter,car.index,v) then
     s.coldHint=v; if first then a.recoveryDirty=true end
     if s.topNoted~=id then s.topNoted=id; note(a,'INFO',string.format('niveau au-dessus de 100 %%: %s, indice de grip %.2f -> %.2f',car.name or '?',s.coldBase,v),i) end
    end
   end
  elseif not lapOne and s.coldHint~=nil and M.restoreCold(a,s,car) then
   note(a,'INFO',string.format('premier tour: pneus froids, %s, indice de grip rendu (%.2f)',car.name or '?',s.coldBase or 1),i)
  end
 end
end
function M.coldHintRelease(a,frame)
 for i=1,K.maxCars do
  local s=a.cars[i]
  if s and s.brakeHint~=nil then local car=frame and not frame.online and i<=frame.count and frame.cars[i]; if car and a.allowed then M.topBrake(s,car,0) end; s.brakeHint=nil end
  if s and s.coldHint~=nil then
   local car=frame and not frame.online and i<=frame.count and frame.cars[i]
   if car then M.restoreCold(a,s,car,true) else s.coldHint=nil; a.recoveryDirty=true end
  end
 end
end
function M.publishCaution(a,frame,clock,force)
 if not force and clock<(a.cautionAt or -math.huge) then return end
 a.cautionAt=clock+K.cautionPeriod
 local parts={}
 if not force then
  for i=1,frame.count do
   local s=a.cars[i]; local car=frame.cars[i]
   if s and s.owned and s.caution~=nil and car.valid and not car.player then parts[#parts+1]=string.format('%d:%.2f',car.index,s.caution) end
  end
 end
 local list=table.concat(parts,',')
 if list==(a.cautionList or '') then return end
 a.cautionList=list; a.cautionStamp=(a.cautionStamp or 0)+1
 M.storeText(K.cautionKey,'v=1;stamp='..a.cautionStamp..';c='..list)
end
function M.loadText(key) if not ac.load then return nil end local ok,text=pcall(ac.load,key); return ok and text or nil end
-- Beta 1.52 (décision du pilote) : état de la mise à jour d'une app compagne, publié par elle-même dans la mémoire de la
-- partie (contrat v1 avec SpotterEnginer : « v=1;installed=…;latest=…;state=…[;needs=…] », champs inconnus ignorés).
-- Lecture seule : AdvancedIA ne télécharge ni n'installe jamais rien pour elle. nil si absent ou illisible.
local companionStates={available=true,uptodate=true,checking=true,error=true,incompatible=true}
local function companionVersion(value) return type(value)=='string' and #value>0 and #value<=K.companionVersionBytes and value:match('^[%w%.%-%? ]+$')~=nil end
function M.parseCompanionUpdate(text)
 if type(text)~='string' or #text>K.companionUpdateBytes or text:sub(1,4)~='v=1;' then return nil end
 local fields={}
 for key,value in text:gmatch('(%w+)=([^;]*)') do fields[key]=value end
 if not companionStates[fields.state] or not companionVersion(fields.installed) then return nil end
 -- Beta 1.59 : version qui ne peut pas se mettre à jour seule (son bouton reste grisé) : mise à jour à la main.
 local manual=fields.state=='available' and K.companionManualVersions[fields.installed]==true or nil
 return {state=fields.state,installed=fields.installed,latest=companionVersion(fields.latest) and fields.latest or nil,needs=companionVersion(fields.needs) and fields.needs or nil,manual=manual}
end
function M.companionUpdate(key) return M.parseCompanionUpdate(M.loadText(key)) end
-- Fenêtre de réglages d'une app compagne ouverte (elle y gère seule sa mise à jour) ; false si impossible.
function M.openCompanion(window)
 if not ac or not callable(ac.accessAppWindow) then return false end
 local ok,w=pcall(ac.accessAppWindow,window)
 if not ok or not w then return false end
 return (pcall(function() w:setVisible(true) end))
end
function M.message(title,text) if callable(ac.setMessage) then return pcall(ac.setMessage,title,text) end return false end
-- Message témoin du masquage des messages d'AC (Beta 1.26), le plus bref possible.
function M.probeMessage(title) if callable(ac.setMessage) then return pcall(ac.setMessage,title,'',nil,K.probeTime) end return false end
-- Fichier d'un dossier de CSP (cfg/extension, cfg/extension/state, extension/config) ; nil sans ce dossier.
local function folderFile(id,name)
 if not ac.getFolder or not ac.FolderID or not ac.FolderID[id] then return nil end
 local ok,root=pcall(ac.getFolder,ac.FolderID[id])
 return ok and type(root)=='string' and root~='' and root..'\\'..name or nil
end
-- AI flood de CSP (Beta 1.26) : réglage de l'utilisateur (cfg/extension/new_behaviour.ini, absent tant qu'il n'a rien
-- changé) et défauts de CSP (extension/config/new_behaviour.ini) ; écriture sûre (fichier temporaire, puis remplacement).
local function floodPath(id) return folderFile(id,'new_behaviour.ini') end
function M.floodRead()
 if not io or type(io.load)~='function' then return nil,nil,false end
 local user,system=floodPath('ExtCfgUser'),floodPath('ExtCfgSys')
 if not user then return nil,nil,false end
 local ok,text=pcall(io.load,user)
 if ok and text==nil and callable(io.fileExists) then
  local known,present=pcall(io.fileExists,user)
  if known and present==false then text='' end
  if known and present==true and callable(io.fileSize) then local okSize,size=pcall(io.fileSize,user); if okSize and size==0 then text='' end end -- fichier vide
 end
 local okSystem,defaults=false,nil
 if system then okSystem,defaults=pcall(io.load,system) end
 return ok and type(text)=='string' and text or '',okSystem and type(defaults)=='string' and defaults or nil,ok and type(text)=='string' and callable(io.fileExists) and callable(io.save)
end
-- Beta 1.39 : reste new_behaviour.ini.bak laissé dans cfg/extension (io.replaceFile des versions d'avant la 1.38, ou
-- plantage entre une écriture et l'effacement de son reste), effacé au lancement ; ce seul fichier. Vrai s'il a été
-- effacé. 2.2.0 : rétabli (retiré par la version de Codex : un reste bloquait alors à vie l'écriture du réglage).
function M.floodLeftover()
 local path=floodPath('ExtCfgUser')
 if not path or not io or type(io.fileExists)~='function' or type(io.deleteFile)~='function' then return false end
 local bak=path..'.bak'
 local okExists,present=pcall(io.fileExists,bak)
 if not (okExists and present==true) then return false end
 pcall(io.deleteFile,bak)
 local okAfter,still=pcall(io.fileExists,bak)
 return okAfter and still~=true
end
-- Beta 1.52 : ancienne version désinstallée (plus de apps/lua/<old>/manifest.ini, lu sans erreur) : copie laissée par sa
-- mise à jour (cfg/extension/state/<work>, ACAdvancedIA-update : ses versions next, current et backup) effacée.
-- Ce seul dossier, au nom exact, dans le dossier d'état de CSP (jamais AdvancedIA-update, celui de cette app, ni le
-- fichier ACAdvancedIA-cspgui.ini voisin) ; tout le contenu listé d'abord, rien n'est effacé si un nom est douteux
-- (« .. », séparateur, « : ») ou si la liste dépasse K.oldWorkMaxFiles entrées ou K.oldWorkMaxDepth niveaux. Une
-- fois effacé, rien n'est plus tenté ; toute erreur laisse le reste en place, sans message. Vrai si le dossier a disparu.
local function oldWorkList(dir,rel,depth,out)
 if depth>K.oldWorkMaxDepth then error('profondeur',0) end
 io.scanDir(dir,'*',function(name,attr)
  if name=='.' or name=='..' then return end
  if type(name)~='string' or name=='' or name:find('..',1,true) or name:find('[/\\:]') then error('nom',0) end
  if #out>=K.oldWorkMaxFiles then error('taille',0) end
  local path=rel=='' and name or rel..'/'..name
  if attr and attr.isDirectory then oldWorkList(dir..'/'..name,path,depth+1,out); out[#out+1]={path=path,dir=true}
  else out[#out+1]={path=path,dir=false} end
 end)
 return out
end
function M.oldWorkLeftover(old,work)
 local ok,done=pcall(function()
  if type(old)~='string' or not old:match('^[%w_%-]+$') or type(work)~='string' or not work:match('^[%w_%-]+$') then return false end
  if type(ac)~='table' or type(ac.getFolder)~='function' or type(ac.FolderID)~='table' or not ac.FolderID.ExtCfgState or not ac.FolderID.ACAppsLua then return false end
  if type(io)~='table' then return false end
  for _,name in ipairs({'fileExists','dirExists','scanDir','deleteFile','deleteDir'}) do if type(io[name])~='function' then return false end end
  local apps,state=ac.getFolder(ac.FolderID.ACAppsLua),ac.getFolder(ac.FolderID.ExtCfgState)
  if type(apps)~='string' or apps=='' or type(state)~='string' or state=='' then return false end
  apps=apps:gsub('\\','/'):gsub('/+$',''); state=state:gsub('\\','/'):gsub('/+$','')
  if apps=='' or state=='' then return false end
  -- Ancienne version encore là (ou réponse douteuse) : rien n'est touché.
  if io.fileExists(apps..'/'..old..'/manifest.ini')~=false then return false end
  local root=state..'/'..work
  if io.dirExists(root)~=true then return false end
  local list=oldWorkList(root,'',1,{})
  for _,item in ipairs(list) do if not item.dir then io.deleteFile(root..'/'..item.path) end end
  -- Dossiers listés les plus profonds d'abord (chaque dossier ajouté après son contenu), puis le dossier lui-même.
  for _,item in ipairs(list) do if item.dir then io.deleteDir(root..'/'..item.path) end end
  io.deleteDir(root)
  return io.dirExists(root)==false
 end)
 return ok and done==true
end

-- Options de CSP de gui.ini tenues par l'app (Beta 1.40, src/cspgui.lua) : réglage de l'utilisateur
-- (cfg/extension/gui.ini, absent tant qu'il n'a rien changé), fichier d'état de l'app (cfg/extension/state, que CSP ne
-- relit pas, hors du dossier de la mise à jour), mémoire de la partie (ac.store) et options appliquées par CSP.
-- Texte d'un fichier et sa présence ; nil si illisible. 2.2.0 (relecture) : fichier vide lu '' même si io.load ne rend
-- rien pour lui (taille 0 relue), jamais « illisible ».
local function fileText(path)
 local okExists,present=pcall(io.fileExists,path)
 if not okExists then return nil,false end
 if present~=true then return '',false end
 local ok,text=pcall(io.load,path)
 if ok and type(text)=='string' then return text,true end
 if callable(io.fileSize) then local okSize,size=pcall(io.fileSize,path); if okSize and size==0 then return '',true end end
 return nil,true
end
-- Écriture sûre d'un fichier de cfg/extension (gui.ini, new_behaviour.ini, fichier d'état) ou d'un fichier des circuits.
-- Beta 1.38 : io.save(…, true) passe par io.replaceFile, qui laisse l'ancien contenu en <fichier>.bak : ce reste est
-- effacé après chaque écriture. 2.2.0 : contenu attendu (expected, expectedExists : texte et présence lus juste avant)
-- relu avant d'écrire : un fichier changé entre-temps (par le pilote ou une autre app) n'est jamais écrasé ; contenu relu
-- après l'écriture. Un .bak déjà là (plantage entre une écriture et l'effacement de son reste, ou reste d'une autre
-- écriture) n'empêche jamais l'écriture : effacé avant (io.replaceFile l'écraserait de toute façon), comme la 2.1.0
-- l'effaçait après ; la version de Codex refusait alors toute écriture, et la restitution de gui.ini et de
-- new_behaviour.ini restait bloquée à vie.
local function bakGone(bak)
 if not callable(io.deleteFile) then return end
 local ok,present=pcall(io.fileExists,bak)
 if ok and present==true then pcall(io.deleteFile,bak) end
end
local function saveClean(path,text,expected,expectedExists)
 if not path or not io or not callable(io.save) or not callable(io.fileExists) or not callable(io.load) or type(text)~='string' then return false end
 local bak=path..'.bak'
 if expected~=nil or expectedExists~=nil then
  local old,exists=fileText(path)
  if old==nil or expected~=nil and old~=expected or expectedExists~=nil and exists~=expectedExists then return false end
 end
 bakGone(bak)
 local saved,done=pcall(io.save,path,text,true)
 if not saved or done==false then return false end
 local actual,created=fileText(path)
 bakGone(bak)
 return created and actual==text
end
function M.floodWrite(text,before) return saveClean(floodPath('ExtCfgUser'),text,before) end
function M.floodCommit(a,text,before,backup,written)
 local g=a.stores.g
 if not g then return false end
 local function put(b,w) g.floodBackup=b; g.floodWritten=w; return g.floodBackup==b and g.floodWritten==w end
 local prev,old=g.floodBackup,g.floodWritten
 -- Save recovery data before acquisition. Clear only after successful restoration.
 if backup~='' then
  local ok,stored=pcall(put,backup,written)
  if not ok or not stored then pcall(put,prev,old); return false end
 end
 if not M.floodWrite(text,before) then pcall(put,prev,old); return false end
 if backup=='' then pcall(put,'','') end
 return true
end
local function removeFile(path,expected)
 if expected~=nil and fileText(path)~=expected then return false end
 pcall(io.deleteFile,path)
 local ok,present=pcall(io.fileExists,path)
 return ok and present~=true
end
function M.cspPort()
 -- Nom du fichier d'état volontairement resté « ACAdvancedIA-cspgui.ini » au changement de nom de l'app (Beta 1.49) :
 -- les valeurs d'origine gardées par les versions d'avant y restent lues et rendues (migration) ; ne pas le renommer.
 local gui,state=folderFile('ExtCfgUser','gui.ini'),folderFile('ExtCfgState','ACAdvancedIA-cspgui.ini')
 local ready=gui~=nil and state~=nil and io~=nil and callable(io.load) and callable(io.save) and callable(io.fileExists) and callable(io.deleteFile)
  and ac.INIConfig~=nil and callable(ac.INIConfig.cspModule) and ac.CSPModuleID~=nil
 return {ready=ready,
  read=function() return fileText(gui) end,
  write=function(text,before,exists) return saveClean(gui,text,before,exists) end,
  remove=function(before) return removeFile(gui,before) end,
  loadState=function() return (fileText(state)) end,
  saveState=function(text) if text=='' then return removeFile(state) end return saveClean(state,text) end,
  loadSession=function() return M.loadText('humanai:cspgui') end,
  saveSession=function(text) M.storeText('humanai:cspgui',text) end,
  loaded=function(key)
   local ok,value=pcall(readOption,key)
   if ok and type(value)=='boolean' then return value elseif ok and type(value)=='number' then return value~=0 end
   return nil
  end}
end
-- Relecture de gui.ini par CSP (réglage changé en jeu, ou écrit par l'app).
function M.watchGui(fn)
 if not callable(ac.onCSPConfigChanged) or not ac.CSPModuleID then return nil end
 local ok,d=pcall(ac.onCSPConfigChanged,ac.CSPModuleID.GUI,fn)
 return ok and d or nil
end
-- Beta 1.60 (tranche C, recherche seulement) : sonde en LECTURE SEULE de ai.ini, journal détaillé allumé, une ligne par
-- modèle de voiture, une voiture par image. Dit si les valeurs d'origine (anticipation, freinage, pneus) sont lisibles
-- sur les voitures du pilote : condition de toute écriture future. Rien n'est écrit dans le jeu.
local function aiIniValue(ini,section,key)
 local ok,value=pcall(ini.get,ini,section,key,-1)
 if not ok or type(value)~='number' or value~=value or value<0 then return 'absent' end
 return string.format('%.3g',value)
end
function M.aiIniProbe(a,frame)
 a.aiIniSeen=a.aiIniSeen or {}
 local i=a.aiIniNext or 1
 if i>frame.count then a.aiIniDone=true; return end
 a.aiIniNext=i+1
 local car=frame.cars[i]
 if not (car.valid and car.control and not car.player) or car.id==nil or car.id=='' or a.aiIniSeen[car.id] then return end
 a.aiIniSeen[car.id]=true
 if not (ac.INIConfig~=nil and callable(ac.INIConfig.carData)) then note(a,'INFO','sonde ai.ini: lecture indisponible (CSP)',-1); a.aiIniDone=true; return end
 local ok,ini=pcall(ac.INIConfig.carData,car.index,'ai.ini')
 if not ok or ini==nil or not callable(ini.get) then note(a,'INFO',string.format('sonde ai.ini: %s illisible',car.id),i); return end
 note(a,'INFO',string.format('sonde ai.ini: %s LOOKAHEAD BASE %s GAS_BRAKE %s ; PEDALS BRAKE_HINT %s ; TYRES HINT %s',car.id,
  aiIniValue(ini,'LOOKAHEAD','BASE'),aiIniValue(ini,'LOOKAHEAD','GAS_BRAKE_LOOKAHEAD'),aiIniValue(ini,'PEDALS','BRAKE_HINT'),aiIniValue(ini,'TYRES','HINT')),i)
end
function M.apply(a,frame,commands,g,now)
 -- Relecture du 14 décembre : contrôle d'une pose en attente oublié au changement de séance (voiture remise à sa place
 -- par le jeu : jamais prise pour une pose jamais vue).
 if a.poseSession~=frame.session then a.poseSession=frame.session; for i=1,K.maxCars do local s=a.cars[i]; if s then s.poseCheck=nil end end end
 if not a.allowed or frame.online or frame.replay or frame.paused then return end
 a.g=g; a.offsetSign=g.offsetSign; a.frame=frame
 if g.debugLog and not a.aiIniDone then M.aiIniProbe(a,frame) end
 for i=1,frame.count do
  local car=frame.cars[i]; local cmd=commands[i]; local s=a.cars[i]
  if s.owned and car.valid then if car.player then M.handBack(a,s,car,frame,i,now) elseif s.handed then s.handed=nil end end
  -- Erreur de pilotage décidée par le moteur : servie une seule fois, à une IA en piste, qu'elle soit commandée ou non
  -- (rien à rendre : la fonction native agit pendant la durée donnée).
  local mistake=(cmd.mistakeId or 0)~=(s.mistakeServed or 0); s.mistakeServed=cmd.mistakeId or 0
  if mistake and car.valid and car.control and not car.player and not car.pit and not car.offtrack and i~=a.caps.probeIndex then
   if cmd.mistakeKind=='brake' then Caps.call(a.caps,'brakeMistake',car.index,cmd.mistakeTime)
   else Caps.call(a.caps,'tractionMistake',car.index,cmd.mistakeTime,cmd.mistakeSeverity) end
  end
  -- Beta 1.42 : usure ajoutée à un pneu (méplat après un blocage), servie une seule fois à une IA en piste.
  local wear=(cmd.wearId or 0)~=(s.wearServed or 0); s.wearServed=cmd.wearId or 0
  if wear and car.valid and car.control and not car.player and not car.pit and (cmd.wearKm or 0)>0 and car.tyreKm then
   local wheel=math.floor(U.number(cmd.wearWheel,0,3,0))
   Caps.call(a.caps,'tyreKm',car.index,wheel,(car.tyreKm[wheel+1] or 0)+cmd.wearKm)
  end
  weather(a,s,car,cmd,now)
  startTyre(a,s,car,cmd,now)
  pitRequest(a,s,car,cmd,now)
  safety(a,s,car,cmd,now,frame.started)
  startDelay(a,s,car,cmd)
  place(a,s,car,cmd,now)
  -- 2.0.4 : recalage exact sur sa place de la grille (src/grid.lua, M.snap) : une écriture par grille et par voiture.
  local snap=cmd.gridSnap
  if snap and s.snapFor~=snap.id and car.valid and car.control and not car.player then
   s.snapFor=snap.id
   local h=math.sqrt(math.max(0,1-snap.ly*snap.ly))
   local pos,dir=vec3(snap.x,snap.y,snap.z),vec3(snap.lx*h,snap.ly,snap.lz*h)
   if not finite3(pos) or not finite3(dir) then moveRefused(a,s,car,'recalage','valeurs non finies',now)
   elseif dir.x*dir.x+dir.z*dir.z<K.moveFlat*K.moveFlat then moveRefused(a,s,car,'recalage','trajectoire sans direction',now)
   else moveNote(a,car,string.format('deplacement: recalage de %s sur la grille',carLabel(car))); Caps.call(a.caps,'position',car.index,pos,dir) end
  end
  -- 2.0.5 e (relecture) : IA ramenée à son stand dans cette image : l'instantané la croit encore en piste ; aucune commande de
  -- pilotage n'est écrite ensuite (règle D12), elle est rendue à AC dès l'image suivante comme toute voiture des stands.
  local towed=recover(a,s,car,cmd)
  hold(a,s,car,cmd,now)
  -- Départ arrêté (Beta 1.34) : extinction des feux, IA réveillées (aux stands : départ immédiat).
  if cmd.gridWake and car.valid and car.control and not car.player then Caps.call(a.caps,'awake',car.index); if car.pit then Caps.call(a.caps,'startDelay',car.index,0) end end
  -- Affinage 1.63 (Bakou) : IA de la grille protégée du renvoi aux stands d'AC (appel à chaque image, src/grid.lua).
  -- 2.0.6 g (décision du pilote du 23 novembre) : protection jugée sans effet dans la session (src/grid.lua) : plus reposée.
  GridMod.retireGuard=a.caps.noRetire~=nil and a.caps.noRetire.available==true and not GridMod.guardVoid
  if cmd.noRetire and car.valid and car.control and not car.player then Caps.call(a.caps,'noRetire',car.index) end
  -- 2.0.7 (course du pilote du 3 décembre, décision du pilote du 3 décembre) : IA dépannée restée à son emplacement sans
  -- retenue (src/engine.lua, M.towBack) : réveillée, départ immédiat, aucun freinage forcé (comme la voiture de sécurité
  -- libérée, Beta 1.25) ; une fois par commande (le moteur la repose toutes les K.scKickPeriod s, à son emplacement seulement).
  if cmd.formWake and car.valid and car.control and not car.player and not car.pit then cmd.formWake=false; Caps.call(a.caps,'awake',car.index); Caps.call(a.caps,'startDelay',car.index,0); Caps.call(a.caps,'stop',car.index,0) end -- 2.2.0 : calée à l'envol du tour de formation (src/antics.lua, M.formGo)
  if cmd.towWake and car.valid and car.control and not car.player then Caps.call(a.caps,'awake',car.index); Caps.call(a.caps,'startDelay',car.index,0); Caps.call(a.caps,'stop',car.index,0) end
  -- 2.0.8 (décision du pilote du 7 décembre, « Réveil puis pose en piste ») : IA libérée après un drapeau rouge restée
  -- immobile aux stands (src/incidents.lua, M.rescue) : même réveil (le moteur le repose toutes les K.scKickPeriod s).
  if cmd.redWake and car.valid and car.control and not car.player and car.pit then Caps.call(a.caps,'awake',car.index); Caps.call(a.caps,'startDelay',car.index,0); Caps.call(a.caps,'stop',car.index,0) end
  -- 2.0.7-test6 (décision du pilote du 4 décembre) : IA dépannée arrêtée dans la voie des stands hors de son emplacement
  -- (src/engine.lua, M.towBack) : replacée une seule fois à son emplacement, même déplacement que le dépannage.
  if cmd.towReplace and car.valid and car.control and not car.player and car.pit and a.caps.teleport.available then
   moveNote(a,car,string.format('deplacement: %s ramenee a son stand (coincee dans la voie, %.0f km/h avant)',carLabel(car),car.kmh or 0)); Caps.call(a.caps,'teleport',car.index,'PIT')
  end
  flash(a,s,car,cmd,now)
  local limit=math.min(cmd.speedLimit or K.unlimitedSpeed,cmd.yellowLimit or K.unlimitedSpeed,cmd.crawlKmh or K.unlimitedSpeed)
  local wanted=(cmd.throttleLimit or 1)<1 or cmd.weatherManaged or cmd.rulePit or cmd.stopHold or (cmd.crawlKmh or K.unlimitedSpeed)<K.unlimitedSpeed or cmd.pitHold or cmd.scPark or cmd.scSpeed<K.unlimitedSpeed or M.Lineuse.wants(a.lineuse,frame,car,cmd) or s.stop or s.parked or cmd.lineStrict==true or cmd.active and (cmd.levelOwned~=false or cmd.aggressionOwned~=false or cmd.cautionOwned~=false or math.abs(cmd.offset)>=K.offsetEpsilon or (g.useBrakeAssist and (cmd.brake or 0)>0) or limit<K.unlimitedSpeed)
  if not wanted and s.owned and i~=a.caps.probeIndex and i~=a.calibrationIndex then s.reset=true end
  local driven=car.valid and car.control and not car.player and not car.pit and not car.offtrack and cmd.active and wanted and i~=a.caps.probeIndex and not s.reset and not towed
  if s.line and not driven and car.valid then M.Lineuse.drop(a.lineuse,a,s,car,Caps,s.offset) end
  -- 2.2.0 (c.edge, src/incidents.lua) : IA hors piste tenue au bord : décalage écrit aussi dehors (la conduite n'y écrit rien).
  if cmd.edgeOffset and car.offtrack and car.valid and car.control and not car.player and not car.pit and not towed and g.offsetSign~=0 and i~=a.caps.probeIndex and i~=a.calibrationIndex then
   local offset=sideScaled(car,U.clamp(cmd.edgeOffset,-1,1)*g.offsetSign)
   if math.abs(offset-s.offset)>=K.offsetEpsilon or s.offsetStrict~=true then
    claim(a,s,car,now)
    if Caps.call(a.caps,'offset',car.index,offset,true) then s.offset=offset; s.offsetSign=g.offsetSign; s.offsetReset=false; s.offsetStrict=true; a.recoveryDirty=true end
   end
  end
  if driven then
   claim(a,s,car,now)
   if U.finite(cmd.offset) and g.offsetSign~=0 then
    local offset=sideScaled(car,U.clamp(cmd.offset,-1,1)*g.offsetSign)
    -- 2.0.4 : chemin de la grille (src/grid.lua, cmd.gridStrict) : consigne suivie strictement (évitement natif ignoré),
    -- même à zéro ; réécrite quand ce mode change (rendu à l'extinction).
    local strict=offset~=0 and g.overrideAwareness or cmd.gridStrict==true or cmd.lineStrict==true
    -- 2.2.0 : ligne alternative (src/lineuse.lua) : sent, ce qui est écrit ; offset, la position demandée par rapport à la
    -- ligne du circuit, gardée dans s.offset (restitution, reprise et mesures inchangées).
    local sent,lined=offset,false; if a.lineuse.book then sent,lined,offset=M.Lineuse.convert(a.lineuse,a,s,car,cmd,offset,frame,now,Caps) end
    if lined then
     if s.lineSent==nil or math.abs(sent-s.lineSent)>=K.offsetEpsilon or math.abs(offset-s.offset)>=K.offsetEpsilon or s.reset or strict~=(s.offsetStrict or false) then
      if Caps.call(a.caps,'offset',car.index,sent,strict) then
       if U.sign(s.offset)~=U.sign(offset) then a.recoveryDirty=true end
       s.lineSent=sent; s.offset=offset; s.offsetSign=offset~=0 and g.offsetSign or nil; s.reset=false; s.offsetReset=offset==0 and not strict; s.offsetStrict=strict
      end
     end
    elseif math.abs(offset-s.offset)>=K.offsetEpsilon or s.reset or strict~=(s.offsetStrict or false) then
     -- 2.0.6 m (relecture, tour 7, T) : sens latéral de l'écriture gardé (s.offsetSign, voir M.restore).
     if Caps.call(a.caps,'offset',car.index,offset,strict) then
      if U.sign(s.offset)~=U.sign(offset) or offset~=0 and s.offsetSign~=nil and s.offsetSign~=g.offsetSign then a.recoveryDirty=true end
      s.offset=offset; s.offsetSign=offset~=0 and g.offsetSign or nil; s.reset=false; s.offsetReset=offset==0 and not strict; s.offsetStrict=strict
     end
    end
   elseif not U.finite(cmd.offset) then a.rejected=a.rejected+1 end
   -- 2.0.8.1 (anti-glissade, src/slide.lua) : une dérive qui commence (adhérence demandée en hausse) est écrite à l'image
   -- même, sans attendre la cadence K.writePeriod (un tête-à-queue se joue en 0,3 s) ; la redescente suit la cadence.
   -- 2.2.0 : plafond de l'aide après une touchette compris (K.slideHitGrip : 1,4 demandé, 1,2 écrit jusque-là).
   local slide=U.number(cmd.slideGrip,1,math.max(K.slideGrip,K.slideHitGrip),1)
   if now-s.lastWrite>=K.writePeriod or slide>(s.slideSent or 1)+K.gripEpsilon then
    s.slideSent=slide
    if not U.finite(cmd.level) or not U.finite(cmd.aggression) or not U.finite(cmd.caution) then a.rejected=math.min(K.counterMax,a.rejected+1) end
    -- Beta 1.42 : facteur de niveau des modules (tour de sortie, panne) ; 1 = niveau du directeur inchangé.
    local scale=cmd.levelScale or 1
    local level=U.number(scale~=1 and U.finite(cmd.level) and cmd.level*math.max(K.levelScaleMin,scale) or cmd.level,0,a.caps.levelMode=='native' and K.nativeLevelMax or 1,s.level or car.aiLevel)
    local previous=s.level
    field(a,s,'level',car.index,cmd.levelOwned,level,K.levelEpsilon,s.originalLevel,now)
    if s.level~=previous then s.levelAt=now end
    -- 2.0.4 : chemin de la grille (cmd.gridCalm) : agressivité native nulle (aucune tentative de dépassement de l'IA d'AC).
    field(a,s,'aggression',car.index,cmd.aggressionOwned or cmd.gridCalm==true,cmd.gridCalm==true and 0 or U.number(cmd.aggression,0,K.aggrCeil,car.aiAggression),K.aggrEpsilon,s.originalAggression,now)
    field(a,s,'caution',car.index,cmd.cautionOwned or cmd.rollTight==true,cmd.rollTight and K.rollCautionTight or U.number(cmd.caution,K.minCaution,K.maxCaution,K.defaultCaution),K.cautionEpsilon,K.defaultCaution,now)
    local grip=K.gripBase; local gripOwned=false
    if g.useGripBoost and a.caps.levelMode=='grip' then grip=grip*(1+math.max(0,U.number(cmd.level,0,K.nativeLevelMax,1)*100-100)*g.gripPerLevelPct); gripOwned=true end
    -- 2.0.6 (passe 34, essai du pilote du 30 novembre : bonus coché sans effet, le mode automatique restant natif ;
    -- décision « un vrai bonus ») : niveau natif en service et bonus coché : grip en plus, par-dessus le niveau, au
    -- prorata de la part du niveau ÉCRIT (facteur des modules compris, borne K.nativeLevelMax) au-dessus de 100 % ;
    -- seulement quand l'app tient le niveau de cette IA. Bonus décoché : rien ne change. Le mode « bonus de grip » garde
    -- son sens (repli quand le niveau natif est refusé), ligne du dessus.
    if g.useGripBoost and a.caps.levelMode=='native' and cmd.levelOwned~=false then grip=grip*(1+math.max(0,level*100-100)*g.gripPerLevelPct); gripOwned=true end
    if cmd.weatherManaged and (cmd.weatherGrip or 1)>1 then grip=grip*U.number(cmd.weatherGrip,1,K.weatherGripMax,1); gripOwned=true end
    -- 2.1.0 : départ agressif (src/director.lua) : adhérence en plus de la ligne, rendue en douceur.
    if (cmd.launchGrip or 1)~=1 then grip=grip*U.number(cmd.launchGrip,1-K.softGripCut,1+K.launchGripPct,1); gripOwned=true end
    -- 2.1.0 (demande du pilote du 15 décembre) : grip propre à une IA réglée à la main (tableau des pilotes).
    if (cmd.driverGrip or 1)~=1 then grip=grip*U.number(cmd.driverGrip,K.driverGripMin/100,K.driverGripMax/100,1); gripOwned=true end
    -- 2.0.8.1 : anti-glissade par-dessus le reste (bonus du joueur, pluie), le produit borné à K.slideTotalMax fois
    -- l'adhérence de base d'AC (jamais sous la valeur sans anti-glissade).
    if slide>1 then grip=math.max(grip,math.min(grip*slide,K.gripBase*K.slideTotalMax)); gripOwned=true end
    -- 2.1.0 (pilote, 15 décembre : journaux étoffés) : niveau et grip écrits, pour le bilan par pilote (src/racestats.lua).
    cmd.levelOut=cmd.levelOwned~=false and level or nil; cmd.gripOut=gripOwned and a.caps.grip.available and grip or K.gripBase
    if gripOwned and a.caps.grip.available then
     send(a,s,'grip',car.index,grip,K.gripEpsilon)
    elseif s.grip then if Caps.restoreCall(a.caps,'grip',car.index,K.gripBase) then s.grip=nil; a.recoveryDirty=true end end
    s.lastWrite=now
   end
   local brake=g.useBrakeAssist and U.number(cmd.brake,0,cmd.brakeHard and K.topStopMax or K.brakeMax,0) or 0
   -- 2.0.4 : tenue à sa place de la grille (src/grid.lua) : volant droit, frein tenu ; rendu à l'extinction (frein 0,
   -- direction d'origine).
   local straight=g.useBrakeAssist and cmd.gridStraight==true and not car.pit
   if straight then brake=K.brakeMax end
   if a.caps.brake.available and (brake>0 or s.brake>0) then if Caps.call(a.caps,'brake',car.index,brake,straight or nil) then s.brake=brake end end
   local speed=U.number(limit,0,K.unlimitedSpeed,K.unlimitedSpeed)
   if speed<K.unlimitedSpeed then send(a,s,'speed',car.index,speed,K.levelEpsilon)
   elseif s.speed~=nil and Caps.restoreCall(a.caps,'speed',car.index,K.unlimitedSpeed) then s.speed=nil; a.recoveryDirty=true end
   -- Beta 1.42 : limite d'accélérateur (coupure des gaz d'une sanction, air sale, panne) ; 1 = aucune, rendue une fois.
   local throttle=U.number(cmd.throttleLimit,K.throttleMin,1,1)
   -- Relecture : rendu exactement à 1 dès qu'il revient au-dessus de 1 - K.throttleEpsilon (jamais laissé à 0,99).
   if throttle>1-K.throttleEpsilon then throttle=1 end
   if a.caps.throttle.available and (throttle<1 or (s.throttle or 1)<1) and (throttle==1 or math.abs(throttle-(s.throttle or 1))>=K.throttleEpsilon) then
    -- Relecture 1.42 (après correctifs) : pas de sauvegarde du point de reprise à chaque écriture (la reprise rend
    -- l'accélérateur à 1 pour chaque voiture reprise ; la prise en main marque déjà le point de reprise).
    if Caps.call(a.caps,'throttle',car.index,throttle) then s.throttle=throttle<1 and throttle or nil end
   end
   -- 2.1.0 : Overtake Mode des IA (mode MGU-K du tour armé).
   if cmd.ersMode and not cmd.ersRefused or s.ersSent~=nil then ersApply(a,s,car,not cmd.ersRefused and cmd.ersMode or nil,now,cmd.ersTag,cmd) end
   -- 2.1.0 (règles F1 2026) : mode ligne droite simulé (densité de l'air, src/engine.lua), rendu à 1 dès qu'il n'est plus demandé.
   if cmd.airDensity~=s.air then
    if cmd.airDensity then if Caps.call(a.caps,'air',car.index,cmd.airDensity) then if s.air==nil then a.recoveryDirty=true end; s.air=cmd.airDensity end
    elseif Caps.restoreCall(a.caps,'air',car.index,1) then s.air=nil; a.recoveryDirty=true end
   end
   -- L'instantané précède les écritures : seul un niveau écrit lors d'une image précédente est relu,
   -- et seulement s'il dépasse nettement 1 ; un écrêtage se distingue alors de la tolérance de lecture.
   if now>=s.readAt and s.levelAt~=now then s.readAt=now+K.readbackPeriod
    if s.level and s.level>1+K.probeTolerance and car.aiLevel<1+K.probeTolerance and not a.caps.clampProven then
     -- Beta 1.53 : lecture écrêtée prouvée. « Natif si confirmé » repasse au plafond (comme avant) ; le mode automatique
     -- reste natif (CSP accepte l'écriture jusqu'à 2) et ne passe au bonus de grip que s'il est autorisé. Noté une fois
     -- (voiture, valeur écrite, valeur relue) ; la ligne générique du changement de mode n'est pas répétée.
     a.caps.native110=false; a.caps.clampProven=true; a.caps.probeDone=true; Caps.mode(a.caps,g)
     a.caps.reportedMode=a.caps.levelMode; if a.caps.probeRead==nil then a.caps.probeRead=car.aiLevel; a.caps.probeReported=true end
     note(a,'WARN',Caps.demotionText(a.caps,g,car.name~='' and car.name or car.id,s.level,car.aiLevel),car.index+1)
    end
   end
  elseif s.brake>0 and a.caps.brake.available and car.valid and car.control and not car.player then
   -- Frein additionnel relâché dès que la voiture n'est plus commandée (stands, hors piste, fin de manœuvre).
   if Caps.restoreCall(a.caps,'brake',car.index,0) then s.brake=0 end
  end
  -- Beta 1.42 : accélérateur rendu dès que la voiture n'est plus commandée (stands, hors piste, fin de sanction).
  if s.throttle and not driven and car.valid and car.control and not car.player then
   if not (a.caps.throttle and a.caps.throttle.available) then s.throttle=nil
   elseif Caps.restoreCall(a.caps,'throttle',car.index,1) then s.throttle=nil end
  end
  -- 2.1.0 : mode MGU-K d'avant rendu dès que la voiture n'est plus commandée (stands, hors piste).
  if s.ersSent~=nil and not driven and s.id==(car.identity or car.id) and car.valid and car.control and not car.player then ersApply(a,s,car,nil,now) end
  if s.air~=nil and not driven and s.id==(car.identity or car.id) and car.valid and car.control and not car.player and Caps.restoreCall(a.caps,'air',car.index,1) then s.air=nil; a.recoveryDirty=true end
 end
 -- Beta 1.64 : clignotants des IA (src/signals.lua), après toutes les autres commandes de l'image.
 M.Signals.write(a,frame,commands,Caps)
end
function M.register(a,release,session)
 if ac.onRelease and not a.releaseToken then local ok,t=pcall(ac.onRelease,release); if ok then a.releaseToken=t or true end end
 if ac.onSessionStart and not a.sessionToken then local ok,t=pcall(ac.onSessionStart,session); if ok then a.sessionToken=t or true end end
end
function M.unregister(a)
 disposeBeep(a)
 if a.deltaEvent then pcall(function() a.deltaEvent:dispose() end); a.deltaEvent=nil end
 if callable(a.sessionToken) then pcall(a.sessionToken) end
 if callable(a.releaseToken) then pcall(a.releaseToken) end
 a.sessionToken=nil; a.releaseToken=nil
end
function M.nextSession(a,frame)
 if a.blocked or frame.online or frame.replay or frame.paused or frame.count==0 then return end
 M.releaseBlackFlag(a); M.releaseDrs(a,frame); a.flagBlocked=nil
 -- Beta 1.58 : lignes « voiture rendue a AC » de nouveau possibles à chaque session.
 a.laneNoted={}
 -- Beta 1.47 : drapeau écrit pendant ce lancement : restitution redemandée à chaque nouvelle session (CSP a gardé le
 -- rouge, 5, après la relance d'une session à Monza ; plus rien ne le levait).
 if a.flagEver and a.allowed and not frame.online and not frame.replay and Caps.restoreCall(a.caps,'flag',-1,K.flagNone) then
  a.flagOverride=false; a.flagValue=K.flagNone; a.recoveryDirty=true; M.flagReleased(a)
 end
 for i=1,frame.count do
  local s=a.cars[i]; local car=frame.cars[i]
  if s.owned then
   if s.id~=(car.identity or car.id) then clearAux(s); s.owned=false; s.reset=false; s.recovered=false
   else
    -- Une entrée récupérée ne connaît pas la valeur commandée : ses originaux restent ceux sauvegardés.
    if s.level and not s.recovered and math.abs(car.aiLevel-s.level)>K.levelEpsilon then s.originalLevel=car.aiLevel end
    if s.aggression and not s.recovered and math.abs(car.aiAggression-s.aggression)>K.aggrEpsilon then s.originalAggression=car.aiAggression end
    -- Voiture garée (voiture de sécurité, réserve, disqualifiée) : gardée sous l'ordre de garage, que le moteur lève
    -- lui-même ; la restituer la libérerait puis la regarerait à chaque image. Beta 1.52 : de même pour la voiture de
    -- sécurité retenue à son emplacement (attente d'AC).
    s.reset=not s.parked and not s.scHeld; s.tyreVisit=-1
   end
  end
  -- Nouvelle session ou course recommencée : AC replace les voitures sur la grille ; une voiture à garer (voiture de
  -- sécurité, réserve) ou à dépanner est de nouveau ramenée à son stand.
  s.lastWrite=-math.huge; s.readAt=0; s.teleported=false; s.teleportAt=-math.huge; s.redTeleported=false
  -- Beta 1.52 : réparations de nouveau à la première visite de la session (Pits.reset remet le compteur de visites à
  -- 0 : la réparation de la session d'avant la sautait) ; sorties de la voiture de sécurité recomptées (sinon, après
  -- K.scEscapeMax sorties, garée sans pilote dans toutes les sessions suivantes).
  s.signalRefused=0; s.repairVisit=-1; s.scEscapes=nil; s.runFuelVisit=nil; s.startDelayFor=''; s.delayID=nil
 end
 -- Beta 1.52 : numéro de passage, dans la clé du plein de course (une course recommencée garde le même indice).
 a.sessionGen=(a.sessionGen or 0)+1
 a.session=frame.session
end
function M.clipboard(text) if ac.setClipboardText then return pcall(ac.setClipboardText,text) end return false end
-- Affinage 1.62 (coût, AUDIT_FPS cause 7) : ligne de chaque voiture refaite seulement quand l'une de ses valeurs change
-- (avant : jusqu'à 61 string.format à 19 champs au moins chaque seconde) ; texte écrit identique, et l'écriture est sautée
-- quand le texte complet n'a pas changé depuis la dernière écriture réussie.
local function rowFlags(s)
 return (s.level and 1 or 0)+(s.aggression and 2 or 0)+(s.caution and 4 or 0)+(s.grip and 8 or 0)+(s.brake>0 and 16 or 0)
  +(s.speed and 32 or 0)+(s.rainHint~=nil and 64 or 0)+(s.rainHint==true and 128 or 0)+(s.originalRain and 256 or 0)
  +(s.pitRequest and 512 or 0)+(s.stop and 1024 or 0)+(s.parked and 2048 or 0)+(s.scHeld and 4096 or 0)
end
-- 2.2.0 (décision du pilote du 22 décembre 2026) : lignes d'IA alternatives d'un circuit, à chaque image avant M.apply :
-- calcul demandé une fois par circuit dans un fil séparé de CSP, résultat lu, condition de la piste suivie, IA qui doivent
-- garder leur ligne ou revenir à celle du circuit marquées. Réglage éteint, CSP sans ces fonctions, ligne d'origine
-- inutilisable : aucune ligne, tout se passe comme avant.
local function linesOpen(frame,u)
 local folder=ac.getFolder(ac.FolderID.ExtCfgState)..'/'..K.lineFolder
 local source=ac.getFolder(ac.FolderID.ContentTracks)..'/'..frame.track..((frame.layout or '')~='' and '/'..frame.layout or '')..'/ai/fast_lane.ai'
 local hints=source:sub(1,-#'/ai/fast_lane.ai'-1)..'/data/ai_hints.ini'
 lineFrom.source=source; lineFrom.hints=io and type(io.fileExists)=='function' and io.fileExists(hints) and hints or nil
 u.folder=folder; u.state='wait'; u.box={}; local box=u.box
 ac.startBackgroundWorker('src/lines_worker',{source=source,folder=folder,name=frame.trackKey,conditions={'dry','wet','snow'},bins=K.lineBins,now=os.time(),keep=K.lineKeepDays*86400,most=K.lineFileMost},function(err,data) box.done=true; box.text=err and '!'..tostring(err) or data end)
end
function M.linesTick(a,frame,e)
 local u=a.lineuse; local now=e.time; local run=e.run
 if now>=(u.pollAt or -math.huge) or (u.pollAt or 0)-now>K.linePoll then
  u.pollAt=now+K.linePoll
  -- Une autre app donne déjà ses lignes aux IA : la sienne passe avant.
  u.other=(M.loadText(K.ailsLinesKey) or ''):find('active=1',1,true)~=nil
  -- App rechargée ou plantée avec des lignes données : rendues une fois, avant toute autre ; jamais pendant qu'une autre app
  -- donne les siennes (elle les rend elle-même : les effacer ici ôterait les siennes).
  if not u.cleaned and frame.count>0 and a.caps.line.available then
   u.cleaned=true
   if M.loadText(K.linesKey)=='1' then for i=1,u.other and 0 or frame.count do local c=frame.cars[i]; if c.valid and c.control and not c.player and not a.cars[i].line then Caps.restoreCall(a.caps,'line',c.index,nil) end end; M.storeText(K.linesKey,'') end
  end
  -- 2.2.0 (relecture de la nuit du 23 déc.) : champs lus sous protection : une version de CSP qui ne les a pas ne coupe jamais l'app.
  local ok,sim=pcall(ac.getSim); local read,kind,allowed=pcall(function() return sim.weatherType,sim.customAISplinesAllowed end); if not read then kind=nil; allowed=nil; read,kind=pcall(function() return sim.weatherType end); if not read then kind=nil end end
  frame.weatherType=ok and U.number(kind,0,64,-1) or -1; u.permitted=allowed~=false
 end
 local wanted=run.altLines==true and u.permitted~=false and not u.other and not frame.online and not frame.replay and a.caps.line.available
 u.enabled=wanted and u.book~=nil
 if u.key~=frame.trackKey then M.Lineuse.clear(u); u.key=frame.trackKey end
 if wanted and u.state=='off' and (frame.trackKey or '')~='' and (frame.length or 0)>0 then
  if not callable(ac.startBackgroundWorker) or not pcall(linesOpen,frame,u) then u.state='none'; note(a,'INFO','lignes alternatives: calcul impossible avec cette version de CSP') end
 elseif u.state=='wait' and u.box and u.box.done then
  local book,why=M.Lineuse.load(u,u.box.text,u.folder); u.box=nil
  if book then local d=book.lines.dry; note(a,'INFO',string.format('lignes alternatives: pretes (%d virages, ecart max %.1f m a l interieur, %.1f m a l exterieur, %d bords douteux ramenes)',book.corners,d.inside.most,d.outside.most,book.doubt))
  else note(a,'INFO','lignes alternatives: aucune pour ce circuit ('..tostring(why)..')') end
 end
 if not u.book then for i=1,frame.count do e.states[i].lineKind=nil end return end
 if M.Lineuse.track(u,frame,e.weather and e.weather.wet==true,now) then note(a,'INFO','lignes alternatives: piste '..(u.condition=='dry' and 'seche' or u.condition=='wet' and 'mouillee' or 'enneigee')) end
 if now>=(u.sideAt or -math.huge)+K.altSidePeriod or (u.sideAt or 0)>now then u.sideAt=now; M.Lineuse.sides(u,frame,e.commands,now,a.offsetSign) end
 local inc=e.incidents; local off=inc.neutral or inc.red or inc.formation or (inc.standing or 'none')~='none' or inc.relaunch or not frame.started
 for i=1,frame.count do
  local cmd,st=e.commands[i],e.states[i]; st.lineKind=a.cars[i].line and a.cars[i].lineKind or nil; cmd.linesOff=off or st.excluded==true or st.retired==true; cmd.lineHold=st.state=='AVOID' or st.state=='RECOVER'
 end
 -- Usage réel des lignes, au plus une ligne par K.lineNote s et seulement s'il y a eu des changements.
 if u.changes~=u.noted and (now>=(u.noteAt or -math.huge)+K.lineNote or (u.noteAt or 0)>now) then
  u.noteAt=now; u.noted=u.changes; local on=0; for i=1,frame.count do if a.cars[i].line then on=on+1 end end
  note(a,'INFO',string.format('lignes alternatives: %d changement(s), prises: ideale %d, interieure %d, exterieure %d ; %d IA dessus, %d refus',u.changes,u.taken.ideal or 0,u.taken.inside or 0,u.taken.outside or 0,on,u.failures))
 end
 if u.changes>0 and not u.flagged then u.flagged=true; M.storeText(K.linesKey,'1') end
end
function M.checkpoint(a,frame,force)
 if not ac.store or not (a.recoveryDirty or force) or frame.replay then return end
 local cache=a.rowCache; if not cache then cache={}; a.rowCache=cache end
 local rows={tostring(frame.session)..(a.flagOverride and ';F' or '')..((a.drsAny or a.drsRelease) and ';D' or '')}
 for i=1,K.maxCars do
  local s=a.cars[i]
  if s.owned and s.id:match('^[%w_%-]*$') then
   -- Beta 1.52 : deux colonnes ajoutées à la fin (une ligne plus ancienne reste lue) : carburant demandé (litres, -1
   -- sans demande) et voiture de sécurité retenue par l'attente d'AC ; rendus à AC par l'instance suivante.
   local flags=rowFlags(s); local fuel=s.fuelRequested>=0 and math.floor(s.fuelRequested) or -1
   local c=cache[i]
   -- 2.0.6 m (relecture, tour 7, T) : sens latéral d'écriture du décalage en dernière colonne (0 : inconnu).
   local sign=s.offsetSign or 0
   if not c or c.id~=s.id or c.level~=s.originalLevel or c.aggression~=s.originalAggression or c.offset~=s.offset or c.flags~=flags or c.fuel~=fuel or c.sign~=sign
      or c.ers~=s.ersSent or c.ersOrig~=s.ersOrig or c.air~=(s.air~=nil) or c.hint~=(s.coldHint~=nil) or c.base~=s.coldBase then
    if not c then c={}; cache[i]=c end
    c.id=s.id; c.level=s.originalLevel; c.aggression=s.originalAggression; c.offset=s.offset; c.flags=flags; c.fuel=fuel; c.sign=sign
    c.row=string.format('%d,%s,%.9g,%.9g,%.9g,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d',i,s.id,s.originalLevel,s.originalAggression,s.offset,s.level and 1 or 0,s.aggression and 1 or 0,s.caution and 1 or 0,s.grip and 1 or 0,s.brake>0 and 1 or 0,s.speed and 1 or 0,s.rainHint~=nil and 1 or 0,s.rainHint==true and 1 or 0,s.originalRain and 1 or 0,s.pitRequest and 1 or 0,s.stop and 1 or 0,s.parked and 1 or 0,fuel,s.scHeld and 1 or 0,sign)
    c.ers=s.ersSent; c.ersOrig=s.ersOrig; c.air=s.air~=nil; c.hint=s.coldHint~=nil; c.base=s.coldBase
    if c.ers~=nil or c.air or c.hint then
     c.row=c.row..string.format(';X,%d,%d,%d,%.9g',c.ers~=nil and c.ersOrig or -1,c.ers or -1,c.air and 1 or 0,c.hint and c.base or -1)
    end
   end
   rows[#rows+1]=c.row
  end
 end
 local text=table.concat(rows,'\n')
 if text==a.recoveryText then a.recoveryDirty=false; return end
 if M.storeText('humanai:recovery',text) then a.recoveryDirty=false; a.recoveryText=text end
end
function M.recover(a,frame)
 if not ac.load then return end
 local ok,text=pcall(ac.load,'humanai:recovery')
 if not ok or type(text)~='string' or #text>K.storeMaxBytes then return end
 -- Drapeau laissé par une instance précédente : rendu à AC quelle que soit la session.
 local head=text:match('^[^\n]*') or ''
 if head:find(';F',1,true) then a.flagOverride=true end
 -- DRS laissé coupé par une instance précédente : rendu à toutes les voitures.
 if head:find(';D',1,true) then a.drsRelease=true end
 local session=text:match('^(%d+)')
 if tonumber(session)~=frame.session then return end
 for slot,id,level,aggression,offset,lc,ag,ca,gr,br,sp,rh,rv,ro,pr,st,pk,fu,sh,ws,extra in text:gmatch('\n(%d+),([%w_%-]*),([%d.eE+%-]+),([%d.eE+%-]+),([%d.eE+%-]+),([01]),([01]),([01]),([01]),([01]),?([01]?),?([01]?),?([01]?),?([01]?),?([01]?),?([01]?),?([01]?),?(%-?%d*),?([01]?),?(%-?%d?)([^\n]*)') do
  local i=tonumber(slot); local l,aggressionValue,o=tonumber(level),tonumber(aggression),tonumber(offset)
  if i and i>=1 and i<=K.maxCars and U.finite(l) and l>=0 and l<=K.levelReadMax and U.finite(aggressionValue) and aggressionValue>=0 and aggressionValue<=1 and U.finite(o) and math.abs(o)<=1 then
   local s=a.cars[i]; s.owned=true; s.reset=true; s.recovered=true; s.id=id; s.originalLevel=l; s.originalAggression=aggressionValue; s.offset=o
   s.level=lc=='1' and l or nil; s.aggression=ag=='1' and aggressionValue or nil; s.caution=ca=='1' and K.defaultCaution or nil; s.grip=gr=='1' and K.gripBase or nil; s.brake=br=='1' and K.brakeMax or 0
   s.speed=sp=='1' and K.unlimitedSpeed or nil
   s.offsetReset=o==0
   -- 2.0.6 m (relecture, tour 7, T) : sens latéral d'écriture du décalage ; colonne absente (version plus ancienne) ou
   -- autre valeur : inconnu, la restitution prend le sens courant.
   s.offsetSign=o~=0 and (ws=='1' and 1 or ws=='-1' and -1) or nil
   -- Relecture : accélérateur peut-être laissé limité par l'instance d'avant (coupure des gaz) : rendu.
   s.throttle=K.throttleMin
   if rh=='1' then s.rainHint=rv=='1' end; s.originalRain=ro=='1'; s.pitRequest=pr=='1'; s.stop=st=='1'; s.parked=pk=='1'
   -- Beta 1.52 : colonnes absentes (ligne d'une version plus ancienne) : aucune demande de carburant, aucune retenue.
   local liters=tonumber(fu); s.fuelRequested=liters and liters>=0 and liters or -1; s.scHeld=sh=='1'
   if extra~='' and id~='' then
    local old,requested,air,hint=extra:match('^;X,(%-?%d+),(%-?%d+),([01]),([%d%.eE+%-]+)$')
    old,requested,hint=tonumber(old),tonumber(requested),tonumber(hint)
    if old and old>=0 and old<64 and requested and requested>=0 and requested<64 and a.caps.ers.reason~='missing' then
     s.ersOrig=old; s.ersSent=requested; s.ersForce=false
    end
    if air=='1' then s.air=1 end
    if U.finite(hint) and hint>=0.1 and hint<=5 then s.coldBase=hint; s.coldHint=hint; s.coldBaseId=id end
   end
  end
 end
end
-- Pont vers les apps compagnes (Beta 1.46, SpotterEnginer, src/bridge.lua). App lectrice installée : dossier
-- apps/lua/<nom> avec son manifest.ini, lu une fois au lancement ; toute erreur vaut « absente » (pont jamais ouvert).
-- Beta 1.49 : réglages du menu Quick Pitstop d'AC (CSP 0.2.7 et plus) et préréglage choisi (0 = premier) ; nil et la
-- raison sinon. Lecture seule : le préréglage du joueur n'est jamais modifié.
function M.pitSpinners()
 if not ac or not callable(ac.getPitstopSpinners) then return nil,'CSP sans getPitstopSpinners' end
 local ok,out,preset=pcall(function()
  local list=ac.getPitstopSpinners()
  if type(list)~='table' then return nil,0 end
  local result={}
  for k=1,#list do
   local s=list[k]
   if s then
    local values={}
    if type(s.values)=='table' then for j=1,#s.values do values[j]=s.values[j] end end
    result[#result+1]={name=s.name,type=s.type,min=s.min,max=s.max,value=s.value,values=values}
   end
  end
  local index=0
  if callable(ac.getSim) then local sim=ac.getSim(); if sim and tonumber(sim.currentQuickPitPreset) then index=tonumber(sim.currentQuickPitPreset) end end
  return result,index
 end)
 if not ok or type(out)~='table' then return nil,'lecture refusee' end
 return out,preset
end
-- Beta 1.49 : réglages de l'ancienne app (ac.storage de apps/lua/ACAdvancedIA) présents alors que ceux d'AdvancedIA
-- n'existent pas encore (première ouverture après le changement de nom) : rien n'est copié ici (CSP lit et écrit ce
-- fichier lui-même), le pilote est seulement averti de la marche à suivre, jeu fermé.
function M.oldSettings()
 local ok,yes=pcall(function()
  if not ac or not callable(ac.getFolder) or type(ac.FolderID)~='table' or not ac.FolderID.ExtCfgState then return false end
  if not io or not callable(io.fileExists) then return false end
  local root=ac.getFolder(ac.FolderID.ExtCfgState)
  if type(root)~='string' or root=='' then return false end
  local sep=string.char(92); local dir=root..sep..'lua'..sep..'app'..sep
  return io.fileExists(dir..'ACAdvancedIA.ini')==true and io.fileExists(dir..'AdvancedIA.ini')~=true
 end)
 return ok and yes==true
end
function M.companionInstalled(name)
 if type(name)~='string' or not name:match('^[%w_%-]+$') then return false end
 local ok,yes=pcall(function()
  if not ac or not callable(ac.getFolder) or type(ac.FolderID)~='table' or not ac.FolderID.ACAppsLua then return false end
  if not io or not callable(io.fileExists) then return false end
  local root=ac.getFolder(ac.FolderID.ACAppsLua)
  if type(root)~='string' or root=='' then return false end
  return io.fileExists(root..'\\'..name..'\\manifest.ini')==true
 end)
 return ok and yes==true
end
-- Beta 1.60 : version d'une app compagne, lue dans son manifest.ini (section [ABOUT], ligne VERSION=X.Y.Z : trois
-- nombres, sans préfixe). M.manifestVersion : texte du manifeste -> {X,Y,Z} ou nil. M.versionBelow : comparaison
-- nombre par nombre (1.3.10 est au-dessus de 1.3.4). M.companionVersion : une lecture du fichier, au lancement
-- seulement (jamais par image) ; fichier ou ligne illisible : nil.
function M.manifestVersion(text)
 if type(text)~='string' then return nil end
 -- Relecture (N6) : marque d'ordre des octets UTF-8 en tête du fichier tolérée ([ABOUT] est souvent la première ligne).
 if text:sub(1,3)=='\239\187\191' then text=text:sub(4) end
 local about=false
 for line in (text..'\n'):gmatch('([^\r\n]*)\r?\n') do
  local section=line:match('^%s*%[([^%]]+)%]')
  if section then about=section:upper()=='ABOUT'
  elseif about then
   -- 2.0.2 f : un mot devant le numéro est toléré (« VERSION=Beta 2.1.0 » de SpotterEngineer).
   local a,b,c=line:match('^%s*VERSION%s*=%s*%a*%s*(%d+)%.(%d+)%.(%d+)%s*$')
   if a then return {tonumber(a),tonumber(b),tonumber(c)} end
  end
 end
 return nil
end
function M.versionBelow(version,minimum)
 for k=1,3 do if version[k]~=minimum[k] then return version[k]<minimum[k] end end
 return false
end
function M.companionVersion(name)
 if not M.companionInstalled(name) or type(io.load)~='function' then return nil end
 local ok,text=pcall(function() return io.load(ac.getFolder(ac.FolderID.ACAppsLua)..'\\'..name..'\\manifest.ini') end)
 return ok and M.manifestVersion(text) or nil
end
-- Deux structures partagées entre apps Lua (ac.connect), décrites par src/bridge_layout.lua ; la clé de chacune (champ
-- « key ») évite toute collision. Sans ac.connect (autre version de CSP, bancs de mesure) : nil et la raison, rien n'est
-- publié.
local function bridgeItem(f)
 local S=ac.StructItem; local kind=f[2]
 if kind=='bool' then return S.boolean() elseif kind=='int' then return S.int32() elseif kind=='uint' then return S.uint32()
 elseif kind=='float' then return S.float() elseif kind=='double' then return S.double() elseif kind=='string' then return S.string(f[3]) end
 error('pont: type inconnu '..tostring(kind),0)
end
local function bridgeStruct(key,list)
 local t={}
 if key then t.key=ac.StructItem.key(key) end
 for k=1,#list do t[list[k][1]]=bridgeItem(list[k]) end
 return t
end
function M.bridgeOpen(layout)
 if not ac or not callable(ac.connect) or type(ac.StructItem)~='table' or type(layout)~='table' then return nil,'ac.connect absent' end
 local ok,port=pcall(function()
  local hello=ac.connect(bridgeStruct(layout.helloKey,layout.hello))
  local data=bridgeStruct(layout.dataKey,layout.fields)
  data.cars=ac.StructItem.array(ac.StructItem.struct(bridgeStruct(nil,layout.car)),layout.maxCars)
  return {hello=hello,data=ac.connect(data)}
 end)
 if ok and type(port)=='table' and port.hello and port.data then return port end
 return nil,tostring(port):sub(1,160)
end
-- 2.1.0 (contrat Plan.v1 avec SpotterEngineer) : plan des arrêts, structure à part décrite par src/plan_layout.lua
-- (en-tête puis cars[0..maxCars-1]) ; sans ac.connect : nil et la raison.
function M.planOpen(layout)
 if not ac or not callable(ac.connect) or type(ac.StructItem)~='table' or type(layout)~='table' then return nil,'ac.connect absent' end
 local ok,port=pcall(function()
  local data=bridgeStruct(layout.key,layout.fields)
  data.cars=ac.StructItem.array(ac.StructItem.struct(bridgeStruct(nil,layout.car)),layout.maxCars)
  return ac.connect(data)
 end)
 if ok and (type(port)=='table' or type(port)=='cdata') and port~=nil then
  local readable,valid=pcall(function() return port.cars~=nil and port.cars[0]~=nil and port.planVersion~=nil end)
  if readable and valid then return port end
  return nil,'structure plan incompatible'
 end
 return nil,tostring(port):sub(1,160)
end
-- Beta 1.59 (export/import) : fichier des préréglages (src/presetfile.lua) dans Documents\Assetto Corsa\AdvancedIA,
-- repli sur le dossier de l'app dans CSP (cfg\extension\state\lua\app\…) si CSP y refuse l'écriture. Seuls accès aux
-- fichiers de l'export et de l'import ; aucun autre dossier.
local function presetFolder(id)
 if not ac or not callable(ac.getFolder) or not ac.FolderID or not ac.FolderID[id] then return nil end
 local ok,root=pcall(ac.getFolder,ac.FolderID[id])
 return ok and type(root)=='string' and root~='' and root or nil
end
local function presetPlaces()
 local docs=presetFolder('ACDocuments'); local state=presetFolder('ScriptConfig')
 return {{docs and docs..'\\'..K.presetFolder or nil,'docs'},{state,'state'}}
end
local function presetFile(dir) return dir and dir..'\\'..K.presetFileName or nil end
local function presetExists(path)
 if not path or not io or not callable(io.fileExists) then return false end
 local ok,present=pcall(io.fileExists,path)
 return ok and present==true
end
-- Fichier exporté déjà présent dans Documents (l'export demande alors de confirmer son remplacement).
function M.presetFileExported() return presetExists(presetFile(presetPlaces()[1][1])) end
-- Écriture sûre (fichier temporaire, puis remplacement) : 'docs', 'state' (repli) ou nil.
function M.presetFileWrite(text)
 if type(text)~='string' or not io or not callable(io.save) then return nil end
 for _,place in ipairs(presetPlaces()) do
  local dir=place[1]
  if dir then
   if callable(io.createDir) then pcall(io.createDir,dir) end
   local path=presetFile(dir)
   local ok,done=pcall(io.save,path,text,true)
   -- Relecture 2.0.4 : reste <fichier>.bak d'io.replaceFile effacé, comme pour les fichiers des circuits (saveClean).
   if presetExists(path..'.bak') and callable(io.deleteFile) then pcall(io.deleteFile,path..'.bak') end
   if ok and done==true then return place[2] end
  end
 end
 return nil
end
-- Lecture : le fichier de Documents s'il existe, sinon celui du dossier de l'app ; le texte et 'docs' ou 'state'.
function M.presetFileRead()
 if not io or not callable(io.load) then return nil end
 for _,place in ipairs(presetPlaces()) do
  local path=presetFile(place[1])
  if presetExists(path) then
   -- Relecture 1.59 : fichier trop gros refusé avant sa lecture (taille donnée par CSP quand elle existe).
   if callable(io.fileSize) then
    local okSize,size=pcall(io.fileSize,path)
    if okSize and type(size)=='number' and size>K.presetFileMaxBytes then return string.rep(' ',K.presetFileMaxBytes+1),place[2] end
   end
   local ok,text=pcall(io.load,path)
   if ok and type(text)=='string' then return text,place[2] end
  end
 end
 return nil
end
-- Beta 1.61 (étape de base) : fichiers par circuit (src/trackfile.lua ; zones : K.zoneFolder, allure : K.paceFolder),
-- sous Documents\Assetto Corsa\AdvancedIA, repli sur le dossier de l'app dans CSP comme le fichier des préréglages.
-- Seuls accès aux fichiers de ces deux dossiers. folder : l'un des deux noms ; key : clé du circuit (TrackFile.key).
local function trackPath(dir,folder,key)
 if not dir or (folder~=K.zoneFolder and folder~=K.paceFolder and folder~=K.dangerFolder) then return nil end
 if type(key)~='string' or key=='' or #key>K.trackKeyMax or not key:match('^[%w_%-]+$') then return nil end
 return dir..'\\'..folder..'\\'..key..'.ini'
end
-- Lecture : le texte et 'docs' ou 'state' ; nil s'il n'y a pas de fichier ; nil et 'big' au-delà de maxBytes (taille
-- demandée à CSP avant la lecture quand il la donne, puis vérifiée sur le texte).
function M.trackFileRead(folder,key,maxBytes)
 if not io or not callable(io.load) then return nil end
 local limit=maxBytes or K.trackFileMaxBytes
 for _,place in ipairs(presetPlaces()) do
  local path=trackPath(place[1],folder,key)
  if presetExists(path) then
   if callable(io.fileSize) then
    local okSize,size=pcall(io.fileSize,path)
    if okSize and type(size)=='number' and size>limit then return nil,'big' end
   end
   local ok,text=pcall(io.load,path)
   if ok and type(text)=='string' then if #text>limit then return nil,'big' end return text,place[2] end
  end
 end
 return nil
end
-- Finition 1.61 (relecture) : fichier refusé à la lecture (syntaxe, circuit, taille…) mis de côté sous
-- <clé>.refused.ini (puis .refused-2 … .refused-9), jamais effacé ni écrasé par l'écriture suivante : les zones écrites
-- à la main par le pilote restent récupérables. Rend le nom donné, ou nil (rien à mettre de côté, ou impossible).
function M.trackFileSetAside(folder,key)
 if not io or not callable(io.move) then return nil end
 for _,place in ipairs(presetPlaces()) do
  local path=trackPath(place[1],folder,key)
  if path and presetExists(path) then
   local stem=path:sub(1,-5)
   for n=1,9 do
    local target=stem..(n==1 and '.refused' or '.refused-'..n)..'.ini'
    if not presetExists(target) then
     local ok,moved=pcall(io.move,path,target)
     if ok and moved~=false then return key..(n==1 and '.refused' or '.refused-'..n)..'.ini' end
     return nil
    end
   end
   return nil
  end
 end
 return nil
end
-- Écriture sûre (fichier temporaire puis remplacement, reste .bak effacé) : 'docs', 'state' (repli) ou nil.
function M.trackFileWrite(folder,key,text)
 if type(text)~='string' or #text>K.trackFileMaxBytes or not io or not callable(io.save) then return nil end
 for _,place in ipairs(presetPlaces()) do
  local dir=place[1]; local path=trackPath(dir,folder,key)
  if path then
   if callable(io.createDir) then pcall(io.createDir,dir); pcall(io.createDir,dir..'\\'..folder) end
   -- Beta 1.61 (tranche B) : durée de l'écriture en ms rendue en second (os.clock ; 0 si l'horloge manque).
   local clock=type(os)=='table' and callable(os.clock) and os.clock or nil
   local before=clock and clock() or 0
   if saveClean(path,text) then return place[2],clock and (clock()-before)*1000 or 0 end
  end
 end
 return nil
end
-- 2.0.9 (audit des saccades : écriture faite dans l'image, figée quand Windows retient le fichier) : même écriture sûre,
-- faite par CSP sur un autre fil (io.saveAsync) ; done(place,ms) appelé quand elle est finie (place nil : échec, après un
-- essai direct de repli). Une seule écriture à la fois par fichier : la dernière demandée attend la fin de la précédente.
-- Sans io.saveAsync (ancien CSP) : écriture directe, comme avant.
local asyncBusy,asyncNext={},{}
function M.trackFileWriteAsync(folder,key,text,done)
 done=done or function() end
 if type(text)~='string' or #text>K.trackFileMaxBytes or not io then done(nil,0); return end
 local dir=presetPlaces()[1][1]
 local path=dir and trackPath(dir,folder,key)
 if not callable(io.saveAsync) or not path then done(M.trackFileWrite(folder,key,text)); return end
 if asyncBusy[path] then asyncNext[path]={folder,key,text,done}; return end
 asyncBusy[path]=true
 if callable(io.createDir) then pcall(io.createDir,dir); pcall(io.createDir,dir..'\\'..folder) end
 local clock=type(os)=='table' and callable(os.clock) and os.clock or nil
 local before=clock and clock() or 0
 local ok=pcall(io.saveAsync,path,text,function(err)
  asyncBusy[path]=nil
  if err then done(M.trackFileWrite(folder,key,text))
  else
   if callable(io.fileExists) and callable(io.deleteFile) then local okE,present=pcall(io.fileExists,path..'.bak'); if okE and present==true then pcall(io.deleteFile,path..'.bak') end end
   done('docs',clock and (clock()-before)*1000 or 0)
  end
  local nxt=asyncNext[path]; asyncNext[path]=nil
  if nxt then M.trackFileWriteAsync(nxt[1],nxt[2],nxt[3],nxt[4]) end
 end,true)
 if not ok then asyncBusy[path]=nil; done(M.trackFileWrite(folder,key,text)) end
end
-- Beta 2.0.4 (décision du pilote) : applications d’AC masquées (Ctrl+H, réglage du module GUI) : vrai, faux ou nil
-- (illisible : overlay affiché comme avant).
function M.appsHidden()
 if not callable(ac.getUI) then return nil end
 local ok,v=pcall(function() local s=ac.getUI(); return s and s.appsHidden end)
 if ok and type(v)=='boolean' then return v end
 return nil
end
-- Beta 1.64 (overlay par bureau, src/desktops.lua) : bureau d'applications d'AC actuel, valeur brute (0 à 3) ou nil.
-- 2.1.0 (tableau des pilotes, src/ui.lua) : caméra sur une voiture (index de CSP, à partir de 0) ; sans effet si CSP
-- n'a pas la fonction.
-- 2.1.0 : nom de la voiture (affiché dans l'infobulle du tableau des pilotes), nil si illisible.
function M.carName(index)
 if not U.finite(index) or not callable(ac.getCarName) then return nil end
 local ok,name=pcall(ac.getCarName,index,true)
 return ok and type(name)=='string' and name~='' and name or nil
end
function M.focusCar(index) if U.finite(index) and callable(ac.focusCar) then return pcall(ac.focusCar,index) end return false end
-- Relecture 2.1.0 (C) : niveaux de Content Manager de race.ini ([CAR_n] AI_LEVEL en %, n = index de CSP), lus au clic
-- du bouton du tableau des pilotes ; table vide si illisible.
function M.raceLevels(count)
 local out={}
 if not ac.INIConfig or not callable(ac.INIConfig.raceConfig) or not U.finite(count) then return out end
 pcall(function()
  local config=ac.INIConfig.raceConfig()
  for index=1,count-1 do local v=config:get('CAR_'..index,'AI_LEVEL',-1); if U.finite(v) and v>0 then out[index]=v/100 end end
 end)
 return out
end
function M.desktop()
 if not callable(ac.getUI) then return nil end
 local ok,v=pcall(function() local s=ac.getUI(); return s and s.currentDesktop end)
 if ok then return v end
 return nil
end
return M
