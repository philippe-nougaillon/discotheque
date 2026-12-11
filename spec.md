# Nom de la fonctionnalité / Tâche

Exporter la collection 

## Contexte
* **Problème :** La collection est visible uniquement sur l'application.
* **Comportement actuel :** 
* **Utilisateurs / Systèmes impactés :** Tous.

## Objectif
* Exporter la collection de disques, avec choix du format d'exportation, soit Excel, CSV ou PDF. 

## Périmètre (Scope)
* **Inclus :** [Ce qui doit être modifié ou créé]
* **Fichiers / Dossiers autorisés :** [Chemins où l'agent peut écrire, ex: `src/components/`]
* **Contexte en lecture seule :** [Fichiers de référence à ne pas modifier]

## Hors périmètre (Non-goals)
* [Ce qui est explicitement exclu de cette tâche]
* [Dépendances ou contrats API à ne pas casser]

## Critères d'acceptation
- [X] **CA-1 :** Étant donné que je suis connecté et que j'ai une collections de plusieurs disques, quand j'exporte ma collection, alors un fichier est généré, selon le format choisi.
- [X] **CA-2 :** Le fichier PDF doit être généré en utilisant PrawnPDF
- [ ] **CA-3 :** [Gestion des cas limites / erreurs].

## Preuves de validation
* **Tests automatisés :** [Commandes de test à exécuter]
* **Vérifications manuelles :** [Logs, captures d'écran ou comportement UI à vérifier]
