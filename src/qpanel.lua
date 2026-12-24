-- Simulated timing on the home page. AC keeps the official starting grid.
local H=require('src/hudinfo')
local W=require('src/widgets')
local L=require('src/lang')
local M={}
local labels={[1]='HYP',[2]='LMP2',[3]='LMGT3',[4]='GT4',[5]='OPEN'}
local reasons={
 ['chargement en cours de seance']='qLate',['horloge incertaine']='qClock',
 ['classes incompletes']='qClasses',['temps insuffisant pour les phases']='qShort',
 ['grille ou horloge modifiee']='qChange',['horloge immobile']='qClock',['changement de pilote']='qChange'}
function M.status(q)
 local r=q.player
 if not r then return L.qWatch end
 if r.out then return L.qOut end
 if r.finishLap then return L.qFinish end
 if q.interval then return L.qBreak end
 if not r.inGroup then return L.qWait end
 return L.qGo
end
local function clock(q)
 return H.clock(math.ceil(q.left or 0))
end
local function selectView(q)
 local v=q.display
 if v and v.phase==q.index and v.done==q.done then return v end
 v={phase=q.index,done=q.done,index=1,pages={},cursor=1,keys={},labels={}}
 if q.grids then
  for i,grid in ipairs(q.grids) do
   v.pages[i]=grid;v.labels[i]='Q'..i;v.keys[i]=i
  end
 else
  local sets=q.done and q.standings or q.buckets
  for k=0,5 do
   if sets[k] then
    v.pages[#v.pages+1]=sets[k];v.keys[#v.keys+1]=k;v.labels[#v.labels+1]=labels[k] or 'Q'
    if q.player and q.player.class==k then v.index=#v.pages end
   end
  end
 end
 q.display=v
 return v
end
M.selectView=selectView
local function score(q,index,r)
 if q.grids then return r.times[index] or 0 end
 if q.done and q.format=='sroEndurance' then return r.average or 0 end
 return r.best or 0
end
local pageSize=5
function M.draw(e,x,y,w)
 local review=e.profile=='C'
 local q=review and e.lastQualifying or e.profile=='Q' and e.runs and e.runs.schedule
 if not q then return 0 end
 local top=y
 if review then
  if not q.done or q.code~=e.run.sport then return 0 end
  if W.visible(y,24) and W.button('q_review',L.qReview,x,y,w,24,q.review,L.qReviewHelp,'outline') then q.review=not q.review end
  if not q.review then return 32 end
  y=y+30
 end
 if not q.heat then
  local key=reasons[q.reason]
  return W.message(key and L[key] or L.qOpen,x,y,w,'mut')+8
 end
 local c=W.colors()
 local v=selectView(q)
 local groups=#v.pages>1
 local index=v.index
 local rows=v.pages[index] or {}
 local n=math.min(#rows,pageSize)
 local pages=math.ceil(#rows/pageSize)
 local height=96+19*n+(groups and 29 or 0)+(pages>1 and 28 or 0)
 W.panel(x,y,w,height)
 local total=y-top+height+8
 if not W.visible(y,height) then return total end
 local r=q.player
 local status=q.done and L.qDone or M.status(q)
 local title=q.done and L.qOrder or q.heat.label
 local nextHeat=q.heats[q.index+1]
 local sub=q.done and (q.grids and L.qGrid or q.format=='sroEndurance' and L.qAverage or labels[v.keys[index]] or 'Q') or clock(q)
 W.heading(title,x+12,y+7,w-24,sub)
 local name=q.short and L.qScaled or L.qSim
 local detail=q.done and L.qNative or q.scoringOnly and L.qScores or nextHeat and L.qNext..' '..nextHeat.label or L.qFinal
 local note=status..'  ·  '..name
 if r and r.outside107 then note=note..'  ·  >107%' end
 W.cell(note,x+12,y+32,w-24,12,r and r.inGroup and not r.out and c.cyanText or c.label,'cond')
 W.cell(detail,x+12,y+51,w-24,11,c.muted,'cond')
 local ty=y+70
 if groups then
  local choice=W.segment('q_list',v.labels,x+12,ty,w-24,23,v.index,L.qSelect,W.choiceIds('q_list',#v.labels))
  if choice and choice~=v.index then v.index=choice; v.cursor=1; return total end
  ty=ty+29
 end
 local first=(v.cursor-1)*pageSize+1
 local last=math.min(first+pageSize-1,#rows)
 for k=first,last do
  local a=rows[k]
  local hot=a==r
  local value=score(q,index,a)
  if hot then W.rect(x+8,ty-1,w-16,18,c.select) end
  W.cell(value>0 and 'P'..k or '—',x+12,ty,33,11,hot and c.cyanText or c.label,'mono')
  W.cell(a.baseName or a.name,x+48,ty,math.max(w-143,12),12,hot and c.cyanText or c.text,'cond')
  W.right(value>0 and H.lapTime(value) or '—',x+w-12,ty,11,c.text,'mono')
  ty=ty+19
 end
 ty=ty+19*(n-math.max(0,last-first+1))
 local pos=r and (q.grids and r.positions[index] or q.done and r.position or r.rank) or 0
 local result=pos>0 and r and score(q,index,r)>0 and L.qPersonal..' P'..pos or L.qAwait
 if r and not q.grids and v.keys[index]~=r.class then result=labels[v.keys[index]] or L.qWatch end
 W.cell(result,x+12,ty,w-24,11,c.label,'cond')
 if pages>1 then
  ty=ty+19
  if W.button('q_prev','<',x+12,ty,40,22,false,L.qPaging,v.cursor==1 and 'disabled' or 'outline') then v.cursor=v.cursor-1 end
  W.cell(v.cursor..' / '..pages,x+62,ty+4,w-124,11,c.muted,'mono')
  if W.button('q_next','>',x+w-52,ty,40,22,false,L.qPaging,v.cursor==pages and 'disabled' or 'outline') then v.cursor=v.cursor+1 end
 end
 return total
end
return M
