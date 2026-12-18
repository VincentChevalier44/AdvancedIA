-- Plan des arrêts ACAdvancedIA -> SpotterEngineer (contrat Plan.v1, accepté par le pilote le 15 décembre 2026) :
-- description du format partagé (ac.connect), sans aucune fonction de CSP ni aucun require.
-- CE FICHIER EST IDENTIQUE, AU CARACTÈRE PRÈS, DANS LES DEUX APPS :
--   apps/lua/AdvancedIA/src/plan_layout.lua       (écrivain : src/plan.lua, port ac.connect dans src/applier.lua)
--   apps/lua/SpotterEngineer/src/plan_layout.lua  (lecteur)
-- Structure à part du pont (bridge_layout.lua inchangé, version 2) ; une autre version du plan a une autre clé.
-- Conventions :
--   voitures : cars[0..L.maxCars-1], même indice d'AC que le pont (0 = première voiture) ;
--   tours : numéro de tour PROPRE de la voiture, 1 = premier tour de la course ; tour en cours = tours bouclés + 1
--     (a.lap+1). Un tour d'arrêt (mandatoryLap, stopLap) est le tour pendant lequel la voiture est appelée et entre
--     aux stands à sa fin. Le pont v2 (nextStopLap) compte en tours bouclés : stopLap d'un arrêt de la stratégie =
--     nextStopLap + 1 ;
--   fenêtre : windowFromLap = tour en cours de la voiture quand la fenêtre s'ouvre (premier tour dont la fin tombe
--     fenêtre ouverte) ; windowToLap = dernier tour de la voiture dont la fin tombe encore fenêtre ouverte. Course au
--     temps et fenêtre de CSP : estimés au temps au tour appris de la voiture (-1 tant qu'il est inconnu) ;
--   -1 : inconnu ou sans objet ; pourcentages de 0 à 100 ; textes coupés à leur capacité (fin comprise), jamais au
--   milieu d'un caractère UTF-8 ; composés : noms courts d'AC (ac.getTyresName), '' inconnus ;
--   planVersion : 0 tant que rien n'est publié, et de nouveau 0 à la fermeture d'ACAdvancedIA (déchargement, pont
--     coupé sur erreur) ; serial : avancé à chaque écriture, au plus une fois par seconde, et dès qu'un nombre, un tour
--     ou un composé change (contrôle quatre fois par seconde) ;
--   arrêt obligatoire : mandatoryStops (en-tête) vaut 0 et mandatoryOwed -1 quand la règle ne s'applique pas (pas
--     d'arrêt obligatoire réglé, hors course, course sprint, course trop courte, course mouillée avec changement de
--     composé). Une course au temps encore indécise (fenêtre « en attente ») peut voir sa règle levée plus tard.
--   joueur : windowStops, mandatoryOwed, compound, wear et la fenêtre sont publiés ; ce que décide la stratégie des IA
--     (mandatoryLap, stopLap, totalStops sans arrêt dû, nextCompound, wearRate, wearLimit, risk, stintLaps) vaut -1 ou ''.
local L={}
L.version=1
L.key='ACAdvancedIA.Bridge.Plan.v1'
L.maxCars=61
-- Types : bool, int (int32), uint (uint32), float, double, string (capacité en octets, fin comprise).
L.fields={
 -- planVersion : L.version une fois publié, 0 sinon (le lecteur n'accepte que planVersion == L.version) ;
 -- mandatoryStops : arrêts obligatoires de la course (0 : aucun ou règle sans objet) ;
 {'planVersion','int'},{'serial','uint'},{'mandatoryStops','int'},
 -- totalLaps : tours prévus du meneur (course aux tours : tours de la course ; course au temps : tours bouclés du meneur
 -- plus ses tours restants estimés jusqu'à la ligne qui suit la fin du temps, -1 inconnue).
 {'totalLaps','int'},
}
-- Une entrée par voiture (indice d'AC), L.maxCars au plus.
L.car={
 {'valid','bool'},
 -- windowStops : arrêts comptés pour la règle ; mandatoryOwed : arrêts obligatoires encore dus (-1 : règle sans objet) ;
 -- mandatoryLap : tour de l'appel de l'arrêt obligatoire encore dû (-1).
 {'windowStops','int'},{'mandatoryOwed','int'},{'mandatoryLap','int'},
 -- Fenêtre de l'arrêt obligatoire en tours de la voiture (-1 : règle sans objet ou inconnue).
 {'windowFromLap','int'},{'windowToLap','int'},
 -- stopLap : prochain arrêt, le plus tôt de l'arrêt prévu, de l'arrêt obligatoire et d'un appel en cours (-1) ;
 -- totalStops : arrêts faits et à venir, l'obligatoire compris sans le compter deux fois (-1 inconnu).
 {'stopLap','int'},{'totalStops','int'},
 -- compound : composé monté ; nextCompound : composé que l'app posera au prochain arrêt ('' : inconnu ou choix d'AC).
 {'compound','string',8},{'nextCompound','string',8},
 -- wear : usure du pneu le plus usé (%, 34 = 34 %) ; wearRate : usure par tour (%) ; wearLimit : seuil d'usure de
 -- l'arrêt en vigueur (%) ; risk : prise de risque du stratège (%) ; stintLaps : tours du relais visé (-1).
 {'wear','float'},{'wearRate','float'},{'wearLimit','float'},{'risk','float'},{'stintLaps','int'},
}
return L
