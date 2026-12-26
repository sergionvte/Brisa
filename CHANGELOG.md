# Historial de cambios

El formato sigue [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y las versiones, [SemVer](https://semver.org/lang/es/).

## [1.4.0]

### Añadido
- Utilidad «Bordes del trackpad»: desliza un dedo por el borde derecho para cambiar el volumen y por el izquierdo para el brillo.

## [1.3.2]

### Corregido
- En Safari a pantalla completa, un clic vuelve a reanudar los vídeos en pausa aunque Texto en vivo esté activado. Funciona solo, sin nada que encender, si Brisa tiene el permiso de Accesibilidad.

## [1.3.1]

### Corregido
- Al apagar o cambiar una utilidad del ratón o del trackpad, a veces su hilo quedaba dormido sin cerrarse. Ahora termina siempre.
- Al salir de Proyectos, Organizar o Apps → Instaladas, lo que se estaba midiendo se detiene en el momento en lugar de seguir hasta el final.

### Cambiado
- Apps → Instaladas recuerda el tamaño de cada app y solo la vuelve a medir si se ha actualizado.

## [1.3.0]

### Cambiado
- Interfaz mucho más simple: un titular y una acción por pantalla, sin datos repetidos. No se quita ninguna función.
- Inicio enseña cuánto puedes recuperar, abre la vista previa sin cambiar de pantalla y resume el Mac en tres anillos.
- Limpiar se reparte en «Listo para limpiar» y «Revísalo antes», con los avisos a la vista antes de marcar.
- Para desinstalar, eliges una app y usas la barra de abajo. En Abiertas, la lista no se reordena mientras tienes el puntero encima.
- Las opciones de cada utilidad aparecen al encenderla. «Deshacer» en Organizar pide confirmación.
- Lo que la vista previa marca como «se saltará» ya no se intenta después.
- Nuevo aspecto: tarjetas lisas, titulares grandes, botones en píldora y un color propio por tema también en oscuro.
- Cada gesto con el ratón cambia un escritorio entero y no más de uno. Se puede seguir yendo y volviendo a medio camino.

## [1.2.1]

### Cambiado
- **Ajustes** es una sección más de la ventana, con el mismo aspecto, en lugar de una ventana aparte.
- Los medidores solo trabajan en Inicio y en Apps → Abiertas; en las demás secciones Brisa no mide nada.

### Corregido
- Con los gestos del ratón encendidos, pulsar los dos botones sin moverlo hacía clic central aunque esa opción estuviera desmarcada.
- Al iniciar sesión se abría la ventana. Ahora se queda en la barra de menús, sin aparecer en el Dock.
- Una utilidad ya no puede quedar encendida sin ninguna opción marcada, y sus opciones se desactivan al apagarla.

## [1.2.0]

### Añadido
- Sección **Utilidades**, con botones rápidos en la barra de menús:
  - **Mantener despierto** durante 30 minutos, 1 o 2 horas, o sin límite, con opción de dejar apagar la pantalla.
  - **Invertir el desplazamiento** del ratón y del trackpad por separado.
  - **Clic central** con tres dedos en el trackpad o, como en Linux, con los botones izquierdo y derecho del ratón a la vez.
  - **Gestos con el ratón**: con esos dos botones pulsados, moverlo cambia de escritorio, abre Mission Control o muestra las ventanas de la app. Sin moverlo es un clic central.

### Cambiado
- Gasta menos: el fondo ya no reserva memoria gráfica para toda la ventana, y al cerrarla la interfaz se suelta a los pocos segundos.
- El análisis de limpieza es más ligero y no consulta Xcode si no programas.
- El espacio libre coincide con el de Ajustes del Sistema: cuenta también lo que macOS puede borrar solo cuando haga falta.

## [1.1.0]

Rediseño completo, pensado también para quien abre Brisa por primera vez.

### Añadido
- Bienvenida al abrirla por primera vez; se puede volver a ver desde Ajustes.
- Iconos propios para secciones y categorías.
- Curvas de memoria y procesador en Inicio y en la barra de menús.
- **Opciones para programar** en Ajustes: simuladores, dependencias y proyectos solo aparecen si el Mac se usa para eso.

### Cambiado
- Aspecto nuevo en toda la app, con un fondo de color distinto en cada sección.
- Textos sin tecnicismos y nombres de apps en lugar de identificadores.
- El panel de la barra de menús se actualiza cada segundo mientras está abierto.
- Mucho menos consumo: los medidores los anima el sistema y todo se detiene cuando no hay nada a la vista.
- «Abrir al iniciar sesión» está solo en Ajustes.
- Al quitar un `.git`, el aviso nombra los proyectos que perderían trabajo sin subir.

### Corregido
- Las releases ya no incluyen datos de quien las compila.

## [1.0.0]

Primera versión.

### Añadido
- **Inicio** con medidores de memoria, procesador y disco, y accesos directos a todo.
- **Limpiar, Sistema:** cachés, temporales, registros, restos de Xcode, simuladores y papelera, con mapa de bloques por tamaño.
- Sistemas de simulador descargados y restos de apps desinstaladas, sin marcar y con aviso.
- **Limpiar, Desarrollo:** dependencias y compilaciones de 13 grupos de lenguajes y herramientas, y carpetas `.git` con aviso del trabajo sin subir.
- **Organizar:** archivos por tipo y proyectos por tecnología, con deshacer.
- **Apps:** cerrar las abiertas y desinstalar con sus restos.
- **Vista previa** que simula la acción antes de limpiar, organizar o quitar carpetas.
- Panel en la barra de menús. Al cerrar la ventana, Brisa sale del Dock y sigue en la barra.
- Apertura al iniciar sesión, seis temas y aspecto claro, oscuro o automático.
