-- 2.2.0 (demande du pilote du 22 décembre : « une voiture arrive derrière une autre en étant plus rapide, elle freine et ne
-- double pas alors qu'il y a largement la place à gauche ou à droite ») : observation seule, aucune commande. Une IA qui
-- roule nettement sous son allure libre, collée derrière une autre, avec la place de passer : une ligne au journal par
-- épisode (durée, place de chaque côté, raison qui a duré le plus longtemps).
local C=require('src/config'); local U=require('src/util')
local K=C.K
local abs,max=math.abs,math.max
local M={}
local reasonText={room='pas de place',short='ligne droite trop courte',suspended='paire suspendue',firstlap='premier tour attentif',zone='zone interdite',flag='sous drapeau',start='phase de depart',
 corner='virage ou freinage',budget='budget de direction',side='cote occupe',corridor='couloir occupe',closing='rapprochement insuffisant',advantage='avance insuffisante',other='autre raison',
 targetBrake='cible au freinage',nuanceHold='nuance des classes',same='meme vitesse que la cible',stuckwait='retenue pas encore confirmee',notfaster='cible pas plus lente en allure libre',losing='ecart qui a grandi',leaving='cible qui s eloigne',far='trop loin',rest='repos apres manoeuvre',state='autre manoeuvre',passing='depassement en cours',wait='confirmation',quiet='depassement pas juge'}
M.reasonText=reasonText
-- Raison du moment ; judged : décision de dépassement jugée à cette image (src/director.lua).
local function reason(s,p,front,now,passing)
 if passing then return 'passing' end
 if s.state~='DRIVE' then return 'state' end
 if s.refLastAt==now then return s.refLast end
 if s.heldJudged~=now then return 'quiet' end
 if s.heldSubAt==now then return s.heldSub end
 if front.sa<p.overtakeAheadMargin then return 'same' end
 return 'wait'
end
local function finish(e,s,a,i,now)
 local h=s.held; s.held=nil
 if h.time<K.heldLogTime or (e.heldLines or 0)>=K.heldLines then return end
 e.heldLines=(e.heldLines or 0)+1
 local best,most,list=nil,0,nil
 for key,t in pairs(h.why) do if t>most then best,most=key,t end end
 for key,t in pairs(h.why) do if key~=best and t>=h.time*0.25 then list=(list and list..', ' or '')..(reasonText[key] or key)..string.format(' %.1f s',t) end end
 U.log(e.log,now,'INFO',string.format('IA retenue: %s derriere %s pendant %.1f s (%.0f m, %.0f au lieu de %s km/h, devant %.0f), place g %.1f d %.1f m, raison: %s %.1f s%s | bords %.1f / %.1f, virage %.2f, frein %.2f, gaz %.2f, limite %.2f, prudence %.2f, cible libre %.0f km/h, freinage dans %s, gagne %.0f m, file %s',
  a.name,h.name,h.time,h.gap/h.n,h.kmh/h.n,h.blind and '?' or string.format('%.0f',h.free/h.n),h.ahead/h.n,h.left/h.n,h.right/h.n,reasonText[best] or tostring(best),most,list and ' ('..list..')' or '',
  h.edgeL/h.n,h.edgeR/h.n,h.corner/h.n,h.brake/h.n,h.gas/h.n,h.limit/h.n,h.caution/h.n,h.other/h.n,h.point<math.huge and string.format('%.1f s',h.point) or 'inconnu',h.close,(h.queue and 'oui' or 'non')..(s.qsWhy and ', sortie: '..s.qsWhy or '')),i)
end
-- env : place d'un côté (m), lecture du prochain point de freinage appris (m), états de dépassement.
function M.step(e,s,a,row,p,frame,cmd,now,dt,i,env)
 local front=row.front>0 and row.neighbors[row.front] or nil
 local other=front and frame.cars[front.index]; local free=(s.freePace or 0)*3.6; local inc=e.incidents
 local calm=not (inc.neutral or inc.red or inc.formation or s.yellow) and frame.started==true and not a.pit and not a.offtrack and not a.finished and a.valid
 -- Allure libre encore inconnue (premier tour) : pied levé ou à moitié en ligne droite, sans frein ni limite de l'app.
 local blind=free<=0 and (a.corner or 0)>=K.passCornerC and (a.gas or 1)<K.heldGas and (a.brake or 0)<K.ruleBrake and (cmd.throttleLimit or 1)>=0.95
 local held=calm and front and front.gap>=0 and front.gap<=K.heldGap and abs(front.lat)<K.heldLat and not other.pit and not other.safetyCar and a.kmh>=K.heldMinKmh and (blind or free>0 and free-a.kmh>=K.heldLoss)
 if e.heldSession~=frame.session or now<(e.heldAt or 0) then e.heldSession=frame.session; e.heldLines=0 end; e.heldAt=now -- compte de lignes par séance
 local h=s.held
 if not held or h and h.index~=front.index then
  if h then h.lost=(h.lost or 0)+dt; if h.lost>K.heldLostTime or front and h.index~=front.index then finish(e,s,a,i,now) end end
  return
 end
 if not h then
  local left,right=env.room(s,a,p,false),env.room(s,a,p,true)
  if max(left,right)<K.passMinRoom and max(a.leftWidth or 0,a.rightWidth or 0)<K.heldEdge then return end
  h={index=front.index,name=other.name,time=0,n=0,gap=0,kmh=0,free=0,ahead=0,left=0,right=0,edgeL=0,edgeR=0,corner=0,brake=0,gas=0,limit=0,caution=0,other=0,point=math.huge,close=0,why={}}; s.held=h
 end
 h.lost=nil; h.time=h.time+dt; h.n=h.n+1
 local key=reason(s,p,front,now,env.pass[s.state]); h.why[key]=(h.why[key] or 0)+dt
 h.gap=h.gap+front.gap; h.kmh=h.kmh+a.kmh; h.free=h.free+free; h.ahead=h.ahead+other.kmh; h.left=h.left+env.room(s,a,p,false); h.right=h.right+env.room(s,a,p,true)
 h.edgeL=h.edgeL+(a.leftWidth or 0); h.edgeR=h.edgeR+(a.rightWidth or 0); h.corner=h.corner+(a.corner or 0); h.brake=h.brake+(a.brake or 0); h.gas=h.gas+(a.gas or 0); h.limit=h.limit+(cmd.throttleLimit or 1)
 h.caution=h.caution+(cmd.caution or 1); local os=e.states[front.index]; h.other=h.other+(os and os.freePace or 0)*3.6
 h.point=math.min(h.point,env.point(e.fl,a,frame.length)/max(a.speed,1)); h.close=s.closeMeters or 0
 if os and (os.freePace or 0)>0 and (os.freePace*3.6-other.kmh)>=K.heldLoss then h.queue=true end
 h.blind=h.blind or blind
end
-- 2.2.0 (remarque du pilote du 23 décembre : « elle a ralenti toute seule, elle a lâché l'accélérateur, je ne sais pas pourquoi » ;
-- grande courbe de Monza : 184 puis 180 km/h, devant à 206, derrière revenue de 16 à 5 m) : observation seule. IA qui lève le pied
-- au-dessus de K.liftKmh km/h, sans frein, hors virage (K.qsCorner), prochain freinage à K.liftLead s au moins : une ligne par épisode, avec ce que l'app envoie.
local function limiter(s,cmd)
 if (s.cornerLift or 1)<0.98 then return 'priorite au virage' end
 if (s.dirty or 0)>0 then return 'air sale' end
 if (s.roughThrottle or 1)<0.98 then return 'bosses' end
 if (s.dirThrottle or 1)<0.98 then return 'direction' end
 if (cmd.throttleLimit or 1)<0.98 then return 'autre limite' end
 return 'aucune'
end
function M.lift(e,s,a,row,frame,cmd,now,i,gate)
 local inc=e.incidents; local h=s.liftEp
 local on=frame.started==true and a.valid and a.control and not a.pit and not a.offtrack and not a.finished and not (inc.neutral or inc.red or inc.formation or s.yellow) and s.state~='AVOID' and s.state~='CALM'
  and a.kmh>=K.liftKmh and (a.gas or 1)<K.liftGas and (a.brake or 0)<0.05 and (a.corner or 1)>=K.qsCorner and gate(e,s,a,frame,now,i)>=max(a.speed,1)*K.liftLead
 if e.liftSession~=frame.session or now<(e.liftAt or 0) then e.liftSession=frame.session; e.liftLines=0 end; e.liftAt=now
 if on then
  if not h then h={at=now,from=a.kmh,spline=a.spline,low=a.kmh,gas=0,n=0,limit=1,cap=math.huge,corner=1,by=nil}; s.liftEp=h end
  h.last=now; h.n=h.n+1; h.gas=h.gas+(a.gas or 0); h.low=math.min(h.low,a.kmh); h.limit=math.min(h.limit,cmd.throttleLimit or 1); h.corner=math.min(h.corner,a.corner or 1); h.cap=math.min(h.cap,cmd.speedLimit or math.huge)
  local by=limiter(s,cmd); if by~='aucune' or not h.by then h.by=by end
  local f=row.front>0 and row.neighbors[row.front] or nil; h.front=f and frame.cars[f.index].name or nil; h.gap=f and f.gap or 0; h.sa=f and f.sa or 0
  h.offset=s.offset or 0; h.lat=a.splineLatValid and a.splineLat or 0; h.caution=cmd.caution or 1; h.aggr=cmd.aggression or 0; h.level=cmd.level or 1; h.state=s.state
 elseif h and now-h.last>0.2 then
  s.liftEp=nil; local time=h.last-h.at
  if time>=K.liftTime and (e.liftLines or 0)<K.heldLines then
   e.liftLines=(e.liftLines or 0)+1
   U.log(e.log,now,'INFO',string.format('pied leve: %s %.1f s a %.0f m (%.0f -> %.0f km/h, gaz %.2f), limite de l app %.2f (%s), plafond %.0f km/h, virage %.2f, decalage %+.2f, a %+.1f m de la ligne, prudence %.2f, agressivite %.2f, niveau %.2f, etat %s, devant %s a %.0f m (%+.0f km/h)',
    a.name or '?',time,h.spline*frame.length,h.from,h.low,h.gas/h.n,h.limit,h.by,math.min(h.cap,999),h.corner,h.offset,h.lat,h.caution,h.aggr,h.level,h.state,h.front or 'personne',h.gap,h.sa),i)
  end
 end
end
-- 2.2.0 (essais du 23 décembre commentés en direct par le pilote) : journal détaillé coché, voiture du joueur sous pilote automatique : ce
-- qu'elle fait et ce que l'app lui demande, toutes les K.trailPeriod s. Lecture seule.
function M.trail(e,s,a,row,frame,cmd,now,i,gate)
 if frame.started~=true or a.pit or now<(s.trailAt or -math.huge) and (s.trailAt or 0)-now<=K.trailPeriod then return end
 s.trailAt=now+K.trailPeriod; local f=row.front>0 and row.neighbors[row.front] or nil; local b=f and frame.cars[f.index]
 U.log(e.log,now,'DEBUG',string.format('suivi: %.0f m, %.0f km/h, gaz %.2f, frein %.2f, virage %.2f, a %+.1f m, vise %+.2f a %+.2f | prudence %.2f, etat %s, a fond %s, file %s (%s), freinage dans %.1f s | devant %s a %.1f m, %+.1f m de cote, %+.0f km/h, frein %.2f',
  a.spline*frame.length,a.kmh,a.gas or 0,a.brake or 0,a.corner or 1,a.splineLatValid and a.splineLat or 0,s.lane or 0,s.offset or 0,cmd.caution or 1,s.state,tostring((s.startOpen or s.flatOn) and true or false),tostring(s.qsOn or s.sdOn or false),s.qsWhy or '-',
  math.min(99,gate(e,s,a,frame,now,i)/max(a.speed,1)),b and b.name or 'personne',f and f.gap or 0,f and f.lat or 0,f and f.sa or 0,b and b.brake or 0),i)
end
return M
