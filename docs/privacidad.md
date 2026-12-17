# Datos y permisos del prototipo

La agenda se conserva en SQLite dentro del contenedor del Mac, con revisiones, borradores y copias. La restauración y el vaciado de la agenda no borran el historial. El archivo JSON puede contener documentos, referencias persistentes y revisiones previas de carpetas compartidas. Protege las copias igual que los originales.

| Acción | Datos y destino |
|---|---|
| Conectar Calendario y Recordatorios | EventKit lee eventos y recordatorios. El Mac recuerda la conexión y sincroniza los cambios de citas con la cuenta elegida. Desconectar detiene la reconexión y conserva los cambios. |
| Leer Contactos | Se consultan nombres, apodos, empresas, grupos, correos, ficha personal y fechas en memoria. Las asociaciones guardan identificadores locales en la agenda y en las copias. Los correos seleccionados pueden quedar en las citas. Olvidar sugerencias vacía la lista. Abrir en BusyContacts entrega la dirección o el identificador al gestor local de ese enlace. |
| Videollamadas | El Llavero guarda el token. El proveedor recibe título y horario, sin notas ni invitados. Meet crea un evento en el calendario principal de Google y lo elimina al cancelar la sala. El registro local conserva identificadores y enlaces de acceso. Desconectar elimina el token y deja las salas activas. |
| Microsoft 365 y Outlook | El navegador responde por un puerto local temporal con PKCE. Microsoft recibe las consultas de calendario, el buzón indicado y las opciones autorizadas. El Llavero de este Mac guarda el permiso de renovación y los calendarios elegidos. Desconectar elimina los datos guardados. |
| Google Calendar y Tasks | Para recibir la respuesta del navegador, la app necesita permiso de servidor de red. Durante la autorización escucha solo en 127.0.0.1 hasta tres minutos. Valida el estado y usa PKCE. El Llavero de este Mac guarda el permiso de renovación y los calendarios elegidos. Desconectar elimina los datos guardados. Desconectar no revoca el consentimiento de Google. |
| Todoist | La aplicación mantiene el token y las listas en memoria hasta desconectar o salir. Las consultas y los cambios se envían a Todoist. En el Mac se guarda el envío pendiente con identificadores y, si procede, título y prioridad. Permanece al desconectar hasta que se confirme o se descarte desde la cuenta original. |
| Bonjour | La búsqueda de Bonjour es opcional. Consulta servicios locales de ownCalendar sin enviar la clave ni el calendario. El anuncio revela el servicio, el nombre de equipo y el puerto a la red local. |
| Suscribirse | El servidor elegido recibe consultas HTTPS. El Llavero conserva dirección y credenciales. Quitar la suscripción elimina la entrada y su caché. |
| Buscar lugares y rutas | Mapas de Apple recibe las búsquedas y los extremos del viaje. El autocompletado es opcional. |
| Consultar el tiempo | Se envían las coordenadas del lugar a [Open-Meteo](https://open-meteo.com/en/docs). Desactiva las consultas y borra la caché desde el panel del mapa. La fase lunar se calcula localmente. Revisar las [condiciones del proveedor](https://open-meteo.com/en/terms) antes de distribuir. |
| Intercambiar por carpeta | Los destinatarios pueden leer títulos, lugares, coordenadas, notas y asistentes incluso de eventos privados. No se exportan los adjuntos ni las anotaciones locales en esta operación. |
| Asistente | El permiso contiene horarios y títulos de siete días, con títulos confidenciales ocultos. El registro conserva acciones y horas. Cualquier proceso con acceso a la carpeta puede leer los archivos. La caducidad impide nuevas consultas desde el servidor, no borra archivos existentes. |
| Reservas | El servidor de desarrollo utiliza SQLite en la carpeta de ejecución y escucha en la interfaz local. Guarda nombres, respuestas y horas. Revocar una página no elimina el historial. En las consultas de disponibilidad, el proveedor recibe la colección elegida y el intervalo de fechas. La base de reservas conserva los intervalos ocupados, la cobertura y la fecha de actualización. Las credenciales de Google o CalDAV se leen del entorno del proceso. |

No se incluyen métricas ni informes automáticos de fallos. Las dependencias de ejecución son los marcos del sistema, SQLite y la biblioteca estándar de Python. La firma de desarrollo local no es una firma para distribución.

![Diagnóstico y soporte](images/support.png)

En Archivo → Diagnóstico y soporte revisa la vista previa y elige Guardar informe. Por defecto incluye versiones, arquitectura y estado de SQLite, recuperación e índice. Los recuentos se añaden solo si los activas. No se incluyen citas, rutas ni mensajes de error. Abrir soporte lleva a GitHub, donde las incidencias son públicas. Usa datos de ejemplo.

## Tratamiento y retirada de datos

La app solicita acceso a calendarios y contactos para las consultas que activa el usuario. La ubicación se usa para calcular una ruta desde la posición actual. El acceso a archivos elegidos y sus marcadores permite volver a abrir documentos vinculados. Las conexiones salientes permiten consultas al proveedor elegido. El grupo de aplicaciones solo se configura al habilitar el perfil de extensiones. Puedes retirar permisos en Ajustes del Sistema. Retirarlos no elimina las copias ya importadas.

La bandeja conserva invitaciones, direcciones y comentarios en la agenda local y sus respaldos. Un EML puede revelar asistentes y detalles de una cita. Revísalo antes de enviarlo. La app no entrega el archivo al destinatario. Los mensajes reenviados al servidor se procesan con la política de retención descrita en la [guía](../GUIDE.es.md#entrada-de-correos-reenviados). La URL de captura de Zapier y las claves de administración permiten acceder a datos y deben permanecer privadas. Los webhooks incluyen horarios, plazas e identificadores seudónimos. No contienen nombres ni direcciones de invitados. El receptor controla sus propias copias.

El servidor HTTP omite el registro de solicitudes. La cola de entregas registra identificador, estado y hora. Las pruebas de ventana imprimen nombres de vistas y resultados. No publiques registros de terceros, copias, mensajes ni enlaces de administración en incidencias. Para retirar los datos por completo, cierra las aplicaciones y trabajadores y elimina también los almacenes privados, archivos exportados y copias bajo tu control tras verificar qué información se perderá. El prototipo no automatiza el borrado en otros dispositivos ni servicios. Las claves de páginas distintas se comprueban por separado. Falta validar el aislamiento entre organizaciones antes de ofrecer alojamiento público.

## Componentes y atribuciones

- Los marcos de Apple se usan a través del sistema instalado. Conserva los créditos visibles de MapKit.
- [SQLite](https://www.sqlite.org/copyright.html) se utiliza desde el sistema y la biblioteca estándar de Python. Su código principal es de dominio público.
- El servicio requiere una instalación independiente de [Python](https://docs.python.org/3/license.html). No se redistribuye el intérprete.
- La previsión procede de [Open-Meteo](https://open-meteo.com/). Antes de publicar revisa los términos aplicables al uso previsto y la atribución de cada fuente.

La activación de conjuntos por ubicación se habilita expresamente en cada ventana. El Mac compara la ubicación y su precisión con las zonas elegidas. Guarda los centros y radios de las zonas en la agenda y en las copias, sin historial de trayectos. Usa Quitar en Ubicación y etiquetas para retirar una asociación. La instantánea de widgets comparte los nombres de los conjuntos disponibles, las horas, los títulos visibles y los identificadores necesarios para abrir elementos. No contiene posiciones, correos, direcciones de videollamadas ni el texto de las reglas. Evita datos sensibles en el nombre de un conjunto.

## Acceso de los servicios del sistema

![Permisos de Siri, Atajos y Spotlight](images/permissions.png)

La selección de calendarios para Siri, Atajos y Spotlight se guarda en las preferencias del Mac. La búsqueda local del sistema recibe el identificador, título y fechas de los elementos autorizados. Se omiten los elementos privados, ocultos, externos, cancelados o rechazados. El índice puede tardar en reflejar un cambio. La aplicación comprueba de nuevo la autorización antes de abrir un resultado. La restauración completa borra la selección de calendarios permitidos. Las acciones de creación y finalización piden confirmación. Los nombres de los conjuntos están disponibles para configurar el filtro de concentración y la acción de cambio de conjunto.

## Calendarios vinculados al servidor propio

Al vincular, todos los clientes con la clave pueden leer y modificar el calendario, incluidas citas privadas, notas, ubicaciones y asistentes. Los adjuntos, las anotaciones locales y los campos sin correspondencia permanecen en el Mac. La aplicación guarda la dirección y clave en el Llavero y mantiene copias de trabajo, conflictos y operaciones pendientes en SQLite. El servidor conserva resúmenes de credenciales y sesiones y un historial sin cifrado de extremo a extremo. El contenido en base64 es legible para el administrador. Protege la base, sus copias y el proxy.

Eliminar una cita agrega un registro de borrado y conserva sus versiones anteriores. Desvincular un Mac no retira su acceso si conserva una copia de la clave. Para revocarlo, rota la clave y distribúyela únicamente a los equipos autorizados. No hay purga automática de historial. Usa una base dedicada por cuenta si necesitas retirar todos sus datos de forma independiente, pasando la misma opción `--db ruta` a cada comando. Para retirar esa base detén el servicio y elimina también los archivos auxiliares de SQLite y las copias correspondientes.

El archivo ownCalendar.ocprofile usa AES-GCM y contiene datos privados. Las anotaciones y la visibilidad solo se aplican si coincide el identificador de la cita local. Los permisos de rutas, ubicaciones de conjuntos, adjuntos y referencias de Contactos permanecen en el dispositivo. Espera a que la carpeta termine de sincronizar antes de cambiar de Mac. Las revisiones detectan cambios visibles en el archivo, pero dos equipos sin conexión pueden generar copias en conflicto.

## Disponibilidad de recursos

El servicio de reservas recibe las plantillas, los horarios, los nombres y los datos de contacto y respuestas que se introducen. Guarda resúmenes de claves de cuenta y sesiones. Los enlaces de gestión, las copias y las exportaciones contienen datos sensibles. El borrado en la base activa deja intactas las copias externas, los correos ya extraídos y los recursos compartidos.

Publicar ocupación transmite intervalos de tiempo, cobertura, vigencia y revisión. Omite títulos, notas, ubicaciones y nombres. El gestor del servidor puede asociar intervalos con páginas y reservas. La clave del recurso permite consultar horas y estado de reservas y reemplazar los bloqueos externos. Revocar elimina los intervalos publicados y conserva el historial de reservas. La interfaz del Mac pide la clave en cada sesión de publicación.

## Código, marca y recursos gráficos

Todo el código original de ownCalendar, incluidos los servicios, las extensiones y los scripts, se distribuye bajo la [Mozilla Public License 2.0](https://github.com/lcajigasm/ownCalendar/blob/main/LICENSE). [Código fuente por versión](https://github.com/lcajigasm/ownCalendar/releases)

Luis Cajigas se reserva los derechos sobre la marca ownCalendar, el logotipo, los iconos, las capturas y las ilustraciones originales. Los elementos de terceros conservan sus propios términos.

[Aviso de derechos](https://github.com/lcajigasm/ownCalendar/blob/main/NOTICE.txt)
