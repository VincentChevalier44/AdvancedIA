local C=require('src/config')
local Progress=require('src/raceprogress')
local K=C.K
local M={}
function M.new() return {patterns={},order={},nextAt=0,bopAt=0,values={},pace={},ratios={},paceSum={},paceN={}} end
function M.configure(self,p) local _,valid=C.patterns(p.classPatterns,self.patterns); return valid end
-- Tours d'avance de b sur a. lapCount compte les tours terminés : au départ d'une grille placée avant la ligne, une voiture
-- encore avant la ligne paraît avoir un tour d'avance sur celle qui vient de la franchir. Sans tour terminé, aucun.
function M.laps(a,b,rel,length)
 if length<=0 or not a.lapValid or not b.lapValid or not a.splineValid or not b.splineValid or Progress.completed(b)<1 then return 0 end
 local delta=Progress.distance(b)-Progress.distance(a)-rel.long/length
 return math.max(0,math.floor(delta+K.lapTolerance))
end
-- Use model tokens only when they identify a racing class. In particular a
-- road 911 GT3 RS, a Super GT GT300 and a GT3 Cup are not LMGT3 cars.
-- Exact exceptions for ambiguous model IDs. Never use a generic "hypercar"
-- badge or the presence of the letters GT in the display name to classify.
local models={
 ks_audi_r18_etron_quattro=1,ks_porsche_919_hybrid_2015=1,ks_porsche_919_hybrid_2016=1,ks_toyota_ts040=1,
 iht_aston_martin_valkyrie=1,ks_audi_r8_lms=3,ks_audi_r8_lms_2016=3,ks_corvette_c7r=3,
 ks_glickenhaus_scg003=3,ks_porsche_911_rsr_2017=3,whk_macca_v8_12=3,ks_bmw_m235i_racing=4
}
local function has(s,token) return s:find('_'..token..'_',1,true)~=nil end
function M.model(id)
 if type(id)~='string' or id=='' then return nil end
 local lower=id:lower()
 if models[lower] then return models[lower] end
 local s='_'..lower:gsub('[^%w]+','_')..'_'
 if has(s,'lmh') or has(s,'lmdh') or has(s,'lmp1') or has(s,'lmp_1') or has(s,'499p') or has(s,'gr010') or has(s,'a424') or has(s,'9x8')
  or has(s,'sc63') or has(s,'m_hybrid_v8') or has(s,'porsche_963') or has(s,'cadillac_v_series_r') or has(s,'urd_dallas_vsr_hybrid')
  or has(s,'urd_akuma_axr006') or has(s,'urd_px1') or has(s,'gmr_001') or has(s,'glickenhaus_007') or has(s,'r18_etron') or has(s,'963_gtp') or has(s,'gtp_963') then return 1 end
 if has(s,'lmp2') or has(s,'lmp_2') or has(s,'oreca_07') or has(s,'oreca07') or has(s,'ligier_js_p217') then return 2 end
 if has(s,'evora_gte') or has(s,'gt3_996') or has(s,'911_gt3_992') or has(s,'911_gt3_991') or has(s,'911_gt3_997') or has(s,'cayman_gt4_std') or has(s,'gt3_rs') or has(s,'gt3rs') or has(s,'gt3_cup') or has(s,'cup') then return nil end
 if has(s,'rss_gtm') or has(s,'rss_gtmx') or has(s,'gt3') or has(s,'gt3r') or has(s,'lmgt3') or has(s,'gte') or has(s,'egt') or has(s,'gt2') or has(s,'urd_darche_992_23') then return 3 end
 if has(s,'gt4') and not has(s,'gt4_rs') then return 4 end
 return nil
end

-- A weekend is local to this instance. Never save a driver's qualifying data
-- to disk or use the previous track/layout as a prior. Only carry consistent
-- results from actual pace measurements when the model appears again.
-- 2.2.0 (cas Tastakrad, Daytona du 19 déc. 2026 : les classes apprises en qualifications étaient effacées au départ de la
-- course, la dernière Hypercar reclassée 956 s après le départ) : sur le même circuit, la classe apprise est gardée
-- d'une session à l'autre, quelle que soit la session d'avant (essais, qualifications, course, journée circuit), pour la
-- même voiture (modèle et pilote) et, à défaut, pour le même modèle ; l'allure moyenne de chaque classe aussi (écart
-- entre classes connu dès le départ). Classes par motif ou par modèle : retrouvées à chaque session, rien à garder.
function M.session(self,frame,states,previous)
 local track=frame.track or ''
 local layout=frame.layout or ''
 local keep,cars,pace={},{},{}
 if track~='' and self.track==track and self.layout==layout and self.lastCount==nil and self.weekend then
  -- 2.2.0 (relecture du 21 déc., soir) : deux changements de session sans mesure entre eux (multi-classe décoché en
  -- qualifications, changement vu en pause) : rien de nouveau à relever, la mémoire du week-end reste.
  keep,cars,pace=self.weekend,self.weekendCars or {},self.weekendPace or {}
 elseif track~='' and self.track==track and self.layout==layout and previous~=nil then
  for i=1,self.lastCount or 0 do
   local s=states[i]
   if s and s.classModel and s.classModel~='' and s.classified and not s.manualClass and not s.modelClass
    and (s.paceCount>=K.paceMinBins or s.classLap or s.weekendClass) then
    local id=s.classModel
    if keep[id]==nil then keep[id]=s.class elseif keep[id]~=s.class then keep[id]=false end
    if s.classIdentity and s.classIdentity~='' then cars[s.classIdentity]=s.class end
   end
  end
  for k=1,K.classMax do
   local v=self.pace and self.pace[k] or 0
   if v<=0 then v=self.weekendPace and self.weekendPace[k] or 0 end
   if v>0 then pace[k]=v end
  end
 end
 self.weekend=keep; self.weekendCars=cars; self.weekendPace=pace; self.pace={}
 self.track=track; self.layout=layout; self.lastCount=nil
 self.nextAt=0; self.checkAt=0; self.logged=nil; self.bopAt=0
end

local function patternClass(self,s,id)
 for j=1,#self.patterns do
  local pat=self.patterns[j]
  if (s.modelLower or id:lower()):find(pat.pattern,1,true) then return pat.class end
 end
 return nil
end
local function infer(self,cars,states,count,p)
 local first,mixed=nil,false
 for i=1,count do
  local s,a=states[i],cars[i]
  local id=a.id or ''
  if s.classModel~=id then
   if s.classModel then
    s.classified=false; s.class=2; s.classCandidate=0; s.classCycles=0
    s.paceCount=0; s.paceMean=0; s.bop=0; s.classLap=false
    for b=1,#s.pace do s.pace[b]=0 end
   end
   s.classModel=id; s.modelLower=id:lower(); s.modelHint=M.model(id)
  end
  s.classIdentity=a.identity or id
  local hint=s.modelHint
  if hint and a.valid and not a.safetyCar then
   if first and hint~=first then mixed=true end
   first=first or hint
  end
 end
 -- 2.2.0 (cas Tastakrad) : un motif du joueur pour une voiture sans modèle connu (GT inconnue « gt:3 ») et un modèle
 -- connu d'une autre classe (Hypercar) font aussi un plateau mélangé : le modèle connu est classé tout de suite.
 if first and not mixed then
  for i=1,count do
   local s,a=states[i],cars[i]
   if not s.modelHint and a.valid and not a.safetyCar then
    local c=patternClass(self,s,s.classModel or '')
    if c and c~=first then mixed=true; break end
   end
  end
 end
 for i=1,count do
  local s,a=states[i],cars[i]
  local was=s.manualClass or s.modelClass or s.weekendClass
  s.manualClass=false; s.modelClass=false; s.weekendClass=false
  if a.valid and not a.safetyCar then
   local id=s.classModel
   local c=patternClass(self,s,id)
   if c then s.class=c; s.classified=true; s.manualClass=true end
   if not s.manualClass then
    local known=(mixed or p.series=='WEC') and s.modelHint
    local learned=self.weekendCars and self.weekendCars[s.classIdentity] or self.weekend and self.weekend[id]
    if known then s.class=known; s.classified=true; s.modelClass=true
    elseif learned and (s.paceCount<K.paceMinBins or (s.classCycles or 0)<K.classCycles) then s.class=learned; s.classified=true; s.weekendClass=true
    elseif was then s.classified=false; s.classCandidate=0; s.classCycles=0; s.class=2 end
   end
  end
 end
end
function M.update(self,cars,states,count,p,now,roster)
 if now<self.nextAt and self.lastCount==count and roster~=nil and self.roster==roster then return false end
 if now<self.nextAt and roster==nil then
  if now<(self.checkAt or 0) then return false end
  self.checkAt=now+0.5
  local changed=self.lastCount and self.lastCount~=count
  for i=1,count do if states[i].classModel and states[i].classModel~=(cars[i].id or '') then changed=true; break end end
  if not changed then return false end
 end
 self.roster=roster
 self.nextAt=now+(p.series=='WEC' and 12 or K.classPeriod); self.lastCount=count
 infer(self,cars,states,count,p)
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
  local s=states[i]
  -- Beta 1.61 (tranche B) : tant que la voiture n'a pas appris assez d'endroits, la moyenne de l'allure gardée du
  -- circuit (s.priorMean, src/pacemap.lua) en tient lieu : les classes existent dès le premier virage.
  local mean=s.paceCount>=K.paceMinBins and s.paceMean or (s.priorMean or 0)
  if refMean>0 and s.paceCount>=K.paceMinBins then
   local sum,m=0,0
   for b=1,#s.pace do local v=s.pace[b]; local w=ref[b] or 0; if v>0 and w>0 then sum=sum+v/w; m=m+1 end end
   if m>0 then mean=refMean*sum/m end
  end
  s.classMean=mean; s.classByLap=false
 end
 -- 2.2.0 (cas Tastakrad : Hypercars sans motif ni allure apprise, roulant dans le trafic des GT3) : hors course, une
 -- voiture sans allure apprise est classée d'après son meilleur tour, ramené à l'échelle des allures apprises (rapport
 -- médian allure apprise / vitesse au tour des voitures qui ont les deux, au moins K.classLapRefs). En course, le meilleur
 -- tour d'une voiture bloquée dans le trafic ne dit rien de sa classe : jamais utilisé.
 local length=self.lapUse and self.lapLength or 0
 if length>0 then
  local r,m=self.ratios,0
  for i=1,count do
   local s,a=states[i],cars[i]
   local best=a.bestLap or 0
   local v=best>0 and length/best or 0
   if a.valid and s.paceCount>=K.paceMinBins and s.classMean>0 and v>=K.classLapMinSpeed and v<=K.classLapMaxSpeed then m=m+1; r[m]=s.classMean/v end
  end
  for j=#r,m+1,-1 do r[j]=nil end
  if m>=K.classLapRefs then
   table.sort(r)
   local ratio=r[math.floor((m+1)/2)]
   for i=1,count do
    local s,a=states[i],cars[i]
    local best=a.bestLap or 0
    local v=best>0 and length/best or 0
    if a.valid and s.classMean<=0 and v>=K.classLapMinSpeed and v<=K.classLapMaxSpeed then s.classMean=ratio*v; s.classByLap=true end
   end
  end
 end
 for i=1,count do
  local s=states[i]
  local mean=s.classMean
  if (s.paceCount>=K.paceMinBins or mean>0) and cars[i].valid then
   n=n+1; self.order[n]=i; local at=n
   while at>1 and states[self.order[at-1]].classMean<mean do self.order[at]=self.order[at-1]; at=at-1 end
   self.order[at]=i
  end
 end
 local class,previous=1,0
 -- 2.2.0 (relecture du 21 déc., soir) : les classes reconnues par motif ou par modèle ont un numéro fixe (GT3 = 3, GT4 = 4), les
 -- autres un rang d'allure (1, 2…) : une inconnue à 185 km/h passait « devant » les GT3 à 214 km/h, qui ne l'attaquaient
 -- plus. Dès deux classes reconnues, l'inconnue prend la classe d'allure la plus proche (à classGapPct près), sinon la voisine.
 local known,knownN,kinds={},{},0
 for i=1,count do
  local s=states[i]
  if cars[i].valid and not cars[i].safetyCar and (s.manualClass or s.modelClass) and (s.classMean or 0)>0 and s.class then
   if not knownN[s.class] then known[s.class]=0; knownN[s.class]=0; kinds=kinds+1 end
   known[s.class]=known[s.class]+s.classMean; knownN[s.class]=knownN[s.class]+1
  end
 end
 local function anchored(mean,rankClass)
  if kinds<2 then return rankClass end
  local best,dist,faster
  for k=1,K.classMax do
   if knownN[k] then
    local m=known[k]/knownN[k]; local d=math.abs(mean-m)/math.max(1,m)
    if not dist or d<dist then best,dist,faster=k,d,mean>m end
   end
  end
  if not best then return rankClass end
  if dist<=p.classGapPct/100 then return best end
  return faster and math.max(1,best-1) or math.min(K.classMax,best+1)
 end
 for rank=1,n do
  local s=states[self.order[rank]]
  if previous>0 and (previous-s.classMean)/math.max(1,previous)>p.classGapPct/100 then class=math.min(K.classMax,class+1) end
  previous=s.classMean
  if not s.manualClass and not s.modelClass and (not s.weekendClass or s.paceCount>=K.paceMinBins) then
   local want=anchored(s.classMean,class)
   if s.classCandidate==want then s.classCycles=math.min(K.classCycles,s.classCycles+1) else s.classCandidate=want; s.classCycles=1 end
   if s.classCycles>=K.classCycles then s.class=want; s.classified=true; s.weekendClass=false; s.classLap=s.classByLap==true end
  end
 end
 -- Allure moyenne de chaque classe (voitures classées dont l'allure est connue), pour l'écart entre classes.
 local sum,cnt,pace=self.paceSum,self.paceN,self.pace
 for k=1,K.classMax do sum[k]=0; cnt[k]=0 end
 for i=1,count do
  local s,a=states[i],cars[i]
  local k=s.class
  if a.valid and not a.safetyCar and s.classified and (s.classMean or 0)>0 and k and sum[k] then sum[k]=sum[k]+s.classMean; cnt[k]=cnt[k]+1 end
 end
 for k=1,K.classMax do pace[k]=cnt[k]>0 and sum[k]/cnt[k] or 0 end
 return true
end
-- 2.2.0 (cas Tastakrad) : écart d'allure entre une classe plus rapide et une plus lente, en % de la plus lente, d'après
-- l'allure moyenne des classes (ou celle gardée de la session d'avant tant qu'elle n'est pas mesurée) ; 0 inconnu.
function M.gap(self,fast,slow)
 if not self or not fast or not slow or fast>=slow then return 0 end
 local pf=self.pace and self.pace[fast] or 0
 local ps=self.pace and self.pace[slow] or 0
 if pf<=0 then pf=self.weekendPace and self.weekendPace[fast] or 0 end
 if ps<=0 then ps=self.weekendPace and self.weekendPace[slow] or 0 end
 if pf<=0 or ps<=0 then return 0 end
 return 100*(pf/ps-1)
end
-- Grand écart entre classes (K.classBigGapPct, Hypercar contre GT3) : la classe rapide passe sans les retenues de la
-- nuance (attente au freinage, ligne tenue par la classe lente) ni le retour sur sa ligne avant une courbe rapide.
function M.bigGap(self,fast,slow) return M.gap(self,fast,slow)>=K.classBigGapPct end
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
