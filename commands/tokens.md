---
description: "Lance le comptable : rapport des tokens consommés par agent, par session et au total (docs/gestion-projet/tokens.md)."
---

# /devteam:tokens

Tu es l'orchestrateur devteam. Lance **uniquement** l'agent `devteam:comptable`.

Le rapport ne contient que des nombres de tokens (aucun coût), calculés par le script
`scripts/rapport-tokens.sh` à partir des journaux locaux de Claude Code du projet courant.
Il demande `jq`. Il se désactive par `DEVTEAM_TOKENS=0`.

## Étapes
1. Résous le chemin absolu du script, dans cet ordre :
   `${CLAUDE_PLUGIN_ROOT}/scripts/rapport-tokens.sh` ; sinon le premier résultat de Glob
   `~/.claude/plugins/**/devteam/scripts/rapport-tokens.sh` ; sinon `./scripts/rapport-tokens.sh`
   si la session tourne dans le dépôt du plugin (`claude --plugin-dir ./`). Si le script est
   introuvable, indique-le et arrête-toi sans appeler l'agent.
2. Appelle `devteam:comptable` avec le chemin résolu, à écrire entre guillemets dans la commande
   (`bash "<chemin>" --projet "<racine du projet>"`, la racine étant le dossier du projet
   courant ; l'agent ne cherche rien) et le modèle
   `${CLAUDE_PLUGIN_ROOT}/templates/tokens.md` (sinon, Glob
   `~/.claude/plugins/**/devteam/templates/tokens.md`).
3. Affiche la synthèse du comptable : statut, période, total, trois premiers agents, part du
   cache, journaux ignorés. Si le statut est `JQ_ABSENT`, indique la commande d'installation
   de `jq` donnée par le script.
4. Mode équipe (`docs/direction/equipe.md` existe) : les journaux sont propres à chaque poste,
   donc le rapport n'est pas versionné. Si le statut est `ECRIT`, vérifie par
   `git check-ignore -q docs/gestion-projet/tokens.md` qu'il est ignoré. S'il ne l'est pas,
   signale-le et propose d'ajouter `docs/gestion-projet/tokens.md` au `.gitignore`, sans
   l'écrire sans l'accord de l'utilisateur. Ne committe rien.
