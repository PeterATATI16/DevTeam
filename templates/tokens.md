# Rapport de tokens : <nom du dossier du projet>

> Comptable (script rapport-tokens.sh) · Date : AAAA-MM-JJ HH:MM · Version : plugin <x.y.z> · Statut : Généré

Période couverte : du AAAA-MM-JJ HH:MM UTC au AAAA-MM-JJ HH:MM UTC (<n> sessions).
Rapport local, à ne pas versionner (heures de session). Identifiants de session raccourcis à 8 caractères.
Rapport réécrit en entier à chaque exécution. Tokens uniquement, sans estimation de coût.

## Tokens par agent
| Agent | Journaux | input_tokens | output_tokens | cache_creation_input_tokens | cache_read_input_tokens | Total |
|---|---|---|---|---|---|---|
| orchestrateur | 2 | 0 | 0 | 0 | 0 | 0 |
| devteam:<rôle> | 1 | 0 | 0 | 0 | 0 | 0 |
| non attribué | 0 | 0 | 0 | 0 | 0 | 0 |

## Tokens par session
| Session | Début | Fin | input_tokens | output_tokens | cache_creation_input_tokens | cache_read_input_tokens | Total |
|---|---|---|---|---|---|---|---|
| <8 premiers caractères de la session> | AAAA-MM-JJ HH:MM | AAAA-MM-JJ HH:MM | 0 | 0 | 0 | 0 | 0 |

## Cumul total
| input_tokens | output_tokens | cache_creation_input_tokens | cache_read_input_tokens | Total |
|---|---|---|---|---|
| 0 | 0 | 0 | 0 | 0 |

## Journaux ignorés
| Élément | Nombre |
|---|---|
| Fichiers lus (sessions, sous-agents) | 0 (0, 0) |
| Lignes illisibles | 0 |
| Réponses sans usage | 0 |
| Autres lignes non comptées | 0 |
| Doublons écartés | 0 |
| Sous-agents non attribués | 0 |
| Fichiers illisibles | 0 |

<!-- Règles du modèle, reproduites par scripts/rapport-tokens.sh (le script ne lit pas ce fichier) :
- Entiers bruts, sans séparateur de milliers.
- Agents triés par total décroissant, « non attribué » en dernier ; sessions triées par début.
- Horodatages en UTC, tirés du champ timestamp des réponses comptées.
- Une rubrique sans ligne porte « Aucun point. ».
- Nom du projet dans le titre : seuls A-Z a-z 0-9, espace, point, tiret bas et tiret sont gardés, tout autre caractère (accents compris, « Développement » donne « D-veloppement ») devient un tiret, 64 caractères au plus.
- Libellés en liste blanche : type d'agent hors motif « non attribué », session hors motif « session illisible », session raccourcie à 8 caractères.
- Aucun montant, aucun prix : tokens uniquement. -->
