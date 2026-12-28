# R6 Ping Booster

[![Pruebas en Windows](https://github.com/ErickPadilla20/r6-ping-booster/actions/workflows/pruebas.yml/badge.svg)](https://github.com/ErickPadilla20/r6-ping-booster/actions/workflows/pruebas.yml)

Optimizador de red para **Rainbow Six Siege** en Windows 10/11. Tiene interfaz gráfica, no hay que instalar nada y **todos los cambios se pueden revertir** con un clic.

Mide tu conexión, te dice dónde está el problema (Wi-Fi, router, proveedor o servidor), aplica los ajustes de red de Windows que más se recomiendan para juegos competitivos, te ayuda a fijar el servidor de R6 con menos ping y **copia la configuración de mouse y gráficos de jugadores profesionales** como Spoit.

> Proyecto independiente, sin relación con Ubisoft ni con los jugadores mencionados. No modifica ni inyecta nada en el juego. El único archivo del juego que toca es `GameSettings.ini` (servidor, sensibilidad, FOV y gráficos), el mismo que el juego guarda cuando cambias opciones en el menú.

---

## Descarga y uso rápido

1. Pulsa **Code → Download ZIP** en esta página y descomprime la carpeta completa.
2. Doble clic en **`Iniciar R6 Ping Booster.bat`** y acepta el permiso de administrador.
3. Sigue las pestañas en orden:
   1. **Diagnóstico**: "Probar mi conexión" y "Medir velocidad de DNS".
   2. **Optimizar**: deja marcadas las recomendadas y pulsa "APLICAR SELECCIONADAS".
   3. **Servidor de R6**: con el juego cerrado, pulsa "MEDIR PING A CADA REGIÓN" y guarda la más baja.
4. Reinicia la PC y abre el juego con el botón **▶ JUGAR R6** (o como siempre) y revisa tu ping en el marcador de la partida.

Si Windows muestra *"Windows protegió su PC"*, haz clic en **Más información → Ejecutar de todas formas**. Sale porque el script no está firmado digitalmente. El código completo está en `R6PingBooster.ps1` para que puedas revisarlo.

---

## Cómo funciona

### Arquitectura

| Archivo | Qué hace |
|---|---|
| `R6PingBooster.ps1` | Toda la app: lógica e interfaz. Es un script de PowerShell 5.1 (ya viene en Windows) que dibuja la ventana con Windows Forms. |
| `Iniciar R6 Ping Booster.bat` | Lanzador. Ejecuta el script con `ExecutionPolicy Bypass` para que no tengas que cambiar la configuración de PowerShell. |
| `LEEME.txt` | Instrucciones cortas para quien descargue la carpeta. |

Al abrirse, el script revisa si tiene permisos de administrador. Si no los tiene, se vuelve a abrir pidiéndolos (UAC), porque casi todos los ajustes de red viven en `HKLM` y en `netsh`.

### Botón JUGAR R6

Arriba a la derecha. Limpia la caché DNS, ofrece cerrar las apps que usan tu internet (OneDrive, torrents…) y abre el juego. Detecta si lo tienes en **Steam** (busca `appmanifest_359550.acf` en tus bibliotecas) o en **Ubisoft Connect** (busca en el registro la instalación cuya carpeta es la de Rainbow Six y usa su ID).

### Recuerda tus ajustes y avisa de versiones nuevas

- Al cerrar guarda el pro elegido, tu DPI y tu perfil de R6 en `%LOCALAPPDATA%\R6PingBooster\ajustes.json`.
- Al abrir revisa `version.txt` en este repositorio; si hay una versión nueva, aparece un aviso arriba que abre esta página.
- Arriba se ve el estado: cuántos cambios hay aplicados y si el modo juego automático está activo.

### Sistema de respaldo

Antes de tocar cualquier valor, la app guarda el **valor original** en:

```
%LOCALAPPDATA%\R6PingBooster\respaldo.json
```

- Solo guarda el original la **primera vez**. Si aplicas las optimizaciones varias veces, el respaldo sigue teniendo tu configuración de antes de usar la app.
- Si un valor de registro no existía, lo anota así, y al restaurar lo **borra** en vez de dejarlo con otro valor.
- El botón **"Restaurar todo como estaba"** recorre el respaldo y regresa cada cosa: registro, DNS por adaptador, plan de energía y opciones de la tarjeta de red.
- Todo lo que hace la app queda escrito en `registro.log`, en la misma carpeta.

---

## Pestañas

### 1. Diagnóstico

**Probar mi conexión** manda 20 pings a cada destino:

- **Tu router** (la puerta de enlace): mide la latencia de tu red local.
- **Cloudflare, Google y Quad9**: miden tu latencia hacia internet.

Para cada uno calcula el promedio, el mínimo, el máximo, el **jitter** (cuánto varía el ping de un paquete a otro) y la **pérdida de paquetes**. Con esos datos da un veredicto en español:

| Si detecta… | Te dice… |
|---|---|
| Conexión por Wi-Fi | Que el cable Ethernet es el cambio que más ayuda. |
| Más de 5 ms o jitter alto hacia el router | Que el problema está en tu red local (Wi-Fi, cable o router). |
| Pérdida de paquetes | Que reinicies el router y revises el cable o llames a tu proveedor. |
| Jitter alto hacia internet | Que algo o alguien está usando tu internet. |
| Latencia alta hacia internet | Que puede ser tu proveedor o la distancia, y que elijas un servidor más cercano. |

**Ping con carga (bufferbloat)** mide tu ping en reposo y luego con la conexión llena de descargas (4 descargas a la vez desde `speed.cloudflare.com`). La diferencia dice cuánto lag agrega tu router cuando alguien descarga o ve videos, y le pone una calificación de A+ a F. Si sale C o peor, te recomienda activar QoS/SQM en el router. Usa algunos cientos de MB de datos.

**Medir velocidad de DNS** resuelve varios dominios (ubisoft.com, ubi.com, discord.com…) contra tu DNS actual, Cloudflare, Google, Quad9 y OpenDNS, y recuerda el más rápido para usarlo en la pestaña 2.

**Monitor de ping en vivo**: hace un ping por segundo sin congelar la ventana (usa `SendPingAsync`) y dibuja una gráfica de los últimos 60 segundos. Los paquetes perdidos aparecen como barras rojas. Puedes dejarlo abierto mientras juegas.

### 2. Optimizar

Cada casilla aplica un grupo de cambios. Las marcadas por defecto son las recomendadas.

| Optimización | Qué cambia exactamente | Para qué |
|---|---|---|
| Desactivar algoritmo de Nagle | `TcpAckFrequency=1`, `TCPNoDelay=1` y `TcpDelAckTicks=0` en `HKLM\SYSTEM\...\Tcpip\Parameters\Interfaces\{tu adaptador}` | Los paquetes se envían al momento en vez de esperar a juntarse. |
| Quitar limitación de red | `NetworkThrottlingIndex=0xffffffff`, `SystemResponsiveness=10` en `...\Multimedia\SystemProfile` | Windows deja de frenar la red cuando reproduce audio o video. |
| Prioridad a juegos | Perfil `Tasks\Games` del MMCSS: `GPU Priority=8`, `Priority=6`, `Scheduling Category=High`, `SFIO Priority=High` | Más prioridad de CPU, GPU y disco para juegos. |
| Ajustes TCP óptimos | `netsh int tcp set global autotuninglevel=normal` y `rss=enabled` | Corrige ajustes TCP dañados por otros "optimizadores". |
| DNS más rápido | `Set-DnsClientServerAddress` en tus adaptadores activos | Conexiones y logins más rápidos. Si tu DNS actual ya es el más rápido, no lo cambia. |
| Limpiar caché DNS | `ipconfig /flushdns` | Borra direcciones viejas o incorrectas. |
| Alto rendimiento | `powercfg /setactive` con el plan Alto rendimiento (lo crea si tu equipo no lo tiene) | La CPU y la red no bajan su velocidad para ahorrar energía. |
| Bloquear P2P de Windows Update | `DODownloadMode=0` (Optimización de distribución) | Tu PC deja de subir actualizaciones a otras computadoras usando tu internet. |
| Modo Juego | `AutoGameModeEnabled=1`, `GameDVR_Enabled=0`, `AppCaptureEnabled=0` | Activa el Modo Juego y apaga la grabación en segundo plano de la Game Bar. |
| Prioridad alta para R6 *(opcional)* | `Image File Execution Options\RainbowSix.exe\PerfOptions\CpuPriorityClass=3` (también para `RainbowSix_Vulkan.exe`) | Windows abre el juego siempre con prioridad alta de CPU. |
| Tarjeta de red sin ahorro | Apaga "Permitir que el equipo apague este dispositivo", **Energy Efficient Ethernet** (`*EEE`) y **moderación de interrupciones** (`*InterruptModeration`) | La tarjeta de red no se duerme ni junta paquetes. Mientras se aplica, la red se reconecta unos segundos. |

**Herramientas rápidas:**

- **Cerrar apps que usan internet**: busca OneDrive, Dropbox, Google Drive, MEGA, clientes de torrents y gestores de descargas, te dice cuáles están abiertas y las cierra si aceptas.
- **Subir prioridad de R6 (abierto)**: pone el proceso del juego en prioridad alta mientras está abierto. Si el anticheat no lo deja, te sugiere la opción permanente.
- **Flush DNS + Winsock reset**: corre `ipconfig /flushdns` y `netsh winsock reset`, que es la solución clásica para la pérdida de paquetes causada por una red dañada. Primero revisa que el juego esté cerrado y al final te ofrece reiniciar.

### 3. Servidor de R6

R6 guarda el servidor (data center) preferido en la línea `DataCenterHint` de:

```
Documentos\My Games\Rainbow Six - Siege\<tu ID>\GameSettings.ini
```

La app:

1. **Encuentra tus perfiles** (también si tus Documentos están en OneDrive).
2. **Lee la lista de regiones que el propio juego escribe** como comentarios encima de `DataCenterHint` (por ejemplo `GameLift-US-East-1` o `playfab/southcentralus`). Así siempre usa los nombres que trae tu versión del juego.
3. **Mide el ping a cada región GameLift**: toma el tiempo de conexión TCP al servidor regional de Amazon Web Services (`gamelift.<región>.amazonaws.com`), con 4 intentos, y se queda con el más bajo. Es una buena aproximación al ping real hacia esa región.
4. **Te propone guardar la región más rápida.** También puedes elegir una a mano o volver a `default` (automático).
5. **Hace una copia** del archivo (`GameSettings.ini.respaldo`) la primera vez, y no te deja guardar con el juego abierto, porque Siege sobrescribe el archivo al cerrarse.

Además tiene un botón para abrir la **página de estado de los servidores** de Ubisoft. Si dice "Degradado" o "Mantenimiento", el lag viene de Ubisoft y no de tu conexión.

> Las regiones PlayFab (Azure) no se pueden medir con este método. Si tu archivo solo trae esas, prueba un par de regiones cercanas y compara el ping en el marcador del juego.

### 4. Consejos

Lista de lo que más baja el ping, en orden de impacto: cable Ethernet, servidor correcto, nadie más descargando, QoS/SQM en el router (contra el *bufferbloat*), reiniciar el router, quitar VPNs y cuándo el problema ya es del proveedor.

### 5. Configuración de pros

Copia la configuración publicada de **Spoit, Shaiiko, Beaulo, Pengu y Bullet1** (datos de [prosettings.net](https://prosettings.net/games/rainbow-six), consultados en diciembre de 2026).

| Jugador | DPI | Hz | Sens H/V | Multiplicador | FOV | Aspecto | Gráficos |
|---|---|---|---|---|---|---|---|
| Spoit | 1600 | 2000 | 60 | 0.001 | 89 | 3:2 | Todo bajo, sombras medias |
| Shaiiko | 400 | 2000 | 12 | 0.02 | 84 | 4:3 | Todo bajo, sombras altas |
| Beaulo | 800 | 2000 | 38 | 0.002 | 90 | 4:3 | Texturas muy altas, resto bajo |
| Pengu | 1600 | 1000 | 2 | 0.02 | 85 | 16:10 | Medio, T-AA |
| Bullet1 | 400 | 1000 | 10 | 0.02 | 84 | 4:3 | No publicados |

**Qué copia automáticamente** (en `GameSettings.ini`, solo claves que ya existen en tu archivo):

- **Sensibilidad:** `MouseYawSensitivity`, `MousePitchSensitivity`, `MouseSensitivityMultiplierUnit` y ADS por mira (`ADSMouseUseSpecific`, `ADSMouseSensitivity1x`, `2xHalf`, `3x`, `4x`, `5x`, `12x`).
- **FOV:** `DefaultFOV`.
- **Pantalla:** pantalla completa, VSync apagado, sin letterbox y NVIDIA Reflex (`NVReflex`).
- **Gráficos:** `[QUALITY] OverallQualityLevelName=Custom` y la sección `[CUSTOM_QUALITY]` (`Texture`, `Geometry`, `Lighting`, `Shadow`, `Reflection`, `VFX`, `AO`, `LensEffects`, `DOF`, `AntiAliasing`, `TextureFiltering`). Ubisoft no documenta los números de cada nivel; "Bajo" y "Apagado" son 0, y los niveles más altos se escriben en el orden del menú. Revisa el menú de gráficos al entrar.
- **Mouse de Windows:** sensibilidad 6/11 y sin "Mejorar precisión del puntero", como usan todos estos pros (`HKCU\Control Panel\Mouse`, con respaldo).

**Adaptar a tu DPI:** si tu mouse tiene otro DPI que el del pro, la app calcula la sensibilidad que se **siente igual** (misma distancia de mouse por giro). Usa la fórmula `sensibilidad × multiplicador × DPI` y elige un multiplicador fino para que el slider tenga precisión. Ejemplo: Spoit juega 60 con 0.001 a 1600 DPI; con un mouse a 800 DPI la app pone 60 con 0.002.

**Resolución:** R6 estira la imagen él solo. Usas tu resolución nativa (por ejemplo 1920x1080) y eliges la relación de aspecto del pro (3:2, 4:3…) en el juego; no hace falta crear resoluciones en NVIDIA/AMD. La casilla "Resolución nativa" pone tu resolución nativa a su frecuencia máxima en pantalla completa, y la relación de aspecto si ya se la enseñaste a la app.

**Lo que queda a mano** (la app te lo indica): el DPI y los Hz en el software de tu mouse, y la relación de aspecto, el brillo y el render scaling si todavía no se los enseñaste a la app (pestaña 6). Ningún jugador publica sus teclas, así que no se copian controles.

Antes del primer cambio se guarda tu archivo como `GameSettings.ini.mi-config`, y el botón **"Volver a MI config del juego"** lo restaura.

### 6. Mouse y pantalla

**Tu mouse.** La app identifica la marca de tu mouse por su ID de fabricante (Logitech, Razer, SteelSeries, Corsair, ASUS, HyperX, ZOWIE) o por su nombre (Lamzu, Pulsar, Finalmouse, Glorious…). Te muestra el DPI y los Hz del pro elegido, y el botón **"Abrir el software de mi mouse"** abre G HUB, Synapse, GG o iCUE si los tienes instalados (si no, busca la descarga). El DPI y los Hz se guardan dentro del mouse con un protocolo distinto en cada marca, así que la app no los cambia directamente.

**Resolución y relación de aspecto.** La app lee la resolución nativa de tu monitor y su frecuencia máxima (`EnumDisplaySettings`), y el botón la pone en el juego en pantalla completa. Para jugar "estirado" como los pros, en R6 basta con elegir la relación de aspecto en el juego (Opciones > Pantalla): Spoit, por ejemplo, juega 1920x1080 con 3:2. La app te dice si ya aprendió a poner esa relación de aspecto sola.

**Aprender de mi juego.** Ubisoft no documenta cómo guarda la relación de aspecto, el brillo y el render scaling. Para no adivinar:

1. Eliges la opción (por ejemplo "Relación de aspecto 4:3" o "Brillo" con el valor que pondrás) y pulsas **"1. Empezar"**. La app toma una foto de tu `GameSettings.ini`.
2. Abres R6, cambias solo esa opción, cierras el juego y pulsas **"2. Ya lo cambié"**.
3. La app compara el archivo antes y después, encuentra qué clave cambió y lo guarda en `%LOCALAPPDATA%\R6PingBooster\aprendido.json`. Para opciones numéricas guarda también la escala (por ejemplo, brillo 60 en el juego = `0.600000` en el archivo).

Desde ese momento, al copiar la config de un pro, la relación de aspecto, el brillo y el render scaling se ponen solos.

### 7. Audio y modo juego automático

**Salida de audio para R6.** Lista tus salidas (audífonos, bocinas, monitor HDMI…) y marca tus audífonos. "Usarla ya" la deja como salida predeterminada de Windows. Si no lo haces, la app cambia a ella sola al abrir R6 (y con el botón JUGAR, antes de abrirlo) y regresa la anterior al cerrar.

**Modo juego automático.** "ACTIVAR AUTOMÁTICO" crea una tarea programada de Windows (`R6PingBooster Audio`) que arranca al iniciar sesión y vigila si R6 está abierto. Al abrir el juego:

- Pone tus audífonos como salida, si no lo eran.
- Pone tu volumen de partida.
- **Baja la música, el navegador y las demás apps** al porcentaje que elijas (Discord, TeamSpeak, Mumble y el propio R6 nunca se bajan).
- Activa el **ecualizador de pasos** si tienes [Equalizer APO](https://sourceforge.net/projects/equalizerapo/). Hay tres: *Pasos (recomendado)*, *Pasos fuerte* y *Suave*. Bajan el retumbe de las explosiones (graves) y realzan los medios-altos donde se oyen pasos, recargas y vidrios. Con **"Probar"** lo escuchas antes de jugar.
- Opcional: sube la prioridad del juego y cierra apps de descargas o nube.

Al cerrar R6 regresa todo: salida, volumen, el volumen de cada app y tu ecualizador. Si la PC se apagó a mitad de partida, lo arregla al siguiente inicio. Todo queda en `%LOCALAPPDATA%\R6PingBooster\audio.log`.

**Sin atenuación en llamadas.** Windows baja el volumen de todo cuando detecta una llamada (Discord, por ejemplo), y eso incluye al juego. La app lo desactiva (`UserDuckingPreference = 3`, "No hacer nada"), con respaldo para revertirlo.

**Cómo lo hace:** con la API de audio de Windows (Core Audio). `IAudioEndpointVolume` para el volumen, `IAudioSessionManager2` para el volumen de cada app e `IPolicyConfig` para la salida predeterminada; esta última es la misma interfaz interna que usan los programas para cambiar de audífonos a bocinas.

**Ajustes que se hacen una sola vez** (la app los muestra):
- En el juego: rango dinámico bajo (pasos más fuertes, disparos más suaves) y música en 0.
- En Windows: sonido espacial apagado y el 7.1 virtual del control USB de los audífonos apagado. R6 ya hace su propio sonido 3D y procesarlo encima hace más difícil ubicar de dónde viene.
- No uses al mismo tiempo la "ecualización de sonoridad" de Windows y el ecualizador de la app.

### 8. Monitor

**Perfiles con nombre.** Puedes crear los que quieras ("Nuevo", "Copiar", "Borrar", cambiar el nombre) o hacer uno con los valores que tiene tu monitor ahora ("Crear con lo que tengo ahora"). Trae cuatro de inicio:

| Perfil | Brillo | Contraste | Aclarar sombras | Frecuencia máx. |
|---|---|---|---|---|
| Competitivo R6 | 90 | sin cambio | 1.15 | ✔ |
| Competitivo (cuarto con luz) | 100 | 75 | 1.25 | ✔ |
| Noche (cuarto oscuro) | 55 | sin cambio | 1.20 | ✔ |
| Escritorio | 60 | sin cambio | 1.00 (normal) | — |

**Qué puede cambiar cada perfil:**

| Ajuste | Cómo |
|---|---|
| Brillo, contraste, nitidez | DDC/CI (códigos estándar 0x10, 0x12, 0x87). En laptops el brillo va por WMI. |
| Colores rojo, verde y azul | DDC/CI (0x16, 0x18, 0x1A). |
| Modo de imagen (Estándar, Cine, Juegos…) | DDC/CI (0xDC). La lista sale de lo que tu monitor dice que acepta. |
| Temperatura de color (6500 K, 9300 K, Usuario…) | DDC/CI (0x14). |
| Aclarar sombras | Rampa de gamma de Windows; funciona en cualquier monitor. |
| Frecuencia máxima | Sube los Hz si Windows los dejó abajo. |

La app lee las **capacidades** del monitor (modelo y códigos que acepta). Entiende el formato con espacios y el compacto que usan algunas marcas, como LG (`vcp(0203(10 00)0405...)`), y solo habilita lo que tu monitor permite. Si tienes varios monitores, eliges cuál, o todos.

**Automático con R6:** eliges qué perfil poner al abrir el juego y qué hacer al cerrarlo: regresar como estaba o poner otro perfil, por ejemplo "Escritorio". Funciona con el modo juego automático de la pestaña 7.

**Botones:**
- **Ver en vivo:** mientras está activo, cada cambio se ve al instante en tu monitor. Al apagarlo regresa como estaba.
- **Aplicar perfil:** deja puesto el perfil elegido.
- **↺ Regresar a como estaba ▾:** abre un menú con:
  - **Deshacer el último cambio:** antes de cada "Aplicar perfil", "Ver en vivo" o valores de fábrica, la app guarda una foto del monitor en `monitor-antes.json`.
  - **Como estaba la primera vez:** la foto de `monitor-original.json`.
  - **Guardar cómo está AHORA como "como estaba":** por si la foto original se tomó cuando el monitor ya estaba cambiado.
  - **Quitar el aclarado de sombras:** regresa la gamma a la normal.
  - **De fábrica:** brillo y contraste (DDC/CI 0x05), colores (0x08) o todo (0x04).

  Al regresar, la app lee primero cada valor y solo reenvía los que cambiaron. Esto importa porque volver a mandar el mismo modo de imagen reinicia el brillo en muchos monitores. Además espera entre órdenes (los monitores ignoran las que llegan muy seguidas), vuelve a leer el monitor, reintenta hasta 3 veces y al final muestra valor por valor qué regresó y qué no. Esto se prueba con un **monitor simulado** que ignora órdenes rápidas y reinicia el brillo al cambiar de modo (`tests/monitor-simulado.ps1`).
- **Diagnóstico:** copia al portapapeles lo que responde tu monitor (capacidades, cada valor, gamma y Hz) para reportar fallas.
- **Qué poner en el menú del monitor:** explica lo que solo se cambia con los botones del monitor (Black eQualizer, overdrive, baja latencia, HDR, FreeSync/G-Sync…).

**Escalado de Windows:** con el escalado en 125 % o 150 %, toda la ventana se agranda parejo y ya no se enciman los textos.

## Spatial Audio y Potencia de volumen (sección Audio/Auto)

Funcionan con Equalizer APO y, como el ecualizador, se activan solo al abrir R6 y se quitan al cerrarlo.

**Spatial Audio** hace que el sonido se oiga alrededor de ti y no "dentro de la cabeza":
- **Audífonos:** mezcla un poco de cada lado en el otro con el retraso natural entre oídos (crossfeed), agrega reflejos cortos de un cuarto virtual y compensa los graves para que no suene retumbado.
- **Bocinas:** ensancha el sonido hacia los lados sin mover el centro.
- **Ajustes rápidos:** Competitivo (rankeds), Equilibrado e Inmersivo.
- **Rendimiento ↔ Inmersión** y **Distancia (1-10)** para afinarlo a mano. El dibujo muestra dónde quedan las bocinas virtuales.

**Potencia de volumen:**
- **Ganancia** de -6 a +12 dB, aplicada antes del ecualizador y del Spatial Audio. Arriba de +6 dB las explosiones pueden saturar.
- **Balance** izquierda/derecha (±6 dB), por si un oído oye menos.

**Para escucharlo:** "Probar" lo activa al momento sin abrir R6 y "Pasos de prueba" reproduce pasos que van de izquierda a derecha. La app también avisa si Equalizer APO no está instalado en tu salida de audio, y "Elegir salida en APO" abre su Device Selector.

No combines el Spatial Audio con Windows Sonic, Dolby Atmos ni el 7.1 virtual de los audífonos.

## Interfaz

- Diseño oscuro propio: botones con esquinas redondeadas, casillas y deslizadores en naranja, y cada sección agrupada en tarjetas.
- Barra de navegación con íconos (Ctrl+1 … Ctrl+8 para cambiar de sección). La app recuerda la última sección que usaste.
- Encabezado con logo e indicadores de estado (cambios aplicados y modo juego).
- Barra de título y barras de desplazamiento oscuras en Windows 10 y 11.
- Sección Consejos en tarjetas numeradas; la configuración de cada pro y los consejos de audio tienen títulos resaltados.
- Registro de actividad con colores: verde = bien, amarillo = aviso, rojo = error.
- Escala bien con el zoom de Windows (125 %, 150 %). Solo se puede abrir una ventana a la vez.

## Pruebas automáticas

Cada cambio que se sube a este repositorio se prueba en un Windows real con GitHub Actions ([`pruebas.yml`](.github/workflows/pruebas.yml)):

1. **`tests/run-tests.ps1`** con Windows PowerShell 5.1 (el que trae Windows): conversión de sensibilidad para cada pro y DPI, lectura y escritura de `GameSettings.ini`, el modo "aprender", que los números se escriban con punto aunque Windows esté en español, el vigilante del modo juego y que compilen las partes que hablan con Windows (volumen y resoluciones).
2. **La ventana completa en modo prueba** (`R6PB_TEST=1`): crea las 8 secciones, ejecuta cada pantalla y toma una **captura de cada una** para revisar el diseño.
3. **PSScriptAnalyzer** para detectar errores.

Para correr las pruebas en tu PC: `powershell -ExecutionPolicy Bypass -File tests\run-tests.ps1`

## Requisitos

- Windows 10 o 11
- PowerShell 5.1 (ya viene instalado)
- Permisos de administrador

## Deshacer todo

Pestaña 2 → **"Restaurar todo como estaba"** y reinicia la PC. Para el servidor de R6, usa "Volver a automático (default)" o renombra `GameSettings.ini.respaldo` a `GameSettings.ini`.
