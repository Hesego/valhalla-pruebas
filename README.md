# Servidor de rutas de HesOne (Valhalla)

Stack de Docker Swarm, administrado con Portainer, que publica **Valhalla 3.5.1**, un motor de
rutas de código abierto, con el mapa de Colombia de OpenStreetMap (Geofabrik). Lo consume
**HesOne**, la app de Hesego Ingeniería S.A.S. integrada con Odoo, en tres endpoints:

| Endpoint | Uso |
|---|---|
| `/status` | Salud y versión (responde `3.5.1`) |
| `/route` | Ruta entre dos puntos |
| `/sources_to_targets` | Matriz de tiempos y distancias, para planear recorridos |

HesOne no corre en la VM del Swarm: llega por internet a través de Traefik, con HTTPS y
autenticación básica. **El puerto 8002 no se publica**: el motor no tiene autenticación propia.

## Estructura

```
docker-compose.yml            Stack de Swarm (el que se despliega en Portainer)
Dockerfile                    Imagen propia: capa delgada sobre Valhalla 3.5.1
.github/workflows/docker-publish.yml  Construye y publica la imagen en Docker Hub
scripts/verificar.sh          Prueba /status y una matriz 2×2 en Cali
docs/montar.md                Guía original del proveedor (Docker Compose + Caddy)
docs/docker-compose.original.yml  Compose original del proveedor (no apto para Swarm)
docs/Caddyfile-fragmento.txt  Proxy original del proveedor (hoy lo reemplaza Traefik)
docs/valhalla.json            Config generada por la imagen (solo referencia; se regenera)
docs/file_hashes.txt          sha256 del pbf usado por el proveedor (5-sep-2026)
```

## Antes de desplegar (en la VM)

- `docker node ls`: confirmar el nodo manager donde quedará el volumen `rutas_valhalla_data`.
- `free -h` y `df -h`: unos **3 GB de RAM libres** para construir el mapa y unos **3 GB de disco**.
- Que `rutas.devops.hesegoingenieria.com` resuelva a la VM.
- Que la imagen propia ya esté publicada en Docker Hub (ver «Imagen en Docker Hub»).
- Versión de Traefik (v2 o v3), si se va a usar el filtro por IP.

## Despliegue en Portainer

1. **Stacks → Add stack**, nombre `valhalla`.
2. Pegar `docker-compose.yml` (o elegir **Repository** apuntando a este repo, rama `main`).
3. Definir las variables (ver abajo) y pulsar **Deploy the stack**.
4. Seguir los logs en **Services → `valhalla_rutas-valhalla`**. El primer arranque descarga unos
   330 MB y construye los tiles en unos 12 minutos. Termina cuando el servidor queda escuchando
   en el 8002 (en arranques siguientes: `Routing tiles exist and no need to rebuild`).

### Variables

| Variable | Obligatoria | Valor |
|---|---|---|
| `VALHALLA_BASIC_AUTH` | Sí | `usuario:hash-bcrypt` |
| `VALHALLA_IMAGE` | No | Recomendado: `<namespace>/valhalla:3.5.1` (Docker Hub). Por defecto `ghcr.io/gis-ops/docker-valhalla/valhalla:3.5.1` |
| `VALHALLA_FORCE_REBUILD` | No | `False` (por defecto). `True` solo para reconstruir el mapa |

El hash se genera en la VM:

```sh
docker run --rm httpd:2.4-alpine htpasswd -nbB hesone 'LA-CLAVE'
```

Se pega en Portainer **tal cual, sin duplicar los `$`**: como llega por variable, no se vuelve
a interpretar. (Solo si se escribiera directo en el YAML habría que poner cada `$` como `$$`.)

Nunca guardar la clave, el hash ni tokens en este repositorio.

### Filtro por IP (opcional)

Para aceptar solo la IP de salida de HesOne, descomentar en `docker-compose.yml` la línea del
middleware `rutas-valhalla-ip` (en Traefik v2 el middleware se llama `ipwhitelist`, en v3
`ipallowlist`) y añadirlo al router:

```
traefik.http.routers.rutas-valhalla.middlewares=rutas-valhalla-ip,rutas-valhalla-auth
```

## Imagen en Docker Hub

`Dockerfile` es una capa delgada sobre `ghcr.io/gis-ops/docker-valhalla/valhalla:3.5.1`
(la imagen del proveedor): solo agrega etiquetas y los valores por defecto del mapa de
Colombia. La imagen oficial `ghcr.io/valhalla/valhalla-scripted` no sirve para esta versión:
publica desde la 3.6.0 en adelante.

El workflow `.github/workflows/docker-publish.yml` la construye y publica como
`<namespace>/valhalla` con las etiquetas `3.5.1`, `latest` y `sha-<commit>`. Corre al hacer push
a `main` cuando cambian el `Dockerfile` o el workflow, y a mano desde **Actions → Publicar
imagen en Docker Hub → Run workflow**.

Requiere en GitHub (Settings → Secrets and variables → Actions):

- Secrets `DOCKERHUB_USERNAME` y `DOCKERHUB_TOKEN` (token de acceso de Docker Hub con permiso
  de escritura).
- Variable `DOCKERHUB_NAMESPACE` (opcional): usuario u organización de Docker Hub; si falta, se
  usa `DOCKERHUB_USERNAME`.

Si el repositorio de Docker Hub queda privado, el Swarm debe poder autenticarse: registrar
Docker Hub en Portainer (**Registries**) antes de desplegar.

## Verificación

Desde el servidor de HesOne (no desde la VM), para probar el camino completo:

```sh
URL=https://rutas.devops.hesegoingenieria.com USUARIO=hesone CLAVE='...' ./scripts/verificar.sh
```

Debe mostrar `3.5.1` en `/status` y una matriz 2×2 con tiempos y distancias.
Sin credenciales, o con credenciales erradas, Traefik debe responder `401`; cualquier otra
ruta debe responder `404`.

## Actualizar el mapa (una vez por trimestre)

Geofabrik publica un mapa nuevo cada día; con actualizarlo cada tres meses basta.

1. En Portainer, editar el stack `valhalla` y poner `VALHALLA_FORCE_REBUILD=True` → **Update the stack**.
2. Seguir los logs hasta que termine la construcción (unos 12 minutos; el servicio no responde
   mientras tanto).
3. Volver a `VALHALLA_FORCE_REBUILD=False` y **Update the stack**. Si se queda en `True`, el
   mapa se reconstruye en cada reinicio.
4. Correr `scripts/verificar.sh`.

## Límites y consumo

- Datos: unos 1,3 GB en el volumen (330 MB el pbf + 439 MB los tiles). RAM en uso normal:
  unos 734 MB; el límite del servicio es 3 GB para cubrir la construcción.
- Límites del motor (`service_limits.auto` en `valhalla.json`): `max_locations 100`,
  `max_matrix_location_pairs 250000` y **`max_matrix_distance 400000` (400 km)**: una matriz con
  puntos a más de 400 km entre sí se rechaza.
- Nota: `docs/montar.md` dice revisar `service_limits.matrix`, pero esa clave no existe; los
  límites están en `service_limits.auto`.
