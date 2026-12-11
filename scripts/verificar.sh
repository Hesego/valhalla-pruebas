#!/usr/bin/env bash
# Comprueba que el servidor de rutas responde. Uso:
#   URL=http://127.0.0.1:8002 USUARIO=... CLAVE=... ./verificar.sh
#   URL=https://rutas.su-dominio.com ...      (detrás del proxy)
set -u
URL=${URL:-http://127.0.0.1:8002}
AUTH=()
[ -n "${USUARIO:-}" ] && AUTH=(-u "$USUARIO:${CLAVE:-}")

echo "== /status"
curl -fsS -m 20 "${AUTH[@]}" "$URL/status" || { echo "FALLA: /status no responde"; exit 1; }

echo
echo "== matriz 2x2 (dos puntos en Cali)"
curl -fsS -m 30 "${AUTH[@]}" -H 'Content-Type: application/json' \
  -d '{"sources":[{"lat":3.4516,"lon":-76.5320}],"targets":[{"lat":3.4372,"lon":-76.5225},{"lat":3.4210,"lon":-76.5400}],"costing":"auto"}' \
  "$URL/sources_to_targets" | head -c 600

echo
echo "== listo"
