#!/usr/bin/env bash
# =============================================================================
# run-tests.sh : lance les tests unitaires du projet courant
#
# Le même script sert pour les deux applications :
#   - projet Angular (présence de angular.json)      -> npm ci + npm test (Karma)
#   - projet Gradle / Spring Boot (présence de gradlew) -> ./gradlew clean test
#
# Résultat : rapport(s) JUnit XML copiés dans test-results/
# Code de sortie : 0 si tous les tests passent, autre valeur sinon
#
# Usage : ./run-tests.sh            (depuis la racine du projet)
# =============================================================================

# -e : arrête le script à la première commande en erreur
# -u : erreur si on utilise une variable non définie
# -o pipefail : une commande qui échoue dans un "a | b" fait échouer tout le pipe
set -euo pipefail

# On se place dans le dossier du script, quel que soit l'endroit d'où on l'appelle
cd "$(dirname "$0")"

RESULTS_DIR="test-results"

# Petites fonctions d'affichage
info()  { echo "[INFO]  $*"; }
error() { echo "[ERREUR] $*" >&2; }

# Vérifie qu'une commande existe, sinon quitte avec le code 127 ("command not found")
require() {
  if ! command -v "$1" > /dev/null 2>&1; then
    error "La commande '$1' est introuvable. Installez-la avant de lancer les tests."
    exit 127
  fi
}

# -----------------------------------------------------------------------------
# 1. Détection du type de projet
# -----------------------------------------------------------------------------
if [[ -f angular.json && -f package.json ]]; then
  PROJECT_TYPE="angular"
elif [[ -f gradlew && -f build.gradle ]]; then
  PROJECT_TYPE="gradle"
else
  error "Type de projet inconnu (ni angular.json, ni gradlew/build.gradle trouvés)."
  exit 2
fi
info "Type de projet détecté : $PROJECT_TYPE"

# -----------------------------------------------------------------------------
# 2. Nettoyage des résultats précédents
# -----------------------------------------------------------------------------
info "Nettoyage des anciens rapports"
rm -rf "$RESULTS_DIR"
mkdir -p "$RESULTS_DIR"

# -----------------------------------------------------------------------------
# 3. Lancement des tests selon le type de projet
# -----------------------------------------------------------------------------
# On n'arrête pas le script si les tests échouent : on veut quand même
# récupérer le rapport. Le code de retour est mémorisé dans TEST_EXIT_CODE.
TEST_EXIT_CODE=0

case "$PROJECT_TYPE" in
  angular)
    require node
    require npm
    info "Node $(node --version), npm $(npm --version)"

    # Karma écrit son rapport JUnit dans reports/ (voir karma.conf.js)
    rm -rf reports

    # Installation des dépendances si node_modules est absent
    # (npm ci = installation exacte depuis package-lock.json)
    if [[ ! -d node_modules ]]; then
      info "Installation des dépendances (npm ci)"
      npm ci
    fi

    info "Lancement des tests (npm test)"
    npm test || TEST_EXIT_CODE=$?

    # Copie des rapports XML vers test-results/ (s'il y en a)
    if compgen -G "reports/*.xml" > /dev/null; then
      cp reports/*.xml "$RESULTS_DIR"/
    fi
    ;;

  gradle)
    require java
    info "$(java -version 2>&1 | head -n 1)"

    # Sous Windows, gradlew peut perdre son droit d'exécution : on le remet
    chmod +x gradlew

    # "clean" supprime build/, donc aussi les anciens rapports de Gradle
    info "Lancement des tests (./gradlew clean test)"
    ./gradlew --no-daemon clean test || TEST_EXIT_CODE=$?

    # Gradle écrit un fichier XML par classe de test
    if compgen -G "build/test-results/test/*.xml" > /dev/null; then
      cp build/test-results/test/*.xml "$RESULTS_DIR"/
    fi
    ;;
esac

# -----------------------------------------------------------------------------
# 4. Bilan
# -----------------------------------------------------------------------------
REPORT_COUNT=$(find "$RESULTS_DIR" -name '*.xml' | wc -l)

if [[ "$REPORT_COUNT" -eq 0 ]]; then
  error "Aucun rapport JUnit XML généré dans $RESULTS_DIR/"
  # Si les tests avaient "réussi" sans rapport, on signale quand même un échec
  [[ "$TEST_EXIT_CODE" -eq 0 ]] && TEST_EXIT_CODE=1
else
  info "$REPORT_COUNT rapport(s) JUnit XML dans $RESULTS_DIR/"
fi

if [[ "$TEST_EXIT_CODE" -eq 0 ]]; then
  info "Tous les tests sont passés"
else
  error "Échec des tests (code de sortie : $TEST_EXIT_CODE)"
fi

exit "$TEST_EXIT_CODE"
