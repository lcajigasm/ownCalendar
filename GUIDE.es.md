# ownCalendar para Mac

[Documentación web](https://lcajigasm.github.io/ownCalendar/) · [English](https://lcajigasm.github.io/ownCalendar/en/) · [Français](https://lcajigasm.github.io/ownCalendar/fr/) · [Deutsch](https://lcajigasm.github.io/ownCalendar/de/) · [Italiano](https://lcajigasm.github.io/ownCalendar/it/) · [Código MPL-2.0](LICENSE) · [Marca y gráficos reservados](NOTICE.txt)

Organiza tus eventos y tareas sin crear una cuenta. La agenda se guarda en tu Mac. La interfaz está en español. Prueba primero con datos ficticios y guarda una copia antes de importar.

## Ejecutar

Para instalar la versión publicada con Homebrew, ejecuta este comando.

```sh
brew install --cask lcajigasm/tap/owncalendar
```

Para actualizar con Homebrew, ejecuta

```sh
brew update && brew upgrade --cask lcajigasm/tap/owncalendar
```

Puedes descargar `ownCalendar-<versión>-universal.dmg` de la [última versión](https://github.com/lcajigasm/ownCalendar/releases/latest), abrirlo, arrastrar OwnCalendar a Aplicaciones y expulsar la imagen. La app universal para Apple Silicon e Intel requiere macOS 14 o posterior. Está firmada con Developer ID y notarizada por Apple. Los cambios de código o empaquetado en `main` generan también una imagen firmada en las [compilaciones de prueba](https://github.com/lcajigasm/ownCalendar/actions/workflows/preview.yml).

Si instalaste la app desde el DMG, guarda una copia JSON, cierra la app y sustituye la copia de Aplicaciones. Para verificar la descarga, coloca el DMG y SHA256SUMS de la misma versión en una carpeta vacía y ejecuta allí este comando. Continúa solo si aparece OK.

```sh
shasum -a 256 -c SHA256SUMS
```

Para crear la imagen localmente con Xcode, ejecuta el siguiente comando. Sin las variables de firma, la imagen local tiene firma ad hoc y no incluye el App Group.

```sh
scripts/package.sh
```

Desde el directorio del proyecto con Swift disponible en la terminal, ejecutar lo siguiente.

```sh
scripts/build.sh --clean
open .build/ownCalendar.app
```

El paquete Swift no descarga dependencias. El script compila en modo Debug, ejecuta las comprobaciones y firma la aplicación localmente con sandbox. Se puede abrir Package.swift en Xcode con su licencia aceptada. Para probar permisos y avisos hay que usar la app empaquetada con su Info.plist.

## Primer recorrido

![Editor de citas](docs/images/editor.png)

1. Elegir «Empezar sin conectar cuentas». Escribir «Dentista el próximo martes de 9 a 10 en Madrid» y pulsar Intro. Comprobar la interpretación, elegir calendario y guardar.
2. Probar «Tarea: Llamar a Ana cada dos viernes #Casa !30m». El prefijo identifica tareas, # elige lista y !30m indica minutos de aviso. @America/New_York selecciona zona horaria. El formulario manual evita la interpretación automática.
3. Cambiar entre vistas. Las flechas con Comando avanzan por periodo y ⌘T vuelve a hoy. En semana y mes, arrastrar una aparición a otro día. Pulsar sobre ella para editar. ⌘Z deshace la última operación de agenda. Los cambios se comparten entre ventanas.
4. En «Panel de tareas» consultar vencimientos, completar y reabrir. El panel incluye hasta un año futuro. En «Archivo» abrir el informe. Para agrupar por cliente, escribir etiquetas separadas por comas como «cliente=Ana, diseño».
5. En «Huecos» buscar tiempo libre en los siete días a partir de la fecha elegida. Los horarios son laborables de 9 a 18 según el calendario del sistema. Se cuentan todas las fuentes cargadas, incluso las ocultas.
6. Desde «Archivo» guardar una copia JSON antes de probar una importación. ICS transporta un subconjunto de las propiedades. El formato JSON conserva la agenda local completa. La importación puede actualizar elementos con el mismo UID y aparición.

![Panel de tareas pendientes](docs/images/tasks.png)

## Datos y limitaciones

- La base reside en Application Support dentro del contenedor de dev.owncalendar.mac. Se conservan las últimas 20 revisiones y hasta 14 copias diarias locales al abrir, activar o editar con datos. No hay proceso de copia cuando la app está cerrada. La copia en el mismo disco no protege frente a pérdida del equipo.
- «Recuperar ausentes» añade entradas que no existen. «Restaurar» reemplaza la agenda local. El archivo conserva series, excepciones y tareas sin terminar. Ninguna restauración escribe en cuentas externas.
- Los archivos JSON y CSV, los datos SQLite y las cachés contienen texto privado sin cifrado propio. Mantenerlos en una ubicación protegida. Los archivos exportados pueden incluir títulos y lugares privados. El historial de sugerencias se borra de la vista actual, pero las revisiones anteriores pueden conservarlo.
- EventKit recuerda la conexión y muestra citas de ±365 días y tareas pendientes con fecha. Usa «Nueva cita en Calendario» o «Editar en Calendario» para crear, cambiar o eliminar citas sin invitados en calendarios editables. Solo cambia la aparición elegida. Desconectar desactiva la reconexión. Al navegar por otras fechas también se cargan las citas del intervalo visible.
- Suscripciones webcal o HTTPS con autenticación básica opcional. Se guardan URL y credenciales en el Llavero y se descartan alarmas. No se siguen redirecciones. Las consultas continúan mientras la app esté abierta. Las reglas de repetición no admitidas pueden impedir importar un calendario completo.
- Las alarmas locales necesitan autorización y se programan para las próximas 60 alertas dentro de un año. Comprobar los avisos directamente antes de confiar en ellos. Las citas de clientes conectados conservan su propio sistema de avisos.
- No hay telemetría incorporada. Consulta [datos y permisos](docs/privacidad.md) para conocer las conexiones opcionales. Los títulos de las videollamadas y las URL recibidas no autorizan acciones por sí mismos.

La restauración SQLite solo acepta revisiones válidas de los esquemas 0 y 1. Si una migración falla, conserva la base y la copia pre-v1. Verifica primero la copia en una instalación de prueba. En una actualización comprueba los borradores, la cola y la búsqueda antes de borrar copias. Restaurar la agenda importa sus datos, sin reconstruir sesiones ni operaciones de sincronización pendientes.

## Páginas de prueba en este Mac

![Búsqueda de huecos para reservas](docs/images/availability.png)

Con Python 3.11 o posterior, seleccionar huecos futuros en «Huecos». Elegir reserva, sondeo o asistencia. Esta última utiliza una única fecha. Exportar las opciones a pagina.json. El archivo incluye título, horarios y límite de plazas. No contiene los eventos usados para calcularlos.

```sh
python3 Services/booking.py create /ruta/a/pagina.json
python3 Services/booking.py serve
```

![Formulario de reserva con selector de zona horaria](docs/images/booking.png)

Abrir en el mismo Mac el enlace impreso por create. El servidor escucha solo en 127.0.0.1:8765 y usa bookings.sqlite en el directorio actual. Las fechas usan la zona de la página. Añade ?zone=America/New_York al enlace para elegir otra. Las reservas exportadas caducan tras una hora. En páginas privadas usa python3 Services/booking.py invite ADMIN para generar un enlace por participante. Conservar en privado el código de administración. La persona invitada guarda su enlace de modificación y puede indicar cero plazas para cancelar. Solo el administrador puede exportar la lista de asistentes. Desde otra terminal, en el mismo directorio, se pueden ejecutar estas operaciones sustituyendo ADMIN por el código.

```sh
python3 Services/booking.py export ADMIN
python3 Services/booking.py decide ADMIN
python3 Services/booking.py revoke ADMIN
```

La decisión se aplica a sondeos y elige la opción más votada, con desempate por fecha más temprana. Se puede añadir el identificador de opción para decidir manualmente. El servicio trabaja con una instantánea. No actualiza el calendario del Mac, no comprueba cambios de disponibilidad posteriores ni envía correo. Evitar exponer el servidor de desarrollo a Internet. Para detenerlo usar Control+C.

## Verificación reproducible

```sh
scripts/build.sh --clean
.build/ownCalendar.app/Contents/MacOS/OwnCalendar --smoke-test
python3 -m unittest discover -s Services -v
python3 scripts/check_secrets.py
xcrun swift-format lint -r --strict Sources
```

La prueba de ventana necesita sesión gráfica y usa una base temporal. Las pruebas web usan una base efímera y un puerto local aleatorio. El análisis de secretos busca patrones conocidos y no sustituye una auditoría. Consulta GitHub Actions para comprobar los resultados remotos.

En GitHub Actions abre el resumen de la ejecución de macOS. Separa la compilación, los contratos simulados y las pruebas ejecutadas con bases temporales. Una prueba omitida queda sin verificar. Para repetir los contratos de Calendario, Recordatorios, videollamadas y Todoist sin credenciales ejecuta los comandos siguientes.

```sh
scripts/build.sh
"$(swift build --show-bin-path)/SyncChecks" --provider-contracts
python3 -m scripts.verify_sync
```

Consultar [el plan](TODO.md) y [la matriz de cobertura](docs/paridad.md) para el trabajo pendiente.

## Migración desde Calendario, BusyCal o Fantastical

![Revisión de coincidencias al importar ICS](docs/images/migration.png)

1. Guarda una copia de la aplicación anterior. En ownCalendar activa «Ver calendarios y tareas» para identificar las cuentas ya conectadas en el Mac. Comprueba los nombres, fechas y grupos desde «Gestionar calendarios». El acceso a estos orígenes es de lectura.
2. En la aplicación anterior exporta por separado cada calendario local a ICS. Evita importar lo que ya aparece a través del sistema. El comprobador compara UID y aparición dentro de la agenda local. Una cuenta externa y el ICS correspondiente podrían aparecer dos veces.
3. En Archivo elige Importar ICS, asigna el destino y revisa el recuento y el informe por elemento. Guarda el informe antes de continuar. Las propiedades sin editor no se pueden modificar en la interfaz. Comprueba asistentes, excepciones, avisos y adjuntos en el original. Si algo falla, deshaz con ⌘Z antes de otra edición.
4. Reconstruye cada filtro en el campo de búsqueda. Por ejemplo, escribe «todas tipo:evento tag:viajes lugar:Madrid» y pulsa el marcador. Para reproducir las plantillas, abre una cita representativa, ajusta la hora, repetición y avisos, pulsa Guardar plantilla y cancela el editor. Repite por cada lista.
5. Contrasta los recuentos en la misma zona y periodo. Exporta una copia JSON y comprueba su restauración con datos de prueba. Conserva la aplicación anterior hasta validar los flujos que utilizas.

## Funciones locales adicionales

![Informe de tiempo por calendario](docs/images/report.png)

- «Vista y aspecto» controla periodo, zona regional, densidad y agrupación visual. «Volver» permite recuperar el punto de partida al entrar en un día desde el año. En día o semana, haz doble clic para crear, arrastra para cambiar de hora y usa ⌥ al soltar para copiar. El borde inferior modifica la duración.
- Usa «fts:dent» para buscar por prefijo en el índice local o «alguna persona:Ana nota:viaje» para buscar por campos. El reemplazo muestra una simulación y afecta a series enteras.
- «Intercambiar por carpeta» compara una colección local con agenda-compartida.json. Elige una carpeta propia de confianza y un único calendario por carpeta. La última revisión compartida sirve de base para resolver conflictos. Repite la comparación en el segundo Mac antes de publicar. No hay sincronización automática ni pruebas en un segundo equipo.
- «Asistentes locales» genera un permiso por carpeta. Usa una carpeta privada vacía y ejecuta el servidor de entrada y salida estándar con `python3 Services/assistant.py /ruta/al/permiso`. Para importar el asunto y nombres de adjuntos de un correo local como borrador usa `--mail /ruta/mensaje.eml`. No se envían correos. En el panel pulsa Actualizar y revisa cada propuesta antes de guardarla. Revoca el acceso y elimina la carpeta cuando dejes de usar la integración.

## Proyecto Xcode

![Horario del día](docs/images/day.png)

Abre [ownCalendar.xcodeproj](ownCalendar.xcodeproj) y selecciona el esquema compartido OwnCalendar y el destino Mi Mac. El proyecto consume el producto local CalendarCore de Package.swift. Ejecuta `scripts/xcode.sh` para compilar Debug y Release en Apple Silicon, verificar las firmas y ejecutar las pruebas de ventana con datos temporales. Los registros quedan en .build/Debug.log y .build/Release.log. La firma ad hoc sirve para desarrollo local.

El empaquetado compila desde cero y comprueba los permisos firmados de la aplicación y sus dos extensiones. Exige Hardened Runtime y rechaza el permiso de depuración en Release. Compara el SHA-256 de la imagen con el resumen de la misma ejecución en GitHub Actions.

En día y semana puedes elegir cuántas horas caben en la ventana desde Jornada. Los botones de zoom vuelven al modo manual. La captura admite expresiones como «Tarea: Revisar en 3 días a las 9 cada mes #Casa !20m» y «Review day after tomorrow from 22 to 2 every week».

En Suscripciones ICS se puede pausar una fuente o reconstruir su caché. La reconstrucción omite los validadores HTTP y conserva la copia anterior hasta completar la nueva descarga. Los reintentos empiezan al minuto y duplican la espera hasta una hora.

## Enlaces y automatización

![Reglas de ubicación y etiquetado](docs/images/rules.png)

Abrir un archivo ICS presenta la simulación de importación. Los enlaces webcal abren el formulario de suscripción. Los siguientes enlaces abren la interfaz, sin escritura automática.

| URL | Resultado |
|---|---|
| `owncalendar://day?date=2026-12-16` | Día indicado |
| `owncalendar://search?q=tipo%3Atarea` | Buscar en el periodo de la ventana |
| `owncalendar://new?text=Viaje%20a%20Madrid` | Revisar borrador |
| `owncalendar://item?id=UUID` | Abrir el elemento local cuyo enlace se copió desde la ficha |

### Webhooks de reservas

El servicio guarda cada alta de página, respuesta, cambio, cancelación, resolución de sondeo y revocación en SQLite junto a la operación. Las entregas solo salen al ejecutar el trabajador. Usa el código administrativo de una página en OWNCAL_ADMIN, el destino HTTPS en OWNCAL_WEBHOOK y una clave privada en OWNCAL_SIGNING_KEY. Nunca guardes esas variables en el repositorio. Antes de activar la entrega revisa el historial, ya que el trabajador procesa también los cambios antiguos de la página.

- `python3 Services/hooks.py history` muestra el estado, los intentos y los códigos HTTP.
- `python3 Services/hooks.py deliver` procesa hasta cien entregas pendientes de esa página. Ejecútalo periódicamente para reintentar tras un fallo. La espera crece de 30 segundos a una hora.
- Para un receptor como Zapier usa la URL HTTPS de captura del flujo de destino. Verifica X-OwnCalendar-Signature como HMAC SHA-256 hexadecimal de X-OwnCalendar-Time, un punto y los bytes del cuerpo. Rechaza marcas de tiempo antiguas y deduplica por Idempotency-Key. Solo se ha probado con receptor simulado.

Los mensajes incluyen identificador, tipo, plazas, horas de inicio y una huella de la respuesta según el evento. El nombre y el enlace de modificación no se incluyen.

## Extensiones de macOS

![Permisos de Siri, Atajos y Spotlight](docs/images/permissions.png)

El proyecto Xcode incorpora Widgets.appex y Share.appex. La compilación local con firma ad hoc permite verificar los binarios y el empaquetado. Para el intercambio de datos se necesita un equipo de desarrollo con los tres identificadores de aplicación registrados y acceso al grupo `group.dev.owncalendar.mac`. El archivo Extensions/Provisioned.xcconfig selecciona los permisos de App Group para una compilación con perfiles de desarrollo válidos. Los perfiles Developer ID de las versiones publicadas están en Extensions/Profiles, y scripts/package.sh los integra al firmar. La compilación de Swift Package Manager empaqueta solo la aplicación principal.

Los widgets leen como máximo 200 apariciones locales de los próximos siete días. Se excluyen elementos ocultos, completados y externos. Las citas confidenciales se presentan como «Ocupado» sin nombre del calendario. La selección de calendarios admite una lista separada por comas. La extensión de compartir permite revisar texto, un enlace o un nombre de archivo. Guarda un borrador para la siguiente activación de la aplicación. No copia los archivos compartidos ni guarda una cita automáticamente.

Desde el menú Servicios de macOS, elige Crear borrador en ownCalendar para guardar texto seleccionado en Borradores recuperados. También puedes arrastrar un mensaje EML o un enlace al campo de captura. Del EML se conserva el asunto y, si hay un identificador válido, un enlace al mensaje. El borrador se marca como privado. Al seleccionar una cita local visible y no privada puedes añadir su enlace desde Notas rápidas. El sistema recibe el título y el identificador de la cita. La apertura desde Mail, Safari, Finder y Notas requiere validación interactiva.

### Aprobación de reservas

En Huecos selecciona Reserva y abre «Página y aprobación». Elige aprobación automática o manual y configura la pregunta y la dirección de respuesta. El comando de creación imprime la URL privada de la bandeja. La decisión requiere pulsar Aceptar o Rechazar. Visitar el enlace no modifica el estado. Los visitantes pueden volver a elegir otra fecha con su enlace privado o cancelar indicando cero plazas. La aprobación manual caduca tras una hora o al cerrar la página, lo que suceda antes.

Usa `python3 Services/mailbox_export.py ADMIN /ruta/privada` para exportar correos pendientes y recordatorios cuya hora haya llegado. Los archivos .eml son borradores sin enviar. Los enlaces de revisión son locales al Mac que ejecuta el servicio. Guarda la carpeta y los identificadores administrativos en privado.

### Invitaciones por archivo

![Editor de citas](docs/images/editor.png)

En Archivo → Invitaciones abre un ICS con un evento, UID, DTSTAMP, organizador y método REQUEST, REPLY, COUNTER o CANCEL. También puedes acceder a las pendientes desde Avisos locales. Comprueba el origen en el correo antes de aplicar cambios. Introduce tu dirección invitada para preparar la respuesta. Aceptar una propuesta modifica la cita local. El organizador debe preparar después la convocatoria actualizada en el editor. Usa direcciones separadas por comas sin espacios. Guardar un evento no envía correo. En el editor, Guardar borrador conserva los datos sin añadir la cita. En Invitación por correo puedes guardar un EML o abrir el servicio de correo del Mac con los destinatarios y el ICS preparados. Confirma la dirección de salida y el envío en ese cliente. Solo afectados limita los destinatarios del correo. El ICS sigue incluyendo la lista de participantes, las notas y el lugar. Selecciona una sola aparición de la serie para que la actualización o cancelación incluya su fecha original. La cancelación enviada a invitados y la eliminación local son acciones independientes. Guarda también el evento para conservar el número de revisión. No se ha comprobado el envío externo.

### Conector de Zapier

Configura Catch Raw Hook como receptor del trabajador de reservas. En el paso Python de Code by Zapier copia el contenido de Services/zapier.py. Asigna raw al cuerpo original, timestamp a X-OwnCalendar-Time, signature a X-OwnCalendar-Signature, key a Idempotency-Key y secret al mismo secreto privado del trabajador. Limita el acceso a la configuración del flujo. El margen de entrega es de cinco minutos. Usa Increment Value en Storage by Zapier con delivery_key como clave e incremento 1. Filtra por resultado igual a 1 antes de ejecutar acciones y pasa id al destino como clave idempotente. Si falla una acción después del incremento, reintenta desde esa acción. Las pruebas locales simulan el receptor y comprueban que los reintentos producen la misma clave. El historial HTTP acredita la recepción del hook, no el resultado de los pasos posteriores.

### Entrada de correos reenviados

Ejecuta `python3 Services/inbound.py register --domain correo.example.org` con un dominio propio. Conserva la dirección y la clave privada por separado. Configura el agente de transporte de correo para entregar el mensaje original por entrada estándar a `python3 Services/inbound.py receive`, con RECIPIENT igual al destinatario del sobre, sin interpolar cabeceras en comandos. Usa en todas las operaciones la misma ruta absoluta de base de datos mediante --db en un directorio privado. No se configura DNS ni un servidor SMTP.

Con la clave en OWNCAL_MAIL_KEY, usa `python3 Services/inbound.py review` para revisar los candidatos JSON antes de introducirlos en captura rápida o importar el ICS. El reconocimiento de texto es heurístico. Los ICS se conservan como texto sin ejecutar. Del resto de adjuntos solo se retienen el nombre y el tipo. El original se descarta al procesarlo. Los borradores se deduplican por dirección y Message-ID mientras se conservan. Usa discard --id con el identificador de borrador para borrarlo, o revoke para retirar la dirección y todos sus borradores. La limpieza se ejecuta al abrir la base de datos. Programa purge diariamente para eliminar borradores de más de 30 días incluso sin tráfico. El servidor de correo y las copias externas tienen sus propias políticas de retención.

### Ensayo de restauración del servicio

Ejecuta `python3 Services/snapshot.py bookings.sqlite copia.sqlite` y luego `python3 Services/snapshot.py copia.sqlite ensayo.sqlite` en una carpeta privada. Repite con inbound.sqlite usando otros destinos. Las copias incluyen claves, mensajes y trabajos pendientes. Almacénalas cifradas y aplica una política de caducidad. El comando usa la API de respaldo de SQLite, verifica integridad y referencias y rechaza destinos existentes. Solo restaura copias de confianza.

Compara respuestas y entregas pendientes con los trabajadores detenidos. Revisa las revocaciones y los borrados posteriores a la copia, así como entregas que ya se procesaron. Restablece esos cambios antes de habilitar tráfico. En caso de fallo conserva la base original y vuelve a apuntar los procesos a ella. Las pruebas de servicio ensayan esta recuperación con datos sintéticos.

### Automatización

Consulta el [catálogo de teclado, menús, enlaces, AppleScript y Raycast](docs/automatizacion.md).

### Equipos y páginas de reservas

Ejecuta `python3 Services/teams.py create --quota 10` en la carpeta de la base de reservas. Guarda el secreto de propietario en OWNCAL_TEAM. No compartas la base ni concedas acceso de consola a usuarios externos. Esta administración local presupone un operador de confianza. Los administradores que controlan SQLite pueden modificar todas las organizaciones.

Usa los siguientes subcomandos de `python3 Services/teams.py`.

| Acción | Resultado |
|---|---|
| `invite editor` o `invite reader` | Genera un identificador y una clave individual para OWNCAL_TEAM |
| `members` | Muestra los miembros activos al propietario |
| `save consulta --file pagina.json` | El propietario guarda o reemplaza la plantilla exportada desde Huecos |
| `list` y `read consulta` | Cualquier miembro consulta las plantillas de su equipo |
| `publish consulta` | Propietario y editores reciben token público y clave administrativa de la página |
| `delete consulta` | Retira la plantilla y conserva las páginas publicadas |
| `remove ID` | Retira al miembro y desactiva sus páginas y claves administrativas |

Guarda secret y recovery por separado al crear una cuenta. OWNCAL_TEAM admite la clave principal o una sesión de una hora generada con login. logout cierra esa sesión. logout-all y reset-recovery requieren la clave principal. Para recuperar el acceso, usa recovery en OWNCAL_TEAM y ejecuta recover. Se renuevan ambas claves y se anulan las sesiones.

export genera JSON con las páginas y respuestas propias. El propietario obtiene las de todo el equipo. Con la clave principal, erase ID borra la cuenta y sus páginas. Para el propietario, ID es el valor team de login y se borra toda la organización. Para los demás es member. Guarda el archivo en una ubicación protegida antes de borrar.

La API local acepta las mismas acciones de cuenta por POST con JSON y Authorization Bearer. Para erase incluye confirm. Para leer o publicar una plantilla usa read o publish con name.

```sh
python3 Services/teams.py login
curl -H "Authorization: Bearer $OWNCAL_TEAM" -H "Content-Type: application/json" \
  -d '{"action":"list"}' http://127.0.0.1:8765/api/account
```

Con OWNCAL_ADMIN, el trabajador actualiza confirmadas.ics en una subcarpeta privada cada minuto. El archivo refleja altas y cancelaciones. Usa --interval 0 para una sola pasada y --outbox para extraer borradores EML pendientes sin enviarlos. Los archivos ya exportados se gestionan por separado.

```sh
python3 Services/worker.py ./reservas --interval 60 --outbox
```

Cada publicación utiliza una copia de la plantilla. Actualiza la disponibilidad desde el Mac antes de reutilizarla. La cuota cuenta páginas activas, incluidas las caducadas hasta su revocación. Las reservas existentes siguen bloqueando su franja dentro del equipo al retirar el enlace.

En Huecos selecciona los calendarios que bloquean y el calendario destino de las reservas. La página recibe las horas disponibles, nombres de calendarios y datos del perfil. El visitante puede elegir su zona horaria. Con la clave de página en OWNCAL_ADMIN, ejecuta `python3 Services/calendar_export.py > confirmadas.ics` y revisa el resultado en Archivo → Importar ICS. El archivo incluye solo reservas aprobadas y omite los datos de contacto. Reimportarlo actualiza los identificadores existentes. Las cancelaciones posteriores deben retirarse manualmente en el Mac.

### Series de iCalendar

Las reglas diarias, semanales, mensuales y anuales admiten intervalo, número de apariciones o fecha límite, días de la semana, posiciones positivas y negativas sobre los días elegidos e inicio de semana. Las reglas mensuales y anuales admiten ordinales como el segundo lunes. Se aplican las exclusiones después de contar las apariciones y se incorporan las fechas adicionales sin duplicarlas. El editor permite quitar la selección de días importada. Cambiar la frecuencia descarta esa selección.

La caché en memoria guarda únicamente fechas. La clave incluye periodo consultado, regla, zona y duración. Cada consulta aplica las excepciones y los datos actuales del evento. Las series con recuento recorren los periodos desde el inicio para respetar el límite. La expansión se acota a 100 000 periodos y 500 000 días candidatos por consulta. Las consultas que excedan esos límites pueden mostrar resultados parciales.

Las zonas con identificador conocido o alias X-LIC-LOCATION siguen las reglas del sistema. Se aceptan también zonas de desplazamiento fijo. Las zonas personalizadas conservan STANDARD y DAYLIGHT con fechas explícitas, RDATE o cambios anuales por mes y día fijo u ordinal. La tabla de transiciones anuales llega como mínimo al año 2400 y tiene un límite de 4096 entradas por zona. Los identificadores se derivan de la definición para distinguir zonas homónimas. La exportación incluye transiciones explícitas con un máximo de 200 cambios por zona. Para series sin UNTIL se usa un horizonte de diez años desde el inicio, con un año adicional de margen. El motor aplica BYMONTH, BYMONTHDAY, BYYEARDAY, BYHOUR, BYMINUTE y BYSECOND antes de BYSETPOS. Se rechazan frecuencias inferiores al día y filtros no implementados como BYWEEKNO.

### Contactos del Mac

En Personas y grupos pulsa Leer Contactos y busca por nombre, apodo, empresa, grupo o dirección. La captura rápida enlaza a la persona sin añadir correos. En el editor puedes asociar sin invitar, seleccionar una dirección o añadir las direcciones de un grupo. Desvincular retira la asociación local. Los correos añadidos a la cita se editan por separado y siguen contando para el historial. Las direcciones de la ficha personal aparecen como opciones de organizador y de respuesta.

El historial combina el identificador local con las direcciones de invitados y participantes. Si hay una aplicación registrada para el [esquema de BusyContacts](https://www.busymac.com/docs/busycontacts/56235-url-handler/), puedes abrir la ficha por correo o identificador. Se ha probado la codificación de enlaces con datos sintéticos. Falta validar la apertura con BusyContacts instalado y el acceso a una libreta real.

### Módulos Swift

El paquete local publica seis bibliotecas independientes y el producto agregado CalendarCore que enlaza Xcode. La aplicación y Checks importan los módulos que utilizan. Cada biblioteca depende únicamente de Domain o del sistema.

| Módulo | Responsabilidad |
|---|---|
| Domain | Agenda, reglas de calendario, intercambio iCalendar, tipos compartidos y contratos de proveedores |
| Storage | SQLite, migraciones, copias, validación y rotación |
| Sync | Conciliación de revisiones y publicación coordinada en carpetas compartidas |
| Providers | Adaptador de lectura, suscripciones ICS y previsión meteorológica |
| CalendarUI | Distribución de eventos, informes SwiftUI y proyección de datos para widgets |
| Automation | Captura de texto, navegación por enlaces y asociaciones con contactos |

Las ventanas, el estado de la sesión y los puentes con macOS están en Sources/OwnCalendar. Las extensiones de widgets y de compartir tienen destinos Xcode propios. Los servicios Python se ejecutan por separado desde Services.

Ejecuta `scripts/build.sh --clean` y `scripts/xcode.sh --clean` para crear directorios de compilación nuevos. La segunda comprobación lee los identificadores y los permisos de sandbox de los tres productos firmados en cada configuración. La firma local no acredita el acceso al App Group en un equipo aprovisionado.

### Conjuntos y etiquetas

![Calendarios por color en la vista mensual](docs/images/month.png)

En la barra lateral, configura los calendarios visibles, la vista, el filtro y la opción Solo tareas. Pulsa Guardar vista actual. Puedes definir destinos distintos para nuevas citas y tareas y asignar un atajo de ⌥⌘1 a ⌥⌘9. Los atajos se reservan por conjunto. Una captura que incluye un calendario explícito conserva ese destino.

Para asociar un conjunto con un lugar, activa la ubicación en la ventana, concede permiso y abre Ubicación y etiquetas. Elige radio y prioridad, y pulsa Usar lugar actual. Solo se activa una zona si el margen de precisión cabe dentro del radio. En caso de solapamiento se usa la prioridad más alta y, si coinciden, el identificador de conjunto para resolver el empate. Activar o abandonar un conjunto manualmente suspende los cambios automáticos hasta pulsar Reanudar ubicación. La activación se deshabilita al cerrar la ventana.

En el mismo panel, escribe un filtro y una etiqueta para previsualizar las coincidencias locales. Guardar la regla aplica la etiqueta al guardar desde el editor. Aplicarla también a las coincidencias actuales es opcional. Eliminar una regla conserva las etiquetas ya aplicadas. Se excluyen elementos con identidad remota.

### Elegir un conjunto en un widget

![Widgets](docs/images/widgets.png)

La galería muestra las vistas SwiftUI de la extensión. El día actual se distingue por el subrayado y la negrita. La prueba usa una carpeta temporal para intercambiar la instantánea, verifica los filtros y los enlaces de navegación y rechaza identificadores dañados. La instalación con firma local no permite comprobar el intercambio a través del App Group.

```sh
swift run WidgetChecks --preview
```

En una instalación con App Group aprovisionado, edita el widget y elige Conjunto guardado. Puedes restringirlo además mediante una lista de calendarios separada por comas. Los conjuntos con filtros de texto completo (fts) quedan en la aplicación. La instantánea comparte identificadores y nombres de conjunto, sin reglas ni coordenadas. Las citas confidenciales quedan fuera de los conjuntos del widget y aparecen como Ocupado en la agenda general. Próxima reunión busca citas con asistentes, conferencia o enlace. El botón de creación abre un borrador de tarea en Tareas y de cita en los demás widgets.

Las franjas confidenciales no incluyen el identificador de la cita, el calendario ni el tipo de elemento. Las que coinciden en inicio y fin aparecen una sola vez. Pulsar Ocupado abre el día. Al entrar en recuperación la app retira la instantánea compartida. Después de actualizar, abre la app para que genere una instantánea compatible.

### Ventanas y calendarios

![Ajustes de visualización](docs/images/appearance.png)

![Semana en modo claro](docs/images/week-light.png)

En Archivo abre Vista y aspecto. Elige el primer día de la semana, la región y el formato de hora automático, de 12 horas o de 24 horas. En Día o Semana pulsa ⇧⌘L para abrir la lista cronológica. Las regiones en_US y en_GB muestran los encabezados, las fechas y las etiquetas de accesibilidad de la lista en inglés. Los títulos de las citas y los nombres de los calendarios se conservan.

Si VoiceOver está activo al abrir una ventana, Día y Semana muestran la lista cronológica. Pulsa ⇧⌘L para cambiar de vista. La elección manual dura hasta que cierres esa ventana. Usa las flechas para elegir una fila e Intro o Espacio para abrirla. La etiqueta de cada tarea indica si está pendiente o completada. Con Diferenciar sin color, las tarjetas horarias incluyen el nombre del calendario y las tareas tienen un borde discontinuo.

![Lista cronológica en inglés con reloj de 12 horas](docs/images/chronological-en.png)

Abre una ventana con ⌘N. Cada ventana conserva su fecha, vista, búsqueda, selección, inspector y visibilidad de calendarios. Las ventanas comparten los datos de la agenda. Usa el menú contextual de la barra de herramientas para personalizar sus botones. ⌘J abre el selector de fecha y hora.

![Vista trimestral](docs/images/quarter.png)

En la barra lateral despliega una cuenta y activa o desactiva un calendario. El botón del ojo afecta a toda la cuenta. El menú contextual permite aislar un calendario o una cuenta y volver a mostrar todos. Las cuentas del Mac muestran calendarios con elementos en el intervalo leído. Las listas de tareas se distinguen mediante el icono de lista.

Selecciona una cita para abrir los detalles flotantes. Pulsa Acoplar para mantener el inspector a la derecha y seguir seleccionando elementos. Desacoplar vuelve a la presentación flotante.

En Gestionar calendarios puedes consultar el origen y la hora de la última lectura de cada colección externa. Si cambias una cita en otra aplicación, el inspector mostrará los nuevos datos en la siguiente lectura. Al desconectar el origen, sus detalles desaparecen. Si retiras el permiso de Calendario y mantienes el de Recordatorios, las tareas con fecha siguen disponibles cuando ownCalendar detecta el cambio.

![Miniagenda](docs/images/mini.png)

Abre el calendario de la barra de menús y pulsa Separar para mantener la miniagenda visible al cambiar de espacio. Ciérrala antes de compartir pantalla si muestra información privada. Activa Ocultar icono del Dock desde la miniagenda o los ajustes. Para recuperar el icono, desactiva la misma opción en la barra de menús. Abrir agenda vuelve a la ventana principal. Salir cierra la aplicación.

Para comparar dos agendas, abre dos ventanas y elige una fecha o una vista distinta en cada una. Pulsa Separar en la miniagenda. En el botón verde de la primera ventana elige la mitad izquierda de la pantalla en Split View. Selecciona la otra ventana a la derecha. Cada ventana necesita al menos 900 puntos de ancho. Si la miniagenda tapa una cita, arrástrala a otra posición.

## Sincronización directa con un servidor propio

![Conexión al servidor propio](docs/images/sync.png)

Para probar en un Mac, ejecuta desde el mismo directorio ambos comandos. El primero crea una cuenta en `sync.sqlite` y muestra su UUID y su clave una sola vez. Guarda la clave en un gestor de contraseñas.

```sh
python3 Services/sync_server.py register
python3 Services/sync_server.py serve
```

En la barra lateral abre **Sincronización directa…**, introduce `http://127.0.0.1:8766`, pega la clave, elige un calendario local y pulsa **Vincular y sincronizar**. Empieza con un calendario de prueba. Se combinan los elementos locales con los del servidor y los borrados se propagan. Una cuenta corresponde a un calendario. En otro Mac usa la misma clave y un calendario vacío. El servicio escucha únicamente en la interfaz local. Para varios equipos hace falta un proxy HTTPS de confianza que reenvíe las peticiones y la cabecera de autorización sin registrar su contenido. El cliente rechaza redirecciones.

Para anunciar un proxy HTTPS ya configurado en un Mac, ejecuta el siguiente comando en ese mismo equipo. Sustituye 8443 por el puerto del proxy. El certificado debe ser válido para el nombre local del Mac y de confianza para el cliente. Detén el anuncio con Control+C.

```sh
dns-sd -R ownCalendar _owncalendar._tcp local. 8443
```

Pulsa Buscar en la red local y permite el acceso cuando macOS lo solicite. La búsqueda dura veinte segundos. Elegir un servidor rellena la dirección y vacía la clave. Verifica el nombre y el puerto con quien administra el servidor antes de introducir la clave. Si la red bloquea Bonjour, escribe la URL HTTPS manualmente.

La aplicación abierta escucha avisos de cambios y consulta cada cinco minutos como respaldo. El servidor admite 120 peticiones por minuto por cuenta y hasta 512 000 caracteres de contenido en base64 por elemento. El cliente renueva las sesiones de 15 minutos. Si pierdes la clave, ejecuta `python3 Services/sync_server.py rotate --account UUID` con el identificador original y utiliza **Renovar clave** en todos los clientes.

El panel permite pausar, sincronizar, reintentar un envío y elegir qué versión conservar ante un conflicto. **Reconstruir caché** vuelve a leer el historial y conserva la cola local. Si el historial está incompleto, los envíos se suspenden. **Desvincular** conserva la agenda local y descarta la cola del vínculo. Comprueba los pendientes antes de desvincular. Consulta [qué datos se comparten](docs/privacidad.md).

Para reproducir la prueba de integración ejecuta `scripts/build.sh` y después `python3 -m scripts.verify_sync`. Se utilizan tres sesiones Swift de dos cuentas, dos bases temporales y puertos locales aleatorios.

![Permisos y publicaciones del calendario](docs/images/sharing.png)

Para compartir sin entregar la clave del propietario, registra otra cuenta en el mismo servidor y vincúlala a un calendario vacío en el cliente receptor. En Sincronización directa abre Compartir y suscribirse. Copia el UUID de la cuenta receptora y úsalo en la cuenta propietaria para conceder lectura, edición de títulos o delegación. Los delegados pueden conceder lectura y edición. Revocar un permiso retira también todos los accesos derivados.

Publicar para lectura crea un código para otras cuentas del servidor. En la cuenta receptora introduce el código, pulsa Suscribirme y selecciona el calendario recibido. Consultar carga las citas actuales. Mostrar en agenda activa la actualización durante la sesión. Las citas privadas se omiten. Las citas compartidas pueden incluir notas y asistentes. Revocar el código bloquea las consultas posteriores y cancela las suscripciones correspondientes. No borra copias ya extraídas.

![Perfil privado entre Macs](docs/images/profile.png)

En Perfil privado entre Macs, genera una clave y guárdala fuera de la carpeta. Elige una carpeta sincronizada de confianza, revisa los recuentos y pulsa Publicar desde este Mac. En el otro Mac, introduce la misma clave y elige la carpeta. Compara los recuentos antes de pulsar Aplicar a este Mac. La operación es manual y sustituye los ajustes de vista, colores, plantillas, filtros y conjuntos del destino. Puedes deshacer con ⌘Z.

Sincroniza primero el calendario de origen en ambos Macs. Una anotación se aplica solo si la cita local conserva el mismo identificador en ambos equipos. Las suscripciones siguen siendo de solo lectura. Las rutas, los contactos vinculados y las cuentas de videollamadas se configuran por separado en cada Mac.

## Conector MCP para un asistente remoto

En **Asistentes locales** crea una carpeta de permiso por integración. Selecciona calendarios y, si lo necesitas, habilita borradores y después solicitudes de invitación y borrado. Cada permiso dura una hora y contiene una instantánea de siete días. Los títulos privados se sustituyen por «Ocupado».

Genera una clave independiente con `openssl rand -hex 32`. Guárdala en el gestor de secretos e inyéctala como variable de entorno `OWNCAL_MCP_KEY` en el proceso que ejecuta `python3 Services/assistant_http.py /ruta/al/permiso`. Para acceso remoto publica únicamente la ruta `/mcp` mediante un proxy HTTPS privado hacia `127.0.0.1:8767`. Usa un cliente de servidor que admita POST JSON-RPC sin sesión con la cabecera `Authorization: Bearer CLAVE`. Se rechazan llamadas con cabecera Origin. Evita registrar cabeceras y contenido. El Mac debe estar activo.

Las herramientas de lectura son `agenda_search`, `agenda_read` y `agenda_openings`. Con autorización adicional, `draft_create`, `request_send` y `request_delete` dejan propuestas en la carpeta. En el Mac pulsa **Actualizar** y revisa cada propuesta. Para solicitudes sobre citas existentes usa el identificador de un resultado con `reviewable` activo. La aplicación vuelve a comprobar el permiso y la cita antes de confirmar el borrado o abrir el editor de invitaciones. El envío del EML se confirma en el cliente de correo. Revocar el permiso invalida el proceso HTTP incluso si creas otro permiso en la misma carpeta. Reinicia el proceso con una clave nueva al renovar.

## Viaje y hora de salida

En el editor fija los minutos de desplazamiento o abre **Mapa, viaje y tiempo…** para calcular la duración en coche, andando o en transporte público según disponibilidad. La vista Agenda muestra el trayecto antes de la cita. Activa **Avisar cuándo salir** y ajusta el margen. Para recibir notificaciones del sistema activa también los avisos de la aplicación.

Al habilitar la actualización en Mapas y guardar el lugar, la aplicación consulta la ruta desde la ubicación actual cada cinco minutos para las seis próximas citas autorizadas dentro de tres horas, mientras esté abierta. Apple recibe origen, destino y hora. La estimación depende de la cobertura y de los datos de tráfico de Mapas. Si falla la consulta se usa la duración guardada. Un cambio de coordenadas invalida el seguimiento anterior. Puedes desactivarlo en el editor. El permiso de actualización y el margen son locales y la estimación se mantiene en memoria.

## Agenda continua y navegación

![Semana con citas de ejemplo](docs/images/week.png)

![Lista de citas](docs/images/agenda.png)

En Agenda pulsa ⌥⌘L para alternar la tabla y la vista continua. Desliza verticalmente o usa ⌥⌘↑ y ⌥⌘↓ para recorrer semanas. La fecha superior, las estadísticas y la exportación del periodo siguen la semana de referencia. ⌘← y ⌘→ retroceden o avanzan un periodo, ⌘T vuelve a hoy y ⌘J abre la fecha y hora. En Día y Semana usa el gesto de ampliar o reducir del trackpad o los controles de zoom con ⌘+ y ⌘−.

## Calendarios de interés

![Suscripciones ICS de lectura](docs/images/feeds.png)

En Suscripciones elige **Calendarios de interés**, revisa el proveedor y pulsa **Suscribirme**. El catálogo incluye [España](https://calendars.icloud.com/holidays/es_es.ics), tres regiones de [GOV.UK](https://www.gov.uk/bank-holidays), [Fórmula 1](https://whenstherace.com/f1.ics) y [lunas llenas](https://github.com/PanderMusubi/lunar-phase-calendar/). Cada proveedor decide las fechas y el idioma. Comprueba en la lista el intervalo descargado y si aún hay fechas futuras. Puedes añadir otro enlace ICS de confianza. Las alarmas de las suscripciones se omiten.

En Personas y grupos, pulsa **Leer Contactos**, busca un nombre y añade un cumpleaños o aniversario. Al incluir la edad se crea solo la próxima celebración. Sin edad se repite anualmente. El aviso opcional se programa para la tarde anterior. En Apariencia, **Combinar coincidencias visuales** da prioridad a la copia local si coinciden título, inicio, fin, tipo y lugar. Desactiva la opción para volver a ver ambas fuentes.

Para comprobar una descarga del catálogo, guarda cada ICS con su nombre de archivo original en una carpeta y ejecuta `.build/debug/Checks --catalog ruta-a-la-carpeta` después de compilar. La prueba compara el recuento de eventos de cada archivo con las citas importadas y valida que todas queden en modo de lectura sin alarmas externas.

## Calendarios y salas del servicio de reservas

Con el servicio de reservas instalado, ejecuta `python3 Services/resources.py calendar` o `python3 Services/resources.py room` en el directorio de bookings.sqlite. Cada comando genera una clave de lectura y actualización de ocupación. Guárdala en privado. Antes de recibir reservas vincula cada recurso a su página con `python3 Services/resources.py bind` usando las variables de entorno OWNCAL_RESOURCE y OWNCAL_ADMIN. Un recurso puede bloquear varias páginas. Para revocarlo ejecuta `python3 Services/resources.py revoke` con OWNCAL_RESOURCE. Al revocar se suspenden las nuevas reservas de las páginas vinculadas.

En Buscar hueco → Página y aprobación elige los calendarios que bloquean y abre Publicar ocupación. Usa el servidor HTTPS o `http://127.0.0.1:8765` y la clave del recurso. La publicación reemplaza los intervalos ocupados de esa fuente durante una hora. Incluye márgenes y viajes. Las fechas fuera de la semana publicada quedan bloqueadas. Se conserva además la caducidad original de la página local. Si el Mac se desconecta, el servicio puede seguir funcionando en otro equipo hasta que caduque la disponibilidad.

Para usar CalDAV, vincula un recurso de calendario independiente a la página. En el servidor configura OWNCAL_RESOURCE con su clave, OWNCAL_DAV_URL con la URL HTTPS de la colección terminada en barra y OWNCAL_DAV_USER y OWNCAL_DAV_PASSWORD con una cuenta de prueba autorizada. Mantén las credenciales en el entorno privado del proceso. Usa el comando siguiente cada minuto.

```sh
python3 Services/caldav_availability.py --db bookings.sqlite --ttl 300
```

El servidor debe admitir la consulta de disponibilidad de CalDAV y devolver VFREEBUSY con fechas UTC. Se solicitan hasta 90 días. Solo se guardan intervalos de ocupación y cobertura, sin títulos. Si falla la consulta, las reservas se suspenden de inmediato. Si deja de ejecutarse, caducan los datos a los 300 segundos. No mezcles las reservas del servicio con el calendario consultado. Probado con Radicale y Xandikos locales.

Para consultar Google desde el servidor, crea un recurso de calendario exclusivo y vincúlalo antes de recibir reservas. Configura OWNCAL_RESOURCE con su clave, OWNCAL_GOOGLE_CALENDAR con el identificador exacto del calendario y OWNCAL_GOOGLE_TOKEN con un token OAuth de acceso a disponibilidad. Proporciona los secretos desde el entorno privado del proceso. Ejecuta el comando en el servidor de reservas.

```sh
python3 Services/google_availability.py --db bookings.sqlite --ttl 300
```

Programa la consulta cada minuto con un token vigente. Cada ejecución solicita solo intervalos de ocupación para un máximo de 90 días desde la primera franja futura. Fuera de la cobertura se bloquean las reservas. Si la consulta falla se suspende la disponibilidad de esa fuente. Si el proceso se detiene, los datos caducan a los 300 segundos. No incluyas en ese calendario las reservas del propio servicio. Respuestas de Google simuladas en las pruebas.

[Google Calendar FreeBusy](https://developers.google.com/workspace/calendar/api/v3/reference/freebusy/query)

Los clientes de servidor pueden enviar POST JSON a `/api/resource` con autorización Bearer. Un objeto vacío devuelve revisión, vigencia y reservas pendientes o confirmadas sin nombres. Para sustituir la ocupación externa envía revision, ttl en segundos (1–86400), busy con pares de marcas Unix de inicio y fin, y coverage con el intervalo cubierto. Omitir coverage declara cobertura total. Excluye del envío las propias reservas del servicio. Una revisión obsoleta o un solapamiento confirmado devuelve 409. Vuelve a leer antes de decidir cómo conciliar.

La sala y el calendario propios leen las mismas reservas en SQLite. El registro de respuesta, la ocupación, los borradores y los webhooks se confirman juntos. Si entra un bloqueo antes de aprobar, la solicitud se rechaza y se libera la plaza. El visitante puede revisar otras fechas con su enlace privado. Una repetición con la misma clave y datos devuelve el recibo original sin deshacer modificaciones posteriores. El exportador de EML reanuda una entrega interrumpida si el archivo coincide íntegramente. La reserva no confirma entrega SMTP ni escritura en calendarios de terceros.

## Videollamadas

![Videollamadas](docs/images/video.png)

Guarda una cita local individual con horario. Ábrela de nuevo y pulsa Videollamadas. Elige el proveedor, asigna un nombre a la cuenta e introduce un token de acceso OAuth con permiso para gestionar reuniones. Usa Renovar token cuando caduque. Puedes elegir una cuenta predeterminada o guardar otra en una plantilla. Para reutilizar un enlace fijo, escríbelo en Conferencia antes de guardar la plantilla.

En Título de la sala puedes escribir un nombre público distinto para la reunión. Si lo dejas vacío se enviará el título de la cita. Comprueba la vista previa y guarda los cambios antes de crear o actualizar la sala. Las plantillas y los duplicados conservan el nombre elegido, la cuenta y los enlaces fijos. Omiten el enlace de la sala gestionada para la cita original.

Crea la sala y guarda el enlace en la cita. Si cambia el horario, guarda la cita y actualiza la sala desde el mismo panel. Si falta la confirmación, recupera la operación en Teams o Meet. En Zoom y Webex busca el ID en tu cuenta y comprueba el título y la hora antes de vincularlo. Descarta el intento solo si has comprobado que no existe la sala. Cancela la sala antes de borrar la cita local. Pruebas con respuestas simuladas, sin cuentas reales.

[Zoom](https://developers.zoom.us/docs/api/meetings/) · [Teams](https://learn.microsoft.com/en-us/graph/api/onlinemeeting-createorget) · [Webex](https://developer.webex.com/meeting/docs/api/v1/meetings) · [Google Meet](https://developers.google.com/workspace/calendar/api/v3/reference/events/insert)

## Descubrir calendarios CalDAV

![CalDAV](docs/images/caldav.png)

En Suscripciones elige CalDAV. Introduce la dirección HTTPS del servidor o de la colección, el usuario y la contraseña. Pulsa Descubrir calendarios, elige una colección y revisa el nombre y la frecuencia antes de pulsar Suscribirme. Si el servidor redirige, usa la dirección final del mismo servidor. La aplicación rechaza las redirecciones y las referencias a otros servidores.

La suscripción es de solo lectura. Cada actualización compara la colección completa y reutiliza las citas y tareas cuyo ETag coincide. Si falla la descarga de un elemento, se conserva la última copia válida. Reconstruir caché vuelve a descargar la colección. Se ha probado con Radicale y Xandikos locales. Quedan pendientes iCloud y Fruux.

## Beta y retirada de versiones

Antes de distribuir una versión, registra en la incidencia de lanzamiento la persona responsable, el commit candidato y la última versión estable. Empieza por una instalación limpia con datos ficticios. Después invita a un grupo reducido de usuarios de BusyCal y Fantastical. Amplía la distribución solo tras revisar los resultados.

![Diagnóstico](docs/images/support.png)

Planifica una semana, cambia una invitación de prueba, completa una tarea vencida y reserva una cita. Repite sin conexión y al reconectar. Anota pasos, errores, cierres inesperados, demora hasta que otro cliente vea el cambio y reservas duplicadas o perdidas. Revisa el diagnóstico antes de compartirlo. El formulario es público.

[Informar de una incidencia de la beta](https://github.com/lcajigasm/ownCalendar/issues/new?template=preview.yml)

Ante pérdida de datos, exposición de información o reservas incorrectas, la persona responsable debe detener la distribución, retirar el artefacto afectado y avisar a quienes lo instalaron. Pausa la sincronización y conserva tanto la base afectada como la copia previa. Prueba la versión anterior con una copia aislada de los datos previos. Revisa las operaciones pendientes y los cambios posteriores antes de reconectar. Reproduce el fallo en una prueba automática antes de reanudar la beta.

```sh
python3 scripts/verify_upgrade.py
```

## Todoist

![Todoist](docs/images/todoist.png)

En Calendarios abre Todoist e introduce el token personal de una cuenta de prueba. Pulsa Conectar y leer tareas. Filtra por proyecto y sección. Las tareas con fecha aparecen en la agenda como elementos privados. Las que no tienen fecha se ven en el panel. Pulsa Actualizar para leer los cambios externos.

Elige un proyecto y una prioridad para crear una tarea sin fecha. Editar permite cambiar solo el título. Completar puede afectar a las subtareas. En una serie, Todoist calcula el próximo vencimiento. Si falta la confirmación, comprueba el resultado en Todoist antes de reintentar el mismo envío. Descartar elimina el intento local. Las pruebas usan respuestas simuladas.

[Todoist API](https://developer.todoist.com/api/v1/)

## Google Calendar y Tasks

![Google Calendar y Tasks](docs/images/google.png)

En Calendarios abre Google Calendar y Tasks. Elige si quieres incluir las tareas, pulsa Iniciar sesión con Google y autoriza el acceso en el navegador.

Selecciona varios calendarios de solo lectura y pulsa Añadir cuenta para conectar otra. Mostrar en agenda permite ocultar una cuenta sin desconectarla. Al abrir la app se recuperan las cuentas desde el Llavero. Si falla la conexión, abre Cuentas pendientes para reintentar o desconectar.

[OAuth](https://developers.google.com/identity/protocols/oauth2/native-app) · [Google Calendar API](https://developers.google.com/workspace/calendar/api/guides/sync) · [Google Tasks API](https://developers.google.com/workspace/tasks/reference/rest/v1/tasks/list)

## Microsoft 365 y Outlook

![Microsoft 365 y Outlook](docs/images/outlook.png)

En Calendarios abre Microsoft 365 y Outlook. Pulsa Iniciar sesión con Microsoft y autoriza el acceso en el navegador. Se piden offline_access, User.Read y Calendars.Read. Para consultar otro buzón escribe su dirección antes de conectar. Requiere acceso compartido y Calendars.Read.Shared. Selecciona varios calendarios de solo lectura y pulsa Añadir cuenta para conectar otra. Mostrar en agenda permite ocultar una cuenta sin desconectarla. Al abrir la app se recuperan las cuentas desde el Llavero. Si falla la conexión, abre Cuentas pendientes para reintentar o desconectar.

Actualizar lee los cambios del calendario principal o vuelve a leer el calendario delegado. To Do y las salas son opcionales. Si falta Tasks.Read o Place.Read.All, el panel indica qué datos no se pudieron consultar. El directorio muestra capacidad, sin reservar salas. Solo lectura. Se verificaron el inicio de sesión, la lectura del calendario principal y la actualización incremental con una cuenta personal. Las pruebas de buzones delegados, salas y To Do usaron respuestas simuladas.

[Microsoft Entra](https://learn.microsoft.com/en-us/entra/identity-platform/reply-url) · [Microsoft Graph](https://learn.microsoft.com/en-us/graph/delta-query-events) · [To Do](https://learn.microsoft.com/en-us/graph/api/todo-list-lists?view=graph-rest-1.0)
