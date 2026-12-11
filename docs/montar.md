# Servidor de rutas de HesOne (Valhalla) — cómo se monta

Lo que hay que tener, en corto:

- Una máquina Linux con Docker y Docker Compose. Medido en la nuestra: 4 vCPU, 8 GB RAM,
  75 GB de disco. Para el uso de HesOne alcanza con **2 vCPU, 4 GB de RAM y 20 GB de disco**.
- Salida a internet la primera vez, para bajar el mapa de Colombia (330 MB).
- Un proxy delante (Caddy, nginx o el balanceador de ustedes) que publique el puerto 8002
  detrás de autenticación y limite las rutas a `/status`, `/route` y `/sources_to_targets`.

## Pasos

```sh
# 1. carpeta de trabajo
sudo mkdir -p /opt/routing && cd /opt/routing

# 2. copiar docker-compose.yml y arrancar (la primera vez descarga el mapa y construye los tiles)
sudo docker compose up -d

# 3. seguir la construcción: termina cuando aparece "INFO: Routing tiles exist and no need to rebuild."
sudo docker compose logs -f
```

La construcción de los tiles de Colombia tomó **12 minutos** en nuestra máquina
(5-sep-2026, 00:26 a 00:38 UTC). El servicio queda respondiendo en `127.0.0.1:8002`.

Para rehacer los tiles con un mapa nuevo (una vez al trimestre es suficiente):

```sh
# borrar el pbf y los tiles, poner force_rebuild: "True" y volver a arrancar
sudo docker compose down
sudo rm -rf valhalla-data/valhalla_tiles valhalla-data/valhalla_tiles.tar
sudo sed -i 's/force_rebuild: "False"/force_rebuild: "True"/' docker-compose.yml
sudo docker compose up -d
```

## Qué versión y qué mapa son

- Imagen `ghcr.io/gis-ops/docker-valhalla/valhalla`. La nuestra está en `latest`, que reporta
  **Valhalla 3.5.1**. Recomendamos fijar la etiqueta `3.5.1` (o el digest) en el compose para
  que un despliegue no cambie de versión solo.
- Mapa: `https://download.geofabrik.de/south-america/colombia-latest.osm.pbf` (OpenStreetMap),
  descargado el **5-sep-2026 00:26 UTC**. sha256 del archivo que se usó:
  `0b3a8cabbf9e3f1edff5bade8ab57236d22c9e8fd88d7d7838f378b155c2c5ac`.
  Geofabrik publica un archivo nuevo todos los días, así que la descarga de hoy no da el mismo
  hash: da un mapa más reciente, que es lo recomendable para el traslado.
- Configuración generada por la imagen: `valhalla-data/valhalla.json`. Va adjunta como
  referencia; la imagen la reescribe en cada arranque. Los límites que trae: `auto` con
  `max_locations 100`, `max_matrix_location_pairs 250.000`.
- Los datos ocupan 1,3 GB (330 MB el pbf + 439 MB los tiles); el contenedor usa 734 MB de RAM.

## Publicarlo con autenticación

Mientras no haya un servidor propio de Hesego, el nuestro se publica con Caddy y autenticación
básica. El fragmento está en `Caddyfile-fragmento.txt`: solo abre tres rutas y devuelve 404 en
el resto. Si Hesego lo va a usar solo desde su Odoo, es mejor **no publicarlo a internet** y
dejarlo en la red interna, o filtrar por IP en el firewall: el motor no tiene autenticación
propia.

## Verificación

```sh
URL=http://127.0.0.1:8002 USUARIO=... CLAVE=... ./verificar.sh
```

Debe responder `3.5.1` en `/status` y devolver una matriz de 2×2 con tiempos y distancias.
Si `/status` responde pero la matriz no, revise `service_limits.matrix` en `valhalla.json`.

## Acompañamiento

Una hora con TIC para montarlo en su infraestructura y dejar la verificación en verde. La
fecha la acordamos esta semana.
