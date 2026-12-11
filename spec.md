# Nom de la fonctionnalité / Tâche

Exporter les pochettes

## Contexte
* **Problème :** L'export PDF actuel produit une liste sans les pochettes des disques.
* **Comportement actuel :** 
* **Utilisateurs / Systèmes impactés :** Tous.

## Objectif
* Ajouter un export qui produit un fichier PDF sous la forme d'une galerie de pochettes.

## Périmètre (Scope)
* **Inclus :** [Ce qui doit être modifié ou créé]
* **Fichiers / Dossiers autorisés :** [Chemins où l'agent peut écrire, ex: `src/components/`]
* **Contexte en lecture seule :** [Fichiers de référence à ne pas modifier]

## Hors périmètre (Non-goals)
* [Ce qui est explicitement exclu de cette tâche]
* [Dépendances ou contrats API à ne pas casser]

## Critères d'acceptation
- [X] **CA-1 :** Étant donné que je suis connecté et que j'ai une collections de plusieurs disques avec pochettes, quand j'exporte ma collection de pochettes, alors un fichier est généré avec uniquement les pochettes, avec le nom de l'artiste et de l'album inscrits en dessous.
- [X] **CA-2 :** Le fichier PDF doit être généré en utilisant PrawnPDF avec 6 pochettes par pages.
- [ ] **CA-3 :** [Gestion des cas limites / erreurs].

## Preuves de validation
* **Tests automatisés :** [Commandes de test à exécuter]
* **Vérifications manuelles :** [Logs, captures d'écran ou comportement UI à vérifier]
