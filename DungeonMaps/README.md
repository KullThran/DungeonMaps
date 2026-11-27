# Dungeon Maps

**Mapas de mazmorras, bandas y campos de batalla para WoW Forever.** Muestra tu posición
dentro de las instancias en el minimapa, en el mapa del mundo y en el atlas de su ventana.

## Qué hace

- **Mapa del mundo (M):** dentro de una instancia, el mapa del mundo muestra la planta de la
  instancia con los colores reales del juego, piezas unidas sin marcos, y tu flecha del juego.
  - La rueda hace zoom y arrastrar mueve el mapa. El clic derecho vuelve a seguirte.
  - En la esquina superior derecha del mapa, una fila de iconos cuadrados (planta de la
    instancia, mapa del mundo, solo mi planta, atlas y opciones); al pasar el ratón, un tooltip
    dice qué hace cada uno.
- **Minimapa:** dibuja la planta bajo tu posición, a la escala del minimapa, con la flecha del
  minimapa del juego. Funciona con minimapa redondo o cuadrado y con "girar minimapa".
- **Ventana de Dungeon Maps (`/dmaps`):** diseño "Piedra rúnica" (basalto con vetas de ámbar y
  bronce). La primera pestaña es el **atlas**:
  - a la izquierda, el listado de todas las instancias con su miniatura, un buscador y filtros
    (todas, mazmorras, bandas, JcJ); la instancia donde estás lleva la marca "Estás aquí";
  - a la derecha, la galería de miniaturas grandes o el mapa de la instancia elegida, con tu
    flecha, el rastro de tus pasos, rosa de los vientos, escala y las espirales de entrada.
  - Las miniaturas se pintan con las texturas reales del juego (`tools/make_previews.py`).
  - Las demás pestañas son las opciones. El tamaño de la ventana va del 50 al 150 %
    (deslizador de abajo o Ctrl + rueda).
- **Bosses, raros y patrullas:** cada boss en su sitio del mapa (M, minimapa y atlas), con su
  retrato (del modelo de la criatura) en un aro de bronce y el número del encuentro; los raros,
  con su retrato en un borde de raro plateado; los derrotados se ponen grises. Los raros salen con todos sus sitios
  posibles y los que caminan, con su ruta punteada y flechas en el sentido de la marcha.
  - Datos de las instancias clásicas: base abierta de cMaNGOS (classic-db, GPL-3), generados
    con `tools/find_bosses.py`; los nombres de los encuentros salen de DungeonEncounter de Forever.
  - Instancias propias de Forever: al empezar un encuentro se guarda tu posición como la del
    boss (`db.learned`) y se comparte con el grupo al salir de combate (mensaje `B1:`).
  - Se ocultan con el icono de la calavera del mapa M, `/dmaps bosses` o en las opciones
    (bosses, raros y rutas por separado).
- **Atajo de teclado:** en General, un botón para elegir la tecla que abre y cierra las opciones
  (acción `DUNGEONMAPS_OPTIONS` de `Bindings.xml`; también en el menú Teclado del juego, AddOns).
- **Aliados dentro de la instancia:** los miembros del grupo que también usan Dungeon Maps
  aparecen con el color de su clase en el minimapa, el mapa del mundo y el atlas. Cada uno
  comparte su posición calculada con el grupo por mensajes de addon (como mucho una vez por
  segundo). Se puede dejar de ver a los demás o dejar de compartir la tuya en General.
- **Idiomas:** todos los del cliente (enUS, esES, esMX, deDE, frFR, itIT, ptBR, ruRU, koKR,
  zhCN y zhTW), incluidos los nombres de las instancias. En General hay un desplegable para
  usar otro idioma que el del cliente; el cambio se aplica al recargar la interfaz.
- **Bienvenida:** la primera vez que entras al juego con el addon sale una ventana que explica
  cómo te encuentra, dónde mirar y que los del grupo que también lo tengan se ven entre sí.
  Se vuelve a abrir con `/dmaps bienvenida` o desde Acerca de. `/dmaps bienvenida reset` hace que
  vuelva a salir sola tras `/reload`.
- **Versión en el chat:** al entrar sale en el chat la versión instalada. Los que usan
  Dungeon Maps se dicen su versión por mensajes de addon (hermandad y grupo); si alguien tiene
  una más nueva, sale un aviso una vez, y se recuerda al entrar hasta que actualices.
- **Movimiento suave:** la posición y el rumbo se suavizan sin perder precisión.

## Cómo sabe dónde estás

Dentro de las instancias el juego no da coordenadas a los addons, pero el sistema de
navegación sí informa de la distancia al objetivo que sigues. Dungeon Maps sigue por
turnos varios puntos de vuelo, cuya posición conoce, y combina esas distancias con un
filtro de Kalman extendido. La altura se ajusta a las salas que tienes debajo.

Mientras estás en la instancia tu objetivo seguido se sustituye. Al salir se restaura.
Si sigues otra cosa a propósito, el localizador se pone en pausa.

## Opciones

El panel de opciones está en **Opciones del juego (Esc) → AddOns → Dungeon Maps**. También se
abre con `/dmaps opciones`, con el icono del engranaje de la esquina superior derecha del mapa
del mundo y con clic en Dungeon Maps dentro del compartimento de addons del minimapa (el clic
derecho ahí abre el atlas).

## Comandos

| Comando | |
|---|---|
| `/dmaps` | abre o cierra el atlas (la ventana en su pestaña) |
| `/dmaps <nombre>` | abre el mapa de una instancia |
| `/dmaps opciones` | abre el panel de opciones |
| `/dmaps indice` | galería de instancias |
| `/dmaps minimapa` | capa del minimapa sí/no |
| `/dmaps mapa` | planta de la instancia dentro del mapa del mundo sí/no |
| `/dmaps localizar` | localizador sí/no |
| `/dmaps escala 80` | tamaño de la ventana (50-150 %) |
| `/dmaps estado` | diagnóstico |
| `/dmaps modo` | cambia el método de dibujo de las teselas, si se ven mal |
| `/dmaps version` | muestra la versión instalada |
| `/dmaps bienvenida` | vuelve a abrir la bienvenida |

Los comandos también funcionan en inglés: `index`, `minimap`, `worldmap`, `locate`, `scale`,
`status`, `mode`.

En el mapa del atlas: la rueda hace zoom, arrastrar mueve el mapa y el clic derecho lo encaja.
La ventana se mueve arrastrándola desde cualquier sitio fuera del mapa.

## Datos

Los genera `tools/` a partir de los archivos del cliente de WoW Forever publicados en
wago.tools: tablas DB2, WDT, ADT y WMO. Para regenerarlos:

```
python -I tools/extract.py
python -I tools/find_portals.py
python -I tools/build_data.py
python -I tools/make_previews.py
```
