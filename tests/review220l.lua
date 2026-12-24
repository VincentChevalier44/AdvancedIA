-- 2.2.0 : lignes d'IA alternatives (décision du pilote du 22 décembre 2026) : calcul pur, src/lines.lua.
local ffi=require('ffi')
local Lines=require('src/lines')
local P=Lines.P
local tests={}
-- Circuit d'essai : ligne droite 600 m, virage à droite (rayon 60), 300 m, virage à gauche (rayon 90), retour ; points tous
-- les 1,5 m, piste de 11 m, la ligne d'origine à 4 m du bord gauche et 7 m du bord droit sauf aux cordes (1,3 m du bord
-- intérieur, progressif). grid : octets de fin de fichier, à garder tels quels.
local function circuit(change)
 local x,z,h,step={},{},0,1.5; local px,pz=0,0; local seg={{600,0},{math.pi*60,60},{300,0},{math.pi*0.5*90,-90},{200,0},{math.pi*60*1.5,60}}
 local kind={}
 for _,s in ipairs(seg) do local n=math.floor(s[1]/step+0.5); for _=1,n do
  x[#x+1]=px; z[#z+1]=pz; kind[#kind+1]=s[2]; if s[2]~=0 then h=h+step/s[2] end; px=px+math.cos(h)*step; pz=pz+math.sin(h)*step end end
 -- Fermeture : ligne droite jusqu'au départ.
 local dx,dz=x[1]-px,z[1]-pz; local l=math.sqrt(dx*dx+dz*dz); local n=math.max(1,math.floor(l/step+0.5)); for k=0,n-1 do x[#x+1]=px+dx*k/n; z[#z+1]=pz+dz*k/n; kind[#kind+1]=0 end
 n=#x; local grid='GRILLE'; local size=16+20*n+4+72*n+#grid
 local b=ffi.new('uint8_t[?]',size); local head=ffi.cast('int32_t*',b); head[0]=7; head[1]=n
 local pts=ffi.cast('aai_line_point*',b+16); ffi.cast('int32_t*',b+16+20*n)[0]=n; local ex=ffi.cast('aai_line_extra*',b+20+20*n)
 for i=0,n-1 do
  pts[i].x=x[i+1]; pts[i].z=z[i+1]; pts[i].y=0; pts[i].l=i*step; pts[i].id=i
  local e=ex[i].v; local near=0; for j=-20,20 do if kind[(i+j)%n+1]~=0 then near=near+1 end end; near=near/41
  local side=0; for j=-20,20 do local q=kind[(i+j)%n+1]; if q~=0 then side=q>0 and 1 or -1 end end
  local left,right=4,7; if side>0 then right=7-5.7*near; left=11-right elseif side<0 then left=4-2.7*near; right=11-left end
  e[0]=40; e[4]=kind[i+1]~=0 and math.abs(kind[i+1]) or 5000; e[5]=left; e[6]=right
 end
 if change then change(pts,ex,n) end
 ffi.copy(b+20+20*n+72*n,grid,#grid)
 return ffi.string(b,size),n
end
tests.LOCK_LINES_STAY_ON_TRACK_220L=function()
 local data,n=circuit(); local d=assert(Lines.read(data)); local g=Lines.study(d)
 assert(#g.corners>=3,'corners found: '..#g.corners)
 for _,condition in ipairs(Lines.conditions) do for _,kind in ipairs(Lines.kinds) do
  local s=Lines.shift(g,condition,kind); local keep=P.halfWidth+P.margin[condition]; local seen=0
  for i=0,n-1 do
   local slack=1e-6
   assert(s[i]<=slack or g.right[i]-s[i]>=keep-slack,condition..'/'..kind..': car too close to the right edge at '..i)
   assert(s[i]>=-slack or g.left[i]+s[i]>=keep-slack,condition..'/'..kind..': car too close to the left edge at '..i)
   assert(math.abs(s[(i+1)%n]-s[i])<0.09*d.step+1e-6,condition..'/'..kind..': sideways step at '..i..' '..math.abs(s[(i+1)%n]-s[i]))
   seen=math.max(seen,math.abs(s[i]))
  end
  assert(condition=='dry' and kind=='ideal' and seen==0 or not (condition=='dry' and kind=='ideal') and seen>0.8,condition..'/'..kind..': largest gap '..seen)
 end end
 -- Loin de tout virage : la ligne d'origine (milieu de la ligne droite de 600 m).
 for _,condition in ipairs(Lines.conditions) do for _,kind in ipairs(Lines.kinds) do local s=Lines.shift(g,condition,kind); assert(math.abs(s[math.floor(300/1.5)])<0.02,'straight: same line, '..condition..'/'..kind) end end
end
tests.LOCK_LINES_INSIDE_OUTSIDE_220L=function()
 local data=circuit(); local d=assert(Lines.read(data)); local g=Lines.study(d)
 local base={ideal=Lines.shift(g,'dry','ideal'),inside=Lines.shift(g,'dry','inside'),outside=Lines.shift(g,'dry','outside')}
 for _,c in ipairs(g.corners) do if c.to-c.from>g.pts(60) then -- vrais virages (la fermeture du circuit d'essai fait un angle)
  -- À l'approche, l'intérieure est du côté de la corde ; à la corde, l'extérieure laisse la place d'une voiture.
  local far,apex=0,0
  for j=c.from-g.pts(P.easeIn),c.to+g.pts(P.easeOut) do local i=j%g.n; far=math.max(far,base.inside[i]*c.side); apex=math.max(apex,-base.outside[i]*c.side); if j>=c.from and j<=c.to then assert(base.inside[i]*c.side>=-1e-6 and base.outside[i]*c.side<=1e-6,'never on the wrong side in the corner') end end
  assert(far>0.5,'inside line goes inside: '..far); assert(apex>2.2,'outside line leaves room at the apex: '..apex)
 end end
 -- Pluie et neige : la ligne idéale s'écarte de la corde ; l'intérieure et l'extérieure l'encadrent.
 for _,condition in ipairs({'wet','snow'}) do
  local ideal,inside,outside=Lines.shift(g,condition,'ideal'),Lines.shift(g,condition,'inside'),Lines.shift(g,condition,'outside')
  local c=g.corners[1]; local m=math.floor((c.from+c.to)/2)%g.n
  assert(-ideal[m]*c.side>0.8,condition..': away from the kerb '..ideal[m]); assert(inside[m]*c.side>=ideal[m]*c.side-1e-6 and outside[m]*c.side<=ideal[m]*c.side+1e-6,condition..': in order')
 end
end
tests.LOCK_LINES_DOUBTFUL_EDGES_220L=function()
 -- Le cas mesuré à Spa : bord annoncé à 14 m là où la piste s'arrête à 3 m. Jamais utilisé, jamais recopié.
 local data,n=circuit(); local d=assert(Lines.read(data)); local g=Lines.study(d); local at=math.floor((g.corners[1].from+g.corners[1].to)/2)%n; local clean=Lines.shift(g,'dry','outside')
 local bad=circuit(function(_,ex) for j=-3,3 do ex[(at+j)%n].v[5]=14 end end); local e=assert(Lines.read(bad)); local h=Lines.study(e)
 assert(h.doubt>=7 and h.left[at]<=g.left[at]+P.edgeJump+0.01,'sudden wide edge brought back: '..h.left[at])
 local s=Lines.shift(h,'dry','outside'); assert(math.abs(s[at]-clean[at])<0.05,'line unchanged by a false edge: '..s[at]..' '..clean[at])
 local bytes=Lines.write(e,h,s); local w=assert(Lines.read(bytes)); for j=-3,3 do assert(w.extras[(at+j)%n].v[5]<=g.left[at]+P.edgeJump+0.05,'false edge never copied') end
end
tests.LOCK_LINES_FILE_220L=function()
 local data,n=circuit(); local d=assert(Lines.read(data)); local g=Lines.study(d); local s=Lines.shift(g,'dry','inside'); local bytes,report=Lines.write(d,g,s); local w=assert(Lines.read(bytes))
 assert(#bytes==#data and bytes:sub(-6)=='GRILLE' and w.n==n and bytes:sub(1,16)==data:sub(1,16),'same shape, end of file kept'); assert(data==circuit(),'original bytes untouched')
 assert(report.most>0.8 and report.edge>=P.halfWidth+P.margin.dry-0.01,'report')
 for i=0,n-1 do local a,b=d.points[i],w.points[i]; local gap=math.sqrt((a.x-b.x)^2+(a.z-b.z)^2); assert(math.abs(gap-math.abs(s[i]))<1e-3 and a.y==b.y,'point moved by its shift'); assert(w.extras[i].v[0]==d.extras[i].v[0],'recorded speed kept'); local r=w.extras[i].v[4]/d.extras[i].v[4]; assert(r>=P.radiusLow-1e-3 and r<=P.radiusHigh+1e-3,'radius within bounds') end
 -- Fichiers inutilisables : refusés avec une raison, jamais une ligne inventée.
 for name,bad in pairs({empty='',short=data:sub(1,400),version='\6'..data:sub(2)}) do local r,why=Lines.build(bad,Lines.conditions,100); assert(r==nil and type(why)=='string',name..' refused') end
 assert(not Lines.read(circuit(function(p) p[5].x=0/0 end)),'broken value refused')
 assert(not Lines.read(circuit(function(p,_,m) p[m-1].x=p[m-1].x+400 end)),'open line refused')
 -- Toutes les lignes d'une condition, et la table de l'écart relue au centimètre.
 local r=assert(Lines.build(data,{'dry'},800)); assert(#r.lines==2 and r.lines[1].kind=='inside' and r.lines[2].kind=='outside','dry ideal is the original: no file')
 r=assert(Lines.build(data,Lines.conditions,800)); assert(#r.lines==8,'eight files'); local t=Lines.table(s,n,800); local worst=0; for i=0,n-1,7 do worst=math.max(worst,math.abs(Lines.at(t,(i+0.5)/n)-s[i])) end; assert(worst<0.15,'table close to the line: '..worst)
end
return tests
