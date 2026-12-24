-- Sporting presets. The code survives changes to individual controls so that,
-- for example, editing a yellow-flag speed does not cancel Hyperpole.
-- Sources : règlements sportifs de la FIA (F1 2007, 2010, 2011, 2015, 2018, 2024 à 2027 ; WEC 2026 et 2027 ; Coupe du
-- monde GT 2026), du GT World Challenge Europe 2026 (SRO) et des 24 Heures du Mans 2026 (ACO), relus le 21 déc. 2026.
-- Introuvables en ligne à la FIA : F1 1950 et 1993-2006 (évocations).
-- 2.2.0 (correction de la version de Codex) : règles de base vides comme en 2.1.0 (classe lente prévisible jamais imposée).
local M={presets={base={}},list={'base'},info={}}
local function copy(t,overrides)
 local p={}
 for k,v in pairs(t) do p[k]=v end
 for k,v in pairs(overrides or {}) do p[k]=v end
 return p
end
local function add(id,values,series,format,year,sprint)
 local p=copy(values,{sport=id})
 M.presets[id]=p; M.list[#M.list+1]=id
 M.info[id]={series=series,format=format,year=year,sprint=sprint==true,
  rolling=series~='F1',singleFuel=series=='F1' and values.pitFuel=='plan' or id=='GT' or id=='Macau',
  fcy80=series=='WEC' or series=='GT' or id=='GT' or id=='Endurance'}
end

-- The two dry compounds are a race-long condition, not a 20–95% pit window.
local gp={neutralization='vsc',mandatoryStops=1,pitWindowOpenPct=0,pitWindowClosePct=100,pitCompoundChange=true,
 pitTyres=true,pitFuel='plan',redFlagWork=true,redRestart='standing',rulesDrs=true,aiDrs=true,rulesDrsLaps=1}
local hybrid=copy(gp,{overtakeMode=true,overtakeModeBoostPct=2,rulesDrsLaps=0})
local sprint={mandatoryStops=0,pitCompoundChange=false}
add('F1',gp,'F1','gp',2025)
add('F1_2026',hybrid,'F1','gp',2026)
add('Sprint25',copy(gp,sprint),'F1','sq',2025,true)
add('Sprint26',copy(hybrid,sprint),'F1','sq',2026,true)
-- Gain simulé pour les voitures sans mode électrique reconnu (la FIA ne donne aucun pourcentage) : 2 % en 2026, 3 % en
-- 2027, comme la 2.1.0 (décision du pilote du 21 déc., soir).
add('F1_2027',copy(hybrid,{overtakeModeBoostPct=3}),'F1','gp',2027)
local early={neutralization='local',noMoveBraking=false,safetyCarEscalation=false,mandatoryStops=0,
 pitCompoundChange=false,pitFuel='plan',rulesDrs=false,aiDrs=false,redFlagWork=false,redRestart='standing'}
-- 2.2.0 (correction) : une seule époque 1993-2006 avec ravitaillement, comme en 2.1.0 (tableau du pilote du 14 déc.).
local nineties=copy(early,{neutralization='sc',safetyCarEscalation=true,noMoveBraking=true,redFlagWork=true,pitFuel='refuel'})
local dry=copy(gp,{neutralization='sc',rulesDrs=false,aiDrs=false})
add('F1_1950',early,'F1',nil,1950)
add('F1_1993',nineties,'F1',nil,1993)
-- FIA 2007, 2010 et 2011, art. 42.5 : une course suspendue repart derrière la voiture de sécurité (décision du 21 déc.).
add('F1_2007',copy(dry,{pitFuel='refuel',redRestart='rolling'}),'F1','knockout',2007)
add('F1_2010',copy(dry,{redRestart='rolling'}),'F1','knockout',2010)
add('F1_2011',copy(gp,{neutralization='sc',rulesDrsLaps=2,redRestart='rolling'}),'F1','knockout',2011)
add('F1_2015',copy(gp,{rulesDrsLaps=2,redRestart='rolling'}),'F1','knockout',2015)
add('F1_2018',copy(gp,{rulesDrsLaps=2}),'F1','gp',2018)
add('F1_2024',gp,'F1','gp',2024)

local gt={predictableSlowClass=true,neutralization='fcy',fcySpeedKmh=80,fcyDeltaPct=150,pitWindowOpenPct=0,pitWindowClosePct=100,
 mandatoryStops=0,pitFuel='refuel',rulesDrs=false,aiDrs=false,pitTyres=true,pitRepair=true,
 proAmEnabled=true,redRestart='rolling'}
-- 2.2.0 (correction) : GT et Endurance gardent exactement leurs valeurs de la 2.1.0 (BoP, fenêtre 42-58 %, relais de
-- 50 min en endurance, ravitaillement) et aucune série : ni fermeture des stands au tour (WEC), ni
-- équipages, ni fenêtre SRO à l'entrée (comme en 2.1.0) ; leur format de qualification reste sur choix du joueur. Seuls
-- les jeux ajoutés (GT Endurance, Macau, Le Mans) partent des valeurs et séries de Codex.
add('GT',{neutralization='fcy',fcySpeedKmh=80,fcyDeltaPct=150,mandatoryStops=1,pitWindowOpenPct=42,pitWindowClosePct=58,bopEnabled=true,proAmEnabled=true,pitFuel='plan'},nil,'sroSprint',2026)
add('GT_Endurance',gt,'GT','sroEndurance',2026)
add('Macau',copy(gt,{pitFuel='plan',proAmEnabled=false}),'GT','macau',2026)
local wec={neutralization='fcy',fcySpeedKmh=80,fcyDeltaPct=150,slowZoneKmh=80,yellowSpeedKmh=80,maxStintMin=50,pitsClosed='pitFcySc',bopEnabled=true,proAmEnabled=true,predictableSlowClass=true,pitFuel='refuel',pitTyres=true,pitRepair=true}
add('Endurance',wec,nil,'wec',2026)
add('LeMans',wec,'WEC','lemans',2026)
M.families={
 {id='base',sets={'base'}},
 {id='F1',sets={'F1','F1_2026','Sprint25','Sprint26','F1_2027','F1_2024','F1_2018','F1_2015','F1_2011','F1_2010','F1_2007','F1_1993','F1_1950'},
  years={'2025','2026','SQ 25','SQ 26','2027','2024','2018','2015','2011','2010','2007','1993','1950'},default='F1'},
 {id='GT',sets={'GT','GT_Endurance','Macau'},years={'Sprint','Endurance','Macau'},default='GT'},
 {id='Endurance',sets={'Endurance','LeMans'},years={'WEC','Le Mans'},default='Endurance'}
}

-- Course assez longue pour deux arrêts à Monaco (décision du pilote du 22 déc. : un seul sous K.monacoMinLaps tours) ; course
-- au temps : tours estimés à K.monacoPace m/s.
local function monacoLong(frame)
 local K=require('src/config').K
 if (frame.sessionLaps or 0)>0 and not frame.timedRace then return frame.sessionLaps>=K.monacoMinLaps end
 local minutes,length=frame.sessionMinutes or 0,frame.length or 0
 return minutes<=0 or length<=0 or minutes*60*K.monacoPace/length>=K.monacoMinLaps
end
function M.monaco(track)
 local id=(type(track)=='string' and track or ''):lower()
 return id:find('monaco',1,true)~=nil or id:find('monte_carlo',1,true)~=nil or id:find('montecarlo',1,true)~=nil
end

-- category : règlement choisi ou, pour des réglages de la 2.1.0 sans identifiant, celui reconnu par ses valeurs.
function M.runtime(run,profile,g,frame,category)
 local code=run.sport
 local spec=M.info[code]
 local like=spec or M.info[category or '']
 run.series=spec and spec.series or nil
 run.format=profile=='Q' and run.qualiFormat==true and spec and spec.format or nil
 -- FIA WEC 14.5.1, SRO 39.4, Coupe du monde GT 41.1 : 80 km/h fixes sous FCY (décision du pilote du 21 déc., soir).
 run.fcyLimit=like and like.fcy80 and run.fcySpeedKmh or nil
 -- F1 2010 et 2011 : aucun dédoublement des attardés sous voiture de sécurité dans le règlement (il revient en 2012).
 run.noUnlap=code=='F1_2010' or code=='F1_2011' or category=='F1_2010'
 -- SRO 118.5 (format A) : deux arrêts obligatoires dans une course d'endurance de trois heures ou plus.
 if code=='GT_Endurance' and profile=='C' and run.section_rules and not (g and g.mandatoryManual) then
  run.mandatoryStops=frame and (frame.sessionLaps or 0)==0 and (frame.sessionMinutes or 0)>=170 and 2 or 0
 end
 run.noRefuel=spec~=nil and spec.singleFuel and run.pitFuel=='plan'
 run.tyreRule=spec~=nil and spec.series=='F1' and run.pitCompoundChange and run.mandatoryStops==1
 run.monacoSets=profile=='C' and code=='F1' and run.tyreRule and frame~=nil and M.monaco(frame.track) and monacoLong(frame) and not (g and g.mandatoryManual)
  -- Fenêtre changée par le joueur ou imposée par CSP : la règle des gommes est éteinte, donc jamais deux arrêts exigés.
  and run.pitWindowOpenPct==0 and run.pitWindowClosePct==100 and not ((frame.pitWindowStart or 0)>0 and (frame.pitWindowEnd or 0)>frame.pitWindowStart)
 if run.monacoSets then run.mandatoryStops=2 end
end
return M
