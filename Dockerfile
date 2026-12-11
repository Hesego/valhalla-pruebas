# Imagen del servidor de rutas de HesOne (Valhalla) · Hesego Ingeniería S.A.S.
# Capa delgada sobre la imagen del proveedor: fija la versión y deja los valores por defecto
# con los que se construye el mapa de Colombia. No contiene mapa ni credenciales: el mapa se
# descarga y se construye en el volumen /custom_files al primer arranque.
#
# La imagen oficial ghcr.io/valhalla/valhalla-scripted empieza en la 3.6.0; la 3.5.1 que
# consume HesOne solo existe en ghcr.io/gis-ops/docker-valhalla/valhalla.

ARG VALHALLA_VERSION=3.5.1
FROM ghcr.io/gis-ops/docker-valhalla/valhalla:${VALHALLA_VERSION}

ARG VALHALLA_VERSION=3.5.1

LABEL org.opencontainers.image.title="rutas-valhalla" \
      org.opencontainers.image.description="Servidor de rutas de HesOne (Valhalla ${VALHALLA_VERSION}, mapa de Colombia de OpenStreetMap)" \
      org.opencontainers.image.vendor="Hesego Ingeniería S.A.S." \
      org.opencontainers.image.version="${VALHALLA_VERSION}" \
      org.opencontainers.image.source="https://github.com/Hesego/valhalla-pruebas"

# Valores por defecto; el stack de Portainer puede sobrescribirlos.
ENV tile_urls=https://download.geofabrik.de/south-america/colombia-latest.osm.pbf \
    server_threads=2 \
    force_rebuild=False \
    build_elevation=False \
    build_admins=True \
    build_time_zones=True \
    serve_tiles=True \
    use_tiles_ignore_pbf=False
