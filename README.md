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
5. Pulsa **Play** en Studio. Verás en la consola `[Server][Info] Iniciando Robloxdamian v0.1.0`.

A partir de ahí, cada archivo que guardes en `src/` se aplica al instante en Studio.

## Estructura

```
src/
  shared/            Código común (Config, Logger, utilidades puras)
  server/            Scripts del servidor (init.server.luau + services/)
  client/            Scripts del cliente (init.client.luau + controllers/)
tests/               Tests con Lune (lógica pura)
scripts/check.ps1    Chequeo completo: formato, lint, tipos, build y tests
default.project.json Mapa carpeta -> jerarquía de Roblox
rokit.toml           Versiones fijadas del toolchain
```

## Comandos

```powershell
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

## Nota sobre OneDrive

La carpeta está dentro de OneDrive. Funciona, pero la sincronización puede bloquear archivos
mientras Rojo escribe y ensuciar el historial de Git. Si notas bloqueos, mueve el proyecto a
`C:\dev\Robloxdamian` (fuera de OneDrive) y sigue usando VS Code igual.
