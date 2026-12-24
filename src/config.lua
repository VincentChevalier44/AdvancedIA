local U=require('src/util')
local Sport=require('src/regulations')
local M={version=3,release='Beta 2.2.0',profiles={'J','P','Q','C','H'},schema={},sections={'general','yield','blue','flash','overtake','lateral','human','start','accidents','rules','endurance','weather','traffic','globals','lights','strategy','sanctions'}}
local sectionKeys={}
for _,group in ipairs(M.sections) do sectionKeys[group]='section_'..group end
M.globalRuntimeKeys={'overrideAwareness','useGripBoost','useBrakeAssist','useSlideAssist','gripPerLevelPct','occLatMin','occLatMax','occMargin','occSpeedGain','seed','levelMode','debugLog'}
-- Préréglages : chaque onglet qui agit dans la session est coché. Départ n'agit qu'en course, Espacement qu'en
-- journée circuit ; la cession ordinaire est sans objet en course, les drapeaux bleus par tours hors course.
-- Les options physiques globales restent désactivées.
local presetSections={
 Nordschleife={general=true,yield=true,flash=true,overtake=true,lateral=true,human=true,accidents=true,rules=true,endurance=true,weather=true,traffic=true,lights=true},
 -- Beta 1.59 : Journée circuit (tout circuit sauf la Nordschleife), mêmes onglets que la Nordschleife.
 Circuit={general=true,yield=true,flash=true,overtake=true,lateral=true,human=true,accidents=true,rules=true,endurance=true,weather=true,traffic=true,lights=true},
 Qualifications={general=true,yield=true,flash=true,overtake=true,lateral=true,human=true,accidents=true,rules=true,endurance=true,weather=true,lights=true,sanctions=true},
 -- Essais : mêmes onglets que les qualifications, sessions d'essais seules ou de week-end.
 Essais={general=true,yield=true,flash=true,overtake=true,lateral=true,human=true,accidents=true,rules=true,endurance=true,weather=true,lights=true,sanctions=true},
 Course={general=true,blue=true,flash=true,overtake=true,lateral=true,human=true,start=true,accidents=true,rules=true,endurance=true,weather=true,lights=true,strategy=true,sanctions=true}}
-- Valeurs propres à un préréglage, au-delà des valeurs par défaut du profil. Multi-classes partout : sans écart
-- d'allure d'au moins classGapPct, une grille d'une seule classe reste une seule classe.
local presetValues={
 -- Beta 1.62 (décision 7 du pilote) : « Realistic race » avec les options de course pertinentes (aide au dépassement,
 -- conscience de l'arrière, sanctions des IA, départs réalistes, personnalités dynamiques, pilotage fin, rythme selon
 -- l'usure, stratégie avancée) ; départ arrêté (raceStart) et vos contacts (sanPlayerContact) jamais imposés.
 -- Beta 1.62 (choix du pilote, 12 novembre) : options pertinentes dans chaque préréglage. Partout : pilotage fin,
 -- personnalités dynamiques, rythme selon l'usure, conscience de l'arrière (sauf l'aide au dépassement hors course), météo en
 -- direct. Essais et qualifications : arrêt pour dégâts, vrais passages (qualiRuns). Course : arrêt pour dégâts, stratégies
 -- de départ variées. Journée circuit : pas d'arrêt pour dégâts (sans effet en profil J) ni de nuance des classes
 -- (onglet Drapeaux bleus sans objet hors course). Jamais imposés : mémoire des circuits, départ lancé ou formation, vos contacts.
 -- Journée circuit (règles du pilote) : tour de chauffe progressif après la sortie des stands (outLapEnabled).
 -- 2.2.0 (décisions du pilote du 24 décembre, questionnaire) : Qualifications : format officiel du règlement choisi (qualiFormat), sans effet avec les
 -- règles de base. Course réaliste et Endurance en course : lignes alternatives (altLines ; à Monza, cinq courses : 28 dépassements contre 23, pas plus de
 -- contacts). Rythme réaliste : jamais allumé par un préréglage (LOCK_REALISTIC_PACE_OFF_220A).
 Nordschleife={aiTurnSignals=true,multiClass=true,outLapEnabled=true,fineInputs=true,dynamicPersona=true,wearPace=true,rearAwareness=true,weatherLive=true},Qualifications={aiTurnSignals=true,multiClass=true,fineInputs=true,dynamicPersona=true,wearPace=true,rearAwareness=true,weatherLive=true,damagePit=true,qualiRuns=true,qualiFormat=true},
 Course={aiTurnSignals=true,multiClass=true,overtakeSide='auto',passAid=true,rearAwareness=true,sanContact=true,startRealism=true,dynamicPersona=true,fineInputs=true,wearPace=true,strategySmart=true,weatherLive=true,damagePit=true,strategyStartVariety=true,altLines=true},
 -- Beta 1.59 : Journée circuit : appels de phares plus rares et moins insistants (valeurs de la course).
 -- Relecture d'ensemble 1.62 : biais de ligne coupé, sans effet quand le plus lent garde sa ligne.
 -- Beta 1.62 (décision 1 du pilote) : journée circuit hors Nordschleife : le plus lent garde sa ligne (yieldSide='line').
 Circuit={aiTurnSignals=true,multiClass=true,yieldSide='line',laneBiasEnabled=false,overtakeSide='auto',flashRange=150,flashMinAdvantage=15,outLapEnabled=true,fineInputs=true,dynamicPersona=true,wearPace=true,rearAwareness=true,weatherLive=true},
 Essais={aiTurnSignals=true,multiClass=true,levelPct=97,aggressionPct=40,paceSpreadPct=6,lapseEnabled=true,overtakeChain=true,fineInputs=true,dynamicPersona=true,wearPace=true,rearAwareness=true,weatherLive=true,damagePit=true,qualiRuns=true}}
-- Version 1.2.0 des préréglages intégrés, figée : un profil resté identique est mis à jour une seule fois.
local legacySections={
 Nordschleife={general=true,yield=true,flash=true,overtake=true,lateral=true,human=true,start=true,weather=true,traffic=true},
 Qualifications={general=true,yield=true,flash=true,overtake=true,lateral=true,human=true,start=true,weather=true},
 Essais={general=true,yield=true,flash=true,overtake=true,lateral=true,human=true,start=true,weather=true},
 Course={general=true,blue=true,flash=true,overtake=true,lateral=true,human=true,start=true,weather=true}}
local legacyGroups={general=true,yield=true,blue=true,flash=true,overtake=true,lateral=true,human=true,start=true,endurance=true,weather=true,traffic=true,globals=true}
local legacyCandidates={J={'Nordschleife','Endurance'},P={'Essais'},Q={'Qualifications'},C={'Course','Endurance'}}
-- Règles de course : valeurs par catégorie, appliquées ensemble aux profils Essais, Qualifications et Course.
M.ruleCategories=Sport.list
M.ruleFamilies=Sport.families
M.ruleProfiles={'P','Q','C'}
-- Valeurs tirées des règlements (F1 2025 et 2026, WEC 2026, GT World Challenge 2026) : double jaune au temps de secteur
-- +15 % (F1, défaut de toutes les catégories) ; FCY réelle à 80 km/h fixes, rendue par un delta +150 % (du même ordre
-- sur la plupart des circuits) ; Slow Zone d'endurance à 80 km/h ; stands fermés sous FCY (GT et WEC) et pendant trois
-- tours de voiture de sécurité (WEC 2026, art. 14.5) ; stands ouverts sous FCY en GT World Challenge (SRO 2026, art. 39.4 :
-- seule la FCY courte les ferme) ; arrêt GT Sprint entre 25 et 35 min sur 60, sans temps minimal ; F1 avec fenêtre
-- de 20 à 95 % de la course, pneus changés sous drapeau rouge ; F1 2025 avec DRS ; F1 2026 avec Overtake Mode
-- et aileron mobile sans attente (pluie et drapeaux le coupent toujours). Ravitaillement interdit en F1 (depuis 2010) et en
-- GT World Challenge Sprint : plein prévu au départ ; autorisé en endurance (WEC) : ravitaillement à l'arrêt,
-- libre au fil de la course (fin de relais, réservoir), pneus neufs et réparations à chaque arrêt (Beta 1.20). Voiture de
-- sécurité en escalade : VSC, FCY ou zone jaune d'abord, voiture de sécurité si l'incident s'aggrave, comme le fait la
-- direction de course ; activée par défaut en course avec tous les jeux de règles (Beta 1.19).
local legacyRules24={
 base={},
 F1={neutralization='vsc',mandatoryStops=1,pitWindowOpenPct=20,pitWindowClosePct=95,pitCompoundChange=true,redFlagWork=true,pitFuel='plan',redRestart='standing'},
 F1_2026={neutralization='vsc',mandatoryStops=1,pitWindowOpenPct=20,pitWindowClosePct=95,pitCompoundChange=true,redFlagWork=true,overtakeMode=true,rulesDrsLaps=0,pitFuel='plan',redRestart='standing'},
 -- Époques de la F1 (14 déc. 2026, tableau et questionnaires du pilote, partenariat The Race Project) ; F1 = 2015-2025
 -- (règlement 2025), F1_2026 = 2026 et après. 1950-1992 (une seule époque : ravitaillement interdit de 1984 à 1993, les
 -- réglages seraient ceux de 1950-1981) : drapeaux jaunes seulement (ni VSC ni voiture de sécurité), trajectoire libre au
 -- freinage, aucun arrêt imposé, plein au départ, ni DRS ni Overtake Mode, aucune intervention sous drapeau rouge,
 -- relance arrêtée. 1993-2006 : voiture de sécurité directe (pas de VSC), pas de changement de trajectoire au freinage,
 -- aucun arrêt imposé, ravitaillement, pneus changés sous drapeau rouge, relance arrêtée. 2007-2009 : de même, avec un
 -- arrêt et changement de composé sec (deux types de gommes, fenêtre 20-95 %). 2010-2014 : voiture de sécurité directe,
 -- un arrêt avec changement de composé sec (fenêtre 20-95 %, comme 2015-2025), plein au départ, DRS après deux tours du
 -- leader, relance lancée derrière la voiture de sécurité. Clés absentes : défaut du profil (stands ouverts sous
 -- neutralisation, dépassement permis à la ligne). Deux époques ne doivent jamais avoir les mêmes valeurs (hors
 -- interrupteurs) : le jeu actif ne serait plus reconnu.
 F1_1950={noMoveBraking=false,neutralization='local',safetyCarEscalation=false,mandatoryStops=0,pitCompoundChange=false,pitFuel='plan',rulesDrs=false,aiDrs=false,redFlagWork=false,redRestart='standing'},
 F1_1993={neutralization='sc',mandatoryStops=0,pitCompoundChange=false,pitFuel='refuel',rulesDrs=false,aiDrs=false,redFlagWork=true,redRestart='standing'},
 F1_2007={neutralization='sc',mandatoryStops=1,pitWindowOpenPct=20,pitWindowClosePct=95,pitTyres=true,pitCompoundChange=true,pitFuel='refuel',rulesDrs=false,aiDrs=false,redFlagWork=true,redRestart='standing'},
 F1_2010={neutralization='sc',mandatoryStops=1,pitWindowOpenPct=20,pitWindowClosePct=95,pitTyres=true,pitCompoundChange=true,pitFuel='plan',rulesDrsLaps=2,redFlagWork=true,redRestart='rolling'},
 -- 2027 (tableau du pilote du 14 déc.) : comme 2026, gain de l'Overtake Mode porté à 3 % (moteur thermique 420 kW,
 -- électrique 300 kW hors dépassement : écart plus marqué en dépassement) ; ce gain le distingue de 2026.
 F1_2027={neutralization='vsc',mandatoryStops=1,pitWindowOpenPct=20,pitWindowClosePct=95,pitCompoundChange=true,redFlagWork=true,overtakeMode=true,overtakeModeBoostPct=3,rulesDrsLaps=0,pitFuel='plan',redRestart='standing'},
 GT={neutralization='fcy',fcyDeltaPct=150,mandatoryStops=1,pitWindowOpenPct=42,pitWindowClosePct=58,bopEnabled=true,proAmEnabled=true,pitFuel='plan'},
 Endurance={neutralization='fcy',fcyDeltaPct=150,slowZoneKmh=80,yellowSpeedKmh=80,maxStintMin=50,pitsClosed='pitFcySc',bopEnabled=true,proAmEnabled=true,predictableSlowClass=true,pitFuel='refuel',pitTyres=true,pitRepair=true}}
-- Préréglage intégré recommandé de chaque profil. Beta 1.52 (relecture) : appliqué à chaque nouvelle session détectée
-- (préréglage de la session, Beta 1.51, M.sessionPreset) ; préréglage de la session coupé : une seule fois, à un profil
-- jamais réglé, lorsque la détection l'active.
-- Relecture du 14 déc. 2026 (constat majeur) : époques F1 sans arrêt obligatoire (1950-1992, 1993-2006) : la règle de
-- la distance (M.distanceDefault, un arrêt au-delà de K.sprintMaxKm) ne leur en impose jamais ; l'interrupteur du
-- pilote garde la main (mandatoryManual). Reconnues sans les interrupteurs, comme dans l'onglet.
M.rulePresets=Sport.presets
-- 2.2.0 (correction de la version de Codex) : seuls les règlements F1 (apport FIA : arrêt et deux gommes selon la saison,
-- jamais selon la distance) échappent à la règle de la distance ; GT, Endurance, base et règles personnalisées gardent
-- le comportement de la 2.1.0 (LOCK_MANDATORY_DEFAULT_BY_DISTANCE_203).
M.ruleNoDistanceStop={}
for id,info in pairs(Sport.info) do if info.series=='F1' then M.ruleNoDistanceStop[id]=true end end
-- Décision du pilote du 21 déc. (soir), règles alignées sur les textes : WEC, Le Mans et Coupe du monde GT n'imposent aucun
-- arrêt ; GT Endurance en impose deux en trois heures (src/regulations.lua). GT Sprint et base gardent la distance.
for _,id in ipairs({'Endurance','LeMans','Macau','GT_Endurance'}) do M.ruleNoDistanceStop[id]=true end
-- 2.2.0 : jeux de la 2.1.0 enregistrés sans identifiant : exemptions de l'arrêt selon la distance de la 2.1.0.
local noDistance210={F1_1950=true,F1_1993=true,Endurance=true}
M.recommended={J='Nordschleife',P='Essais',Q='Qualifications',C='Course'}
-- Réglages qui comptent quelque chose (réactions, voitures, arrêts) : valeurs entières.
M.integerKeys={flashMaxReactors=true,redFlagCars=true,mandatoryStops=true,penaltySeconds=true,penaltyDisqualify=true,rulesDrsLaps=true,sanTrackWarnings=true,sanServeLaps=true,finalLaps=true,sanEscalationStep=true,sanEscalationMax=true}
-- Réglages des pénalités (jamais en journée circuit) et de la surcouche Endurance (journée circuit et course).
M.penaltyKeys={playerPenalties=true,deltaTolerance=true,penaltySeconds=true,penaltyDisqualify=true,aiPenalties=true}
M.overlayKeys={enduranceOverlay=true,stintLevelSwing=true,stintDegradationPct=true}
-- Réglages sans effet dans un profil : masqués dans l'interface et ramenés à leur valeur par défaut (pénalités en
-- journée circuit, surcouche Endurance en essais et en qualifications).
-- Sessions hors week-end de course (journée circuit, hotlap) : ni pénalités, ni règles de championnat.
function M.solo(profile) return profile=='J' or profile=='H' end
-- Répartition des IA (Beta 1.26) : ni en course ni en hotlap ; portée d'AI flood de CSP en journée circuit seulement.
-- Beta 1.52 (relecture) : sorties des stands étalées comprises (src/traffic.lua, M.mode : jamais en course ni en hotlap).
M.spawnKeys={pitExitSpread=true,spawnMode=true,spawnMinCars=true,spawnPitPct=true,spawnGapVariation=true,floodRangeKm=true}
-- Beta 1.42 (demande du pilote) : stratégie et pannes des IA, aspiration cassée et urgence des derniers tours en course
-- seulement ; sanctions des IA en essais, qualifications et course (hors course : tours invalidés et contresens seuls).
M.raceKeys={strategyEnabled=true,strategyTyreWearPct=true,strategyFuelMarginLaps=true,strategyUndercut=true,strategyRiskPct=true,strategySpreadPct=true,
 failuresEnabled=true,failureRate=true,failureLossPct=true,towBreakEnabled=true,towBreakRange=true,towBreakStraight=true,
 finalLapsEnabled=true,finalLaps=true,finalAggressionPct=true,finalDefensePct=true}
M.sanctionKeys={sanTrackLimits=true,sanTrackWarnings=true,sanCutPenalty=true,sanCutSeconds=true,sanJumpStart=true,sanPitSpeed=true,sanPitExit=true,
 sanProcedureKind=true,sanWrongWay=true,sanWrongWaySeconds=true,sanServeLaps=true,sanStopGoSeconds=true,sanTimeSeconds=true,sanUnservedTime=true,
 sanGiveBack=true,sanGiveBackSeconds=true,sanMessages=true,
 -- Beta 1.56 (décision du pilote) : limites de piste du joueur, pénalités croissantes, rapport de course (tous coupés par défaut).
 sanPlayerTrackLimits=true,sanPlayerSession=true,sanPlayerPenalty=true,sanEscalation=true,sanEscalationStep=true,sanEscalationMax=true,sanReport=true}
M.sanctionRaceKeys={sanTrackWarnings=true,sanCutPenalty=true,sanCutSeconds=true,sanJumpStart=true,sanPitSpeed=true,sanPitExit=true,sanProcedureKind=true,
 sanServeLaps=true,sanStopGoSeconds=true,sanTimeSeconds=true,sanUnservedTime=true,sanGiveBack=true,sanGiveBackSeconds=true,
 sanPlayerPenalty=true,sanEscalation=true,sanEscalationStep=true,sanEscalationMax=true,sanReport=true}
-- Beta 1.56 : vos sorties en essais et qualifications, masqué en course.
M.sanctionPracticeKeys={sanPlayerSession=true}
-- Interrupteurs des sanctions : tous coupés quand la section est décochée.
M.sanctionSwitches={'sanTrackLimits','sanCutPenalty','sanJumpStart','sanPitSpeed','sanPitExit','sanWrongWay','sanUnservedTime','sanGiveBack','sanMessages','sanPlayerTrackLimits','sanEscalation','sanReport'}
function M.hidden(profile,key) return M.solo(profile) and (M.penaltyKeys[key] or M.sanctionKeys[key]) or profile~='C' and (M.raceKeys[key] or M.sanctionRaceKeys[key] or M.raceOnlyKeys[key]) or (profile=='P' or profile=='Q' or profile=='H') and M.overlayKeys[key] or (profile=='C' or profile=='H') and M.spawnKeys[key] or key=='floodRangeKm' and profile~='J' or key=='qualiTraffic' and profile~='P' and profile~='Q' or key=='qualiRuns' and profile~='P' and profile~='Q' or key=='qualiFormat' and profile~='Q' or key=='qualiCoolLaps' and profile~='Q' or profile=='C' and M.sanctionPracticeKeys[key] or key=='damagePit' and M.solo(profile) or false end
-- Préférences du pilote (panneau, messages, drapeau du HUD, DRS) : conservées au chargement d'un préréglage intégré.
M.preferenceKeys={'flagPanel','yellowHud','yellowMessage','pitMessage','drsAssist','drsBeepVolume','deltaBeeps'}
-- Clés ajoutées depuis la 1.3.0 (préréglages personnels antérieurs et préréglages intégrés 1.2.0).
local newKeys={}
-- Relecture 1.59 : lecture seule pour les tests (clés absentes des anciens préréglages intégrés).
function M.isNewKey(key) return newKeys[key]==true end
local function add(group,key,label,lo,hi,j,q,c,choices)
  -- Profil Essais (P) : valeurs préparées des qualifications.
  -- Profil Hotlap (H) : valeurs de la journée circuit (aucune IA dans ces sessions).
  M.schema[#M.schema+1]={group=group,sectionKey=sectionKeys[group],key=key,label=label,min=lo,max=hi,defaults={J=j,P=q,Q=q,C=c,H=j},choices=choices}
  if newKeys.open then newKeys[key]=true end
end
local function n(g,k,l,a,b,j,q,c) add(g,k,l,a,b,j,q,c) end
local function b(g,k,l,j,q,c) add(g,k,l,nil,nil,j,q,c) end
local function e(g,k,l,j,q,c,opts) add(g,k,l,nil,nil,j,q,c,opts) end
n('general','levelPct','Niveau (%)',40,110,95,100,100)
newKeys.realisticPace=true
b('general','realisticPace','Rythme réaliste, sans bonus automatique',false,false,false)
-- These tiers affect only the pace of the selected session. Human error,
-- risk appetite, individual overrides and sporting rules are independent.
M.difficulty={C={{97,4},{102,2},{105,2}},Q={{97,4},{102,2},{105,2}},P={{94,5},{99,4},{102,3}}}
function M.difficultyIndex(profile,p)
 local tiers=M.difficulty[profile]
 if tiers and p.section_general and p.realisticPace then
  for i,t in ipairs(tiers) do if p.levelPct==t[1] and p.paceSpreadPct==t[2] then return i end end
 end
 return 0
end
function M.setDifficulty(profile,p,g,index)
 local tier=M.difficulty[profile] and M.difficulty[profile][index]
 if not tier then return false end
 p.levelPct,p.paceSpreadPct=tier[1],tier[2]
 p.section_general,p.realisticPace,p.configured=true,true,true
 for _,k in ipairs({'levelPct','paceSpreadPct','section_general','realisticPace'}) do M.retouch(g,profile,k) end
 return true
end
function M.levelFactor(p)
 return p and p.realisticPace and 1 or M.K.levelLift
end
n('general','aggressionPct','Agressivité (%)',0,105,55,45,80)
n('general','caution','Prudence',0.5,8,1.6,2.2,1.2)
n('general','brakeZonePct','Zone de freinage émulée (%)',50,150,100,100,100)
n('general','paceSpreadPct','Dispersion du niveau (%)',0,20,8,3,2)
n('general','aggrSpreadPct','Dispersion d’agressivité (%)',0,30,12,8,10)
n('general','cautSpreadPct','Dispersion de prudence (%)',0,30,12,8,8)
newKeys.open=true
n('general','pitExitSpread','Sorties des stands étalées, essais et qualifications (s par IA, 0 = libre)',0,30,0,10,0)
-- Beta 1.26 (demande du pilote) : répartition des IA en début de session, à partir de spawnMinCars IA : sur tout le
-- circuit (défaut en journée circuit), sorties des stands étalées (défaut en essais et qualifications) ou laissée au
-- jeu ; jamais en course (départ sur la grille). Portée d'AI flood de CSP en journée circuit, sous le seuil.
e('general','spawnMode','Répartition des IA en début de session','track','pits','native',{'native','pits','track'})
n('general','spawnMinCars','Répartir à partir de (IA)',2,60,10,10,10)
n('general','spawnPitPct','IA laissées aux stands au départ (%)',0,50,25,25,25)
n('general','spawnGapVariation','Variation des écarts au départ (%)',0,100,100,100,100)
n('general','floodRangeKm','Portée d’AI flood de CSP, sous le seuil (km)',1,5,1,1,1)
newKeys.open=nil
b('yield','yieldEnabled','Cession ordinaire',true,true,false)
-- Beta 1.64 (décision du pilote du 14 novembre) : clignotants des IA (src/signals.lua).
newKeys.open=true
-- 2.2.0 (décision du pilote du 22 décembre) : allumé par défaut seulement si les courses en jeu, avec et sans, le prouvent.
b('lateral','altLines','Lignes alternatives',false,false,false)
b('lateral','aiTurnSignals','Clignotants des IA',true,true,true)
newKeys.open=nil
-- Beta 1.62 (décision 1 du pilote, pour R1) : « line » : le plus lent garde sa ligne et lève le pied, le plus rapide se décale.
e('yield','yieldSide','Côté de cession','right','right','right',{'left','right','auto','line'})
n('yield','yieldOffset','Décalage de cession',0.2,0.95,0.65,0.8,0.6)
n('yield','yieldDetectBehind','Détection arrière (m)',30,400,100,200,80)
n('yield','yieldBehindMargin','Avantage du suiveur (km/h)',1,30,6,4,6)
n('yield','yieldHorizon','Horizon arrière (s)',3,30,10,12,8)
n('yield','confirmTime','Confirmation (s)',0.1,2,0.6,0.4,0.5)
n('yield','yieldHoldMin','Maintien minimal (s)',0.3,5,1,1,1)
n('yield','yieldHoldAfterMin','Maintien après passage min. (s)',0.2,6,0.8,0.6,0.8)
n('yield','yieldHoldAfterMax','Maintien après passage max. (s)',0.2,6,2.2,1.6,1.8)
n('yield','yieldSlowdownPct','Ralentissement en cession (%)',0,20,6,8,6)
n('yield','inviteSlowdownPct','Invitation supplémentaire (%)',0,25,10,10,10)
n('yield','yieldMaxHold','Durée maximale de cession (s)',8,60,25,25,25)
-- Beta 1.51 (demande du pilote) : essais et qualifications, priorité aux voitures en tour lancé (src/quali.lua).
b('yield','qualiTraffic','Essais et qualifications : priorité aux tours lancés',false,true,false)
-- Beta 1.51 : qualifications, tours de refroidissement des IA entre deux séries de tours lancés (comme en F1).
b('yield','qualiCoolLaps','Qualifications : tours de refroidissement des IA',false,true,false)
M.schema[#M.schema].defaults.P=false
-- Beta 1.59 (décision du pilote) : vrais passages en piste des IA en essais et qualifications (src/runs.lua), coupé.
newKeys.open=true
b('yield','qualiRuns','Essais et qualifications : vrais passages en piste des IA',false,false,false)
-- 2.2.0: the official qualifying format of the chosen rule set (Q1/Q2/Q3, SQ, Hyperpole, SRO) runs only when the
-- player asks for it (owner's decisions of 21 Dec 2026), never because a rule set or a preset was picked.
newKeys.qualiFormat=true
b('yield','qualiFormat','Qualifications : format officiel du règlement (Q1/Q2/Q3, SQ, Hyperpole, SRO)',false,false,false)
newKeys.open=nil
b('yield','pressureEnabled','Réaction à la pression',true,true,false)
n('yield','pressureGap','Distance de pression (m)',5,30,15,15,15)
n('yield','pressureTime','Durée de pression (s)',1,15,4,3,4)
b('blue','blueFlagEnabled','Drapeaux bleus',false,true,true)
n('blue','blueFlagRange','Portée du drapeau bleu (m)',50,400,150,200,150)
e('blue','blueFlagSide','Côté sous drapeau bleu','auto','auto','auto',{'auto','left','right'})
e('flash','flashMode','Appels de phares','always','always','lapped',{'never','lapped','always'})
n('flash','flashRange','Portée des appels (m)',40,250,200,200,150)
n('flash','flashMinAdvantage','Avantage pour appel (km/h)',3,40,12,8,15)
n('flash','flashCloseAdvantage','Avantage à courte distance (km/h)',-10,15,-5,-5,6)
n('flash','flashRequestTTL','Durée d’une demande (s)',3,20,8,8,8)
n('flash','flashObliviousPct','Inattention au premier appel (%)',0,40,10,5,10)
n('flash','flashMaxReactors','Nombre de réactions',1,3,3,3,3)
b('flash','hornEnabled','Klaxon en complément',false,false,false)
newKeys.open=true
b('flash','aiFlashEnabled','Appels de phares entre IA',true,true,true)
newKeys.open=nil
b('overtake','overtakeEnabled','Dépassements',true,true,true)
e('overtake','overtakeSide','Côté de dépassement','left','left','left',{'opposite','auto','left','right'})
n('overtake','overtakeOffset','Décalage de dépassement',0.2,0.95,0.7,0.65,0.6)
n('overtake','overtakeDetectAhead','Détection avant (m)',20,200,60,50,50)
n('overtake','overtakeAheadMargin','Avantage pour dépasser (km/h)',1,30,8,10,3)
n('overtake','overtakeHorizon','Horizon avant (s)',2,20,6,6,6)
n('overtake','overtakeClearMargin','Marge après dépassement (m)',8,40,18,20,10)
n('overtake','overtakeRestTime','Repos après dépassement (s)',0,10,2,3,1)
b('overtake','overtakeChain','Enchaîner les dépassements',true,false,true)
n('overtake','stuckTime','Confirmation de retenue (s)',0.5,10,2,3,1.2)
n('overtake','stuckPaceRatio','Seuil d’allure retenue',0.8,0.99,0.93,0.93,0.95)
n('overtake','pullOutGapBase','Distance de déboîtement (m)',4,15,8,8,8)
n('overtake','pullOutGapPerMps','Gain de déboîtement (s)',0,0.5,0.25,0.25,0.25)
b('overtake','slipstreamEnabled','Aspiration',true,true,true)
b('overtake','defenseEnabled','Défense',true,true,true)
n('overtake','defenseMaxOffset','Décalage maximal de défense',0.1,0.5,0.35,0.35,0.35)
n('overtake','defenseCooldown','Repos entre défenses (s)',2,30,8,8,8)
n('overtake','defenseTriggerGap','Distance de défense (m)',5,25,12,12,12)
-- Beta 1.42 (demande du pilote) : aspiration cassée en ligne droite, air sale derrière une voiture, urgence des derniers
-- tours. Course seulement pour l'aspiration et la fin de course (M.raceKeys).
newKeys.open=true
b('overtake','towBreakEnabled','Casser l’aspiration en ligne droite',false,false,true)
n('overtake','towBreakRange','Aspiration à casser : distance (m)',10,60,30,30,30)
n('overtake','towBreakStraight','Ligne droite minimale (m)',200,1500,400,400,400)
b('overtake','dirtyAirEnabled','Air sale derrière une voiture',false,true,true)
n('overtake','dirtyAirGap','Air sale : distance (m)',5,40,20,20,20)
n('overtake','dirtyAirLiftPct','Air sale : gaz relâchés en virage (%)',0,10,3,3,3)
b('overtake','finalLapsEnabled','Urgence des derniers tours',false,false,true)
n('overtake','finalLaps','Derniers tours concernés',1,10,3,3,3)
n('overtake','finalAggressionPct','Agressivité en plus (%)',0,50,15,15,15)
n('overtake','finalDefensePct','Défense renforcée (%)',0,100,40,40,40)
newKeys.open=nil
n('lateral','rampSpeed','Vitesse de déplacement latéral',0.1,1,0.3,0.3,0.45)
n('lateral','rampAccel','Accélération latérale',0.5,4,1.5,1.5,2)
n('lateral','lowPassTau','Lissage latéral (s)',0.05,1,0.25,0.25,0.2)
n('lateral','maxSideOffset','Décalage maximal',0.3,0.95,0.85,0.85,0.8)
n('lateral','cornerMin','Seuil de ligne droite',0,1,0.35,0.35,0.5)
n('lateral','cornerYawRef','Référence de rotation (rad/s)',0.2,1.2,0.5,0.5,0.5)
n('lateral','lateralCooldown','Repos entre directions (s)',0.3,5,1.2,1.2,1)
n('lateral','emergencyReleaseFactor','Facteur de relâchement',1,4,2,2,2)
n('human','reactMin','Réaction minimale (s)',0.1,2,0.25,0.2,0.2)
n('human','reactMax','Réaction maximale (s)',0.1,2,0.9,0.6,0.6)
n('human','awMin','Attention minimale (s)',0.2,5,0.6,0.4,0.4)
n('human','awMax','Attention maximale (s)',0.2,5,2,1.2,1.2)
n('human','paceDriftPct','Variation lente du rythme (%)',0,6,2,1,1)
n('human','personalLineJitter','Variation de trajectoire',0,0.15,0.05,0.03,0.02)
b('human','lapseEnabled','Petites baisses de concentration',true,false,false)
n('human','lapseIntervalMin','Intervalle minimal (s)',20,900,60,120,120)
n('human','lapseIntervalMax','Intervalle maximal (s)',20,900,300,600,600)
n('human','lapseDurMin','Durée minimale (s)',0.5,8,1.5,1,1)
n('human','lapseDurMax','Durée maximale (s)',0.5,8,3,2,2)
n('human','lapseDropMin','Perte minimale de rythme (%)',0,25,6,3,3)
n('human','lapseDropMax','Perte maximale de rythme (%)',0,25,12,7,7)
b('human','laneBiasEnabled','Ligne liée à l’allure',true,false,false)
n('human','laneBiasMax','Biais maximal de ligne',0,0.4,0.25,0.25,0.25)
newKeys.open=true
b('human','mistakesEnabled','Erreurs de pilotage des IA (blocages, patinage)',true,true,true)
n('human','mistakeRate','Erreurs : fréquence (par heure et par IA)',0,6,1,0.5,0.5)
newKeys.open=nil
n('start','startDelay','Attente au départ (s)',0,30,0,0,2)
n('start','startCautionMult','Prudence au départ',1,3,1,1,1.3)
n('start','startAggrMult','Agressivité au départ',0.2,1,1,1,0.8)
n('start','startRelax','Détente après départ (s)',2,30,12,12,25)
b('start','startLaneHold','Maintien de ligne au départ',false,false,false)
-- Beta 1.47 (idée du pilote) : premier tour attentif, en course, au départ et à chaque relance (src/firstlap.lua).
-- 2.0.6 (passe 32, décision du pilote du 30 novembre : départs plus réalistes sans lui) : coupé par défaut en course
-- aussi ; les points de freinage du premier tour sont appris quand même (K.firstLapLearnQuiet).
newKeys.open=true
b('start','firstLapCare','Premier tour attentif (départ et relances)',false,false,false)
newKeys.open=nil
-- Accidents : mêmes clés d'obstacle qu'en 1.2.0 (onglet Départ), pour un retour arrière sans perte.
b('accidents','obstacleEnabled','Évitement des voitures arrêtées ou accidentées',true,true,true)
n('accidents','obstacleSpeedKmh','Vitesse d’obstacle (km/h)',5,50,25,25,25)
n('accidents','obstacleDetect','Détection d’obstacle (m)',50,300,150,150,150)
n('accidents','obstacleLevelDrop','Réduction près d’obstacle (%)',0,50,25,25,25)
n('accidents','obstacleCautionMult','Prudence près d’obstacle',1,3,1.5,1.5,1.5)
newKeys.open=true
n('accidents','avoidOffset','Écart d’évitement',0.3,0.9,0.6,0.6,0.6)
b('accidents','contactRecovery','Récupération après contact',true,true,true)
b('accidents','incidentStop','Arrêt des IA accidentées',true,true,true)
n('accidents','incidentStopMin','Arrêt minimal (s)',1,15,3,3,3)
n('accidents','incidentStopMax','Arrêt maximal (s)',1,30,8,8,8)
n('accidents','rejoinGap','Piste libre derrière pour repartir (m)',30,300,120,120,120)
b('accidents','yellowEnabled','Drapeaux jaunes (zone d’incident)',true,true,true)
n('accidents','yellowBefore','Début de zone avant l’incident (m)',50,800,300,300,300)
n('accidents','yellowAfter','Fin de zone après l’incident (m)',0,300,50,50,50)
n('accidents','yellowHold','Maintien après dégagement (s)',0,60,10,10,10)
n('accidents','yellowDecel','Décélération d’approche (m/s²)',2,10,5,5,5)
n('accidents','zoneDeltaPct','Double jaune : temps de référence plus lent de (%)',5,200,15,15,15)
n('accidents','slowZoneKmh','Double jaune : Slow Zone à vitesse fixe (km/h, 0 = temps delta)',0,150,0,0,0)
n('accidents','yellowSpeedKmh','Double jaune : vitesse de repli, allure inconnue (km/h)',30,200,50,50,50)
b('accidents','yellowHud','Drapeau jaune natif d’AC sur le HUD',false,false,false)
b('accidents','flagPanel','Panneau de drapeaux AdvancedIA en conduite',true,true,true)
b('accidents','yellowMessage','Messages d’incident à l’écran',true,true,true)
b('accidents','deltaBeeps','Delta : bips sonores',true,true,true)
b('accidents','playerPenalties','Pénalités du joueur sous drapeau',false,true,true)
n('accidents','deltaTolerance','Delta : tolérance aux mini-secteurs (s)',0,1,0.5,0.5,0.5)
n('accidents','penaltySeconds','Pénalité : coupure des gaz (s)',2,15,5,5,5)
n('accidents','penaltyDisqualify','Infractions tolérées avant disqualification',1,20,5,5,5)
b('accidents','aiPenalties','Sanctions des IA sous drapeau',false,true,true)
-- Beta 1.59 (décision du pilote) : arrêt aux stands pour dégâts (course, essais, qualifications ; coupé par défaut).
-- Relecture 1.59 : déjà dans un bloc de clés nouvelles ouvert plus haut (un bloc imbriqué le refermait trop tôt).
b('accidents','damagePit','Arrêt aux stands pour dégâts',false,false,false)
b('rules','noMoveBraking','Pas de changement de trajectoire au freinage',true,true,true)
e('rules','neutralization','Neutralisation après un incident majeur','local','local','local',{'local','fcy','vsc','sc'})
n('rules','majorIncidentTime','Incident majeur : immobilisation en piste (s)',5,60,15,15,15)
n('rules','fcySpeedKmh','FCY : vitesse de repli, allure inconnue (km/h)',40,150,80,80,80)
n('rules','fcyDeltaPct','FCY : temps de référence plus lent de (%)',10,150,50,50,50)
n('rules','vscDeltaPct','VSC : temps de référence plus lent de (%)',10,80,30,30,30)
n('rules','neutralizationHold','Durée minimale de neutralisation (s)',10,180,30,30,30)
b('rules','safetyCarEscalation','Voiture de sécurité sur incident aggravé',false,true,true)
e('rules','restartOvertake','Dépassement permis après la relance','line','line','line',{'line','scIn'})
b('rules','redFlagEnabled','Drapeau rouge sur accident grave (essais, qualifications, course)',true,true,true)
n('rules','redFlagCars','Drapeau rouge : voitures immobilisées en piste',2,10,3,3,3)
n('rules','redFlagSpeedKmh','Drapeau rouge : vitesse de repli, allure inconnue (km/h)',40,150,80,80,80)
n('rules','redDeltaPct','Drapeau rouge : temps de référence plus lent de (%)',10,200,60,60,60)
n('rules','redFlagHold','Drapeau rouge : interruption minimale (s)',20,600,60,60,60)
b('rules','redFlagWork','Drapeau rouge : pneus changés aux stands (arrêt compté)',false,false,false)
e('rules','redRestart','Relance après drapeau rouge','rolling','rolling','rolling',{'rolling','standing'})
n('rules','mandatoryStops','Arrêt obligatoire en course',0,1,0,0,0)
n('rules','pitWindowOpenPct','Ouverture de la fenêtre (% de course)',0,95,25,25,25)
n('rules','pitWindowClosePct','Fermeture de la fenêtre (% de course)',5,100,75,75,75)
b('rules','pitTyres','Pneus neufs à chaque arrêt (règles d’arrêt actives)',true,true,true)
b('rules','pitRepair','Réparations à chaque arrêt en course (carrosserie, suspensions, moteur)',true,true,true)
b('rules','pitCompoundChange','Changer de composé sec (F1)',false,false,false)
n('rules','minPitTime','Temps d’arrêt minimal (s, 0 = libre)',0,120,0,0,0)
n('rules','maxStintMin','Relais maximal (min, 0 = libre)',0,240,0,0,0)
e('rules','pitFuel','Carburant aux arrêts forcés','refuel','refuel','refuel',{'refuel','plan','ac'})
e('rules','pitsClosed','Stands fermés sous neutralisation','open','open','open',{'open','pitFcy','pitFcySc'})
b('rules','pitMessage','Message d’ouverture de la fenêtre d’arrêt',true,true,true)
b('rules','overtakeMode','Overtake Mode (F1 2026, moins d’une seconde à la détection)',false,false,false)
n('rules','overtakeModeGap','Overtake Mode : écart de détection (s)',0.3,2,1,1,1)
n('rules','overtakeModeBoostPct','Overtake Mode : gain de niveau (%)',0,5,2,2,2)
b('rules','drsAssist','DRS du joueur : bip et panneau',true,true,true)
b('rules','rulesDrs','DRS : règles de course (pluie, drapeaux, départ, voiture de sécurité, drapeau rouge)',false,true,true)
n('rules','rulesDrsLaps','DRS : tours du leader avant activation (départ, voiture de sécurité, drapeau rouge)',0,5,1,1,1)
b('rules','aiDrs','DRS des IA : ouverture dans les zones',true,true,true)
n('rules','drsBeepVolume','Bips (DRS et delta) : volume (%)',25,400,200,200,200)
b('rules','bopEnabled','BoP : rythmes resserrés dans chaque classe',false,false,false)
n('rules','bopStrengthPct','BoP : correction maximale (%)',0,5,2,2,2)
b('rules','proAmEnabled','Grades Pro-Am (Bronze à Platinum)',false,false,false)
b('rules','predictableSlowClass','Classe lente : trajectoire prévisible',false,false,false)
newKeys.open=nil
b('endurance','enduranceOverlay','Surcouche Endurance',false,false,false)
b('endurance','multiClass','Multi-classes',false,false,false)
n('endurance','classGapPct','Écart entre classes (%)',3,25,8,8,8)
n('endurance','classYieldMargin','Avantage interclasse (km/h)',1,15,4,4,4)
n('endurance','stintLevelSwing','Variation entre relais (%)',0,8,3,3,3)
n('endurance','stintDegradationPct','Dégradation d’un relais (%)',0,5,1,1,1)
b('weather','weatherAdaptation','Adapter le rythme à la météo',true,true,true)
b('weather','weatherTyresEnabled','Gérer les pneus secs et pluie',true,true,true)
newKeys.open=true
b('weather','weatherMessage','Message à l’écran au changement de météo',true,true,true)
newKeys.open=nil
n('weather','rainGripBoostPct','Compensation pluie sans pneu pluie (%)',0,30,15,15,15)
-- Beta 1.42 (demande du pilote) : tour de sortie à pneus froids, blocages liés à l'usure des pneus en fin de relais.
newKeys.open=true
b('weather','outLapEnabled','Tour de sortie : chauffe des pneus',false,true,true)
n('weather','outLapLevelPct','Tour de sortie : niveau réduit de (%)',0,15,7,7,7)
b('weather','lockWearEnabled','Blocages liés à l’usure des pneus',false,true,true)
n('weather','lockWearGain','Blocages : gain en fin de relais',0,3,1.5,1.5,1.5)
n('weather','lockFlatSpotKm','Méplat : usure ajoutée par blocage (km)',0,5,1,1,1)
newKeys.open=nil
-- Panneaux lumineux du circuit (Beta 1.37, section propre, demande du pilote) : couleurs envoyées aux panneaux (le jaune
-- toujours), durée du vert, tenue avant une couleur moins importante. Les défauts redonnent la Beta 1.36 à l'identique.
-- Beta 1.52 (relecture) : lightsYellow est purement visuel, une case figée (toujours vraie, M.validate) qui montre que le
-- jaune est toujours envoyé ; gardée dans le schéma, déjà enregistrée dans les préréglages et leurs signatures.
newKeys.open=true
b('lights','lightsYellow','Jaune · drapeau jaune, voiture de sécurité, VSC, FCY',true,true,true)
b('lights','lightsRed','Rouge · drapeau rouge',true,true,true)
b('lights','lightsBlue','Bleu · drapeau bleu vers vous',true,true,true)
b('lights','lightsWhite','Blanc · véhicule très lent devant',true,true,true)
b('lights','lightsOrange','Orange · piste glissante',true,true,true)
b('lights','lightsGreen','Vert · fin de zone, de neutralisation et relance',true,true,true)
n('lights','lightsGreenTime','Durée du vert (s)',0,15,5,5,5)
n('lights','lightsHold','Délai avant une couleur moins importante (s)',0.5,5,1.5,1.5,1.5)
newKeys.open=nil
-- Beta 1.42 (demande du pilote) : stratégie individuelle des IA (course seulement) et sanctions des IA (essais,
-- qualifications et course), sections propres.
newKeys.open=true
b('strategy','strategyEnabled','Stratégie individuelle des arrêts aux stands',false,false,true)
n('strategy','strategyTyreWearPct','Usure des pneus avant l’arrêt (%)',10,95,30,30,30)
n('strategy','strategyFuelMarginLaps','Marge de carburant (tours)',0,3,1,1,1)
b('strategy','strategyUndercut','Undercut et overcut (réaction aux arrêts des rivaux)',false,false,true)
n('strategy','strategyRiskPct','Prise de risque moyenne (%)',0,100,50,50,50)
n('strategy','strategySpreadPct','Écart entre stratèges (%)',0,100,60,60,60)
b('strategy','failuresEnabled','Pannes mécaniques progressives',false,false,true)
n('strategy','failureRate','Pannes : fréquence (par heure et par IA)',0,2,0.05,0.05,0.05)
n('strategy','failureLossPct','Panne : perte de rythme maximale (%)',3,30,12,12,12)
-- Beta 1.59 (décision du pilote) : stratégies de départ variées (course, coupé par défaut).
-- Relecture 1.59 : déjà dans un bloc de clés nouvelles ouvert plus haut (un bloc imbriqué le refermait trop tôt).
b('strategy','strategyStartVariety','Stratégies de départ variées',false,false,false)
b('sanctions','sanTrackLimits','Limites de piste (au moins trois roues dehors)',false,true,true)
n('sanctions','sanTrackWarnings','Avertissements avant pénalité (course)',0,5,3,3,3)
b('sanctions','sanCutPenalty','Virage coupé avec gain de temps : coupure des gaz',false,false,true)
n('sanctions','sanCutSeconds','Coupure des gaz (s)',2,15,5,5,5)
b('sanctions','sanJumpStart','Faux départ',false,false,true)
b('sanctions','sanPitSpeed','Excès de vitesse dans les stands',false,false,true)
b('sanctions','sanPitExit','Ligne de sortie des stands franchie',false,false,true)
e('sanctions','sanProcedureKind','Pénalité des infractions de procédure','drive','drive','drive',{'drive','stopgo','time'})
b('sanctions','sanWrongWay','Contresens : drapeau noir',false,true,true)
n('sanctions','sanWrongWaySeconds','Contresens toléré (s)',2,15,5,5,5)
n('sanctions','sanServeLaps','Tours pour purger une pénalité (drapeau noir ensuite)',1,5,3,3,3)
n('sanctions','sanStopGoSeconds','Stop-and-go : arrêt (s)',5,30,10,10,10)
n('sanctions','sanTimeSeconds','Pénalité de temps (s)',1,30,5,5,5)
b('sanctions','sanUnservedTime','Pénalité non purgée ajoutée au résultat',false,false,true)
b('sanctions','sanGiveBack','Place à rendre après un dépassement hors piste',false,false,true)
n('sanctions','sanGiveBackSeconds','Délai pour rendre la place (s)',5,30,15,15,15)
b('sanctions','sanMessages','Annonces des sanctions des IA à l’écran',false,true,true)
-- Beta 1.56 (décision du pilote) : vos limites de piste gérées par l'app (mêmes règles que les IA, jamais votre voiture
-- pilotée), pénalités de limites de piste croissantes (IA et joueur), rapport de course en CSV. Tous coupés par défaut.
b('sanctions','sanPlayerTrackLimits','Vos limites de piste gérées par l’app',false,false,false)
e('sanctions','sanPlayerSession','Vos sorties en essais et qualifications','invalid','invalid','invalid',{'invalid','notice'})
e('sanctions','sanPlayerPenalty','Votre pénalité en course (limites de piste, contacts)','time','time','time',{'time','throttle'})
b('sanctions','sanEscalation','Pénalités croissantes en cas de récidive',false,false,false)
n('sanctions','sanEscalationStep','Hausse à chaque récidive (s)',1,30,5,5,5)
n('sanctions','sanEscalationMax','Pénalité maximale par sortie (s)',5,60,30,30,30)
b('sanctions','sanReport','Rapport de course (fichier CSV)',false,false,false)
-- Beta 1.60 (étape de base) : neuf réglages, tous coupés ou neutres dans tous les profils et tous les préréglages
-- intégrés ; clés nouvelles (anciens préréglages personnels : valeur par défaut). Voir M.pendingKeys en fin de fichier.
b('human','fineInputs','Pilotage plus fin (gaz progressifs, erreurs à la limite)',false,false,false)
b('human','dynamicPersona','Personnalités dynamiques (phase de course, fatigue, pression)',false,false,false)
b('lateral','rearAwareness','Conscience de l’arrière',false,false,false)
b('overtake','passAid','Aide au dépassement (le défenseur tient sa ligne)',false,false,false)
b('weather','wearPace','Rythme selon l’usure, la gomme et le carburant',false,false,false)
b('strategy','strategySmart','Stratégie avancée (temps perdu aux stands, piste libre, voiture de sécurité)',false,false,false)
e('start','raceStart','Départ de la course','standing','standing','standing',{'standing','formation','rolling'})
-- 2.1.0 (demande et décisions du pilote du 10 décembre) : départ des IA doux, normal (défaut) ou agressif, du feu vert au
-- premier freinage, départ arrêté seulement (src/config.lua M.startRush, M.startNormal, M.startSoft ; src/antics.lua ;
-- src/director.lua) ; section Départ décochée : rien (2.0.9, décision du pilote).
-- 2.0.9 (tests complets : l'ancienne paire open/nil ici fermait le bloc ouvert plus haut, sanctions et classes ne
-- comptaient plus comme nouvelles pour les préréglages 1.2.0) : déjà dans le bloc des clés nouvelles.
e('start','startStyle','Départ des IA','normal','normal','normal',{'soft','normal','aggressive'})
b('sanctions','sanContact','Collisions et drapeaux bleus : sanctions des IA',false,false,false)
b('sanctions','sanPlayerContact','Collisions : vous êtes jugé aussi',false,false,false)
-- Beta 1.61 (étape de base) : trois réglages de profil, coupés dans tous les profils et tous les préréglages intégrés ;
-- clés nouvelles. Le quatrième, trackMemory, est global (fin de fichier). Voir M.pendingKeys en fin de fichier.
b('blue','classNuance','Retardataires et classes : comportement nuancé',false,false,false)
b('start','startRealism','Départs réalistes (réactions, tour de formation, faux départs gradués)',false,false,false)
b('weather','weatherLive','Météo en direct (rythme progressif, pneus anticipés)',false,false,false)
newKeys.open=nil
n('traffic','trafficGapSeconds','Intervalle de base (s)',0.5,5,2.5,2.5,2.5)
n('traffic','trafficDensityGain','Distance ajoutée par IA (m)',0.5,5,2.8,2.8,2.8)
n('traffic','trafficVariation','Variation des espacements (%)',0,50,45,45,45)
n('traffic','trafficMaxReduction','Réduction maximale de vitesse (%)',2,20,14,14,14)
M.globalDefaults={schemaVersion=1,enabled=true,autoProfile=true,manualProfile='J',offsetSign=0,sideSign=0,
 overrideAwareness=false,levelMode='auto',useGripBoost=false,gripPerLevelPct=0.004,useBrakeAssist=true,useSlideAssist=true,
 flashField='',occLatMin=0.3,occLatMax=5.5,occMargin=6,occSpeedGain=0.8,seed=19731019,debugLog=false,loadedPreset='',builtinMarks='',presetBySession=true,presetsUsed=false,dataRevision=0,safetyCarModel='ferrari_458_s3',safetyCarPicked=false,journal=true,panelOpacity=86,panelShow='info',overlayX=-1,overlayY=-1,overlayScale=0.85,overlayLocked=true,overlayBackground='solid',overlayContent=100,overlayClickThrough=true,overlayHideReplay=true,overlayHidePits=false,trackLights=true,overlayEnabled=true,overlaySession=true,overlayExplain=true,overlayRecap=true,overlayNativeBox=true,overlayMessages=true,overlayBlockMessages=true,cspHideMessages=true,cspHideFlags=true,cspMessagesLost=false,floodBackup='',floodWritten='',panelInfoTime=0,windowCompacted=false,language='en',updateCheck=true}
M.globalBounds={panelOpacity={0,100},panelInfoTime={0,60},overlayX={-1,16000},overlayY={-1,16000},overlayScale={0.5,2.5},overlayContent={30,100},dataRevision={0,1000},offsetSign={-1,1},sideSign={-1,1},gripPerLevelPct={0,0.01},occLatMin={0.1,1},occLatMax={2,8},occMargin={2,15},occSpeedGain={0,2},seed={0,2147483647}}
M.globalChoices={language={'en','fr'},panelShow={'info','always'},overlayBackground={'solid','ghost','transparent'},manualProfile={'J','P','Q','C','H'},levelMode={'auto','native','grip','none'},flashField={'','highBeams','headlightsActive','lowBeams','flashingLightsActive'}}
-- Constantes physiques et temporisations : unique source des valeurs de comportement.
M.K={maxCars=61,paceBins=400,logLines=200,logRate=20,logDedup=5,maxZones=64,maxZoneBytes=65536,
 maxPatterns=8,maxPatternLength=32,dtMax=0.25,teleport=40,perceptionPeriod=0.1,metaPeriod=1,classPeriod=60,classCycles=2,
 neighbors=8,neighborRange=400,fallbackRange=80,sameDirection=0.5,coherenceFloor=15,coherenceRatio=0.35,occLatMax=5.5,
 minLength=3.5,maxLength=6.5,minWidth=1.5,maxWidth=2.3,length=4.4,width=1.85,
 speedTau=0.4,yawTau=0.3,ttcEpsilon=0.1,nearLine=0.3,overlapMargin=2,
 freeRange=80,paceAlpha=0.3,paceRatioAlpha=0.05,paceRatioMin=40,paceMinBins=40,speedMinYield=20,speedMinPass=30,
 latYield=4,latPass=3.2,pressureSa=8,pressureResetTime=1,pressureResetRange=1.5,
 nearYield=25,nearYieldMargin=0.5,confirmReset=0.3,pendingTTL=12,detectMax=400,
 courtesyMin=1.25,courtesyMax=0.75,yieldMarginRange=50,gapMarginMin=0.5,
 holdFloor=1,passBuffer=3,lostRange=1.3,slowLostTime=2.5,slowLostGap=15,ignoreFollower=10,
 invitationGap=25,invitationTime=12,invitationRamp=4,urgentAmp=1.1,cornerAmpMin=0.4,
 assertMin=1.3,assertMax=0.7,passMarginRange=40,stuckGapMin=10,stuckGapTime=1.5,
 passAdvantageJ=4,passAdvantageC=3,passCornerC=0.6,passBrakeMax=0.3,pullOutMax=22,
 corridorMin=40,corridorMax=250,corridorSpeedMin=1.5,abortBlocked=0.4,abortSlowTime=3,abortGap=5,
 abortFollowerSpeed=25,abortFollowerGap=30,passHoldMax=4,holdProgress=0.5,clearConfirm=0.6,alongsideBuffer=3,
 followRange=60,followMinGap=5,followGapRange=30,followCaution=1.35,followTTC=3,followTTCMult=1.1,
 slipCorner=0.9,slipTime=1,slipSpeed=150,slipCaution=0.85,slipCautionMin=0.6,
 brakeClosing=2,brakeGain=10,brakeMax=0.6,
 defenseChance=0.3,defenseAssert=0.5,defenseTime=2.5,defenseAggression=1.2,defenseCaution=0.9,
 obstacleTime=2,stoppedTime=10,slipDegrees=35,obstacleBlockedLevel=0.6,obstacleClear=12,
 contactDrop=25,contactWindow=0.3,contactRange=6,calmTime=4,calmExitSpeed=40,
 driftPeriodMin=90,driftPeriodMax=240,jitterPeriodMin=7,jitterPeriodMax=19,jitterRange=40,baseMax=0.25,
 lapseRamp=0.3,playerFollowGap=8,playerCaution=1.15,lateralSpeedBase=100,lateralSpeedFloor=30,
 lateralRateMin=0.6,lateralRateMax=1.6,blockedRelease=0.3,directionLimit=6,directionWindow=60,directionRest=20,sideDeadband=0.05,
 pitOffsetMax=0.5,pitZone=60,pitExitDelay=2,stintExitDelay=3,stintExitCautionTime=8,stintExitCaution=1.3,
 stintDuration=2400,wetLevel=0.1,wetCaution=0.4,wetAggression=0.25,wetDetect=0.3,
 fatigueTime=5400,fatigueGain=1.3,fatigueMax=2,timeWrap=86400,
 classMax=4,classConfirm=0.7,classReaction=0.8,classFightSpeed=15,classCorner=0.7,classMargin=0.5,
 lapTolerance=0.02,lapRangeMult=1.5,lapSpeed=3,lapConfirm=0.3,lapReaction=0.8,lapCorner=0.7,lapCornerLevel=0.92,
 fightTime=2,fightSpeed=4,flashBurst=1.5,flashHoldMin=0.8,flashHoldMax=4,
 flashDebounce=0.15,flashDedup=0.4,flashLearnTime=6,flashPropagation=0.5,
 flashLat=6,flashSpeed=30,flashCloseGap=60,flashCatchMargin=5,courtesyRange=30,courtesyTime=20,courtesyAggression=0.35,courtesyPassSa=25,stuckRadius=15,inviteReport=3,brakeEcho=0.03,passCloseMin=4,closeMemory=5,realPassGap=20,realPassWindow=20,flashSecondTime=4,flashReact=0.6,flashConfirm=0.1,
 flashMargin=0.5,flashHorizon=1.5,flashUrgentCount=3,flashReactionMin=0.15,flashReactionMax=1.45,
 personaPatienceMin=0.7,personaPatienceMax=1.4,personaBrakeMin=0.9,personaBrakeMax=1.15,
 writePeriod=0.2,readbackPeriod=2,offsetEpsilon=0.002,levelEpsilon=0.005,aggrEpsilon=0.01,cautionEpsilon=0.02,gripEpsilon=0.001,
 capabilityFailures=3,carErrorTime=5,carErrorMax=3,saveDelay=1,maxCaution=16,maxAggression=0.95,
 probeLevel=1.05,probeDelay=0.3,probeTolerance=0.01,gripBase=1.2,calibrationOffset=0.5,
 calibrationTime=3,calibrationMinMove=0.5,calibrationRange=100,calibrationSpeed=60,calibrationCorner=0.95,
 calibrationPairGap=50,calibrationPairMax=150,calibrationMinWidth=2.5,calibrationActiveCorner=0.6,calibrationAlignment=0.98,
 classPatternClassMax=4,defaultLevel=1,defaultAggression=0.5,defaultCaution=1,modulatorTau=0.4,fastModulatorTau=0.15,
 minNativeLevel=0.3,yieldReachedEpsilon=0.03,centerEpsilon=0.03,yieldAggression=0.5,yieldHoldCaution=1.1,yieldRecoveryTau=1.5,
 passAggression=1.15,passCaution=0.7,alongsideCaution=0.8,avoidAggression=0.6,calmLevel=0.95,calmAggression=0.5,calmCaution=1.3,
 blueSlowdown=0.08,blueRecoveryTau=0.8,blueTrainHold=1,lostSaRatio=0.3,returnCornerMin=0.35,
 brakeEmulationGain=0.8,brakeEmulationPedal=0.2,brakeEmulationRange=80,brakeEmulationClosing=3,
 counterMax=2147483647,blockedYieldTime=3,blockedYieldGap=10,lapseSalt=50000,stintSalt=10000,performanceWindow=60,maxAppWindows=256,metadataLength=128,maxCapabilities=128,
 uiTipWidth=72,maxPresets=16,presetNameBytes=64,
 neutralReaction=0.3,neutralAwareness=0.5,trafficPeriod=0.5,trafficMinGap=15,trafficDensityCapacity=0.65,trafficMaxCapacity=0.9,
 trafficDecelKmh=4,trafficAccelKmh=8,trafficMinSpeed=30,trafficLogDelay=60,trafficFasterMargin=0.03,targetLostGrace=1,spreadDelay=1,spreadPlanDelay=0.5,spreadReport=8,spreadPlayerGap=300,spreadSpeed=50,spreadLaunchWait=0.5,spreadCheck=3,spreadTroubleKmh=10,spreadRetry=2,spreadReached=100,spreadTroubleLines=6,slowRatio=0.6,slowMinPaceKmh=60,slowMinKmh=15,slowFollowGap=60,slowLogTime=20,slowEnd=8,slowSettle=10,spreadMinGap=15,spreadWindow=60,spreadMaxKmh=30,trackDayExitSpeed=40,trackDayExitMaxTotal=600,floodPeriod=2,floodMinLength=7000,floodRound=50,messageProbe='AdvancedIA',probeFrames=90,probeTime=0.1,parkReturnPeriod=10,blueCloseGap=40,blueSlack=5,radarLatMargin=0.4,radarWarnTTC=2.5,radarCaution=1.4,radarTTC=1.2,radarMinBrake=0.08,radarBrakeMax=0.45,radarApply=1.5,radarRelease=0.8,radarLogPeriod=15,contactLogPeriod=10,contactLogBudget=3,towWindow=3,blueLogTime=3,pitExitWindow=60,pitExitSalt=7717,pitExitJitter=0.6,pitExitMaxTotal=180,pitExitSessionShare=0.25,pitExitMinGap=2,
 repairBase=3,repairBodyMin=5,repairBodyRate=0.1,repairSuspensionMin=0.02,repairSuspensionRate=40,repairEngineMin=990,repairEngineTime=30,repairMax=60,engineLifeNew=1000,trafficArmSpeed=60,trafficEpisode=6,trafficCycle=18,unlimitedSpeed=1e9,
 wrongWaySpeed=10,wrongWayTime=2,spinSpeed=15,spinTime=0.6,incidentClear=2,incidentMaxAge=120,crashSettle=4,rejoinWaitMax=10,rejoinSpeed=30,crashSalt=60000,stopPulse=1.5,stopPulsePeriod=0.5,
 yellowApproach=800,yellowNoPass=150,playerFlagLead=150,playerFlagLeadMax=800,flagLeadTime=1.25,gridGrace=6,gridMax=120,gridFirst=6,gridPitch=8,gridSlotRadius=4,gridApproachDecel=1.5,gridBrakeFrom=25,gridHoldDistance=1.5,gridColumn=0.35,gridColumnFrom=200,gridStillKmh=2,gridCrawlKmh=8,gridApproachKmh=80,gridBrakeMargin=3,gridBrakeScale=30,gridBrakeMin=0.1,gridNodeRange=400,gridLights=5,lightStep=1,lightsOutMin=0.2,lightsOutMax=3,jumpDistance=1,jumpSpeed=3,goShow=2,jumpShow=8,gridOvershoot=25,gridPassedShow=500,gridSideBySide=0.5,gridFormFrom=500,relaunchTravel=0.5,jumpServeDistance=150,jumpServeMax=30,slowGrace=10,flagsHiddenRead=5,cspLiveWait=15,cspWritesMax=8,slowLogGap=10,flagNone=0,flagCaution=2,flagStart=1,flagStop=5,flagReturnToPits=8,flagFasterCar=12,flagSlippery=3,flagSlowVehicle=6,flagFinished=13,flagOneLapLeft=14,penaltyMandatoryPits=1,penaltyTeleportToPits=2,
 ruleBrake=0.2,aiFlashGap=40,aiFlashCooldown=8,aiFlashPulses=2,aiFlashInterval=0.4,overtakeDetect=0.95,vscEnding=12,restartMax=600,redReleaseFirst=5,redReleaseGap=2,scClosedLaps=3,
 journalPeriod=2,journalSummary=60,journalKeep=3,journalMaxBytes=4194304,
 -- Mise à jour depuis GitHub (Beta 1.33) : vérification une fois par lancement, après updateDelay s de jeu ; lignes des
 -- notes de version montrées ; information de l'overlay aux stands, updateNotice s, une fois par lancement.
 updateDelay=10,bootFrames=10,bootUIFrames=3,updateNotes=8,updateNotice=6,
 queueGap=15,pillFontMin=11,deltaBoxMin=12,deltaStart=1,laneMin=0.5,laneBias=0.3,laneRelease=1,deltaCap=3,deltaJump=150,deltaMinKmh=30,miniSectorLength=250,miniSectorsMin=8,miniSectorsMax=60,fleetBinsPerFrame=4,scMergeMargin=30,singleYellowPct=15,passGiveBack=10,giveBackMin=5,giveBackDrop=25,queueKeep=15,queueClose=0.5,aiDeltaMarginMin=0.02,aiDeltaMarginMax=0.06,slipperyShow=30,slipperyGrace=30,lightsHold=1.5,lightsFiles=64,lightsBytes=4194304,slowVehicleRange=300,slowVehicleBehind=10,slowVehicleTime=3,slowVehicleRatio=0.5,meatballShow=20,meatballBody=100,meatballSuspension=0.2,meatballEngine=600,meatballGearbox=0.4,playerDamagePeriod=1,warningShow=10,safetySkinPattern='safety',drsLateLoad=60,drsLapsMax=99,drsAiBrake=0.2,drsAiCorner=0.5,drsAiKmh=80,drsAiRetry=1,drsAiCloseRetry=0.1,mistakeCheck=1,mistakeStartMin=60,mistakeArm=15,mistakeCooldown=180,mistakeGap=60,mistakeCalm=180,mistakeLapse=4,mistakeWet=2,mistakeWetCause=0.3,mistakeSkill=5,mistakeSkillMin=0.5,mistakeSkillMax=3,mistakeWeak=0.95,mistakePlayerGap=40,mistakeMinKmh=50,mistakeBrakePedal=0.6,mistakeBrakeKmh=120,mistakeGasPedal=0.8,mistakeCorner=0.6,mistakeTractionKmh=180,mistakeSeverity=1.4,mistakeSalt=80000,mistakeBrakeMin=0.4,mistakeBrakeMax=0.9,mistakeTractionMin=0.3,mistakeTractionMax=0.7,deltaBeepFile='sounds/delta-beep.wav',deltaBeepNegative=0.15,deltaBeepNear=0.2,deltaBeepFast=0.3,deltaBeepMid=0.5,deltaBeepMedium=0.6,deltaBeepFar=1,deltaBeepSlow=1.2,slipperyStripes=6,flagBlinkTime=5,pitRemindTime=15,pitCompoundGrace=3,pitNoticeCounted=4,pitNoticeSame=8,pitPlanPeriod=2,pitPlanNotice=8,heldMessageMax=5,pitHintTime=20,pitHintMinSpeed=15,pitHintSector=0.67,pitEntryMinKmh=40,pitRemindLate=0.2,aiPenaltyDecel=3,inviteLatMax=6,inviteCurve=0.001,passArmMax=20,carNameMax=96,passStallSa=2,passStallTime=8,pullOutTargetLat=1,pitGuardTime=15,pitGuardGap=80,pitGuardMin=12,pitGuardAllowance=15,pitGuardBack=5,pitGuardCaution=1.5,inviteLat=2,inviteGap=40,inviteTime=0.6,inviteSa=3,inviteClear=60,inviteRespite=20,aiPenaltyFactor=0.7,penaltyBlackFlag=4,penaltyReleaseBlackFlag=5,journalMarker='.AdvancedIA.journal',drsBeepFile='sounds/drs-available-beep.wav',penaltyBrakeMargin=2.5,incidentStopSpeed=10,obstacleClosing=15,penaltyCooldown=20,passWatch=40,noticeTime=8,penaltySlowDown=3,avoidClearMargin=10,avoidRecheck=1,crashWindow=30,neutralMax=600,neutralRecoverTime=20,stuckRecoverTime=30,trackRecoverTime=8,brokenRecoverTime=3,ruleDecision=5,calibrationRetry=60,laneMaxOffset=0.7,hudMessageTime=5,hudMessageMin=2,hudMessageMax=10,recapPassGap=40,recapPeriod=0.1,hudStripPeriod=0.25,hudFuelWarn=2,hudLapTime=5,hudWidth=600,hudTop=0.07,hudStripH=26,hudBandH=82,hudExplainLine=16,hudPillH=24,hudPad=8,hudHandle=18,hudGhost=0.5,scKickPeriod=2,startCareRise=4,startCareFall=0.6,radarLaunchTTC=0.8,brokenSuspension=0.5,brokenEngine=50,brokenGearbox=0.9,damageReadSpeed=25,
 -- Correctif 1.64 (décision du pilote, 13 novembre) : redClearWait, attente (s) au délai maximal du drapeau rouge du dépannage des IA encore en piste avant la reprise forcée (src/incidents.lua).
 redFlagMax=300,compactWidth=900,compactHeight=700,fuelReserveLaps=0.6,fuelMargin=1.03,fuelAlpha=0.3,fuelLapShare=0.5,fuelLapTimeMin=20,fuelStep=1,redFlagMaxCap=1800,redLapFactor=1.25,redPitMargin=60,redRecoverTime=8,redStopSpeed=5,redClearWait=15,greenShow=5,greenZoneShow=3,panelPeriod=0.25,panelWrap=58,
 -- 2.0.6 r (passe 15, décision du pilote du 25 novembre, « moins de neutralisations partout ») : escalade vers la voiture
 -- de sécurité à partir de scEscalateCars voitures immobilisées en piste (2 avant), ou d'une immobilisation de
 -- majorIncidentTime + scEscalateTime s (30 avant) sous VSC ou FCY (src/incidents.lua). 2.0.6 t (passe 17) : voitures
 -- immobilisées sur la trajectoire des IA seulement.
 bopGain=0.5,bopPeriod=60,scCatchUp=40,scQueueGap=60,scCallTime=10,scEscalateCars=3,scEscalateTime=60,scMinOut=60,scExitMax=90,scStuckTime=20,scInMax=300,scPlaceJunction=200,scPlaceFirstOut=250,scPlaceOnTrack=30,scPlaceLeader=200,scPlaceFree=80,scPlaceStep=50,scPlaceSteps=8,scPlaceMax=15,scLeadKmh=80,scLeadGap=120,scParkingMax=90,redExitWait=20,redExitWaitPlayer=45,redExitClear=10,restartRetakeRange=300,scPlaceReach=100,parkPeriod=2,maxCarList=4000,carReadMax=24,carReadBudget=0.004,uiSlowFrame=0.05,uiSlowFirst=0.5,uiSlowLogs=8,pitSpread=0.85,pitSalt=8152,pitConcurrent=3,pitLastStint=0.95,gradeSalt=70000,gradeLevel={1,0.99,0.975,0.96},gradeCaution={1,1,1.05,1.1},
 weatherPeriod=1,weatherConfirm=15,weatherWetOn=0.12,weatherWetOff=0.05,weatherRainOn=0.1,weatherRainOff=0.02,weatherWaterOn=0.03,weatherWaterOff=0.01,weatherHeavy=0.6,maxTyreCompounds=32,tyreCatalogBudget=2,tyreStopSpeed=1,tyreSalt=90000,spawnWindow=15,enduranceSuggestionSeconds=3600}
M.timerFields={'since','aiFlashAt','stintStart','pitExitUntil','pitCautionUntil','pitGuardUntil','pendingUntil','holdUntil','ignoreUntil','restUntil','nextPerception',
 'defendUntil','defendCooldown','calmUntil','speedWindowStart','lastContact','lapseAt','errorUntil','lastDirectionAt','driveUntil','yieldStart'}
M.optionalTimerFields={'pendingAt','lapseUntil','slowTeleportAt','flashMuteUntil','flashHoldUntil','flashFailAt','noAdvAt','cornerGiveUntil','cornerEntryAt','blueVetoAt'}
-- Beta 1.41 (journées circuit du 3 novembre : île de Man, Nordschleife) : trafic des IA. Table à part, versée dans K.
local traffic141={
 -- Chronomètre du coût par image : boucle d'essai de os.preciseClock au lancement.
 clockProbeLoops=20000,
 -- IA anormalement lente en tête de file (dégâts, IA native) : obstacle au bout de slowObstacleTime s ; une voiture
 -- devant à moins de slowLeadMargin km/h de plus fait partie de la même file. Derrière elle, dépassement permis dès
 -- slowPassRatio fois sa vitesse ; endommagée (suspension, carrosserie) et lente slowPitTime s : rentrée aux stands.
 slowObstacleTime=5,slowLeadMargin=5,slowPassRatio=0.8,slowPitTime=30,slowPitSuspension=0.2,slowPitBody=150,
 -- Rythme relatif de longue durée de chaque IA (allure / allure de sa classe, constante longRatioTau s), connu après
 -- longRatioMin s de conduite libre : « anormalement lente » = plus lente que slowRatio fois sa propre allure habituelle.
 longRatioTau=60,longRatioMin=20,
 -- Dépassement sur cession ou sur retenue : cible qui ne s'éloigne pas de plus de cessionSaMin km/h, allure libre plus
 -- rapide de passFreeMargin ici, au plus retainLossMax m perdus sur elle (retenue).
 cessionSaMin=2,passFreeMargin=0.03,retainLossMax=5,
 -- Cible repartie plus vite : paire ignorée passIgnore s, multiplié par passIgnoreGrowth à chaque nouvel échec (au plus
 -- passIgnoreMax s), compte oublié après passIgnoreForget s sans échec.
 passIgnore=45,passIgnoreGrowth=4,passIgnoreMax=600,passIgnoreForget=600,
 -- Cession : suiveur qui ne se rapproche plus (moins de followerStallSa km/h, au-delà de followerStallGap m) pendant
 -- followerStallTime s : perdu.
 followerStallTime=6,followerStallSa=1,followerStallGap=2,
 -- IA qui cède, suiveur à moins de yieldCapGap m ou à sa hauteur, en ligne droite au-delà de yieldCapMinKmh km/h :
 -- vitesse de pointe réduite de yieldTopCut km/h.
 yieldTopCut=8,yieldCapGap=25,yieldCapMinKmh=80,
 -- Allure apprise par endroit : au plus paceBinMeters m par endroit sur les longs circuits (400 endroits au moins,
 -- paceBinsMax au plus).
 paceBinMeters=50,paceBinsMax=1300,
 -- Sortie des stands : jonction apprise (voie des stands quittée après mergeLearnPit s, à moins de mergeLearnKmh km/h,
 -- moyenne mergeAlpha, écart de plus de mergeOutlier m écarté) ; voitures de la voie vues en piste de mergeBefore m
 -- avant la jonction à mergeAfter m après ; IA retenue de mergeHoldZone à mergeHoldMin m avant la jonction tant qu'une
 -- voiture en piste (au moins mergeTrafficKmh km/h) y arrive dans les mergeWindow s (plus le temps d'y rouler à
 -- mergeCrawl m/s au moins, mergeWindowMax s au plus) ou la passe à moins de mergeClear m ; mergeHoldMax s au plus.
 -- Relecture : journée circuit seulement ; retenue commencée seulement pour une IA qui roule (mergeHoldStartKmh km/h)
 -- et a dépassé son emplacement de mergeBoxClear m ; vue en piste seulement si elle roule (mergeSeenKmh km/h), ou au
 -- pas (mergeSeenCrawl km/h) à moins de mergeSeenNear m de la jonction.
 mergeLearnPit=5,mergeLearnKmh=120,mergeAlpha=0.3,mergeOutlier=200,mergeBefore=100,mergeAfter=50,mergeHoldZone=80,mergeHoldMin=5,
 mergeWindow=3,mergeWindowMax=5,mergeCrawl=10,mergeTrafficKmh=30,mergeClear=15,mergeHoldMax=10,
 mergeHoldStartKmh=5,mergeBoxClear=15,mergeSeenKmh=15,mergeSeenCrawl=3,mergeSeenNear=30,
 -- Panneaux lumineux du circuit : au plus lightsTotalBytes octets lus en tout (lightsFiles fichiers, lightsBytes chacun),
 -- une fois par circuit (Melbourne, layout_f1_2026 : 23 inclusions, plus les leurs).
 lightsTotalBytes=8388608,
}
for key,value in pairs(traffic141) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.50 : départ en ligne droite (radar avant : contact en s, approche modérée en km/h, largeur de piste en m pour
-- un couloir libre) ; voiture de sécurité sortie par la voie des stands (attente native d'AC et freinage forcé, s,
-- renouvelés toutes les scHoldPeriod s ; sortie de
-- l'emplacement et de la voie, s ; avance voulue sur le meneur à la sortie, s ; attente maximale de l'appel, s ;
-- sorties tolérées malgré l'attente ; 2.0.5 c, relecture : scExitGap, jamais lue, supprimée) ; hors de la vue du joueur (m devant
-- et derrière lui, au plus s avant le retour au stand) ; vitesse plancher du meneur (m/s).
local k150={radarStraightTTC=0.6,radarStraightObstacleKmh=60,radarLaneWidth=8,scHoldTime=600,scHoldStop=2,scHoldPeriod=1,scLeaveMax=40,scExitLogPeriod=5,scLaneMax=45,
 scExitLead=20,scCallMaxWait=90,scEscapeMax=2,scHideAhead=800,scHideBehind=300,scHideMax=60,scLeaderMinSpeed=10,pitHintLatchSlack=200,
 -- Place rendue par une IA après un dépassement interdit sous neutralisation ou au tour de relance : attente maximale (s).
 aiGiveBackMax=16}
for key,value in pairs(k150) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.51 (demande du pilote, qualifications) : tours lancés en essais et qualifications (src/quali.lua).
-- Tour de sortie : de la sortie de la voie des stands au passage de la ligne ; ligne passée moins de qualiOutGrace s
-- après la sortie (ligne juste après la sortie des stands) : un tour de plus. Joueur (ou IA) en tour de
-- refroidissement : plus lent que qualiCoolRatio fois l'allure de la flotte ici (corrigée de son rythme, borné entre
-- qualiCoolPaceMin et 1) pendant qualiCoolTime s, jusqu'à la ligne. Cession prioritaire : voiture lancée derrière à
-- qualiYieldTime s au plus, qui se rapproche d'au moins qualiYieldSa km/h (ou à moins de qualiYieldNear m). Avis au
-- joueur : IA lancée à qualiWarnTime s au plus derrière lui, au plus une fois toutes les qualiWarnRepeat s par IA.
local k151={qualiOutGrace=30,qualiCoolRatio=0.75,qualiCoolPaceMin=0.85,qualiCoolTime=4,qualiCoolMinKmh=30,qualiYieldTime=3,qualiYieldSa=5,qualiYieldNear=30,
 qualiYieldRange=1.5,qualiWarnTime=3,qualiWarnRepeat=30,qualiLogGap=20,
 -- Tours de refroidissement des IA (qualifications) : après qualiPushMin à qualiPushMax tours lancés de suite (tiré par
 -- IA), un tour au niveau abaissé de qualiCoolLevel, atteint en qualiCoolRamp s, rendu en qualiCoolRelease s après la
 -- ligne ; jamais quand il reste moins de qualiCoolLate tours (temps de la session restant, dernier tour de l'IA, au
 -- moins qualiCoolLapMin s par tour) : le dernier essai compte.
 qualiCoolLevel=0.18,qualiCoolRamp=4,qualiCoolRelease=3,qualiPushMin=1,qualiPushMax=2,qualiCoolLate=2.5,qualiCoolLapMin=60,qualiCoolSalt=7151}
for key,value in pairs(k151) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.52 (relecture du pilotage des IA) : valeurs en dur nommées. Lancement du départ tant que la prudence de départ
-- (0 à 1) reste sous launchCare ; bornes des commandes de niveau et de prudence : nativeLevelMax et minCaution (bloc k152c) ;
-- attente du drapeau bleu oubliée au-delà de blueForgetMult fois la portée du drapeau bleu ; côté de dépassement par
-- défaut (deux côtés occupés) : droite au-dessus de passSideAssert d'assurance ; jonction des stands déplacée après
-- mergeOutlierCount sorties de suite loin d'elle.
local k152a={launchCare=0.5,blueForgetMult=2,passSideAssert=0.5,mergeOutlierCount=3}
for key,value in pairs(k152a) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.52 : instants des états des IA jamais décalés jusqu'ici au recalage du temps (nil et infinis laissés tels quels).
for _,key in ipairs({'passedByPlayerAt','qualiLogAt','lastPassAt','passStartAt','maneuverAt','laneSeen','laneAt','straightHoldAt','defendLogAt','startLiftAt','radarLogAt'}) do M.timerFields[#M.timerFields+1]=key end
-- Relecture 1.52, domaine B : clé du préréglage de la session (octets au plus, place gardée pour les profils servis),
-- sel du tirage de l'extinction des feux, distance du joueur à sa place (au mètre sous gridGapFine m, puis par
-- gridGapStep m), marge de vitesse d'une file d'attente au-dessus de l'allure d'obstacle (km/h), vitesse minimale (m/s)
-- de l'écart en temps entre rivaux de la stratégie.
local k152b={presetSessionKeyMax=256,presetSessionProfilesMax=8,lightsOutSalt=9134,gridGapFine=20,gridGapStep=10,queueSpeedMargin=5,strategyRivalMinSpeed=10}
for key,value in pairs(k152b) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.52 (relecture, réglages et interface) : longueurs des options globales en texte (copie de la configuration
-- d'AI flood, marques des préréglages, préfixe « builtin: » ou « custom: » du dernier préréglage chargé, octets) ;
-- plafonds des mémoires de l'interface (largeurs mesurées par l'overlay, majuscules et mesures du kit de dessin,
-- entrées) ; clignotement des drapeaux de l'overlay (Hz) ; pas des curseurs de l'overlay (échelle, opacité et contenu
-- en %, durée des informations en s) ; tolérance unique d'un réglage modifié ou d'un curseur déplacé.
local k152d={floodBackupBytes=512,builtinMarksBytes=128,loadedPresetPrefix=16,
 uiMeasureCache=3000,uiUpperCache=1000,uiDrawCache=6000,hudBlinkHz=2,
 overlayScaleStep=0.05,panelOpacityStep=5,overlayContentStep=5,panelInfoStep=1,uiEpsilon=1e-6}
for key,value in pairs(k152d) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.52 (relecture de la couche hôte) : délai minimal entre deux changements de pneus d'une IA (s) ; niveau écrit au
-- plus en mode natif (110 %) ; facteur d'adhérence de la météo au plus ; prudence écrite au moins ; niveau d'origine lu
-- au plus dans le point de reprise ; taille maximale d'un texte gardé dans ac.store (point de reprise) ; drapeau de
-- l'app resté affiché après une restitution : restitution renvoyée toutes les flagLeftoverDelay s (2.0.5 c, relecture :
-- windowCheckPeriod supprimée, la fenêtre n'est plus refermée hors des menus depuis la 1.64).
local k152c={tyreWriteGap=5,nativeLevelMax=1.1,weatherGripMax=1.3,minCaution=0.5,levelReadMax=2,storeMaxBytes=65536,flagLeftoverDelay=1,
 -- Copie laissée par la mise à jour de l'ancienne version ACAdvancedIA (src/oldinstall.lua, M.tidy) : effacée seulement
 -- si elle compte au plus oldWorkMaxFiles fichiers et dossiers, sur oldWorkMaxDepth niveaux au plus.
 oldWorkMaxFiles=4000,oldWorkMaxDepth=8}
for key,value in pairs(k152c) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.52 (décision du pilote) : mise à jour d'une app compagne (SpotterEnginer), signalée à l'accueil, jamais
-- installée par AdvancedIA. L'app la publie elle-même dans la mémoire de la partie (contrat v1, au plus
-- companionUpdateBytes octets, versions de companionVersionBytes octets au plus), relue toutes les
-- companionUpdatePeriod s.
local k152e={companionUpdatePeriod=10,companionUpdateBytes=200,companionVersionBytes=32}
for key,value in pairs(k152e) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.54 (journée circuit du 9 novembre à la Nordschleife : une IA a relancé six fois la même cible, chaque fois
-- « cible plus rapide », avec 33 appels de phares en 6 min) : à partir de passIgnoreStrict échecs « cible plus rapide »
-- sur la même cible, l'attente de la paire ne laisse plus passer qu'une cible anormalement lente ou une invitation
-- (avant : aussi un simple rapprochement avec une avance d'allure apprise, qui échouait de la même façon).
local k154={passIgnoreStrict=2}
for key,value in pairs(k154) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.55 (audit des journaux du 9 novembre, choix du pilote) :
-- - hors course, tentative de dépassement pas encore côte à côte abandonnée sans passProgressGain m gagnés sur la cible
--   en passProgressTime s, et au plus passAttemptMax s sauf terrain gagné dans les passCapGrace dernières secondes ;
-- - cession ordinaire (rapprochement) seulement à un suiveur vraiment plus rapide ici (yieldNeedAdvantage), refus noté une
--   fois par suiveur et par épisode (oublié après yieldNoAdvForget s sans refus) ;
-- - hors course, après flashFailLimit cessions sur appel de phares sans passage (compte oublié après flashFailForget s),
--   plus d'appel vers cette voiture pendant flashMuteTime s ; flashAfterAbort s sans appel vers la cible après un abandon
--   « suiveur rapide » ou « cède à son suiveur » ;
-- - essais et qualifications : avis « une voiture lancée arrive » seulement sur un rapprochement confirmé : écart en
--   temps au même point de la piste (relevé à l'entrée de chaque case, jusqu'à qualiCatchWatch s) réduit d'au moins
--   qualiCatchRateLong s par seconde sur qualiCatchSpanLong s, ou qualiCatchRateShort sur qualiCatchSpanShort s,
--   rattrapage prévu sous qualiCatchProject s, confirmé dans les qualiCatchWindow s après son arrivée à qualiWarnTime s
--   au plus (oubliée après qualiCatchForget s hors de portée) ; jamais en mètres ni en km/h (ils bondissent à chaque
--   freinage) ;
-- - drapeau pluie de CSP revenu sur piste sèche : consigne « sec » redonnée au plus une fois par rainReassertGap s ;
--   gommes de chaque modèle notées une fois par session (contrôle toutes les tyreModelsPeriod s).
local k155={passProgressGain=3,passProgressTime=8,passAttemptMax=15,passCapGrace=4,yieldNeedAdvantage=true,yieldNoAdvForget=60,
 flashFailLimit=2,flashFailForget=180,flashMuteTime=120,flashAfterAbort=20,rainReassertGap=10,tyreModelsPeriod=1,
 qualiCatchWatch=8,qualiCatchSpanLong=3,qualiCatchRateLong=0.1,qualiCatchSpanShort=1,qualiCatchRateShort=0.3,
 qualiCatchProject=15,qualiCatchWindow=6,qualiCatchForget=2,qualiCatchFill=8,qualiCatchSamples=16}
for key,value in pairs(k155) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.56 (décision du pilote) : vos limites de piste, pénalités croissantes, rapport de course.
-- - coupure des gaz demandée à AC : écriture attendue sanPlayerCutConfirm s, sinon pénalité de temps ; jamais par-dessus
--   une pénalité décidée il y a moins de sanPlayerQueueGap s (pas encore écrite) ;
-- - rapport : écrit quand toutes les voitures sont arrivées, ou sanReportAfterFinish s après votre arrivée ; sanReportKeep
--   fichiers gardés (rotation comme le journal), au plus sanReportMaxBytes octets.
local k156={sanPlayerCutConfirm=2,sanPlayerQueueGap=1,sanReportAfterFinish=90,sanReportKeep=5,sanReportMaxBytes=262144,sanReportFile='AdvancedIA-race'}
for key,value in pairs(k156) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.57 (Ved, Overtake) : suspension « en ligne » nommée : longueur gardée du texte d'une erreur de lecture
-- (caractères) et écart minimal entre deux lignes d'une suspension du même genre qui revient (s).
local k157={readErrorChars=120,onlineLogGap=60}
for key,value in pairs(k157) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.58 (MJFox, Overtake ; vu aussi par le pilote) : voiture gardée par l'app entrée dans la voie des stands (arrivée,
-- arrêt) : décalage ramené à 0 à laneReleaseRate par seconde (pas d'image au plus laneReleaseStep s), puis niveau,
-- agressivité, prudence, grip et vitesse rendus à AC ; ce que l'app tient exprès (garée, retenue, voiture de sécurité) reste.
-- Arrêt demandé : au plus pitRequestServiceMax passages servis à l'emplacement pendant une même demande sans arrêt compté.
local k158={laneReleaseRate=1,laneReleaseStep=0.1,pitRequestServiceMax=2}
for key,value in pairs(k158) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.59 : versions de SpotterEnginer dont le bouton de mise à jour reste grisé (signalé par sa session) : l'accueil
-- dit de l'installer une fois à la main depuis GitHub.
-- Rappel d'arrêt du joueur (Beta 1.59, demande du pilote) : au plus une fois par tour, pitHintShow s sans entrée des
-- stands connue. Plan d'arrêt de SpotterEnginer (contrat v1, clé publiée par lui) : relu toutes les sePlanPeriod s, figé
-- après sePlanStale s du temps du moteur sans horodatage nouveau, texte de sePlanBytes octets au plus.
local k159={companionManualVersions={['1.1.0']=true,['1.1.1']=true},pitHintShow=10,
 sePlanKey='SpotterEnginer.pitplan',sePlanPeriod=1,sePlanStale=6,sePlanBytes=160,stopEarliest=0.2,tyreRuleMinLaps=5,slowMoverRoom=2.5,monacoSecondStop=0.56,measureKey='WHK_AutoDiag.status',measureAckKey='AdvancedIA.measure',measurePeriod=1,measureStale=6,measureBytes=160,sePlanLapMax=1000,
 -- Drapeaux jaunes (course de 10 tours du 10 novembre : 28 incidents, 13 annonces) : tête-à-queue compté seulement avec
 -- une perte de vitesse (K.contactDrop km/h) ou presque arrêté ; voiture arrêtée hors piste à plus de offClearLat m de la
 -- trajectoire depuis offClearTime s : dégagée ; point difficile (hotspotCount incidents à moins de hotspotMeters m en
 -- hotspotWindow s) : prudence x hotspotCaution et aucun dépassement commencé à moins de hotspotMeters m, oublié après
 -- hotspotForget s sans incident ; urgence des derniers tours au plus finalLapsShare de la course ; pannes espacées de
 -- failureGap s dans le plateau.
 offClearTime=15,offClearLat=8,hotspotCount=3,hotspotMeters=100,hotspotWindow=300,hotspotCaution=1.15,hotspotForget=1800,
 hotspotRecent=24,hotspotMax=8,
 -- Relecture 1.59 : plancher du double jaune, dégagement hors piste (bord + offClearEdge m, tenu offClearBack s), point
 -- difficile (oubli en course, pas dans les hotspotStartGrace premières secondes, au plus hotspotLengthShare du tour),
 -- plancher du premier tour jusqu'aux épingles lentes (firstLapFloorMinKmh).
 doubleFloorKmh=40,offClearEdge=2,offClearBack=2,hotspotForgetRace=600,hotspotStartGrace=120,hotspotLengthShare=0.25,firstLapFloorMinKmh=25,finalLapsShare=0.2,failureGap=300,
 -- Premier tour attentif (MJFox, Overtake) : sous firstLapFloorPct de l'allure apprise ici, plus de prudence ajoutée.
 firstLapFloorPct=0.7}
for key,value in pairs(k159) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.42 : constantes de l'étape de schéma (facteur de niveau, limite d'accélérateur), puis un bloc réservé par fourche.
local k142schema={levelScaleMin=0.7,throttleMin=0.3,throttleEpsilon=0.01}
-- Beta 1.42 : aspiration cassée, air sale, urgence des derniers tours (fourche AERO).
local k142aero={towCorner=0.9,towSpeed=150,towLat=1.2,towSaMin=-5,towMapSpeed=60,towMapAlpha=0.1,towMapSeen=3,towStraightShare=0.8,towMapPeriod=5,
 towMinAheadTime=6,towReturnTime=3,towHoldMax=8,towOffset=0.45,towCooldown=20,towPairCooldown=60,towChance=0.5,towAssert=0.4,towSalt=7,
 dirtyAirLat=1.5,dirtyAirSpeed=80,dirtyAirFull=5,dirtyJitterAmp=0.02,dirtyJitterGain=0.5,dirtyJitterRate=3,dirtyLogPeriod=30,finalRange=80,
 -- Relecture 1.42 : suiveur trop rapide pour une cassure (km/h), sortie des stands sans cassure (m avant et après la jonction).
 towSaMax=12,towMergeBefore=100,towMergeAfter=500,towLatSide=0.5}
-- Beta 1.42 : stratégie des IA, tour de sortie, usure et blocages, pannes (fourche STRATEGY).
local k142strategy={
 -- Stratégie : lignes du Diagnostic, seuil d'usure selon la prise de risque (±15 %), marge de carburant (×0,5 à ×1,5),
 -- rival « proche » (même tour, moins de 2,5 s), réactions (overcut, couverture, undercut), arrêt sous neutralisation.
 strategyRows=6,strategyRiskWear=0.3,strategyWearMin=0.1,strategyWearMax=0.98,strategyRiskFuel=1,strategyRivalLap=0.5,strategyRivalGap=2.5,
 strategyOvercutWear=0.85,strategyOvercutLaps=2,strategyCoverLaps=4,strategyBoldRisk=0.6,strategyUndercutLaps=3,strategyNeutralLaps=5,strategyLastLaps=2,
 strategyWearRateMax=0.25,strategyWearAlpha=0.4,strategyPlanLogGap=120,strategyWindowMargin=0.1,strategyRetry=5,
 strategyCauseLog={fuel='carburant',undercut='undercut',overcut='overcut',cover='couverture d un undercut',neutral='sous neutralisation',failure='panne',weather='meteo'},
 -- Tour de sortie : une ligne pour les départs des stands de la première minute, pneus « chauds » à 5 °C de leur optimum.
 -- Relecture 1.42 : résumé sur toute la sortie étalée (jusqu'à 3 min).
 outLapSummaryTime=200,outLapTempMargin=5,outLapMax=150,outLapRelease=8,
 -- Pannes : tirage toutes les 10 s, jamais dans les 10 derniers % de la course ; perte montée en 60 à 180 s, au moins la
 -- moitié de la perte réglée ; accélérateur jamais sous 0,8 ; arrêt demandé 10 s après le début ; réparation 8 à 20 s.
 failureCheck=10,failureLateRace=0.9,failureMinKmh=60,failureSalt=91000,failureSessionSalt=7919,failureRampMin=60,failureRampMax=180,failureLossMin=0.5,
 failureRepairMin=8,failureRepairMax=20,failureThrottleMin=0.8,failureThrottleShare=0.5,failurePitDelay=10,
 failureKindLog={leak='fuite',battery='batterie',overheat='surchauffe',puncture='crevaison lente'},
 wheelNames={'avant gauche','avant droit','arriere gauche','arriere droit'},
 -- Blocages et usure : comptée au-delà de 30 % d'usure, moitié du gain sans asymétrie ; au plus 15 km ajoutés par relais.
 lockWearStart=0.3,lockWearBase=0.5,lockWearMaxKm=15,lockWearCause=1.2,lockWearReset=0.2,lockWearNew=0.05,
 -- Relecture 1.42 : échelle de l'usure vérifiée (pneu vu sous 10 %, puis +1 point sur un tour suivant ; ligne après 5
 -- tours sinon), carburant critique (moins de 1,5 tour), réserve des 2 derniers tours (0,1 tour), contrôle 3 s après la
 -- sortie des stands (pneus changés si l'usure a baissé de lockWearReset, arrêt pneus contrôlé au-delà de 25 % ;
 -- carburant ajouté d'au moins 1 L), batterie vue au-dessus de 1 % (voiture hybride).
 wearTrustLow=0.1,wearTrustRise=0.01,wearProbeLaps=5,strategyCriticalFuel=1.5,strategyEndReserve=0.1,strategyCheckDelay=3,
 strategyTyreCheckMin=0.25,strategyFuelGainMin=1,kersSeenMin=0.01}
-- Beta 1.42 : sanctions des IA (fourche SANCTIONS).
local k142sanctions={
 -- Sortie des limites (au moins trois roues dehors) : durée minimale, vitesse minimale (jamais un tête-à-queue au pas),
 -- délai entre deux sorties comptées ; endroit ignoré dès K.sanLineCars IA différentes y sortent (cases de
 -- K.sanLineMeters m, K.sanLineBinsMax au plus).
 sanOutDwell=0.3,sanOutKmh=40,sanStrikeGap=4,sanLineCars=3,sanLineMeters=25,sanLineBinsMax=4000,
 -- Virage coupé : gain minimal (s) sur une portion de K.sanCutMinDist à K.sanCutMaxDist m ; coupure des gaz progressive
 -- vers K.sanCutThrottle (rampe par seconde), en ligne droite (accélération latérale K.sanStraightLat m/s² au plus), sans freinage,
 -- au-dessus de K.sanCutMinKmh km/h, personne à moins de K.sanCutBehind m derrière ; sinon pénalité de temps après
 -- K.sanCutDeferMax s.
 sanCutGain=0.3,sanCutMinDist=10,sanCutMaxDist=600,sanCutBinsMax=400,sanCutThrottle=0.35,sanCutRampDown=1.3,sanCutRampUp=2,
 sanCutMinKmh=80,sanCutBehind=30,sanCutDeferMax=90,sanCutBrake=0.1,
 -- Course : rien de jugé les K.sanGraceStart premières secondes ; aucun arrêt de pénalité avant K.sanServeAfterStart s.
 sanGraceStart=30,sanServeAfterStart=30,
 -- Voie des stands : excès de vitesse après K.sanPitSpeedGrace s dans la voie, au-delà de K.sanPitSpeedMargin km/h,
 -- K.sanPitSpeedDwell s de suite (limite d'AC, K.sanPitLimitDefault sans lecture) ; sortie plus de K.sanPitExitMargin m
 -- avant la jonction apprise (K.sanPitExitSamples sorties au moins, K.sanPitExitLane s dans la voie).
 sanPitSpeedGrace=4,sanPitSpeedMargin=6,sanPitSpeedDwell=1.5,sanPitLimitDefault=80,sanPitExitMargin=40,sanPitExitSamples=3,sanPitExitLane=5,
 -- Contresens au-dessus de K.sanWrongWayKmh km/h ; drive-through non purgé : K.sanDriveTime s au résultat (stop-and-go :
 -- son arrêt en plus) ; place à rendre : dépassement jusqu'à K.sanGiveBackWindow s après le retour en piste.
 sanWrongWayKmh=20,sanDriveTime=20,sanGiveBackWindow=3,
 -- Diagnostic et annonces : K.sanRowsMax événements, K.sanClassRows lignes de classement, K.sanClassLog places au
 -- journal ; une annonce toutes les K.sanNoticeGap s au plus ; app arrêtée plus de K.sanIdleGap s : états passagers oubliés.
 sanRowsMax=8,sanClassRows=4,sanClassLog=20,sanNoticeGap=6,sanIdleGap=1,
 -- Passage de pénalité : pas de tour de sortie (stratégie, cmd.noOutLap) jusqu'à K.sanNoOutLap s après la sortie de la voie.
 sanNoOutLap=2}
-- Fusion 1.42 : fin de relais étirée (tours au-delà du seuil d'usure, multipliés par 0,5 + prise de risque) ; pas de
-- couverture avec des pneus usés à moins de strategyCoverWear fois le seuil ; rythme relatif borné (départ arrêté).
local k142merge={strategyStretchLaps=2,strategyCoverWear=0.35,paceRatioLow=0.6,paceRatioHigh=1.4,
 -- Relecture SANCTIONS : faux départ d'une IA (mouvement tenu aiJumpDwell s, plus de aiJumpMinMove m) ; coupure des gaz
 -- (voiture derrière à moins de max(sanCutBehind, sanCutBehindTime s d'approche) ou collision dans moins de sanCutTtc s,
 -- reprise au-delà de sanCutResume m ; ligne droite : accélération latérale d'au plus sanStraightLat m/s² ; jamais dans
 -- les sanCutAfterRejoin s après un retour en piste ni les sanCutAfterStart s après le départ) ; place à rendre (plancher
 -- de vitesse : allure de la voiture doublée moins sanGiveBackFloorDrop km/h, au moins sanGiveBackPaceFloor fois l'allure
 -- apprise ; annulée si la voiture doublée roule sous sanGiveBackSlowPace fois la sienne) ; pénalité jamais purgeable
 -- (aucune IA entrée aux stands après sanNoPitLaps tours d'appel) ; sortie due à une manœuvre de l'app (décalage au-delà
 -- de sanAppOffset) ; vitesse limite des stands lue sous sanPitLimitMin km/h ignorée ; sortie de la voie confirmée après
 -- sanLaneDebounce s ; zone ignorée : sanLineCars IA en sanLineWindow s, oubliée après sanLineDecay s sans sortie.
 aiJumpDwell=0.5,aiJumpMinMove=1,sanCutBehindTime=4,sanCutTtc=5,sanCutResume=50,sanStraightLat=2,sanCutAfterRejoin=3,sanCutAfterStart=10,
 sanGiveBackFloorDrop=25,sanGiveBackPaceFloor=0.7,sanGiveBackSlowPace=0.6,sanNoPitLaps=2,sanAppOffset=0.3,sanPitLimitMin=40,sanLaneDebounce=1,
 sanLineWindow=300,sanLineDecay=1800}
-- Beta 1.44 (essais du 4 novembre : l'IA restait derrière le joueur qui ralentissait et se rangeait) : hors course, joueur
-- « lent » sous playerSlowRatio fois l'allure libre de l'IA ici (inconnue : sous speedMinPass*playerCrawlRatio km/h) ;
-- invitation hors course jusqu'à inviteLatAccel m/s² d'accélération latérale ; voiture sortie des stands depuis moins de
-- mergeExitGrace s jamais prise pour une voiture qui arrive à la jonction ; véhicule lent devant le joueur : au moins
-- slowVehicleAhead m devant lui pour être relevé (gardé ensuite jusqu'à slowVehicleBehind m derrière).
local k144={playerSlowRatio=0.85,playerCrawlRatio=1.25,inviteLatAccel=4,mergeExitGrace=10,slowVehicleAhead=10}
-- Beta 1.47 (journaux du 4 novembre) : départ (lancement tenu jusqu'au premier freinage, radar plafonné), défense,
-- boucles de dépassement, cessions inutiles hors course, limites de piste après un contact, drapeau bleu, journal.
local k147={startYaw=0.2,startYawHold=0.3,startBrakeKmh=80,startAnticipate=2.5,radarStartBrakeMax=0.18,radarStartFollowTime=0.6,radarStartFollowMin=8,radarStartLift=0.3,
 defenseLatMin=0.5,defenseSaMax=20,defenseTTCMin=1.5,defenseCorner=0.9,defenseRunTime=2,defenseLogGap=20,passIgnoreCloseMult=2.5,
 followerStallTimeOff=3.5,sanContactGrace=3,blueClearTime=5,fuelLogStep=5,flagLeftoverTries=3}
-- Beta 1.47 : premier tour attentif (src/firstlap.lua). Fin : ligne franchie (passage dans les firstLapLineGrace s
-- ignoré), peloton étiré (plus de firstLapSpread s devant et derrière pendant firstLapSpreadTime s), firstLapMax s ;
-- rendu en firstLapRelease s. Écart en temps : prudence jusqu'à x firstLapFollowCaution sous firstLapGapMin s, rien
-- au-delà de firstLapGapTime s. Anticipation : prudence x firstLapBrakeCaution à moins de firstLapAnticipate s d'un
-- point de freinage appris (IA libre devant, personne à moins de firstLapPointFree s, depuis firstLapPointKmh km/h,
-- en ligne droite) ou derrière une voiture qui freine, avec une voiture à moins de firstLapGapTime s devant. Radar :
-- levée de pied seule au-dessus de firstLapBrakeTTC s du contact. Dépassement : vraie ligne droite (firstLapPassCorner),
-- avance x firstLapPassMargin, couloir x firstLapCorridor. Évitement : voiture sous firstLapAvoidPct de l'allure du
-- peloton. Agressivité au plus firstLapAggr de la base. Écarts en temps : vitesse plancher firstLapSpeedMin m/s.
-- Prudence d'ensemble au plus firstLapCautionMax fois la prudence de base (hors jaune, neutralisation, rouge).
-- Double jaune, allure inconnue (IA) : repli à yellowUnknownPct de la vitesse maximale vue de la voiture (vitesses au-delà
-- de topKmhMax km/h ignorées), au moins yellowSpeedKmh.
-- Drapeau rouge (décision du pilote) : voitures immobilisées depuis redIncidentStill s à cause d'un incident (dégâts,
-- tête-à-queue, plus de redOffLine m hors de la trajectoire ou hors piste, ou arrêtée seule), jamais celles qui attendent
-- intactes dans la file ; piste bloquée : aucun passage de redPassWidth m entre les voitures accidentées à moins de
-- redBlockSpan m (gabarit plus redBlockMargin m), largeur inconnue redTrackHalf m de chaque côté.
local k147fl={firstLapLineGrace=10,firstLapSpread=2,firstLapSpreadTime=3,firstLapMax=180,firstLapRelease=3,firstLapPointMerge=50,
 firstLapPoints=32,firstLapPointKmh=60,firstLapPointCorner=0.8,firstLapPointFree=1,firstLapSpeedMin=10,firstLapGapMin=0.25,firstLapGapTime=0.8,
 firstLapFollowCaution=1.3,firstLapAnticipate=2,firstLapBrakeCaution=1.25,firstLapCareRise=1,firstLapCareFall=0.5,firstLapBrakeTTC=0.8,firstLapLastTTC=0.4,
 firstLapPassCorner=0.97,firstLapPassMargin=1.5,firstLapCorridor=1.3,firstLapAvoidPct=0.3,firstLapAggr=0.85,firstLapCautionMax=1.6,
 yellowUnknownPct=0.35,topKmhMax=450,
 redIncidentStill=10,redOffLine=4,redBlockSpan=40,redBlockMargin=0.3,redPassWidth=2.5,redTrackHalf=5}
for _,block in ipairs({k142schema,k142aero,k142strategy,k142sanctions,k142merge,k144,k147,k147fl}) do for key,value in pairs(block) do assert(M.K[key]==nil,key); M.K[key]=value end end
for _,key in ipairs({'passIgnoreUntil','yieldIgnoreUntil'}) do M.timerFields[#M.timerFields+1]=key end
-- Beta 1.41 (sessions du 3 novembre, Beta 1.40) : bandeaux qu'AC dessine lui-même malgré l'option de CSP « Hide system
-- messages » (coupe de piste, pénalités ; textes relevés dans acs.exe et dans les journaux) ; motifs Lua sur le titre
-- ou la description en majuscules. L'overlay ne les reprend plus (pas de doublon).
M.acDrawnMessages={'^CUT DETECTED','LAP WILL NOT COUNT','^PENALTY','SLOW DOWN FOR','SLOW DOWN TO','BEFORE THE END OF CURRENT LAP',
 'DRIVE ?%-?THROUGH','STOP ?& ?GO','STOP AND GO','JUMP ?%-?START','DISQUALIFIED'}
function M.defaults(profile)
 local r={schemaVersion=M.version,classPatterns='',sport='',configured=false}
 for _,s in ipairs(M.schema) do r[s.key]=s.defaults[profile] end
 for _,group in ipairs(M.sections) do r['section_'..group]=false end
 -- Hotlap : onglet Règles seul coché (règles de base) ; drapeaux, panneau et bip du DRS, aucune IA à piloter.
 if profile=='H' then r.section_rules=true end
 -- Panneaux lumineux (Beta 1.37) : cochés dans chaque profil.
 r.section_lights=true
 return r
end
-- Onglets différents du défaut du profil (Hotlap : onglet Règles coché par défaut).
function M.sectionsChanged(profile,p)
 for _,group in ipairs(M.sections) do
  local key=sectionKeys[group]
  if (p[key]==true)~=(profile=='H' and group=='rules' or group=='lights') then return true end
 end
 return false
end
function M.anySection(p)
 for _,group in ipairs(M.sections) do if group~='lights' and p[sectionKeys[group]]==true then return true end end
 return false
end
local function choice(v,list) for _,x in ipairs(list) do if x==v then return true end end return false end
function M.patterns(text,out)
 out=out or {}; for i=#out,1,-1 do out[i]=nil end
 if type(text)~='string' or #text>M.K.maxPatterns*(M.K.maxPatternLength+4) then return out,false end
 for pattern,class in text:gmatch('([%w_%-]+)%s*:%s*([1-4])') do
  if #pattern>M.K.maxPatternLength or #out>=M.K.maxPatterns then return out,false end
  out[#out+1]={pattern=pattern:lower(),class=tonumber(class)}
 end
 local rest=text:gsub('[%w_%-]+%s*:%s*[1-4]',''):gsub('[%s,;]','')
 return out,rest==''
end
-- 2.0.9.1 (demande du pilote du 11 décembre : choisir la classe des modèles de la session au lieu de saisir un motif) :
-- motif d'un modèle (dossier) : la plus longue suite de lettres, chiffres, _ et - de son nom en minuscules, au plus
-- K.maxPatternLength caractères (contenue dans le dossier : la voiture est bien reconnue).
-- 2.0.9.1 (journaux d'un joueur, 11 décembre : profil Course choisi à la main pendant les qualifications ; IA qui
-- attendaient à leur stand jugées bloquées, retirées, puis immobiles sur la grille de la course ; décision du pilote du
-- 14 décembre) : vraie séance de course : profil Course et séance qui n'est ni des essais (1) ni des qualifications (2)
-- d'après CSP. Remplacement, retrait et réveil des IA arrêtées, sanctions de course : seulement là.
-- Relecture du 14 décembre : même lecture du genre de séance que M.autoProfile (race.ini d'abord, sinon CSP).
function M.sessionKind(frame)
 local declared=frame.configType~=nil and frame.configType>=1 and frame.configType<=7
 return declared and frame.configType or frame.type
end
function M.realRace(e,frame)
 if e.profile~='C' or frame==nil then return false end
 local kind=M.sessionKind(frame)
 return kind~=1 and kind~=2
end
function M.modelKey(id)
 if type(id)~='string' then return nil end
 local best=''
 for run in id:lower():gmatch('[%w_%-]+') do if #run>#best then best=run end end
 if best=='' then return nil end
 return best:sub(1,M.K.maxPatternLength)
end
-- Classe donnée à un modèle par les motifs (premier motif contenu dans son dossier, comme src/classes.lua), ou nil (auto) ;
-- avec le motif qui la donne.
function M.modelClass(patterns,id)
 if type(id)~='string' then return nil end
 local low=id:lower()
 for j=1,#patterns do if low:find(patterns[j].pattern,1,true) then return patterns[j].class,patterns[j].pattern end end
 return nil
end
-- Nouveau texte des motifs après le choix d'une classe (1 à K.classPatternClassMax, nil = auto) pour un modèle : son
-- motif retiré puis, une classe choisie, remis juste avant le premier motif qui reconnaît ce modèle (il gagne). Renvoie
-- nil et 'invalid' (texte libre invalide) ou 'full' (K.maxPatterns motifs déjà).
function M.setModelClass(text,id,class)
 local key=M.modelKey(id); if not key then return nil,'invalid' end
 local rows,valid=M.patterns(text,{})
 if not valid then return nil,'invalid' end
 for j=#rows,1,-1 do if rows[j].pattern==key then table.remove(rows,j) end end
 if class then
  if #rows>=M.K.maxPatterns then return nil,'full' end
  local low=id:lower(); local at=#rows+1
  for j=1,#rows do if low:find(rows[j].pattern,1,true) then at=j; break end end
  table.insert(rows,at,{pattern=key,class=class})
 end
 local parts={}
 for j=1,#rows do parts[j]=rows[j].pattern..':'..rows[j].class end
 return table.concat(parts,',')
end
function M.validate(profile,input,out)
 out=out or {}; local errors=0
 -- Migration v0 : mêmes clés reconnues. Version future (Beta 1.35 : après un retour à une version précédente) : chaque
 -- clé connue validée une à une, sections gardées, numéro le plus haut gardé à l'enregistrement ; jamais les défauts.
 if input.schemaVersion~=nil and (not U.finite(input.schemaVersion) or input.schemaVersion<0 or input.schemaVersion%1~=0) then input=M.defaults(profile); errors=errors+1 end
 local newer=input.schemaVersion~=nil and input.schemaVersion>M.version
 for _,s in ipairs(M.schema) do
  local v=input[s.key]; local good
  -- Beta 1.51 (demande du pilote) : arrêt obligatoire oui ou non ; 2 ou 3 arrêts enregistrés avant deviennent 1.
  if s.key=='mandatoryStops' and U.finite(v) and v>1 and v<=3 then v=1 end
  if s.min then good=U.finite(v) and v>=s.min and v<=s.max
  elseif s.choices then good=choice(v,s.choices) else good=type(v)=='boolean' end
  if not good then v=s.defaults[profile]; if not (input.schemaVersion==2 and (s.key=='weatherTyresEnabled' or s.key=='rainGripBoostPct')) then errors=errors+1 end end
  out[s.key]=v
 end
 for _,group in ipairs(M.sections) do
  local active=(input.schemaVersion==M.version or input.schemaVersion==2 or newer) and input[sectionKeys[group]]==true
  -- Panneaux lumineux (Beta 1.37) : section absente d'un enregistrement plus ancien, cochée comme son défaut.
  if group=='lights' and input[sectionKeys[group]]==nil then active=true end
  if group=='weather' and input.schemaVersion==2 then active=input.section_endurance==true and input.weatherAdaptation==true end
  out[sectionKeys[group]]=active
 end
 for _,s in ipairs(M.schema) do if M.hidden(profile,s.key) then out[s.key]=s.defaults[profile] end end
 for _,pair in ipairs({{'yieldHoldAfterMin','yieldHoldAfterMax'},{'reactMin','reactMax'},{'awMin','awMax'},{'lapseIntervalMin','lapseIntervalMax'},{'lapseDurMin','lapseDurMax'},{'lapseDropMin','lapseDropMax'},{'incidentStopMin','incidentStopMax'},{'pitWindowOpenPct','pitWindowClosePct'}}) do
  if out[pair[1]]>out[pair[2]] then out[pair[2]]=out[pair[1]]; errors=errors+1 end
 end
 out.sport=Sport.info[input.sport] and input.sport or ''
 local _,valid=M.patterns(input.classPatterns); out.classPatterns=valid and input.classPatterns or ''
 if not valid then errors=errors+1 end
 for key in pairs(M.integerKeys) do out[key]=math.floor(out[key]+0.5) end
 -- Jaune des panneaux : signal de base, toujours envoyé.
 out.lightsYellow=true
 out.schemaVersion=newer and input.schemaVersion or M.version
 -- Migration : un profil ayant déjà une section active est considéré comme réglé.
 out.configured=input.configured==true or M.sectionsChanged(profile,out)
 return out,errors
end
function M.validateGlobals(input,out)
 out=out or {}; local errors=0
 -- Version future : clés connues validées une à une (retour à une version précédente), numéro le plus haut gardé.
 if input.schemaVersion~=nil and (not U.finite(input.schemaVersion) or input.schemaVersion<0 or input.schemaVersion%1~=0) then input=M.globalDefaults; errors=errors+1 end
 local newer=input.schemaVersion~=nil and input.schemaVersion>M.version
 for k,d in pairs(M.globalDefaults) do
  local v=input[k]; local valid=type(v)==type(d)
  if type(d)=='number' then valid=U.finite(v); local r=M.globalBounds[k]; if valid and r then valid=v>=r[1] and v<=r[2] end end
  if M.globalChoices[k] then valid=choice(v,M.globalChoices[k]) end
  if k=='floodBackup' or k=='floodWritten' then valid=type(v)=='string' and #v<=M.K.floodBackupBytes and not v:find('%c') end
  if k=='loadedPreset' then valid=type(v)=='string' and #v<=M.K.presetNameBytes+M.K.loadedPresetPrefix and not v:find('%c') end
  if k=='builtinMarks' then valid=type(v)=='string' and #v<=M.K.builtinMarksBytes and v:match('^[%w=,]*$')~=nil end
  if k=='retouched' then valid=type(v)=='string' and #v<=M.K.retouchedBytes and v:match('^[%w_=,;]*$')~=nil end
  if k=='overlayLayout' then valid=type(v)=='string' and #v<=160 and v:match('^[%d,;%-]*$')~=nil end
  if k=='overlayParts' then valid=type(v)=='string' and #v<=160 and v:match('^[%d,;%-]*$')~=nil end
  if k=='safetyCarModel' then valid=type(v)=='string' and #v<=M.K.metadataLength and v:match('^[%w_%-%.]*$')~=nil end
  if (k=='offsetSign' or k=='sideSign') and valid then valid=v==-1 or v==0 or v==1 end
  if not valid then v=d; errors=errors+1 end
  out[k]=v
 end
 out.seed=math.floor(out.seed); out.dataRevision=math.floor(out.dataRevision); out.schemaVersion=newer and input.schemaVersion or M.version
 if out.loadedPreset~='' then out.presetsUsed=true end
 return out,errors
end
-- Relecture 1.62 (S8, puis sans état global) : track et length (circuit de la session, facultatifs) choisissent la base
-- de « Multi-class endurance » en journée circuit ; inconnus : « Journée circuit ».
function M.preset(name,profile,out,track,length)
 local p=(name=='Nordschleife' or name=='Circuit') and 'J' or name=='Essais' and 'P' or name=='Qualifications' and 'Q' or name=='Endurance' and profile or 'C'
 out=M.validate(p,M.defaults(p),out)
 -- Beta 1.62 (audit des règles, I2 ; relecture S8) : « Multi-class endurance » en journée circuit : base du circuit de
 -- la session, Nordschleife (serrer à droite) sur la Nordschleife, « Journée circuit » ailleurs.
 local base=presetSections[name] and name or p=='J' and (track~=nil and M.trackDayPreset(track,length or 0) or 'Circuit') or 'Course'
 local sections=presetSections[base]
 for _,group in ipairs(M.sections) do out['section_'..group]=sections[group]==true end
 for key,value in pairs(presetValues[base]) do out[key]=value end
 local endurance=name=='Endurance' and profile~='Q' and profile~='P'
 if endurance then out.section_endurance=true; out.enduranceOverlay=true; out.multiClass=true; out.lapseEnabled=true end
 -- Beta 1.62 (décision 7 du pilote) : multi-classes en course : retardataires et classes nuancés.
 if name=='Endurance' and profile=='C' then out.classNuance=true end
 out.configured=true
 return out
end
function M.on(p,group) return p[sectionKeys[group]]==true end
function M.any(p)
 for _,group in ipairs(M.sections) do if group~='globals' and group~='lights' and M.on(p,group) then return true end end
 return false
end

-- Resolve the section switches once per group. Live edits are reflected
-- immediately, even when a profile is supplied by another local app.
local effectiveGroups
local function runtimeKeys()
 local groups={size=#M.schema}
 for _,name in ipairs(M.sections) do
  local list={section=sectionKeys[name],defaults={}}
  groups[#groups+1]=list; groups[name]=list
 end
 local live={}
 for _,s in ipairs(M.schema) do
  -- 2.0.6 t (passe 17, choix du pilote du 25 novembre) : début de session (M.spawnKeys, intertitre « Début de session »
  -- de l'onglet Général) appliqué aussi onglet Général décoché.
  if s.group=='general' and M.spawnKeys[s.key] then live[#live+1]=s.key
  else
   local list=groups[s.group]; list[#list+1]=s.key; list.defaults[#list]=s.defaults
  end
 end
 groups.live=live
 return groups
end
-- Les valeurs sauvegardées restent intactes ; seules les sections cochées sont appliquées.
function M.effective(profile,p,out)
 out=out or {}
 if not effectiveGroups or effectiveGroups.size~=#M.schema then effectiveGroups=runtimeKeys() end
 local groups=effectiveGroups
 for i=1,#groups do
  local list=groups[i]; local on=p[list.section]==true
  out[list.section]=on
  if on then for j=1,#list do local k=list[j]; out[k]=p[k] end
  else for j=1,#list do out[list[j]]=list.defaults[j][profile] end end
 end
 for j=1,#groups.live do local k=groups.live[j]; out[k]=p[k] end
 -- Turning off level management must not silently enable physics assists.
 out.realisticPace=p.realisticPace==true
 out.sport=M.on(p,'rules') and not M.solo(profile) and p.sport or ''
 out.classPatterns=M.on(p,'endurance') and p.classPatterns or ''
 -- Beta 1.59 (décision du pilote) : onglet Général décoché = IA d'origine (niveau, agressivité, prudence, sans écart).
 -- 2.0.6 t (passe 17, choix du pilote du 25 novembre) : la répartition des IA et les sorties des stands étalées du début de
 -- session restent appliquées (avant : départ laissé au jeu, AI flood de CSP rendu).
 if not M.on(p,'general') then out.paceSpreadPct=0; out.aggrSpreadPct=0; out.cautSpreadPct=0; out.brakeZonePct=100 end
 if not M.on(p,'yield') then out.yieldEnabled=false; out.pressureEnabled=false; out.qualiTraffic=false; out.qualiCoolLaps=false; out.qualiRuns=false; out.qualiFormat=false end
 if not M.on(p,'blue') then out.blueFlagEnabled=false end
 if not M.on(p,'flash') then out.flashMode='never'; out.hornEnabled=false; out.aiFlashEnabled=false end
 if not M.on(p,'overtake') then out.overtakeEnabled=false; out.defenseEnabled=false; out.slipstreamEnabled=false end
 if not M.on(p,'human') then out.paceDriftPct=0; out.personalLineJitter=0; out.laneBiasEnabled=false; out.lapseEnabled=false; out.mistakesEnabled=false end
 if not M.on(p,'start') then out.startDelay=0; out.startRelax=0; out.startCautionMult=1; out.startAggrMult=1; out.startLaneHold=false; out.firstLapCare=false end
 if not M.on(p,'accidents') then
  out.obstacleEnabled=false; out.contactRecovery=false; out.incidentStop=false; out.yellowEnabled=false; out.yellowHud=false; out.playerPenalties=false; out.aiPenalties=false
  -- Neutralisations et drapeau rouge restent signalés (et leur delta bipé) tant que l'onglet Règles agit.
  if M.on(p,'rules') then out.yellowMessage=p.yellowMessage; out.flagPanel=p.flagPanel; out.deltaBeeps=p.deltaBeeps else out.yellowMessage=false; out.flagPanel=false; out.deltaBeeps=false end
 end
 if not M.on(p,'rules') then
  out.noMoveBraking=false; out.neutralization='local'; out.mandatoryStops=0; out.minPitTime=0; out.maxStintMin=0
  out.overtakeMode=false; out.bopEnabled=false; out.proAmEnabled=false; out.predictableSlowClass=false; out.redFlagEnabled=false; out.drsAssist=false
  -- Ni DRS coupé par les règles, ni DRS des IA ouvert par l'app : décocher l'onglet arrête toute la section.
  out.rulesDrs=false; out.aiDrs=false; out.pitsClosed='open'; out.redFlagWork=false; out.pitRepair=false
  -- Beta 1.52 (relecture) : voiture de sécurité en escalade coupée aussi (src/incidents.lua), défaut vrai en course.
  out.safetyCarEscalation=false
 end
 -- Volume des bips : préférence du pilote, aussi pour le delta d'une zone jaune quand l'onglet Règles est décoché.
 out.drsBeepVolume=p.drsBeepVolume
 if not M.on(p,'endurance') then out.enduranceOverlay=false; out.multiClass=false; out.stintLevelSwing=0; out.stintDegradationPct=0 end
 if not M.on(p,'weather') then out.weatherAdaptation=false; out.weatherTyresEnabled=false; out.rainGripBoostPct=0; out.weatherMessage=false end
 -- Beta 1.42 : fonctions des sections décochées coupées (aspiration, air sale, fin de course, pneus, stratégie, sanctions).
 if not M.on(p,'overtake') then out.towBreakEnabled=false; out.dirtyAirEnabled=false; out.finalLapsEnabled=false end
 if not M.on(p,'weather') then out.outLapEnabled=false; out.lockWearEnabled=false end
 if not M.on(p,'strategy') then out.strategyEnabled=false; out.failuresEnabled=false end
 if not M.on(p,'sanctions') then for _,key in ipairs(M.sanctionSwitches) do out[key]=false end end
 -- Beta 1.60 : réglages des sections décochées coupés (départ : départ arrêté d'AC).
 if not M.on(p,'human') then out.fineInputs=false; out.dynamicPersona=false end
 if not M.on(p,'lateral') then out.rearAwareness=false; out.aiTurnSignals=false; out.altLines=false end
 if not M.on(p,'overtake') then out.passAid=false end
 if not M.on(p,'weather') then out.wearPace=false end
 if not M.on(p,'strategy') then out.strategySmart=false end
 if out.realisticPace then out.rainGripBoostPct=0; out.overtakeModeBoostPct=0 end
 if not M.on(p,'start') then out.raceStart='standing'; out.startStyle='normal' end
 return out
end
function M.effectiveGlobals(g,p,out)
 out=out or {}; for key,value in pairs(g) do out[key]=value end
 if not M.on(p,'globals') then
  for _,key in ipairs(M.globalRuntimeKeys) do out[key]=M.globalDefaults[key] end
 end
 if p.realisticPace then out.useGripBoost=false end
 return out
end
-- Relecture 1.62 (S9) : la défense n'agit qu'en course (profile connu : ignorée ailleurs).
function M.needsOffset(p,profile)
 return p.yieldEnabled or p.blueFlagEnabled or p.flashMode~='never' or p.overtakeEnabled or p.defenseEnabled and (profile==nil or profile=='C') or p.obstacleEnabled or p.laneBiasEnabled or p.personalLineJitter>0 or p.multiClass
end
local function equal(a,b) return a==b or type(a)=='number' and type(b)=='number' and math.abs(a-b)<1e-6 end
-- Valeurs de la 1.2.0 changées depuis : espacement de la journée circuit (Beta 1.20).
local trafficOld={trafficGapSeconds=1.2,trafficVariation=35,trafficMaxReduction=10}
-- Départ de course jusqu'à la Beta 1.23 (profil Course) : prudence ×1,6 et agressivité ×0,6, trop frileux en peloton.
local startOld={startCautionMult=1.6,startAggrMult=0.6}
-- Départ de course jusqu'à la Beta 1.26 (profil Course) : attente de 12 s, détente de 12 s, maintien de ligne ;
-- la Beta 1.27 reprend le profil personnalisé « Course Test » du pilote (1 s, 25 s, sans maintien de ligne).
-- Reconnaissance des préréglages 1.2.0 : seules l'attente et la détente y figuraient.
local startOld126={startDelay=12,startRelax=12}
local startMoved127={startDelay=12,startRelax=12,startLaneHold=true}
-- Portée des appels de phares jusqu'à la Beta 1.28 (aussi celle des préréglages 1.2.0).
local flashOld128={J=120,P=150,Q=150,C=100,H=120}
local flashCloseOld128={J=5,P=4,Q=4,C=6,H=5}
-- Interrupteurs indépendants des jeux de règles (Beta 1.19) : ignorés pour reconnaître un jeu (interface, journal).
M.switchKeys={mandatoryStops=true,safetyCarEscalation=true}
-- Préréglage intégré 1.2.0 resté strictement identique dans ce profil, ou nil.
function M.legacyMatch(profile,p)
 if p.classPatterns~='' then return nil end
 local base=M.validate(profile,M.defaults(profile),{})
 for _,name in ipairs(legacyCandidates[profile] or {}) do
  local endurance=name=='Endurance'
  local sections=legacySections[endurance and (profile=='J' and 'Nordschleife' or 'Course') or name]
  local same=true
  for _,s in ipairs(M.schema) do
   if not newKeys[s.key] then
    local expected=trafficOld[s.key] or s.key=='flashRange' and flashOld128[profile] or s.key=='flashCloseAdvantage' and flashCloseOld128[profile] or profile=='C' and (startOld[s.key] or startOld126[s.key]) or base[s.key]
    if endurance and (s.key=='enduranceOverlay' or s.key=='multiClass' or s.key=='lapseEnabled') then expected=true end
    if not equal(p[s.key],expected) then same=false; break end
   end
  end
  for _,group in ipairs(M.sections) do
   if not same then break end
   local expected=legacyGroups[group]==true and (sections[group]==true or endurance and group=='endurance')
   if group~='lights' and p['section_'..group]~=expected then same=false end
  end
  if same then return name end
 end
 return nil
end
-- Profil ou préréglage personnel antérieur à la 1.3.0 : l'évitement des obstacles suit ses clés dans l'onglet Accidents,
-- sans les nouveautés (drapeaux jaunes, arrêt des IA accidentées).
function M.upgradeObstacles(p) if p.section_start==true and not p.section_accidents then p.section_accidents=true; p.yellowEnabled=false; p.incidentStop=false end end
-- Migration unique des données enregistrées. 1.2.0 : un profil identique à un préréglage intégré reçoit sa version
-- 1.3.0 ; un profil modifié reste tel quel, sauf l'évitement des obstacles qui suit ses clés dans l'onglet Accidents.
-- Révisions par profil, communes aux profils enregistrés et aux préréglages personnels (from : révision des données).
-- Révision 5 (Beta 1.8) : temps delta assoupli ; un profil resté sur l'ancien défaut (0,10 s) passe au nouveau.
-- Beta 1.52 (relecture) : le maintien de ligne au départ, coupé par défaut dans tous les profils, n'a plus de migration.
-- Révision 6 (Beta 1.9) : règles GT conformes au règlement SRO (stands ouverts sous FCY) ; seuls les
-- profils qui portaient exactement les anciennes règles GT changent. Renvoie la liste des changements faits.
-- _preset : vrai pour un préréglage personnel (src/presets.lua) ; plus lu depuis la Beta 1.52, gardé pour ses appels.
-- Clés de règles apparues après les révisions qui jugent un jeu de règles : ignorées par ces révisions.
local keys18={safetyCarEscalation=true}
M.dataRevision=26
function M.migrateProfile(profile,p,from,_preset,out)
 out=out or {}
 if from<5 and equal(p.deltaTolerance,0.1) then p.deltaTolerance=M.defaults(profile).deltaTolerance; out[#out+1]=profile..':delta' end
 if from<6 and not M.solo(profile) and p.pitsClosed=='pitFcy' then
  p.pitsClosed='open'
  if M.ruleCategory(profile,p,keys18)=='GT' then out[#out+1]=profile..':regles GT' else p.pitsClosed='pitFcy' end
 end
 -- Révision 7 (Beta 1.12) : erreurs de pilotage dans toutes les sessions ; l'ancien défaut hors course (décoché)
 -- prend le nouveau, et la fréquence de la journée circuit restée à l'ancien défaut aussi.
 if from<7 and profile~='C' then
  if p.mistakesEnabled==false then p.mistakesEnabled=true end
  if M.solo(profile) and equal(p.mistakeRate,0.5) then p.mistakeRate=M.defaults(profile).mistakeRate end
 end
 -- Révision 8 (Beta 1.15) : un profil Hotlap encore vide et jamais réglé prend son défaut (onglet Règles seul).
 if from<8 and profile=='H' and not p.configured and not M.anySection(p) then p.section_rules=true end
 -- Révision 7 : carburant ; un jeu de règles F1 ou GT resté intact (lu avec le défaut, ravitaillement) le suit.
 if from<7 and not M.solo(profile) and p.pitFuel=='refuel' then
  p.pitFuel='plan'
  local category=M.ruleCategory(profile,p,keys18)
  if category~='F1' and category~='F1_2026' and category~='GT' then p.pitFuel='refuel' end
 end
 -- Révisions 10 et 11 (Beta 1.18 et 1.19) : voiture de sécurité en escalade, activée par défaut en course avec tous les
 -- jeux de règles (essais, qualifications et course, comme son interrupteur).
 if from<11 and not M.solo(profile) then p.safetyCarEscalation=true end
 -- Révision 12 (Beta 1.20) : espacement de la journée circuit élargi ; des valeurs restées aux anciens défauts les
 -- suivent, des valeurs réglées restent telles quelles.
 if from<12 then
  local moved=false
  for key,old in pairs(trafficOld) do if equal(p[key],old) then p[key]=M.defaults(profile)[key]; moved=true end end
  if moved and profile=='J' then out[#out+1]='J:espacement' end
 end
 -- Révision 16 (Beta 1.27) : départ de course du pilote ; des valeurs restées aux anciens défauts les suivent.
 if from<16 and profile=='C' then
  local moved=false
  for key,old in pairs(startMoved127) do if equal(p[key],old) then p[key]=M.defaults('C')[key]; moved=true end end
  if moved then out[#out+1]='C:depart' end
 end
 -- Révision 17 (Beta 1.29, demande du pilote) : appels de phares vus de plus loin et compris collé derrière ; des
 -- valeurs restées aux anciens défauts les suivent, des valeurs réglées restent telles quelles.
 if from<17 then
  local moved=false
  if equal(p.flashRange,flashOld128[profile]) then p.flashRange=M.defaults(profile).flashRange; moved=true end
  if equal(p.flashCloseAdvantage,flashCloseOld128[profile]) and not equal(p.flashCloseAdvantage,M.defaults(profile).flashCloseAdvantage) then p.flashCloseAdvantage=M.defaults(profile).flashCloseAdvantage; moved=true end
  if moved then out[#out+1]=profile..':phares' end
 end
 -- Révision 13 (Beta 1.24) : départ de course moins frileux ; des valeurs restées aux anciens défauts les suivent.
 if from<13 and profile=='C' then
  local moved=false
  for key,old in pairs(startOld) do if equal(p[key],old) then p[key]=M.defaults('C')[key]; moved=true end end
  if moved then out[#out+1]='C:depart' end
 end
 -- Révision 19 (Beta 1.42, demande du pilote) : stratégie et sanctions des IA ; un profil de week-end dont les règles de
 -- course sont cochées les reçoit cochées (Course : stratégie et sanctions ; Essais, Qualifications : sanctions).
 if from<19 and p.section_rules==true then
  if profile=='C' and not (p.section_strategy==true and p.section_sanctions==true) then p.section_strategy=true; p.section_sanctions=true; out[#out+1]='C:strategie et sanctions'
  elseif (profile=='P' or profile=='Q') and p.section_sanctions~=true then p.section_sanctions=true; out[#out+1]=profile..':sanctions' end
 end
 -- Révision 20 (Beta 1.47) : usure des pneus mesurée en jeu à 1 à 1,4 % par tour : le seuil de 75 % n'était jamais
 -- atteint ; un profil resté à l'ancien défaut prend le nouveau (30 %), une valeur réglée reste telle quelle.
 if from<20 and equal(p.strategyTyreWearPct,75) then p.strategyTyreWearPct=M.defaults(profile).strategyTyreWearPct; out[#out+1]=profile..':usure des pneus 30 %' end
 -- Révision 21 (Beta 1.49, demande du pilote) : attente au départ de course de 2 s au lieu de 1 ; un profil Course
 -- resté à l'ancien défaut prend le nouveau, une valeur réglée reste telle quelle.
 if from<21 and profile=='C' and equal(p.startDelay,1) then p.startDelay=M.defaults('C').startDelay; out[#out+1]='C:attente au depart 2 s' end
 return out
end
-- customs : préréglages personnels déjà lus (tableau de 1 à K.maxPresets, trous permis), pour la révision 22.
function M.migrate(g,profiles,customs)
 if g.dataRevision>=M.dataRevision then return nil end
 local upgraded={}
 -- Révision 4 (Beta 1.6) : première installation (aucune donnée enregistrée, aucun profil réglé) : comme un clic sur
 -- « Règles de base » ; Essais, Qualifications et Course reçoivent leur préréglage recommandé et les règles de base,
 -- la Journée circuit reste sans commande. Une installation existante n'est jamais modifiée.
 local fresh=g.dataRevision==0 and not g.presetsUsed
 -- Un profil compte comme réglé s'il l'est, ou si ses onglets diffèrent de son défaut (Hotlap : onglet Règles).
 for _,profile in ipairs(M.profiles) do
  local p=profiles[profile]
  if p.configured or M.sectionsChanged(profile,p) then fresh=false end
 end
 if g.dataRevision<1 then
  for _,profile in ipairs(M.profiles) do
   local p=profiles[profile]
   local name=M.legacyMatch(profile,p)
   if name then M.preset(name,profile,p); upgraded[#upgraded+1]=profile..':'..name else M.upgradeObstacles(p) end
  end
 end
 -- Révision 2 (1.5.0) : panneau de drapeaux seul, choix du pilote ; le drapeau jaune natif n'est plus imposé.
 if g.dataRevision<2 then for _,profile in ipairs(M.profiles) do profiles[profile].yellowHud=false end end
 -- Révision 3 (Beta 1.4) : jeux de règles réels.
 if g.dataRevision<3 then
  for _,profile in ipairs(M.profiles) do
   local name=M.migrateRules(profile,profiles[profile])
   if name and name~='base' then upgraded[#upgraded+1]=profile..':regles '..name end
  end
 end
 if fresh then M.applyRules('base',profiles) end
 for _,profile in ipairs(M.profiles) do M.migrateProfile(profile,profiles[profile],g.dataRevision,false,upgraded) end
 -- Révision 9 (Beta 1.16) : interface en anglais à la première installation ; une installation existante, utilisée
 -- jusque-là en français, le reste.
 if g.dataRevision<9 and not fresh then g.language='fr' end
 -- Révision 11 (Beta 1.19) : voiture de sécurité par défaut, la Ferrari 458 Italia Stage 3 du jeu de base, si aucune
 -- n'était choisie ; un modèle déjà choisi l'a été par le pilote.
 if g.dataRevision<11 and not fresh then g.safetyCarPicked=g.safetyCarModel~='' and g.safetyCarModel~=M.globalDefaults.safetyCarModel end
 if g.dataRevision<11 and g.safetyCarModel=='' then g.safetyCarModel=M.globalDefaults.safetyCarModel end
 -- Révision 13 (Beta 1.24) : radar avant (léger freinage d'appoint progressif) activé par défaut.
 if g.dataRevision<13 and g.useBrakeAssist==false then g.useBrakeAssist=true end
 -- Révision 14 (Beta 1.25) : sens latéral perdu (0 / 0) sur une installation existante, jamais remesuré depuis (une
 -- seule tentative par lancement) : aucun déplacement latéral n'était plus écrit. Il reprend la convention d'AC,
 -- -1 / -1, mesurée sur cette installation jusqu'à la Beta 1.8 ; la mesure la confirme ou la corrige ensuite.
 local restored=g.dataRevision<14 and not fresh and g.offsetSign==0 and g.sideSign==0
 if restored then g.offsetSign=-1; g.sideSign=-1 end
 -- Révision 15 (Beta 1.26, demande du pilote) : messages d'origine d'AC masqués par défaut, repris sur l'overlay.
 if g.dataRevision<15 then g.overlayBlockMessages=true end
 -- Révision 18 (Beta 1.37) : l'option globale des panneaux lumineux (Beta 1.32 à 1.36) devient la section propre de
 -- chaque profil ; l'option décochée par le pilote décoche la section partout (choix gardé). La clé globale n'est plus
 -- lue qu'ici.
 if g.dataRevision<18 and g.trackLights==false then for _,profile in ipairs(M.profiles) do profiles[profile].section_lights=false end end
 -- Révision 22 (Beta 1.52, relecture) : préréglage personnel chargé avant la Beta 1.51 (aucune marque « Perso ») : marqué
 -- une seule fois dans son profil, que le préréglage de la session ne le remplace pas.
 if g.dataRevision<22 and customs then local profile=M.markPersonal(g,customs); if profile then upgraded[#upgraded+1]=profile..':preset personnel garde' end end
 -- Révision 23 (2.0.4, pilote, 16 novembre : départs de 60 IA, installation neuve : sens latéral 0 / 0, aucune file tenue,
 -- les IA plongeaient toutes vers la trajectoire) : sens latéral encore inconnu (installation neuve, ou jamais mesuré
 -- depuis) : convention d'AC -1 / -1, provisoire ; la mesure (src/calibration.lua) tourne quand même et le confirme ou le
 -- corrige.
 local provisional=false
 if g.dataRevision<23 and M.K.signProvisional and g.offsetSign==0 and g.sideSign==0 then g.offsetSign=-1; g.sideSign=-1; g.signProvisional=true; provisional=true end
 -- Révision 24 (2.0.5 b, journal d'un joueur du 18 novembre : sens enregistré 1 / -1, les deux files du départ rangées
 -- du mauvais côté, accrochages à chaque départ ; une seule mesure de 15 cm suffisait et restait pour toujours ;
 -- décision du pilote : « corriger et réparer ») : sens enregistré différent de la convention d'AC (-1 / -1, la seule
 -- relevée sur toutes les installations mesurées) : remis à -1 / -1 provisoire ; la mesure (src/calibration.lua) le
 -- confirme, ou le corrige après K.signConfirm mesures contraires identiques de suite. Renvoie le sens qui était
 -- enregistré (texte), pour le journal.
 local repaired=nil
 if g.dataRevision<24 and M.K.signProvisional and (g.offsetSign~=0 or g.sideSign~=0) and not (g.offsetSign==M.K.signOffset and g.sideSign==M.K.signSide) then
  repaired=g.offsetSign..' / '..g.sideSign; g.offsetSign=M.K.signOffset; g.sideSign=M.K.signSide; g.signProvisional=true
 end
 if g.dataRevision==25 then M.repairCodex25(g,profiles,upgraded) end
 g.dataRevision=M.dataRevision
 return upgraded,fresh,restored,provisional,repaired
end

-- Revision 25 only ever came from the unreleased Codex build of 20-21 Dec 2026 (owner's machine): its migration
-- (upgradeWeekend) forced realistic pace, a 3 s yellow hold, the predictable slower class, the race start lane hold,
-- higher preset levels and a rule-set id that switched Q1/Q2/Q3 on. Owner's decision of 21 Dec (questionnaire,
-- « Réparation ciblée »): give back, once, every value still at what Codex forced and never retouched since.
-- Saves from the published 2.1.0 (revision 24) skip this and keep everything.
local codexLevel,codexSpread={P=99,Q=102,C=102},{P=4,Q=2,C=2}
local plainLevel,plainSpread={P=97,Q=100,C=100},{P=6,Q=3,C=2}
function M.repairCodex25(g,profiles,notes)
 for _,profile in ipairs(M.ruleProfiles) do
  local p=profiles[profile]
  if p then
   local touched=M.retouches(g,profile)
   local done={}
   if p.realisticPace==true and not touched.realisticPace then p.realisticPace=false; done[#done+1]='realisticPace' end
   if p.yellowHold==3 and not touched.yellowHold then p.yellowHold=10; done[#done+1]='yellowHold' end
   if p.predictableSlowClass==true and not touched.predictableSlowClass then p.predictableSlowClass=false; done[#done+1]='predictableSlowClass' end
   if profile=='C' and p.startLaneHold==true and not touched.startLaneHold then p.startLaneHold=false; done[#done+1]='startLaneHold' end
   if p.levelPct==codexLevel[profile] and not touched.levelPct then p.levelPct=plainLevel[profile]; done[#done+1]='levelPct' end
   if p.paceSpreadPct==codexSpread[profile] and codexSpread[profile]~=plainSpread[profile] and not touched.paceSpreadPct then p.paceSpreadPct=plainSpread[profile]; done[#done+1]='paceSpreadPct' end
   if (p.sport or '')~='' and not touched.sport then p.sport=''; done[#done+1]='sport' end
   if #done>0 then notes[#notes+1]=profile..':reparation 2.2.0 ('..table.concat(done,',')..')' end
  end
 end
end
-- Règles d'une catégorie, appliquées ensemble aux profils Essais, Qualifications et Course : clés de l'onglet
-- Règles de course (hors préférences du pilote) et réglages de double jaune propres à une catégorie (delta de zone,
-- Slow Zone, repli) de chaque profil de week-end ; un profil jamais réglé reçoit d'abord son préréglage recommandé.
-- Ces clés forment un axe indépendant des préréglages de session, qui les conservent.
local zoneRuleKeys={zoneDeltaPct=true,slowZoneKmh=true,yellowSpeedKmh=true}
M.ruleSchema={}
M.keptKeySet={classPatterns=true}; for _,key in ipairs(M.preferenceKeys) do M.keptKeySet[key]=true end
for _,s in ipairs(M.schema) do if s.group=='rules' and not M.keptKeySet[s.key] or zoneRuleKeys[s.key] then M.ruleSchema[#M.ruleSchema+1]=s end end
M.ruleSchema[#M.ruleSchema+1]={key='sport',defaults={P='',Q='',C='',J='',H=''}}
M.ruleKeySet={}
for _,s in ipairs(M.ruleSchema) do M.keptKeySet[s.key]=true; M.ruleKeySet[s.key]=true end
-- Beta 1.29 (demande du pilote) : un préréglage intégré ou personnel règle tout son profil, règles de championnat
-- comprises ; il ne garde que les préférences du pilote et les motifs de classes, aussi ignorés pour le reconnaître.
M.presetKeptKeySet={classPatterns=true}; for _,key in ipairs(M.preferenceKeys) do M.presetKeptKeySet[key]=true end
-- Beta 1.51 : tuile d'un préréglage intégré allumée sans comparer les règles de championnat (réglées pour le week-end,
-- gardées par le préréglage de la session).
M.presetMatchSkip={}; for key in pairs(M.presetKeptKeySet) do M.presetMatchSkip[key]=true end; for _,s in ipairs(M.ruleSchema) do M.presetMatchSkip[s.key]=true end
M.presetMatchSkip.raceStart=true -- 2.2.0 (21 déc., soir) : le départ suit le règlement choisi (GT et endurance : lancé), le préréglage reste reconnu
-- Réglage gardé par « Restaurer » et par un préréglage intégré : préférences du pilote, motifs de classes et règles de
-- championnat choisies ; en journée circuit, qu'aucun jeu de règles ne règle, les règles reviennent aussi au défaut.
function M.kept(profile,key) return M.keptKeySet[key] and (not M.solo(profile) or not M.ruleKeySet[key]) end
local function ruleValue(values,s,profile) local value=values[s.key]; if value==nil then return s.defaults[profile] end return value end
function M.restore(profile,p)
 local kept={}
 for _,group in ipairs(M.sections) do kept['section_'..group]=p['section_'..group] end
 for key in pairs(M.keptKeySet) do if M.kept(profile,key) then kept[key]=p[key] end end
 M.validate(profile,M.defaults(profile),p)
 for key,value in pairs(kept) do p[key]=value end
 M.validate(profile,p,p)
 return p
end
-- 2.2.0 (correction de la version de Codex) : un jeu de règles ne touche que les clés de règles, comme en 2.1.0 ;
-- jamais la surcouche Endurance ou la nuance des classes du joueur. Le départ : M.applyRules (GT et endurance seulement).
local function applyTable(values,profile,p) for _,s in ipairs(M.ruleSchema) do p[s.key]=ruleValue(values,s,profile) end end
local function applyValues(category,profile,p) applyTable(M.rulePresets[category],profile,p) end
-- Interrupteurs de l'onglet Règles de course (Beta 1.18) : arrêt obligatoire et voiture de sécurité, réglés ensemble pour
-- les Essais, Qualifications et Course comme les jeux de règles ; un profil jamais réglé reçoit d'abord son préréglage
-- recommandé. Beta 1.51 : arrêt obligatoire oui ou non (1 ou 0).
function M.weekendSwitch(profiles,key,on)
 for _,profile in ipairs(M.ruleProfiles) do
  local p=profiles[profile]
  if not (p.configured or M.anySection(p)) and M.recommended[profile] then M.preset(M.recommended[profile],profile,p) end
  if key=='mandatoryStops' then p.mandatoryStops=on and 1 or 0 else p[key]=on==true end
  p.configured=true
  M.validate(profile,p,p)
 end
end
-- Beta 1.59 : jeu de règles figé pendant une course lancée (feux éteints, pas encore finie) : fenêtre d'arrêt,
-- pénalités et neutralisation en cours ne doivent jamais devenir incohérentes. Raccourci de l'accueil seulement.
function M.rulesLocked(profile,frame)
 return profile=='C' and frame~=nil and frame.started==true and frame.finished~=true
end
-- Départ de la course après un changement de règlement (from : quitté, to : choisi) ; jamais le choix du joueur
-- (LOCK_RULE_SETS_210_VALUES_220A).
local function startOfRules(p,from,to)
 if to and to.rolling then p.raceStart='rolling'
 elseif p.raceStart=='rolling' and from~=nil and from.rolling then p.raceStart='standing' end
end
function M.applyRules(category,profiles)
 if not M.rulePresets[category] then return false end
 -- Départ du règlement (décision du pilote du 21 déc., soir) : GT et endurance partent lancés (WEC 11.2, SRO 38, Coupe du
 -- monde GT 38.1) ; revenir à la F1 ou aux règles de base rend le départ arrêté qu'un tel règlement avait changé.
 local to,from,course=Sport.info[category],Sport.info[profiles.C.sport or ''],profiles.C -- from : règlement quitté
 for _,profile in ipairs(M.ruleProfiles) do
  local p=profiles[profile]
  if not p.configured and not M.anySection(p) and M.recommended[profile] then M.preset(M.recommended[profile],profile,p) end
  applyValues(category,profile,p)
  p.section_rules=true; p.configured=true
  if p==course then startOfRules(p,from,to) end
  M.validate(profile,p,p)
 end
 return true
end
-- Beta 1.29 : préréglage d'essais, de qualifications ou de course : ses règles de championnat valent pour tout le
-- week-end, comme un jeu de règles ou un interrupteur de l'onglet Règles de course. Seules les valeurs sont copiées
-- (onglet Règles laissé tel quel, profil jamais réglé laissé tel quel : son préréglage recommandé les garde ensuite).
-- Journée circuit et hotlap n'y touchent jamais.
function M.spreadRules(from,profiles)
 if M.solo(from) then return false end
 local source=profiles[from]
 for _,profile in ipairs(M.ruleProfiles) do
  local p=profiles[profile]
  if profile~=from then
   local before=p.sport or ''
   for _,s in ipairs(M.ruleSchema) do p[s.key]=source[s.key] end
   -- 2.2.0 (relecture du 22 déc.) : règlement changé depuis un autre profil : le départ de la course suit aussi.
   if profile=='C' and before~=(source.sport or '') then startOfRules(p,Sport.info[before],Sport.info[source.sport or '']) end
   M.validate(profile,p,p)
  end
 end
 return true
end
-- Marques des préréglages, une par profil (« J=Nordschleife,C=Endurance,Q=Perso ») : préréglage intégré allumé pour le
-- profil qu'il règle, après un clic du pilote (Beta 1.29) ou appliqué comme préréglage de la session (Beta 1.51) ;
-- « Perso » (M.personalMark) : préréglage personnel chargé ou enregistré dans ce profil, jamais remplacé par la session.
function M.mark(g,profile)
 for x,name in (g.builtinMarks or ''):gmatch('(%u)=(%w+)') do if x==profile then return name end end
 return ''
end
function M.setMark(g,profile,name)
 local parts={}
 for _,x in ipairs(M.profiles) do local value=x==profile and (name or '') or M.mark(g,x); if value~='' then parts[#parts+1]=x..'='..value end end
 g.builtinMarks=table.concat(parts,',')
end
-- Beta 1.51 (demande du pilote) : préréglage intégré allumé et appliqué dès qu'une session est détectée (essais :
-- Essais libres, qualifications : Qualifications tour lancé, course : Course réaliste, journée circuit, Nordschleife
-- comprise : Nordschleife Touristenfahrten). Un autre préréglage intégré choisi par le pilote pour ce profil (Endurance
-- multi-classes) est gardé ; un préréglage personnel chargé dans ce profil (marque « Perso ») n'est jamais remplacé ;
-- hotlap : aucun. Inverse la règle de la Beta 1.29 (préréglage recommandé appliqué une seule fois, sans tuile allumée).
local builtinProfiles={Nordschleife={J=true},Circuit={J=true},Essais={P=true},Qualifications={Q=true},Course={C=true},Endurance={J=true,C=true}}
M.personalMark='Perso'
-- Beta 1.52 (relecture, révision 22) : dernier préréglage chargé personnel (« custom:<nom> ») encore présent dans la
-- bibliothèque customs : marque « Perso » posée dans le profil de son entrée ; renvoie ce profil, ou nil.
function M.markPersonal(g,customs)
 local name=type(g.loadedPreset)=='string' and g.loadedPreset:match('^custom:(.+)$')
 if not name then return nil end
 for i=1,M.K.maxPresets do
  local entry=customs[i]
  if entry and entry.name==name then M.setMark(g,entry.profile,M.personalMark); return entry.profile end
 end
 return nil
end
-- Beta 1.59 : journée circuit : Nordschleife Touristenfahrten sur la Nordschleife (nom avec « nordschleife », ou
-- « nurburgring » / « nuerburgring » de plus de K.nordschleifeMinLength m), Journée circuit partout ailleurs.
function M.isNordschleife(track,length)
 local name=tostring(track or ''):lower()
 if name:find('nordschleife',1,true) then return true end
 return (name:find('nurburgring',1,true) or name:find('nuerburgring',1,true)) and (tonumber(length) or 0)>M.K.nordschleifeMinLength or false
end
function M.tourist(track,layout)
 local t=(tostring(track or '')..' '..tostring(layout or '')):lower()
 return (t:find('nord',1,true) or t:find('nurburgring',1,true) or t:find('nuerburgring',1,true))
  and (t:find('tourist',1,true)~=nil or t:find('btg',1,true)~=nil or t:find('bridge_to_gantry',1,true)~=nil) or false
end
-- 2.2.0 (correction de la version de Codex) : préréglage Nordschleife pour toute disposition de la Nordschleife
-- (Kunos nordschleife, endurance, endurance_cup, touristenfahrten...), comme en 2.1.0 ; la disposition n'y change rien.
function M.trackDayPreset(track,length) return M.isNordschleife(track,length) and 'Nordschleife' or 'Circuit' end
function M.sessionPreset(g,profile,track,length)
 if profile=='H' or not M.recommended[profile] then return nil end
 local mark=M.mark(g,profile)
 if mark==M.personalMark then return nil end
 if profile=='J' and track~=nil and (mark=='Nordschleife' or mark=='Circuit' or not builtinProfiles[mark]) then return M.trackDayPreset(track,length) end
 if builtinProfiles[mark] and builtinProfiles[mark][profile] then return mark end
 return M.recommended[profile]
end

-- 2.2.0 (correction de la version de Codex) : règles du week-end gardées telles quelles, comme en 2.1.0 (appelée aussi
-- par src/engine.lua, préréglage automatique d'un profil vierge) ; aucune valeur de règle imposée en passant.
-- 2.2.0 (relecture du 22 déc.) : le départ lancé d'un règlement (GT, endurance) voyage avec lui : avant, le préréglage de
-- la session, appliqué tout seul, remettait le départ arrêté dès l'entrée en course.
function M.keepWeekend(_g,profile,p,kept)
 for _,s in ipairs(M.ruleSchema) do kept[s.key]=p[s.key] end
 local rules=Sport.info[p.sport or '']
 if profile=='C' and p.raceStart=='rolling' and rules and rules.rolling then kept.raceStart='rolling' end
end
-- Préréglage intégré name chargé dans le profil : préférences du pilote et motifs de classes gardés. keepRules (préréglage
-- de la session, appliqué tout seul) : règles de championnat du profil gardées (jeu de règles, arrêt obligatoire, voiture
-- de sécurité réglés pour le week-end), rien n'est copié aux autres profils. Sinon (clic du pilote, Beta 1.29) : règles
-- du préréglage, valables pour tout le week-end.
function M.applyBuiltin(g,profiles,name,profile,keepRules,kept,track,length)
 local p=profiles[profile]; kept=kept or {}
 for key in pairs(kept) do kept[key]=nil end
 for key in pairs(M.presetKeptKeySet) do kept[key]=p[key] end
 if keepRules then M.keepWeekend(g,profile,p,kept) end
 M.preset(name,profile,p,track,length)
 for key,value in pairs(kept) do p[key]=value end
 M.validate(profile,p,p)
 if not keepRules then if name=='Endurance' and profile=='C' then M.applyRules('Endurance',profiles) else M.spreadRules(profile,profiles) end end
 g.loadedPreset='builtin:'..name; g.presetsUsed=true; M.setMark(g,profile,name)
end
-- Préréglage intégré portant un jeu de règles (Endurance en course), pour le reconnaître.
function M.withRules(category,profile,p) applyValues(category,profile,p); return M.validate(profile,p,p) end
-- Axe et jeux de règles de la Beta 1.3, figés : un profil enregistré resté sur l'un d'eux reçoit sa version Beta 1.4.
local axis13={'noMoveBraking','neutralization','majorIncidentTime','fcySpeedKmh','fcyDeltaPct','vscDeltaPct','neutralizationHold',
 'redFlagEnabled','redFlagCars','redFlagSpeedKmh','redDeltaPct','redFlagHold','mandatoryStops','pitWindowOpenPct',
 'pitWindowClosePct','pitTyres','pitCompoundChange','minPitTime','maxStintMin','pitMessage','overtakeMode','overtakeModeGap',
 'overtakeModeBoostPct','rulesDrs','rulesDrsLaps','aiDrs','bopEnabled','bopStrengthPct','proAmEnabled','predictableSlowClass','yellowSpeedKmh'}
local presets13={base={},F1={neutralization='vsc',mandatoryStops=1,pitWindowOpenPct=20,pitWindowClosePct=80,pitCompoundChange=true,overtakeMode=true},
 GT={neutralization='fcy',mandatoryStops=1,pitWindowOpenPct=30,pitWindowClosePct=70,minPitTime=50,bopEnabled=true,proAmEnabled=true},
 Endurance={neutralization='fcy',yellowSpeedKmh=80,maxStintMin=50,bopEnabled=true,proAmEnabled=true,predictableSlowClass=true}}
local schemaByKey={}; for _,s in ipairs(M.schema) do schemaByKey[s.key]=s end
function M.schemaKey(key) return schemaByKey[key]~=nil end
local oldZoneDelta=70
local function category13(profile,p)
 for _,name in ipairs({'base','F1','GT','Endurance'}) do
  local values=presets13[name]; local same=true
  for _,key in ipairs(axis13) do
   local expected=values[key]; if expected==nil then expected=schemaByKey[key].defaults[profile] end
   if not equal(p[key],expected) then same=false; break end
  end
  if same then return name end
 end
 return nil
end
-- Profil (ou préréglage personnel) enregistré avant la Beta 1.4 : un jeu de règles de la Beta 1.3 resté intact devient
-- celui de la Beta 1.4 (F1 : F1 2025) ; le double jaune quitte l'ancien défaut (+70 %), un réglage du pilote est gardé.
-- Renvoie la catégorie appliquée, ou nil.
function M.migrateRules(profile,p)
 local zone=p.zoneDeltaPct
 local name=not M.solo(profile) and category13(profile,p) or nil
 if name then applyTable(legacyRules24[name],profile,p) end
 if not equal(zone,oldZoneDelta) then p.zoneDeltaPct=zone elseif not name then p.zoneDeltaPct=schemaByKey.zoneDeltaPct.defaults[profile] end
 return name
end

-- 2.2.0 : un jeu de règles enregistré par la 2.1.0 (sans identifiant de règlement) reste reconnu par ses seules valeurs.
local function compared(s,p,skip) return not (skip and skip[s.key]) and not (s.key=='sport' and (p.sport==nil or p.sport=='')) end
-- 2.2.0 (correction) : valeurs exactes d'un jeu de la 2.1.0, enregistrées sans identifiant : reconnues sous leur nom (comme
-- en 2.1.0), sans rien en tirer d'autre (ni identifiant, ni format de qualification, ni règle des deux gommes).
local function legacyCategory(profile,p,skip)
 if p.sport~=nil and p.sport~='' then return nil end
 for _,category in ipairs(M.ruleCategories) do
  local values=legacyRules24[category]
  if values then
   local same=true
   for _,s in ipairs(M.ruleSchema) do
    if compared(s,p,skip) and not equal(p[s.key],ruleValue(values,s,profile)) then same=false; break end
   end
   if same then return category end
  end
 end
 return nil
end
-- skip : clés ignorées (révisions antérieures à ces clés).
-- Jeu de règles le plus proche (le moins de réglages différents ; à égalité, le premier de la liste) : réinitialisation d'un
-- jeu retouché (Beta 1.19).
function M.closestRuleCategory(profile,p,skip)
 if Sport.info[p.sport] then return p.sport end
 local legacy=legacyCategory(profile,p,skip)
 if legacy then return legacy end
 local best,count=nil,math.huge
 for _,category in ipairs(M.ruleCategories) do
  local values=M.rulePresets[category]; local n=0
  for _,s in ipairs(M.ruleSchema) do if compared(s,p,skip) and not equal(p[s.key],ruleValue(values,s,profile)) then n=n+1 end end
  if n<count then best,count=category,n end
 end
 return best
end
function M.ruleCategory(profile,p,skip)
 for _,category in ipairs(M.ruleCategories) do
  local values=M.rulePresets[category]; local same=true
  for _,s in ipairs(M.ruleSchema) do
   if compared(s,p,skip) and not equal(p[s.key],ruleValue(values,s,profile)) then same=false; break end
  end
  if same then return category end
 end
 return legacyCategory(profile,p,skip)
end
-- Modes Content Manager : Journée circuit = session « Track Day » de type essais ; Essai et essais d'un
-- week-end = essais déclarés sous un autre nom. Sans race.ini lisible, les essais restent en Journée circuit.
function M.autoProfile(frame)
 local declared=frame.configType~=nil and frame.configType>=1 and frame.configType<=7
 local kind=declared and frame.configType or frame.type
 -- Journée circuit Content Manager : session « Track Day », déclarée en essais (TYPE 1, 66 race.ini archivés) ou en
 -- qualifications (TYPE 2, relevé le 29 octobre 2026) ; jamais prise pour des qualifications.
 if declared and frame.configTrackDay and (kind==1 or kind==2) then return 'J' end
 if kind==3 then return 'C' elseif kind==2 then return 'Q' end
 if kind==1 and declared and not frame.configTrackDay then return 'P' end
 -- Hotlap, time attack, drift, drag : sessions sans IA, profil Hotlap.
 if kind>=4 and kind<=7 then return 'H' end
 return 'J'
end
-- Beta 1.59 (H-A, décision du pilote) : vrais passages en piste des IA (src/runs.lua). Qualifications : un tour lancé
-- (un second, rarement, si le premier est gâché), attente à l'emplacement ; essais : programme tiré au sort (poids).
local k159ha={runsSalt=15901,runsWeights={quali=0.30,long=0.25,tyre=0.15,fuel=0.15,setup=0.15},runsSecondChance=0.35,
 runsLongMin=8,runsLongMax=14,runsTyreMin=4,runsTyreMax=7,runsFuelMin=5,runsFuelMax=8,runsSetupMin=2,runsSetupMax=3,
 runsTimeMargin=1.1,runsFuelReserveLaps=1.5,runsHeavyLaps=10,runsLongFuelMargin=1.05,
 runsBoxQMin=60,runsBoxQMax=150,runsBoxPMin=90,runsBoxPMax=300,runsConcurrent=3}
for key,value in pairs(k159ha) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.59 (fourche H-B) : stratégies de départ variées (src/startvar.lua) et arrêt aux stands pour dégâts
-- (src/damagepit.lua). Dureté des gommes d'après leurs noms : nom long (sans espaces ni tirets, motif le plus précis
-- d'abord), puis nom court ; rang plus bas = plus tendre. Seuils de dégâts estimés (docs/VALIDATION.md).
local k159hb={startVarietyShare=0.4,startVarietyBias=0.3,startVarietySalt=1597,startVarietyPlaces=64,compoundPirelliBase=8,
 compoundHardnessLong={{'hyper',0},{'ultra',1},{'extrasoft',2},{'supersoft',2},{'soft',3},{'medium',4},{'extrahard',6},{'superhard',6},{'hard',5}},
 compoundHardnessShort={HS=0,US=1,ES=2,SS=2,S=3,M=4,H=5,EH=6,SH=6},
 damagePitScanPeriod=2,damagePitBody=150,damagePitSuspension=0.08,damagePitEngine=700,damagePitConfirm=3,
 damagePitMinLapsLeft=2,damagePitUnsafe=0.3,damagePitRegrowBody=40,damagePitRegrowSuspension=0.05,
 damagePitRegrowEngine=150}
for key,value in pairs(k159hb) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.59 : stratégies de départ variées, course seulement (arrêt pour dégâts masqué en journée circuit et en hotlap : M.hidden).
M.raceKeys.strategyStartVariety=true
-- Beta 1.59 (export/import) : fichier des préréglages et réglages des profils (src/presetfile.lua) : version du format,
-- taille lue au plus (octets), dossier dans Documents\Assetto Corsa et nom du fichier.
local k159hc={presetFileFormat=1,presetFileMaxBytes=524288,presetFolder='AdvancedIA',presetFileName='AdvancedIA-presets.ini'}
for key,value in pairs(k159hc) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.59 (trafic des journées circuit, 10 novembre) : hors course, IA lente au rythme habituel inconnu jugée sous
-- slowUnknownRatio fois l'allure de sa classe ; cession refusée seulement à un suiveur plus lent de yieldRefuseKmh km/h ;
-- en cession, vitesse de pointe sous celle du suiveur (yieldPassDeltaKmh de moins), suiveur suivi jusqu'à
-- yieldCapGapOff m, baisse à yieldCapDecelOff km/h par seconde, levée à yieldCapReleaseKmh km/h par seconde ; limite
-- levée après yieldQueueTime s avec deux voitures en file ; file d'une voiture lente remontée sur slowQueueLinks voitures ;
-- Journée circuit hors Nordschleife (plus de nordschleifeMinLength m pour un Nürburgring) ; radar : marge radarClearMargin m
-- pour une voiture qui se range ; priorité à l'entrée du virage au nez devant de plus de cornerNoseMargin m (décidée dans
-- les cornerEntryWindow s, lever de pied à cornerGiveLift par cornerLiftRate par seconde, sans voiture à moins de
-- cornerGiveBackGap m derrière, pas de nouvelle attaque pendant cornerGiveHold s).
local k159t={slowUnknownRatio=0.5,yieldRefuseKmh=3,yieldPassDeltaKmh=15,yieldCapGapOff=40,yieldCapDecelOff=6,nordschleifeMinLength=15000,radarClearMargin=0.3,radarOpenRate=0.5,radarLatTau=0.2,radarOpenHold=0.15,corridorLeadMargin=1.5,cornerPhaseGap=0.5,yieldQueueTime=3,slowQueueLinks=6,cornerNoseMargin=2.2,cornerGiveLift=0.8,cornerGiveHold=1.5,cornerEntryWindow=1,cornerGiveBackGap=20,cornerLiftRate=1,yieldCapReleaseKmh=8,yieldCapReleaseMargin=15}
for key,value in pairs(k159t) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.60 (étape de base). Visibilité des neuf réglages : course seulement (stratégie avancée, départ, collisions du
-- joueur) ; collisions des IA : essais, qualifications et course (M.sanctionKeys).
M.raceKeys.strategySmart=true; M.raceKeys.raceStart=true
M.sanctionKeys.sanContact=true; M.sanctionKeys.sanPlayerContact=true; M.sanctionRaceKeys.sanPlayerContact=true
for _,key in ipairs({'sanContact','sanPlayerContact'}) do M.sanctionSwitches[#M.sanctionSwitches+1]=key end
-- Réglages en attente de leur tranche : jamais montrés (src/groups.lua, M.hidden) et tenus à leur valeur par défaut tant que la
-- tranche qui les fait agir n'est pas livrée (règle du pilote : aucun réglage visible sans effet). Chaque tranche
-- supprime SA ligne ci-dessous, et seulement elle ; une version publiée sans une tranche garde la ligne de celle-ci.
M.pendingKeys={}
do
 local effective=M.effective
 local default={}; for _,s in ipairs(M.schema) do default[s.key]=s.defaults end
 function M.effective(profile,p,out)
  out=effective(profile,p,out)
  for key in pairs(M.pendingKeys) do out[key]=default[key][profile] end
  return out
 end
end
-- Constantes lues par plusieurs tranches de la Beta 1.60 (blocs des tranches : k160a à k160e, ajoutés après celui-ci).
local k160={rollCallDistance=500}
for key,value in pairs(k160) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.60, tranche B : responsabilité des collisions (src/blame.lua). Positions relevées toutes les blameSample s ;
-- frottement sous blameMinKmh km/h d'écart sans suite : personne ; départ : blameStartGrace s, sauf choc par l'arrière
-- à plus de blameStartKmh km/h ; carambolage : voiture déjà touchée par une autre depuis moins de blameChain s ; retour
-- en piste depuis moins de blameRejoin s ; changement de ligne : au moins blameMoveMin m en blameCutTime s et
-- blameMoveRatio fois plus que l'autre ; suites jugées blameOutcome s après (grave : perte de contrôle, sortie, ou
-- blamePlaces places perdues) ; blameWarnings avertissements ; drive-through si l'autre reste arrêtée blameOutTime s ;
-- un dossier par paire, rouvert blamePairGap s après la dernière image de contact.
local k160b={blameSample=0.25,blameMinKmh=3,blameStartGrace=20,blameStartKmh=30,blameChain=2,blameRejoin=3,blameCutTime=1,blameMoveRatio=2,blameOutcome=6,
 blamePlaces=2,blameWarnings=2,blameOutTime=15,blameMoveMin=1,blamePairGap=3}
for key,value in pairs(k160b) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.60, tranche C (réglages fineInputs et dynamicPersona, src/mood.lua, src/mistakes.lua). Remise des gaz en sortie
-- de virage : sortie reconnue quand la rectitude repasse exitCornerFrom après exitMinCorner s en virage, accélérateur à
-- exitGas au moins ; plafond de exitFromPro (professionnel) à exitFromAm (amateur), rendu en exitTimePro à exitTimeAm s
-- (allongé de exitWetGain sur piste mouillée, raccourci de exitPassFactor en dépassement), jamais sous exitFromRear avec
-- une voiture collée derrière, écrit par pas de exitStep ; après un gros freinage, roue libre à coastThrottle pendant au
-- plus coastTimeAm s (amateur). Erreur à la limite : dérive de limitSlipDeg degrés tenue limitSlipTime s en sortie, une
-- chance limitChance (× le risque du pilote), patinage de gravité limitSeverity pendant limitTimeMin à limitTimeMax s, au
-- plus une par IA toutes les limitCooldown s. Style du pilote : grade pour styleGradeShare, le reste selon l'assurance.
-- Humeur : stress (suiveur à moins de moodPressTime s depuis moodPressHold s : moodStressRise par seconde ; contact,
-- erreur, place perdue), retombée en moodStressDecay s (× moodDecayPro à moodDecayAm), gains moodGainPro à moodGainAm ;
-- fatigue : relais de moodFatigueStint s, plus moodFatigueRace sur la course, moodFatigueRest rendu par un arrêt ;
-- agressivité selon la phase de la course (phaseEarly jusqu'à phaseEarlyEnd, phaseLate sur les phaseLateShare derniers) ;
-- effets bornés (moodAggrMin à moodAggrMax) ; une ligne de journal par IA au plus toutes les moodLogGap s.
local k160c={exitCornerFrom=0.5,exitMinCorner=0.6,exitGas=0.5,exitFromPro=0.85,exitFromAm=0.7,exitTimePro=0.4,exitTimeAm=1.4,exitWetGain=0.5,exitPassFactor=0.5,exitFromRear=0.9,exitStep=0.05,coastBrake=0.1,coastThrottle=0.5,coastTimeAm=0.3,limitSlipDeg=6,limitSlipTime=0.3,limitChance=0.08,limitSeverity=0.75,limitTimeMin=0.2,limitTimeMax=0.5,limitCooldown=90,styleGradeShare=0.7,
 moodPressTime=0.6,moodPressHold=2,moodStressRise=0.05,moodStressContact=0.3,moodStressMistake=0.2,moodStressPlace=0.15,moodStressDecay=45,moodDecayPro=0.7,moodDecayAm=1.3,moodGainPro=0.7,moodGainAm=1.3,moodFatigueStint=3600,moodFatigueRace=0.3,moodFatigueRest=0.5,phaseEarly=0.95,phaseEarlyEnd=0.1,phaseLate=1.08,phaseLateShare=0.15,moodAggrGain=0.12,moodAggrMin=0.85,moodAggrMax=1.15,moodCautionStress=0.1,moodCautionFatigue=0.08,moodLevelFatigue=0.012,moodRiskStress=0.5,moodLapseFatigue=0.3,moodLogGap=120,moodLogStress=0.6,moodLogFatigue=0.6,moodPeriod=1,moodStepMax=2}
for key,value in pairs(k160c) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.60, tranche D (réglages wearPace et strategySmart). Temps perdu aux stands appris (moyenne glissante pitLossAlpha,
-- voie entre pitLossMin et pitLossMax s, journal à chaque variation de pitLossLogStep s, tour neutralisé appris sur les
-- voitures à plus de pitLossMinSpeed m/s) ; rival à moins de smartRivalGap s ; sortie des stands : arrêt dû,
-- voiture plus lente de rejoinSlowPct à moins de rejoinAhead s, file de rejoinTrain voitures dans
-- rejoinTrainSpan s, arrêt retardé de rejoinDelayMax tours au plus ; neutralisation : arrêt peu coûteux à partir de
-- scMinWear × le seuil d'usure et de scGainMin s gagnées, décision des audacieux (arrêt à plus de scStayOutLaps tours)
-- après scDecideDelay s, restent en piste si scStayOutShare des voitures devant sont appelées ; clé de SpotterEnginer
-- (seStrategyKey, seStrategyBytes octets, figée après seStrategyStale s, gain et perte bornés à seStrategyMax s) ; clé
-- publiée strategyPubKey, au plus toutes les strategyPubPeriod s. Rythme : usure sans effet sous wearPaceStart, perte
-- wearPaceAtThreshold au seuil puis wearPaceCliff à 100 % ; compoundPaceStep par cran de gomme (compoundPaceMax au plus) ;
-- fuelPace entre réservoir plein et vide ; surchauffe de wearHotDelta °C tenue wearHotTime s : wearHotPct ; total entre
-- -wearScaleMaxLoss et +wearScaleMaxGain, étalé à wearScaleRate par seconde, revu toutes les wearPeriod s ; freinages plus
-- prudents de wearBrakeCaution, remise des gaz plus longue de wearExitGain ; journal par pas de wearLogStep, espacé de
-- wearLogGap s.
local k160d={pitLossAlpha=0.3,pitLossMin=8,pitLossMax=120,pitLossLogStep=1,pitLossMinSpeed=5,smartRivalGap=1.5,rejoinAhead=4,rejoinSlowPct=0.01,rejoinTrain=3,rejoinTrainSpan=6,rejoinDelayMax=2,
 scMinWear=0.5,scGainMin=8,scStayOutLaps=6,scStayOutShare=0.5,scDecideDelay=1,seStrategyKey='SpotterEnginer.strategy',seStrategyBytes=160,seStrategyStale=6,seStrategyMax=600,
 strategyPubKey='AdvancedIA.strategy',strategyPubPeriod=1,
 wearPaceStart=0.3,wearPaceAtThreshold=0.015,wearPaceCliff=0.04,compoundPaceStep=0.0035,compoundPaceMax=0.007,fuelPace=0.012,wearHotDelta=15,wearHotTime=10,wearHotPct=0.005,
 wearScaleMaxLoss=0.05,wearScaleMaxGain=0.01,wearBrakeCaution=0.08,wearExitGain=0.5,wearScaleRate=0.01,wearLogStep=0.005,wearLogGap=60,wearPeriod=1}
for key,value in pairs(k160d) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.60, tranche E (départ de la course : tour de formation, départ lancé). formationMaxLength : au-delà, le tour
-- durerait plus que K.neutralMax ; allure de la tête : max(fcySpeedKmh, formationMinKmh) x formationSpeedMult ;
-- rollGreenBefore : drapeau vert du départ lancé quand la tête est à cette distance de la ligne ; rollClearAhead :
-- aucun vert avec un incident à moins de cette distance après la ligne (formationExtraLaps tour(s) de plus au
-- maximum) ; rollT1Min / rollT1Max : premier virage attentif imposé après un départ lancé (fin au premier freinage
-- terminé, jamais avant rollT1Min s, au plus rollT1Max s).
local k160e={formationMaxLength=7500,formationMinKmh=80,formationSpeedMult=1.25,formationExtraLaps=1,rollGreenBefore=100,rollClearAhead=400,rollT1Min=4,rollT1Max=25}
for key,value in pairs(k160e) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.60 (fusion des tranches) : formationGrace : délai après le feu vert d'AC pendant lequel le joueur n'est pas jugé
-- pour un dépassement au tour de formation (envol).
local k160m={formationGrace=8}
for key,value in pairs(k160m) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.59.1 (rapport de bedstyboi, Donington, 11 novembre) : distance à la trajectoire lue pour une voiture hors piste
-- sous offLineKmh km/h (dégagement des voitures arrêtées hors piste, qui n'était jugé qu'au départ d'une course) ;
-- voiture en incident en piste qui ne s'éloigne pas de K.stuckRadius m en trackWedgedTime s : dépannée ; voiture
-- accidentée ou tout juste repartie : dépassable sous drapeau pendant passAfterIncident s ; écart latéral selon le sens
-- de la piste (drapeau rouge, piste bloquée) : second point de la trajectoire lineAheadMeters m plus loin.
local k159n={offLineKmh=25,trackWedgedTime=45,passAfterIncident=30,lineAheadMeters=5}
for key,value in pairs(k159n) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.60, tranche A (src/rear.lua, src/director.lua). Conscience de l'arrière : rapprochement minimal (km/h), horizon
-- (s, du pilote le moins au plus attentif), tenue du côté (s), arrivée rapide (km/h, s au contact, portée en m, part de
-- la confirmation), attaquant déjà décalé (m), prudence de l'intention, mouvement noté au journal (m). Voiture collée
-- derrière : distance minimale (m), temps (s), éloignement permis (km/h). Régulateur sans coup de frein : descente de
-- l'accélérateur (par s) et plancher, descente de la limite de vitesse (km/h par s), du niveau (par s), frein du radar
-- au plus, dernier recours (s au contact), montée de la prudence (par s). Aide au dépassement : écart latéral et
-- distance de l'engagement (m), ligne tenue (s), gain de niveau, durée (s), attente par paire (s), cible qui s'éloigne
-- (km/h), minuteries retenues (s).
local k160a={rearMinSa=5,rearHorizonMin=1,rearHorizonMax=2,rearHold=0.5,rearFastSa=25,rearYieldTtc=6,rearFastRange=250,rearFastConfirm=0.5,defensePulledLat=2.2,intentCaution=1.1,rearLogMove=0.05,rearCloseMin=8,rearCloseTime=0.7,rearCloseSa=10,rearThrottleRate=0.6,rearThrottleFloor=0.7,rearCapDecel=6,rearLevelRate=0.03,rearBrakeMax=0.12,rearLastTtc=0.8,rearCautionRate=0.5,commitLat=1.5,commitGap=8,holdLineTime=1.5,passAidLevel=0.015,passAidMax=6,passAidPairCooldown=30,passAidSaMax=5,passAidHold=4,passReopenSa=25,passReopenWait=10,yieldOverallMargin=0.01,yieldRefuseOverallKmh=8,passMinRoom=1.2}
for key,value in pairs(k160a) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.60 (fusion, relecture indépendante et journaux du 11 novembre).
-- Borne de décalage vers le grand côté de la piste (src/director.lua, M.reachable) : part du côté au plus, mètres hors
-- de la trajectoire au plus, marge au bord (m, en plus de la demi-voiture) ; largeurs lues plus loin (s, s, m au moins).
-- Jugement des collisions : période de lecture de l'écart latéral à la piste (s) ; virage : accélération latérale (m/s²).
-- Voiture lente : déplacement (m) sous lequel la distance à la trajectoire n'est pas relue.
-- SpotterEnginer : première version qui connaît le tour de formation et le départ lancé (X, Y, Z).
-- Voiture en difficulté sous drapeau : part de l'allure permise sous laquelle elle l'est, durée (s).
-- Côté sans place (m de décalage permis) : cession ou dépassement de l'autre côté ; côté de piste compté au plus (m) ;
-- durée (s) d'une réouverture de l'attente après deux échecs.
local k160m2={reachWideShare=0.8,reachWideMeters=4,reachEdgeMargin=0.5,reachLook1=1,reachLook2=2,reachLookMin=15,blameLatPeriod=0.1,blameCornerG=3,lineStill=0.05,seStartMinMajor=1,seStartMinMinor=3,seStartMinPatch=4,troubleRatio=0.5,troubleTime=3,sideMinRoom=1,reachSideMax=6,passReopenHold=8,reachLookPeriod=0.1,reachLookStagger=0.016}
for key,value in pairs(k160m2) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.60 (course de Bakou du 11 novembre, décisions du pilote) : voiture de sécurité à son allure libre (réglage
-- « Vitesse de la voiture de sécurité » retiré). scNominalKmh : allure nominale gardée pour ce qui a besoin d'un nombre
-- (peloton sous l'allure d'appel, durée des stands fermés, attente du regroupement, retour au stand après le vert) ;
-- scCatchPct : rattrapage des voitures hors de la file, à leur allure propre plus lente de ce pourcentage ; scPacePct :
-- allure libre bornée à l'allure de la voiture juste derrière elle, plus lente de ce pourcentage (jamais un peloton
-- distancé par une voiture de sécurité plus rapide que lui) ; scWatch : portée (m) de la surveillance « doublée » ;
-- scOverlapDrop : km/h de moins qu'elle pour une voiture à sa hauteur ; scPassedMax : délai (s) pour rendre la place ;
-- scLeaveStill : immobile à son emplacement depuis ce délai (s) après sa libération : posée en piste sans attendre
-- scLeaveMax ; scBunchGap : écart (m) au plus entre deux voitures de la file ; scBunchLaps : tours (à scNominalKmh)
-- d'attente du regroupement au plus avant « rentre ce tour ».
-- Correctif 1.63 (le pilote : voiture de sécurité plafonnée en ligne droite, file pas regroupée) :
-- scBunchLaps 1 -> 3, scBunchMax 180 -> 420 (k160y).
-- 2.1.0 (décision du pilote du 15 décembre, courses de Monza et Barcelone : file jamais regroupée à la rentrée, 1 / 15
-- voitures à moins de 150 m) : rattrapage plus franc, 10 -> 5 % (environ deux fois plus vite face à la voiture de sécurité,
-- plus lente de scPacePct %) ; delta du joueur sous voiture de sécurité aligné (src/delta.lua).
local k160s={scNominalKmh=120,scCatchPct=5,scPacePct=25,scWatch=200,scOverlapDrop=10,scPassedMax=60,scLeaveStill=10,scBunchGap=150,scBunchLaps=3}
for key,value in pairs(k160s) do assert(M.K[key]==nil,key); M.K[key]=value end

-- 2.2.0 (MaxFrames, Nordschleife, journaux des 17 au 20 déc. 2026 et vidéo du 21 : 54 dépassements finis « sans progrès »
-- après 14 à 23 s en moyenne, 33 s au plus ; attaquant décalé de 3 à 5 m, cible qui cède, 6 à 9 m derrière elle, à sa
-- vitesse au km/h près) : hors course, passage franc : prudence de l'attaquant K.frankCaution (K.frankCautionWet sous la
-- pluie ; AC : 1 = garde sa distance), comme le rapprochement en course (closeInCaution, Monza) ; et si une voiture attend
-- à moins de K.frankHeldGap m derrière depuis K.passProgressTime s, une tentative sans progrès est rendue.
for key,value in pairs({frankCaution=0.5,frankCautionWet=0.8,frankHeldGap=20}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.60, lot 3 (essais du pilote du 11 novembre : les IA s'écartent mais la voiture de derrière hésite, on arrive au
-- virage suivant et tout recommence ; tours de chauffe impossibles à distinguer des tours lancés).
-- Passage franc : cible qui cède à cette IA et vraiment sortie de la trajectoire (frankOffM m de décalage, ou
-- frankClear m de jeu latéral entre les deux voitures) : tentative lancée sans délai de confirmation, gain de niveau
-- borné (frankLevel pendant frankMax s), la voiture qui cède lève franchement le pied tant que l'attaquant engagé est
-- à sa hauteur ou à moins de frankLiftGap m (frankDeltaKmh km/h sous lui en ligne droite, à la rampe
-- ordinaire de la cession ; frankYieldLevel de niveau en moins ailleurs), jamais avec une autre voiture dans sa file à moins de
-- frankThirdGap m derrière elle ; la cession dure au plus frankYieldExtra s de plus tant que l'attaquant est là.
-- Tours de chauffe : qualiOutLevel de niveau en moins pendant le tour de sortie des essais et qualifications (rampe de
-- qualiOutRamp s) ; qualiYieldLead : voiture lancée vue jusqu'à ce temps (s) derrière une voiture qui ne l'est pas.
-- nameRefresh : période (s) de mise à jour du niveau et de l'agressivité affichés après le nom d'un pilote.
-- frankTracePeriod, frankTraceGap : ligne de suivi d'un dépassement sur cession (toutes les frankTracePeriod s, cible à
-- moins de frankTraceGap m) : vitesses, niveaux et limites des deux voitures (quelle limite retient l'attaquant).
-- 2.2.0 (relecture du 22 déc., journaux de quatre changements de séance chez trois joueurs) : quand la séance change, AC
-- laisse 1 à 5 s les voitures de la séance d'avant (position, tours, carburant) : K.sessionSettle s pour les replacer.
-- 2.2.0 : lignes alternatives (src/lineuse.lua) : lineAhead m regardés devant, lineKeep m gagnés au moins pour changer, lineDwell s
-- entre deux changements, lineMinKmh, lineLoad s avant de réutiliser un fichier n'importe où, lineTouch m entre deux lignes au
-- premier usage, lineCondition s avant de changer de condition, lineBins cases par tour, lineKeepDays jours gardés.
for key,value in pairs({lineAhead=110,lineKeep=0.35,lineDwell=1.5,lineMinKmh=45,lineLoad=4,lineTouch=0.35,lineCondition=20,lineBins=1500,lineKeepDays=2,lineFolder='AdvancedIA-lines',linesKey='humanai:lines',linePoll=1,lineNote=60,altSideGap=6.5,altSideLat=1.2,altSideHold=1.2,altSideMin=0.6,altSidePeriod=0.1,altRate=3,clearShow=4,lineFileMost=30000000,handTries=5,penaltyPast=500,penaltyFloor=40,viewReplaceAfter=20,gatePeriod=0.25,gateLook=500,gateTurnMin=0.35,gateTurnKmh=100,gateDecel=8,towPushSpeed=130,towPushEndTime=2.6,towPushEndMin=120,towPushFirstLap=true,towPushCornered=0.5,heldPass=false,heldPassGap=20,heldPassSa=8,heldPassTime=0.5,heldPassLead=3,heldWakeRoom=1,chauffeur=true,chauffeurTime=1.5,followOpenFree=true,openFreeLead=2.5,diveLate=0.5,diveEarly=4.5,diveMove=3.2,diveCatch=1.5,flatEnabled=true,flatLead=2,flatTTC=0.8,flatLate=true,flatLeadAxis=1,flatLook=40,flatDecel=3,qsEnabled=true,qsPace=8,qsRaceTime=0.4,qsMax=8,qsRest=3,qsTime=14,yellowOkHold=12,topFrom=100,topFull=110,topCaution=0.8,topGrip=0.15,topHint=0.04,topBrake=0.03,topClear=1.2,topClearBase=10,topBusyHold=1,topSide=0.2,topLead=0.1,topLeadSa=0.075,topNeedMin=0.5,followAll=true,cornerGiveBrake=0.3,giveBrakeBack=6,giveBrakeFast=1.5,giveBrakeFastKmh=120,cornerGiveDrop=8,cornerGiveBrakeKmh=60,wakeLevel=0.04,wakeGap=8,wakeFull=4,wakeSlow=95,wakeFast=200,wakeLook=125,wakeLat=1.5,wakeShare=0.85,farCaution=1,farCautionGap=30,farCautionSa=30,farCautionKmh=60,edgeHold=true,edgeSa=25,edgeTime=6,edgeReach=350,edgeShare=0.85,edgeClear=0.5,edgeMax=8,edgeBeside=8,topFastEase=0.04,wakeCareGap=5,wakeCaution=1.25,qsBackTime=2,qsBackSide=1,leadBrakeShare=0.5,topStopMax=1,topQuick=15,topLeadDip=0.06,topFirm=0.7,topFirmSa=8,topSlipMax=0.5,topHitKmh=12,topTrustCut=0.5,aiLiftNose=0.3,qsKmh=15,qsAttackOff=0.5,qsAttackWait=2,qsBack=2,qsLatMax=6,qsJamKmh=70,qsBrakeMax=0.8,roadMax=14,qsGap=14,qsCorner=0.5,qsMove=0.8,qsReach=5,startOpenEnabled=true,startOpenLead=2,startOpenTTC=0.35,roundTau=0.1,roundSa=20,stopEnabled=true,stopKmh=40,stopHead=0.25,stopBrake=0.35,stopShare=0.8,flObstacleKmh=80,flObstacleNeed=0.4,stopMax=0.7,radarNeed=10,radarNeedMax=0.8,radarQuick=5,roundFree=1,roundAhead=1,liftKmh=80,trailPeriod=0.5,liftGas=0.6,liftLead=3,liftTime=0.5,huntEnabled=true,huntRoom=1.2,huntNear=60,huntRange=80,huntLead=1.5,huntAggression=1.15,huntLogGap=20,openFreeCaution=1.0,openFreeWet=0.05,heldGap=25,heldLat=1.8,heldMinKmh=40,heldLoss=10,heldGas=0.6,heldLogTime=1.5,heldLostTime=0.7,heldLines=200,heldEdge=5,nativeYellowMin=2,drsCallKmh=50,penaltyReact=5,hudBlinkLow=0.55,yellowHere=15,hudLineMin=9,hudLineShare=0.6,pitAskStale=90,sessionSettle=8,wxCallLaps=1.3,wxCallSpeed=40,monacoMinLaps=12,monacoPace=43}) do assert(M.K[key]==nil,key); M.K[key]=value end
local k160w={frankOffM=1,frankClear=0.4,frankLevel=0.02,frankMax=8,frankDeltaKmh=30,frankLiftGap=20,frankThirdGap=25,frankYieldLevel=0.06,frankYieldExtra=15,
 qualiOutLevel=0.12,qualiOutRamp=3,qualiYieldLead=6,nameRefresh=1,frankTracePeriod=2,frankTraceGap=30}
for key,value in pairs(k160w) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.60 (lot 4) : « cible plus rapide » jugé sur l'écart en temps (abortTgGrow s de plus que le plus petit de la
-- tentative ; vitesse d'au moins abortTgSpeed m/s pour le calcul) ; réouverture d'une attente en course après
-- passReopenWaitRace s.
-- Relecture du lot 3 : sideFollowerLat m (suiveur déjà décalé), teleportPath (saut en multiples du chemin parcouru),
-- scDownKmh (voiture de sécurité en difficulté).
local k160x={abortTgGrow=0.1,abortTgSpeed=10,passReopenWaitRace=20,sideFollowerLat=1,teleportPath=1.5,scDownKmh=40,frankCapMinKmh=50}
for key,value in pairs(k160x) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.60, lot 5 (course du pilote du 11 novembre au Nürburgring, relecture du lot 3) : attente d'un dépassement
-- bornée en course, journal des drapeaux bleus entre IA, voiture de sécurité (allure libre bornée et hystérésis, attente
-- du regroupement, enveloppe de freinage du rattrapage, place non rendue), voiture en difficulté en tête de file
-- seulement, arrêt obligatoire étalé pour un plan limité par les pneus.
local k160y={passSoonShare=1,passIgnoreMaxRace=45,scFreeGap=80,scBunchMax=420,scGiveNear=15,scGiveStuck=8,scGiveFloor=60,troubleAheadGap=30,planSpreadLaps=2}
for key,value in pairs(k160y) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.61 (étape de base). Réglage global « Mémoire des circuits » (coupé ; options globales). Départs réalistes :
-- course seulement. Réglages en attente de leur tranche, comme en 1.60 : jamais montrés, tenus à leur défaut ; chaque
-- tranche supprime SA ligne ci-dessous, et seulement elle (trackMemory : la première des tranches A et B livrée).
M.globalDefaults.trackMemory=false
M.raceKeys.startRealism=true; M.raceKeys.startStyle=true
-- Relecture d'ensemble 1.62 : réglages affichés là où ils n'ont aucun effet. Départ arrêté et premier tour attentif : course
-- seulement (lus avec profile=='C') ; espacement : journée circuit seulement (src/traffic.lua) ; cession ordinaire et
-- pression : hors course seulement (les drapeaux bleus gardent leurs propres réglages). Masqués dans l'interface seulement
-- (M.uiHidden) : jamais remis à leur défaut par M.validate, pour ne rien changer aux valeurs enregistrées ni à la
-- reconnaissance des anciens préréglages.
M.startUiKeys={startStyle=true,startDelay=true,startCautionMult=true,startAggrMult=true,startRelax=true,startLaneHold=true,firstLapCare=true}
M.trackDayOnlyKeys={trafficGapSeconds=true,trafficDensityGain=true,trafficVariation=true,trafficMaxReduction=true}
M.notRaceKeys={yieldEnabled=true,pressureEnabled=true,pressureGap=true,pressureTime=true}
function M.uiHidden(profile,key) return M.hidden(profile,key) or profile~='C' and M.startUiKeys[key] or profile~='J' and M.trackDayOnlyKeys[key] or profile=='C' and M.notRaceKeys[key] or false end
M.pendingGlobals={} -- réglage global trackMemory livré (tranches A et B) ; la table reste (ui.lua, effectiveness.py)
do
 local effectiveGlobals=M.effectiveGlobals
 function M.effectiveGlobals(g,p,out)
  out=effectiveGlobals(g,p,out)
  for key in pairs(M.pendingGlobals) do out[key]=M.globalDefaults[key] end
  return out
 end
end
-- Constantes lues par plusieurs tranches de la Beta 1.61 (blocs des tranches : k161a à k161e, ajoutés après celui-ci).
-- Fichiers par circuit (src/trackfile.lua) : dans Documents\Assetto Corsa\<presetFolder>\<zoneFolder ou paceFolder>,
-- nommés <clé du circuit>.ini (clé d'au plus trackKeyMax caractères) ; longueur du circuit à trackLengthTol près
-- (fraction) ; format trackFileFormat, au plus trackFileMaxBytes octets, trackFileMaxSections sections,
-- trackFileMaxKeys clés par section et trackFileMaxValue caractères par valeur.
local k161={trackLengthTol=0.01,trackKeyMax=96,zoneFolder='tracks',paceFolder='pace',trackFileFormat=1,trackFileMaxBytes=262144,trackFileMaxSections=512,trackFileMaxKeys=32,trackFileMaxValue=8192}
for key,value in pairs(k161) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.61, tranche C (réglage classNuance) : retardataires et classes, voir src/nuance.lua. blueCatchTime : temps
-- d'arrivée de la voiture qui prend un tour ; blueBrakeTime, classNoDiveTime : attente avant un point de freinage ;
-- blueZoneTime : zone d'attaque préférée ; blueFastSa, blueSlowMin : niveau rendu ; nuanceBattleTime, blueTruceAfter :
-- trêve ; unlapMargin, relapHold, relapSa : dédoublement ; classSideLat, classAmCorridor, classTrainTime : classes ;
-- bluePlayerOrderTime, blueStartGrace, blueTrainRange, trafficKeyBytes : drapeau bleu du joueur et clé annexe ;
-- nuanceLogGap : écart entre deux lignes d'un même genre pour une voiture.
local k161c={blueCatchTime=5,blueBrakeTime=2,blueZoneTime=4,blueFastSa=20,blueSlowMin=0.02,nuanceBattleTime=1,blueTruceAfter=2,unlapMargin=1.3,relapHold=10,relapSa=8,
 classSideLat=1.5,classNoDiveTime=2,classAmCorridor=1.2,classTrainTime=2,bluePlayerOrderTime=2,blueStartGrace=30,blueTrainRange=200,trafficKeyBytes=160,nuanceLogGap=20,classAmStyle=0.6}
for key,value in pairs(k161c) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.61 (tranche A) : zones par circuit (src/zones.lua, src/zonelearn.lua). Fichier au format trackFileFormat, note
-- d'au plus zoneNote caractères, au plus zoneLearntMax zones apprises, zoneBrakeMax points de freinage, attackMax zones
-- d'attaque. Zone apprise : appliquée après zoneConfirmSessions sessions, oubliée après zoneForgetSessions sessions
-- sans confirmation. Point de freinage : brakeLearnHits freinages de brakeLearnCars voitures au moins dans la session.
-- Zone d'attaque : marge de dépassement x attackMargin dedans ; à moins de attackWaitTime s de son début, un
-- dépassement attend, sauf rapprochement de plus de attackNoWaitSa km/h, voiture retenue depuis attackStuckTime s,
-- voiture à un tour ou classe plus lente devant ; apprise de attackLearnPasses dépassements réussis à moins de
-- attackMergeMeters m, longue de attackMinMeters à attackMaxMeters m. Ligne d'une zone : prise par lineShareDefault
-- des IA (tirage lineSalt), installée en lineRamp s. Enregistrement des zones apprises : au plus toutes les
-- zoneSavePeriod s.
local k161a={zoneLearntMax=64,zoneNote=64,zoneConfirmSessions=2,zoneForgetSessions=10,brakeLearnHits=5,brakeLearnCars=2,zoneBrakeMax=48,
 attackMargin=0.8,attackWaitTime=6,attackNoWaitSa=20,attackStuckTime=8,attackLearnPasses=4,attackMergeMeters=150,attackMaxMeters=600,attackMinMeters=120,attackMax=8,
 lineRamp=1.5,lineShareDefault=0.5,lineSalt=1613,zoneSavePeriod=300,lineWet=0.1}
for key,value in pairs(k161a) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.61, tranche B (mémoire du circuit, src/pacemap.lua ; réglage global trackMemory). Fichier d'allure : format
-- trackFileFormat, au plus paceMapMaxBytes octets et paceMapModels modèles (nom d'au plus paceMapNameMax caractères),
-- compteurs d'au plus paceMapSerialMax ; vitesse d'au plus paceMapMaxSpeed dixièmes de m/s ; valeur isolée (écart de plus
-- de paceMapSpike à la médiane de ses voisins) écartée ; modèle gardé s'il connaît paceMapMinShare du tour.
-- Fusion : paceMapAlpha par session, valeur de session sous paceMapLow × gardé ignorée, bornée à paceMapHigh × gardé ;
-- session mouillée plus de paceMapWetShare de son temps : non retenue. Sauvegarde toutes les paceMapSavePeriod s au
-- plus (écriture de plus de paceMapSlowMs ms : fin de session seulement) ; note du départ après paceMapStartNote s.
-- A priori : donné au directeur après priorRatioMin endroits appris, rythme borné de priorRatioLow à priorRatioHigh
-- (lissage priorRatioAlpha) ; jamais au-dessus de priorWetMax d'humidité.
local k161b={paceMapMaxBytes=262144,paceMapModels=32,paceMapNameMax=64,paceMapSerialMax=100000,paceMapAlpha=0.3,paceMapLow=0.7,paceMapHigh=1.15,
 paceMapMinShare=0.5,paceMapWetShare=0.1,paceMapMaxSpeed=1200,paceMapSpike=0.4,paceMapSavePeriod=300,paceMapSlowMs=30,paceMapStartNote=5,
 priorRatioMin=10,priorRatioLow=0.8,priorRatioHigh=1.2,priorRatioAlpha=0.1,priorWetMax=0.1}
for key,value in pairs(k161b) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.61 (tranche D, réglage startRealism). Tour de formation : envol rangée par rangée (formLaunchGap s),
-- allure de la tête lente sur formOutDistance m puis sur les formBunchDistance derniers mètres (formSlowMult), vive
-- entre les deux (formBriskMult) ; zigzag (weaveAmp, période weavePeriodMin à weavePeriodMax s, weaveClear m libres,
-- plus de weaveStopBefore m avant la ligne, au-dessus de weaveMinKmh, sous weaveLatAccel m/s² : ligne droite), décalage
-- amené à formOffsetRate par seconde ; départ lancé : vert entre rollZoneFrom m et rollGreenBefore m de la ligne.
-- Envol : réaction anticReactMin à anticReactMax s ; envols manqués : anticPoorShare du plateau (x 1+anticWetGain
-- sous la pluie), anticPoorMax au plus, accélérateur de anticBogThrottle à 1 en anticBogTimeMin à anticBogTimeMax s,
-- jamais sous anticBogFloor avec une voiture collée derrière ; départs lancés : rampe depuis anticRollThrottle à
-- partir de la rangée anticAccordionRow ; tirages oubliés anticTail s après le dernier plafond.
-- Faux départs : mouvement sur la grille de jumpCreepMin à jumpCreepMeters m sous jumpCreepKmh km/h, flagrant à
-- jumpFlagrantMeters m ou jumpFlagrantLead s d'avance (pénalité x jumpFlagrantMult), rejugé après jumpJudgeTime s ;
-- IA qui vole le départ : chance anticJumpChance par départ, anticJumpLeadMin à anticJumpLeadMax s d'avance.
local k161d={formLaunchGap=0.6,formBunchDistance=800,formOutDistance=300,formSlowMult=0.75,formBriskMult=1.15,formOffsetRate=0.25,
 weaveAmp=0.35,weaveClear=25,weaveStopBefore=600,weavePeriodMin=2,weavePeriodMax=3.5,weaveMinKmh=40,weaveLatAccel=1.5,rollZoneFrom=300,
 anticReactMin=0.05,anticReactMax=0.4,anticPoorShare=0.12,anticPoorMax=3,anticBogThrottle=0.75,anticBogTimeMin=0.8,anticBogTimeMax=1.8,anticBogFloor=0.85,
 anticWetGain=1,anticSalt=1619,anticAccordionRow=3,anticRollThrottle=0.7,anticTail=1,
 jumpCreepMin=0.2,jumpCreepMeters=0.6,jumpCreepKmh=3,jumpFlagrantMeters=4,jumpFlagrantLead=0.5,jumpFlagrantMult=2,jumpJudgeTime=5,
 anticJumpChance=0.03,anticJumpLeadMin=0.1,anticJumpLeadMax=0.35}
for key,value in pairs(k161d) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.61, tranche E (réglage weatherLive, src/wx.lua et src/weather.lua). Tendance : pentes lissées sur wxTrendTau s,
-- pente minimale wxSlopeMin par seconde, bascule estimée au plus à wxEtaMax s. Rythme : humidité effective suivie avec
-- wxPaceTau s, pneus secs sur le mouillé × (1+wxSlickPenalty), intermédiaires sous forte pluie × (1+wxInterHeavy),
-- pneus pluie sous wxDryLine : humidité équivalente wxWetOnDry ; talent sous la pluie de wxSkillMin à wxSkillMax ;
-- première pluie : × wxOnsetCaution pendant wxOnsetTime s en pneus secs ; borne wxWetMax. Pneus : seuils décalés de
-- ± wxRiskSpan selon l'audace, arrêt anticipé si la bascule est attendue sous wxAnticipate s (audace >= wxGambleRisk ou
-- arrêt prévu sous wxComboLaps tours) à partir de wxPitEntryFrom du tour, averse courte : wxShowerTime s, pneu pluie
-- choisi sur l'eau projetée à wxProjectTime s (au plus ± wxProjectMax), pas de retour avant wxMinStint s, wxPitWave arrêts météo appelés à la
-- fois ; une ligne de tendance par wxLogGap s au plus ; clé annexe d'au plus weatherKeyBytes octets.
local k161e={wxPeriod=1,wxTrendTau=60,wxSlopeMin=0.0005,wxEtaMax=900,wxPaceTau=8,wxSlickPenalty=0.5,wxInterHeavy=0.2,wxDryLine=0.15,wxWetOnDry=0.3,
 wxSkillMin=0.8,wxSkillMax=1.2,wxSkillSalt=1621,wxOnsetTime=90,wxOnsetCaution=1.1,wxWetMax=1.6,wxRiskSpan=0.08,wxAnticipate=90,wxGambleRisk=0.65,
 wxComboLaps=3,wxPitEntryFrom=0.7,wxShowerTime=180,wxProjectTime=300,wxProjectMax=0.3,wxMinStint=240,wxPitWave=3,wxLogGap=60,weatherKeyBytes=160,wxRetry=60,wxCallMax=180}
for key,value in pairs(k161e) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Finition 1.61 : attente fixe après un échec contre une attardée en course (s), délai de grâce de la clé trafic.
local k161f={passLappedHold=10}
for key,value in pairs(k161f) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.61 (courses de Zandvoort et de Spa, essais de Spa du 11 novembre) : attaquant décalé de sa cible sans
-- prudence de suivi envers elle (m), écart en temps qui doit grandir en course avant « cible plus rapide » (s),
-- déboîtement dans l'aspiration (m) et rapprochement minimal pris pour juger la ligne droite qui reste (m/s).
local k161t={passFreeLat=1.2,abortTgGrowRace=0.3,pullOutCloseGap=8,pullOutClosingMin=1,passFreeCaution=1}
for key,value in pairs(k161t) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.5 a (journal d'un joueur du 18 novembre : qualifications à deux classes sur un circuit court et sinueux, 25
-- dépassements lancés pour 1 réussi : la voiture qui cède ne lève le pied qu'en ligne droite, l'attaquant reste à sa
-- hauteur avec 3 km/h d'avance) : passage franc qui n'aboutit pas. Attaquant engagé à sa hauteur depuis
-- frankStuckAfter s, voiture qui cède vraiment sortie de la trajectoire : frankStuckRate de niveau en moins par seconde
-- de plus, frankStuckMax au plus, virages compris ; le temps passé à sa hauteur redescend de frankStuckDecay s par
-- seconde dès qu'il n'y est plus.
-- 2.0.5 c (relecture) : temps à sa hauteur borné à frankStuckAfter + frankStuckMax / frankStuckRate (6,5 s : avant, après
-- 15 s à sa hauteur, le lever de pied entier durait 4 s de plus) ; frankStuckDecay 2,5 (2 avant) : depuis cette borne, le
-- niveau est rendu en 1,8 s (moins de 2 s, comme promis).
local k205a={frankStuckAfter=2,frankStuckRate=0.04,frankStuckMax=0.18,frankStuckDecay=2.5}
for key,value in pairs(k205a) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.61 (coût en jeu, Spa 40 IA) : métadonnées des voitures relues par tranches de metaCarsPerFrame voitures
-- par image (avant : toutes dans la même image, chaque seconde) ; image plus lente que slowFrameMs ms : une ligne de
-- journal par poste (au plus slowFrameLogs par lancement, slowFrameGap s entre deux).
local k161u={metaCarsPerFrame=8,slowFrameMs=40,slowFrameLogs=20,slowFrameGap=10}
for key,value in pairs(k161u) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Correctif 1.61 (Spa, 11 novembre : tour de formation puis départ arrêté) : grille du circuit acceptée jusqu'à
-- gridNodeAfter m après la ligne, emplacement au latéral jusqu'à gridNodeLatMax ramené à gridLatClamp ; feux au plus
-- gridWaitMax s après la première IA retenue ; retardataire à plus de gridLateRoll m de sa place : continue pendant les
-- feux. Tour de formation (départs réalistes) : zigzag d'un bord à l'autre (formWeaveAmp, borne formWeaveMax, à
-- formWeaveEdge m du bord en plus de la demi-voiture, pilotage formWeaveRampMult fois plus vif ; rampe : AK.weaveRate,
-- src/antics.lua), arrêté formWeaveStopBefore m avant la ligne et à moins de formAheadBrakeTime s d'une voiture qui freine
-- (frein au-dessus de formAheadBrake) ; freinages de chauffe (durée et baisse de la limite : AK.brakeTime et AK.brakeDrop,
-- src/antics.lua ; seulement au-dessus de formBrakeFloor + formBrakeDrop km/h, limite jamais sous formBrakeFloor) tous
-- les formBrakeEveryMin à formBrakeEveryMax s, personne à moins de formBrakeClear m
-- (2.0.5 c, relecture : formBrakeTime, formWeaveRate, formWeaveFullKmh et formWeaveFastKmh, jamais lues, supprimées)
-- derrière ; coup d'accélérateur avant la place (formBurstFrom à formBurstTo m, +formBurstKmh km/h pendant
-- formBurstTime s, borné par l'arrêt à formBurstDecel m/s²).
local k161v={gridPlayerWait=25,gridNodeAfter=400,gridNodeLatMax=1.6,gridLatClamp=0.85,gridWaitMax=12,gridWaitFirstMax=18,formWeaveFastShare=0.35,gridLateRoll=30,
 formWeaveAmp=0.85,formWeaveMax=0.85,formWeaveEdge=0.6,formWeaveRampMult=3,formWeaveStopBefore=800,
 formAheadBrakeTime=1,formAheadBrake=0.2,formBrakeDrop=30,formBrakeFloor=60,formBrakeEveryMin=8,
 formBrakeEveryMax=15,formBrakeClear=40,formBurstFrom=80,formBurstTo=45,formBurstKmh=12,formBurstTime=0.7,formBurstDecel=3}
for key,value in pairs(k161v) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.62 (règles par session, partie pilotage, src/director.lua) : accélération latérale (m/s²) qui fait d'une
-- courbe un virage (a.corner = 0) ; journée circuit : suivi à au moins jFollowTime s (prudence × jFollowCaution),
-- marge latérale jPassMargin m du passage franc « line » ; qualifications : cession dès le seuil ordinaire avec une
-- voiture lancée à moins de qualiSacrificeTime s, pas de dépassement entre voitures pas lancées dans les lapEndMeters
-- derniers mètres ; essais : relais long, suiveur plus rapide au tour d'au moins practiceLapMargin.
local k162a={cornerLatRef=10,jFollowTime=1,jFollowCaution=1.4,jPassMargin=0.5,qualiSacrificeTime=2,lapEndMeters=600,practiceLapMargin=0.015}
for key,value in pairs(k162a) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.62, règles par session (partie R2, hors pilotage) :
--  qualifications : tour de sortie, voiture devant à moins de qualiExitGap s : niveau abaissé de qualiGapLevel au plus
--  (rampe qualiOutRamp), seulement avant qualiGapUntil du tour, baisse totale du tour de sortie au plus qualiOutMaxDrop ;
--  écart en temps mesuré à qualiGapMinSpeed m/s au moins ; vrais passages : tour fautif refait au plus runsRedoMax fois ;
--  course : drapeau bleu de plus toutes les blueIgnoreStep s d'attente, pénalité au blueIgnoreMax-ième ; emplacement
--  retenu tant qu'une voiture lancée dans la voie (plus de boxLaneKmh km/h) est à moins de boxReleaseGap m derrière, au
--  plus boxReleaseMax s, voiture à l'arrêt (sous boxReleaseStill km/h) ; tour de formation : file étirée au-delà de
--  formationMaxGap m (dix longueurs) depuis formationGapTime s, tête ralentie à formationWaitMult ;
--  journée circuit : attente de la piste libre après une sortie au plus rejoinWaitMaxJ s.
local k162b={qualiExitGap=2,qualiGapLevel=0.08,qualiGapUntil=0.6,qualiOutMaxDrop=0.2,qualiGapMinSpeed=10,runsRedoMax=2,
 blueIgnoreStep=6,blueIgnoreMax=3,blueVetoGrace=2,boxLaneKmh=20,boxReleaseGap=60,boxReleaseMax=8,boxReleaseStill=3,boxReleaseCatch=15,
 formationMaxGap=44,formationGapTime=4,formationWaitMult=0.8,rejoinWaitMaxJ=30}
for key,value in pairs(k162b) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.62 (audit, I4) : réglages sans effet hors course, masqués hors du profil Course.
-- Relecture 1.62 (S9) : la défense et ses trois réglages, masqués hors course.
M.raceOnlyKeys={defenseEnabled=true,defenseMaxOffset=true,defenseCooldown=true,defenseTriggerGap=true}
-- Beta 1.62 (fusion R1 + R2) : inattentions loin d'un point de freinage et d'une voiture nettement plus rapide derrière.
local k162c={lapseBrakeTime=3,lapseRearTime=6,lapseFastKmh=15}
for key,value in pairs(k162c) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.62 (sessions du 12 novembre) : prudence au plus passFreeCornerCaution en courbe pour un attaquant décalé de
-- sa cible (hors freinage) ; bord du grand côté des manœuvres à au moins reachWideEdge m de la carrosserie (vibreurs et
-- murs comptés dans la largeur de certains circuits : Monaco) ; départ : voiture devant encore dans son envol manqué
-- (et anticBogGrace s après) : jamais de « pied tenu » derrière elle.
local k162q={passFreeCornerCaution=1,reachWideEdge=1.2,anticBogGrace=1}
for key,value in pairs(k162q) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.62 (12 novembre, demande de la communauté) : recherche de l'aspiration en ligne droite (src/director.lua,
-- slipSeek) : voiture de devant écartée d'au moins seekLat m (au plus seekLatMax), à moins de seekTime s et seekRange m,
-- rattrapée d'au plus seekSaMax km/h (contact à seekTTC s au moins) ; seekAheadTime s de ligne droite devant pour
-- commencer, retour à la ligne sous seekReturnTime s ; recalage si l'écart dépasse seekSettleLat m, au plus toutes les
-- seekSettle s ; déboîtement retenu jusqu'à seekPullMargin s du temps juste nécessaire.
local k162s={seekLat=1,seekLatMax=5,seekTime=2,seekRange=90,seekSaMax=25,seekTTC=3,seekAheadTime=5,seekReturnTime=3,seekSettleLat=0.4,seekSettle=1.5,seekPullMargin=1.5,seekLogGap=20}
-- Affinage 1.63 (sessions F1 du 12 novembre) : attaquant dans le sillage direct de sa cible (au plus K.towLat m de côté,
-- moins de K.seekRange m) : déboîtement au dernier moment (K.wakePullGap m, rapprochement arrêté K.wakeStallTime s à moins
-- de K.wakeStallGap m, ou ligne droite juste suffisante), comme pour la recherche d'aspiration.
-- Drapeau bleu en course (Suzuka, 12 novembre : meneur bloqué un tour derrière des attardées) : voiture qui prend un
-- tour à moins de K.blueHoldTime s derrière (au plus K.blueHoldSlack km/h plus lente à cet instant) : drapeau bleu tenu ;
-- cession bleue : vitesse de pointe K.blueYieldDeltaKmh km/h sous celle du suiveur, et jamais close par la durée
-- maximale tant qu'il reste à moins de K.blueHoldTime s derrière (au plus deux fois la durée).
-- Évitement (Suzuka : voitures arrêtées au bord d'un virage percutées, tête-à-queue « etat AVOID » dans un virage
-- rapide) : décalage et baisse de niveau à la mesure du chevauchement réel (demi-largeurs + K.avoidLatMargin m moins
-- l'écart latéral), au moins K.avoidShareMin de l'effet entier ; aucun chevauchement : trajectoire tenue, prudence seule.
for key,value in pairs({wakePullGap=3,wakeStallSa=2,wakeStallTime=0.6,wakeStallGap=12,blueHoldTime=1.5,blueHoldSlack=30,blueYieldDeltaKmh=15,avoidLatMargin=0.6,avoidShareMin=0.35}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.63 (dépassements entre IA, courses F1 du 12 novembre) : attaque poussée en course (src/director.lua) ;
-- niveau +K.pushLevel et prudence au plus K.pushCaution, cible à moins de K.pushTime s (au moins K.pushGapMin m), au plus
-- K.pushMax s par tentative, K.pushPairCooldown s entre deux coups de pouce sur la même cible.
for key,value in pairs({pushLevel=0.03,pushCaution=1.0,pushTime=1.0,pushGapMin=25,pushMax=10,pushPairCooldown=20}) do assert(M.K[key]==nil,key); M.K[key]=value end
for key,value in pairs(k162s) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.63 (demandes du pilote, 12 novembre au soir).
-- IA accidentée qui peut encore rouler (src/incidents.lua, rejoin) : arrêtée rejoinStill s (ou rejoinWedged s sans
-- s'éloigner), redémarrage demandé au plus rejoinTries fois, toutes les rejoinGap s, en rejoinMaxTime s au plus.
-- Tour de décélération après le drapeau à damier (src/cooldown.lua) : coolPace de l'allure apprise, plafond qui baisse
-- d'au plus coolDecel m/s² (jamais de freinage brusque), jamais sous coolMinKmh km/h ; une voiture encore en course
-- à moins de coolRoomRange m derrière : décalage coolOffset vers le côté libre, à coolOffsetRate par seconde.
local k163={rejoinStill=3,rejoinWedged=8,rejoinTries=3,rejoinGap=6,rejoinMaxTime=40,
 coolPace=0.70,coolDecel=3,coolMinKmh=50,coolStuckKmh=8,coolStuckTime=5,coolHomeGap=2,coolRoomRange=150,coolOffset=0.5,coolOffsetRate=0.3}
for key,value in pairs(k163) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.63 (lot 3, Red Bull Ring du 12 novembre : chocs par l'arrière à 1-3 km/h au premier virage) : au premier
-- tour attentif, voiture collée devant à moins de flTouchGap m comptée par le radar dès flTouchClosing m/s ; en zone de
-- freinage, pilote qui freine déjà : frein dosé du radar au plus flZoneBrakeMax (lever le pied n'y faisait rien).
for key,value in pairs({flTouchGap=2.5,flTouchClosing=0.4,flZoneBrakeMax=0.3,flZoneGap=6}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.63 (lot 3, « dès qu'il a la possibilité de doubler, il faut qu'il y aille ») : en course, cible à moins de
-- pushTime s : confirmation raceConfirmTime s et part raceCloseShare du terrain gagné exigé ; « sans rapprochement » seulement
-- si l'écart a grandi de raceStallGrow m (tentative bornée à raceAttemptMax s hors côte à côte) ; sortie de virage :
-- attaque armée dès passCornerExitC (pied à au moins passExitGas, sans frein, hors premier tour).
for key,value in pairs({raceConfirmTime=0.2,raceCloseShare=0.5,raceStallGrow=3,raceAttemptMax=30,passCornerExitC=0.45,passExitGas=0.8,rejoinLastWait=6,passExitWindow=0.2,passExitRise=0.01,pushWetMax=0.1}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Correctif 1.63 (grilles de 60, rapport public : trop de sanctions de contact et de limites de piste, bouchons) :
-- passLenientRatio : sous drapeau, voiture doublée qui roule à moins de cette part de la vitesse du doubleur : place à
-- rendre d'abord ; blameNudgeKmh : choc à moins de cet écart, jamais une faute (accordéon du peloton) ; sanCrowdGap /
-- sanCrowdLat : sortie des limites avec une voiture à moins de sanCrowdGap m devant ou derrière et sanCrowdLat m de côté :
-- poussée dehors, pas une infraction.
for key,value in pairs({passLenientRatio=0.7,blameNudgeKmh=8,sanCrowdGap=8,sanCrowdLat=3.5}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Premier tour 1.63 (Spa du 13 novembre : accordéon au premier virage, aucun dépassement ensuite ; consigne du pilote :
-- « prudents pour ne pas se toucher, mais très rapides ; aucun ralentissement ; s'il y a de la place, ils se doublent »).
-- startWindowMax : phase de départ (dépassements interdits, prudence de départ) au plus ce nombre de secondes après
-- l'attente ; flGuardTTC : au départ et au premier tour, radar seulement sous ce temps au contact (voiture à plus de
-- K.flZoneGap m) ; diveGap / diveCorner / diveSa : attaque au freinage ; raceSlowGap / raceSlowSa : voiture devant qui ralentit.
-- Le premier tour attentif garde ses protections (espacement en temps, pied tenu en ligne droite, radar en levée de pied
-- d'abord : au banc des départs, sans elles, autant de contacts que sans l'app, sans gain d'allure) mais ne plafonne
-- plus l'agressivité ni ne retient les dépassements ; plus de prudence d'avertissement du radar (aléas, humeur et
-- erreurs inchangés).
for key,value in pairs({startWindowMax=10,flGuardTTC=0.8,diveGap=12,diveCorner=0.85,diveSa=5,raceSlowGap=40,raceSlowSa=12}) do assert(M.K[key]==nil,key); M.K[key]=value end
M.K.firstLapAggr=1; M.K.firstLapPassMargin=1; M.K.firstLapCorridor=1; M.K.firstLapPassCorner=M.K.passCornerC
-- Affinage 1.63 (course courte, demande du pilote : un arrêt au dernier tour finissait la course dans la voie des
-- stands) : la fenêtre d'arrêt obligatoire se ferme au plus tard K.pitCloseLaps tour(s) avant l'arrivée (course aux
-- tours : aucun arrêt compté une fois le leader dans le dernier tour ; course chronométrée : K.pitCloseLaps tours de
-- référence avant la fin du temps) ; les IA sont appelées au plus tard K.pitCallLeadLaps tour avant cette fermeture ;
-- au moins un tour ouvert après le premier, sinon l'arrêt obligatoire est levé (course trop courte).
for key,value in pairs({pitCloseLaps=1.5,pitCallLeadLaps=1}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.64, lot 4 (décision du pilote du 13 novembre) : course de sprintMaxKm km ou moins (tours × longueur du circuit ;
-- course au temps : estimée au meilleur tour du plateau, une voiture ayant bouclé sprintLapsSeen tours) = course sprint :
-- aucun arrêt obligatoire ni changement de composé imposé (src/pits.lua) ; au-delà ou distance inconnue : rien ne change.
-- Relecture 164d : sprintQuiet : message de la course sprint dit sprintQuiet s au moins après tout autre message.
-- Beta 1.64 (décision du pilote, constat 6) : sprintLapShare : tour de référence de l'estimation d'une course au temps
-- pris à 97 % (un rythme qui s'améliore après le 2e tour ne fait pas passer une course de plus de 100 km pour un sprint).
for key,value in pairs({sprintMaxKm=100,sprintLapsSeen=2,sprintQuiet=5,sprintLapShare=0.97}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Relecture 164e (A11) : voiture dédoublée derrière la voiture de sécurité : allure de course plus lente de unlapRacePct %
-- jusqu'à unlapTailGap m de la dernière voiture de la file (internes, aucun réglage visible).
for key,value in pairs({unlapRacePct=3,unlapTailGap=200}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.63 (Sepang du 13 novembre : retardataires qui s'écartent à moitié et ralentissent à peine, le leader bloqué
-- derrière ; voitures endommagées à 30-60 km/h sur la trajectoire ; consigne du pilote : « sous drapeau bleu, celui qui
-- est concerné ralentit énormément et se met complètement hors trajectoire ; le plus rapide passe à pleine vitesse »).
-- blueFullSide : en course, cession au drapeau bleu (ou d'une voiture anormalement lente) au décalage maximal permis
-- (au lieu du décalage de cession) ; blueRampMult : rampe latérale de cette cession ; blueHoldLift / blueHoldGap :
-- levée de pied en ligne droite, une fois écartée, tant que la voiture qui la double est à moins de blueHoldGap m
-- derrière ; slowEdgePin : IA anormalement lente tenue au bord (décalage maximal vers le bord le plus proche) tant
-- qu'elle reste lente ; slowGlueGap : voiture collée derrière une IA anormalement lente (même allure) : cession quand
-- même ; slowPitTime2 / slowPitBody2 / slowPitSuspension2 : arrêt demandé dès que l'IA lente est un obstacle, aux seuils
-- de dégâts abaissés.
for key,value in pairs({blueFullSide=true,blueRampMult=1.6,blueHoldLift=0.22,blueHoldGap=80,slowEdgePin=true,slowGlueGap=30,slowPitTime2=5,slowPitBody2=120,slowPitSuspension2=0.11,slowWarnLead=400,slowWarnAfter=30}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.63 (courses du 13 novembre : 450 tentatives, 23 réussies ; 111 fins « cible plus rapide » et 91 « sans
-- rapprochement » à 9-12 m au plus près, décalage atteint 0,44 sur 0,60) : attackRampMult : rampe latérale de
-- l'attaquant en course (déboîtement ou côte à côte, ligne droite, côté libre) ; wakeStallGapRace / slingGainKmh : en
-- course, dans le sillage, rapprochement arrêté plus loin que wakeStallGapRace m : déboîtement à la fronde, en comptant
-- slingGainKmh km/h gagnés par l'aspiration (au lieu d'aussitôt) ; pushMaxRace : attaque poussée gardée jusqu'à ce
-- nombre de secondes dans le sillage (au plus pushTowGap m) ou côte à côte.
for key,value in pairs({attackRampMult=1.6,wakeStallGapRace=6,slingGainKmh=10,pushTowGap=12,pushMaxRace=20}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.63 (Monza, session 2 du 13 novembre) : slingMinGap : dans le sillage en course, la fronde (rester dans
-- l'aspiration jusqu'au point de déboîtement calculé avant le freinage) vaut dès cet écart (au lieu de wakeStallGapRace).
-- wakeAlignLat : en course, recalage dans l'aspiration dès cet écart latéral (au lieu de seekLat) ; diveGapRace / diveSaRace :
-- attaque au freinage en course hors premier tour (écart au plus, rapprochement au moins) ; diveCautionRace : prudence au freinage ;
-- diveCautionShare : plancher de prudence au freinage pendant cette attaque (part de la base ; la règle 1.31 reste en virage).
-- Décision du pilote 2026-11-14 : wakeAlignLat 0.7 -> 0.3 m (aspiration mieux alignée ; recalage en ligne droite
-- seulement, côté sûr, comme avant).
for key,value in pairs({slingMinGap=3,wakeAlignLat=0.3,diveGapRace=10,diveSaRace=-2,diveCautionRace=0.6,diveCautionShare=0.85,pitPassSa=30}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.63 w3 (Monza, session 3 : suiveurs tenus à 10-12 m par la prudence de suivi et le radar) : rapprochement
-- dans le sillage en ligne droite (src/director.lua, closeInOf) ; closeInCaution : prudence (AC : 1 = native, distance
-- gardée plus courte en dessous ; 0,5 = plancher des commandes, K.minCaution) ; closeInReleaseTime : remontée rapide de la prudence après la fin du rapprochement.
for key,value in pairs({closeInEnabled=true,closeInMin=3,closeInGap=30,closeInKmh=150,closeInTTC=0.6,closeInRadarTTC=0.6,closeInBrakeLead=1.2,closeInFrontDecel=3,closeInNearGap=8,closeInNearSa=10,closeInHoldOff=2,closeInCaution=0.5,closeInMaxSa=20,closeInReleaseTime=1,closeInLogPeriod=20}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.64, lot 1 (référentiel des comportements pilotes, situations 08-01 à 08-06 et 08-13 ; décision du pilote du
-- 13 novembre : repères F1 pour toutes les catégories, fautes jugées sur le duel enregistré avant la corde) : duel au
-- virage (src/priority.lua, M.duel). duelAxles : essieux et rétroviseurs mesurés (faux : règle du nez seule) ;
-- duelTolerance : incertitude de mesure (m), dans la bande les deux voitures gardent leur ligne, jamais une décision
-- opposée d'une image à l'autre ; duelYawMin : lacet cumulé des deux voitures (rad/s) au-dessous duquel le sens du virage
-- est inconnu (règle du nez) ; duelMirrorLead : rétroviseur devant les yeux du pilote (m, estimation déclarée) ;
-- duelMirrorShare : rétroviseur estimé à cette part de l'empattement derrière l'essieu avant quand les yeux du pilote sont
-- inconnus ; duelBaseMin / duelBaseMax : empattement plausible (m) ; duelRecordKeep : durée de validité du duel
-- enregistré pour le jugement d'un contact (s) ; duelTurnStep / duelTurnAhead / duelTurnMin : sens du prochain virage lu
-- sur la trajectoire IA (points tous les duelTurnStep m sur duelTurnAhead m, changement de cap d'au moins duelTurnMin rad) ;
-- duelGeomWait : essieux toujours inconnus après ce délai (s) : ligne « essieux inconnus » au journal (src/engine.lua).
for key,value in pairs({duelAxles=true,duelTolerance=0.3,duelYawMin=0.05,duelMirrorLead=0.4,duelMirrorShare=0.45,duelBaseMin=1.5,duelBaseMax=4.5,duelRecordKeep=4,duelTurnStep=25,duelTurnAhead=200,duelTurnMin=0.2,duelGeomWait=10}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.64 q1 (Monza, retour à la référence propre S8, décision du pilote : des dépassements sans rapprocher les
-- voitures au freinage) : voiture chevauchée en ligne droite par un attaquant engagé (src/director.lua, overlapYieldOf) :
-- lever de pied léger (accélérateur au plus 1-overlapYieldThrottle) au-dessus de overlapYieldKmh km/h, attaquant arrivé
-- à overlapYieldShare de sa longueur, au moins overlapYieldBrakeLead s avant son point de freinage connu ; au plus
-- overlapYieldMax s par épisode, puis overlapYieldHoldOff s sans ; journal au plus une ligne toutes les overlapYieldLogPeriod s.
for key,value in pairs({overlapYieldEnabled=true,overlapYieldThrottle=0.08,overlapYieldKmh=150,overlapYieldShare=0.5,overlapYieldBrakeLead=2.0,overlapYieldMax=3,overlapYieldHoldOff=4,overlapYieldLogPeriod=20}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.64 (lot 2, décision du pilote du 13 novembre, situation 01-16) : départ avorté. startAbortMax : départs avortés
-- suivis d'une grille (au-delà : départ lancé) ; startAbortSalt : sel du délai d'extinction par tentative (0 tentative :
-- tirage d'avant) ; startBackHold / startBackHoldBare : retenue au plus (s) de la fautive, avec / sans la protection
-- contre le renvoi d'AC (startBackHold+obstacleTime+3 <= neutralRecoverTime : le dépannage sous neutralisation ne la
-- prend jamais à la sortie de sa retenue).
for key,value in pairs({startAbortMax=2,startAbortSalt=1000,startBackHold=15,startBackHoldBare=5}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Relecture 1.64 (lot 2) : sans la protection, retenue prolongée tant qu'une voiture lancée arrive derrière, au plus
-- startBackHoldBareMax s (sous la limite d'immobilité de la grille, avant le renvoi d'AC vers 12 s).
for key,value in pairs({startBackHoldBareMax=9}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.64 (Monza, 13 novembre : carambolages du premier tour à la Prima Variante, S11 arrêtée par le pilote ; zones
-- dangereuses jamais enregistrées) : dangerFolder : dossier des zones dangereuses gardées par circuit (src/dangerfile.lua),
-- accepté par l'écriture et la lecture des fichiers par circuit (src/applier.lua, trackPath : seuls tracks et pace
-- l'étaient, d'où « zones dangereuses: enregistrement impossible » à chaque lancement) ; rejoinLap1Gap / rejoinLap1Speed /
-- rejoinSideGap : au départ, au premier tour et à la relance, une IA accidentée ne repart (ni ne quitte sa retenue) que si
-- aucune voiture qui roule (au moins rejoinLap1Speed km/h) n'est à moins de rejoinLap1Gap m derrière elle ni à moins de
-- rejoinSideGap m devant (à sa hauteur) ; rejoinLap1Wait : délai avant « piste jamais libre » dans ce cas (au lieu de
-- K.trackRecoverTime), le temps que le peloton passe.
for key,value in pairs({dangerFolder='danger',rejoinLap1Gap=500,rejoinLap1Speed=5,rejoinSideGap=15,rejoinLap1Wait=25}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Décision du pilote 2026-11-14 (questionnaire après Monza S14) : retour au déboîtement de S12 (lastPullEnabled=false) ;
-- l'attaque gardée vivante dans l'aspiration (x1) et exitHold restent.
-- Affinage 1.64 (Monza, session 12 du 13 novembre : déboîtements trop tôt dans les lignes droites) : lastPullEnabled :
-- en course hors premier tour, derrière une IA avec point de freinage connu, l'attaquant à moins de lastPullLat m de côté
-- reste dans le sillage et ne déboîte qu'à lastPullGap m (1 m, décision du pilote ; ailleurs K.wakePullGap m), au point de fronde ou à moins de lastPullTTC s
-- du contact ; lastPullLogPeriod : une ligne « deboitement: » par voiture au plus toutes les N s. exitRearGap /
-- exitRearLatMin / exitRearLatMax / exitHoldMax : abandon d'attaque en course : décalage tenu (au plus exitHoldMax s) tant
-- qu'une voiture est à moins de exitRearGap m derrière en diagonale (de exitRearLatMin à exitRearLatMax m de côté).
-- Décision du pilote 2026-11-14 (questionnaire après la session 20) : déboîtement au dernier moment rétabli, 1 m avec
-- garde-fous : le premier venu de 1 m, du point de fronde, du contact proche (lastPullTTC) ou de la voiture de devant qui
-- lève le pied à wakePullGap m ou moins ; rapprochement et freinage inchangés.
for key,value in pairs({lastPullEnabled=true,lastPullLat=2.0,lastPullTTC=0.8,lastPullLogPeriod=15,lastPullGap=1.0,exitRearGap=12,exitRearLatMin=0.6,exitRearLatMax=4.5,exitHoldMax=4}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.64 (Monza S12, 13 novembre : Aasen relancé 3 s après son accident à Ascari, percuté par Lopez arrivé
-- 141 km/h plus vite, hors des 120 m regardés) : rejoinRaceTime : hors départ/premier tour, une IA accidentée ne repart
-- pas tant qu'une voiture lancée la rejoindrait en moins de rejoinRaceTime s (portée bornée à rejoinRaceReachMax m, jamais
-- moins que le réglage rejoinGap) ; rejoinRaceWait : délai avant « piste jamais libre » dans ce cas (au lieu de K.trackRecoverTime).
for key,value in pairs({rejoinRaceTime=4,rejoinRaceReachMax=450,rejoinRaceWait=15}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.64 x1 (Monza, session 13 du 13 novembre : 75 fins « cible plus rapide » toutes encore alignées dans le sillage,
-- à 4-12 m au plus près, avant le point de fronde ; frondes déclenchées à 14-21 m, perdues ensuite) : wakeHoldEnabled :
-- en course, attaquant qui attend dans le sillage (ligne droite, aligné à K.lastPullLat m au plus, point de freinage connu,
-- au plus wakeHoldGap m) : ni « cible plus rapide » ni « sans rapprochement » ni « tentative trop longue » ; slingMaxGap :
-- fronde seulement à cet écart ou moins (plus loin, il reste dans l'aspiration et le rapprochement le ramène).
for key,value in pairs({wakeHoldEnabled=true,wakeHoldGap=20,slingMaxGap=12,wakeHoldLogPeriod=20}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.64 i1 (fenêtre ouverte en jeu, décision du pilote) : réglages lus au lancement de la séance (répartition
-- des IA, départ, stratégie de départ) : grisés dans la fenêtre ouverte en jeu, effet à la prochaine séance.
M.nextSessionKeys={raceStart=true,startRealism=true,strategyStartVariety=true}
for key in pairs(M.spawnKeys) do M.nextSessionKeys[key]=true end
-- Beta 1.64 (demande du pilote du 14 novembre) : overlay affiché par bureau d'applications d'AC (src/desktops.lua) ;
-- réglage global, vrai par défaut sur les quatre bureaux (rien ne change pour qui n'y touche pas).
for _,key in ipairs({'overlayDesk1','overlayDesk2','overlayDesk3','overlayDesk4'}) do assert(M.globalDefaults[key]==nil,key); M.globalDefaults[key]=true end
-- Affinage 1.64 t1 (demande du pilote : overlay placé à un endroit différent sur chaque bureau) : overlayLayout, positions
-- par bureau (src/desktops.lua) ; vide par défaut : position d'avant sur tous les bureaux.
assert(M.globalDefaults.overlayLayout==nil); M.globalDefaults.overlayLayout=''
-- Affinage 1.64 u2 (demande du pilote : chaque élément de l'overlay affiché et placé par bureau) : overlayParts, éléments
-- masqués et détachés par bureau (src/desktops.lua) ; vide par défaut : tout affiché, tout attaché, comme avant.
assert(M.globalDefaults.overlayParts==nil); M.globalDefaults.overlayParts=''
-- Beta 1.64 (décision du pilote du 14 novembre : « jamais lever un arrêt configuré ») : sprintWaiver : la course sprint
-- (K.sprintMaxKm km ou moins) ne lève plus l'arrêt obligatoire réglé et n'est plus annoncée ; seule la course trop courte
-- (aucun tour ouvert possible) le lève encore. Le code reste, coupé.
for key,value in pairs({sprintWaiver=false}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 1.64 (clignotants des IA, src/signals.lua) : signalMinOffset : décalage commandé (part de la demi-largeur) à partir duquel
-- une IA qui cède met son clignotant.
for key,value in pairs({signalMinOffset=0.15}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.64 n1 (Monza S18 : duels côte à côte finis en accrochage à l'entrée des chicanes) : duelConcede : en course
-- hors premier tour, au freinage d'au moins duelHeavyBrake (pédale), la voiture sans droit à l'espace cède aussi à l'extérieur ;
-- cession : accélérateur au plus duelConcedeLift et prudence × duelConcedeCaution pendant duelConcedeTime s, pas de nouvelle
-- attaque pendant duelConcedeHold s ; la voiture qui a le droit tient son écart (ne tasse jamais).
for key,value in pairs({duelConcede=true,duelHeavyBrake=0.8,duelConcedeLift=0.6,duelConcedeCaution=1.5,duelConcedeTime=1.5,duelConcedeHold=3}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.64 k1 (Monza S16) : rejoinNoRetire / rejoinNoRetireMax : IA accidentée protégée du renvoi d'AC aux stands
-- pendant ses essais de redémarrage (au plus ce nombre de secondes d'immobilité) ; flTailSa : premier tour,
-- en zone de freinage, hors ligne droite, rapprochement d'au moins flTailSa km/h : radar au seuil ordinaire (plus tôt).
for key,value in pairs({rejoinNoRetire=true,rejoinNoRetireMax=60,flTailSa=30}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.64 k1 (décision du pilote, 14 novembre) : recoverRetire : en course, IA dépannée hors drapeau rouge
-- (cassée, bloquée, immobile en piste, sous neutralisation) : abandon, garée à son stand jusqu'à la fin de la session.
for key,value in pairs({recoverRetire=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.64 q1 (défense anticipée, src/director.lua) : en course, le leader couvre une fois l'intérieur du prochain virage
-- quand un suiveur plus rapide (coverSaMin km/h) est dans son aspiration (coverGap m, aligné à coverLatMax m au plus),
-- entre coverAheadMin et coverAheadMax m avant le freinage ; tenu jusqu'au freinage, au plus coverTimeMax s ; probabilité
-- coverChance + coverAssert × assurance (× l'urgence de fin de course) ; une ligne au plus toutes les coverLogGap s.
for key,value in pairs({coverEnabled=true,coverGap=20,coverSaMin=5,coverLatMax=1.2,coverAheadMin=120,coverAheadMax=400,coverTimeMax=6,coverChance=0.35,coverAssert=0.3,coverSeed=7,coverLogGap=20}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.64 o1 (Monza, session 19, demande du pilote : « s'il ressort mieux du virage, il en profite pour doubler,
-- il ne doit pas ralentir ») : exitPassEnabled : en course hors premier tour, dans les exitPassWindow s après un virage,
-- à exitPassGap m au plus d'une IA rattrapée d'au moins exitPassSa km/h : déboîtement aussitôt, du côté opposé à la cible
-- (au-delà de exitPassLatMin m de décalage ; sinon le côté choisi) ; pendant exitPassHold s : ni attente dans l'aspiration
-- ni radar sur la cible sauf contact à moins de exitPassRadarTTC s ; journal au plus une ligne par voiture toutes les
-- exitPassLogPeriod s.
for key,value in pairs({exitPassEnabled=true,exitPassWindow=2.5,exitPassGap=15,exitPassSa=12,exitPassLatMin=0.3,exitPassHold=3,exitPassRadarTTC=0.6,exitPassLogPeriod=15}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.64 o1 (glissades en courbe, session 19) : cornerGuardEnabled : en virage, prudence au moins cornerCautionMin
-- (au plus sa base). 2.0.6 (passe 34, décision du pilote du 30 novembre) : le plafond de niveau en virage (cornerLevelMax,
-- 1,03) est retiré.
for key,value in pairs({cornerGuardEnabled=true,cornerCautionMin=0.8}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.64 o1 (drapeau bleu au virage) : blueCornerClear : en course, tant que la voiture qui prend le tour est à la
-- hauteur du retardataire ou à moins de blueCornerClear m devant lui, en virage ou au freinage, il lève le pied et sa
-- prudence est multipliée par blueCornerCaution (freine plus tôt), côté gardé ; pas d'attaque sur elle pendant
-- blueNoAttack s après son passage.
for key,value in pairs({blueCornerClear=18,blueCornerCaution=1.4,blueNoAttack=5}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.64 o1 (erreur devant) : mistakePassEnabled : cible en sortie large (mistakeWheels roues dehors), en glisse
-- (mistakeSlip °) ou en inattention, rattrapée d'au moins
-- mistakePassSa km/h, à exitPassGap m au plus : déboîtement aussitôt du côté opposé (premier tour compris, côté libre).
for key,value in pairs({mistakePassEnabled=true,mistakePassSa=8,mistakeWheels=2,mistakeSlip=12}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 1.64 s1 (Monza S21) : zone dangereuse gardée par circuit : plafond au plus dangerKeptAfter m après la zone
-- (avant : K.hotspotMeters, 100 m) ; la sortie du virage n'est plus retenue à la vitesse du point le plus lent.
for key,value in pairs({dangerKeptAfter=30}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage 2.0.1 a (Monza S21-S23 après la 2.0.0 : vrais dépassements en course 7, 1 et 5 contre 16 en S20 ; « deboitement »
-- au dernier moment 2 à 3 par course, jamais à 1 m : l'IA d'AC ne s'approche pas à moins de 4 m (écart mini p10 = 4 m sur
-- 97 à 151 attaques par course)). Choix du pilote du 14 novembre (« 1 m avec garde-fous ; si la course est moins bonne, on
-- revient à 3 m ») : retour au déboîtement de S12 (lastPullEnabled=false : à K.wakePullGap m, arrêt du rapprochement à
-- K.wakeStallGapRace m ou moins, fronde ; attaque vivante et alignement gardés). Défense anticipée (une seule par course) :
-- suiveur aligné dans l'aspiration sans rapprochement mesuré (AC garde sa distance) aussi menaçant (coverSaMin 5 -> 0 km/h),
-- fenêtre jusqu'à coverAheadMax 600 m avant le freinage (400 m avant).
M.K.lastPullEnabled=false; M.K.coverSaMin=0; M.K.coverAheadMax=600
-- Affinage 2.0.1 (week-end de Monza, joueur en tête qui ralentit et s'écarte : aucune IA ne le doublait en course) :
-- en course, premier tour compris, joueur nettement plus lent que l'allure libre de l'IA (playerSlowRatio) et écarté
-- d'au moins inviteLat m ou plus lent de raceSlowPlayerSa km/h : doublé à la première occasion sûre (jamais au freinage).
M.K.raceSlowPlayer=true; M.K.raceSlowPlayerSa=20
-- Affinage 2.0.1 (décision du pilote : jaune progressif) : voiture plus rapide derrière à moins de yellowRearWatch m
-- et yellowRearSa km/h : descente de la limite à yellowRearDecel m/s² ; suiveur : enveloppe de freinage à
-- yellowFollowDecel m/s² derrière une voiture plus lente de yellowFollowSa km/h, jusqu'à yellowFollowWatch m.
M.K.yellowRamp=true; M.K.yellowRearWatch=80; M.K.yellowRearSa=15; M.K.yellowRearDecel=2.5
M.K.yellowFollowWatch=250; M.K.yellowFollowSa=15; M.K.yellowFollowDecel=6; M.K.yellowRampLogPeriod=10
-- Affinage 2.0.1 (week-end de Monza, essais et qualifications, pilote au volant) :
-- yieldExitNoDecel : hors course, limite de la cession remise à la sortie d'un virage avec un suiveur à moins de
-- yieldExitGap m : jamais sous la vitesse du moment (elle borne seulement l'accélération) ; référence du suiveur jamais
-- prise en virage. slowLapRelax : IA pas lancée (sortie, refroidissement, rentrée) avec une voiture lancée (ou plus
-- rapide de slowLapFastKmh km/h) à moins de slowLapBehind s derrière : baisse de niveau rendue dans les virages et
-- pendant slowLapExitTime s après (rendue en slowLapRelaxIn s, reprise en slowLapRelaxOut s), gardée en ligne droite.
-- pqExitPass : essais et qualifications, voiture lancée qui rattrape une voiture pas lancée : dépassement en sortie de
-- virage (règle de la course). yieldClosingTTC : hors course, cession ordinaire seulement si le suiveur arrive (contact
-- prévu à yieldClosingTTC s au plus) ; suiveur qui ne se rapproche plus : oublié après followerStallTimeOff s, virages
-- compris (yieldStallCorners).
for key,value in pairs({yieldExitNoDecel=true,yieldExitGap=40,slowLapRelax=true,slowLapBehind=5,slowLapFastKmh=20,slowLapExitTime=2.5,
 slowLapRelaxIn=0.5,slowLapRelaxOut=2,pqExitPass=true,yieldClosingTTC=4,yieldStallCorners=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
M.optionalTimerFields[#M.optionalTimerFields+1]='yieldCornerAt'
-- Affinage 2.0.2 (décision du pilote : « les deux » : vrais écarts de rythme en course et attaque plus décidée ; replays de
-- Monza : 1 à 5 vrais dépassements par course après le premier tour, écart mini médian 9 m, 10 % sous 4 m, ≈70 fins
-- « cible plus rapide ») : wearRaceMult : en course, l'usure, la gomme et le carburant pèsent davantage sur le rythme,
-- bornés à wearRaceMaxLoss / wearRaceMaxGain ; abortSlowTimeRace : en course,
-- abandon « cible plus rapide » après abortSlowTimeRace s (au lieu de abortSlowTime). Dispersion du niveau du préréglage
-- « Course réaliste » gardée à 2 % (3 % essayé : un évitement de plus au premier tour sur le banc des départs). towBoost : en course, en ligne droite dans le sillage d'une voiture
-- (towBoostMin à towBoostRange m, plus de towBoostSpeed km/h), niveau ×(1+towBoost) dégressif avec l'écart : aspiration
-- d'AC à x1 trop faible pour finir un dépassement (replays : ≈ +2 km/h). pullOutSlackMax : en course, aligné dans le
-- sillage, pas de déboîtement en sortie de virage s'il reste plus de pullOutSlackMax s de ligne droite au-delà du temps
-- pour arriver à hauteur (replays : 20 à 38 % des déboîtements à plus de 6 s du freinage) : il attend la fronde.
-- (towTooEarlyLat : jusqu'à 2,5 m de côté ; pas pour un vrai avantage de towTooEarlySa km/h ou plus). raceSlowAny : la règle
-- du joueur lent de la 2.0.1 vaut pour toute voiture juste devant, IA comprise (au premier tour : seulement écartée).
for key,value in pairs({wearRaceMult=1.8,wearRaceMaxLoss=0.03,wearRaceMaxGain=0.015,abortSlowTimeRace=4.5,towBoost=0.02,towBoostMin=3,towBoostRange=30,towBoostSpeed=200,pullOutSlackMax=3,towTooEarlyLat=2.5,towTooEarlySa=15,raceSlowAny=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.2 : SpotterEnginer renommé SpotterEngineer (décision de son pilote, 15 novembre 2026). Les deux noms sont reconnus :
-- companionNames (dossier apps/lua/<nom>, le nouveau d'abord), clés annexes lues sous le nouveau nom puis sous l'ancien.
M.K.companionNames={'SpotterEngineer','SpotterEnginer'}
M.K.sePlanKey='SpotterEngineer.pitplan'; M.K.sePlanKeyOld='SpotterEnginer.pitplan'
M.K.seStrategyKey='SpotterEngineer.strategy'; M.K.seStrategyKeyOld='SpotterEnginer.strategy'
-- Affinage 2.0.2 (vidéo du pilote, départs : de la 15e à la dernière place, les voitures se mettent en file sur la
-- trajectoire et laissent l'autre côté vide) : startFiles : en course, chaque IA garde après le feu vert la position
-- latérale de sa place sur la grille (deux files, comme la grille en quinconce) jusqu'à son premier freinage, au plus
-- startFilesMax s après le lancement ; à startFilesMerge s du premier point de freinage connu, rendue seulement dans un
-- trou de la file de la trajectoire (startFilesGapBack m derrière ou startFilesGapTime s d'une voiture plus rapide, startFilesGapAhead m devant) ; ensuite le maintien ordinaire (tenu tant qu'une voiture est à côté et pendant le
-- freinage) puis la rampe vers la trajectoire, jamais vers un côté occupé. Indépendant du réglage « Maintien de ligne
-- au départ » (resté coupé par défaut) ; suit « Premier tour attentif » (onglet Départ). Replay de Monza (2.0.1) : la file à +5,5 m de la trajectoire rejoint la
-- trajectoire en 10 à 14 s, en pleine ligne droite.
for key,value in pairs({startFiles=true,startFilesMax=25,startFilesMerge=5,startFilesGapBack=15,startFilesGapTime=2,startFilesGapAhead=20,startFilesLineWidth=0.5}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.2 f (courses du 15 novembre) : défense anticipée jamais vue en jeu (suiveur dans l'aspiration à 20-30 m, peu
-- aligné à 1,2 m près) : fenêtre élargie (25 m, 1,6 m de côté, dès 80 m avant le freinage), tirage plus probable, et bilan au
-- journal toutes les coverDiagPeriod s. Coup de pouce de l'aspiration fini towBoostEndAhead m avant le freinage.
-- 2.0.8-test2h16 (course du pilote du 7 décembre à Monza, test2h15 : 9 contacts au freinage après le premier tour, un
-- abandon à l'arrivée sur un freinage en attaque poussée ; décision du pilote du 7 décembre, questionnaire « Couper plus
-- tôt avant le freinage ») : towBoostEndAhead 150 -> 250 m (coup de pouce, poussée de l'app, et niveau de l'attaque
-- poussée : K.pushLevelGate) ; poussée coupée à moins de towPushMin m derrière une voiture dans l'axe.
for key,value in pairs({coverDiagPeriod=120,towBoostEndAhead=250,pushLevelGate=true,towPushMin=5}) do assert(M.K[key]==nil,key); M.K[key]=value end
M.K.coverGap=25; M.K.coverLatMax=1.6; M.K.coverAheadMin=80; M.K.coverChance=0.5
-- 2.0.2 g : reprise d'une IA accidentée : une voiture en course toute proche (rejoinNearBehind m derrière, ou à hauteur)
-- compte comme trafic quelle que soit sa vitesse (file arrêtée sous double jaune), sauf une autre voiture accidentée.
-- raceSlowNoUnlap : la règle « voiture lente devant » ne joue jamais contre une IA qui a un tour d'avance ou plus.
for key,value in pairs({rejoinNear=true,rejoinNearBehind=40,raceSlowNoUnlap=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.2 i (retours des joueurs) : retireBrokenOnly : en course, seule une IA vraiment cassée abandonne après un dépannage ;
-- formationWaitSign : tour de formation « arrêté » gardé quand le sens latéral n'est pas encore mesuré au feu vert.
-- failureMinLaps : jamais de panne progressive avant 2 tours bouclés (retours des joueurs).
for key,value in pairs({retireBrokenOnly=true,formationWaitSign=true,failureMinLaps=2}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.2 j (demandes des joueurs sur Overtake) : windowScale, taille du texte de la fenêtre de réglages (1 = inchangé, jusqu'à
-- 1,5 ; vue compacte en jeu comprise) ; appSounds, interrupteur général des bips de l'app (DRS et delta), vrai par défaut.
assert(M.globalDefaults.windowScale==nil and M.globalDefaults.appSounds==nil); M.globalDefaults.windowScale=0.85; M.globalDefaults.appSounds=true
assert(M.globalBounds.windowScale==nil); M.globalBounds.windowScale={0.5,1.5}
for key,value in pairs({windowScaleStep=0.05}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.2 h (pilote, 16 novembre : « en course, l'IA freine et ne me double pas si je suis plus lent, meme quand je suis dans
-- l'herbe et que je reviens sur la piste ») : yellowPassIncident : sous jaune de zone seule, la voiture en cause (accidentee,
-- hors piste, tout juste repartie) peut etre doublee ; avoidRejoinEnds : une voiture repartie qui roule sans glisser n'est
-- plus un obstacle a contourner au ralenti.
for key,value in pairs({yellowPassIncident=true,avoidRejoinEnds=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.3 a (pilote, 16 novembre : « moins de 100 km arrêt au stand désactivé par défaut, plus de 100 km activé par
-- défaut ») : mandatoryManual (global, faux par défaut) : vrai dès que le pilote règle lui-même l'interrupteur « Arrêt
-- obligatoire en course » (ou la valeur de l'arrêt dans la liste des règles) ; un jeu de règles de championnat le remet
-- à faux. Faux : en course, onglet Règles coché, la distance décide (Pits : K.sprintMaxKm km ou moins, pas d'arrêt
-- obligatoire ; au-delà, un arrêt) ; vrai : son choix est gardé quelle que soit la distance (décision du 14 novembre).
assert(M.globalDefaults.mandatoryManual==nil); M.globalDefaults.mandatoryManual=false
-- 2.2.0 (relecture du 22 déc.) : règlement reconnu à partir des valeurs (réglages sans identifiant, venus d'une ancienne
-- version) gardé tant qu'aucune valeur ne change : jusqu'à 19 jeux de règles comparés à chaque image de course avant.
-- Valeurs relues à chaque image (jamais la révision du moteur : une autre app peut modifier un profil).
local ruleMemo={values={}}
local function keptCategory(profile,p)
 local m,list=ruleMemo,M.ruleSchema
 local same=m.profile==profile and m.sport==p.sport
 if same then for i=1,#list do if m.values[i]~=p[list[i].key] then same=false; break end end end
 if not same then
  m.profile=profile; m.sport=p.sport; for i=1,#list do m.values[i]=p[list[i].key] end
  m.category=M.ruleCategory(profile,p,M.switchKeys)
 end
 return m.category
end
function M.distanceDefault(profile,p,g,run,frame)
 local chosen=p.sport~=nil and p.sport~=''
 local category=profile=='C' and M.on(p,'rules') and (chosen and p.sport or keptCategory(profile,p)) or '' -- règles éteintes : aucun effet
 run.mandatoryByDistance=profile=='C' and M.on(p,'rules') and g~=nil and g.mandatoryManual~=true
  and not (chosen and M.ruleNoDistanceStop[category] or not chosen and noDistance210[category])
 if run.mandatoryByDistance then run.mandatoryStops=1 end
 Sport.runtime(run,profile,g,frame,category)
 run.tourist=false
 if profile=='J' and frame and run.realisticPace then
  if frame.touristTrack~=frame.track or frame.touristLayout~=frame.layout then
   frame.touristTrack=frame.track; frame.touristLayout=frame.layout
   frame.tourist=M.tourist(frame.track,frame.layout)
  end
  if frame.tourist then
   run.tourist=true; run.yieldSide='right'; run.overtakeSide='left'
   run.defenseEnabled=false; run.aiTurnSignals=run.section_lateral and p.aiTurnSignals
  end
 end
 return run
end
do
 local applyRules=M.applyRules
 function M.applyRules(category,profiles,g)
  local done=applyRules(category,profiles)
  if done and g then g.mandatoryManual=false end
  return done
 end
end
-- 2.0.4 (pilote, 16 novembre, retours de joueurs : au départ, les IA quittent leur file et plongent vers la trajectoire) :
-- signProvisional : sens latéral -1 / -1 posé sans mesure (révision 23) ; la mesure tourne tant qu'il est vrai.
-- startFilesBrakeKmh : départ en deux files, premier freinage compté seulement après un lâcher du frein depuis le vert
-- ou au-delà de cette vitesse (la pédale encore enfoncée sur la grille rendait les files au bout de 1 s).
-- startRelatch : files relevées de nouveau à chaque départ donné par l'app (drapeau vert du départ lancé, extinction de
-- la grille après le tour de formation).
for key,value in pairs({signProvisional=true,startFilesBrakeKmh=30,startRelatch=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.5 b : signOffset, signSide : convention d'AC du sens latéral (-1 / -1) ; signConfirm : nombre de mesures
-- contraires identiques de suite pour qu'elle soit abandonnée (une seule suffisait : 15 cm d'écart naturel entre deux
-- voitures donnaient un sens faux, gardé pour toujours) ; calibrationMinMove : 0,5 m (0,15 avant).
for key,value in pairs({signOffset=-1,signSide=-1,signConfirm=3}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.5 c (relecture) : calibrationLate : retard (s) au-dela de calibrationTime apres lequel une mesure n'est plus conclue.
for key,value in pairs({calibrationLate=1}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.5 c (relecture) : strategyTyreKeptShare : après un arrêt demandé pour les pneus à moins de strategyTyreCheckMin
-- d'usure, part de l'usure de l'arrêt encore lue à la sortie à partir de laquelle les pneus sont jugés non changés.
for key,value in pairs({strategyTyreKeptShare=0.5}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 g (décision du pilote du 23 novembre, appels adaptés) : pitConcurrentMax : nombre maximal d'IA appelées en même
-- temps pour l'arrêt obligatoire quand la fenêtre est courte pour celles qui le doivent encore (au moins pitConcurrent).
for key,value in pairs({pitConcurrentMax=8}) do assert(M.K[key]==nil,key); M.K[key]=value end
assert(M.globalDefaults.signProvisional==nil); M.globalDefaults.signProvisional=false
-- Relecture 2.0.4 (H1) : laneLogMax : lignes « maintien de ligne » au plus par départ (la rafale de toutes les voitures à la
-- même image chassait les autres lignes de la seconde du départ, limite K.logRate).
-- Relecture 2.0.4 (H2) : leaderFallbackWarnLaps : avertissement « tours du leader indisponibles » seulement après ce nombre
-- de tours bouclés par une voiture (le repli lui-même reste immédiat).
for key,value in pairs({laneLogMax=12,leaderFallbackWarnLaps=2}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 2.0.4 (décision du pilote, journaux d'un joueur : demandes d'arrêt jamais suivies par le jeu) : pitIgnoredLaps :
-- tours bouclés par une IA appelée aux stands sans y entrer avant que la demande soit dite ignorée et abandonnée.
for key,value in pairs({pitIgnoredLaps=5}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Beta 2.0.4 (décisions du pilote, 17 novembre, essais du tour de formation : départs avortés à l'entrée des stands,
-- départ lancé en file indienne, zigzags minuscules) :
-- pitEntryBefore / pitEntryAfter : zone de l'entrée des stands (début de pit_lane.ai, lu par l'applicateur) : aucun
-- décalage du tour de formation (zigzag, deux files) de pitEntryBefore m avant à pitEntryAfter m après ;
-- (grille : un incident dans cette zone, ou d'une voiture dans la voie des stands, n'annule plus le départ) ;
-- rollPairs : départ lancé en paires côte à côte (quinconce légère : rollStagger fois une longueur d'avance pour la file
-- de la pole), appel des deux files rollPairFrom m avant la ligne (regroupement), voiture paire calée sur sa voisine
-- seulement quand les deux files sont écartées d'au moins rollPairLatMin m de plus que la largeur d'une voiture ;
-- formWeaveShare : zigzag centré sur le milieu de la piste, sur formWeaveShare de la largeur (voiture comprise) ;
-- formWeaveBend : courbure de la piste (1/m, lue sur la trajectoire, devant et ici) au-delà de laquelle le zigzag rentre ;
-- formWeaveLook : secondes d'anticipation de ce virage ; formWeaveProbe : pas (m) des points lus ;
-- formWeaveMeasure : période (s) de la mesure latérale réelle de chaque voiture (ligne « zigzag mesure » à la fin du
-- tour de formation).
for key,value in pairs({pitEntryBefore=250,pitEntryAfter=150,rollPairs=true,rollStagger=1.16,rollPairFrom=1600,
 rollPairLatMin=0.8,rollRowGap=7,rollCloseRate=1.2,rollCatchMax=30,rollCaution=0.5,rollAggression=0.8,rollCompactMax=10,rollCompactOff=14,rollCompactHold=2,rollWaitPct=70,rollWaitMinKmh=50,rollGreenLast=40,formAheadFrom=150,formAheadMax=700,formAheadPct=75,formGoAhead=20,formGoKmh=6,formGoRow=3,formGoMax=40,formWakeAfter=1,rollRowTight=6.2,rollCautionTight=0.05,rollSwapAhead=3,rollSwapTime=4,rollSwapKmh=20,rollSwapMax=25,rollTightFrom=350,rollTightCorner=0.9,rollWaitUntil=700,greenSlack=5,greenRate=2,greenTime=0.2,greenFrom=15,greenBeside=1,rollAheadFrom=15,rollAheadRate=0.5,rollFarGap=40,rollHoleCars=3,rollWaitFrom=80,rollWaitFarKmh=40,formCatchFrom=1600,formCatchPct=30,formWeaveSpeed=4,formWeaveAccel=30,formWeaveTau=0.02,formWeaveFlat=3,gridColumnEarly=350,burnFrom=1600,burnTo=700,burnSlowKmh=30,burnGap=45,burnSlowMax=7,burnGoMax=4,burnGoGap=12,burnBrake=1,burnBrakeTime=1.2,burnIncidentGrace=2,burnClearBehind=25,burnClearTime=1.5,burnBrakeDrop=45,burnRest=1.5,rollLogPeriod=4,rollLogCars=8,formWeaveShare=0.9,formWeaveBend=0.004,formWeaveLook=1.5,formWeaveProbe=15,formWeaveMeasure=0.2}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Affinage du 17 novembre (essais du pilote à Monza, replays analysés) : rollRowGap (m entre deux rangées du départ
-- lancé), rollCloseRate (km/h de recul par mètre d'avance d'une paire) ; formCatchFrom / formCatchPct : regroupement de
-- fin de tour, les voitures derrière la tête peuvent rouler formCatchPct % plus vite ; rollCloseRate ramené de 2 à 1,2 en 2.2.0
-- (23 décembre, 17 touchettes de 4 à 16 km/h au regroupement : la limite baissait plus vite que l'IA ne ralentit) ; formWeaveSpeed / formWeaveAccel /
-- formWeaveTau : vitesse, montée et lissage latéraux propres au zigzag ; formWeaveFlat : vague en trapèze (sinus x
-- formWeaveFlat, borné à 1) ; gridColumnEarly : colonne de la grille prise dès ce nombre de mètres de la place ;
-- (2.0.5 c, relecture : gridSteerFreeze, gridFreezeKmh et gridFreezeTol supprimées, le décalage n'est plus figé dans les
-- derniers mètres depuis le 18 novembre) ; burn* :
-- burnouts et gros freinages avant la grille (src/antics.lua, burn).
-- Zigzag : borne relevée (la borne du bord, demi-voiture et K.formWeaveEdge m, reste la vraie limite) ; marge au bord
-- ramenée de 0,6 à 0,3 m (90 % de la largeur laisse 0,45 m de chaque côté sur une piste de 9 m).
M.K.formWeaveMax=0.97; M.K.formWeaveEdge=0.3
-- 2.0.4 (iwouldsayhello) : écart (m) en deçà duquel une voiture d'une classe plus rapide, collée derrière à la même
-- allure, est laissée passer (src/director.lua).
for key,value in pairs({classGlueGap=15}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 q (étude 14, course du pilote du 25 novembre : contact à 80 s, attaque tenue à 0,23 de 0,57 dans un freinage du
-- premier tour, à cheval sur la voie de la voiture de derrière) : flHalfShare : au premier tour, attaque restée sous
-- cette part de son décalage voulu, côté fermé (borne de largeur sous le décalage atteint), à l'approche d'un point de
-- freinage : abandon avant le freinage ; flHalfOverlap : la cible doit être encore devant de plus de ce nombre de
-- mètres (centre à centre).
for key,value in pairs({flHalfShare=0.6,flHalfOverlap=0}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 s (passe 16, décision du pilote du 25 novembre : lignes calculées par l'app) : intérieur du prochain virage pour
-- l'attaque (src/director.lua insideSide) : insideEnabled : interrupteur (tests, arrêt d'urgence) ; insidePeriod : relu
-- au plus toutes les ce nombre de secondes par attaquant ; insideAheadMin / insideAheadTime : braquage à au moins ce
-- nombre de mètres (jamais de changement de côté au braquage) et au plus à ce nombre de secondes de la voiture (au-delà,
-- le dépassement finit en ligne droite : règle d'avant) ; insideAheadMax : point de freinage lu au plus à ce nombre de
-- mètres (comme coverAheadMax) ; insideTurnMin : vrai virage (changement de cap en rad ; un pli de ligne droite n'a pas
-- d'intérieur) ; insideRoomMin : place en mètres au-delà de la trajectoire du côté intérieur au braquage ; insideLatMax :
-- cible déjà écartée d'au moins ce nombre de mètres : règle d'avant (côté opposé à son écart).
for key,value in pairs({insideEnabled=true,insidePeriod=0.5,insideAheadMin=30,insideAheadTime=4,insideAheadMax=600,insideTurnMin=0.6,insideRoomMin=2.5,insideLatMax=1.0}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 q (étude 14, décision du pilote du 25 novembre : « +2 % tout de suite ») : levelLift : niveau réglé (onglet
-- Général) multiplié par ce facteur avant la dispersion et les autres facteurs (src/director.lua baseModifiers) ;
-- réglage affiché, préréglages et taux d'erreurs (src/mistakes.lua) inchangés ; plafonds 1,10 (natif) et 1,03 (virage)
-- inchangés.
for key,value in pairs({levelLift=1.02}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 r (passe 15, décision du pilote du 25 novembre, « moins de neutralisations partout », valeurs proposées) :
-- majorLineLat : une voiture immobilisée en piste bloque la trajectoire des IA quand son centre en est à ce nombre de
-- mètres au plus (demi-largeur de voiture et 1 m ; plus serré que redOffLine, qui décide d'une voiture comptée contre
-- le drapeau rouge) ; majorOffLineExtra : seule hors de la trajectoire, incident majeur ce nombre de secondes après le
-- délai réglé (majorIncidentTime) : d'ici là, le redémarrage (rejoinMaxTime) ou le dépannage a eu lieu (src/incidents.lua).
for key,value in pairs({majorLineLat=2.0,majorOffLineExtra=30}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 r (passe 15, même décision) : neutralClearHold : une neutralisation finit ce nombre de secondes après le dernier
-- incident majeur, au moins la durée minimale réglée (neutralizationHold) depuis son début (src/incidents.lua).
for key,value in pairs({neutralClearHold=10}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 r (passe 15, même décision) : doubleNearEdge : double jaune aussi pour une voiture arrêtée hors piste à ce nombre
-- de mètres au plus au-delà du bord (src/incidents.lua).
for key,value in pairs({doubleNearEdge=1.5}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 w (passe 21, course du 26 novembre, décisions du pilote du 26 novembre) : redExitStill : après un drapeau rouge,
-- une voiture dont la sortie est ouverte mais qui reste immobile à son emplacement (sous boxReleaseStill km/h) ce nombre
-- de secondes ne retient plus la suivante (joueur compris), et ne retient plus la rentrée de la voiture de sécurité
-- (src/incidents.lua) ; redBoxStuckLog : IA encore à son emplacement ce nombre de secondes après l'ouverture de sa
-- sortie : une ligne au journal avec ce qui la retient (src/engine.lua).
for key,value in pairs({redExitStill=4,redBoxStuckLog=10}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 w (passe 21, décision du pilote du 26 novembre) : doubleOnTrackLat : une voiture arrêtée en piste n'a le double
-- jaune qu'à ce nombre de mètres au plus de la trajectoire des IA (centre de la voiture) ; au-delà, jaune simple
-- (src/incidents.lua) ; hors piste, doubleNearEdge comme avant.
for key,value in pairs({doubleOnTrackLat=5}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 w (passe 21, même course) : avoidLogGap : une ligne « evitement: » par épisode, au plus une toutes les avoidLogGap
-- secondes par IA ; avoidLogRate : au plus ce nombre de ces lignes par seconde pour tout le peloton (la limite du journal,
-- logRate lignes INFO par seconde, reste aux autres lignes) (src/director.lua).
for key,value in pairs({avoidLogGap=5,avoidLogRate=3}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 x (passe 22, course du 27 novembre, décisions du pilote du 27 novembre) :
-- slowAccelMin : IA « anormalement lente » : aucun temps compté tant qu'elle accélère de plus de slowAccelMin m/s² (une
-- voiture qui repart d'un bouchon n'est pas une voiture lente) ; accélération lissée sur slowAccelTau s, chaque mesure
-- bornée à slowAccelMax m/s² (déplacement, à-coup de lecture) (src/engine.lua).
-- zoneSwitchGap : zone jaune repassée de double à simple (ou de nouveau double après) : une ligne au journal, au plus une
-- toutes les zoneSwitchGap s par voiture (src/incidents.lua).
-- contactStillKmh, contactLiveGap : contact d'une paire qui se touche encore (vue en contact il y a moins de
-- contactLiveGap s) à moins de contactStillKmh km/h d'écart : pas de nouvelle ligne au journal (src/engine.lua).
-- logStartTime, logStartLines : début de session : pendant logStartTime s, jusqu'à logStartLines lignes INFO de plus que
-- la limite du journal (logRate par seconde) ; borne : 3 secondes de lignes INFO et WARN à la limite plus cette réserve
-- tiennent dans le journal circulaire (logLines) entre deux relevés (journalPeriod s) (src/util.lua, src/engine.lua).
for key,value in pairs({slowAccelMin=2,slowAccelTau=0.5,slowAccelMax=15,zoneSwitchGap=3,contactStillKmh=3,contactLiveGap=1,logStartTime=2,logStartLines=80}) do assert(M.K[key]==nil,key); M.K[key]=value end
assert(M.K.logStartLines+(math.ceil(M.K.journalPeriod)+1)*2*M.K.logRate<=M.K.logLines,'logStartLines')
-- 2.0.6 y (passe 23, deux courses de suite au même indice de session, en ligne) :
-- raceClockBack, raceClockConfirm : course finie, horloge de la session revenue en arrière d'au moins raceClockBack s et
-- restée en arrière raceClockConfirm s : nouvelle course, récapitulatif et place de départ repris de zéro (src/engine.lua).
for key,value in pairs({raceClockBack=5,raceClockConfirm=0.5}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 z (passe 24, audit des lignes droites du 27 novembre, décisions du pilote du 27 novembre) :
-- cornerFlatLead : courbe prise à fond (ni frein du pilote, point de freinage connu à au moins cornerFlatLead s) : pas de
-- priorité au virage (src/director.lua) ; l'horizon de K.overlapYieldBrakeLead (au-delà, les règles de la ligne droite).
-- followStraightFree : (gardé par le pilote le 28 novembre ; false pour le couper) en course, ligne droite, voiture de
-- devant qui ne se rapproche pas : pas de prudence de suivi (src/director.lua).
-- yellowAfterCorner : l'enveloppe d'approche d'une zone jaune ne commence pas avant le dernier virage pour lequel la
-- voiture freine de toute façon entre elle et la zone (src/incidents.lua, M.cap) ; yellowCornerDip : un virage, c'est une
-- allure libre de référence sous yellowCornerDip fois la vitesse de la voiture (elle va ralentir pour lui).
-- cornerLogGap, cornerLogMin : ligne « priorite au virage » : une par paire et par épisode (même paire revue moins de
-- cornerLogGap s après sa dernière cession : rien de plus), au plus une toutes les cornerLogMin s par IA (src/director.lua).
for key,value in pairs({cornerFlatLead=2.0,followStraightFree=true,yellowAfterCorner=true,yellowCornerDip=0.9,cornerLogGap=20,cornerLogMin=5}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 (passe 25, course du pilote du 28 novembre : un tête-à-queue et deux voitures arrêtées derrière lui dans la ligne
-- droite des stands ont armé un point difficile et sa zone dangereuse, gardée pour le circuit : toutes les IA perdaient
-- environ 14 km/h à chaque tour dans cette ligne droite ; décisions du pilote du 28 novembre) :
-- dangerFlatOut : aucune zone dangereuse armée là où les IA sont à fond, une zone gardée à un tel endroit ignorée
-- (src/incidents.lua M.flatOut : allure libre de la flotte, sans virage ni freinage ; false : règle d'avant).
-- hotspotChainTime : une voiture qui s'arrête ou part en tête-à-queue alors qu'une autre, à moins de K.hotspotMeters m de
-- là, est encore dans un incident commencé depuis au plus hotspotChainTime s : même chaîne, un seul incident pour le
-- seuil du point difficile (0 : chaque voiture compte, règle d'avant).
for key,value in pairs({dangerFlatOut=true,hotspotChainTime=20}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 (passe 26, course du pilote du 29 novembre : la zone gardée de la ligne droite des stands appliquée à chaque tour,
-- jamais ignorée : aucune IA n'apprend son allure sous le plafond, l'étendue restait inconnue ; décision du pilote du 29
-- novembre) :
-- dangerKeptHoles : endroits inconnus de l'étendue plafonnée d'une zone gardée pas comptés comme des trous ; jugés sur
-- les endroits connus autour et l'allure gardée au point de la zone (src/incidents.lua M.flatOut ; false : règle d'avant).
for key,value in pairs({dangerKeptHoles=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 (passe 25b, même course : une IA seule en classe 1 dans un plateau d'une seule classe, une cession de classe à une
-- voiture du même tour, finie « suiveur perdu » et suivie d'un retour en travers devant elle ; décisions du pilote du 28
-- novembre) :
-- classSameBins : classes reconnues sur l'allure ramenée aux mêmes endroits pour toutes les voitures (src/classes.lua) ;
-- false : moyenne des seuls endroits appris (règle d'avant).
-- yieldLostGrace : en course, cession au drapeau bleu ou à une classe : suiveur absent de la perception perdu seulement
-- après K.targetLostGrace s (src/director.lua).
-- yieldPathGuard, yieldPathTime, yieldPathMargin : en course, une IA qui cède ne revient pas vers la trajectoire devant
-- une voiture qui arrive derrière (au moins K.rearMinSa km/h plus vite, là dans yieldPathTime s) dans le chemin du retour
-- (de ce côté, à moins de la distance à parcourir plus yieldPathMargin m), au plus 2 fois la durée maximale de cession.
for key,value in pairs({classSameBins=true,yieldLostGrace=true,yieldPathGuard=true,yieldPathTime=3,yieldPathMargin=2}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 (passe 27, course du pilote du 29 novembre : point de freinage du premier tour appris en pleine ligne droite des
-- stands sur le frein léger d'une IA 3 s après le feu vert, 80 -> 67 km/h puis réaccélération ; la suite libre en ligne
-- droite et la fronde s'y fermaient à chaque tour ; décision du pilote du 29 novembre) :
-- firstLapLaunchReal, firstLapRealDrop, firstLapRealPct : premier tour attentif d'un départ arrêté (feu vert, extinction
-- des feux d'un départ arrêté), jusqu'au premier vrai freinage de chaque IA (vitesse tombée d'au moins firstLapRealDrop
-- km/h et d'au moins firstLapRealPct de la vitesse du début du freinage, frein encore appuyé) : le point de freinage
-- d'un début de freinage libre est posé tout de suite comme avant, et retiré si le frein est relâché avant ce vrai
-- freinage (src/firstlap.lua). Ensuite, relances et départ lancé : règle d'avant. false : règle d'avant.
for key,value in pairs({firstLapLaunchReal=true,firstLapRealDrop=25,firstLapRealPct=0.15}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 (passe 28, même course : ce frein léger posait aussi le premier freinage du peloton du départ, les voitures
-- derrière y perdaient leur lancement libre ; décision du pilote du 29 novembre) : startPackReal : départ arrêté (feu
-- vert, extinction des feux), premier freinage du peloton (src/director.lua) posé tout de suite comme avant, retiré si
-- l'IA qui l'a posé relâche le frein avant un vrai freinage (mêmes marges que la passe 27 : FirstLap.realBrake) ; les
-- voitures qui ne l'avaient pris que de lui reprennent leur lancement. false : règle d'avant.
for key,value in pairs({startPackReal=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 (passe 29, course du pilote du 29 novembre au soir : creux de pédale d'AC de 0,15 s au milieu d'un vrai premier
-- freinage, 239 -> 52 km/h, pris pour un frein léger relâché) : firstLapReleaseHold : passes 27 et 28, un frein relâché
-- (pédale de l'IA au plus K.ruleBrake) ne compte qu'après firstLapReleaseHold s ; pédale reprise avant : le même
-- freinage continue, vitesse comptée depuis son début (FirstLap.brakeHeld, src/firstlap.lua et src/director.lua).
for key,value in pairs({firstLapReleaseHold=0.3}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 (passe 30, décision du pilote du 30 novembre) : AI Line Studio, app de la suite (src/ails.lua) : ailsSupport :
-- installée (apps/lua/<ailsFolder>/manifest.ini, vu une fois au lancement), le fichier des zones du circuit est relu à
-- sa demande (clé ac.store ailsReloadKey relue toutes les ailsPoll s, message du canal partagé ailsChannel), ses zones
-- (note commençant par ailsTag) restent dans le fichier quand l'app l'enregistre, et chacun de ses bonjours reçoit une
-- réponse (au plus une toutes les ailsAckGap s, au plus ailsHelloQueue en attente) ; textes de plus de ailsTextMax
-- octets ignorés ; ailsLinesKey : état des lignes qu'elle donne aux IA, relu avec la clé de rechargement, noté au
-- journal seulement (une ligne au plus toutes les ailsLinesGap s ; décision du pilote du 30 novembre). false, ou AI Line
-- Studio absente : rien de tout cela (comme avant).
-- 2.0.6 (passe 31, course du pilote du 30 novembre, décision du pilote du 30 novembre) : unfitTow : une IA jugée hors
-- d'état de rouler (« ne peut plus rouler », src/incidents.lua) le reste jusqu'à son dépannage, qu'elle reparte, se
-- traîne ou que l'incident finisse ; dépannée jusqu'à son stand dès que la piste le permet, au plus unfitTowMax s après
-- le verdict ; en course, règles qui neutralisent : neutralisation aussitôt (VSC en F1), où qu'elle soit, seulement pour
-- une IA cassée (moteur, suspension, boîte ; une IA intacte qui ne repart pas : dépannée sans neutralisation, réparée,
-- décision du pilote du 30 novembre, Q2). Déplacement de CSP absent, ou false : comme avant.
for key,value in pairs({unfitTow=true,unfitTowMax=3}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 (passe 32, décisions du pilote du 30 novembre) :
--  firstLapLearnQuiet : premier tour attentif coupé : points de freinage du premier tour appris quand même, sans
--   effet de pilotage (src/firstlap.lua M.learnArm) ; false : aucun point appris (comme avant) ;
--  dangerKeptStartOnly : zone dangereuse gardée (fichier du circuit, ou gardée pendant le lancement) : plafond et
--   vitesse de repli seulement dans la fenêtre du départ, du premier tour et des relances (t.hotspotPause, la même
--   que celle où ces zones naissent) ; ensuite aucun plafond ; zones armées, comptées, gardées et vieillies comme avant ;
--  dangerKeptTailNoLearn : aucune allure apprise après le point d'une zone gardée, dans son étendue (plus d'allure
--   apprise sous le plafond du repli, rabotée de 4 % à chaque endroit suivant) ;
--  yellowDismissedNoHold : voiture écartée par l'app (arrêtée hors piste, loin de la trajectoire) : zone jaune fermée
--   à la fin de l'incident, sans la tenue p.yellowHold ; toute autre tenue inchangée.
for key,value in pairs({firstLapLearnQuiet=true,dangerKeptStartOnly=true,dangerKeptTailNoLearn=true,yellowDismissedNoHold=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 (passe 33, décision du pilote du 30 novembre, Q3 b) :
--  dangerKmhFromFleet : vitesse de repli d'une zone gardée (z.kmh) jamais prise à l'armement (allure de la flotte du
--   premier tour, là où l'accident ralentit tout le monde) ; prise une fois, à la médiane de dangerFillPasses passages
--   de voitures libres au point de la zone (conduite libre, comme l'allure apprise), hors de la fenêtre du départ,
--   jamais le premier passage d'une voiture dans le lancement (premier tour, tour de sortie) ;
--   zone sans vitesse : règle « allure inconnue » (plafond sur l'allure connue à l'endroit, sinon aucun) ; false :
--   comme avant (allure de la flotte à l'armement, ou dès qu'elle est connue) ;
--  dangerFillStep : déplacement (m) au-delà duquel un passage n'est pas compté (téléportation, image très lente).
for key,value in pairs({dangerKmhFromFleet=true,dangerFillPasses=3,dangerFillStep=100}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 (passe 34, suite de la passe 33, décision du pilote du 30 novembre, Q4 a) : dangerBirthFallback : zone gardée née
--  dans la fenêtre d'un départ (nouvelle, pas une zone retrouvée) : allure de la flotte à son point à l'armement, ou dès
--  qu'elle y est connue, en vitesse de repli (z.birthKmh, jamais enregistrée) jusqu'à la fin de cette fenêtre ; le
--  fichier garde la seule vitesse des passages libres ; false : comme la passe 33.
for key,value in pairs({dangerBirthFallback=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 (passe 33, essais et qualifications du 30 novembre, décision du pilote du 30 novembre) : qualiOutYield : IA pas
--  lancée qui cède à une voiture lancée (s.yieldQuali) : baisse du tour de chauffe ou de refroidissement jamais rendue
--  pendant la cession (src/quali.lua M.relax) ; cession tenue tant que la voiture lancée est derrière, dans la portée de
--  la cession et encore lancée (ni durée maximale avant deux fois elle, ni « ne se rapproche plus », ni « bloqué
--  derrière » ; absente : après targetLostGrace s) ; retour vers la ligne gardé contre une voiture qui arrive (comme en
--  course) ; côté réglé pris par la voiture lancée qui arrive : l'autre ; affichage du niveau après la baisse du tour
--  de chauffe (essais et qualifications) ; false : comme avant.
for key,value in pairs({qualiOutYield=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 (passe 34, essais du pilote du 30 novembre : résultats d'AC remplis de tours fictifs quand le joueur quitte la
-- session ; décision 4 du pilote) : bestLapLog : essais, qualifications et course : une ligne à chaque nouveau meilleur
--  tour personnel d'une IA, seulement un tour vraiment roulé sous les yeux de l'app (passage de la ligne vu au début et à
--  la fin, compteur de tours +1, ni stands, ni déplacement, ni tour invalidé par AC, voiture vue sans interruption de
--  plus de bestLapGap s), avec le niveau, le grip et la prudence écrits, moyennés en virage ; meilleur tour réel du
--  plateau dans le résumé de la minute ; false : rien ;
--  bestLapTol : écart (s) toléré entre la durée du tour mesurée par l'horloge de l'app et le temps d'AC ;
--  bestLapWait : attente (s) du temps d'AC après le passage de la ligne.
for key,value in pairs({bestLapLog=true,bestLapTol=1,bestLapWait=2,bestLapGap=0.5}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 (passe 35, course multiclasse d'un joueur du 28 novembre : IA dépannées jamais reparties de leur stand ; décision du
-- pilote du 1er décembre) : towBackLog : IA dépannée par l'app (ou revenue à son emplacement sans sortir de la voie des
--  stands), protégée du renvoi d'AC jusqu'à sa sortie de la voie (src/engine.lua, M.towBack), encore dans la voie
--  towBackLog s après la dernière retenue de l'app : une ligne de diagnostic, une fois ;
--  runsLiftLead : essais et qualifications, demande d'arrêt de l'app levée runsLiftLead s avant la fin de l'attente prévue
--  à l'emplacement, voiture encore retenue (src/runs.lua) ; au moins une période de la demande (K.weatherPeriod).
for key,value in pairs({towBackLog=90,runsLiftLead=2}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.6 (passe 35b, décision du pilote du 2 décembre, Q1 b) : towGapNoRetire : IA intacte immobilisée qui attend un
--  dépannage de l'app, protégée du renvoi d'AC jusqu'au dépannage, au plus K.rejoinNoRetireMax s d'immobilité
--  (src/engine.lua, M.towBack) ; false : comme la passe 35.
for key,value in pairs({towGapNoRetire=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.7 (course du pilote du 3 décembre, décision du pilote du 3 décembre) : retireTowHold : en course, abandon d'une IA
-- cassée gardé en attente pendant son dépannage par l'app (K.towWindow s depuis la dernière demande, src/engine.lua) : AC
-- peut signaler la voiture aux stands quelques images après le saut de position ; false : comme la 2.0.6.
for key,value in pairs({retireTowHold=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.7 (course du pilote du 3 décembre : IA dépannée au premier tour, restée à son emplacement toute la course sans
-- aucune retenue de l'app, d'AC ni de CSP ; décision du pilote du 3 décembre) : towWake : en course, IA dépannée par l'app
-- (ou revenue à son emplacement) restée à son emplacement towWakeAfter s sans retenue de l'app ni demande d'arrêt ou
-- réparation d'AC : réveillée comme la voiture de sécurité libérée (Beta 1.25 : réveil, départ immédiat, aucun freinage
-- forcé), toutes les K.scKickPeriod s tant qu'elle y reste (src/engine.lua, M.towBack ; src/applier.lua). 20 s : au-delà
-- des départs normaux vus après un dépannage (8 à 19 s, réparation comprise) ; false : comme la 2.0.6.
for key,value in pairs({towWake=true,towWakeAfter=20}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.7 (deux courses du pilote du 3 décembre, journal et replay : 212 attaques « rapprochement », aucune réussie,
-- lancées quand la cible freinait déjà : l'écart en mètres fond au freinage sans vrai gain ; décision du pilote du
-- 3 décembre) : raceTimeClose : en course, une attaque lancée sur un simple rapprochement exige aussi un vrai gain en
-- temps (temps écoulé depuis le passage de la cible à l'endroit où se trouve l'IA, src/perception.lua M.timeGap ; même
-- mémoire K.closeMemory que le terrain gagné), converti en mètres à la vitesse de l'IA : au moins raceTimeCloseMin m
-- (6 m : environ 0,1 s à 220 km/h ; avant les vrais dépassements de ces courses, 8 sur 9 au-dessus). Historique de
-- l'avancement de chaque voiture : tgSlots échantillons, un toutes les tgSample s ; un saut de plus de tgJump m d'une
-- image à l'autre (dépannage) le remet à zéro. Gain en temps par seconde : vitesse de l'IA sur celle de la voiture de
-- devant à son passage au même endroit, moins 1 (borné à tgRateMax ; ignoré sous tgSpeedMin m/s). false : comme la 2.0.6.
for key,value in pairs({raceTimeClose=true,raceTimeCloseMin=6,tgSample=0.05,tgSlots=100,tgJump=50,tgSpeedMin=2,tgRateMax=1}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.7 (trois courses du pilote du 3 décembre, journaux et replays ; décision du pilote du 3 décembre : « tout dans la
-- 2.0.7 ») ; chaque changement derrière son drapeau (false : comme la 2.0.7-test3).
-- sideCap : largeur annoncée qui fait une marche (entrée des stands comptée dans la largeur de certains circuits : une IA
-- en attaque, décalée de 0,53 d'un côté de 6,9 m, envoyée à 9 m quand ce côté passe à 22,9 m, contre le muret, moteur
-- cassé, trois IA hors course) : largeur bornée à celle d'avant la marche, qui ne regagne que sideGrow m par m, jusqu'à
-- rejoindre l'annoncée. Marche : plus de sideStep m gagnés en sideStepRun m au plus, tenue sideStepHold m (une largeur
-- qui retombe aussitôt n'en est pas une). Table des largeurs remplie en fond (sideFillPerFrame points par image), bornes
-- calculées une fois pleine. Décalage écrit ramené à la largeur bornée, ici et sideNearTime s devant à sa vitesse (à
-- partir de sideNearMin m ; ici seulement en dessous : grille, voie lente) : décalage tenu en mètres.
for key,value in pairs({sideCap=true,sideStep=3,sideStepRun=3,sideStepHold=5,sideGrow=0.1,sideFillPerFrame=200,sideNearMin=2,sideNearTime=0.15}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- raceTimeStart : en course (hors premier tour), départ d'une attaque en ligne droite sur le seul gain en temps (au moins
-- raceTimeCloseMin m à sa vitesse, sans recul en ce moment : raceStartSaMin km/h) ; une attaque sur rapprochement n'est
-- plus lancée quand la cible freine, ni à moins de raceStartLead s du prochain point de freinage de l'IA. Attaques au
-- freinage (décision du pilote, 1.63 w2) jamais concernées.
for key,value in pairs({raceTimeStart=true,raceStartLead=2,raceStartSaMin=0}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- dropFast : IA qui ralentit d'un coup (moteur cassé en pleine ligne droite : roue libre 4 s avant d'être percutée) :
-- sous dropRatio fois son allure ici, décélérant d'au moins dropDecel m/s², sans freiner : obstacle aussitôt (avant :
-- K.slowObstacleTime s), dégâts relus.
for key,value in pairs({dropFast=true,dropRatio=0.5,dropDecel=4}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- recapNoSafetyCar : place du joueur au récapitulatif de course sans la voiture de sécurité classée devant lui (« P23 sur
-- 22 »).
for key,value in pairs({recapNoSafetyCar=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.7-test5 (quatre courses du pilote du 4 décembre ; décision du pilote du 4 décembre), chaque point seulement ajouté :
-- raceReach : en course, hors premier tour, une attaque sur rapprochement exige aussi que la ligne droite jusqu'au
-- prochain point de freinage appris laisse le temps d'arriver à hauteur (même garde que le côté qui s'ouvre :
-- passSoonShare) ; point inconnu : permise (à Spa, départs à 37 m avec 3 à 4 s de ligne droite, 35 tentatives sur 56
-- tenues 30 s à travers les virages).
-- dropPitGrace, dropBrakeFree : « IA qui ralentit d'un coup » jamais dans les dropPitGrace s après la voie des stands
-- (route de sortie, comparée à l'allure de la trajectoire : 12 fausses alertes sur 12 à Spa), ni avant dropBrakeFree s
-- sans pédale de frein ni frein de l'app (décélération lissée encore forte juste après un gros freinage : 49 IA saines à
-- Singapour).
for key,value in pairs({raceReach=true,dropPitGrace=10,dropBrakeFree=1}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.7-test6 (courses du pilote du 4 décembre après-midi : le réveil dans la voie de la test5 n'a pas libéré une IA
-- dépannée arrêtée dans la voie rapide jusqu'à la fin, accélérateur tenu à 20 % par AC ; seul un nouveau placement à son
-- emplacement l'a fait repartir ; décision du pilote du 4 décembre) : towReplace : en course, IA dépannée (ou revenue à son
-- emplacement) arrêtée dans la voie des stands hors de son emplacement (sous towStillKmh km/h) towReplaceAfter s, sans
-- retenue de l'app, d'AC ni drapeau rouge : replacée une seule fois à son emplacement (déplacement de CSP, comme le
-- dépannage) ; encore arrêtée towReplaceRetire s après, sans retenue : abandon, garée à son stand jusqu'à la fin.
for key,value in pairs({towReplace=true,towReplaceAfter=40,towReplaceRetire=20,towStillKmh=1}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Instants de dropPitGrace et dropBrakeFree (src/engine.lua), recalés avec l'horloge comme les autres.
for _,key in ipairs({'dropPitAt','dropBrakeAt'}) do table.insert(M.optionalTimerFields,key) end
-- 2.0.9 (relecture) : horloges du déboîtement au départ recalées aussi.
for _,key in ipairs({'sdArmAt','sdAt','npAt','sdLostAt','sdHeldAt','qsArmAt','qsAt','qsNext','startOpenOffAt','startOpenOffTau','huntLogAt','sdWay','intentAt'}) do table.insert(M.optionalTimerFields,key) end
for key,value in pairs({ailsSupport=true,ailsFolder='AILineStudio',ailsFolder2='WHK_AILineStudio',ailsReloadKey='AILineStudio.reload',ailsChannel='VC_SUITE_SYNC_V1',ailsTag='[AILS]',ailsPoll=1,ailsAckGap=1,ailsHelloQueue=4,ailsTextMax=256,ailsLinesKey='AILineStudio.lines',ailsLinesGap=5}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8 (chantier des attaques, décision du pilote du 5 décembre : aspiration faite par l'app, entre IA, modérée ;
-- étude scratchpad ana1205b/etude_aspiration_app.md) : towPushAccel m/s² vers l'avant (≈ +5 km/h de pointe dans le
-- sillage), pleine jusqu'à towPushFull m, nulle à K.towBoostRange m ; gardée towPushHold s au déboîtement ;
-- towPushMassDefault kg si CSP ne donne pas la masse. Sécurités dans la tâche physique (AdvancedIA_tow.lua).
-- 2.0.8-test2h14 (course du pilote du 7 décembre à Monza, test2h13 : +10 km/h dans le sillage, écart jamais refermé,
-- 59 tentatives pour 7 dépassements ; décision du pilote du 7 décembre, questionnaire « Doublée et gardée au
-- déboîtement ») : towPushAccel 0,35 -> 0,7 m/s², towPushHold 1 -> 3 s.
-- 2.0.8-test2h15 (course du pilote du 7 décembre à Monza, test2h14, replay : les IA sortent des virages 25 m derrière, où la
-- poussée était presque nulle ; 10 m au mieux au freinage, jamais le contact ; décision du pilote du 7 décembre,
-- questionnaire « Pleine à 25 m, nulle à 45 m ») : towPushFull 15 -> 25 m, portée propre towPushRange 45 m (avant : celle
-- du coup de pouce, K.towBoostRange, 30 m).
-- 2.0.8-test2h18 (cinq courses du pilote du 7 décembre à Monza : portée 15-30 m, 3 contacts et 5 dépassements ; 25-45 m,
-- 9 à 17 contacts et 34 à 42 dépassements ; décision du pilote du 7 décembre, questionnaire « Intermédiaire ») :
-- towPushFull 25 -> 20 m, towPushRange 45 -> 35 m.
for key,value in pairs({towPushAccel=0.7,towPushFull=20,towPushRange=35,towPushHold=3,towPushMassDefault=1000}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8 (Spa, 5 décembre au soir ; décision du pilote du même soir) : prudence du défenseur au freinage. Une IA qui aborde
-- un freinage (point connu à moins de duelDefLead s, ou freinage d'elle-même au-delà de K.duelHeavyBrake), au-dessus de
-- duelDefSpeed km/h, avec une voiture à côté à son niveau ou derrière (jusqu'à duelDefBehind m, centre à centre),
-- décalée d'au moins duelDefLat m : prudence ×duelDefCaution, gardée duelDefHold s après la dernière image vue.
-- 2.0.8 (décision du pilote du 6 décembre, B1) : points de freinage appris pendant toute la course (src/firstlap.lua,
-- M.sessionLearn), au plus sessionBrakePoints (longs circuits : bien plus que les K.firstLapPoints du premier tour) ;
-- prêts quand une IA a fait un tour complet pendant l'apprentissage, sans saut de plus de sessionJump tour d'une image.
for key,value in pairs({sessionBrakePoints=128,sessionJump=0.05}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2h14 (course du pilote du 7 décembre à Monza, test2h13 : les 5 accrochages sérieux suivent une « defense au
-- freinage », 17 épisodes sur 28 avec l'adversaire 4 à 8 m derrière : le défenseur ralentit devant un attaquant lancé ;
-- décision du pilote du 7 décembre, questionnaire « Vraiment côte à côte seulement ») : duelDefBehind 8 -> 3 m (centre à
-- centre : l'adversaire chevauche le défenseur).
for key,value in pairs({duelDefend=true,duelDefCaution=1.25,duelDefLead=1,duelDefBehind=3,duelDefLat=2,duelDefHold=0.3,duelDefSpeed=120,duelDefLogGap=3}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2g (course du pilote du 6 décembre à Spa ; décision du pilote du 6 décembre, questionnaire 5) : remise des
-- gaz progressive (src/mood.lua) seulement après un vrai lever de pied dans le virage (accélérateur le plus bas sous
-- 1 - exitStep, ou frein), jamais sous l'accélérateur le plus bas tenu dans ce virage ; false : comme avant.
for key,value in pairs({exitNeedsLift=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2g (course du pilote du 6 décembre à Spa, replay AC_061226-145043 : 58 levers de pied par paliers de 0,05
-- après 0,5 s et plus à fond, 51 à la sortie de Pouhon ; décision du pilote du 6 décembre) : pas de remise des gaz
-- progressive quand l'IA tient déjà l'accélérateur à fond (au moins 1 - exitStep) depuis exitLateFull s à la fin du
-- virage (src/mood.lua) ; 0 : comme avant.
for key,value in pairs({exitLateFull=0.2}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2g (course de test2f du 6 décembre à Spa) : tour complet des points de freinage appris en course compté en
-- distance parcourue sur la boucle (src/firstlap.lua) ; un recul de plus de sessionBack tour en une image le remet à zéro.
for key,value in pairs({sessionBack=0.001}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2g (course du pilote du 6 décembre à Spa ; décision du pilote du 6 décembre, questionnaire 5) : IA endommagée
-- au pas (sous slowCrawlRatio fois l'allure de sa classe ici, en tête de file) : en course, jugée lente même rythme
-- habituel inconnu, puis dépannée à son stand après slowTowTime s au pas, sauf si l'entrée des stands est à moins de
-- slowTowEntryTime s à son allure (src/engine.lua) ; false : comme avant.
for key,value in pairs({slowCrawlTow=true,slowCrawlRatio=0.35,slowTowTime=10,slowTowEntryTime=30}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2g (même course) : part de l'évitement d'un obstacle lue dans le repère de la piste (écarts à la trajectoire)
-- quand ceux des deux voitures sont mesurés, le plus grand des deux écarts retenu (src/director.lua) ; false : repère du
-- cap comme avant.
for key,value in pairs({avoidTrackLat=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2g (course du pilote du 6 décembre à Spa, test2e ; décision du pilote du 6 décembre, questionnaire 4) :
-- towReplaceBox : IA dépannée arrêtée à son emplacement, réveils sans effet : replacée une fois puis abandon, comme dans
-- la voie (towReplaceAfter, towReplaceRetire) ; towDiag : ligne de diagnostic d'une IA entrée d'elle-même dans la voie des
-- stands et restée aux stands towBackLog s (src/engine.lua, M.towBack) ; false : comme avant.
for key,value in pairs({towReplaceBox=true,towDiag=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.9.1 (plantages ODE signalés le 10 décembre) : garde-fous des déplacements de voitures (src/applier.lua) : aucune
-- autre voiture à moins de moveClear m du point de pose ; direction de la trajectoire mesurée entre deux points à
-- moveTangent m de part et d'autre (écart à plat d'au moins la moitié) ; recalage sur la grille refusé si sa direction
-- à plat fait moins de moveFlat (voiture presque à la verticale) ; refus écrits au plus toutes les moveRefuseLog s.
for key,value in pairs({moveClear=6,moveTangent=2,moveFlat=0.2,moveRefuseLog=10,placeVerify=2,
 -- 2.0.9.1 : levée de pied de la cession aussi en virage, attaquant à sa hauteur (src/director.lua) ; une ligne au plus
 -- toutes les yieldBesideLog s par voiture.
 yieldBesideLift=true,yieldBesideLog=15,
 -- 2.0.9.1 (bouchons de la journée circuit, décision du pilote du 11 décembre) : hors course, échec sans progrès, à la
 -- durée ou bloqué (côte à côte) : attente au plus passIgnoreMaxStall s (avant 180 s dès le deuxième échec) ; « cible plus
 -- rapide » garde la borne de la 1.54 (boucle de dépassements, LOCK du 9 novembre).
 passIgnoreMaxStall=60,
 -- 2.0.9.1 : liste des modèles de la session (motifs de classes) relue toutes les modelListPeriod s, au plus modelListMax.
 modelListPeriod=1,modelListMax=24,
 -- 2.0.9.1 (course du pilote du 11 décembre, sorties en série dans deux courbes rapides ; décisions du pilote du même
 -- jour) : zone dangereuse placée au début de la dérive (onset*) ; zone par classe en course multi-classe
 -- (hotspotClassCount voitures d'une même classe, plafond classDangerPct par niveau) ; dépassement rendu avant une courbe
 -- rapide (passCorner*, src/director.lua).
 onsetZones=true,onsetDeg=8,onsetKmh=60,onsetRecent=8,onsetMinBack=20,onsetMaxBack=400,
 -- 2.0.9.1 : IA libérée (fin d'un retrait) réveillée ; relancée après le départ jusqu'à unparkMovedKmh km/h, au plus
 -- unparkKickMax fois (src/applier.lua).
 unparkWake=true,unparkMovedKmh=10,unparkKickMax=10,
 -- 2.0.9.1 (stratégie : décisions du pilote du 14 décembre) : seuil d'usure relevé quand l'usure mesurée dépasse
 -- wearAdaptRef par tour (au plus wearAdaptMax fois le réglage) ; fin de course calculée sur les endWearMaxLaps derniers
 -- tours au plus, perte d'un arrêt de repli endPitLossFallback s tant qu'elle n'est pas apprise (src/strategy.lua).
 -- 2.0.9.1 (journal d'un joueur, 13 décembre : zigzags ; décisions du pilote du 14 décembre) : côté d'une manœuvre tenu
 -- sideHoldTime s (src/director.lua, M.heldSide) ; place latérale qui ne rouvre qu'après boundRiseHold s (M.boundHeld,
 -- mesure oubliée après boundStale s) ; dépassement rendu avant une courbe : encore passCornerAfter s après elle ; voiture
 -- du joueur en tête-à-queue : un obstacle à éviter (avoidSpinPlayer).
 -- 2.1.0 (cahier des charges du pilote du 14 décembre, axe 7 : coéquipiers) : écuries reconnues toutes les teamPeriod s
 -- (src/engine.lua, M.teamsUpdate) ; entre coéquipiers : aucune défense, agressivité de l'attaque × mateAggression.
 teams=true,teamPeriod=5,mateAggression=0.8,teamShare=0.6, -- teamShare : part des voitures qui doivent être en paires
 -- 2.1.0 (cahier des charges, axe 5 : stratégie) : aléas aux stands en course (pitVariance : écrou lent pitSlowShare des
 -- arrêts, pitSlowMin à pitSlowMax s ; incident rare pitRareShare, pitRareMin à pitRareMax s ; jamais appris dans la
 -- perte d'un arrêt) ; undercut d'une IA bloquée (stuckGap s derrière une voiture plus lente stuckLaps tours, arrêt
 -- prévu à stuckUndercutLaps tours au plus) ; freinage plus tôt pendant le tour de sortie (outLapBrake) ; arrêt de
 -- réparation d'une IA endommagée qui perd repairLoss s au tour repairLaps tours de suite.
 -- 2.1.0 (cahier des charges, axe 6 : météo) : course aux tours, weatherEndLaps derniers tours : jamais de passage aux
 -- pneus pluie (sauf pneus secs sous forte pluie, src/wx.lua critical) ; pneus sculptés (repérés par leur nom, src/snapshot.lua) traités comme
 -- des intermédiaires pour le rythme sous la pluie ; sonde de l'eau sous les roues des IA (journal, toutes les
 -- waterProbePeriod s sous la pluie).
 -- 2.1.0 (cahier des charges, axe 4 : sanction à la mesure du gain) : coupure des gaz d'une IA qui a coupé un virage :
 -- réglage × gain / sanCutRefGain s (jamais moins que le réglage, au plus sanCutMaxSeconds s).
 -- 2.1.0 (cahier des charges, axe 1 : coupure géométrique de l'aspiration) : bonus et poussée d'aspiration seulement dans
 -- un cône de sillage : towConeBase m de demi-largeur au contact, plus towConeSlope m par mètre d'écart (au plus K.towLat).
 -- 2.1.0 (cahier des charges, axe 2 : bulle de réinsertion) : point de repose refusé si la voiture posée (lancée à
 -- K.rejoinPlaceKmh) rattraperait en moins de placeAheadTTC s (comme en amont, K.redRescueGap) une voiture plus lente devant elle.
 placeAheadTTC=6,
 towCone=true,towConeBase=0.6,towConeSlope=0.02,
 sanCutScaled=true,sanCutRefGain=2,sanCutMaxSeconds=15, -- coupée en attendant la décision du pilote (SAN_CUT_THROTTLE_142 attend 5 s)
 weatherEndGate=true,weatherEndLaps=2,treadTyres=true,qualTyreRace=true,scAlwaysOut=true,waterProbe=true,waterProbePeriod=60,
 pitVariance=true,pitSlowShare=0.15,pitSlowMin=1.5,pitSlowMax=3,pitRareShare=0.02,pitRareMin=6,pitRareMax=10,
 -- Décision du pilote du 14 décembre : arrêt de réparation (src/damagepit.lua) livré éteint (repairStop=false), allumé
 -- après un essai en jeu (quatre réécritures, encore des cas d'appel à tort : voir le commentaire de src/damagepit.lua).
 stuckUndercut=true,stuckGap=0.8,stuckLaps=3,stuckUndercutLaps=4,outLapBrake=1.1,repairStop=false,repairLoss=2.5,repairLaps=2,
 -- Relecture du 14 décembre : undercut jamais jugé sous stuckMinKmh km/h, voiture de devant plus lente d'au moins
 -- stuckPaceMargin ; arrêt de réparation (src/damagepit.lua) : dégâts d'au moins repairLossBody km/h d'impact ou
 -- repairLossSuspension, tour comparé au dernier tour propre d'avant les dégâts ; fin de course calculée : usure prévue à
 -- l'arrivée au plus endWearFinishMax.
 stuckMinKmh=60,stuckPaceMargin=0.01,repairLossBody=75,repairLossSuspension=0.04,endWearFinishMax=0.8,
 -- Relecture du 14 décembre (tour 2) : ligne du seuil d'usure réécrite quand il bouge de wearAdaptLogStep ; arrêt de
 -- réparation : perte d'au moins repairLossShare du tour de référence (tours longs), référence prise à partir du tour
 -- repairRefMinLap (jamais le tour du départ arrêté), peloton d'au moins repairFieldMin voitures intactes dont le dernier
 -- tour date d'au plus repairFieldAge fois sa durée, et stable à repairFieldStable près d'un passage à l'autre ; première
 -- ligne du seuil d'usure à partir de wearAdaptLogMin au-dessus du réglage.
 wearAdaptLogStep=0.05,repairLossShare=0.025,repairRefMinLap=2,repairFieldMin=3,repairFieldAge=1.5,repairFieldStable=0.015,wearAdaptLogMin=0.01,wearAdaptLogLaps=3,pitExtraMin=0.5, -- pitExtraMin : temps ajouté minimal pour l'écrire
 sideHold=true,sideHoldTime=6,boundRiseHold=1.5,boundStale=0.5,passCornerAfter=1.5,avoidSpinPlayer=true,
 wearAdapt=true,wearAdaptRef=0.015,wearAdaptMax=2,wearAdaptCap=0.6,endWearCalc=true,endWearMaxLaps=30,endPitLossFallback=25,
 hotspotClassCount=2,classDangerPct={0.05,0.10,0.15},
 passCorner=true,passCornerKmh=180,passCornerTurnMin=0.35,passCornerTime=3,passCornerAheadMin=40,passCornerPeriod=0.25,passCornerLift=0.06,passCornerLog=10,
 -- Relecture du 14 décembre : « courbe rapide » = virage où l'allure apprise au braquage (la plus basse sur
 -- passCornerPaceSpan m, lue tous les passCornerPaceStep m) est d'au moins passCornerPaceKmh km/h (épingles et chicanes
 -- au bout d'une ligne droite : jamais) ; jugé une fois par virage ; allure inconnue : comme avant.
 passCornerPaceKmh=150,passCornerPaceSpan=50,passCornerPaceStep=25,
 -- Tour 3 : et au moins passCornerPaceShare de l'allure apprise la plus haute des passCornerApproach m d'avant le
 -- braquage (un virage pris après un gros freinage n'est pas une courbe rapide).
 passCornerPaceShare=0.7,passCornerBrakeBack=80,passCornerApproach=200,
 -- Tour 4 : sonde du virage portée à vitesse x passCornerTime + passCornerLook m (à 290 km/h, les 200 m de la sonde des
 -- duels ne montraient la courbe que 0,5 à 1 s avant le braquage).
 -- Tour 5 : passCornerStartRad : cap tourné qui marque le braquage (src/snapshot.lua, M.turnInfo). Tour 6 : la voiture
 -- tourne déjà à partir de passCornerTurning rad de cap d'un segment de la sonde au suivant (rayon sous 830 m) ; un même
 -- virage : point de braquage à passCornerSame m près.
 -- Tour 7 : courbe douce de l'autre côté (moins de passCornerTurningOpp rad par segment, rayon de plus de 415 m) : jugée
 -- comme une ligne droite ; un seul virage : point des 0,2 rad à moins de passCornerOneSpan m de son braquage.
 passCornerLook=200,passCornerStartRad=0.05,passCornerTurning=0.03,passCornerSame=50,passCornerTurningOpp=0.06,passCornerOneSpan=190,passCornerAfterNext=0.4}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2g (oliver65 sur Overtake, 6 décembre : fenêtre ni dans la barre des apps ni avec Échap, seulement à l'écran
-- de setup ; décision du pilote du 6 décembre) : dans le menu, la fenêtre de la barre des apps en jeu montre la vue
-- complète quand la fenêtre principale n'y a pas été dessinée depuis gameMenuFrames images (AdvancedIA.lua).
for key,value in pairs({gameMenuFrames=10}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2h4 (course du pilote du 6 décembre, journal et replay AC_061226-171138 : IA accidentée après l'arrivée du
-- leader, ramenée deux fois à son stand par CSP, « ai_race.retirement: retired car 1 will rejoin », puis 4 min à 30 km/h
-- en piste) : après la fin de la session, une IA posée à son stand par le jeu (déplacement d'un coup, puis à son
-- emplacement dans les finishParkWindow s), arrivée ou non, y reste garée jusqu'à la fin de la session (src/cooldown.lua).
for key,value in pairs({finishParkWindow=5}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2h5 (course du pilote du 6 décembre, premier tour, journal AdvancedIA.log : « voiture lente devant: … va doubler
-- … (7 m, +51 km/h, ecart lateral 0.2 m) » puis contact 0,7 s plus tard, sept fois dans les journaux du jour ; décision du
-- pilote) : la règle « voiture lente devant » ne décide plus rien contre une IA qu'elle rejoindrait en moins de
-- raceSlowMinTtc s (le choc se joue au freinage, pas en dépassement ; src/director.lua).
for key,value in pairs({raceSlowMinTtc=1}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2h5 (journal d'un joueur du 6 décembre, course multi-classe ; décision du pilote) : contre une voiture d'une
-- classe plus lente, déboîtement sans attente dans le sillage ni fronde (src/director.lua).
for key,value in pairs({classPullOut=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2h7 (course du pilote du 6 décembre au soir, replay : défenses anticipées lancées au point d'inflexion d'un
-- enchaînement, voiture droite une seule image, puis tenues dans le virage rapide suivant : 4 à 6 m d'écart à 180-215 km/h
-- vers le mur) : défense lancée seulement après defenseStraightMin s de ligne droite (rectitude d'au moins passCornerC
-- sans interruption) ; défense rendue dès que la rectitude passe sous defenseEndCorner (vrai virage ; un changement de
-- file en ligne droite reste au-dessus de 0,45 dans le replay).
for key,value in pairs({defenseStraightMin=0.3,defenseEndCorner=0.3}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8 (relecture de la test2h8) : crédit de ligne droite d'un pas du directeur borné à defenseStraightStep s (le pas
-- reçu cumule le retard des voitures isolées et une image longue jusqu'à K.dtMax) : jamais 0,3 s d'un ou deux
-- échantillons droits au point d'inflexion.
for key,value in pairs({defenseStraightStep=0.1}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2h11 (course de Monaco du 7 décembre, premier tour : attaquant dans l'axe de sa cible, prudence abaissée par
-- l'attaque poussée au freinage, choc par l'arrière) : en zone de freinage, l'attaque poussée n'abaisse la prudence que
-- hors de la file de la cible (src/director.lua).
for key,value in pairs({pushBrakeFile=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2h12 (moteurs d'IA cassés sans choc ; décision du pilote du 7 décembre : diagnostic d'abord) : une ligne
-- « moteur IA » par baisse d'au moins engineDiagStep de la vie du moteur (1000 : neuf), au plus une toutes les
-- engineDiagGap s par voiture (la casse toujours), plus haut régime des engineDiagWindow dernières secondes
-- (src/damagepit.lua).
for key,value in pairs({engineDiagStep=50,engineDiagGap=2,engineDiagWindow=3}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8 (course du pilote du 7 décembre, test2h12 : IA intactes restées à leur emplacement après la reprise du drapeau
-- rouge ; décision du pilote du 7 décembre, « Réveil puis pose en piste ») : secours de la sortie des stands en course
-- (src/incidents.lua, M.rescue) : réveil après redRescueWake s immobile, pose en piste redRescuePlace s plus tard,
-- redRescueAhead m après la sortie des stands, écart de redRescueGap s avec les voitures qui arrivent, élan de
-- redRescueKmh km/h ; abandon si aucune pose en redRescueMax s ; redRescue=false : comme avant (aucun secours).
-- 2.0.8-test2h15 (décision du pilote du 7 décembre, questionnaire « 2 s, premier tour compris » : « elle doit revenir en
-- piste dès qu'elle voit un trou, sans attendre que toutes les voitures soient passées ») : rejoinRaceTime 4 -> 2 s (plus
-- bas) ; rejoinLap1Timed : départ, premier tour et relance jugés comme le reste de la course (créneau en temps) au
-- lieu de K.rejoinLap1Gap m ; voiture à sa hauteur et voiture toute proche : inchangé.
M.K.rejoinRaceTime=2
-- 2.0.8-test2h17 : diagnostic des demandes de redémarrage (journal seulement), seconde ligne rejoinDiagAfter s après.
M.K.rejoinDiag=true; M.K.rejoinDiagAfter=4
-- 2.0.8-test2h23 (demande du pilote du 7 décembre : journal enrichi pour affiner sur tous les circuits) : bilan chiffré de
-- chaque course (src/racestats.lua), journal et fichier logs/statsFile.csv seulement, aucun comportement modifié.
-- statZones parts égales du tour ; passage sur les voitures toutes les statPeriod s ; dépassements ignorés statSettle s
-- après une entrée en piste ou un saut de plus de statJump tour ; contacts du départ et du premier tour : statLap1 s ;
-- bouchon : une des deux voitures sous statJamKmh km/h ; contact fort : plus de statHardKmh km/h d'écart ; voiture lente :
-- sous statSlowKmh km/h et statSlowShare de la vitesse de celle qui passe ; écart à l'arrivée au freinage : pédale au-delà
-- de statBrakePedal à plus de statBrakeKmh km/h, voiture de devant à statGapMax m au plus ; bilan statFinishWait s après
-- la première IA arrivée ; statsMaxBytes : taille au-delà de laquelle le fichier de bilan est recommencé.
for key,value in pairs({raceStats=true,statZones=12,statPeriod=0.2,statSettle=5,statJump=0.05,statLap1=90,statJamKmh=40,statHardKmh=30,statSlowKmh=150,statSlowShare=0.5,
 statBrakePedal=0.5,statBrakeKmh=150,statGapMax=80,statFinishWait=45,statsFile='AdvancedIA-courses',statsMaxBytes=2000000}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8-test2h18 (course du pilote du 7 décembre, test2h17, diagnostic : les IA intactes arrêtées hors piste sont tenues
-- frein serré par l'IA d'AC elle-même, rien de l'app ne les retient, le réveil n'y change rien ; décision du pilote du
-- 7 décembre, questionnaire « La reposer au bord de la piste ») : rejoinPlace : après rejoinPlaceTries essai(s) raté(s)
-- et rejoinPlaceWait s, reposée en piste rejoinPlaceAhead m plus loin, élan de rejoinPlaceKmh km/h, hors de la vue du
-- joueur, à un point libre ; au plus rejoinPlaceMax s de recherche (sinon : essais et dépannage comme avant).
-- 2.0.8-test2h19 (relecture adversariale du 7 décembre, constats 1 à 3) : pose à 60 m (avant : 30 m, sous le seuil de saut
-- K.teleport de l'instantané : aucun élan donné, voiture arrêtée sur la trajectoire) ; élan 80 km/h (avant : 120) ;
-- placeMoved : déplacement (m) au-delà duquel une pose est tenue pour faite, même sans saut vu.
for key,value in pairs({rejoinPlace=true,rejoinPlaceTries=1,rejoinPlaceWait=4,rejoinPlaceAhead=60,rejoinPlaceKmh=80,rejoinPlaceMax=20,placeMoved=5,rejoinPlaceLat=5,
 -- 2.0.8-test2h22 (audit des 17 courses du 7 décembre ; décisions du pilote du même jour, questionnaire) :
 -- trackClear : IA intacte arrêtée SUR la trajectoire (moins de rejoinPlaceLat m), hors départ et premier tour : un seul
 -- essai ; trafic continu : verdict trackClearWait s après le délai d'arrêt (avant : rejoinRaceWait, 15 s) ; essai sans
 -- effet : repose possible trackClearPlace s après l'essai, verdict trackClearVerdict s après (puis dépannage) ;
 -- placeNoDamage : jamais de repose d'une IA assez abîmée pour être rappelée aux stands (slowPitSuspension/Body) ;
 -- diveInFile : attaque au freinage moins prudente seulement une fois sortie de la file de sa cible.
 -- 2.0.8-test2h25 (bilan de course du 7 décembre : 17 contacts sur 23 au départ et au premier tour, à la première chicane ;
 -- décision du pilote, « Oui, au départ arrêté aussi ») : startT1Care : premier virage attentif imposé (comme au départ
 -- lancé depuis la 2.0.6) aussi après un départ arrêté, réglage « premier tour attentif » décoché.
 startT1Care=true,
 -- 2.0.8.1 (course du pilote du 8 décembre à Silverstone, carambolage au premier virage à chaque départ : le premier
 -- virage attentif imposé s'arrêtait au premier frein relâché, dans l'accordéon de la ligne droite du départ) :
 -- startT1Pass : point de freinage passé (src/firstlap.lua, gate) ; startT1After : virage pris sans freiner, fin
 -- startT1After m après la zone.
 startT1Pass=30,startT1After=100,
 -- 2.0.8.1 b (course du pilote du 8 décembre à Silverstone, 33 IA ; décision du pilote du même jour, A, B et C) :
 -- avoidKeepLevelKmh : évitement d'un obstacle qui roule encore, par une IA qui freine déjà à au moins cette vitesse :
 -- niveau gardé (src/director.lua) ; rejoinThreat* : voiture hors piste qui revient lentement en coupant la file
 -- (rapport de vitesses, écart de vitesse en km/h, écart latéral en m, vitesse latérale vers la file en m/s) ;
 -- radarAhead* : voiture devant qui freine fort (pédale) alors que l'IA, lancée, est encore à radarAheadEarly m au moins
 -- de son prochain point de freinage connu : radar dès radarAheadTTC s du contact, frein jusqu'à radarAheadBrakeMax.
 avoidKeepLevelKmh=100,rejoinThreat=true,rejoinThreatRatio=0.6,rejoinThreatSa=60,rejoinThreatLat=15,rejoinThreatRate=1.5,rejoinThreatMinKmh=20,rejoinThreatTime=3,rejoinThreatHold=1,rejoinRateAge=0.3,
 radarAheadBrake=0.5,radarAheadKmh=150,radarAheadEarly=60,radarAheadTTC=2,radarAheadBrakeMax=0.7,radarAheadLead=40,radarAheadWindow=150,
 -- 2.0.8.1 c (Monza, 8 décembre) : premier tour, point de freinage jamais appris derrière une voiture plus lente
 -- (src/firstlap.lua, M.freePoint).
 firstLapPointSa=10,firstLapPointLat=6,firstLapPointTTC=5,
 -- 2.0.8-test2h26 (bilans de course du 7 décembre : 12 tentatives sur 62 finies « priorite au virage (nez derriere) », la
 -- moitié avec l'attaquant déjà à hauteur ; relecture adversariale, constats B4 et A2 ; décisions du pilote du même jour) :
 -- cornerAtTurnIn : pour une IA engagée dans un dépassement (OVT_IN, OVT_HOLD), la priorité au virage est jugée au
 -- braquage, plus au début du freinage ; alongsideLateral : dans le dépassement, « côte à côte » seulement si l'attaquant
 -- chevauche sa cible en longueur ou en est décalé d'au moins la demi-somme des largeurs.
 cornerAtTurnIn=true,alongsideLateral=true,
 -- passIgnoreRace : attente après une tentative ratée, en course (décision du pilote du 7 décembre : 20 s, 45 s au plus ;
 -- hors course : K.passIgnore, 45 s, comme avant).
 passIgnoreRace=20,
 -- 2.0.8-test2h27 (course du pilote du 7 décembre, 19:16, bilan : 7 tentatives finies « contact, reprise au calme » sans
 -- aucun contact, attaquant à hauteur au gros freinage (perte de 25 km/h en 0,3 s = freinage normal d'une monoplace) ; 4
 -- de ces IA, ralenties 4 s par la reprise au calme, percutées par l'arrière 2 à 3 s plus tard ; relecture, constat B5) :
 -- calmNotBraking : la chute de vitesse ne vaut contact que sans freinage du pilote, ou si AC signale la collision.
 -- placeDamageShare : part des seuils de rappel aux stands au-delà de laquelle une IA n'est pas reposée en piste (deux
 -- IA à 0,19 de suspension, sous le seuil de 0,2, reposées puis au pas).
 calmNotBraking=true,placeDamageShare=0.5,
 trackClear=true,trackClearWait=3,trackClearPlace=3,trackClearVerdict=4,placeNoDamage=true,diveInFile=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
for key,value in pairs({rejoinLap1Timed=true,rejoinNearOffStill=true,rejoinDismissed=true,redRescue=true,redRescueWake=10,redRescuePlace=20,redRescueAhead=100,redRescueGap=6,redRescueKmh=80,redRescueMax=120}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8.1 (demande du pilote du 9 décembre, anti-glissade des IA, src/slide.lua ; case useSlideAssist) : dérive d'au moins
-- slideOnDeg ° qui grandit d'au moins slideRate °/s (lissée sur slideRateTau s), au-dessus de slideMinKmh et sous
-- slideSpinDeg (déjà en tête-à-queue) : adhérence × slideGrip, tenue slideHold s, rendue en slideFade s ; produit total
-- borné à slideTotalMax fois l'adhérence de base d'AC ; une ligne de journal slideReport s après le début.
for key,value in pairs({slideOnDeg=8,slideRate=40,slideRateTau=0.03,slideMinKmh=60,slideSpinDeg=60,slideGrip=1.2,slideHold=0.6,slideFade=0.6,slideTotalMax=1.5,slideReport=0.5,slideHitTime=2.5,slideBackTime=2.5,slideBackFade=0.8,slideBackGrip=1.3,slideHitDeg=6,slideHitRate=30,slideHitGrip=1.4,slideKeepKmh=25}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8.1 (audit de la course de Spa app coupée du 9 décembre ; décisions du pilote du même jour) : slowRejoinHold : IA hors
-- piste qui revient lentement (slowRejoinMinKmh à slowRejoinKmh km/h) pendant un vrai incident, trafic
-- qui arrive : tenue au pas, à slowRejoinCrawlKmh km/h, jamais arrêtée (src/incidents.lua, src/applier.lua) ; acBackTrack : IA renvoyée à son stand par AC (déplacée dans la voie au plus
-- acBackWindow s avant son arrivée à l'emplacement) suivie comme après un dépannage (src/pits.lua, src/engine.lua).
for key,value in pairs({cautionKey='AdvancedIA.caution',cautionPeriod=0.25}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Horloges du lever avant (src/director.lua M.coldInsideCap), recalées avec l'horloge du moteur.
for _,key in ipairs({'coldInsideAt','coldInsideSince'}) do table.insert(M.optionalTimerFields,key) end
for key,value in pairs({coldInside=true,coldInsideTime=4,coldInsideAheadMin=60,coldInsideTurnMin=0.35,coldInsideShare=0.25,coldInsideRelease=0.15,coldInsideLat=14,coldInsideSlowKmh=130,coldInsideRadius=200,exitGain=1.5,exitBend=0.85,exitTau=0.2,exitClear=15,coldInsideKmh=180,coldInsideFromKmh=150,coldInsideDecel=25,coldInsideMax=8,coldInsidePeriod=0.25}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.0.8.1 : pneus froids au premier tour (src/applier.lua M.coldHint, src/director.lua M.coldInsideCap).
for key,value in pairs({coldHint=true,coldHintFactor=0.85}) do assert(M.K[key]==nil,key); M.K[key]=value end
for key,value in pairs({dangerKeptStraightOnly=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
for key,value in pairs({slowRejoinHold=true,slowRejoinMinKmh=8,slowRejoinKmh=45,slowRejoinCrawlKmh=15,acBackTrack=true,acBackWindow=2}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.1.0 (décisions du pilote du 9 décembre) : réglages de base pilote par pilote (src/drivers.lua) : nom de pilote au
-- plus driverNameMax octets, au plus driverMax pilotes gardés.
for key,value in pairs({driverNameMax=64,driverMax=400}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.1.0 (demande du pilote du 15 décembre : « régler individuellement le bonus de grip pour chaque IA ») : grip d'une IA
-- réglée à la main, en % de l'adhérence normale des IA d'AC (100 % = K.gripBase, inchangé) ; driverGripMin à driverGripMax.
-- K.ersCheck : délai avant de comparer le mode MGU-K relu au mode écrit (Overtake Mode des IA, src/applier.lua).
for key,value in pairs({ersCheck=1.5,
 -- 2.1.0 (règles F1 2026, décision du pilote du 15 décembre) : bouton Boost des IA (src/director.lua). Batterie au moins
 -- boostCharge pour partir, coupé sous boostStop ; boostTime s au plus, boostGap s entre deux ; défense : voiture de
 -- derrière à moins de boostDefGap s qui se rapproche (rattrapage en moins de boostDefTtc s) ; pied au plancher (boostGas).
 boostCharge=0.35,boostSeenGap=0.5,boostPass=2,
 -- 2.1.0 (Melbourne, 16 déc., décisions du pilote) : Boost coupé seulement au vrai lever de pied (gaz sous boostLift) ;
 -- mode MGU-K refusé par la voiture (relu différent ersRefuse s après le début de la réécriture) : plus jamais écrit.
 boostLift=0.5,ersRefuse=2,
 -- 2.1.0 (Silverstone, 16 déc., décision du pilote « vraie ligne droite ») : Boost lancé après boostHold s pied au
 -- plancher, volant droit, jamais à moins de boostBrakeLead s du prochain point de freinage appris (quand il est connu).
 boostHold=0.5,boostBrakeLead=3,
 -- 2.1.0 (règles F1 2026, décision du pilote du 16 déc. : « IA seulement ») : mode ligne droite simulé sur les voitures
 -- sans aéro active (DRS classique par zones) : densité de l'air aeroDensity en ligne droite après aeroHold s pied au
 -- plancher, rendue au lever (gaz sous aeroLift), au freinage ou en virage.
 aeroDensity=0.85,aeroHold=0.5,aeroLift=0.8,
 -- 2.1.0 (Melbourne, 16 déc., décision du pilote : diagnostic seulement) : secousse verticale d'une IA (m/s², calculée sur
 -- sa hauteur) au-delà de bumpAy au-dessus de bumpKmh : une ligne au journal, au plus une toutes les bumpGap s par IA.
 bumpAy=30,bumpKmh=60,bumpGap=5,
 -- 2.1.0 (Imola, 16 déc., décision du pilote) : lever avant du premier tour jamais posé avant une chicane (cap revenu d'au
 -- moins coldChicaneBack rad en sens inverse dans les coldChicaneGap m après le braquage).
 coldChicaneGap=150,coldChicaneBack=0.35,boostStop=0.2,boostTime=4,boostGap=12,boostDefGap=0.6,boostDefTtc=6,boostGas=0.95}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.1.0 (décision du pilote du 16 décembre, replays d'Imola, de Melbourne et de Laguna Seca) : retour à la ligne avant
-- le freinage (src/director.lua M.lineReturn) : IA à lineOffMin m au moins de sa trajectoire, au-dessus de lineKmh km/h,
-- entre lineLeadMin et lineLead s de son point de freinage, ramenée à lineRate m/s ; personne à moins de lineSideGap m
-- devant ou derrière ; vraie attaque (arrivée à lineAttackGap m de la voiture de devant avant le freinage) : rien ;
-- au plus lineMax s, un épisode toutes les lineCool s.
-- 2.1.0 (règles F1 2026, décision du pilote du 16 déc. après Barcelone, Monza, Silverstone et Laguna Seca : tentatives
-- de l'app réussies 4 % du temps contre 17 % la veille ; mode MGU-K refusé par la voiture, mode ligne droite et Boost
-- aussi pour la voiture attaquée) : Overtake Mode par la densité de l'air (overtakeAirDensity, sous celle du mode ligne
-- droite) quand le mode MGU-K n'est pas utilisable ; voiture attaquée sans mode ligne droite ni Boost de défense tant
-- qu'une voiture à moins de l'écart de détection derrière a son DRS ouvert ou disponible (journal : aeroHeldLog s entre
-- deux lignes par IA).
for key,value in pairs({overtakeAirDensity=0.80,aeroHeldLog=20}) do assert(M.K[key]==nil,key); M.K[key]=value end
for key,value in pairs({lineReturn=true,lineOffMin=3,lineKmh=150,lineLead=3,lineLeadMin=1,lineRate=2.5,lineSideGap=10,lineAttackGap=6,lineMax=5,lineCool=4,lineLatPeriod=0.25,lineCheck=1,lineGainMin=1,lineDeadBin=25,offsetWhyMin=0.05,offsetWhyKeep=3}) do assert(M.K[key]==nil,key); M.K[key]=value end
for key,value in pairs({driverGripMin=80,driverGripMax=120}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.1.0 (pilote, 15 décembre : « bien étoffer les logs ») : bilan par pilote à l'arrivée ; allure seule mesurée par
-- tronçons de statPaceBin m (au plus statPaceBins), IA sans voiture à moins de statFreeGap m devant, après statLap1 s ;
-- tronçon « virage » : vitesse moyenne du peloton sous statCornerShare de celle du tronçon le plus rapide ; au moins
-- statPaceCars IA et statPaceMin passages par tronçon.
for key,value in pairs({statPaceBin=50,statPaceBins=600,statFreeGap=80,statCornerShare=0.75,statPaceCars=5,statPaceMin=3}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.1.0 (essais du pilote du 10 décembre : niveau 110 %, bonus de grip et départ réglé au plus agressif sans effet au premier
-- tour ; décisions du pilote, questionnaire du même jour) : les freins du premier tour suivent l'agressivité du départ.
--  startBoldFrom : agressivité du départ (startAggrMult) à partir de laquelle le premier tour s'enhardit ; de là à 1
--   (le plus agressif), audace de 0 à 1 ; en dessous (défaut 0,8 compris), comportement d'avant inchangé.
--  coldHintBold : indice de pneus froids au plus audacieux (K.coldHintFactor au plus prudent) ; coupé avec « Premier tour
--   attentif ».
--  coldInsideBoldKmh : vitesse de la levée à l'intérieur d'une courbe rapide au tour 1, au plus audacieux (aucune levée à 1).
--  firstLapBrakeCautionBold, firstLapFollowCautionBold : prudence d'anticipation des freinages et de suivi du premier tour
--   attentif au plus audacieux (K.firstLapBrakeCaution, K.firstLapFollowCaution au plus prudent).
--  settingsLogMax : réglages modifiés écrits ligne par ligne au plus ; au-delà (préréglage chargé), relevé complet ;
--   settingsLogChunk : longueur des lignes du relevé complet des réglages.
for key,value in pairs({startBoldFrom=0.8,coldHintBold=0.95,coldInsideBoldKmh=240,firstLapBrakeCautionBold=1.05,firstLapFollowCautionBold=1.1,settingsLogMax=40,settingsLogChunk=220}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Audace du premier tour, de 0 (défaut et plus prudent) à 1 (agressivité du départ au maximum).
-- 2.1.0 (demande et décisions du pilote du 10 décembre, audit du départ) : départ agressif (M.startRush, 0 ou 1). Agit
-- sur les pneus froids (vers 1,00), les prudences du premier virage imposé (vers ×1,00), la prudence de suivi du tour 1
-- après ce virage (réduite de rushFollowCut), l'aspiration et l'agressivité du tour 1 (borne relevée à rushAggrMax), la
-- fenêtre sans dépassement (raccourcie de rushWindowCut, jamais avant le premier freinage) et les réactions au feu (au
-- plus rushReactMax s, aucun envol manqué). Protections inchangées.
-- 2.1.0 (demande du pilote du 10 décembre) : agressivité au-delà de 100 % (jusqu'à 105 %, soit 1,00 natif, le maximum
-- d'AC) : aggrCeil, plafond absolu ; à 100 % et en dessous, plafond maxAggression (0,95) inchangé.
-- 2.1.0 (demande du pilote du 10 décembre : toutes les IA patinent pareil au départ) : départ arrêté, doux ou agressif :
-- adresse de chaque IA tirée par départ (graine, src/antics.lua), qui règle l'adhérence de départ (src/director.lua) ;
-- patinage mesuré pour le journal (écart pneu/piste speedDifference, divisé par la vitesse, au moins launchSlipSpeedMin
-- m/s), jusqu'à launchEndKmh km/h ou launchMax s après la réaction. Agressif : adresse u^(1/(1+launchRushSkill))
-- (médiane 0,71) ; doux : u^(1+softSkillPow). 2.1.0r : le dosage de l'accélérateur, essayé, a été retiré (il ralentissait).
for key,value in pairs({launchEndKmh=100,launchMax=6,launchRushSkill=1,launchSalt=4,launchSlipSpeedMin=4}) do assert(M.K[key]==nil,key); M.K[key]=value end
for key,value in pairs({aggrCeil=1,rushFollowCut=0.5,rushWindowCut=0.5,rushReactMax=0.15,rushAggrMax=1}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.1.0 (décision du pilote du 10 décembre après son essai : « Départ des IA » doux / normal / agressif ; « Agressivité
-- au départ » revenu à ×1,00 au plus) : 1 en « agressif », 0 sinon.
function M.startRush(run)
 return run and run.section_start~=false and run.startStyle=='aggressive' and 1 or 0
end
-- 2.1.0v (décision du pilote du 10 décembre : Normal « à mi-chemin vers Agressif ») : 1 en « normal », 0 sinon (section
-- Départ décochée : 0, comme toutes les sections coupées ; décision du pilote du 10 décembre).
function M.startNormal(run)
 return run and run.section_start~=false and (run.startStyle or 'normal')=='normal' and 1 or 0
end
-- Départ doux : 1 en « doux », 0 sinon (src/antics.lua).
function M.startSoft(run)
 return run and run.section_start~=false and run.startStyle=='soft' and 1 or 0
end
-- Départ agressif ou doux : adhérence de départ (voir plus bas) jusqu'à launchEndKmh km/h, au premier freinage ou au
-- plus launchGripMax s, rendue en launchGripFade s. Départ doux :
-- réaction la plus lente plus longue de softReactAdd s, envols manqués ×(1+softPoorGain), adresse u^(1+softSkillPow).
-- 2.1.0r (essai du pilote du 10 décembre, départ agressif sans effet : adhérence rendue dès le feu vert, frein tenu sur la
-- grille pris pour un freinage ; dosage de l'accélérateur qui ralentit sans réduire le patinage, 100 km/h en 3,5 à 5,3 s
-- contre 3,2 à 3,6 s) : plus aucun plafond d'accélérateur du dosage (patinage seulement mesuré, pour le journal) ;
-- l'adresse de chaque IA règle son adhérence de départ : agressif, +launchGripPct × (launchGripMinShare à 1) ; doux,
-- −softGripCut × (1 − adresse) ; freinage compté seulement au-dessus de launchBrakeKmh km/h.
-- 2.1.0s (demande du pilote du 10 décembre, trois modes de départ) : déboîtement au départ (src/director.lua
-- startDodge) : une IA qui rattrape la voiture de devant de sa file (écart sdGapMin à sdGap m, rapprochement d'au moins
-- sdSa km/h, au moins sdKmh km/h, sdArm s de suite) se décale du côté le plus large et libre, à côté d'elle (largeurs
-- des deux voitures / 2 + sdClear m), jusqu'au bord utilisable (largeur réelle ici et plus loin, moins une demi-voiture
-- et sdEdge m) ; trajet vérifié sur les voisines de sdBack m (+ sdBackTime s de rapprochement) derrière à sdAhead m
-- devant, marge sdMargin m ; abandon si le trajet se ferme ; fin une fois passée, au premier freinage lancé, ou à sdMax s ;
-- aucun nouveau déboîtement à moins de sdBrakeLead s du premier point de freinage ; au plus sdEpisodes par IA et par
-- départ ; sdLogMax lignes au journal par départ.
-- 2.1.0s (demande du pilote du 10 décembre : « pour les dépassements, jusqu'aux bords du circuit, pas sur le vibreur ») :
-- passToEdge : dans un dépassement, borne = place réelle du côté (ici et plus loin, côté annoncé compté au plus
-- reachSideMax m) moins une demi-voiture et passEdge m (avant : 0,8 de la demi-largeur, 4 m, décalage maximal) ;
-- amplitude au moins à côté de la voiture visée (largeurs / 2 + passClear m). Même marge au bord pour le déboîtement.
-- 2.1.0s (demande du pilote du 10 décembre : « au départ jusqu'au premier virage, pleine balle à 100 % ; ils ne relâchent
-- que s'ils ne peuvent pas se décaler, pas doubler, ou s'ils risquent un accident ») : départ agressif, du feu vert
-- jusqu'à rushBrakeLead s du premier point de freinage (ou la porte du premier virage imposé, ou sdMax s) : prudence au
-- plus rushCaution (sauf radar : freinage en cours ou contact à moins de flGuardTTC s), agressivité au plafond du tour 1.
-- 2.1.0s (décisions du pilote du 10 décembre : « en course, ne jamais lâcher l'accélérateur à cause d'un adversaire ;
-- se déboîter rapidement ») : raceNoLift : en course (tous modes de départ), hors drapeau jaune, neutralisation et drapeau
-- rouge, la prudence de suivi ne joue que si aucun côté n'est libre (voisine à côté, ou moins d'une voiture et passClear m
-- de place jusqu'au bord) ; bloquée, le radar lève le pied à raceWarnTTC s du contact (au lieu de radarWarnTTC),
-- freinage d'urgence inchangé ; air sale gardé.
for key,value in pairs({raceNoLift=true,raceWarnTTC=1.5}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.1.0v (décisions du pilote du 10 décembre) : Normal : radar sans lever de pied côté libre (comme Agressif), rien
-- d'autre ; Doux, du feu vert au premier freinage : prudence ×(1+softCautionAdd), radar qui réagit plus tôt (temps au
-- contact divisé par 1+softRadarLead), aucun déboîtement.
-- 2.1.0w (demande du pilote du 10 décembre : « les trois un peu plus agressifs ») : Doux : prudence ×1,25 → ×1,15, radar
-- 1,5 → 1,3 fois plus tôt, adhérence -8 → -5 % au plus, réaction la plus lente +0,15 → +0,10 s, envols manqués ×1,5 → ×1,3 ;
-- Normal (même fenêtre) : agressivité ×(1+normalAggrAdd), prudence ×(1-normalCautionCut) ; Agressif : adhérence
-- +20 → +25 % au plus, peloton au niveau du meilleur ×(1+rushLevelAdd).
for key,value in pairs({normalAggrAdd=0.15,normalCautionCut=0.1,rushLevelAdd=0.02}) do assert(M.K[key]==nil,key); M.K[key]=value end
for key,value in pairs({softCautionAdd=0.15,softRadarLead=0.3}) do assert(M.K[key]==nil,key); M.K[key]=value end
for key,value in pairs({rushCaution=0.5,rushBrakeLead=1.5}) do assert(M.K[key]==nil,key); M.K[key]=value end
for key,value in pairs({passToEdge=true,passEdge=1,passClear=0.8}) do assert(M.K[key]==nil,key); M.K[key]=value end
for key,value in pairs({sdGap=22,sdGapMin=2,sdHeldSa=6,sdNear=10,sdNearSa=15,sdHeldKmh=60,sdHeldGas=0.6,sdHeldTime=0.3,sdHeldLead=3,sdThree=0.6,sdHold=0.25,sdPatience=0.8,sdStay=3,sdLook=18,sdSeen=16,sdSpare=0.4,sdSa=12,sdKmh=20,sdArm=0.2,sdClear=0.8,sdEdge=1,sdAhead=40,sdBack=6,sdBackTime=1,sdMargin=0.4,sdMax=25,sdBrakeLead=3,sdEpisodes=6,sdRunMax=60,sdRunStep=10,sdLogMax=40}) do assert(M.K[key]==nil,key); M.K[key]=value end
for key,value in pairs({launchGripMinShare=0.4,softGripCut=0.05,launchBrakeKmh=40}) do assert(M.K[key]==nil,key); M.K[key]=value end
for key,value in pairs({launchGripPct=0.25,launchGripMax=8,launchGripFade=1.5,softReactAdd=0.1,softPoorGain=0.3,softSkillPow=1}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.1.0 (qualifications à Spa du 17 décembre, décision du pilote du même jour) : tour de rentrée des essais et qualifications
-- abaissé comme le tour de sortie (qualiInLapCut) ; voiture qui cède à une voiture lancée, écartée, en ligne droite hors
-- freinage, voiture lancée à moins de K.blueHoldGap m : qualiHoldLift de niveau en moins.
-- pqPassLineGap : hors course, attaquant sur sa ligne tant que la voiture qui lui cède est à plus de ce nombre de mètres.
for key,value in pairs({qualiInLapCut=true,qualiHoldLift=0.15,pqPassLineGap=40}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.2.0 (journée circuit de MaxFrames du 20 décembre 2026) : IA saine qui roule lentement, dépassée normalement par une
-- voiture qui la rattrape (src/director.lua, slowMover).
for key,value in pairs({slowMoverPass=true}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- 2.2.0 (cas Tastakrad, Daytona du 19 déc. 2026) : classBigGapPct, écart d'allure entre classes (en % de la plus lente)
-- à partir duquel la classe rapide passe sans retenue (Hypercar contre GT3 : 13 % dans le journal) ; classLapRefs,
-- voitures à allure apprise et meilleur tour nécessaires pour classer d'après le meilleur tour (hors course) ;
-- classLapMinSpeed/classLapMaxSpeed, vitesse au tour plausible (m/s) ; classBigRetry, pause (s) après un renoncement de
-- la classe nettement plus rapide, au lieu de la suspension (décision du pilote du 21 déc.).
-- sideDefault*, sideWide* : alerte sur les bords de la ligne des IA du circuit (1,5 m de chaque côté presque partout,
-- valeur d'un fichier sans bords ; ou bords très éloignés, médiane de bord à bord au-delà de sideWideTotal m).
for key,value in pairs({classBigGapPct=10,classBigRetry=5,classLapRefs=2,classLapMinSpeed=15,classLapMaxSpeed=110,
 sideDefaultWidth=1.5,sideDefaultTol=0.05,sideDefaultShare=0.9,sideWideTotal=30}) do assert(M.K[key]==nil,key); M.K[key]=value end
-- Section Départ décochée (startAggrMult forcé à 1 = neutre) : aucune audace, premier tour comme en 2.0.8.1.
function M.startBoldness(run)
 local v=run and run.section_start~=false and tonumber(run.startAggrMult)
 if not v or v<=M.K.startBoldFrom then return 0 end
 return math.min(1,(v-M.K.startBoldFrom)/math.max(1e-6,1-M.K.startBoldFrom))
end
-- 2.1.0 (décision du pilote du 10 décembre : le préréglage de session réappliqué à chaque session effaçait ses réglages,
-- « Options globales » comprise) : retouches du pilote, par profil, gardées par-dessus le préréglage de session.
-- g.retouched : « C=cle1,cle2;P=cle3 » (clés du schéma ou section_<groupe>), au plus K.retouchedBytes octets ; effacées
-- quand le pilote charge un préréglage ou remet une section par défaut.
M.K.retouchedBytes=8000 -- 2.0.9 (relecture) : 2000 pouvait manquer avec plusieurs profils très retouchés
assert(M.globalDefaults.retouched==nil); M.globalDefaults.retouched=''
local retouchable={}; for _,s in ipairs(M.schema) do retouchable[s.key]=true end; for _,group in ipairs(M.sections) do retouchable['section_'..group]=true end
function M.retouches(g,profile)
 local set={}
 for x,list in ((g and g.retouched) or ''):gmatch('(%u)=([%w_,]*)') do
  if x==profile then for key in list:gmatch('[%w_]+') do if retouchable[key] then set[key]=true end end end
 end
 return set
end
local function writeRetouches(g,profile,set)
 local parts={}
 for x,list in (g.retouched or ''):gmatch('(%u)=([%w_,]*)') do if x~=profile and list~='' then parts[#parts+1]=x..'='..list end end
 local keys={}; for k in pairs(set) do keys[#keys+1]=k end; table.sort(keys)
 if #keys>0 then parts[#parts+1]=profile..'='..table.concat(keys,',') end
 table.sort(parts)
 local text=table.concat(parts,';')
 if #text>M.K.retouchedBytes then return false end
 g.retouched=text; return true
end
function M.retouch(g,profile,key)
 if not g or not profile or not retouchable[key] then return false end
 local set=M.retouches(g,profile); if set[key] then return false end
 set[key]=true; return writeRetouches(g,profile,set)
end
-- Retouches effacées : toutes (keys nil) ou celles de la liste.
function M.clearRetouches(g,profile,keys)
 if not g or not profile then return end
 local set=M.retouches(g,profile)
 local before=g.retouched or ''
 if keys then for _,k in ipairs(keys) do set[k]=nil end else set={} end
 writeRetouches(g,profile,set)
 return (g.retouched or '')~=before
end
-- 2.1.0 (décision du pilote du 10 décembre) : valeurs « comme si le pilote n'y avait jamais touché » : préréglage intégré
-- de la session (ou chargé) du profil ; nil sans préréglage intégré (préréglage personnel, Hotlap) : valeurs d'usine.
function M.presetBaseline(g,profile,track,length)
 -- Préréglage par session coupé et aucun préréglage intégré chargé dans ce profil : valeurs d'usine.
 if not g.presetBySession and not builtinProfiles[M.mark(g,profile)] then return nil end
 local name=M.sessionPreset(g,profile,track,length)
 if not name then return nil end
 return M.preset(name,profile,{},track,length),name
end
return M
