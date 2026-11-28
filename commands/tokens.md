---
description: "Lance le comptable : rapport des tokens consommés par agent, par session et au total (docs/gestion-projet/tokens.md)."
---

# /devteam:tokens

Tu es l'orchestrateur devteam. Lance le script `rapport-tokens.sh` (étapes 1 à 3), puis uniquement l'agent `devteam:comptable`.

Le rapport ne contient que des nombres de tokens (aucun coût), calculés par le script
`scripts/rapport-tokens.sh` à partir des journaux locaux de Claude Code du projet courant.
Il demande `jq`. Il se désactive par `DEVTEAM_TOKENS=0`.

## Étapes
1. Résous le chemin absolu du script, dans cet ordre :
   `${CLAUDE_PLUGIN_ROOT}/scripts/rapport-tokens.sh` ; sinon le premier résultat de Glob
   `~/.claude/plugins/**/devteam/scripts/rapport-tokens.sh` ; sinon `./scripts/rapport-tokens.sh`
   si la session tourne dans le dépôt du plugin (`claude --plugin-dir ./`). Si le script est
   introuvable, indique-le et arrête-toi sans appeler l'agent.
2. Contrôle les deux chemins (script et racine du projet courant) : si l'un contient `'`, `$`,
   un accent grave, `"` ou `\`, n'exécute rien, explique à l'utilisateur qu'il doit renommer le
   dossier concerné, et arrête-toi.
3. Lance toi-même le script, avec des guillemets simples : `bash '<chemin>' --projet '<racine>'`
   (la racine étant le dossier du projet courant). Aucune autre commande, aucun autre argument.
   L'agent `devteam:comptable` n'a pas le droit d'exécuter de commande.
4. Appelle `devteam:comptable` avec la sortie complète du script (première ligne `TOKENS: ...`
   comprise), rien d'autre. Il lit `docs/gestion-projet/tokens.md`
   si le statut est `ECRIT` et rédige la synthèse.
5. Affiche la synthèse du comptable : statut, période, total, trois premiers agents, part du
   cache, journaux ignorés. Si le statut est `JQ_ABSENT`, indique la commande d'installation
   de `jq` donnée par le script.
6. Dans tous les modes (équipe ou non), si le statut est `ECRIT`, vérifie par
   `git check-ignore -q docs/gestion-projet/tokens.md` que le rapport est ignoré par git : il
   contient les heures de session d'une personne et, en mode équipe (`docs/direction/equipe.md`
   existe), les journaux sont propres à chaque poste. S'il ne l'est pas, avertis l'utilisateur
   et propose d'ajouter `docs/gestion-projet/tokens.md` au `.gitignore`, sans l'écrire sans son
   accord. Ne committe rien.
