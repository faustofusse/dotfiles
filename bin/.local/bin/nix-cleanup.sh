#!/usr/bin/env bash
#
# nix-cleanup.sh
#
# Libera espacio en /nix borrando generaciones viejas del perfil de usuario
# y corriendo garbage collection. Pensado para el caso analizado:
#   - Perfil de usuario con generaciones 153..161 (161 = actual)
#   - Flakes en ~/dex y ~/sw protegidos por gcroots de .direnv/result (no se tocan)
#
# Uso:
#   ./nix-cleanup.sh --dry-run     # solo muestra qué haría, no borra nada
#   ./nix-cleanup.sh               # ejecuta el borrado real
#
set -euo pipefail

PROFILE="$HOME/.local/state/nix/profiles/profile"
KEEP_GENERATIONS=2   # cuántas generaciones recientes conservar (incluye la actual)
DRY_RUN=false

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=true ;;
    *) echo "Argumento desconocido: $arg" >&2; exit 1 ;;
  esac
done

log() { echo -e "\n\033[1;34m==>\033[0m $*"; }
run() {
  if $DRY_RUN; then
    echo "[dry-run] $*"
  else
    eval "$@"
  fi
}

log "Espacio en /nix ANTES de limpiar"
df -h /nix
du -sh /nix/store

log "Generaciones actuales del perfil de usuario"
nix-env --list-generations --profile "$PROFILE"

# nix-env --delete-generations no soporta rangos "N..M": usa el atajo
# "+N" para conservar las últimas N generaciones (incluyendo las más nuevas
# que la actual, si las hubiera por un rollback previo).
mapfile -t GENS < <(nix-env --list-generations --profile "$PROFILE" | awk '{print $1}')
TOTAL=${#GENS[@]}
if (( TOTAL <= KEEP_GENERATIONS )); then
  log "Solo hay $TOTAL generaciones, no hay nada viejo que borrar (se conservan $KEEP_GENERATIONS)."
else
  log "Se van a borrar todas las generaciones excepto las últimas $KEEP_GENERATIONS"
  run "nix-env --delete-generations +$KEEP_GENERATIONS --profile '$PROFILE'"
fi

log "Recordatorio: verificá que tus proyectos importantes de ~/dex y ~/sw"
log "tengan su gcroot vigente (.direnv/flake-profile-*-link o result) antes de seguir."
log "Si querés proteger alguno ahora, salí de este script (Ctrl+C) y corré 'direnv allow' en esa carpeta."
if ! $DRY_RUN; then
  read -rp "Presioná ENTER para continuar con el garbage collect, o Ctrl+C para cancelar... "
fi

log "Corriendo garbage collection (nix-collect-garbage -d)"
run "nix-collect-garbage -d"

log "Espacio en /nix DESPUÉS de limpiar"
df -h /nix
du -sh /nix/store

log "Listo."
