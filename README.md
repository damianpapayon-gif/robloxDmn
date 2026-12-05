# Robloxdamian

Proyecto de Roblox con flujo de trabajo profesional: código en VS Code, sincronización con
Roblox Studio mediante Rojo, tipos estrictos, lint, formato y tests automatizados.

## Herramientas instaladas

| Herramienta | Versión | Para qué |
| --- | --- | --- |
| [Rokit](https://github.com/rojo-rbx/rokit) | 1.2.0 | Gestor del toolchain (`rokit.toml`) |
| [Rojo](https://rojo.space) | 7.7.1 | Sincroniza archivos con Studio y genera `.rbxlx` |
| [Wally](https://wally.run) | 0.3.2 | Paquetes/dependencias Luau |
| [Selene](https://kampfkarren.github.io/selene/) | 0.32.0 | Linter |
| [StyLua](https://github.com/JohnnyMorganz/StyLua) | 2.6.0 | Formateador |
| [luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) | 1.70.1 | Tipos y autocompletado |
| [Lune](https://lune-org.github.io/docs) | 0.11.1 | Ejecutar Luau y tests fuera del motor |
| Git | 2.56.1 | Control de versiones (portátil) |
| Node.js | 26 LTS | Utilidades JS (portátil) |

Ubicación: `%USERPROFILE%\.rokit\bin` (herramientas) y `%USERPROFILE%\tools` (git/node).

Extensiones de VS Code: Rojo, Luau LSP, Selene, StyLua.
Plugin de Studio: `%LOCALAPPDATA%\Roblox\Plugins\Rojo.rbxm`.

> Si `rojo` o `stylua` no aparecen en una terminal, ciérrala y ábrela de nuevo
> (el PATH se actualiza al iniciar procesos nuevos).

## Primer arranque

1. Abre esta carpeta en VS Code: `code .`
2. Abre Roblox Studio en un lugar vacío (Baseplate) y guarda una copia local.
3. En VS Code, ejecuta la tarea **Rojo: Serve (sync con Studio)** (`Ctrl+Shift+B` o
   *Terminal → Run Task*).
4. En Studio: pestaña **Plugins** → **Rojo** → **Connect** (`localhost:34872`).
5. Pulsa **Play** en Studio. Verás en la consola `[Server][Info] Iniciando Robloxdamian v0.19.3`.

A partir de ahí, cada archivo que guardes en `src/` se aplica al instante en Studio.

## Prototipo jugable (v0.19.3)

Loop: **picar mineral → vender → comprar picos y mejoras → equipar mascotas → abrir
huevos y fusionar → desbloquear las 6 zonas → renacer al final del mapa**.

- 6 zonas con minerales de distinto valor: 5 $, 15 $, 40 $, 120 $, 400 $ y 1.200 $ por unidad.
- Cada zona tiene 20 minerales con vida propia: **haz clic/tap sobre el bloque** para
  picarlo. Reaparecen a los 6 s. El pico de madera tarda 3 golpes en la zona 1.
- **Tienda de picos (kiosco turquesa o tecla P)**: 3 picos por zona, cada uno más
  poderoso y caro que el anterior. Comprar un pico lo equipa al momento.
- **Pad verde (VENDER) en cada zona**: vende todo el mineral; cada zona paga su valor y se aplica
  el multiplicador de rebirth.
- **Campamento-cueva**: es una caverna circular e irregular antes de la Cantera, más
  pequeña y recogida. El jugador aparece **sentado en uno de los cuatro troncos** que rodean
  la hoguera central, sobre un círculo empedrado; de ahí salen diez caminos radiales, como
  rayos de sol, hacia los diez puestos artesanales. Los muros y la cúpula son roca 3D con
  estalactitas, no paredes pintadas, y la luz es un foco cálido central que deja los rincones
  en penumbra. Cada puesto es un tenderete grande de madera, lona, hierro y latón, con
  mostrador, tejado a dos aguas y su tendero detrás: la tienda general tiene estanterías y
  tarros; la de picos, tres picos, piedras, yunque y timbre; la de mascotas, caseta, cama y
  juguetes; **FUSIÓN** es una máquina de hierro con cámara de cristal, caldera y engranajes;
  logros tiene vitrina de trofeos; diarias y semanales usan tablones de corcho; racha, un
  hogar con llama; evento, una piñata; y atajos, un portal entre pilares. Los puestos dejan
  libre el arco sur de la bóveda para que el túnel a la Cantera nunca quede tapado. Entre
  los tenderetes hay barriles de madera con duelas y aros, barriles de residuos con válvula
  y trébol de radiación, cajas de madera con esquinas metálicas, cajas de metal remachadas,
  picos y tablones tirados, cubos y sacos: todo desgastado y coherente con una mina, sin
  bolitas de neón ni plástico de colores. Sin carteles flotantes, pósters, grafitis ni pads
  verdes en la cueva.
- **Monumento de rebirth al final del mapa**: está en la zona 6 (Estelar), al fondo del
  camino. Exige tener **todas las zonas desbloqueadas** y el cash de rebirth. Reinicia
  cash y mochila a cambio de +0.5x de venta permanente; zonas, mascotas y picos se
  conservan.
- **Compuertas**: el campamento y cada zona tienen una compuerta al fondo que oculta la
  siguiente. Si está bloqueada, se compra con cash desde su pad; después se cruza
  **caminando**, sin teletransportes. La cortina de neón se atraviesa y el servidor
  comprueba el desbloqueo al otro lado.
- **Atajos (botón ATAJOS, tecla Z o pad violeta del campamento)**: abre una lista para
  viajar al campamento o a cualquier zona ya desbloqueada sin recorrer el mapa.
- **Pad BASE** en todas las zonas (1-6): vuelve al campamento sin recorrer todo el mapa.
  Cada zona tiene además su **pad VENDER** para vaciar la mochila sin retroceder.
- HUD con cash, mineral/capacidad, nivel, rebirth, mascota, pico, racha, evento, semanal y avisos.
- **Efectos**: chispas al picar/vender/mejorar, "+cash" flotante, sonidos y aviso de
  rebirth (se puede apagar en `Config.Fx`).
- Todo autoritativo en el servidor: el cliente solo pinta el estado y envía clics de compra.
- **Datos persistentes** con ProfileStore: cash, nivel, rebirths, mejoras, mascotas,
  niveles y copias de fusión, picos comprados y equipados, logros, misiones diarias y
  semanales, racha, zonas desbloqueadas y estadísticas se guardan automáticamente
  (sesión bloqueada, reintentos y guardado al salir).

### Mundo visual

El mundo se genera por código en `WorldService.luau`, sin depender de un mapa hecho en
Studio. Hay **siete celdas alineadas en línea recta**: primero el campamento de tiendas y
después las seis zonas mineras. Todas están separadas por muros de cañón: desde el
campamento no se ve la Cantera, desde la Cantera no se ve la Cueva, y así con todas. La
forma normal de avanzar es cruzar caminando la compuerta del fondo de cada celda; el menú
de atajos sirve para volver rápido a zonas que ya desbloqueaste.

- Empiezas en el **campamento-cueva**, una caverna circular más pequeña que una plaza: al
  aparecer te sientas en un tronco al azar junto a la hoguera. Alrededor hay diez puestos
  artesanales unidos por caminos de piedra radiales. No contiene minerales ni el monumento
  de rebirth. La bóveda de roca con estalactitas cierra el techo y la luz cálida central deja
  las esquinas en penumbra.
- Al cruzar su compuerta **caminando** llegas a la **Cantera (zona 1)**, que ya es solo
  minería: 20 minerales y los pads de VENDER/BASE. Las zonas 2-6 siguen el mismo patrón.
  La **zona 6 (Estelar)** guarda el monumento de rebirth al final del camino.
- Cada zona tiene **20 minerales** colocados al azar lejos de paredes, del camino central
  y de los pads. Al romper uno, reaparece a los pocos segundos en otro punto cercano,
  también libre y sin bloquear el paso.
- Todas las celdas tienen **techo**, así que el cielo no se ve desde dentro; las farolas y
  la iluminación ambiental mantienen el interior visible sin iluminar hasta los rincones.
- La compuerta tiene un **muro alto, un arco de neón y una cortina opaca**: la celda
  siguiente queda tapada hasta que la cruzas caminando. La compuerta del campamento se
  cruza directamente, **sin pad ni texto flotante**. Si tu zona está bloqueada, muestra su
  coste en un cartel físico y te devuelve a la entrada.
- El botón **ATAJOS [Z]** (o el pad violeta del campamento) permite viajar al campamento
  o a cualquier zona desbloqueada. Es el único teletransporte del mapa: el recorrido
  normal siempre se hace caminando.
- Todas las zonas (1-6) incluyen un **pad BASE** para volver al campamento y un **pad
  VENDER** para vaciar la mochila sin tener que retroceder.

| Zona | Tema visual | Mineral | Vida del bloque |
| --- | --- | --- | --- |
| Cantera | Pradera con hierba, flores, mina vieja y vagoneta | 5 $ | 3 |
| Cueva | Estalactitas, hongos luminosos, charcas y huesos | 15 $ | 8 |
| Volcán | Charcas de lava elevadas, picos de magma y cascada | 40 $ | 20 |
| Cristal | Laguna congelada, carámbanos, nieve y cristales | 120 $ | 50 |
| Abismo | Rocas encadenadas, sima, puente roto y vacío | 400 $ | 120 |
| Estelar | Orbes sobre pedestales, telescopio y mapas | 1.200 $ | 300 |

Cada zona tiene suelo propio, paredes de cañón, techo, bordes metálicos, carteles, farolas,
decoración temática, partículas y luces. La iluminación global (atmósfera, bloom y corrección de
color) también se configura desde código. Las piedras y los minerales ya no son cubos de
neón: cada zona usa su propia roca y sus cristales de cristal, y hay **cinco siluetas
irregulares por zona** (veta, geoda, torre, derrumbe y cristalada) que rotan al reaparecer,
así que una misma zona nunca parece clonada. En el Volcán son bloques de basalto negro con
grietas naranjas y esquirlas rojas y naranjas; en Cristal, hielo translúcido; en Abismo y
Estelar, cristales violetas y azules. Los minerales conservan la vida, el clic y la barra de
progreso, pero ahora la roca base es irregular y los cristales son piezas alargadas de
vidrio con brillo suave, recolocadas en un punto válido cercano al reaparecer.

### Tienda de mejoras

Panel con tres mejoras comprables; el servidor valida el cash y aplica el efecto.

| Mejora | Efecto | Coste inicial | Escalado |
| --- | --- | --- | --- |
| Mochila | +10 de capacidad por nivel | 150 $ | x2 |
| Velocidad | +2 de WalkSpeed por nivel (máx. 10) | 250 $ | x1.8 |
| Auto-minado | +1 mineral de tu mejor zona por nivel cada 8 s (máx. 10) | 1.000 $ | x2.2 |

El auto-minado respeta la capacidad de la mochila y se detiene cuando está llena.
Los niveles comprados se mantienen al renacer.

### Tienda de picos

Cada zona tiene su propia familia de tres picos. Los picos de una zona solo se pueden
comprar cuando esa zona está desbloqueada, y cada uno es más potente y más caro que el
anterior. El pico comprado se equipa automáticamente; desde el panel también puedes
volver a equipar cualquiera que ya tengas (o el pico de madera inicial).

| Zona | Pico 1 | Pico 2 | Pico 3 |
| --- | --- | --- | --- |
| Cantera | Piedra · 1 daño, 0.25 s · 150 $ | Hierro · 2 daño · 900 $ | Acero · 3 daño (1 golpe) · 3.000 $ |
| Cueva | Cobre · 4 daño · 3.500 $ | Bronce · 6 daño · 14.000 $ | Obsidiana · 8 daño · 50.000 $ |
| Volcán | Magma · 10 daño · 60.000 $ | Basalto · 15 daño · 250.000 $ | Fuego · 20 daño · 900.000 $ |
| Cristal | Hielo · 25 daño · 1,2 M | Glacial · 38 daño · 5 M | Diamante · 50 daño · 18 M |
| Abismo | Vacío · 60 daño · 25 M | Abisal · 90 daño · 100 M | Sombras · 120 daño · 350 M |
| Estelar | Meteorito · 150 daño · 500 M | Cometa · 225 daño · 2.000 M | Supernova · 300 daño · 7.000 M |

El primer pico de cada zona mantiene el daño del anterior pero reduce el tiempo entre
golpes; el segundo conserva esa cadencia y sube el daño; el tercero rompe el bloque de
esa zona en un solo golpe. La vida del mineral sube con la zona, así que un pico antiguo
sigue funcionando pero tarda más.

### Mascotas

Se compran con cash y multiplican el valor de venta de todo el mineral. Solo se puede
llevar una equipada a la vez; el multiplicador se combina con el de rebirth.

| Mascota | Rareza | Multiplicador | Coste |
| --- | --- | --- | --- |
| Perro | Común | x1.25 | 5.000 $ |
| Gato | Raro | x1.5 | 25.000 $ |
| Dragón | Épico | x2 | 150.000 $ |
| Fénix | Legendario | x3 | 1.000.000 $ |
| Unicornio | Limitado | x2.5 | 500.000 $ |

- Al comprar la primera mascota se equipa automáticamente.
- En el panel puedes **equipar**, **quitar** o comprar otra; el servidor valida todo.
- Las mascotas compradas y la equipada se guardan en el perfil.
- El **Unicornio** solo aparece en la tienda durante su evento; si lo compras, se queda
  para siempre en tu inventario.

### Huevos y fusión

Los huevos se abren con cash y entregan una mascota al azar según sus probabilidades.
Las copias repetidas se fusionan para subir el nivel de esa mascota y aumentar su
multiplicador de venta. Panel con el **kiosco amarillo (HUEVOS)** o la tecla **H**.

| Huevo | Coste | Recompensas |
| --- | --- | --- |
| Huevo común | 25.000 $ | Perro 60 % · Gato 40 % |
| Huevo raro | 250.000 $ | Gato 55 % · Dragón 35 % · Fénix 10 % |

- La primera mascota que consigues se equipa automáticamente.
- Cada mascota guarda sus **copias totales** y su **nivel de fusión** en el perfil.
- Con **3 copias** (la base + 2 repetidas) subes un nivel; se conserva la copia base.
- Nivel máximo **3**: el multiplicador de la mascota pasa a x1,5 en el nivel 2 y x2
  en el nivel 3 (bonus configurable en `Config.PetFusion`).
- La fusión solo gasta copias repetidas: no pierdes la mascota ni su equipamiento.
- El panel muestra las probabilidades, las copias que tienes y las que faltan.

### Logros

Se completan automáticamente, pagan su recompensa en cash y quedan guardados en el
perfil. Se consultan con el **kiosco dorado (LOGROS)** o la tecla **L**.

| Logro | Requisito | Recompensa |
| --- | --- | --- |
| Primer golpe | Mina 1 mineral | 100 $ |
| Minero | Mina 100 minerales | 2.000 $ |
| Vendedor | Vende 1.000 minerales | 10.000 $ |
| Empresario | Gana 100.000 $ vendiendo | 20.000 $ |
| Explorador | Desbloquea 3 zonas | 5.000 $ |
| Renacido | Haz tu primer rebirth | 25.000 $ |
| Coleccionista | Consigue 3 mascotas | 50.000 $ |

El panel muestra el progreso actual y marca en verde los completados.

### Misiones diarias

Cada día (UTC) se eligen **3 misiones** de un pool de 8, de forma determinista: todos
los jugadores ven las mismas. El progreso se reinicia al cambiar el día y las
recompensas se reclaman manualmente desde el panel (**kiosco celeste** o tecla **K**).

| Misión | Objetivo | Recompensa |
| --- | --- | --- |
| Picar piedra | Mina 25 minerales | 500 $ |
| Turno completo | Mina 100 minerales | 2.500 $ |
| Buen viaje | Vende 50 minerales | 1.000 $ |
| Mayorista | Vende 250 minerales | 5.000 $ |
| Caja del día | Gana 5.000 $ vendiendo | 1.500 $ |
| Gran jornada | Gana 25.000 $ vendiendo | 6.000 $ |
| Nuevo comienzo | Haz un rebirth hoy | 8.000 $ |
| Ruta nueva | Desbloquea una zona hoy | 3.000 $ |

El progreso diario se guarda en el perfil y solo se reinicia cuando cambia el día.

### Misiones semanales

Cada lunes (UTC) se eligen **3 retos** de un pool de 8, iguales para todos los
jugadores. Son objetivos más largos y pagan recompensas mucho mayores. Se reclaman
desde el panel (**kiosco violeta** o tecla **Y**).

| Misión | Objetivo | Recompensa |
| --- | --- | --- |
| Minero semanal | Mina 1.000 minerales | 50.000 $ |
| Turno épico | Mina 3.000 minerales | 120.000 $ |
| Mayorista semanal | Vende 2.000 minerales | 75.000 $ |
| Rey del mercado | Vende 5.000 minerales | 200.000 $ |
| Caja fuerte | Gana 250.000 $ vendiendo | 100.000 $ |
| Magnate | Gana 1.000.000 $ vendiendo | 300.000 $ |
| Renacer x3 | Haz 3 rebirths esta semana | 150.000 $ |
| Cartógrafo | Desbloquea 2 zonas esta semana | 120.000 $ |

El panel muestra la cuenta atrás hasta el próximo lunes y el progreso de cada reto.

### Racha diaria

Cada día que entras (UTC) la racha sube un día y se paga una recompensa automática.
Si pasas un día sin entrar, la racha vuelve a 1; el récord se conserva.

| Día | Recompensa |
| --- | --- |
| 1 | 500 $ |
| 2 | 1.000 $ |
| 3 | 2.000 $ |
| 4 | 3.500 $ |
| 5 | 6.000 $ |
| 6 | 10.000 $ |
| 7 | 20.000 $ |

Al llegar al día 8 el ciclo vuelve al premio del día 1. El panel (**kiosco naranja** o
tecla **R**) muestra la racha actual, el récord y los premios del ciclo.

### Eventos temporales

Cada día (UTC) hay un evento activo, igual para todos los servidores. El panel
(**kiosco rojo** o tecla **T**) muestra el bonus y una cuenta atrás hasta el siguiente.

| Evento | Efecto |
| --- | --- |
| Fiebre del oro | Las ventas pagan x2 |
| Veta rica | Minar da el doble de mineral |
| Unicornio salvaje | El Unicornio aparece en la tienda de mascotas |
| Día tranquilo | Sin bonus (buen momento para renacer) |

Los eventos no se guardan en el perfil: se calculan a partir del día UTC. La mascota
limitada que compres sí se guarda y se puede equipar después.

### Efectos y sonido

Los efectos se crean desde el servidor para que los vean todos los jugadores:
chispas al minar, vender, mejorar o desbloquear una zona; texto flotante con la
ganancia; sonidos con una pequeña variación de tono; y explosión morada al renacer.
El mundo añade además partículas ambientales en cristales, compuertas y el monumento.

- Se desactivan con `Config.Fx.Enabled = false`.
- Los audios se cambian en `Config.Fx.Sounds`. Por defecto usa sonidos incluidos en el
  cliente de Roblox (`rbxasset://sounds/...`); sustitúyelos por `rbxassetid://...` con
  tus propios audios cuando los subas.

### Persistencia: Studio vs juego publicado

- En Studio se usa `ProfileStore.Mock` (`Config.Data.UseMockInStudio = true`): los datos
  viven en memoria del servidor y se pierden al parar el playtest, pero cash/nivel se
  mantienen si sales y vuelves a entrar sin cerrar el servidor.
- Para probar guardado real en Studio: activa **Game Settings → Security → Enable Studio
  Access to API Services** y pon `UseMockInStudio = false`.
- En el juego publicado siempre usa el DataStore real.

### Probar sin plugin (lo más rápido)

Abre `build/game.rbxlx` con doble clic (o *File → Open* en Studio) y pulsa **Play**.
Ese archivo es el juego completo compilado.

### Probar con sync en vivo

1. `Ctrl+Shift+B` → **Rojo: Serve**.
2. En Studio: Plugins → Rojo → **Connect**.
3. **Play**.

### Publicar en Roblox

1. Abre `build/game.rbxlx` en Studio.
2. **Archivo → Publicar en Roblox como...** y elige (o crea) la experiencia.
3. En **Game Settings → Security**, activa **Enable Studio Access to API Services**
   para que el DataStore real funcione.
4. Publica y prueba desde la página del juego en Roblox.

## Siguientes pasos sugeridos

1. **Huevos de evento y pity**: huevos limitados y garantía tras varias tiradas sin rara.
2. **Logros de prestigio**: recompensas permanentes por hitos muy altos.
3. **Mundo**: más decoración, sonido ambiental y efectos de clima por zona.
4. **Balance**: curvas de precio/coste en `Config.Economy`, `Config.Shop`, `Config.Pets`, `Config.Eggs` y `Config.Rebirth`.
5. **Analytics**: registrar sesiones/ingresos con algodev o GameAnalytics.

## Estructura

```
src/
  shared/            Config · Economy · Eggs · Fusion · Pets · Achievements · Dailies · Weeklies · Streaks · Events · PlayerData · Remotes · Types
  server/            init.server.luau + services/ (Fx, Data, Player, Economy, World)
  client/            init.client.luau + controllers/ (Hud, Shop, Pet, Egg, Achievement, Daily, Weekly, Streak, Event)
tests/               Tests con Lune (lógica pura)
scripts/check.ps1    Chequeo completo: formato, lint, tipos, build y tests
default.project.json Mapa carpeta -> jerarquía de Roblox
rokit.toml           Versiones fijadas del toolchain
wally.toml           Dependencias (ProfileStore en ServerPackages/)
```

## Comandos

```powershell
wally install         # instalar/actualizar dependencias
rojo serve            # sincronizar con Studio
rojo build -o build/game.rbxlx
rojo sourcemap -o sourcemap.json
stylua src tests      # formatear
selene src            # lint
lune run tests/run    # tests
powershell -File scripts/check.ps1   # todo lo anterior de golpe
```

## Convenciones

- Todo el código en `src/`, nunca editar scripts dentro de Studio (Rojo los sobrescribe).
- `--!strict` en todos los módulos. Evita `any` salvo en fronteras (remotes, datos externos).
- Servidor autoritativo: el cliente solo pide, el servidor valida y decide.
- Cada servicio del servidor: `src/server/services/Nombre.luau` con `name` y `start()`.
- Cada controlador del cliente: `src/client/controllers/Nombre.luau` con `name` y `start()`.
- Módulos compartidos: sin `game:GetService` para poder testearlos con Lune.
- Antes de commitear: `scripts/check.ps1` en verde.

## Ubicación del proyecto

Vive en `C:\dev\Robloxdamian` (fuera de OneDrive) para evitar bloqueos de sincronización
mientras Wally y Rojo escriben archivos. En el escritorio hay un acceso directo
`Robloxdamian`.

El historial está en Git local. Para tener copia de seguridad remota, crea un repo privado
en GitHub y añádelo como remoto:

```powershell
git remote add origin https://github.com/TU_USUARIO/robloxdamian.git
git push -u origin main
```
