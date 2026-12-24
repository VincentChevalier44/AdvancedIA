-- 2.2.0 (décision du pilote du 22 décembre 2026) : choix de la ligne de chaque IA (idéale, intérieure, extérieure ; sec,
-- pluie, neige) et conversion du décalage écrit. Le moteur ne change pas : il décide une position par rapport à la ligne du
-- circuit ; ici, la ligne la plus proche de cette position est donnée à la voiture (physics.setAISpline) et seul le reste est
-- écrit en décalage. s.offset (applicateur) reste la position demandée par rapport à la ligne du circuit : la ligne
-- d'origine peut être rendue à tout moment sans à-coup.
-- Mesuré en jeu le 22 décembre : changement à 150-190 km/h sans perte de vitesse, sans saut de position ni de tour ; l'IA
-- tire sa vitesse de la forme de la ligne. Arrêt au stand sur une ligne alternative : non prouvé, donc jamais.
local C=require('src/config')
local K=C.K
local Lines=require('src/lines')
local Book=require('src/linebook')
local M={}
local abs,max,min=math.abs,math.max,math.min
function M.new() return {book=nil,folder='',condition='dry',wantCondition='dry',wantAt=0,used={},taken={},changes=0,noted=0,failures=0,state='off',why='',cars={}} end
-- Nouveau circuit : plus aucune ligne connue.
function M.clear(u) u.book=nil; u.used={}; u.taken={}; u.changes=0; u.noted=0; u.failures=0; u.state='off'; u.why=''; u.cars={}; u.condition='dry'; u.wantCondition='dry' end
-- Résultat du fil séparé (texte de src/linebook.lua).
function M.load(u,text,folder)
 local book,why=Book.decode(text)
 u.book=book; u.folder=folder; u.state=book and 'ready' or 'none'; u.why=why or ''
 return book,why
end
-- Condition de la piste : neige ou grésil annoncés par le jeu, sinon décision pluie de l'app (src/weather.lua) ; gardée
-- K.lineCondition s avant de changer.
function M.track(u,frame,wet,now)
 local kind=frame.weatherType or -1
 local want=kind>=9 and kind<=14 and 'snow' or wet and 'wet' or 'dry'
 if want~=u.wantCondition then u.wantCondition=want; u.wantAt=now end
 if want~=u.condition and now-u.wantAt>=K.lineCondition then u.condition=want; return true end
 return false
end
local function lineOf(u,kind) local set=u.book and u.book.lines[u.condition]; return set and set[kind] end
M.lineOf=lineOf
-- Position demandée en mètres à droite de la ligne du circuit, depuis le décalage écrit (positif : droite).
local function metres(car,offset)
 local right=(car.rightWidth or 0)/max(0.05,car.rightScale or 1); local left=(car.leftWidth or 0)/max(0.05,car.leftScale or 1)
 return offset>0 and offset*right or offset*left
end
M.metres=metres
-- Ligne la mieux placée pour les K.lineAhead m qui viennent : écart moyen le plus faible à la position demandée ; quitter
-- la ligne en cours coûte K.lineKeep m.
function M.choose(u,current,spline,length,want)
 local best,bestCost=nil,math.huge; local base=u.condition~='dry' and lineOf(u,'ideal') or nil
 for k=1,#Lines.kinds do
  local kind=Lines.kinds[k]; local line=lineOf(u,kind); local cost=0
  if line or kind=='ideal' then
   for j=0,3 do local p=spline+j*K.lineAhead/3/length; local at=line and Lines.at(line.table,p) or 0; cost=cost+abs(want+(base and Lines.at(base.table,p) or 0)-at)*0.25 end
   if kind~=current then cost=cost+K.lineKeep end
   if cost<bestCost then best=kind; bestCost=cost end
  end
 end
 return best or 'ideal'
end
-- Côte à côte (demande du pilote du 22 décembre : deux voitures dans un virage, chacune sa ligne, sans se gêner) : cmd.lineSide
-- = +1 si l'IA est à droite de sa voisine, -1 à gauche, nil sinon ou entre deux voitures. Une voiture du joueur compte comme
-- voisine : l'IA lui laisse la place. Côté gardé K.altSideHold s après la fin du côte à côte (sortie du virage).
-- 2.2.0 (relecture de la nuit du 23 déc.) : écart entre les deux voitures lu sur leurs positions, avec le sens latéral mesuré (sign,
-- g.offsetSign : écart*sign>0, à droite) ; avant, splineLat était pris à l'envers (chaque voiture envoyée vers l'autre) et n'était
-- lu qu'au départ. Sens inconnu : aucun côté.
function M.sides(u,frame,commands,now,sign)
 local length=frame.length or 0; if length<=0 then return end
 sign=sign or 0
 for i=1,frame.count do
  local a=frame.cars[i]; local t=u.cars[i]; if not t then t={side=nil,at=-math.huge}; u.cars[i]=t end
  local right,left=false,false
  if a.valid and a.control and not a.player and not a.pit and a.splineValid~=false then
   for j=1,frame.count do
    local b=frame.cars[j]
    if j~=i and b.valid and not b.pit and b.splineValid~=false then
     local gap=(b.spline-a.spline+0.5)%1-0.5
     if sign~=0 and math.abs(gap)*length<=K.altSideGap then
      local d=((a.x-b.x)*(a.lz or 0)-(a.z-b.z)*(a.lx or 0))*sign
      if d>=K.altSideLat then right=true elseif d<=-K.altSideLat then left=true end
     end
    end
   end
  end
  if right~=left then t.side=right and 1 or -1; t.at=now
  elseif right and left or now-t.at>K.altSideHold or now<t.at then t.side=nil end
  commands[i].lineSide=t.side
 end
end
-- Ligne la plus écartée du côté side sur les K.lineAhead m qui viennent ; nil si aucune n'offre K.altSideMin m.
function M.aside(u,spline,length,side)
 local best,most=nil,K.altSideMin
 for k=1,#Lines.kinds do
  local line=lineOf(u,Lines.kinds[k])
  if line then
   local far=0; for j=0,3 do far=max(far,(Lines.at(line.table,spline+j*K.lineAhead/3/length)-M.base(u,spline+j*K.lineAhead/3/length))*side) end
   if far>most then best=Lines.kinds[k]; most=far end
  end
 end
 return best
end
-- La voiture peut-elle être sur une ligne de l'app ? (hors stands, hors arrêt demandé, en piste, en course normale)
function M.allowed(u,frame,car,cmd)
 return u.book~=nil and u.enabled==true and car.valid and car.control and not car.player and not car.safetyCar and not car.pit and not car.offtrack and not car.finished
  and not frame.replay and not frame.online and (frame.length or 0)>0 and car.splineValid~=false and cmd.active==true and not cmd.rulePit and not cmd.stopHold and not cmd.pitHold and not cmd.scPark
  and cmd.gridStrict~=true and cmd.lineStrict~=true and not car.requestingPit and not cmd.linesOff
end
-- Ligne d'origine rendue ; le décalage demandé est réécrit pour elle dans le même appel (aucun à-coup).
function M.drop(_,a,s,car,Caps,offset)
 if not s.line then return true end
 local ok=Caps.restoreCall(a.caps,'line',car.index,nil)
 if ok or a.caps.line and not a.caps.line.available then
  s.line=nil; s.lineKind=nil; s.lineSent=nil; s.lineGiven=nil; a.recoveryDirty=true
  if offset~=nil then Caps.restoreCall(a.caps,'offset',car.index,offset,s.offsetStrict==true) end
  return true
 end
 return false
end
-- Décalage (positif : droite) d'une position en mètres par rapport à la ligne du circuit : inverse de M.metres.
local function offsetOf(car,m)
 local right=(car.rightWidth or 0)/max(0.05,car.rightScale or 1); local left=(car.leftWidth or 0)/max(0.05,car.leftScale or 1)
 return max(-1,min(1,m/max(0.3,m>0 and right or left)))
end
-- Position tenue (m) : rejoint la position voulue à K.altRate m/s au plus (fin d'un côte à côte en plein virage : jamais un
-- écart d'un coup).
local function ease(s,want,now)
 local was,at=s.linePlace,s.linePlaceAt; local dt=at and now-at or math.huge
 if was and dt>=0 and dt<0.5 then local step=K.altRate*dt; want=was+max(-step,min(step,want-was)) end
 s.linePlace=want; s.linePlaceAt=now
 return want
end
-- Décalage à écrire (positif : droite) pour la position demandée offset ; change la ligne si une autre est mieux placée.
-- Renvoie ce qui est écrit, vrai si une ligne alternative est en cours, et la position tenue en décalage de la ligne du
-- circuit (gardée dans s.offset). cmd.lineHold : manœuvre d'urgence, ligne gardée.
function M.convert(u,a,s,car,cmd,offset,frame,now,Caps)
 local want=metres(car,offset)
 if not M.allowed(u,frame,car,cmd) or not (a.caps.line and a.caps.line.available) then
  if s.line then M.drop(u,a,s,car,Caps,s.offset) end
  if s.linePlace and s.lineLeft then
   local place=ease(s,want,now); if abs(place-want)>0.05 then local held=offsetOf(car,place); return held,false,held end
   s.lineLeft=nil
  end
  s.linePlace=nil
  return offset,false,offset
 end
 local kind=s.lineKind or 'ideal'; local base=M.base(u,car.spline)
 -- Côte à côte : la ligne de son côté, au moins (jamais plus près de la voisine que demandé).
 -- Une esquive (cmd.lineHold) l'emporte toujours sur le côte à côte.
 local beside=cmd.lineSide and cmd.lineHold~=true and M.aside(u,car.spline,frame.length,cmd.lineSide) or nil
 if beside then
  local place=Lines.at(lineOf(u,beside).table,car.spline)-base
  if (place-want)*cmd.lineSide>0 then want=place end
 end
 if cmd.lineHold~=true and now>=(s.lineAt or -math.huge)+K.lineDwell and (car.kmh or 0)>=K.lineMinKmh then
  local best=beside or M.choose(u,kind,car.spline,frame.length,want)
  local line=lineOf(u,best); local file=line and u.folder..'/'..line.file or nil
  if file~=s.line then
   -- Première fois qu'un fichier sert : CSP le charge en arrière-plan ; changement seulement là où les deux lignes se touchent.
   local old=s.lineGiven or lineOf(u,kind); local here=line and Lines.at(line.table,car.spline) or 0; local there=s.line and old and Lines.at(old.table,car.spline) or 0
   if not file or u.used[file] and now-u.used[file]>=K.lineLoad or abs(here-there)<=K.lineTouch then
    local ok
    if file then ok=Caps.call(a.caps,'line',car.index,file) else ok=Caps.restoreCall(a.caps,'line',car.index,nil) end
    if ok then
     if file and not u.used[file] then u.used[file]=now end
     s.line=file; s.lineGiven=file and line or nil; s.lineKind=file and best or nil; s.lineAt=now; s.lineSent=nil; u.changes=u.changes+1; if file then u.taken[best]=(u.taken[best] or 0)+1 end; a.recoveryDirty=true
    else u.failures=u.failures+1; s.lineAt=now end
   end
  end
 end
 -- Table du fichier réellement donné à la voiture : après un changement de piste (sec, pluie), l'ancien fichier sert encore.
 local line=s.line and (s.lineGiven or lineOf(u,s.lineKind)) or nil
 if line then s.lineLeft=true end
 if s.line and not line then M.drop(u,a,s,car,Caps,s.offset) end
 -- Position par rapport à la ligne du circuit, ligne de pluie ou de neige comprise quand la voiture en suit une.
 -- Rampe seulement sur une ligne alternative ou en la quittant : sinon, la conduite de l'app telle quelle.
 if not line and not s.lineLeft then s.linePlace=nil; return offset,false,offset end
 local place=ease(s,want+(line and base or 0),now)
 if not line then
  if abs(place-want)<=0.05 then s.lineLeft=nil; return offset,false,offset end
  local held=offsetOf(car,place); return held,false,held
 end
 local rest=place-Lines.at(line.table,car.spline)
 local side=rest>0 and Lines.at(line.right,car.spline) or Lines.at(line.left,car.spline)
 return max(-1,min(1,rest/max(0.3,side))),true,offsetOf(car,place)
end
-- Voiture à prendre en charge sans autre consigne : ligne de pluie ou de neige à lui donner.
function M.wants(u,frame,car,cmd) return u.book~=nil and u.condition~='dry' and lineOf(u,'ideal')~=nil and M.allowed(u,frame,car,cmd) end
-- Écart de la ligne idéale de la condition en cours, en mètres à droite de la ligne du circuit (0 au sec).
function M.base(u,spline)
 local line=u.book and u.enabled==true and u.condition~='dry' and lineOf(u,'ideal'); return line and Lines.at(line.table,spline) or 0
end
return M
