-- Count tyres actually used, independently for each driver. We cannot read
-- the FIA serial number of a set. A reset of virtual distance, a compound
-- change or (as a fallback) a stationary tyre service is our best evidence.
local M={}
local K=require('src/config').K
local min,max=math.min,math.max
local function mileage(a)
 local km=a.wearKnown and a.tyreKm
 if not km then return nil end
 return ((km[1] or 0)+(km[2] or 0)+(km[3] or 0)+(km[4] or 0))*0.25
end

function M.reset(c)
 c.wetUsed=false; c.setVisits=0; c.lastCompound=nil; c.lastDistance=nil
 c.setPending=false; c.stopEvidence=false; c.nativeChange=false; c.noSecondDry=false
 c.unverified=false; c.noChange=0; c.startObserved=false; c.unknownStart=false; c.catalog=false; c.deferredIndex=nil
end

-- Some mods expose the same specification with different pressure or
-- setup slots. Index alone is not evidence of using another compound.
function M.catalogue(a)
 local seen,map,choices={},{},{}
 for _,idx in ipairs(a.dryList or {}) do
  local code=a.tyreNames and a.tyreNames[idx]
  if type(code)=='string' and not (a.qualTyre and a.qualTyre[idx]) then
   code=code:upper():gsub('^%s+',''):gsub('%s+$','')
   if code~='' then
    if not seen[code] then seen[code]=idx; choices[#choices+1]=idx end
    map[idx]=seen[code]
   end
  end
 end
 a.raceDry=map; a.raceChoices=choices
end
function M.spec(a,index)
 if a.raceDry then return a.raceDry[index] end
 if a.dryCompounds and a.dryCompounds[index] and not (a.qualTyre and a.qualTyre[index]) then return index end
end
local function remember(t,c,a,index)
 if index==a.wetCompound or index==a.interCompound or a.tyreClass and
    (a.tyreClass[index]=='pluie' or a.tyreClass[index]=='intermediaire') then
  if not c.wetUsed then c.wetUsed=true; t.dirty=true end
  return
 end
 local dry=M.spec(a,index)
 if dry==nil then c.unverified=true
 elseif not c.usedDry[dry] then c.usedDry[dry]=true; c.usedCount=c.usedCount+1; t.dirty=true end
end

function M.inspect(t,c,a,p,frame,now)
 if not frame.started or not a.valid or a.safetyCar or a.finished then return end
 if a.pit or a.inPitBox then
  if c.setPending and a.changingTyres then c.nativeChange=true end
  if c.setPending and a.inPitBox and (a.kmh or 0)<=K.tyreStopSpeed and now-c.boxSince>=1.5 then c.stopEvidence=true end
  return
 end
 local index=a.compoundIndex
 if not c.startObserved then
  c.startObserved=true
  c.unknownStart=c.unknownStart or (a.lap or 0)>0 or a.lapValid==false
 end
 if index~=nil and index>=0 then
  if a.tyresKnown and (not a.tyresID or a.tyresID==(a.identity or '')) then
   local count=#(a.raceChoices or a.dryList or {})
   c.noSecondDry=count==1
   c.catalog=count>0
   if c.deferredIndex~=nil then remember(t,c,a,c.deferredIndex); c.deferredIndex=nil end
   remember(t,c,a,index)
  else
   -- CSP catalogues are spread over the first frames on large grids.
   -- The reading is useful once the catalogue for this entry is ready.
   if c.deferredIndex~=nil and c.deferredIndex~=index then c.unverified=true end
   c.deferredIndex=index
  end
 else c.unverified=true end
 local km=p.monacoSets and mileage(a) or nil
 if c.setPending then
  local switched=index~=nil and c.lastCompound~=nil and c.lastCompound~=index
  local reset=km and c.lastDistance and c.lastDistance-km>0.15
  if switched or reset or c.nativeChange or c.stopEvidence and (not km or not c.lastDistance or c.lastDistance<=0.15) then
   c.setVisits=min(2,c.setVisits+1)
   if not switched and not reset and not c.nativeChange then c.unverified=true end
  else
   c.noChange=c.noChange+1
   if index==nil or c.lastCompound==nil then c.unverified=true end
   if c.noChange>=2 and not a.player then c.requestAbandoned=true end
  end
  c.setPending=false; c.stopEvidence=false; c.nativeChange=false; t.dirty=true
 end
 if index~=nil then c.lastCompound=index end
 if km then c.lastDistance=km end
 -- 2.2.0 : joueur hors Monaco : le deuxième composé est compté à l'arrêt par src/pits.lua (changement de composé, avec
 -- sa marge, comme en 2.1.0) ; ici seulement les exemptions (pluie, une seule gomme sèche).
 local ok=c.wetUsed or c.noSecondDry or c.usedCount>=2 and not (a.player and not p.monacoSets)
 local credited=ok and 1 or 0
 if p.monacoSets then credited=min(c.setVisits,ok and 2 or 1) end
 -- 2.2.0 (correction de la version de Codex) : la preuve ne fait que monter le compte ; un arrêt déjà compté par
 -- src/pits.lua (fait, comme en 2.1.0) n'est jamais repris, même gomme illisible ou changement refusé par AC.
 if credited>c.windowStops then
  c.windowStops=credited; t.dirty=true
  if t.note then t.note('INFO',string.format('pneus de course: %s, %d compose(s) sec(s), pluie %d, %d service(s)',a.name or '?',c.usedCount,c.wetUsed and 1 or 0,c.setVisits),a.slot or -1) end
 end
end

function M.proven(c)
 return c and c.startObserved and c.catalog and c.deferredIndex==nil and not c.unknownStart and not c.unverified and not c.setPending and c.lastCompound~=nil and (c.usedCount>0 or c.wetUsed)
end

-- Apply a result only when the entrant crossed the line and we observed the
-- race from the start. Never write an AC penalty, retirement or grid change.
-- 2.2.0 (correction de la version de Codex) : hors classement seulement sur preuve : gommes connues depuis le départ et
-- pneus réellement changés par AC à un arrêt (setVisits, preuve non douteuse), deux gommes sèches toujours pas utilisées ;
-- sinon rien (ni sanction ni « à vérifier »).
function M.verdict(e,a,i)
 local t,p=e.pits,e.run
 if not t or not t.tyreRule or t.tyreUndecided or t.waived or not p or not p.tyreRule or not a.finished or not e.g.enabled then return '' end
 local c=t.cars[i]
 if not c or c.identity~=(a.identity or a.id) or c.windowStops>=p.mandatoryStops then return '' end
 -- Owner's decision of 21 Dec 2026 (questionnaire « Sanction F1 »): the player only, on proof; never an AI car,
 -- whose stops the app itself calls. A player who never stopped is out of the rule as soon as his compounds were read.
 if not a.player or not p.playerPenalties then return '' end
 if not M.proven(c) or a.compoundIndex~=c.lastCompound or a.pit or a.teleport or e.incidents.red then return '' end
 if not p.monacoSets and (c.wetUsed or c.usedCount>=2 or c.noSecondDry) then return '' end
 return 'dq'
end

-- Keep the regulation open to the flag. The call deadline only constrains AI
-- planning. Stagger each stop within a separate part of the strategy.
function M.call(c,p,opening,closing,limit,draw,plan)
 local left=max(1,p.mandatoryStops-c.windowStops)
 local last=math.max(opening,math.min(closing,limit or closing))
 local span=last-opening
 local start=opening
 local finish=last
 if p.monacoSets then
  start=opening+(left>1 and 0.18 or 0.56)*span
  finish=opening+(left>1 and 0.46 or 0.92)*span
 else
  start=opening+0.27*span; finish=opening+0.79*span
 end
 local at=start+(finish-start)*draw
 if plan and plan>=start and plan<=finish then at=plan end
 return at
end

-- A small optional extension. The historic text remains readable.
function M.append(rows,c)
 if not (c.wetUsed or c.setVisits>0 or c.usedCount>0) then return end
 local compounds={}
 for i=0,K.maxTyreCompounds-1 do if c.usedDry[i] then compounds[#compounds+1]=i end end
 rows[#rows+1]=string.format('*tyre,%s,%d,%d,%s,%d',c.identity,c.setVisits,c.wetUsed and 1 or 0,table.concat(compounds,'/'),M.proven(c) and 1 or 0)
end
function M.load(t,text)
 t.tyreHistory={}
 for id,n,rain,list,confirmed in text:gmatch('\n%*tyre,([%w_%-]+),([012]),([01]),([%d/]*),?([01]?)') do
  if #list<=K.maxTyreCompounds*3 then t.tyreHistory[id]={visits=tonumber(n),rain=rain=='1',list=list,confirmed=confirmed=='1'} end
 end
end
function M.restore(t,c)
 local saved=t.tyreHistory and t.tyreHistory[c.identity]
 if not saved then return end
 c.wetUsed=saved.rain; c.setVisits=saved.visits
 c.startObserved=true; c.unknownStart=not saved.confirmed
 for raw in saved.list:gmatch('%d+') do
  local idx=tonumber(raw)
  if idx and idx<K.maxTyreCompounds and not c.usedDry[idx] then c.usedCount=c.usedCount+1; c.usedDry[idx]=true end
 end
end
return M
