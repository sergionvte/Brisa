# Brisa: diseño (aprobado el 2026-12-22)

**Para qué:** que un Mac con poca memoria y el disco casi lleno vaya más desahogado. Uso personal, fuera de la App Store.

## Qué hace
- **Resumen:** medidores en vivo de memoria, procesador y disco, y lo recuperable.
- **Memoria:** apps por consumo (con sus procesos auxiliares sumados); destaca las que llevan 30 min sin usarse. Cierre normal; forzar es aparte y pide confirmación.
- **Limpieza:** mapa de bloques con cachés, registros, restos de Xcode, simuladores y papelera.
- **Apps:** desinstalar con sus restos.
- **Barra de menús:** estado de la memoria.

## Ampliación (mismo día, a petición)
- Cuatro secciones: Inicio, Limpiar (Sistema y Desarrollo), Organizar y Apps (Abiertas e Instaladas).
- **Vista previa** antes de limpiar, organizar o quitar carpetas: ejecuta las mismas comprobaciones con operaciones que no escriben.
- **De `mac_clean.sh`:** temporales sin uso en 3 días, `~/.cache`, npm, archivos de Xcode (sin marcar), Safari e informes de fallos. Fuera: DNS y `sleepimage` (piden administrador y no dan espacio) y `.DS_Store` (borra la vista de cada carpeta y no ocupa).
- **De `organize.py`:** archivos por tipo y proyectos por tecnología (más Swift), con deshacer. Nunca sobrescribe; no mueve worktrees.
- **Carpetas de desarrollo:** se reconocen por el archivo que las acompaña. No se ofrecen las guardadas en Git. Un `.git` con worktrees queda bloqueado.
- **Parte de «Datos del sistema»:** sistemas de simulador y restos de apps sin ninguna app del mismo fabricante. Sin marcar, con aviso y comprobados otra vez al limpiar.
- Temas, aspecto claro u oscuro y apertura al iniciar sesión (solo instalada en Aplicaciones).

## Rediseño 1.1
- Para cualquiera: bienvenida, textos sin tecnicismos y lo de programar en segundo plano (`DeveloperTools`).
- Fondo de malla fijo por tema y sección, paneles translúcidos sin desenfoque en directo e iconos propios de dos tonos.
- `Monitor` separado de `AppModel` y activo solo con algo a la vista.

## Reglas de seguridad
- Lista blanca: solo se retira un hijo directo de carpetas conocidas. Todo lo demás se rechaza, también si llega por un enlace simbólico.
- Los archivos van a la papelera. Solo papelera y simuladores se borran definitivamente, con otra confirmación y sin venir marcados.
- No se tocan cachés de Apple ni de apps abiertas, ni simuladores encendidos.
- Restos con posibles datos (contenedores, carpetas que coinciden solo por nombre) aparecen sin marcar.
- Procesos del sistema bloqueados.
- Mover a la papelera no libera espacio hasta vaciarla: la app lo dice.

## No hace
"Purgar" RAM, tocar archivos del sistema, pedir contraseña de administrador, conectarse a internet.

## Enfoques
1. **SwiftUI nativa sin sandbox (elegido):** ligera y con acceso a lo necesario.
2. App Store con sandbox: no puede ver cachés ajenas ni cerrar bien procesos.
3. Electron/web: gastaría la memoria que se quiere recuperar.
