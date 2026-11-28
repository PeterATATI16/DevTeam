#!/usr/bin/env bash
# devteam : rapport de tokens par agent, par session et au total (ADR-0011, US-028)
#
# Lit les journaux de session de Claude Code du projet courant et écrit
# docs/gestion-projet/tokens.md. Le rapport ne contient que des nombres de tokens :
# aucun coût, aucun prix, aucun extrait de conversation.
#
# Usage : bash rapport-tokens.sh [--projet <dossier>] [--journaux <dossier>] [--aide]
#
# Première ligne de la sortie standard (lisible par l'agent comptable) :
#   TOKENS: ECRIT docs/gestion-projet/tokens.md   code 0
#   TOKENS: AUCUN_JOURNAL <dossier>               code 0, ancien rapport conservé
#   TOKENS: JQ_ABSENT                             code 0, aucune écriture
#   TOKENS: DESACTIVE                             code 0, aucune lecture ni écriture
#   TOKENS: ERREUR <motif>                        code 1, ancien rapport conservé
#   TOKENS: USAGE <motif>                         code 2, aucune écriture
#
# Ordre des contrôles : arguments (code 2), puis DEVTEAM_TOKENS=0 (rien n'est lu), puis jq
# absent (jamais bloquant), puis existence du dossier de --projet (code 2).
#
# Limite connue : entre deux journaux principaux, une réponse recopiée par une session
# reprise (--resume) est attribuée au premier journal dans l'ordre alphabétique, pas au
# plus ancien. Le total reste juste ; le tableau par session peut l'être moins.
#
# Portable : bash 3.2 (macOS), Linux, Windows (Git Bash). Aucun tableau associatif :
# toute l'agrégation se fait dans jq. Ne bloque jamais si jq manque.
#
# Variables :
#   DEVTEAM_TOKENS=0         désactive le script
#   CLAUDE_PROJECT_DIR       racine du projet par défaut (sinon le dossier courant)
#   CLAUDE_CONFIG_DIR        dossier de configuration de Claude Code (sinon ~/.claude)

NOM_RAPPORT="docs/gestion-projet/tokens.md"
AUCUN="non attribué"

usage() {
  printf '%s\n' "Usage : bash rapport-tokens.sh [--projet <dossier>] [--journaux <dossier>] [--aide]"
}

sortie() {  # sortie <code> <première ligne> [message...]
  local code="$1"
  shift
  printf '%s\n' "$@"
  exit "$code"
}

# --- Arguments -----------------------------------------------------------------------
projet=""
journaux=""
while [ $# -gt 0 ]; do
  case "$1" in
    --projet)
      [ $# -ge 2 ] || sortie 2 "TOKENS: USAGE valeur manquante pour --projet" "$(usage)"
      projet="$2"
      shift 2
      ;;
    --journaux)
      [ $# -ge 2 ] || sortie 2 "TOKENS: USAGE valeur manquante pour --journaux" "$(usage)"
      journaux="$2"
      shift 2
      ;;
    --aide)
      usage
      exit 0
      ;;
    *)
      sortie 2 "TOKENS: USAGE argument inconnu" "$(usage)"
      ;;
  esac
done

if [ "${DEVTEAM_TOKENS:-1}" = "0" ]; then
  sortie 0 "TOKENS: DESACTIVE" "Rapport de tokens désactivé (DEVTEAM_TOKENS=0)."
fi

if ! command -v jq >/dev/null 2>&1; then
  sortie 0 "TOKENS: JQ_ABSENT" \
    "jq est nécessaire au calcul du rapport de tokens. Aucun rapport n'a été écrit." \
    "Installation : brew install jq (macOS), sudo apt install jq (Debian, Ubuntu), winget install jqlang.jq (Windows)."
fi

[ -n "$projet" ] || projet="${CLAUDE_PROJECT_DIR:-$PWD}"
[ -d "$projet" ] || sortie 2 "TOKENS: USAGE dossier du projet introuvable"
projet_logique="$(cd "$projet" 2>/dev/null && pwd -L)"
projet_physique="$(cd "$projet" 2>/dev/null && pwd -P)"
[ -n "$projet_logique" ] || sortie 2 "TOKENS: USAGE dossier du projet inaccessible"

# --- Dossier de journaux -------------------------------------------------------------
encoder() {  # chemin -> nom de dossier de journaux (tout caractère non alphanumérique devient -)
  local chemin="$1"
  if command -v cygpath >/dev/null 2>&1; then
    chemin="$(cygpath -w "$chemin" 2>/dev/null || printf '%s' "$chemin")"
  fi
  # jq remplace par caractère Unicode, quelle que soit la locale (comme Claude Code)
  jq -nj --arg c "$chemin" '$c | gsub("[^A-Za-z0-9]"; "-")'
}

if [ -z "$journaux" ]; then
  racine="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects"
  code_logique="$(encoder "$projet_logique")"
  [ -n "$code_logique" ] || sortie 1 "TOKENS: ERREUR encodage du chemin impossible"
  journaux="$racine/$code_logique"
  if [ ! -d "$journaux" ]; then
    code_physique="$(encoder "$projet_physique")"
    alternative="$racine/$code_physique"
    if [ -n "$code_physique" ] && [ -d "$alternative" ]; then
      journaux="$alternative"
    fi
  fi
fi

# --- Inventaire ----------------------------------------------------------------------
tmp="$(mktemp -d 2>/dev/null || mktemp -d -t devteam-tokens 2>/dev/null)"
if [ -z "$tmp" ] || [ ! -d "$tmp" ]; then
  sortie 1 "TOKENS: ERREUR dossier temporaire impossible"
fi
provisoire=""
trap 'rm -rf "$tmp"; if [ -n "$provisoire" ]; then rm -f "$provisoire"; fi' EXIT

liste_sous="$tmp/sous.txt"
liste_main="$tmp/main.txt"
if [ -d "$journaux" ]; then
  find "$journaux" -mindepth 3 -maxdepth 3 -type f -path '*/subagents/agent-*.jsonl' 2>/dev/null | sort >"$liste_sous"
  find "$journaux" -maxdepth 1 -type f -name '*.jsonl' 2>/dev/null | sort >"$liste_main"
else
  : >"$liste_sous"
  : >"$liste_main"
fi

if [ ! -s "$liste_sous" ] && [ ! -s "$liste_main" ]; then
  sortie 0 "TOKENS: AUCUN_JOURNAL $journaux" "Aucun journal de session trouvé : le rapport existant n'est pas modifié."
fi

# --- Extraction ligne par ligne (jq tolère une ligne illisible) ----------------------
# Produit un enregistrement par réponse comptée (u), ligne illisible (bad), réponse sans
# usage (nousage) et autre ligne valide (autre). Les journaux principaux ajoutent les appels
# et résultats de délégation qui nomment les sous-agents (tu, res).
# Seuls des identifiants et des compteurs sont conservés, jamais de texte de conversation.
# shellcheck disable=SC2016
JQ_EXTRAIRE='
def n: if type == "number" and . >= 0 then floor else 0 end;
def chaine: select(type == "string" and . != "");
. as $brut
| if $brut == "" then empty
  else
    (try fromjson catch null) as $l
    | if ($l | type) != "object" then {t: "bad"}
      else
        (
          if $l.type == "assistant" then
            (($l.message | objects | .usage) // null) as $u
            | if ($u | type) == "object" then
                {t: "u",
                 key: (($l.message.id | chaine) // ($l.requestId | chaine) // ($f + ":" + (input_line_number | tostring))),
                 k: $k, ses: $ses, ag: $ag, mt: $mt, side: ($l.isSidechain == true),
                 ts: (($l.timestamp | chaine) // ""),
                 c: [($u.input_tokens | n), ($u.output_tokens | n),
                     ($u.cache_creation_input_tokens | n), ($u.cache_read_input_tokens | n)]}
              else {t: "nousage"} end
          else {t: "autre"} end
        ),
        (
          if $k == "main" then
            ($l.message | objects | .content | arrays | .[] | objects
              | select(.type == "tool_use" and (.name == "Agent" or .name == "Task"))
              | select((.id | chaine) != null)
              | {t: "tu", id: .id, st: ((.input | objects | .subagent_type | chaine) // "")}),
            (($l.toolUseResult | objects | .agentId | chaine) as $a
              | (($l.tool_use_id | chaine)
                 // ([$l.message | objects | .content | arrays | .[] | objects | .tool_use_id | chaine] | .[0]))
              | select(. != null)
              | {t: "res", tu: ., ag: $a})
          else empty end
        )
      end
  end
'

# --- Agrégation : déduplication, sommes, contrôle, Markdown --------------------------
# shellcheck disable=SC2016
JQ_AGREGER='
def somme: if length == 0 then [0, 0, 0, 0] else (map(.c) | transpose | map(add)) end;
def propre: if type == "string" then (split("|") | join(" ") | split("\n") | join(" ") | split("\r") | join(" ")) else "" end;
# Liste blanche (SEC-04) : un type d agent ou un nom de session hors motif n est jamais recopié.
def etiquette: if type == "string" and test("^[A-Za-z0-9][A-Za-z0-9:_.-]{0,63}$") then . else $nonattr end;
def session: if type == "string" and test("^[A-Za-z0-9_-]{1,64}$") then .[0:8] else "session illisible" end;
def date: if . == null then "inconnu" else (.[0:10] + " " + .[11:16]) end;
def ligne: "| " + (map(propre) | join(" | ")) + " |";
def cat4: map(tostring);
def tableau($entetes; $lignes):
  if ($lignes | length) == 0 then "Aucun point."
  else ([($entetes | ligne), ("|" + ($entetes | map("---") | join("|")) + "|")] + ($lignes | map(ligne))) | join("\n") end;

. as $tout
| ($tout | map(select(.t == "tu" and .st != "")) | map({key: .id, value: .st}) | from_entries) as $tus
| ($tout | map(select(.t == "res")) | map({key: .ag, value: .tu}) | from_entries) as $res
| def nom($k; $ag; $mt; $side):
    if $k == "main" then (if $side then $nonattr else "orchestrateur" end)
    else ((($mt | select(. != "")) // $tus[($res[$ag] // "")] // $nonattr) | etiquette)
      | if . == "orchestrateur" then $nonattr else . end end;
  ($tout | map(select(.t == "u"))) as $us
| (reduce $us[] as $r ({seen: {}, kept: []};
     if .seen[$r.key] then . else (.seen[$r.key] = true | .kept += [$r]) end)).kept as $kept
| ($kept | map(. + {lab: nom(.k; .ag; .mt; .side), tot: (.c | add)})) as $recs
| ($tout | map(select(.t == "f") | . + {lab: nom(.k; .ag; .mt; false)})) as $fichiers
| (($recs | map(.lab)) + ($fichiers | map(.lab)) | unique) as $labels
| ($labels | map(. as $a
    | ($recs | map(select(.lab == $a))) as $mine
    | ($mine | somme) as $s
    | {a: $a, j: ($fichiers | map(select(.lab == $a)) | length), c: $s, tot: ($s | add)})
  | sort_by([(.a == $nonattr), -.tot, .a])) as $agents
| ($recs | group_by(.ses) | map(. as $g
    | ($g | somme) as $s
    | ([$g[].ts | select(. != "")]) as $ts
    | {s: ($g[0].ses | session), deb: ($ts | min), fin: ($ts | max), c: $s, tot: ($s | add)})
  | sort_by([.deb, .s])) as $sessions
| ($recs | somme) as $total
| ($total | add) as $grand
| (if ($agents | map(.tot) | add // 0) == $grand and ($sessions | map(.tot) | add // 0) == $grand
      and (($agents | map(.c) | if length == 0 then [0, 0, 0, 0] else (transpose | map(add)) end) == $total)
      and (($sessions | map(.c) | if length == 0 then [0, 0, 0, 0] else (transpose | map(add)) end) == $total)
   then . else error("total incohérent") end)
| ([$recs[].ts | select(. != "")]) as $horodatages
| ($horodatages | min) as $debut
| ($horodatages | max) as $fin
| ($fichiers | map(select(.k == "main")) | length) as $nmain
| ($fichiers | map(select(.k == "sub")) | length) as $nsub
| ($tout | map(select(.t == "bad")) | length) as $illisibles
| ($tout | map(select(.t == "nousage")) | length) as $sansusage
| ($tout | map(select(.t == "autre")) | length) as $autres
| ($tout | map(select(.t == "ill")) | length) as $fichiersill
| ($fichiers | map(select(.k == "sub" and .lab == $nonattr)) | length) as $nonattribues
| ($sessions | length) as $nses
| (if $debut == null then "Période couverte : aucune réponse comptée (0 session)."
   else "Période couverte : du \($debut | date) UTC au \($fin | date) UTC (\($nses) session\(if $nses > 1 then "s" else "" end))." end) as $periode
| ($total | cat4) as $t4
| {md: ([
    "# Rapport de tokens : \($projet | gsub("[^A-Za-z0-9 ._-]"; "-") | .[0:64])",
    "",
    "> Comptable (script rapport-tokens.sh) · Date : \($date) · Version : plugin \($version) · Statut : Généré",
    "",
    $periode,
    "Rapport local, à ne pas versionner (heures de session). Identifiants de session raccourcis à 8 caractères.",
    "Rapport réécrit en entier à chaque exécution. Tokens uniquement, sans estimation de coût.",
    "",
    "## Tokens par agent",
    tableau(["Agent", "Journaux", "input_tokens", "output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens", "Total"];
            ($agents | map([.a, (.j | tostring)] + (.c | cat4) + [(.tot | tostring)]))),
    "",
    "## Tokens par session",
    tableau(["Session", "Début", "Fin", "input_tokens", "output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens", "Total"];
            ($sessions | map([.s, (.deb | date), (.fin | date)] + (.c | cat4) + [(.tot | tostring)]))),
    "",
    "## Cumul total",
    tableau(["input_tokens", "output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens", "Total"];
            [($t4 + [($grand | tostring)])]),
    "",
    "## Journaux ignorés",
    tableau(["Élément", "Nombre"];
            [["Fichiers lus (sessions, sous-agents)", "\($nmain + $nsub) (\($nmain), \($nsub))"],
             ["Lignes illisibles", ($illisibles | tostring)],
             ["Réponses sans usage", ($sansusage | tostring)],
             ["Autres lignes non comptées", ($autres | tostring)],
             ["Doublons écartés", (($us | length) - ($kept | length) | tostring)],
             ["Sous-agents non attribués", ($nonattribues | tostring)],
             ["Fichiers illisibles", ($fichiersill | tostring)]]),
    ""
  ] | join("\n")),
  resume: [$periode,
    "Total général : input_tokens \($total[0]), output_tokens \($total[1]), cache_creation_input_tokens \($total[2]), cache_read_input_tokens \($total[3]), total \($grand)."]}
'

records="$tmp/enregistrements.jsonl"
: >"$records"

extraire() {  # extraire <fichier> <main|sub> <session> <agentId> <type déclaré>
  local sortie_fichier="$tmp/fichier.jsonl"
  if jq -R -c --arg f "$1" --arg k "$2" --arg ses "$3" --arg ag "$4" --arg mt "$5" \
    "$JQ_EXTRAIRE" "$1" >"$sortie_fichier" 2>/dev/null; then
    cat "$sortie_fichier" >>"$records"
    jq -n -c --arg k "$2" --arg ses "$3" --arg ag "$4" --arg mt "$5" \
      '{t: "f", k: $k, ses: $ses, ag: $ag, mt: $mt}' >>"$records" 2>/dev/null
  else
    printf '%s\n' '{"t":"ill"}' >>"$records"
  fi
}

# Les journaux de sous-agents d'abord : une réponse présente dans les deux est attribuée au sous-agent.
while IFS= read -r fichier; do
  nom="$(basename "$fichier")"
  agent="${nom#agent-}"
  agent="${agent%.jsonl}"
  session="$(basename "$(dirname "$(dirname "$fichier")")")"
  type_declare=""
  meta="${fichier%.jsonl}.meta.json"
  [ -r "$meta" ] && type_declare="$(jq -r '.agentType | select(type == "string")' "$meta" 2>/dev/null)"
  extraire "$fichier" sub "$session" "$agent" "$type_declare"
done <"$liste_sous"

while IFS= read -r fichier; do
  nom="$(basename "$fichier")"
  extraire "$fichier" main "${nom%.jsonl}" "" ""
done <"$liste_main"

version="inconnue"
manifeste="$(cd "$(dirname "$0")" 2>/dev/null && pwd)/../.claude-plugin/plugin.json"
if [ -r "$manifeste" ]; then
  lue="$(jq -r '.version | select(type == "string")' "$manifeste" 2>/dev/null)"
  if [ -n "$lue" ]; then
    version="$lue"
  fi
fi

if ! jq -s -c --arg nonattr "$AUCUN" --arg projet "$(basename "$projet_logique")" \
  --arg date "$(date '+%Y-%m-%d %H:%M')" --arg version "$version" \
  "$JQ_AGREGER" "$records" >"$tmp/agregat.json" 2>/dev/null; then
  sortie 1 "TOKENS: ERREUR total incohérent ou calcul impossible" "Le rapport existant n'est pas modifié."
fi
jq -r '.md' "$tmp/agregat.json" >"$tmp/rapport.md" 2>/dev/null || sortie 1 "TOKENS: ERREUR calcul impossible"

# --- Écriture unique : le contenu est complet avant d'ouvrir le fichier --------------
# Un niveau à la fois, sans mkdir -p : chaque niveau est contrôlé (liens résolus) avant de
# créer le suivant, donc rien n'est créé hors du projet (SEC-02, RG-RT-02).
for niveau in docs docs/gestion-projet; do
  chemin="$projet_logique/$niveau"
  [ -d "$chemin" ] || mkdir "$chemin" 2>/dev/null \
    || sortie 1 "TOKENS: ERREUR création de docs/gestion-projet impossible" "Le rapport existant n'est pas modifié."
  reel="$(cd "$chemin" 2>/dev/null && pwd -P)"
  case "$reel" in
    "$projet_physique"/*) ;;
    *) sortie 1 "TOKENS: ERREUR docs/gestion-projet sort du projet" "Le rapport existant n'est pas modifié." ;;
  esac
done
cible="$reel/tokens.md"
if [ -d "$cible" ]; then
  sortie 1 "TOKENS: ERREUR $NOM_RAPPORT est un dossier" "Le rapport existant n'est pas modifié."
fi
# Fichier provisoire créé de façon exclusive (jamais à travers un lien symbolique, SEC-01)
provisoire="$(mktemp "$reel/.tokens.md.XXXXXX" 2>/dev/null)" \
  || sortie 1 "TOKENS: ERREUR écriture de $NOM_RAPPORT impossible" "Le rapport existant n'est pas modifié."
if ! { cat "$tmp/rapport.md" >"$provisoire" && chmod "$(printf '%o' $((0666 & ~0$(umask))))" "$provisoire" && mv -f "$provisoire" "$cible"; } 2>/dev/null; then
  sortie 1 "TOKENS: ERREUR écriture de $NOM_RAPPORT impossible" "Le rapport existant n'est pas modifié."
fi

printf '%s\n' "TOKENS: ECRIT $NOM_RAPPORT"
jq -r '.resume[]' "$tmp/agregat.json" 2>/dev/null
exit 0
