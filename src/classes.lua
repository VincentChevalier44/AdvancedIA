local C=require('src/config')
local K=C.K
local M={}
function M.new() return {patterns={},order={},nextAt=0,bopAt=0,values={}} end
function M.configure(self,p) local _,valid=C.patterns(p.classPatterns,self.patterns); return valid end
-- Tours d'avance de b sur a. lapCount compte les tours terminés : au départ d'une grille placée avant la ligne, une voiture
-- encore avant la ligne paraît avoir un tour d'avance sur celle qui vient de la franchir. Sans tour terminé, aucun.
function M.laps(a,b,rel,length)
 if length<=0 or not a.lapValid or not b.lapValid or not a.splineValid or not b.splineValid or b.lap<1 then return 0 end
 local delta=(b.lap+b.spline)-(a.lap+a.spline)-rel.long/length
 return math.max(0,math.floor(delta+K.lapTolerance))
end
function M.update(self,cars,states,count,p,now)
 if now<self.nextAt then return end
 self.nextAt=now+K.classPeriod
 local n=0
 -- 2.0.6 (passe 25b, course du 28 novembre : « classes reconnues: 1 = 1 voiture(s) ... (262 km/h) ; 2 = 19 voiture(s) ...
 -- (238 km/h) » dans un plateau d'une seule classe, mêmes temps au tour ; la moyenne ne portait que sur les endroits
 -- appris de chaque voiture, plus rapides pour celle qui roulait libre surtout en ligne droite) : allure de référence à
 -- chaque endroit (moyenne des voitures qui l'ont apprise) ; chaque voiture comparée sur ses endroits appris à cette
 -- référence (moyenne des rapports), ramenée à l'échelle d'un tour (moyenne de la référence). Tables réutilisées.
 local ref,refN=self.ref or {},self.refN or {}; self.ref=ref; self.refN=refN
 local bins,refMean=0,0
 if K.classSameBins then
  for i=1,count do local s=states[i]; if cars[i].valid and s.paceCount>=K.paceMinBins and #s.pace>bins then bins=#s.pace end end
  for b=1,bins do ref[b]=0; refN[b]=0 end
  for b=bins+1,#ref do ref[b]=nil; refN[b]=nil end
  for i=1,count do local s=states[i]; if cars[i].valid and s.paceCount>=K.paceMinBins then for b=1,#s.pace do local v=s.pace[b]; if v>0 then ref[b]=ref[b]+v; refN[b]=refN[b]+1 end end end end
  local sum,m=0,0
  for b=1,bins do if refN[b]>0 then ref[b]=ref[b]/refN[b]; sum=sum+ref[b]; m=m+1 end end
  refMean=m>0 and sum/m or 0
 end
 for i=1,count do
  local s=states[i]; s.manualClass=false
  for j=1,#self.patterns do local pat=self.patterns[j]
   if cars[i].id:lower():find(pat.pattern,1,true) then s.class=pat.class; s.classified=true; s.manualClass=true; break end
  end
  -- Beta 1.61 (tranche B) : tant que la voiture n'a pas appris assez d'endroits, la moyenne de l'allure gardée du
  -- circuit (s.priorMean, src/pacemap.lua) en tient lieu : les classes existent dès le premier virage.
  local mean=s.paceCount>=K.paceMinBins and s.paceMean or (s.priorMean or 0)
  if refMean>0 and s.paceCount>=K.paceMinBins then
   local sum,m=0,0
   for b=1,#s.pace do local v=s.pace[b]; local w=ref[b] or 0; if v>0 and w>0 then sum=sum+v/w; m=m+1 end end
   if m>0 then mean=refMean*sum/m end
  end
  s.classMean=mean
  if (s.paceCount>=K.paceMinBins or mean>0) and cars[i].valid then
   n=n+1; self.order[n]=i; local at=n
   while at>1 and states[self.order[at-1]].classMean<mean do self.order[at]=self.order[at-1]; at=at-1 end
   self.order[at]=i
  end
 end
 local class,previous=1,0
 for rank=1,n do
  local s=states[self.order[rank]]
  if previous>0 and (previous-s.classMean)/math.max(1,previous)>p.classGapPct/100 then class=math.min(K.classMax,class+1) end
  previous=s.classMean
  if not s.manualClass then
   if s.classCandidate==class then s.classCycles=math.min(K.classCycles,s.classCycles+1) else s.classCandidate=class; s.classCycles=1 end
   if s.classCycles>=K.classCycles then s.class=class; s.classified=true end
  end
 end
end
-- 2.0.4 (iwouldsayhello, 18 novembre : classe rapide jamais reconnue en qualifications ?) : carte des classes
-- reconnues, pour une ligne de journal à chaque changement (src/engine.lua). Retourne la signature (classe par voiture
-- classée) et le texte : par classe, le nombre de voitures, la plus rapide et l'allure moyenne (km/h) ; motif manuel
-- signalé. nil, nil sans voiture classée.
function M.summary(cars,states,count)
 local sig,n,cls={},0,{}
 for i=1,count do
  local s=states[i]; local a=cars[i]
  if a.valid and not a.safetyCar and s.classified then
   n=n+1; sig[n]=i..':'..(s.class or 0)
   local k=s.class or 0; local c=cls[k]
   if not c then c={count=0,best=nil,mean=0,manual=false}; cls[k]=c end
   c.count=c.count+1; c.manual=c.manual or s.manualClass==true
   if not c.best or (s.classMean or 0)>c.mean then c.best=a.name; c.mean=s.classMean or 0 end
  end
 end
 if n==0 then return nil,nil end
 local parts={}
 for k=1,K.classMax do local c=cls[k]
  if c then parts[#parts+1]=string.format('%d = %d voiture(s), la plus rapide %s (%.0f km/h)%s',k,c.count,c.best or '?',c.mean*3.6,c.manual and ', motif' or '') end
 end
 return table.concat(sig,','),table.concat(parts,' ; ')
end
-- BoP émulée : dans chaque classe, le niveau des IA converge lentement vers l'allure médiane de la classe,
-- correction bornée ; le lest et la bride des voitures ne sont jamais modifiés.
function M.balance(self,cars,states,count,p,now)
 if not p.bopEnabled then for i=1,count do states[i].bop=0 end; return end
 if now<self.bopAt then return end
 self.bopAt=now+K.bopPeriod
 local limit=p.bopStrengthPct/100
 for class=1,K.classMax do
  local n=0
  for i=1,count do
   local s=states[i]
   if s.class==class and s.paceCount>=K.paceMinBins and cars[i].valid and not cars[i].player and not cars[i].safetyCar then
    n=n+1; self.values[n]=s.paceMean
   end
  end
  for j=#self.values,n+1,-1 do self.values[j]=nil end
  if n>=2 then
   table.sort(self.values); local median=self.values[math.floor((n+1)/2)]
   for i=1,count do
    local s=states[i]
    if s.class==class and s.paceCount>=K.paceMinBins and cars[i].valid and not cars[i].player and median>0 then
     s.bop=math.max(-limit,math.min(limit,(s.bop or 0)+K.bopGain*(median-s.paceMean)/median))
    end
   end
  end
 end
end
return M
