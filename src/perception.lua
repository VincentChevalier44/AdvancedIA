local U=require('src/util')
local K=require('src/config').K
local abs,min,max=math.abs,math.min,math.max
local M={}
function M.new()
 local p={rows={},order={},rank={},count=0,stamp=nil}
 for i=1,K.maxCars do
  local r={neighbors={},count=0,front=0,back=0,left=false,right=false,nearest=math.huge,free=true}
  for j=1,K.maxCars do r.neighbors[j]={index=0,long=0,lat=0,gap=0,sa=0,ttc=math.huge,same=false,alongside=false} end
  p.rows[i]=r; p.order[i]=i; p.rank[i]=i
 end
 return p
end
-- Vehicles on different decks of a bridge are not adjacent, even when X/Z
-- overlap. Allow grade plus suspension movement. With no Y data, stay in 2D.
local function sameDeck(a,b,d2)
 if a.y==nil or b.y==nil then return true end
 local height=abs(a.y-b.y)-3.5
 return height<=0 or height*height<=d2*0.09
end

function M.relative(a,b,length,out)
 local dx,dz=b.x-a.x,b.z-a.z
 local long=dx*a.lx+dz*a.lz
 local lat=dx*(-a.lz)+dz*a.lx
 local gap=abs(long)-(a.length+b.length)*0.5
 local same=a.lx*b.lx+a.lz*b.lz>K.sameDirection; local coherent=true
 local range=length>0 and K.neighborRange or K.fallbackRange
 local d2=dx*dx+dz*dz
 if d2>range*range then same=false elseif not sameDeck(a,b,d2) then same=false; coherent=false end
 if length>0 and a.splineValid and b.splineValid then
  local ds=U.spline(b.spline-a.spline)*length
  if abs(ds-long)>max(K.coherenceFloor,K.coherenceRatio*abs(ds)) then same=false; coherent=false end
 end
 local closing=long>=0 and a.speed-b.speed or b.speed-a.speed
 out.long=long; out.lat=lat; out.gap=gap; out.sa=closing*3.6
 out.ttc=closing>K.ttcEpsilon and max(0,gap)/closing or math.huge
 out.same=same; out.coherent=coherent; out.index=b.slot
 out.alongside=abs(long)<=(a.length+b.length)*0.5+K.alongsideBuffer
 return out
end
-- L'occupation est recalculée chaque image, même entre deux perceptions à 10 Hz.
-- Compute a bound per field once per frame. A distant car can leave both
-- occupancy and the exact nearest distance unchanged. Lateral overlap checks
-- still include stopped, off-track and opposite-direction traffic.
function M.index(self,cars,count)
 if count<20 then self.indexed=false; return end
 local long,slow,fast=0,math.huge,-math.huge
 for i=1,count do
  local a=cars[i]
  if a.valid and not a.pit then
   slow=min(slow,a.speed); fast=max(fast,a.speed); long=max(long,a.length)
  end
 end
 self.size,self.long,self.slow,self.fast=count,long,slow,fast
 self.indexed=long>0
end
function M.occupancy(cars,count,i,g,r,index)
 local a=cars[i]
 r.left=false; r.right=false
 local nearest2=math.huge
 local margin,gain,inner,outer=g.occMargin,g.occSpeedGain,g.occLatMin,g.occLatMax
 local ax,az,speed,length=a.x,a.z,a.speed,a.length
 -- Beta 1.35 : une voiture compte seulement si |long| <= portée et |lat| <= occLatMax (ou le recouvrement), donc à moins
 -- de racine(portée maximale² + occLatMax²) : au-delà, sautée sans projection (même résultat, bien moins de calcul).
 local bound=math.huge
 if index and index.indexed and index.size==count then
  local reach=(length+index.long)*0.5+margin+gain*max(abs(speed-index.slow),abs(speed-index.fast))
  bound=reach*reach+outer*outer
 end
 for j=1,count do
  local b=cars[j]
  -- Une voiture hors piste juste à côté (elle rejoint) compte aussi : jamais de mouvement vers elle.
  if i~=j and b.valid and not b.pit then
   local dx,dz=b.x-ax,b.z-az; local d2=dx*dx+dz*dz
   if (d2<nearest2 or d2<=bound) and sameDeck(a,b,d2) then
    nearest2=min(nearest2,d2)
    if d2<=bound then
     local half=(length+b.length)*0.5
     local far=half+margin+gain*abs(speed-b.speed)
     if d2<=far*far+outer*outer then
      local long=dx*a.lx+dz*a.lz
      local closing=max(0,long>0 and speed-b.speed or b.speed-speed)
      if abs(long)<=half+margin+gain*closing then
       local lat=-dx*a.lz+dz*a.lx
       if abs(lat)<inner and abs(long)<=half+K.overlapMargin then r.left=true; r.right=true
       elseif lat>=inner and lat<=outer then r.left=true
       elseif lat<=-inner and lat>=-outer then r.right=true end
      end
     end
    end
   end
  end
 end
 r.nearest=math.sqrt(nearest2)
end
function M.prepare(self,cars,count,stamp)
 if stamp~=nil and self.stamp==stamp and self.count==count then return end
 self.stamp=stamp
 if self.count~=count then for j=1,count do self.order[j]=j end; self.count=count end
 -- Le tri précédent reste presque ordonné ; départage déterministe par indice.
 for j=2,count do
  local value=self.order[j]; local v=cars[value].spline; local n=j-1
  while n>0 and (cars[self.order[n]].spline>v or cars[self.order[n]].spline==v and self.order[n]>value) do self.order[n+1]=self.order[n]; n=n-1 end
  self.order[n+1]=value
 end
 -- 2.0.5 d (relecture) : rang parmi les seules voitures qui peuvent être voisines (valides, en piste, ou de la voie des
 -- stands près de la jonction) : les voitures garées dans leurs stands n'usent plus les places de voisins de la ligne
 -- droite des stands (huit voitures garées : la voiture 60 m devant sur la trajectoire n'était plus vue du tout). Une
 -- voiture sans rang prend celui de la voiture classée juste avant elle.
 local r=0
 for j=1,count do local k=self.order[j]; local c=cars[k]; if c.valid and (not c.pit or c.merging) and not c.offtrack then r=r+1 end; self.rank[k]=r end
 self.ranked=r
end
function M.refresh(self,cars,count,i,length,stamp)
 local a=cars[i]; local row=self.rows[i]
 row.count=0; row.front=0; row.back=0; row.free=true
 M.prepare(self,cars,count,stamp)
 local at=self.rank[i]
 -- Même sélection circulaire de huit voisins de chaque côté, sans boucle imbriquée.
 for j=1,count do
  local b=cars[j]
  local distance=abs(self.rank[j]-at)
  local selected=b.player or distance<=K.neighbors or distance>=(self.ranked or count)-K.neighbors
  -- Beta 1.41 : une voiture de la voie des stands près de la jonction (a.merging, moteur) est vue comme en piste (radar
  -- avant, obstacle, dépassement) ; jamais dans l'occupation latérale (les voies des stands longent souvent la piste).
  if j~=i and selected and b.valid and (not b.pit or b.merging) and not b.offtrack then
   local rel=row.neighbors[row.count+1]; M.relative(a,b,length,rel)
   if rel.same then
    row.count=row.count+1
    if rel.long>=0 and abs(rel.lat)<=K.latPass and (row.front==0 or rel.gap<row.neighbors[row.front].gap) then row.front=row.count end
    if rel.long<0 and abs(rel.lat)<=K.latYield and (row.back==0 or rel.gap<row.neighbors[row.back].gap) then row.back=row.count end
    if rel.long>0 and rel.gap<K.freeRange then row.free=false end
   end
  end
 end
end
-- 2.0.7 (courses du pilote du 3 décembre, décision du pilote du 3 décembre) : avancement de chaque voiture le long de la
-- piste (m, continu d'un tour à l'autre) et sa vitesse, gardés K.tgSlots échantillons d'une image toutes les K.tgSample s ; remis à
-- zéro sur un saut de position (dépannage) ou une voiture sans position sur la piste. Appelé une fois par image, en course
-- seulement (src/engine.lua, drive).
function M.track(self,cars,count,now,length)
 local hist=self.hist; if not hist then hist={}; self.hist=hist end
 for j=1,count do
  local b=cars[j]; local h=hist[j]
  if not h then h={t={},p={},v={},head=0,n=0,prog=0,last=nil,at=-math.huge}; hist[j]=h end
  if not (b.valid and b.splineValid and length>0) or b.teleport then h.n=0; h.last=nil
  else
   local d=h.last and U.spline(b.spline-h.last)*length
   if not d or abs(d)>K.tgJump then h.n=0; h.prog=0 else h.prog=h.prog+d end
   h.last=b.spline
   if h.n==0 or now-h.at>=K.tgSample then h.head=h.head%K.tgSlots+1; h.t[h.head]=now; h.p[h.head]=h.prog; h.v[h.head]=b.speed or 0; h.at=now; h.n=min(h.n+1,K.tgSlots) end
  end
 end
end
-- Écart en temps vrai : temps écoulé depuis le passage de la voiture j à ds m derrière sa position actuelle (l'endroit où
-- se trouve la voiture qui la suit), et sa vitesse à ce passage (m/s) ; nil : inconnu (historique trop court ou remis à
-- zéro). Insensible au freinage : deux voitures qui suivent la même allure à T s d'intervalle restent à T s, même quand
-- l'écart en mètres fond ; l'écart en temps varie de 1 - (vitesse de la suiveuse / vitesse de j à ce passage) par seconde.
function M.timeGap(self,j,ds,now)
 local h=self.hist and self.hist[j]
 if not h or h.n==0 or not ds or ds<0 then return nil end
 local x=h.prog-ds; local newerT,newerP,newerV=now,h.prog,h.v[h.head]; local k=h.head
 for _=1,h.n do
  local t,p,v=h.t[k],h.p[k],h.v[k]
  if p<=x then local f=newerP>p and (x-p)/(newerP-p) or 1; return now-(t+(newerT-t)*f),v+(newerV-v)*f end
  newerT,newerP,newerV=t,p,v; k=k>1 and k-1 or K.tgSlots
 end
 return nil
end
function M.rebaseTrack(self,amount)
 if not self.hist then return end
 for _,h in pairs(self.hist) do for k=1,K.tgSlots do if h.t[k] then h.t[k]=h.t[k]-amount end end; h.at=h.at-amount end
end
function M.find(row,slot)
 for j=1,row.count do if row.neighbors[j].index==slot then return row.neighbors[j] end end
 return nil
end
-- Beta 1.59 : leadSpeed (m/s, facultatif) : une voiture du couloir nettement devant (au-delà de la longueur de l'IA) et au
-- moins aussi rapide ne le ferme pas (elle passe la même cible et s'éloigne : file derrière le joueur rangé).
function M.corridor(cars,count,i,side,distance,ignore,latMax,leadSpeed)
 local a=cars[i]
 for j=1,count do
  local b=cars[j]
  if j~=i and j~=ignore and b.valid and not b.pit then
   local dx,dz=b.x-a.x,b.z-a.z; local long=dx*a.lx+dz*a.lz; local lat=-dx*a.lz+dz*a.lx
   local same=a.lx*b.lx+a.lz*b.lz>K.sameDirection
   if same and sameDeck(a,b,dx*dx+dz*dz) and long>=-b.length and long<=distance and -lat*side>=K.nearLine and abs(lat)<=(latMax or K.occLatMax)
    and not (leadSpeed and long>a.length+b.length and b.speed>=leadSpeed) then return false end
  end
 end
 return true
end
return M
