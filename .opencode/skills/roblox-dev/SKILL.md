---
name: Roblox Dev
description: Convenciones y flujo de trabajo para desarrollar este juego de Roblox (Rojo + Luau estricto). Úsala al crear o modificar código del juego, remotes, servicios, controladores, UI, datos o tests.
---

# Desarrollo de este proyecto Roblox

Proyecto sincronizado con Roblox Studio mediante Rojo. El código fuente vive en `src/`;
Studio es solo el visor/runtime. **Nunca** edites scripts dentro de Studio: `rojo serve`
los sobrescribe.

## Flujo obligatorio

1. Edita archivos en `src/` (nunca en `build/` ni en `Packages/`).
2. Formatea y valida antes de dar por terminado un cambio:
   ```powershell
   stylua src tests
   powershell -ExecutionPolicy Bypass -File scripts/check.ps1
   ```
   `check.ps1` corre StyLua, Selene, sourcemap, análisis de tipos estricto, build de Rojo y tests.
3. Si el cambio añade o mueve instancias, regenera `sourcemap.json` (lo hace `check.ps1`).
4. Para probar en el juego: `rojo serve` + botón **Connect** del plugin Rojo en Studio.

## Estructura y patrones

- `src/shared/`: módulos reutilizables. Sin `game:GetService` ni APIs de instancia para que
  puedan testearse con Lune. Datos en `Config.luau`; nada de lógica ahí.
- `src/server/init.server.luau`: arranque. Registra servicios explícitamente en la tabla
  `services`. Cada servicio en `src/server/services/Nombre.luau` expone `name` y `start()`.
- `src/client/init.client.luau`: arranque del cliente. Controladores en
  `src/client/controllers/Nombre.luau`, misma interfaz `name` + `start()`.
- Requiere por instancia: `require(script.Parent.Modulo)`; usa `:WaitForChild()` al cruzar a
  `ReplicatedStorage` desde el cliente.
- Nombres: archivos/módulos en PascalCase, funciones y variables en camelCase, constantes en
  MAYÚSCULAS. Tipos exportados con `export type`.

## Reglas de código

- `--!strict` en la cabecera de cada archivo. Anota parámetros y retornos públicos.
- Nada de variables globales; módulos con `local`.
- Sin `while task.wait()` para lógica de juego: usa eventos (`RunService`, `Touched`,
  `PlayerAdded`) y `task.delay`/`task.spawn` con medida.
- Sin `wait()` (obsoleto): `task.wait()`.
- Nada de `Instance.new` en bucles por frame sin pooling.
- Conexiones: guárdalas y desconéctalas en `Destroying`/limpieza para evitar fugas.

## Seguridad (servidor autoritativo)

- El cliente nunca decide daño, dinero, inventario ni posiciones finales.
- Todo RemoteEvent/RemoteFunction valida: tipo de cada argumento, rango, pertenencia al
  jugador y frecuencia (rate limit).
- Crea remotes desde el servidor en `ReplicatedStorage/Remotes` y espera con `WaitForChild`.
- No confíes en `Humanoid.WalkSpeed` del cliente ni en valores enviados por el jugador.

## Datos y estado

- Configuración global en `src/shared/Config.luau` (congelada).
- Estado por jugador en servicios del servidor; si se persiste, usa DataStore con sesión
  bloqueada (ProfileStore/ProfileService) y maneja fallos con reintentos y `BindToClose`.
- No guardes datos de jugador en el cliente.

## Tests

- Lógica pura (matemáticas, tablas, validaciones, economía) va en `src/shared` y se prueba en
  `tests/` con Lune: `lune run tests/run`.
- Cada test nuevo: añádelo a `tests/run.luau` con el helper `test(nombre, fn)`.

## UI

- Preferible UI construida por código con un módulo de componentes compartido, o `.rbxmx`
  versionados; evita editar UI a mano en Studio sin exportarla al repo.
- Escala responsiva (UIScale/`UDim2` con escala), sin posiciones absolutas en píxeles.

## Errores comunes

- `rojo: command not found` → terminal nueva (PATH) o `%USERPROFILE%\.rokit\bin\rojo.exe`.
- El plugin no conecta → `rojo serve` debe estar corriendo; puerto 34872 libre.
- Cambios no aparecen en Studio → ¿estás en *Play* y conectado al lugar correcto?
- Error de tipos en `require` de un módulo nuevo → regenera `sourcemap.json`.
