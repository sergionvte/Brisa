<p align="center">
  <img src="docs/imagenes/icono.png" width="128" alt="Ícono de Brisa: dos rachas de viento que se curvan al final, verde y lila, sobre un fondo verde azulado oscuro">
</p>

<h1 align="center">Brisa</h1>

<p align="center">Lo que le faltaba a tu Mac, en un solo lugar.</p>

<p align="center"><a href="https://github.com/sergionvte/Brisa/releases/latest/download/Brisa.dmg"><b>Descargar</b></a> · <a href="https://sergionvte.github.io/Brisa/es/">Página web</a> · <a href="README.md">English</a> · Español</p>

<p align="center">
  <img src="docs/imagenes/inicio.png" width="760" alt="Pantalla de inicio con lo que se puede liberar, el disco, las carpetas para ordenar, la memoria y el procesador y, a la derecha, lo que va a pasar">
</p>

El scroll como te gusta, atajos en los bordes del trackpad y tus notas siempre a la mano. Enciende solo lo que uses: cada utilidad se ajusta por su cuenta, y la que apagues no gasta nada. Y cuando haga falta, Brisa también limpia y ordena la Mac, y siempre ves lo que va a pasar antes de que pase.

Brisa empezó porque había una app para el scroll, otra para el clic central y otra para que la Mac no se durmiera, además de unos scripts para limpiar y ordenar. Ahora todo eso está en el mismo lugar. A cada cambio se le pide lo mismo: que gaste casi nada, que no estorbe y que se entienda a la primera.

Es gratis para uso personal y no hace falta saber de informática; si además programas, tiene herramientas para eso. Es una app nativa para macOS 26 o posterior, escrita en SwiftUI y sin dependencias. No se conecta a internet, salvo cuando tú decides buscar una versión nueva o instalarla (si sincronizas tus notas, lo hace la app Notas de Apple). No tiene cuentas, anuncios ni estadísticas de uso, no pide la contraseña de administrador y no borra nada sin mostrarte la lista.

## Contenido

- [Qué hace](#qué-hace)
- [Instalación](#instalación)
- [Permisos](#permisos)
- [Uso](#uso)
- [Utilidades](#utilidades)
- [Qué limpia exactamente](#qué-limpia-exactamente)
- [Carpetas de desarrollo](#carpetas-de-desarrollo)
- [Organizar](#organizar)
- [Seguridad](#seguridad)
- [Releases](#releases)
- [Consumo](#consumo)
- [Desarrollo](#desarrollo)
- [Así fue creciendo](#así-fue-creciendo)
- [Preguntas frecuentes](#preguntas-frecuentes)
- [Licencia](#licencia)

## Qué hace

Son once utilidades, y todas se manejan desde la ventana o la barra de menús. En [Utilidades](#utilidades) está el detalle de cada una.

| Utilidad | Para qué sirve |
|---|---|
| **Bordes del trackpad** | Desliza un dedo por un borde, toca dos veces una esquina o entra desde un borde para hacer lo que elijas: volumen, brillo, canción, pestañas, ventanas, pegar algo copiado, un temporizador y más. Puede ser distinto en cada app. |
| **Invertir el desplazamiento** | El mouse en un sentido y el trackpad en el otro. macOS usa el mismo ajuste para los dos. |
| **Gestos con el mouse** | Los gestos de tres dedos del trackpad, con los dos botones del mouse. |
| **Notas en el borde** | Anota algo sin salir de lo que estás haciendo, con casillas, listas y títulos y, si quieres, también en tu iPhone. |
| **Bolsillo de archivos** | Deja archivos en el borde mientras cambias de carpeta o de app, y sácalos donde los necesites. |
| **Historial del portapapeles** | Las 30 últimas cosas que copiaste. Elige una y se pega donde estés escribiendo. |
| **Cambiar de ventana** | Ve cada ventana antes de saltar a ella, como con Alt + Tab, y con el atajo que elijas. |
| **Clic central** | Con tres dedos en el trackpad o con los dos botones del mouse. |
| **Esconder íconos de la barra** | Guarda los que nunca miras y sácalos con un clic en la flecha. |
| **Mantener despierta** | Tu Mac no se duerme durante el tiempo que elijas. |
| **Bloquear el teclado** | Límpialo sin escribir nada por accidente. |

También limpia y ordena:

| Sección | Para qué sirve |
|---|---|
| **Inicio** | Cuánto puedes liberar, a un clic de revisarlo; qué se limpiaría y cuánto espacio te quedaría, el disco, tres carpetas para ordenar, y la memoria y el procesador en vivo. |
| **Limpiar → Mac** | Cachés, temporales, registros, restos de Xcode, simuladores y papelera, en dos grupos: «Listo para limpiar» y «Revísalo antes». |
| **Limpiar → Proyectos** (opcional) | `.venv`, `node_modules`, `target`, `vendor`, `.git` y equivalentes de otros lenguajes. |
| **Organizar** | Reparte archivos por tipo o proyectos por tecnología, y se puede deshacer. |
| **Apps → Abiertas** | Primero las que llevas más de 30 minutos sin usar y después las demás, por consumo de memoria. |
| **Apps → Instaladas** | Desinstala una app junto con los restos que deja. |

También tiene un panel en la **barra de menús** para ordenar una carpeta, cerrar apps y encender utilidades sin abrir la ventana; seis temas de color y aspecto claro, oscuro o automático. Está en español e inglés y sigue el idioma de la Mac; para cambiarlo solo en Brisa, elige otro en **Ajustes** y ábrela de nuevo.

Lo de programar (Proyectos, simuladores, restos de Xcode y proyectos) aparece solo si Brisa ve que usas la Mac para eso. Se activa o se quita en **Ajustes → Opciones para programar**.

## Instalación

Necesitas **macOS 26 o posterior**.

### Desde el código

Necesitas Xcode (probado con la versión 27.3) y [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
brew install xcodegen
```

Dentro de la carpeta del proyecto:

```bash
Tools/install.sh
```

El script compila la versión final, cierra Brisa si está abierta, la copia en `~/Applications` y la abre. Para firmarla con otra cuenta, cambia `DEVELOPMENT_TEAM` en `project.yml`.

### Desde una release

Descarga [`Brisa.dmg`](https://github.com/sergionvte/Brisa/releases/latest/download/Brisa.dmg), ábrelo y arrastra Brisa a Aplicaciones. macOS puede bloquearla la primera vez: en [Descargar e instalar](#descargar-e-instalar) se explica por qué.

### Desinstalar

1. Apaga «Abrir al iniciar sesión».
2. Apaga «Esconder íconos de la barra» si la usas, para que vuelvan todos.
3. Sal desde el menú ⋯ del panel de la barra de menús.
4. Lleva a la papelera `~/Applications/Brisa.app`, `~/Library/Application Support/Brisa` y `~/Library/Preferences/com.sergionvte.brisa.plist`.

## Permisos

| Permiso | Para qué | ¿Obligatorio? |
|---|---|---|
| Acceso total al disco | Ver la papelera y algunas cachés protegidas, como la de Safari | No; sin él, Brisa muestra lo que puede leer |
| Descargas, Escritorio y Documentos | Organizar esas carpetas; macOS lo pregunta la primera vez | Solo si las organizas |
| Accesibilidad | Invertir el desplazamiento, el clic central, los gestos con el mouse, los bordes del trackpad, cambiar de ventana, los clics en videos en pausa, bloquear el teclado, pegar desde el historial del portapapeles y las casillas, listas, fotos y tablas de las notas sincronizadas. Brisa solo recibe desplazamientos, clics y toques del trackpad; nunca lo que escribes. Desde los bordes del trackpad y el historial puede mandar atajos, como deshacer o pegar, a la app que está delante. Con el teclado bloqueado sí recibe las teclas, solo para descartarlas: no las lee ni las guarda. Si YouTube rechaza en Safari un salto, busca la barra del video en sus ventanas y la mueve | Solo para eso |
| Grabación de pantalla | Las miniaturas de «Cambiar de ventana». Brisa solo toma una imagen de cada ventana al abrir el panel y conserva la última en memoria para mostrarla al momento la próxima vez; no escribe nada en el disco ni envía nada | No; sin él, el panel muestra íconos |
| Pegar desde otras apps | «Historial del portapapeles». macOS puede preguntarlo la primera vez. Brisa solo guarda lo que copias mientras está abierta | Solo para eso |
| Automatización (Notas) | Sincronizar «Notas en el borde» con una carpeta de la app Notas. Brisa solo lee y escribe en esa carpeta | Solo si activas la sincronización |
| Automatización (Música y Spotify) | Adelantar o retroceder desde un borde del trackpad. Brisa solo les pregunta si están sonando y por dónde van, y lo cambia | Solo si eliges ese gesto |
| La carpeta de ajustes del Centro de control | «Esconder íconos de la barra». macOS guarda ahí qué apps pueden mostrar un ícono. Brisa solo cambia ese interruptor en las apps que elijas, y la carpeta la eliges tú en una ventana de macOS | Solo para eso |
| Abrir al iniciar sesión | Arrancar con la Mac | No |

El acceso total al disco se da en **Configuración del Sistema → Privacidad y seguridad → Acceso total al disco**. Después hay que volver a abrir Brisa.

## Uso

1. Haz clic en **Revisar** en Inicio para ver lo que es seguro limpiar, ya marcado, o elige una tarea en la barra lateral.
2. Marca lo que quieras. Lo seguro ya viene marcado en Limpiar → Mac; en Proyectos no hay nada marcado.
3. En Limpiar, **Qué va a pasar** está siempre junto a la lista: el espacio que tendrás, lo que irá a la papelera y lo que se pierde para siempre. Al hacer clic en el botón, Brisa hace primero un simulacro con las mismas comprobaciones que la acción real; si algo ya no se puede limpiar, no borra nada y te dice por qué. Organizar y desinstalar funcionan igual, con su propia columna.
4. Confirma. Si algo es irreversible o borra un historial de Git, antes hay que aceptar un aviso.

**Lo seguro se borra al momento**, sin pasar por la papelera, así que al terminar el espacio ya está libre. Lo que va a la papelera sigue ocupando hasta que la vacías, desde Finder o desde Limpiar → Mac → Revísalo antes → Papelera.

### Ventana, Dock y barra de menús

<img src="docs/imagenes/barra.png" width="300" alt="Panel de la barra de menús con el estado de la memoria, tres carpetas para ordenar, lo que se puede limpiar, las utilidades y las cifras">

Desde el panel puedes:

- **Ordenar Descargas, Escritorio o Documentos.** Ves la propuesta, la confirmas y, si no te convence, la deshaces. Puedes cerrar el panel a la mitad: al volver a abrirlo sigue donde estaba.
- **Encender tus utilidades.** Elige cuáles salen en el panel, hasta ocho, y arrástralas para ordenarlas, arriba en **Utilidades**.
- **Ver qué apps conviene cerrar**, en «Ver apps» o con un clic en la medida de memoria. La lista no se mueve mientras tienes el puntero encima y avisa si una app sigue abierta.
- **Encender y apagar utilidades.** Las encendidas van rellenas de color. Con clic derecho llegas a sus opciones y, en «Despierta», eliges cuánto dura.

Sobre la ventana:

- Con la ventana abierta, Brisa aparece en el Dock.
- Al cerrarla sale del Dock y se queda en la barra de menús.
- Para volver a abrirla, usa el panel de la barra, Spotlight o Finder.
- Si arranca al iniciar sesión, aparece solo en la barra, sin ventana ni Dock.
- El ícono de la barra de menús cambia al de aviso cuando la memoria anda justa. En Ajustes puedes dejarlo fijo.
- «Abrir al iniciar sesión» está en Ajustes y solo funciona con la app en `/Applications` o `~/Applications`.

### Atajos

| Atajo | Acción |
|---|---|
| <kbd>⌘1</kbd> a <kbd>⌘5</kbd> | Inicio, Limpiar, Organizar, Apps y Utilidades |
| <kbd>⌘,</kbd> | Ajustes |
| <kbd>⌘R</kbd> | Volver a buscar en Inicio, Limpiar u Organizar |
| <kbd>⌘F</kbd> | Buscar una app en Apps → Instaladas |
| El que elijas, como <kbd>⌃⌥N</kbd> | Sacar las notas del borde, y lo que haya en su lado, desde cualquier app; después, flechas, <kbd>Return</kbd> y <kbd>Esc</kbd> |
| Otro que elijas | Abrir el historial del portapapeles desde cualquier app; después, flechas y <kbd>Return</kbd> para pegar, <kbd>Suprimir</kbd> para quitar y <kbd>Esc</kbd> para cerrar |
| <kbd>⇧⌘U</kbd> | Marcar o desmarcar la casilla en una nota del borde |
| <kbd>⌘V</kbd>, flechas y <kbd>Return</kbd> | En el bolsillo: guardar archivos copiados, elegir y abrir |
| <kbd>⌘W</kbd> | Cerrar la ventana y dejar Brisa en la barra |
| <kbd>⌘Q</kbd> | Salir del todo |

## Utilidades

Se activan en la sección Utilidades o desde la barra de menús. Haz clic en una para ver sus opciones junto a la lista. Bordes del trackpad y Esconder íconos de la barra abren su propia pantalla; se vuelve con <kbd>Esc</kbd>. Las que se usan con un gesto llevan una animación corta que muestra cómo, también cada borde y cada esquina del trackpad: se repite mientras la miras y se para cuando Brisa no está delante. Con «Reducir movimiento» es una imagen fija.

| Utilidad | Qué hace | Cómo ahorra |
|---|---|---|
| **Mantener despierta** | Evita que la Mac se duerma sola durante 30 minutos, 1 hora, 2 horas o sin límite. Al cerrar la tapa se duerme de todos modos | Lo gestiona macOS; Brisa no comprueba nada mientras tanto |
| **Invertir el desplazamiento** | Cambia el sentido del mouse, del trackpad o de ambos, por separado. El Magic Mouse va con el trackpad | Solo se ejecuta al desplazarte |
| **Clic central** | Con tres dedos en el trackpad, con los botones izquierdo y derecho del mouse a la vez, o con las dos formas | Solo se ejecuta al hacer clic o tocar el trackpad |
| **Gestos con el mouse** | Con los botones izquierdo y derecho presionados a la vez, mover el mouse equivale a deslizar tres dedos: a los lados cambia de escritorio, uno por gesto, arriba abre Mission Control y abajo muestra las ventanas de la app. Sin moverlo solo es un clic central si esa opción está marcada en «Clic central» | Solo se ejecuta con los botones presionados |
| **Bordes del trackpad** | Desliza un dedo por un borde, o toca dos veces una esquina, para hacer lo que elijas en cada uno. Bordes: volumen, brillo, luz del teclado, adelantar o retroceder lo que suena, cambiar de canción, de pestaña, de ventana o de escritorio, recorrer la página, deshacer y rehacer, mover el cursor del texto, pegar algo copiado o poner un temporizador. Esquinas: pausar, canción siguiente o anterior, silenciar, ventana anterior, Mission Control o bloquear la pantalla. Cualquiera puede estar apagado. Se eligen en un dibujo del trackpad, con el mouse o con el teclado. Al principio, el borde derecho es el volumen y el izquierdo, el brillo. Con ⌥ presionada, el volumen y el brillo cambian de cuarto en cuarto de paso, y puedes elegir la sensibilidad de los bordes. Cada app puede tener los suyos: la agregas y cambias solo los bordes o esquinas que quieras; el resto sigue como en todas. A cada paso se nota una vibración corta, que se puede quitar | Descarta en el primer contacto los dedos que no empiezan en un borde o una esquina en uso |
| **Cambiar de ventana** | Mantén ⌘ y presiona Tab para ver todas las ventanas en miniatura, de la más reciente a la más antigua; al soltar ⌘ vas a la elegida. Incluye las de otros escritorios, las que están a pantalla completa y las minimizadas. El atajo se puede cambiar | macOS avisa al presionar el atajo y, hasta que eliges, al presionar Esc o soltar ⌘; Brisa no lee lo que escribes |
| **Notas en el borde** | Una barra fina en el borde de la pantalla, a la derecha o a la izquierda, con un punto de color por nota. Acerca el puntero para ver los nombres y haz clic en uno para escribir, con casillas, listas y el mismo formato que la app Notas. Las notas, el bolsillo y el portapapeles comparten una sola tarjeta si están en el mismo lado: se cambia de uno a otro desde arriba. Haz clic en el punto de la nota abierta para cambiar su color o poner un emoji. Las que se llaman igual llevan un número. Arrastra un punto hacia arriba o hacia abajo para cambiar el orden, o usa el menú ⋯ de la nota. Si quieres, se sincronizan con una carpeta de la app Notas y las tienes en el iPhone. También pueden ocultarse cuando hay una app a pantalla completa. | macOS avisa cuando llega el puntero. No hace falta tener Notas abierta: Brisa la abre escondida unos segundos al abrir una nota o guardar cambios |
| **Bolsillo de archivos** | Arrastra archivos hacia el borde de la pantalla y se abre solo al acercarlos, para tenerlos a la mano; luego elige los que quieras, como en Finder, y sácalos, uno a uno o todos juntos, a donde los necesites. Va en el lado que elijas, con tus notas o sin ellas | macOS avisa cuando arrastras archivos. Brisa solo recuerda dónde están |
| **Historial del portapapeles** | Las 30 últimas cosas que copiaste, en el borde de la pantalla: textos, enlaces, imágenes y archivos. Haz clic en una, o elígela con las flechas y <kbd>Return</kbd>, para copiarla y pegarla donde estés escribiendo; sin el permiso de Accesibilidad solo se copia. Elige el lado y, si quieres, un atajo | Brisa mira un número que macOS cambia con cada copia, y solo lee lo copiado cuando cambia |
| **Esconder íconos de la barra** | Elige qué íconos guardar: los de tus apps y algunos de Apple, como el Wi-Fi, la batería, el sonido o Bluetooth. Una flecha en la barra de menús los saca con un clic, y se vuelven a esconder solos a los 5, 10 o 30 segundos, o solo cuando hagas clic. Con el clic derecho en la flecha se abren sus opciones | Con los íconos escondidos no hay nada en marcha, salvo una comprobación cada medio minuto si escondes el aviso de privacidad. Brisa solo mira si estás usando alguno mientras están a la vista |
| **Bloquear el teclado** | Apaga todas las teclas, también las de volumen y brillo, para poder limpiarlo. El mouse y el trackpad siguen funcionando, y se desbloquea con el mismo interruptor, en la ventana o en el panel de la barra de menús | macOS le da las teclas a Brisa, que las descarta. Si Brisa se cierra, el teclado vuelve |

- El desplazamiento, el clic central, los gestos, cambiar de ventana y bloquear el teclado necesitan el permiso de **Accesibilidad**. macOS lo pide al activarlos.
- El clic con dos botones funciona como `Emulate3Buttons` en Linux: al bajar el primer botón espera hasta 50 ms por si llega el otro. Si lo sueltas o empiezas a arrastrar, no espera más. Un clic normal llega a la app tal cual, sin copiarlo. Solo afecta al mouse: los clics del trackpad pasan intactos. Viene apagado. Los gestos con el mouse esperan lo mismo.
- Los videos en pausa de Safari a pantalla completa responden al clic sin encender nada. La capa de Texto en vivo los tapa y se queda con los clics; Brisa separa unos puntos el momento de soltar para que lleguen a la página. Solo ocurre con esa capa puesta, y la consulta se hace mientras presionas, sin retrasar el clic.
- Los bordes del trackpad solo cuentan con un dedo que se apoya en los últimos 4 mm y se mueve unos 6 mm a lo largo del borde. No responden si acabas de escribir (Brisa mira cuánto hace de la última tecla, no cuál fue), si presionas o si hay otro dedo. Ya deslizando, el dedo puede apartarse un poco. El puntero se queda quieto durante el gesto. No funciona en el borde del Magic Mouse. La vibración necesita un trackpad Force Touch; en los demás, todo funciona igual pero sin vibrar.
- Cambiar de canción y de escritorio ocurre una vez por deslizamiento. Con las ventanas, eliges al deslizar y vas a la elegida al levantar el dedo. Pegar algo copiado y el temporizador también ocurren al levantarlo, y solo entonces: regresa hasta el principio, aparta el dedo del borde o presiona <kbd>Esc</kbd> para no hacer nada. Si una esquina está en uso, los toques ahí no hacen clic en lo que haya debajo, pero presionar sí, y un deslizamiento que empieza en ella no cuenta como borde.
- Cambiar de pestaña, deshacer y mover el cursor mandan los atajos de siempre (⌃ Tab, ⌘ Z, ⇧ ⌘ Z y las flechas) a la app que está delante, así que dependen de ella: algunas rehacen con otro. Con el teclado bloqueado no se manda nada. Recorrer la página mueve lo que haya bajo el puntero. En los laterales va en el mismo sentido que con dos dedos, según el «Desplazamiento natural» de macOS y lo que invierta Brisa; en los de arriba y abajo, avanza hacia la derecha.
- Si una app tiene bordes propios, cuenta la que está delante al apoyar el dedo, aunque aparezca otra a mitad del gesto. macOS avisa a Brisa de cuál es al cambiar; si no agregaste ninguna, Brisa ni siquiera escucha. Al agregar un navegador, el borde de abajo empieza cambiando de pestaña, y en una app que abre texto sin formato, deshaciendo; se puede cambiar.
- Pegar desde un borde usa el historial del portapapeles, así que tiene que estar encendido, y manda <kbd>⌘V</kbd> a la app que está delante. Con el teclado bloqueado solo se copia. Mantén <kbd>⌥</kbd> mientras deslizas para afinar el temporizador de 5 en 5 segundos a partir de los minutos elegidos; si la mantienes desde el principio, cuenta desde 5 segundos. Hay un temporizador a la vez; se quita desde el panel de la barra de menús o con un deslizamiento corto en el mismo borde, no se guarda si sales de Brisa y no necesita permiso de notificaciones. Suena hasta que cierras la tarjeta, un minuto como mucho, con uno de los tonos de la app Reloj, que Brisa toma de macOS. Los sube unos 10 dB, porque están grabados más bajos que la música, sin tocar tu volumen. Mientras suena pausa lo que esté en «Ahora suena» y lo reanuda al cerrarla; para eso solo mira qué apps están usando el sonido. No es un temporizador del Reloj: en la Mac, Apple no da a otras apps forma de poner uno. Brisa se despierta una vez por minuto para cambiar el número. Si la Mac duerme cuando acaba, suena al despertar.
- Viene apagado: entra con un dedo desde un borde hacia el centro, rápido y recto, y levántalo para ver las notas o hacer cualquiera de las acciones de las esquinas, igual en todas las apps. Se parece mucho a mover el puntero; Brisa los distingue porque el dedo se levanta todavía en marcha y, ante la duda, no hace nada. El puntero se esconde ese instante y reaparece donde estaba; si no era el gesto, sale donde lo hayas llevado.
- Con mucha luz en la habitación, macOS apaga la del teclado y no deja cambiarla.
- Adelantar va de 5 en 5 segundos. Se lo pide a lo que macOS tenga en «Ahora suena», con `MediaRemote`, un framework privado de Apple, y depende de que la app lo acepte. Si Música o Spotify no lo aceptan, Brisa se lo pide directamente, y macOS pide el permiso de Automatización la primera vez. Si no lo acepta YouTube en Safari, mueve la barra del video, que tiene que estar en la pestaña visible de alguna ventana. Brisa no puede ver qué está sonando.
- Al cambiar de ventana, un toque rápido vuelve a la anterior sin que se vea el panel. Con el panel abierto: Shift va hacia atrás, las flechas se mueven, Return o Espacio eligen, Esc cancela y Suprimir cierra la ventana. También se puede elegir o cerrar con el mouse.
- El atajo puede ser cualquier tecla con ⌘, ⌥ o ⌃, menos ⌘ sola con una letra, un número o un signo: ⌘C o ⌘Q dejarían de funcionar en todas las apps. Con ⌘ Tab, Brisa sustituye al cambio de apps de macOS y se lo devuelve al apagar la utilidad o al salir. Si Brisa se cerrara de golpe, vuelve al abrirla de nuevo o al iniciar sesión otra vez.
- Para ver las ventanas de todos los escritorios y saltar a ellas, Brisa usa funciones de macOS que Apple no documenta: una versión futura podría cambiarlas.
- Las notas del borde se guardan en esta Mac, en `~/Library/Application Support/Brisa/notas.json`. Con la sincronización encendida, Brisa le pide a la app Notas que las lea y las guarde, y es Notas quien las envía a iCloud. No hace falta tener Notas abierta: Brisa la abre escondida al abrir una nota, la cierra a los 12 segundos, más o menos, y hace lo mismo después de tus cambios, dejándola medio minuto para que iCloud los envíe. En ese rato su ícono sale en el Dock, porque macOS no deja evitarlo. Con Notas cerrada, un cambio hecho en el iPhone llega al abrir la nota, o al volver a una fijada pasados cinco minutos; si tienes Notas abierta tú, llega en unos segundos.
- Los atajos para las notas del borde y para el portapapeles están apagados hasta que los elijas en las opciones de cada uno. El de las notas saca la barra de su lado. Con una letra, un número o un signo pide dos de ⌘, ⌥ y ⌃, para no quitar teclas a otras apps. macOS solo avisa a Brisa de esas combinaciones, y no hace falta ningún permiso.
- Se ven hasta 8 notas; las demás están en «Más…», hasta las 30 notas más recientes de la carpeta. Las casillas son de verdad también en la app Notas: se marcan en Brisa, en la Mac o en el iPhone. Apple no ofrece una forma directa de hacerlo, así que Brisa usa el botón de casillas de la propia app Notas, como haría un lector de pantalla y sin traerla delante; para eso necesita el permiso de **Accesibilidad**. Sin él, las casillas se envían como los símbolos ☐ y ☑. Notas no avisa cuando cambia una casilla, así que Brisa las mira al abrir la nota y al volver de Notas. Si estás viendo otra nota en la app Notas, los cambios en casillas esperan a que salgas.
- El formato va y vuelve con la app Notas: negrita, cursiva, subrayado, tachado, ancho fijo, texto grande, enlaces, colores y listas con viñetas, con guiones y numeradas. Los títulos y encabezados puestos en Brisa llegan a Notas como texto grande en negrita, no como sus estilos «Título» y «Encabezado».
- Apple no permite crear desde otra app fotos, tablas, citas, resaltados, alineación ni los estilos de título de Notas. En las notas que tengan algo de eso puedes editar el texto en Brisa, y solo cambia esas palabras dentro de la app Notas, así que lo demás se queda como estaba; el formato se cambia en Notas. Las fotos y las tablas salen como una etiqueta que abre la nota en Notas. Necesita el permiso de **Accesibilidad**: sin él, las notas con listas, fotos o tablas son de solo lectura, y Brisa no puede saber si una nota tiene citas o resaltados, así que al editarla podrían perderse. Las notas compartidas son siempre de solo lectura.
- Los gestos con el mouse imitan los eventos del trackpad, que Apple no documenta: una versión futura de macOS podría cambiarlos. Respetan los gestos que tengas activados en Configuración del Sistema. Mientras están encendidos, los dos botones ya no sirven para arrastrar con el botón central.
- El bolsillo no mueve ni copia nada cuando sueltas un archivo en él: solo recuerda dónde está, en `~/Library/Application Support/Brisa/estante.json`. Al sacarlo a una carpeta decide Finder, como siempre: lo mueve si es el mismo disco y lo copia si es otro, o con <kbd>⌥</kbd>. El bolsillo sigue a un archivo que se mueve o cambia de nombre en el mismo disco. Si se borra, o se mueve a otro disco, lo marca como no encontrado. Si prefieres que olvide lo que sacas, actívalo en las opciones de Bolsillo de archivos. Brisa busca los archivos al abrir el bolsillo, al agregar algo y al sacarlo, no todo el rato. Para verlos venir, pide a macOS que le avise al arrastrar y al soltar, solo con el bolsillo encendido; no guarda nada, y arrastrar otra cosa, como una ventana o texto, no lo abre. Tampoco lo abre un archivo que agarras ya junto al borde, hasta que lo alejas y vuelves, o llegas a la pestaña.
- El historial del portapapeles cuenta desde que lo enciendes: apagado, Brisa no mira lo que copias. No se guarda nunca: los textos están en memoria y las imágenes en una carpeta temporal de tu Mac, y todo se borra al salir de Brisa o al apagar el historial. No guarda las claves que un administrador de contraseñas marca como secretas, ni lo que copias en el iPhone con el portapapeles universal. Una contraseña copiada de otro lado es un texto como cualquier otro, así que sí la guarda; puedes quitarla de la lista. Lo que ocupa demasiado no se guarda, y lo más antiguo se va para hacer espacio.
- El gesto de tres dedos, los bordes del trackpad y su vibración usan `MultitouchSupport`, un framework privado de Apple, porque macOS no ofrece otra forma. Una versión futura de macOS podría cambiarlo.
- Esconder íconos usa los mismos interruptores que **Configuración del Sistema → Barra de menús**, con funciones de macOS sin documentar, así que una versión futura podría cambiarlas. Está probado en macOS 27.3. De Apple se pueden esconder el Wi-Fi, la batería, el sonido, Bluetooth, AirDrop, los modos de enfoque, la duplicación de pantalla, Pantalla y Ahora suena; el reloj, el Centro de control y los avisos de cámara y micrófono se quedan, y Siri, Spotlight, Time Machine, la VPN y el clima solo se quitan en Configuración del Sistema. Los de apps que ya tenías apagados en Configuración del Sistema siguen apagados. Los de Apple se pueden elegir aunque los tuvieras quitados: salen solo con la flecha y, al apagar la utilidad, quedan como estaban. El aviso de que una app controla a otras, de macOS 27.3, también se puede esconder, pero viene apagado: es una señal de privacidad y sin él no te enterarás de una app que no esperas. macOS lo vuelve a poner a veces, por ejemplo al desbloquear, así que con esa opción encendida Brisa lo mira cada medio minuto, con el permiso de Accesibilidad; una actualización de macOS podría impedirlo. Si Brisa se cerrara de golpe, los escondidos vuelven al apagar la utilidad o salir de Brisa; también puedes encenderlos en Configuración del Sistema.
- «Consultar» y «Arrastrar con tres dedos», en los ajustes del trackpad, usan el mismo gesto.
- Al apagar una utilidad deja de ejecutarse en ese momento. Al salir de Brisa se apagan todas; cerrar solo la ventana no las apaga, porque Brisa sigue en la barra de menús.
- «Mantener despierta» se apaga al salir de Brisa y no se recuerda al volver a abrirla.
- «Bloquear el teclado» se desbloquea solo al bloquear la pantalla, al dormirse la Mac y al salir de Brisa, para que siempre puedas escribir tu contraseña. El botón de encendido y Touch ID no se pueden bloquear, y Bloq Mayús puede encender su luz. Si una app protege lo que escribes, como en un campo de contraseña, macOS le entrega las teclas igualmente: Brisa te avisa cuando pasa.
- Si tienes abierta otra app que haga lo mismo, como Scroll Reverser o MiddleClick, Brisa te avisa: usa solo una, porque invertir dos veces lo deja como estaba.
- Al pasar a la 1.12.0 desde una versión anterior, macOS pide los permisos una vez más, porque cambia la firma. A partir de ahí es siempre la misma.

## Qué limpia exactamente

> [!CAUTION]
> **Procede con precaución.** Lo que en esta tabla es **Definitivo** se borra al momento y no se puede recuperar. Lo que va a la papelera se puede recuperar hasta que la vacíes. Brisa lo dice en cada grupo antes de que marques nada; revísalo y, si dudas de algo, no lo marques. Ten una copia de seguridad, por ejemplo con Time Machine.
>
> Tú eliges qué se borra. Brisa se ofrece tal cual, sin garantía, y hasta donde permite la ley su autor no responde por los daños que cause su uso: lo dice la [licencia](LICENSE.md#no-liability).

| Categoría | Dónde | ¿Marcado? | Destino |
|---|---|---|---|
| Cachés | `~/Library/Caches`, `~/.npm/_cacache` | Sí | **Definitivo**; las apps las vuelven a crear |
| Cachés de herramientas | `~/.cache` | **No**, con aviso: algunos programas guardan ahí claves o modelos descargados | Papelera |
| Temporales | `/private/tmp`, `/private/var/tmp` y la carpeta temporal del usuario; solo lo tuyo que nadie tocó en 3 días y pasa de 100 KB | **No** | Papelera |
| Registros | `~/Library/Logs`, informes de errores | Sí | **Definitivo** |
| Restos de Xcode | `DerivedData`, `iOS DeviceSupport` | Sí | **Definitivo**; Xcode los vuelve a crear |
| Versiones archivadas de Xcode | `Archives` | **No**: sirven para leer los errores de lo que ya publicaste | Papelera |
| Simuladores | Los apagados, con sus apps y datos | **No** | **Definitivo** |
| Sistemas de simulador | Versiones de iOS, watchOS y demás que descargó Xcode; suelen contar como «Datos del sistema» | **No**, con aviso | **Definitivo**; se vuelven a descargar en Xcode |
| Restos de apps desinstaladas | Carpetas de `~/Library` con el identificador de una app que ya no está | **No**, con aviso | Papelera |
| Papelera | `~/.Trash` | **No** | **Definitivo** |

> [!WARNING]
> **Sistemas de simulador:** al quitar uno, sus simuladores dejan de funcionar hasta que lo descargues otra vez.
> **Restos de apps:** puede haber datos tuyos, como bases de datos de Docker o partidas guardadas. Solo se ofrecen si no queda ninguna app del mismo fabricante, pero revisa cada carpeta.

Queda fuera a propósito:

- **Cachés de Apple**, salvo la de Safari.
- **Cachés de apps abiertas.** Se comprueba otra vez justo antes de limpiar.
- **«Purgar» la memoria.** macOS la vuelve a llenar enseguida; lo que ayuda es cerrar apps.
- **La caché de DNS y `sleepimage`.** Piden permisos de administrador y no dan espacio útil.
- **Los `.DS_Store`.** Casi no ocupan y guardan cómo ves cada carpeta.

## Carpetas de desarrollo

Una carpeta solo cuenta si la acompaña el archivo que demuestra que se puede recrear. Un `build` o un `vendor` cualquiera no se toca.

| Lenguaje | Carpetas | Se reconoce por |
|---|---|---|
| Python | `.venv`, `venv`, `env` | `pyvenv.cfg` dentro |
| Python | `.tox`, `.nox` | `tox.ini`, `noxfile.py` o `pyproject.toml` |
| JavaScript y TypeScript | `node_modules`, `.next`, `.nuxt`, `.svelte-kit`, `.turbo`, `.parcel-cache`, `.angular` | `package.json` |
| Go | `vendor` | `go.mod` y `modules.txt` dentro |
| Rust | `target` | `Cargo.toml` |
| Java y Kotlin | `target`, `build`, `.gradle` | `pom.xml` o archivos de Gradle |
| Swift | `.build`, `Pods` | `Package.swift` o `Podfile` |
| C y C++ | `build`, `cmake-build-*` | `CMakeCache.txt` dentro |
| .NET | `bin`, `obj` | `*.csproj`, `*.fsproj` o `*.vbproj` |
| PHP | `vendor` | `composer.json` y `autoload.php` dentro |
| Dart y Flutter | `.dart_tool`, `build` | `pubspec.yaml` |
| Elixir | `_build`, `deps` | `mix.exs` |
| Zig | `.zig-cache`, `zig-out` | `build.zig` |
| Terraform | `.terraform` | `*.tf` |

Incluye además las descargas comunes de cada herramienta, como `~/go/pkg/mod`, `~/.cargo/registry` o `~/.gradle/caches`.

- Si la carpeta está guardada en Git, no se ofrece.
- La búsqueda baja hasta ocho niveles y no entra en carpetas ocultas ni en `~/Library`.

### Historial de Git

Quitar un `.git` elimina **todos los commits locales** de ese proyecto; los archivos se quedan. Por eso:

- nunca viene marcado;
- muestra los archivos con cambios, lo apartado con *stash*, los commits y etiquetas sin subir y si no tiene servidor remoto; si Git no contesta, lo dice;
- queda bloqueado si hay *worktrees* que dependen de él;
- pide aceptar un aviso antes de continuar.

## Organizar

**Archivos por tipo** reparte los archivos sueltos en Imágenes, Videos, Audio, Documentos, Código, Datos, Comprimidos, Ejecutables, Fuentes, Torrents y Otros. No entra en subcarpetas ni toca archivos ocultos, enlaces o descargas a medias.

**Proyectos por tecnología** detecta Django, FastAPI, Python, Next.js, React, Vue, Node, Rust, Go, C-Cpp, Swift, PHP, Java, .NET, Flutter y Fullstack. No hay ninguno marcado, porque mover un proyecto puede romper rutas guardadas y entornos virtuales. Los que tienen *worktrees* de Git no se mueven.

- Se puede empezar desde Inicio, desde Organizar o desde la barra de menús. Las tres comparten el mismo historial y nunca ordenan dos cosas a la vez.
- Nunca sobrescribe: si el nombre existe, agrega un número y lo dice antes.
- Los archivos bloqueados en Finder se saltan, y la propuesta lo avisa.
- **Deshacer** revierte la última organización de cada carpeta. Se guardan las 20 más recientes. Dice qué archivos ya no estaban y cuáles regresaron con otro nombre.
- No acepta tu carpeta personal entera, `~/Library`, carpetas ocultas, repositorios de Git ni carpetas de dentro, ni carpetas que sean un proyecto. iCloud Drive sí.

## Seguridad

- **Lista blanca.** Solo se retiran elementos que están directamente en carpetas conocidas; todo lo demás se rechaza.
- **Sin atajos.** Las rutas se resuelven antes de actuar, así que un enlace simbólico no puede desviar un borrado.
- **Doble comprobación.** Lo que se vio en la búsqueda se verifica otra vez al actuar.
- **Papelera primero para lo que pueda ser tuyo.** Solo son definitivos lo que las apps vuelven a crear, los registros, los simuladores, sus sistemas y vaciar la papelera, y la tecla Return nunca lo confirma.
- **Procesos del sistema bloqueados.** Cerrar una app es un cierre normal, que te deja guardar. Forzarlo es aparte y pide confirmación.
- **Restos con posibles datos tuyos** aparecen sin marcar al desinstalar.
- **Sin telemetría.** Brisa solo se conecta a GitHub, y solo cuando haces clic: para preguntar el número de la última versión y, si decides actualizar, para descargarla. No envía datos tuyos ni de tu Mac, aunque GitHub ve tu dirección IP, como cualquier web.

## Releases

Las versiones publicadas aparecen en la pestaña **Releases** del repositorio, y los cambios de cada una en [CHANGELOG.md](CHANGELOG.md).

| Versión | Requisitos | Contenido |
|---|---|---|
| **2.10.0** | macOS 26 o posterior | Al limpiar, cada grupo dice si se puede recuperar: [ver cambios](CHANGELOG.md#2100) |
| **2.9.0** | macOS 26 o posterior | Escribir a soporte desde Ajustes o el menú Ayuda: [ver cambios](CHANGELOG.md#290) |
| **2.8.1** | macOS 26 o posterior | Copiar texto de las notas vuelve a funcionar: [ver cambios](CHANGELOG.md#281) |
| **2.8.0** | macOS 26 o posterior | Una alarma que se oye por encima de la música, y quitar el temporizador con un gesto: [ver cambios](CHANGELOG.md#280) |
| **2.7.0** | macOS 26 o posterior | Pegar algo copiado y poner un temporizador desde un borde, y gestos que aciertan más: [ver cambios](CHANGELOG.md#270) |
| **2.6.3** | macOS 26 o posterior | Los dibujos de los gestos gastan la mitad y las pestañas del borde salen antes: [ver cambios](CHANGELOG.md#263) |
| **2.6.2** | macOS 26 o posterior | El historial del portapapeles no guarda nada de cuando estaba apagado: [ver cambios](CHANGELOG.md#262) |
| **2.6.1** | macOS 26 o posterior | Cambiar de ventana sale en la mitad de tiempo: [ver cambios](CHANGELOG.md#261) |
| **2.6.0** | macOS 26 o posterior | Historial del portapapeles, el Bolsillo por su cuenta y un menú con las utilidades que elijas: [ver cambios](CHANGELOG.md#260) |
| **2.5.0** | macOS 26 o posterior | Animaciones que muestran cada gesto, y Proyectos mucho más rápido: [ver cambios](CHANGELOG.md#250) |
| **2.4.0** | macOS 26 o posterior | El Bolsillo se abre al acercar archivos, y con fluidez: [ver cambios](CHANGELOG.md#240) |
| **2.3.0** | macOS 26 o posterior | El estante se llama ahora Bolsillo: se abre solo y se eligen varios archivos a la vez: [ver cambios](CHANGELOG.md#230) |
| **2.2.0** | macOS 26 o posterior | Formato de la app Notas en las notas del borde, y estante de archivos: [ver cambios](CHANGELOG.md#220) |
| **2.1.0** | macOS 26 o posterior | Casillas de verdad en la app Notas, y sincronización más rápida: [ver cambios](CHANGELOG.md#210) |
| **2.0.0** | macOS 26 o posterior | Nueva imagen, y lo que va a pasar siempre a la vista: [ver cambios](CHANGELOG.md#200) |
| **1.21.0** | macOS 26 o posterior | Reordenar las notas del borde arrastrándolas: [ver cambios](CHANGELOG.md#1210) |
| **1.20.0** | macOS 26 o posterior | Esconder íconos de la barra de menús y, en pruebas, entrar desde un borde del trackpad: [ver cambios](CHANGELOG.md#1200) |
| **1.19.0** | macOS 26 o posterior | Más acciones en los bordes del trackpad, y distintas en cada app: [ver cambios](CHANGELOG.md#1190) |
| **1.17.0** | macOS 26 o posterior | Liberar espacio en dos clics: [ver cambios](CHANGELOG.md#1170) |
| **1.16.1** | macOS 26 o posterior | Las notas del borde ya se ocultan a pantalla completa: [ver cambios](CHANGELOG.md#1161) |
| **1.16.0** | macOS 26 o posterior | Elegir el lado de las notas del borde y ocultarlas a pantalla completa: [ver cambios](CHANGELOG.md#1160) |
| **1.15.0** | macOS 26 o posterior | Elegir qué hace cada borde y cada esquina del trackpad: [ver cambios](CHANGELOG.md#1150) |
| **1.14.0** | macOS 26 o posterior | Bloquear el teclado para limpiarlo, y notas que gastan menos: [ver cambios](CHANGELOG.md#1140) |
| **1.13.0** | macOS 26 o posterior | Notas de cristal, y sin tener abierta la app Notas: [ver cambios](CHANGELOG.md#1130) |
| **1.12.0** | macOS 26 o posterior | Brisa se actualiza con un clic: [ver cambios](CHANGELOG.md#1120) |
| **1.11.1** | macOS 26 o posterior | Cambiar de ventana rápido ya no se queda en la misma: [ver cambios](CHANGELOG.md#1111) |
| **1.11.0** | macOS 26 o posterior | Buscar actualizaciones: [ver cambios](CHANGELOG.md#1110) |
| **1.10.1** | macOS 26 o posterior | Lo que borras en Notas desaparece antes del borde: [ver cambios](CHANGELOG.md#1101) |
| **1.10.0** | macOS 26 o posterior | Notas en el borde de la pantalla, también en el iPhone: [ver cambios](CHANGELOG.md#1100) |
| **1.9.1** | macOS 26 o posterior | Miniaturas al momento al cambiar de ventana: [ver cambios](CHANGELOG.md#191) |
| **1.9.0** | macOS 26 o posterior | Vibración al usar los bordes del trackpad: [ver cambios](CHANGELOG.md#190) |
| **1.8.0** | macOS 26 o posterior | Ordenar desde la barra de menús y nuevo diseño: [ver cambios](CHANGELOG.md#180) |
| **1.7.0** | macOS 26 o posterior | Cambiar de ventana como con Alt + Tab, con el atajo que elijas: [ver cambios](CHANGELOG.md#170) |
| **1.6.0** | macOS 26 o posterior | Volumen y brillo también desde los bordes de arriba y abajo: [ver cambios](CHANGELOG.md#160) |
| **1.5.0** | macOS 26 o posterior | Brisa también en inglés: [ver cambios](CHANGELOG.md#150) |
| **1.4.0** | macOS 26 o posterior | Volumen y brillo desde los bordes del trackpad: [ver cambios](CHANGELOG.md#140) |
| **1.3.2** | macOS 26 o posterior | Los videos en pausa de Safari vuelven a responder al clic: [ver cambios](CHANGELOG.md#132) |
| **1.3.1** | macOS 26 o posterior | Cierra siempre los hilos de las utilidades y deja de medir al salir de cada pantalla: [ver cambios](CHANGELOG.md#131) |
| **1.3.0** | macOS 26 o posterior | Interfaz más simple, nuevo aspecto y un escritorio por gesto del mouse: [ver cambios](CHANGELOG.md#130) |
| **1.2.1** | macOS 26 o posterior | Ajustes en la ventana, arranque silencioso y utilidades más coherentes: [ver cambios](CHANGELOG.md#121) |
| **1.2.0** | macOS 26 o posterior | Utilidades: [ver cambios](CHANGELOG.md#120) |
| **1.1.0** | macOS 26 o posterior | Rediseño, bienvenida, íconos propios y menos consumo: [ver cambios](CHANGELOG.md#110) |
| **1.0.0** | macOS 26 o posterior | Primera versión: [ver cambios](CHANGELOG.md#100) |

### Buscar actualizaciones

Haz clic en **Buscar actualizaciones** en Ajustes, o elige esa opción en el menú Brisa o en el menú ⋯ del panel de la barra. Si hay una versión nueva, **Actualizar Brisa** la descarga, cambia la app y la vuelve a abrir. Brisa nunca busca ni se actualiza por su cuenta.

Antes de cambiar nada comprueba que la app nueva lleva el mismo certificado que las releases de Brisa, que nadie la modificó y que es la versión anunciada. Si algo no encaja, tu versión se queda como estaba. Funciona con Brisa en `/Applications` o `~/Applications`, desde la versión 1.12.0; para pasar de una anterior, instálala tú una vez, como se explica a continuación.

### Descargar e instalar

1. Descarga [`Brisa.dmg`](https://github.com/sergionvte/Brisa/releases/latest/download/Brisa.dmg), siempre la última versión, y ábrelo.
2. Arrastra Brisa a la carpeta Aplicaciones que sale al lado.

Si quieres comprobar que el archivo llegó bien, descarga [`Brisa.dmg.sha256`](https://github.com/sergionvte/Brisa/releases/latest/download/Brisa.dmg.sha256) en la misma carpeta y ejecuta esto en ella:

```bash
shasum -a 256 -c Brisa.dmg.sha256
```

El `Brisa-X.Y.Z.zip` de cada release es el que descarga Brisa para actualizarse; tú no lo necesitas.

> [!IMPORTANT]
> Las releases van firmadas con un certificado propio de Brisa, que no es de Apple, y **no están notarizadas por Apple**, así que macOS puede bloquearlas en otras Mac. Distribuirlas sin avisos requiere un certificado *Developer ID* y notarización. Mientras tanto, en otro equipo lo recomendable es [compilar desde el código](#desde-el-código).

### Numeración

Se usa [SemVer](https://semver.org/lang/es/), `MAYOR.MENOR.PARCHE`:

- **MAYOR:** cambia algo que ya usabas o sube la versión mínima de macOS.
- **MENOR:** funciones nuevas.
- **PARCHE:** correcciones.

### Publicar una versión

1. Cambia `MARKETING_VERSION` en `project.yml` y suma 1 a `CURRENT_PROJECT_VERSION`.
2. Agrega la sección `## [X.Y.Z]` a `CHANGELOG.md`; será el texto de la release.
3. Actualiza la tabla de arriba.
4. Ten el certificado «Brisa» en el llavero: las releases se firman siempre con el mismo, indicado en `Core/UpdateInstaller.swift`; si no, las versiones instaladas se negarán a actualizarse.
5. Prepara los archivos en `dist/`, sin publicar nada:

   ```bash
   Tools/release.sh
   ```

6. Guarda los cambios, súbelos a `main` y publica. Necesita [GitHub CLI](https://cli.github.com) con la sesión iniciada:

   ```bash
   Tools/release.sh --publicar
   ```

El script pasa los tests, compila, verifica la firma y crea `Brisa.dmg` para instalarla, el `.zip` con el que se actualizan las copias instaladas y sus sumas SHA-256. Con `--publicar` crea también la etiqueta `vX.Y.Z` y la release. Se detiene si hay cambios sin guardar, commits sin subir o una versión repetida.

## Consumo

| Situación | Procesador | Memoria |
|---|---|---|
| Arrancada con la Mac, sin haber abierto nada | Sin actividad apreciable | unos 19 MB |
| Ventana cerrada después de usarla | Sin actividad apreciable | entre 45 y 66 MB, según lo que hayas abierto |
| Ventana abierta en Inicio o en Apps → Abiertas | entre el 0.5 y el 1.1 % de un núcleo | entre 45 y 57 MB |
| Ventana abierta en Utilidades o Ajustes | hasta el 0.1 % de un núcleo; alrededor del 10 % mientras se ve la animación de un gesto | entre 45 y 77 MB |
| «Notas en el borde» encendida, sin abrirlas | Sin actividad apreciable | incluida en «Ventana cerrada» |
| «Historial del portapapeles» encendido | menos del 0.05 % de un núcleo | menos de 1 MB más, y lo que copies: hasta 3 MB de texto |
| Abrir la ventana y analizar la Mac | alrededor de 0.5 s de un núcleo | incluida en las filas de la ventana |
| Preparar 1,000 archivos para ordenarlos | unos 0.03 s de un núcleo | menos de 10 MB mientras lo hace |
| Escribir en una nota | menos de 0.01 s de un núcleo por letra, también en notas de 400 líneas | entre 1 y 15 MB más mientras escribes, según lo larga que sea |
| Teclado bloqueado | Sin actividad apreciable | menos de 1 MB más |
| Sincronizar una nota con el iPhone | unos 0.01 s de un núcleo cada vez; cada 10 segundos solo si tienes Notas abierta tú | la app Notas ocupa unos 77 MB más los segundos que está abierta |
| Panel de la barra abierto, al segundo | menos del 1 % de un núcleo | unos 40 MB |
| Panel «Cambiar de ventana» abierto, con 4 ventanas | unas 0.15 s de un núcleo por apertura | unos 9 MB más; al cerrarlo solo quedan las miniaturas, menos de 1 MB por ventana |

Medido en una MacBook con M2 y 8 GB, con la compilación final. Lo que lo hace posible:

- **Nada a la vista, nada en marcha.** `Monitor` solo tiene un temporizador mientras se ven Inicio, Apps → Abiertas o el panel. La lista de apps, que es lo más caro, solo se lee cuando se muestra. Si falta memoria, avisa macOS.
- **Sin imágenes grandes.** El fondo es un color liso y no hay bordes degradados, que ocupaban hasta 20 MB cada uno.
- **Al cerrar la ventana se suelta la interfaz** a los pocos segundos.
- **Nada se mueve solo.** Las animaciones responden a algo que haces y terminan, salvo las que muestran un gesto, que se repiten solo mientras están a la vista y con Brisa delante; las curvas de memoria y procesador son capas de Core Animation.
- **Solo se redibuja lo que cambia.** Cada medidor es una vista independiente y las lecturas se redondean a lo que se muestra.
- **Se recuerda a qué app pertenece cada proceso** en vez de preguntarlo en cada lectura.
- **El panel de ventanas se crea al abrirlo y se suelta al cerrarlo.** Solo quedan en memoria las miniaturas de las 16 ventanas más recientes, al tamaño en que se ven, y solo se renuevan al abrir el panel: entre un uso y otro no queda nada vigilando.

## Desarrollo

### Estructura

| Ruta | Contenido |
|---|---|
| `Core/` | Lógica sin interfaz: seguridad, búsqueda, limpieza, organizador, procesos y medidores |
| `App/` | Interfaz SwiftUI, barra de menús, temas, ícono y traducciones |
| `Tests/` | Tests de `Core`, con carpetas temporales |
| `Tools/` | `test.sh`, `install.sh`, `release.sh`, `pagina.py`, que escribe la página web en los dos idiomas, `capturas.sh`, que hace sus capturas en todos los temas con cifras inventadas, y `compartir.swift`, que dibuja la imagen de vista previa al compartir la página |
| `docs/` | La [página web](https://sergionvte.github.io/Brisa/es/), diseño, plan e imágenes |
| `project.yml` | Definición del proyecto para XcodeGen |

`Brisa.xcodeproj` no está en el repositorio porque se genera. Para trabajar en Xcode:

```bash
xcodegen generate && open Brisa.xcodeproj
```

### Tests

```bash
Tools/test.sh
```

Compila una vez y ejecuta los grupos en paralelo. Trabajan en carpetas temporales y no tocan tus archivos.

### Cómo agregar cosas

- **Un texto:** escríbelo en español con `String(localized:)` y agrega su versión en inglés en `App/Localizable.xcstrings`.
- **Un lenguaje:** una `Rule` nueva en `Core/DevFolders.swift` y su caso en `Tests/DevFoldersTests.swift`.
- **Una carpeta que limpiar:** `cleanupRoots` o `singleFolders` en `Core/SafetyPolicy.swift`, con su test.
- **Un tema:** un caso en `App/Theme.swift`.
- **Un ícono de la interfaz:** un caso en `App/BrisaIcon.swift`, sobre una cuadrícula de 24 puntos.
- **El ícono de la app:** `App/AppIcon.icon` se abre con Icon Composer, incluido en Xcode.

Toda acción que mueva o borre debe pasar por `FileOperations`, para que el simulacro pueda probarla antes.

## Así fue creciendo

| Fecha | Qué llegó |
|---|---|
| 22 de diciembre de 2026 | **Una Mac más ligera.** Limpiar a fondo, liberar memoria y cerrar lo que no se usa, viendo siempre qué se iba a borrar. |
| 23 de diciembre | **Las cosas pequeñas.** El clic central con los dos botones, como en Linux Mint, el scroll al gusto y la Mac despierta. |
| 26 de diciembre | **Los bordes del trackpad.** El volumen y el brillo con un dedo, justo en el borde para que no salten mientras trabajas. |
| 28 de diciembre | **Todo a la mano.** Las ventanas en miniatura, como Alt + Tab en Windows, y las notas en el borde de la pantalla. |
| 1 de enero de 2027 | **Un gesto y listo.** Pegar algo copiado o poner un temporizador sin levantar la mano del trackpad. |

## Preguntas frecuentes

**«Datos del sistema» ocupa muchísimo. ¿Se puede limpiar?**
En parte. Ahí macOS mezcla cachés, sistemas de simulador, contenedores y datos de apps; Brisa cubre los que se pueden identificar con seguridad. Lo que aparece como «macOS» es el propio sistema y no se toca.

**Ya limpié y sigo con el mismo espacio.**
Parte de lo que marcaste fue a la papelera: vacíala. macOS también puede tardar un poco en actualizar la cifra.

**¿Por qué una caché sale bloqueada?**
Su app está abierta. Haz clic en **Cerrar**, a su lado: cuando se cierra, Brisa vuelve a mirar y conserva lo que tenías marcado.

**¿Por qué Safari parece usar tan poca memoria?**
macOS ejecuta las pestañas como procesos aparte y Brisa no los suma.

**Quité un `.venv` o un `node_modules`. ¿Cómo lo recupero?**
Devuélvelo desde la papelera o usa el comando que Brisa muestra junto a cada carpeta.

**No puedo desinstalar una app.**
Si pertenece al administrador, Brisa no tiene permiso. Arrástrala a la papelera desde Finder.

**¿Dónde pido ayuda?**
Escribe a [brisa.support@icloud.com](mailto:brisa.support@icloud.com) o usa **Escribir a soporte** en Ajustes o en el menú Ayuda.

## Licencia

[PolyForm Noncommercial 1.0.0](LICENSE.md): Brisa es de **código disponible** y gratis para uso personal. No es «código abierto», porque no permite el uso comercial.

- **Puedes** usarla gratis para fines personales, leer el código, modificarlo y compartir gratis tu versión, conservando la licencia y el [aviso](NOTICE.md). También pueden usarla escuelas, organizaciones sin fines de lucro e instituciones públicas.
- **No puedes** venderla, incluirla en algo por lo que cobres ni usarla en una empresa sin permiso. Si lo necesitas, [abre un issue](https://github.com/sergionvte/Brisa/issues).
- **El nombre y el ícono no están incluidos:** si compartes una versión modificada, ponle otros.
- **Las versiones futuras** pueden tener otra licencia. Las ya publicadas con esta la conservan.

Esto es un resumen; lo que cuenta es el archivo [`LICENSE.md`](LICENSE.md), en inglés. Los reportes de problemas y las ideas son bienvenidos, pero por ahora [no se acepta código](CONTRIBUTING.md).

---

Una de [mis herramientas](https://github.com/sergionvte/tools/blob/main/README.es.md).
