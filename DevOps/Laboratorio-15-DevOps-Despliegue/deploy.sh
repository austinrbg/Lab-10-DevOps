#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

TAG="${1:-$(git rev-parse --short=7 HEAD)}"
IMAGE="localhost:5000/pagosya-api:$TAG"
LAST_GOOD_FILE="$ROOT_DIR/.last-good"
SMOKE_URL="http://localhost:8080"

if [[ ! "$TAG" =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,127}$ ]]; then
  echo "Tag inválido: $TAG" >&2
  exit 2
fi

wait_for_version() {
  local expected="$1"
  local attempt
  for attempt in $(seq 1 30); do
    if curl --fail --silent "$SMOKE_URL/health" >/dev/null \
      && curl --fail --silent "$SMOKE_URL/" | grep -Fq "PagosYA api $expected"; then
      return 0
    fi
    sleep 0.5
  done
  return 1
}

rollback() {
  local previous="$1"
  if [[ -z "$previous" ]]; then
    echo "No hay .last-good; no existe una versión conocida para rollback." >&2
    return 1
  fi

  echo "Rollback a $previous" >&2
  if ! TAG="$previous" docker compose up -d --force-recreate; then
    echo "No se pudo iniciar la versión anterior $previous." >&2
    return 1
  fi
  if ! wait_for_version "$previous"; then
    docker compose logs --tail 30 api >&2 || true
    echo "La versión anterior $previous no pasó el smoke test." >&2
    return 1
  fi
  echo "Rollback OK: $previous" >&2
}

PREVIOUS=""
if [[ -s "$LAST_GOOD_FILE" ]]; then
  PREVIOUS="$(<"$LAST_GOOD_FILE")"
fi

echo "Construyendo $IMAGE"
# Rebuild from the current source; the lab deliberately mutates app.py between deploys.
docker build --no-cache --build-arg "APP_VERSION=$TAG" --tag "$IMAGE" app/
docker push "$IMAGE"

if ! TAG="$TAG" docker compose up -d --force-recreate; then
  rollback "$PREVIOUS" || true
  exit 1
fi

if ! wait_for_version "$TAG"; then
  docker compose logs --tail 30 api >&2 || true
  echo "Smoke test falló para $TAG" >&2
  rollback "$PREVIOUS" || true
  exit 1
fi

printf '%s\n' "$TAG" > "$LAST_GOOD_FILE"
echo "OK $TAG"
