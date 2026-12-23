# Brisa: plan

**Diseño:** `docs/2026-12-22-brisa-design.md`. Ejecución: en la misma sesión, con tests primero en `Core`.

**Técnica:** SwiftUI, Swift 6, macOS 26+, XcodeGen, sin dependencias. `Core/` es lógica sin interfaz, compilada también en `BrisaTests`, que no abre la app.

## Tareas
- [x] 1. `SafetyPolicy`, `Cleaner`: lista blanca y borrado con operaciones inyectables
- [x] 2. `CleanupScanner`, `Simulators`: qué se ofrece y qué va marcado
- [x] 3. `SystemStats`, `AppProcesses`: memoria, procesador, disco y apps agrupadas
- [x] 4. `Uninstaller`: restos por identificador exacto
- [x] 5. `Treemap`: reparto por tamaño
- [x] 6. `App/`: interfaz y barra de menús
- [x] 7. Icono, compilación, revisión con la app abierta

## Casos que hay que probar
- Carpeta permitida que es un enlace a Documentos: rechazada.
- App abierta entre el análisis y la limpieza: su caché se salta.
- Dos copias de una app con el mismo identificador: no se ofrecen restos.
- Un fallo a mitad de la limpieza: sigue con el resto y lo cuenta.
- Archivo que ya no existe: se ignora sin error.
