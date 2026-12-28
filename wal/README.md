# wal — Wallpaper & Color System (Lucid / matugen con soporte pywal)

Sistema de wallpapers y picker **rofi**, integrado con el sistema de temas de
Lucid: la paleta activa se lee de `~/.cache/quickshell/matugen.json` (la
escribe matugen, `apply-theme.sh` o pywal).

- Selección de wallpaper vía **rofi** (picker grid con iconos).
- El tema de rofi usa los roles Material de la paleta activa (`surface`,
  `primary`, `on_surface`, etc.), por lo que acompaña a matugen en oscuro/claro.
  Se recarga en cada apertura del picker.
- **Rotación automática** de wallpapers con temporizador visible en el picker;
  el daemon lo arranca el `exec` de Hyprland (`--auto`).
- pywal16 sigue soportado como tema (`~/.cache/current_theme` = `pywal`); en ese
  caso se mantienen el watcher y los extras de pywal.

## Requisitos

- `rofi` ≥ 2.0
- `awww` (daemon de wallpapers animados)
- Hyprland + `hyprctl`, `hyprctl` para recargas
- `jq` (para leer la paleta JSON activa)
- `pywal16` (binario: `/usr/bin/wal`) solo si se usa el tema `pywal`
- Opcionales: `mpvpaper`, `ffmpeg`, `magick`/`convert`, `notify-send`, `kitty`,
  `fastfetch`, `btop`, `cava`, `socat`

## Uso

### Picker de wallpaper

```bash
bin/wallpaper_picker.sh          # picker de wallpaper (grid con iconos)
~/.config/wal/bin/wallpaper_picker.sh --simple   # picker simple
```

Dentro del picker:

| Tecla | Acción |
|---|---|
| `Enter` / `MousePrimary` | Aplica el wallpaper seleccionado |
| `f` | Alterna favorito del ítem (sin aplicar) → refresca la lista |
| `t` | Abre el selector de intervalo de rotación → persiste y reabre el picker |
| `Esc` / timeout | Cierra el picker |

El prompt es limpio: `select wallpaper...`.

### Colores del picker

`load_wal_colors` (`lib/colors.sh`) resuelve la paleta en este orden:

1. `~/.cache/quickshell/matugen.json` — paleta activa de Lucid.
2. `~/.cache/wal/colors.json` — compatibilidad pywalfox / matugen.
3. `~/.cache/wal/colors.sh` — pywal16 heredado.
4. Catppuccin Mocha — último recurso.

`lib/theme.sh` consume roles semánticos (no slots ANSI) y se recarga en cada
`build_grid_theme`, así que un cambio de wallpaper/colores se refleja en la
siguiente apertura del picker. Con `~/.cache/current_theme` = `pywal` se exige
`/usr/bin/wal` y se arranca `wal-colors-watcher.sh`; con matugen/temas estáticos
no se requiere pywal.

### Recoloreado en vivo (pywal)

- `wal/bin/wal-colors-watcher.sh` es un singletón por usuario (`flock` sobre
  `WAL_WATCHER_LOCK`) que vigila `~/.cache/wal/sequences` con `inotifywait`.
- Al cambiar `sequences`, emite las secuencias OSC 4 a las terminales `fish` y
  `btop` abiertas bajo `foot` (índices base 0-15), regenera
  `~/.config/fastfetch/config.jsonc` con índices base 0-15 y ejecuta
  `pywalfox update`. Solo actúa cuando `~/.cache/current_theme` es `pywal`.
- `wal/lib/backend.sh` arranca el watcher antes de aplicar el wallpaper
  (`ensure_wal_watcher`) cuando el tema activo es `pywal`, y espera la marca
  `WAL_WATCHER_READY`; falla con aviso si no queda listo a tiempo.
- `fastfetch/gen_fastfetch.sh` escribe la config de forma atómica (temporal +
  `mv`) usando índices de slot 0-15, que es lo único que OSC 4 repinta en
  caliente.

### Flags

| Flag | Acción |
|---|---|
| `--preview` | Abre `imv` tras aplicar (solo imágenes estáticas) |
| `--simple` | Picker de lista simple (sin iconos) |
| `--no-wal` | Omite la ejecución de pywal16 |
| `--kill` | Mata `mpvpaper` (uso legacy; el toggle `Win+Shift+W` usa `toggle_wallpaper.sh`) |
| `--restore` | Restaura el último wallpaper animado |
| `--dry-run` | Muestra qué haría sin aplicar nada |
| `--auto` | Modo **daemon** de rotación automática (sin UI; lo lanza el `exec` de Hyprland) |

### Toggle del wallpaper animado (`Win+Shift+W`)

- `bin/toggle_wallpaper.sh` pausa o reanuda el vídeo de Lucid (`LiveWall.qml`).
- El estado se guarda en `${XDG_RUNTIME_DIR:-/tmp}/lucid-live-<hash>.paused` con
  `1` (pausado) o `0` (activo); el archivo nunca se borra, solo cambia su
  contenido para que `FileView` detecte cada cambio.
- Pausar detiene `LiveShell` en seco y deja visible el frame estático de `awww`;
  reanudar solo ocurre si no hay ninguna ventana en fullscreen (`hyprctl
  clients -j` + `jq`). No usa los locks heredados de `mpvpaper`. La pausa por
  fullscreen es global: cualquier ventana en fullscreen, en cualquier
  workspace o monitor, mantiene el vídeo quieto.
- Si no hay wallpaper animado activo (o `liveWallpapers` está desactivado), el
  script deja el estado en `0` sin pausar nada.

### Rotación automática

- Intervalos: `No cambiar`, `30 min`, `1 hora`, `2 horas`, `24 horas`.
- Al elegir uno con `t`, se persiste en `~/.cache/wal/auto-rotate.conf`.
- El daemon `--auto` (arrancado desde `~/.config/hypr/hyprland/execs.lua`) gestiona
  el estado inicial: rota de inmediato si la rotación está vencida; si no, o en
  `off`, restaura el último wallpaper una vez.
- Relee `auto-rotate.conf` en cada tick: el intervalo elegido con `t` **aplica
  en caliente**, sin reiniciar nada. Con el intervalo en `off` el daemon sigue
  vivo esperando a que se active; nunca abre rofi.
- El daemon es un singletón (`flock` sobre `/tmp/hypr-wallpaper-auto.lock`),
  aplica un wallpaper aleatorio al vencer el plazo y ante un fallo de
  `apply_wallpaper` reintenta hasta 3 veces (1 s, 2 s, 2 s) antes de volver al
  tick normal. Con
  fullscreen **sí rota**: el vídeo queda pausado (la pausa por fullscreen es
  global, en cualquier workspace/monitor) y el cambio solo actualiza el frame
  estático y la paleta. Con GameMode activo pospone el cambio hasta
  desactivarlo, para no ejecutar `ffmpeg`/colores a mitad de una sesión de juego.
- El lock de aplicación (`WALLPAPER_LOCK`) es reentrante; antes de aplicar se
  espera (acotado) a que `awww` esté listo.
- Cada cambio pasa por `~/.config/hypr/scripts/wallpaper/set-wallpaper.sh`, así
  que además de la imagen se actualizan `current_wallpaper`, `current_mode` y la
  paleta de Lucid (respetando el tema activo y `autoColorMode`).
- `~/.cache/wal/last-rotation-epoch` ancla el próximo cambio entre sesiones.
  Si falta o no es válido se restaura el último wallpaper y se ancla la hora.
- Cancelar el submenú de intervalos (Esc) no modifica la configuración; solo
  `No cambiar` la pone en `off`.
- El picker muestra el temporizador en la barra `-mesg` de rofi solo si la
  rotación está activa (`⏱ HH:MM`, hora del próximo cambio).
- Al arrancar el picker se recarga el intervalo persistido (fix: tras elegir
  intervalo y reabrir, el timer vuelve a mostrarse).

### Favoritos

- Archivo: `~/.cache/wal/favorites` (uno en línea por wallpaper).
- En el picker (`todos` mode): los favoritos van primero y llevan `*` prefix.
- `f` alterna favorito sin aplicar.

## Variables de entorno

| Variable | Default | Descripción |
|---|---|---|
| `WAL_BIN` | `/usr/bin/wal` | Binario de pywal16 (solo tema `pywal`) |
| `WALL_DIR` | `~/Pictures/wallpapers/1440p` (`WALLPAPER_DIR`) | Directorio de wallpapers |
| `WALL_TRANSITION` | `wipe` | Transición: `none\|simple\|fade\|left\|right\|top\|bottom\|wipe\|wave\|grow\|center\|any\|outer\|random` |
| `WALL_TRANSITION_DUR` | `1` | Duración de transición (s) |
| `WALL_TRANSITION_ANGLE` | `45` | Ángulo del barrido en grados (solo `wipe`/`wave`): `0`=derecha→izquierda, `90`=arriba→abajo, `180`=izquierda→derecha, `270`=abajo→arriba, `45`=arriba derecha → abajo izquierda (efecto página) |
| `WALL_TRANSITION_STEP` | `90` | Paso de interpolación por frame (para `wipe`/`wave`: `255`=rasgado nítido, `90`=ligero desenfoque) |
| `WALL_TRANSITION_FPS` | `60` | FPS de la transición (se pasa a awww) |
| `MONITOR` | `*` | Monitor Hyprland |
| `SIMPLE_MODE` | `false` | Picker simple |
| `DO_PREVIEW` | `false` | Preview con imv |
| `SKIP_WAL` | `false` | Omitir pywal16 |
| `KILL_MODE` | `false` | Modo kill mpvpaper |
| `RESTORE_MODE` | `false` | Restaurar último animado |
| `DRY_RUN` | `false` | Modo prueba |
| `AUTO_MODE` | `false` | Rotación automática |
| `AUTO_ROTATE` | `off` | Intervalo: `off`, `30min`, `1h`, `2h`, `24h` (entorno > `wal.conf` > default) |
| `AUTO_ROTATE_FILE` | `~/.cache/wal/auto-rotate.conf` | Archivo persistido del intervalo |
| `AUTO_TICK_SECS` | `30` | Periodo de sondeo del daemon `--auto` (s) |
| `AUTO_QUICK_RETRY_MAX` | `3` | Reintentos rápidos de `apply_wallpaper` antes de volver al tick |
| `LAST_ROTATION_EPOCH_FILE` | `~/.cache/wal/last-rotation-epoch` | Epoch del último cambio |
| `AUTO_DAEMON_LOCK` | `/tmp/hypr-wallpaper-auto.lock` | Lock de singletón del daemon |
| `FAVORITES_FILE` | `~/.cache/wal/favorites` | Archivo de favoritos |
| `WAL_HISTORY` | `~/.cache/wal/wal` | Historial de pywal16 |
| `WAL_CONF` | `~/.config/wal/wal.conf` | Archivo de configuración |
| `FRAME_CACHE` | `~/.cache/wallpaper_frames` | Cache de frames |
| `AWW_BIN` | `/usr/bin/awww` | Daemon awww |
| `AWWW_SOCKET` | `$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY-awww-daemon.sock` | Override del socket de awww |
| `AWWW_READY_TIMEOUT_TICKS` | `50` | Pols de 0.1 s esperando a que awww esté listo |
| `LUCID_SET_WALLPAPER` | `~/.config/hypr/scripts/wallpaper/set-wallpaper.sh` | Script de Lucid que aplica wallpaper y paleta |
| `WAL_COLORS` | `~/.cache/wal/colors.sh` | Paleta de pywal16 (fallback legacy) |
| `WAL_COLORS_JSON` | `~/.cache/wal/colors.json` | Paleta pywalfox (fallback) |
| `LUCID_PALETTE` | `~/.cache/quickshell/matugen.json` | Paleta activa de Lucid (fuente principal) |
| `CURRENT_THEME_FILE` | `~/.cache/current_theme` | Tema activo (`matugen`, `pywal`, estático) |
| `WAL_DIR` | `~/.cache/wal` | Directorio de estado que vigila el watcher |
| `WAL_WATCHER_LOCK` | `${XDG_RUNTIME_DIR:-/tmp}/wal-colors-watcher.lock` | Lock singleton del watcher |
| `WAL_WATCHER_READY` | `${WAL_WATCHER_LOCK}.ready` | Marca de watcher listo (handshake) |
| `WAL_WATCHER_BIN` | `~/.config/wal/bin/wal-colors-watcher.sh` | Binario del watcher de sequences |
| `FASTFETCH_GEN` | `~/.config/fastfetch/gen_fastfetch.sh` | Generador de config de fastfetch |
| `FASTFETCH_CONFIG` | `~/.config/fastfetch/config.jsonc` | Config de fastfetch generada |
| `IMV_BIN` | `imv` | Visualizador |
| `KITTY_CONF` | `~/.cache/wal/colors-kitty.conf` | Conf kitty |

## Config file (`~/.config/wal/wal.conf`)

Formato `CLAVE=valor`. Prioridad: variables de entorno > archivo > defaults.

| Clave | Default | Descripción |
|---|---|---|
| `WALL_DIR` | … | Directorio de wallpapers |
| `WALL_TRANSITION` | `wipe` | Transición (ver tipos válidos en la tabla de variables de entorno) |
| `WALL_TRANSITION_DUR` | `1` | Duración (s) |
| `WALL_TRANSITION_ANGLE` | `45` | Ángulo del barrido (grados; solo `wipe`/`wave`): `0`=derecha→izquierda, `45`=arriba derecha → abajo izquierda (efecto página) |
| `WALL_TRANSITION_STEP` | `90` | Paso de interpolación por frame (para `wipe`/`wave`: `255`=rasgado nítido, `90`=desenfoque suave) |
| `WALL_TRANSITION_FPS` | `60` | FPS de la transición (se pasa a awww) |
| `MONITOR` | `*` | Monitor |
| `WALL_AUTO_ROTATE` | `off` | Intervalo inicial |

## Tests

```bash
bash tests/run_tests.sh
```

- `tests/lib_test.sh` → tests unitarios de librerías.
- `tests/picker_flow_test.sh` → integración del picker con fake rofi.
- `tests/auto_rotate_test.sh` → daemon `--auto` (rotación, arranque, epoch, reintentos y no-UI).
- `tests/extra_test.sh` → gen_fastfetch, watcher, `restore_last_media`, lock reentrante y espera de `awww`.
- `tests/toggle_wallpaper_test.sh` → pausa/reanudación, guard de fullscreen, estáticos y ajuste `liveWallpapers` con `hyprctl` falso.
- `tests/fixtures/rofi` → fake de rofi (inyecta selección vía archivo).
- El runner crea una raíz temporal con `mktemp -d` (respeta `TMPDIR`), aísla
  `HOME` bajo ella y la borra con un `trap` en `EXIT`: la suite no toca la
  config real.
