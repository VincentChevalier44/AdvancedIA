-- 2.2.0 (décision du pilote du 22 décembre 2026) : lignes d'IA alternatives d'un circuit, calculées par l'app seule à partir
-- de la ligne d'origine (ai/fast_lane.ai, jamais modifiée) : trois conditions (dry, wet, snow) et trois lignes (ideal,
-- inside, outside). dry/ideal est la ligne d'origine elle-même : aucun fichier.
-- Calcul pur (aucune fonction de CSP) : sert dans le fil séparé (src/lines_worker.lua) et dans les tests.
-- Règles, tirées des mesures du 22 décembre (bords trop larges à Spa : 46 tête-à-queue en 25 minutes) :
--   * un bord n'est jamais élargi ; un bord qui s'écarte d'un coup est ramené au plus étroit de ses voisins ;
--   * hors des virages, une ligne intérieure ou extérieure est la ligne de sa condition, à quelques centimètres près ;
--   * place insuffisante : écart nul à cet endroit, jamais une ligne qui sort.
-- Format du fichier (version 7) : int32 version, n, temps, échantillons ; n x {x,y,z,longueur : float, id : int32} ;
-- int32 n ; n x 18 float (0 vitesse, 1 gaz, 2 frein, 4 rayon, 5 bord gauche, 6 bord droit, 8 sens, 13-15 direction) ; grille.
local ffi=require('ffi')
local floor,abs,max,min,sqrt,pi=math.floor,math.abs,math.max,math.min,math.sqrt,math.pi
local M={conditions={'dry','wet','snow'},kinds={'ideal','inside','outside'}}
-- Mètres, sauf mention contraire.
M.P={
 version=1, -- à changer quand le calcul change : les anciens fichiers ne sont plus repris
 minPoints=50,maxPoints=200000,
 halfWidth=1.05, -- demi-largeur d'une voiture
 margin={dry=0.45,wet=0.9,snow=1.3}, -- place gardée entre la voiture et le bord
 most={dry=2.6,wet=2.4,snow=2.2}, -- écart le plus grand d'une ligne intérieure ou extérieure
 base={wet=1.3,snow=1.7}, -- ligne idéale de pluie ou de neige : écart de la corde vers l'extérieur
 cornerRadius=260,cornerGap=45,cornerMin=18, -- virage : rayon, trou refermé, longueur la plus courte
 easeIn=120,easeOut=75, -- l'écart s'installe dès le freinage et se referme après la sortie
 slope=0.045, -- écart de côté par mètre parcouru, au plus
 smooth=12, -- demi-fenêtre du lissage des écarts
 curve=8, -- demi-base de la mesure de la courbure
 edgeWindow=16,edgeJump=1.5, -- bord douteux : plus de edgeJump au-dessus du plus étroit à edgeWindow près
 edgeMost=9, -- aucun bord compté au-delà
 radiusLow=0.55,radiusHigh=1.8} -- rayon écrit : part du rayon d'origine
ffi.cdef('typedef struct { float x,y,z,l; int32_t id; } aai_line_point; typedef struct { float v[18]; } aai_line_extra;')
local POINT,EXTRA,HEAD=20,72,16
local function i32(p,at) return ffi.cast('const int32_t*',p+at)[0] end
-- Lecture : nil et la raison si le fichier n'est pas une ligne utilisable.
function M.read(data)
 if type(data)~='string' or #data<HEAD+4 then return nil,'fichier vide' end
 local p=ffi.cast('const uint8_t*',data); local version,n=i32(p,0),i32(p,4)
 if version~=7 then return nil,'version '..tostring(version) end
 if n<M.P.minPoints or n>M.P.maxPoints then return nil,n..' points' end
 local at=HEAD+n*POINT
 if #data<at+4+n*EXTRA or i32(p,at)~=n then return nil,'fichier incomplet' end
 local d={n=n,data=data,at=at,points=ffi.cast('const aai_line_point*',p+HEAD),extras=ffi.cast('const aai_line_extra*',p+at+4)}
 for i=0,n-1 do
  local a,e=d.points[i],d.extras[i].v
  if not (abs(a.x)<1e6 and abs(a.y)<1e6 and abs(a.z)<1e6 and e[5]==e[5] and e[6]==e[6]) then return nil,'valeur abimee au point '..i end
 end
 local last,first=d.points[n-1],d.points[0]
 local gap=sqrt((first.x-last.x)^2+(first.z-last.z)^2)
 d.length=last.l+gap; d.step=d.length/n
 if not (d.length>200) or gap>max(30,8*d.step) then return nil,'circuit ouvert' end
 return d
end
-- Moyenne glissante en boucle sur 2w+1 points.
local function box(t,n,w)
 w=min(w,floor((n-1)/2)); if w<1 then return t end
 local out,sum={},0
 for j=-w,w do sum=sum+t[j%n] end
 for i=0,n-1 do out[i]=sum/(2*w+1); sum=sum+t[(i+w+1)%n]-t[(i-w)%n] end
 return out
end
-- Plus petite valeur en boucle à w points près (file monotone).
local function low(t,n,w)
 w=min(w,floor((n-1)/2)); local out,queue,head,tail={},{},1,0
 for j=-w,n-1+w do
  local v=t[j%n]
  while tail>=head and t[queue[tail]%n]>=v do tail=tail-1 end
  tail=tail+1; queue[tail]=j
  while queue[head]<j-2*w do head=head+1 end
  if j>=w then out[j-w]=t[queue[head]%n] end
 end
 return out
end
M.box=box; M.low=low
-- Courbure signée (positive : virage à droite) d'une suite de points x/z, corde de c points de chaque côté.
local function curvature(x,z,n,c)
 local k={}
 for i=0,n-1 do
  local a,b=(i-c)%n,(i+c)%n
  local ax,az,bx,bz=x[i]-x[a],z[i]-z[a],x[b]-x[i],z[b]-z[i]
  local la,lb,ch=sqrt(ax*ax+az*az),sqrt(bx*bx+bz*bz),sqrt((x[b]-x[a])^2+(z[b]-z[a])^2)
  k[i]=la*lb*ch>1e-9 and 2*(ax*bz-az*bx)/(la*lb*ch) or 0
 end
 return k
end
M.curvature=curvature
-- Géométrie commune aux lignes d'un circuit : bords prudents, courbure, virages.
function M.study(d)
 local P,n,step=M.P,d.n,d.step; local function pts(m) return max(1,floor(m/step+0.5)) end
 local g={n=n,step=step,pts=pts,x={},z={},left={},right={},doubt=0}
 for i=0,n-1 do
  local a,e=d.points[i],d.extras[i].v
  g.x[i]=a.x; g.z[i]=a.z; g.left[i]=min(P.edgeMost,max(0,e[5])); g.right[i]=min(P.edgeMost,max(0,e[6]))
 end
 for _,side in ipairs({'left','right'}) do
  local t=g[side]; local narrow=low(t,n,pts(P.edgeWindow))
  for i=0,n-1 do if t[i]>narrow[i]+P.edgeJump then t[i]=narrow[i]+P.edgeJump; g.doubt=g.doubt+1 end end
 end
 -- Vecteur vers la droite de la ligne, à plat.
 g.rx,g.rz={},{}
 for i=0,n-1 do
  local a,b=(i-2)%n,(i+2)%n; local fx,fz=g.x[b]-g.x[a],g.z[b]-g.z[a]; local l=sqrt(fx*fx+fz*fz)
  if l<1e-6 then fx,fz,l=1,0,1 end
  g.rx[i]=-fz/l; g.rz[i]=fx/l
 end
 g.k=box(curvature(g.x,g.z,n,pts(P.curve)),n,pts(P.curve))
 -- Virages : suites de points assez courbés, du même côté ; trous courts refermés, bouts trop courts oubliés.
 local turn={}
 for i=0,n-1 do turn[i]=abs(g.k[i])>1/P.cornerRadius and (g.k[i]>0 and 1 or -1) or 0 end
 local start=0; while start<n and turn[start]~=0 do start=start+1 end
 g.corners={}
 if start<n then
  local cur
  for j=start,start+n-1 do
   local s=turn[j%n]
   if s~=0 then
    if cur and cur.side==s and j-cur.to<=pts(P.cornerGap) then cur.to=j else cur={from=j,to=j,side=s}; g.corners[#g.corners+1]=cur end
   end
  end
  for i=#g.corners,1,-1 do if g.corners[i].to-g.corners[i].from<pts(P.cornerMin) then table.remove(g.corners,i) end end
 end
 return g
end
-- Part de virage (0 à 1) et côté intérieur (+1 droite) de chaque point : montée douce avant, descente douce après ; entre deux
-- virages opposés rapprochés, le partage se fait au milieu.
local function weights(g)
 local n,before,after=g.n,g.pts(M.P.easeIn),g.pts(M.P.easeOut); local w,side,best={},{},{}
 for i=0,n-1 do w[i]=0; side[i]=0; best[i]=math.huge end
 for _,c in ipairs(g.corners) do
  for j=c.from-before,c.to+after do
   -- far : part du chemin (0 dans le virage, 1 au bout de l'entrée ou de la sortie).
   local i=j%n; local far=j<c.from and (c.from-j)/before or j>c.to and (j-c.to)/after or 0
   if far<best[i] then best[i]=far; side[i]=c.side; w[i]=0.5+0.5*math.cos(pi*far) end
  end
 end
 return w,side
end
M.weights=weights
-- Écart (mètres, + à droite) d'une ligne par rapport à l'origine : base de la condition, puis intérieur ou extérieur.
function M.shift(g,condition,kind)
 local P,n=M.P,g.n; local w,side=weights(g); local keep=P.halfWidth+P.margin[condition]
 local function finish(raw)
  -- Pente limitée (deux passages dans chaque sens, la boucle comprise), puis le plus prudent des voisins, puis lissé : l'écart
  -- final ne dépasse jamais la place.
  local s,step=g.pts(P.smooth),P.slope*g.step; local up,down={},{}
  for i=0,n-1 do up[i]=max(0,raw[i]); down[i]=max(0,-raw[i]) end
  for _,t in ipairs({up,down}) do
   for j=1,2*n do local i=j%n; t[i]=min(t[i],t[(i-1)%n]+step) end
   for j=2*n,1,-1 do local i=j%n; t[i]=min(t[i],t[(i+1)%n]+step) end
  end
  up=box(low(up,n,s),n,s); down=box(low(down,n,s),n,s)
  local out={}; for i=0,n-1 do out[i]=up[i]-down[i] end
  return out
 end
 -- Place restante à droite et à gauche de la voiture, pour un écart de base donné.
 local function room(i,at,dir) return dir>0 and g.right[i]-at-keep or g.left[i]+at-keep end
 local base={}; local amount=P.base[condition] or 0
 for i=0,n-1 do base[i]=0 end
 if amount>0 then
  local raw={}
  for i=0,n-1 do raw[i]=side[i]==0 and 0 or -side[i]*w[i]*min(amount,max(0,room(i,0,-side[i]))) end
  base=finish(raw)
 end
 if kind=='ideal' then return base end
 local raw={}; local sign=kind=='inside' and 1 or -1
 for i=0,n-1 do
  local dir=side[i]*sign
  raw[i]=dir==0 and 0 or dir*w[i]*min(P.most[condition],max(0,room(i,base[i],dir)))
 end
 local extra=finish(raw)
 for i=0,n-1 do extra[i]=extra[i]+base[i] end
 return extra
end
-- Fichier complet d'une ligne décalée de shift : points, longueurs, directions, bords et rayon refaits ; vitesse, gaz, frein et
-- grille d'origine gardés. Renvoie les octets et un bilan.
function M.write(d,g,shift)
 local P,n=M.P,g.n; local out=ffi.new('uint8_t[?]',#d.data); ffi.copy(out,d.data,#d.data)
 local points,extras=ffi.cast('aai_line_point*',out+HEAD),ffi.cast('aai_line_extra*',out+d.at+4)
 local x,z={},{}; local report={most=0,mean=0,edge=math.huge}
 for i=0,n-1 do
  local s=shift[i]; x[i]=g.x[i]+g.rx[i]*s; z[i]=g.z[i]+g.rz[i]*s
  report.most=max(report.most,abs(s)); report.mean=report.mean+abs(s)/n
 end
 local k=box(curvature(x,z,n,g.pts(P.curve)),n,g.pts(P.curve)); local length=0; report.left,report.right={},{}
 for i=0,n-1 do
  local e,s=extras[i].v,shift[i]; points[i].x=x[i]; points[i].z=z[i]
  if i>0 then length=length+sqrt((x[i]-x[i-1])^2+(points[i].y-points[i-1].y)^2+(z[i]-z[i-1])^2) end
  points[i].l=length
  report.left[i]=max(0.1,min(e[5],g.left[i])+s); report.right[i]=max(0.1,min(e[6],g.right[i])-s)
  if abs(s)<=0.01 then report.left[i]=max(0.1,e[5]); report.right[i]=max(0.1,e[6]) else
   -- Bords : jamais plus larges que ceux, prudents, de l'étude.
   e[5]=report.left[i]; e[6]=report.right[i]
   report.edge=min(report.edge,s>0 and e[6] or e[5])
   local was,now=max(abs(g.k[i]),1/2000),max(abs(k[i]),1/2000)
   e[4]=e[4]*max(P.radiusLow,min(P.radiusHigh,was/now))
   local a,b=(i-1)%n,(i+1)%n; local fx,fz=x[b]-x[a],z[b]-z[a]; local l=sqrt(fx*fx+fz*fz)
   local flat=sqrt(e[13]*e[13]+e[15]*e[15])
   -- Direction refaite seulement si le fichier l'a dans le même sens (certains fichiers la laissent à zéro).
   if l>1e-6 and flat>0.1 then local sense=e[13]*fx+e[15]*fz<0 and -1 or 1; e[13]=sense*fx/l*flat; e[15]=sense*fz/l*flat end
  end
 end
 return ffi.string(out,#d.data),report
end
-- Table compacte de l'écart (centimètres, bins cases égales sur le tour) : lue par l'app pour ne corriger que le reste.
-- at (2.2.0, relecture de la nuit du 23 déc.) : distance de chaque point sur le tour (0 à 1). Les points du fichier ne sont pas
-- espacés régulièrement, et la position lue en jeu suit la distance : rangée par numéro de point, la table était décalée de 10 à
-- 100 m selon le circuit (jusqu'à 2 m d'erreur de côté). Sans at : points réguliers.
function M.table(shift,n,bins,at)
 local out={}
 if not at then for b=1,bins do out[b]=floor(shift[floor((b-0.5)*n/bins)%n]*100+0.5) end return out end
 local i=0
 for b=1,bins do
  local p=(b-0.5)/bins; while i<n-1 and at(i+1)<=p do i=i+1 end
  local from,to=at(i),i<n-1 and at(i+1) or 1+at(0); local f=to>from and max(0,min(1,(p-from)/(to-from))) or 0
  if p<at(0) then i=0; f=0 end
  out[b]=floor((shift[i]*(1-f)+shift[(i+1)%n]*f)*100+0.5)
 end
 return out
end
-- Écart en mètres à une position du tour (0 à 1), entre deux cases.
function M.at(t,spline)
 local n=#t; local p=(spline%1)*n-0.5; local a=floor(p); local f=p-a
 return (t[a%n+1]*(1-f)+t[(a+1)%n+1]*f)/100
end
-- Toutes les lignes demandées d'un circuit. pause() : appelée entre deux lignes (fil séparé).
-- take(line) : reçoit chaque ligne finie (écriture du fichier) : jamais plus d'un fichier en mémoire.
function M.build(data,conditions,bins,pause,take)
 local d,why=M.read(data); if not d then return nil,why end
 local g=M.study(d); if #g.corners==0 then return nil,'aucun virage reconnu' end
 local out={n=d.n,length=d.length,corners=#g.corners,doubt=g.doubt,lines={}}
 local function at(i) return d.points[i].l/d.length end
 for _,condition in ipairs(conditions) do for _,kind in ipairs(M.kinds) do
  if condition~='dry' or kind~='ideal' then
   local shift=M.shift(g,condition,kind); local bytes,report=M.write(d,g,shift)
   out.lines[#out.lines+1]={condition=condition,kind=kind,bytes=bytes,table=M.table(shift,d.n,bins,at),left=M.table(report.left,d.n,bins,at),right=M.table(report.right,d.n,bins,at),most=report.most,mean=report.mean,edge=report.edge}
   if take and not take(out.lines[#out.lines]) then return nil,'ecriture refusee' end
   if pause then pause() end
  end
 end end
 return out
end
return M
