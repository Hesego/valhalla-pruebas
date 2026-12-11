# CLAUDE.md — Servidor de rutas de HesOne (Valhalla)

Contexto para trabajar este repositorio con Claude Code. Responde y escribe en **español**.

## Qué es este proyecto

Paquete para desplegar **Valhalla**, un motor de rutas de código abierto que usa el mapa de
Colombia de OpenStreetMap (Geofabrik). Lo consume **HesOne**, la app de Hesego Ingeniería
S.A.S. integrada con Odoo, en tres endpoints:

- `/status`: salud y versión (debe responder `3.5.1`)
- `/route`: ruta entre dos puntos
- `/sources_to_targets`: matriz de tiempos y distancias, usada para planear recorridos

El paquete original lo entregó el proveedor. Hoy el servicio corre en una máquina suya con
Docker Compose y Caddy. **El objetivo es moverlo a la infraestructura de Hesego.**

- Repositorio: `https://github.com/Hesego/valhalla-pruebas` (rama `main`)
- Copia local en Windows, dentro de OneDrive:
  `C:\Users\emvaron\OneDrive - Hesego Ingeniería\Documentos\projects\paquete-valhalla-para-tic\02-paquete-para-tic`
- Terminal: PowerShell. Usa comandos de PowerShell, no de bash, para todo lo que corra en local.

## Infraestructura destino

- VM Linux en el tenant de Azure de Hesego, con **Docker Swarm**, administrada con
  **Portainer CE 2.45** (`portainer.devops.hesegoingenieria.com`).
- **HesOne NO corre en esa VM.** Llega al servicio por internet a través de Traefik, con
  HTTPS y autenticación básica.
- En el mismo Swarm corren otros stacks: facturacion, glpi, mysql, postgres, n8n, passbolt,
  traefik, uptimekuma, terraformars, ntfy, monitor, app-sst-hesego, etc.
  **No se deben tocar.**

### Convenciones de los stacks existentes (seguirlas siempre)

Tomadas del stack `facturacion`, que ya funciona:

- Compose `version: "3.7"`, desplegado como **stack de Swarm** desde Portainer
  (Stacks → Add stack), con variables definidas en Portainer.
- Red compartida externa **`hesegonet`**:
  ```yaml
  networks:
    hesegonet:
      name: hesegonet
      external: true
  ```
- Los servicios se resuelven por nombre corto en `hesegonet`, así que cada stack les pone
  un **prefijo** (facturación usa `fact-`). Aquí el prefijo es **`rutas-`**.
- Todo va en `deploy:` con `mode: replicated`, `replicas: 1`,
  `placement.constraints: [node.role == manager]` y `resources.limits` (cpus y memory).
- Traefik se configura con labels bajo `deploy.labels`:
  - `traefik.enable=true`
  - `traefik.http.routers.<nombre>.rule=Host(\`xxx.devops.hesegoingenieria.com\`)`
  - `traefik.http.services.<nombre>.loadbalancer.server.port=<puerto>`
  - `traefik.http.routers.<nombre>.service=<nombre>`
  - `traefik.http.routers.<nombre>.tls.certresolver=letsencryptresolver`
  - `traefik.http.routers.<nombre>.entrypoints=websecure`
  - `traefik.http.routers.<nombre>.tls=true`
- Volúmenes con nombre explícito (`name:`) y el prefijo del stack.
- Montajes de solo lectura `/etc/timezone` y `/etc/localtime`.
- Las imágenes propias se publican en Docker Hub con `${DOCKERHUB_NAMESPACE}/...`, mediante
  `.github/workflows/docker-publish.yml`.

### Qué NO usar en Swarm

- `container_name` y `restart` se ignoran. Se usa `deploy.restart_policy`.
- `ports: "127.0.0.1:8002:8002"` no sirve, porque Swarm no publica en una IP concreta.
  **No se publica ningún puerto**: la entrada es solo por Traefik.
- `build:` no se usa: Swarm solo despliega imágenes ya publicadas.
- Rutas relativas (`./valhalla-data`): usar un volumen con nombre.

## Estructura del repositorio

| Archivo | Qué es |
|---|---|
| `docker-compose.yml` | Stack de Swarm para Portainer (el que se despliega) |
| `README.md` | Despliegue, variables, verificación y actualización del mapa |
| `Dockerfile` | Imagen propia: capa delgada sobre `ghcr.io/gis-ops/docker-valhalla/valhalla:3.5.1` |
| `.github/workflows/docker-publish.yml` | Publica `${DOCKERHUB_NAMESPACE}/valhalla` (`3.5.1`, `latest`, `sha-…`) |
| `scripts/verificar.sh` | Prueba `/status` y una matriz 2×2 en Cali |
| `docs/montar.md` | Guía original del proveedor (Compose + Caddy) |
| `docs/docker-compose.original.yml` | Compose original del proveedor (no apto para Swarm) |
| `docs/Caddyfile-fragmento.txt` | Proxy con auth del proveedor; hoy lo reemplaza Traefik |
| `docs/valhalla.json` | Config generada por la imagen; solo referencia, se regenera al arrancar |
| `docs/file_hashes.txt` | sha256 del pbf del 5-sep-2026; solo registro histórico |

## Stack (`docker-compose.yml`)

El contenido de `docker-compose.yml` es el acordado: no cambiarlo salvo que el usuario lo pida.
Puntos clave: servicio `rutas-valhalla`, imagen `${VALHALLA_IMAGE:-ghcr.io/gis-ops/docker-valhalla/valhalla:3.5.1}`,
volumen `rutas_valhalla_data` en `/custom_files`, límites 2 CPU / 3072M, router de Traefik
restringido a `Host(rutas.devops.hesegoingenieria.com)` y a las tres rutas, con el middleware
`rutas-valhalla-auth` (basicauth desde `${VALHALLA_BASIC_AUTH}`).

### Variables de Portainer

- `VALHALLA_BASIC_AUTH`: `usuario:hash-bcrypt`. Se genera en la VM con
  `docker run --rm httpd:2.4-alpine htpasswd -nbB hesone 'LA-CLAVE'`.
  Se pega **tal cual, sin duplicar los `$`**: como viene de una variable, no se vuelve a
  interpretar. Si alguna vez se escribe directo en el YAML, ahí sí cada `$` va como `$$`.
- `VALHALLA_IMAGE` (opcional): la imagen propia `<namespace>/valhalla:3.5.1`; por defecto, la
  del proveedor (gis-ops).
- `VALHALLA_FORCE_REBUILD` (opcional): `True` solo para reconstruir el mapa, y luego volver
  a `False`.

## Tareas pendientes (en orden)

1. [x] Crear `.gitignore` con `valhalla-data/`, `*.osm.pbf` y `.env`.
2. [x] Reorganizar: `docs/` (montar.md, Caddyfile-fragmento.txt, valhalla.json,
       file_hashes.txt, docker-compose.original.yml) y `scripts/verificar.sh`.
3. [x] Reemplazar `docker-compose.yml` por el stack acordado.
4. [x] Escribir `README.md` en español.
5. [x] Imagen propia en Docker Hub: un `Dockerfile` delgado
       (`FROM ghcr.io/gis-ops/docker-valhalla/valhalla:3.5.1` + labels + ENV por defecto) y
       `.github/workflows/docker-publish.yml` con secrets `DOCKERHUB_USERNAME` y
       `DOCKERHUB_TOKEN`, publicando `${DOCKERHUB_NAMESPACE}/valhalla:3.5.1`.
       Mismo patrón que el workflow de facturación.
6. [ ] Commit y push a `main`. **Pedir confirmación antes de hacer push.**

## Verificaciones antes del despliegue (las hace el usuario en la VM)

- `docker node ls`: confirmar que es un solo nodo manager (o en cuál quedará el volumen).
- `free -h` y `df -h`: unos 3 GB de RAM libres para construir el mapa y unos 3 GB de disco.
- Que el DNS de `rutas.devops.hesegoingenieria.com` resuelva a la VM (¿hay comodín `*.devops`?).
- Comprobado el 11-dic-2026: `ghcr.io/valhalla/valhalla-scripted` **no tiene** la etiqueta
  `3.5.1` (publica desde la 3.6.0 hasta la 3.9.3). Por eso la base es
  `ghcr.io/gis-ops/docker-valhalla/valhalla:3.5.1`, la que usaba el proveedor.
  Contexto: el repo gis-ops/docker-valhalla se archivó y su código pasó al repo oficial de
  Valhalla. Subir a 3.6+ implicaría cambiar lo que `/status` responde a HesOne.
- Versión de Traefik (v2 o v3), por si se usa el middleware de IP.

## Despliegue y prueba

1. Portainer → Stacks → Add stack → nombre `valhalla` → pegar el compose (o elegir Repository
   apuntando a este repo) → definir las variables → Deploy.
2. Logs: Services → `valhalla_rutas-valhalla`. El primer arranque descarga 330 MB y construye
   los tiles en unos 12 minutos. Termina con "Routing tiles exist and no need to rebuild" o
   con el servidor escuchando en 8002.
3. Prueba **desde el servidor de HesOne**, no desde la VM:
   `URL=https://rutas.devops.hesegoingenieria.com USUARIO=hesone CLAVE=... ./scripts/verificar.sh`
   Debe devolver `3.5.1` y una matriz 2×2.

## Datos útiles

- Recursos medidos por el proveedor: 1,3 GB de datos (330 MB el pbf + 439 MB los tiles) y
  unos 734 MB de RAM en uso normal.
- Límites en `valhalla.json` (`service_limits.auto`): `max_locations 100`,
  `max_matrix_location_pairs 250000`, **`max_matrix_distance 400000` (400 km)**. Una matriz
  con puntos a más de 400 km de distancia se rechaza.
- Error en `montar.md`: dice revisar `service_limits.matrix`, pero esa clave no existe; los
  límites están en `service_limits.auto`.
- El motor no tiene autenticación propia: **nunca exponer el 8002 sin Traefik y basicauth.**

## Reglas

- No escribir contraseñas, hashes reales ni tokens en el repositorio: van en las variables de
  Portainer o en los secrets de GitHub.
- No modificar otros stacks ni la red `hesegonet`.
- Antes de cualquier `git push`, mostrar el diff y pedir confirmación.
