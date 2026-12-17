# Matriz funcional de ownCalendar

![Resumen anual](images/year.png)

Fuentes del inventario de Mac consultadas para el plan inicial: [BusyCal](https://www.busymac.com/docs/busycal/70585-getting-started-with-busycal-for-mac/) y [Fantastical](https://flexibits.com/fantastical/help). Las referencias B enlazan a BusyCal y las F a Fantastical. Revisión documental del 16 de diciembre de 2026. BusyCal instalado 2026.4.8 (202640802). Versión de Fantastical y planes de ambos sin verificar. Los resultados parciales describen ownCalendar. No se han completado los recorridos con cuentas de prueba de ambos productos.

Para desglosar cada capítulo, ejecuta estos comandos desde el repositorio. El CSV local en español incluye una fila por capítulo y apartado para cada modo de conexión. El programa comprueba antes los dos manuales y conserva los archivos existentes. Elige otro nombre si repites la prueba. Añade filas para funciones sin título propio y registra los resultados con datos ficticios.

```sh
python3 -m venv .build/manual-env
.build/manual-env/bin/python -m pip install -r website/requirements.txt
.build/manual-env/bin/python -m scripts.check_parity --worksheet .build/paridad.csv
```

| Ref. | Entorno | Área | Fase | Estado y recorrido disponible |
|---|---|---|---|---|
| [B02](https://www.busymac.com/docs/busycal/70585-getting-started-with-busycal-for-mac) | Mac | Primer inicio | 04 | Parcial · Elegir local, importar o conectar |
| [B03](https://www.busymac.com/docs/busycal/70586-the-busycal-window) | Mac | Ventana | 03 | Parcial · Dos ventanas con selección, filtro y vista independientes |
| [B04](https://www.busymac.com/docs/busycal/70587-day-view) | Mac | Día | 03 | Parcial · Cuadrícula por horas y duración por arrastre |
| [B05](https://www.busymac.com/docs/busycal/70588-week-view) | Mac | Semana | 03 | Parcial · Horas, carril de día completo y solapamientos |
| [B06](https://www.busymac.com/docs/busycal/70589-month-view) | Mac | Mes | 03 | Parcial · Arrastrar una cita local |
| [B07](https://www.busymac.com/docs/busycal/70590-year-view) | Mac | Año | 07 | Parcial · Seleccionar día según densidad |
| [B08](https://www.busymac.com/docs/busycal/70591-list-view) | Mac | Lista | 07 | Parcial · Tabla mensual y agenda continua por semanas |
| [B09](https://www.busymac.com/docs/busycal/70592-calendar-list) | Mac | Panel de calendarios | 03 | Parcial · Ocultar y aislar por nombre |
| [B10](https://www.busymac.com/docs/busycal/70593-event-types) | Mac | Tipos de cita | 03 | Parcial · Evento o tarea |
| [B11](https://www.busymac.com/docs/busycal/70594-tasks) | Mac | Tareas | 05 | Parcial · Panel de pendientes y vencidas |
| [B12](https://www.busymac.com/docs/busycal/sub-tasks) | Mac | Subtareas | 05 | Parcial · Panel de tareas → Subtarea |
| [B13](https://www.busymac.com/docs/busycal/70595-info-panel) | Mac | Inspector | 03 | Parcial · Seleccionar, acoplar y desacoplar |
| [B14](https://www.busymac.com/docs/busycal/70605-quick-entry) | Mac | Lenguaje natural | 05 | Parcial · Captura ES y EN |
| [B15](https://www.busymac.com/docs/busycal/event-suggestions) | Mac | Sugerencias | 05 | Parcial · Guardar plantilla |
| [B16](https://www.busymac.com/docs/busycal/date-picker) | Mac | Selector de fecha | 03 | Parcial · Minicalendario y selector de fecha y hora con ⌘J |
| [B17](https://www.busymac.com/docs/busycal/70596-repeating-events) | Mac | Series | 02 | Parcial · Mover una aparición |
| [B18](https://www.busymac.com/docs/busycal/70597-tags) | Mac | Etiquetas | 07 | Parcial · Informe agrupado |
| [B19](https://www.busymac.com/docs/busycal/70598-graphics) | Mac | Gráficos | 03 | Parcial · Editor → Presentación → Gráfico |
| [B20](https://www.busymac.com/docs/busycal/70599-birthdays-and-anniversaries) | Mac | Cumpleaños | 10 | Parcial · Personas y grupos → Leer Contactos → añadir fecha con aviso y edad opcionales |
| [B21](https://www.busymac.com/docs/busycal/70600-holidays) | Mac | Festivos | 10 | Parcial · Suscripciones → Calendarios de interés → región. Panel con cobertura de fechas |
| [B22](https://www.busymac.com/docs/busycal/70601-subscribing-to-public-calendars) | Mac | Suscripciones | 08 | Parcial · Abrir Suscripciones ICS |
| [B23](https://www.busymac.com/docs/busycal/70602-weather) | Mac | Meteorología | 10 | Parcial · Editor → Mapa, viaje y tiempo → Consultar previsión |
| [B24](https://www.busymac.com/docs/busycal/70603-locations-maps-travel-time) | Mac | Viajes | 10 | Parcial · Mapa → Calcular viaje, actualización opcional, margen y bloque en Agenda. Pendiente comprobar tráfico real |
| [B25](https://www.busymac.com/docs/busycal/event-map-view) | Mac | Localización | 10 | Parcial · Abrir Mapas |
| [B26](https://www.busymac.com/docs/busycal/70604-alarms) | Mac | Alarmas | 06 | Parcial · Alerta relativa |
| [B27](https://www.busymac.com/docs/busycal/116037-do-not-disturb) | Mac | Silencio | 06 | Parcial · Avisos y descanso → Silenciar |
| [B28](https://www.busymac.com/docs/busycal/142890-quick-edits) | Mac | Edición directa | 03 | Parcial · Arrastrar |
| [B29](https://www.busymac.com/docs/busycal/70606-busycal-menu) | Mac | Barra de menús | 06 | Parcial · Filtrar próximos siete días |
| [B30](https://www.busymac.com/docs/busycal/70607-preferences) | Mac | Ajustes | 07 | Parcial · Ajustes de miniagenda y de vista |
| [B31](https://www.busymac.com/docs/busycal/70608-date-and-time-format) | Mac | Formato regional | 07 | Parcial · Formato del sistema |
| [B32](https://www.busymac.com/docs/busycal/70609-time-zones) | Mac | Zonas | 02 | Parcial · Salida y llegada |
| [B33](https://www.busymac.com/docs/busycal/145200-widgets) | Extensión | Widgets | 12 | Parcial · Cinco widgets, filtros, acciones y App Group verificados. Falta comparar la galería |
| [B34](https://www.busymac.com/docs/busycal/70610-printing) | Mac | Impresión | 11 | Parcial · Lista e informe |
| [B35](https://www.busymac.com/docs/busycal/70611-searching-finding-and-filtering-events) | Mac | Buscar | 07 | Parcial · Términos en periodo visible |
| [B36](https://www.busymac.com/docs/busycal/find-and-replace) | Mac | Reemplazar | 07 | Parcial · Archivo → Reemplazar en resultados |
| [B37](https://www.busymac.com/docs/busycal/70612-smart-filters) | Mac | Filtros | 07 | Parcial · Guardar búsqueda |
| [B38](https://www.busymac.com/docs/busycal/70613-time-tracking) | Mac | Horas | 07 | Parcial · Comparar suma y ocupación |
| [B39](https://www.busymac.com/docs/busycal/70614-contacts) | Mac | Contactos | 09 | Parcial · Personas y grupos → Leer Contactos → Historial y enlace a BusyContacts |
| [B40](https://www.busymac.com/docs/busycal/70615-meetings-and-invitations) | Mac | Invitaciones | 09 | Parcial · Revisar ICS, responder por EML y abrir correo para convocar, actualizar o cancelar |
| [B41](https://www.busymac.com/docs/busycal/142884-cross-calendar-blocking-events) | Mac | Bloqueos cruzados | 09 | Parcial · Archivo → Reglas de bloqueo |
| [B42](https://www.busymac.com/docs/busycal/70616-free-busy-availability-viewer) | Mac | Disponibilidad | 09 | Parcial · Huecos locales |
| [B43](https://www.busymac.com/docs/busycal/70617-backing-up-and-restoring) | Mac | Copias | 11 | Parcial · Restaurar JSON |
| [B44](https://www.busymac.com/docs/busycal/133794-combine-identical-events) | Mac | Unificación visual | 07 | Parcial · Vista y aspecto → Combinar coincidencias |
| [B45](https://www.busymac.com/docs/busycal/130480-automatic-tagging) | Mac | Etiquetado automático | 07 | Parcial · Simular filtro y aplicar al guardar |
| [B46](https://www.busymac.com/docs/busycal/77661-sharing-calendars) | Sincronización | Compartición | 09 | Parcial · Servidor propio con publicación, lectura, edición de títulos, delegación y revocación en cadena |
| [B47](https://www.busymac.com/docs/busycal/70618-exporting-importing-and-merging-calendars) | Mac | Intercambio | 11 | Parcial · ICS y CSV |
| [B48](https://www.busymac.com/docs/busycal/70619-resetting-busycal) | Mac | Restablecimiento | 11 | Parcial · Archivo → Mantenimiento → Restablecer ajustes |
| [B49](https://www.busymac.com/docs/busycal/70620-keyboard-shortcuts) | Mac | Teclado | 12 | Parcial · Hoy y navegación |
| [B50](https://www.busymac.com/docs/busycal/135995-paste-as-task) | Mac | Pegar tareas | 05 | Parcial · Una por línea |
| [B51](https://www.busymac.com/docs/busycal/70621-url-handler) | Mac | Enlaces de aplicación | 12 | Parcial · Enlaces locales e importación ICS con revisión |
| [B52](https://www.busymac.com/docs/busycal/siri-and-shortcuts) | Extensión | Siri | 12 | Parcial · Seis acciones registradas, falta prueba por voz |
| [B53](https://www.busymac.com/docs/busycal/70624-applescript) | Mac | AppleScript | 12 | Parcial · Diccionario empaquetado para abrir enlaces locales |
| [B54](https://www.busymac.com/docs/busycal/70624-mcp) | Mac | MCP | 14 | Parcial · Asistentes locales → Selección de calendarios |
| [B55](https://www.busymac.com/docs/busycal/70624-raycast) | Extensión | Raycast | 12 | Parcial · Extensión compilada para buscar, abrir fecha y preparar borrador |
| [B56](https://www.busymac.com/docs/busycal/70622-archiving-old-events) | Mac | Archivo de eventos | 11 | Parcial · Excluye series |
| [B57](https://www.busymac.com/docs/busycal/archiving-old-tasks) | Mac | Archivo de tareas | 11 | Parcial · Solo finalizadas independientes |
| [B58](https://www.busymac.com/docs/busycal/70623-syncing-busycal-with-an-ios-device) | Sincronización | Segundo dispositivo | 08 | Parcial · Sincronización directa con dos sesiones Swift en un Mac. Pendiente otro dispositivo |
| [B59](https://www.busymac.com/docs/busycal/70629-syncing-calendar-subscriptions-with-an-ios-device) | Sincronización | Trasladar suscripciones | 08 | Pendiente |
| [B60](https://www.busymac.com/docs/busycal/114450-using-busycal-with-reminders) | Mac | Recordatorios | 04 | Parcial · Lectura de tareas con fecha |
| [B61](https://www.busymac.com/docs/busycal/140077-using-busycal-with-apple-calendar) | Mac | Calendario del sistema | 04 | Parcial · EventKit |
| [B62](https://www.busymac.com/docs/busycal/70630-using-busycal-with-icloud) | Sincronización | iCloud | 08 | Pendiente directo |
| [B63](https://www.busymac.com/docs/busycal/70636-using-busycal-with-google) | Sincronización | Google | 08 | Parcial · lectura incremental y tareas simuladas |
| [B64](https://www.busymac.com/docs/busycal/140983-using-busycal-with-office-365-microsoft-graph) | Sincronización | Microsoft Graph | 08 | Parcial · cambios de Outlook y permisos simulados |
| [B65](https://www.busymac.com/docs/busycal/70642-using-busycal-with-exchange-office-365) | Sincronización | Exchange | 08 | Pendiente directo |
| [B66](https://www.busymac.com/docs/busycal/70647-using-busycal-with-caldav) | Sincronización | CalDAV | 08 | Parcial · lectura de citas y tareas con Radicale y Xandikos |
| [B67](https://www.busymac.com/docs/busycal/128557-using-busycal-with-todoist) | Sincronización | Todoist | 08 | Parcial · tareas activas y cambios con respuestas simuladas |
| [B68](https://www.busymac.com/docs/busycal/70651-using-busycal-with-fruux) | Sincronización | Fruux | 08 | Pendiente |
| [B69](https://www.busymac.com/docs/busycal/119897-using-busycal-with-zoom) | Mac | Zoom | 10 | Parcial · token manual y respuestas simuladas |
| [B70](https://www.busymac.com/docs/busycal/meeting-accounts) | Mac | Cuentas de videollamadas | 10 | Parcial · token manual y respuestas simuladas |
| [B71](https://www.busymac.com/docs/busycal/70655-using-busycal-on-a-lan) | Sincronización | Red local | 08 | Parcial · Bonjour verificado en un Mac |
| [B72](https://www.busymac.com/docs/busycal/144591-syncing-extended-task-properties) | Sincronización | Metadatos de tareas | 08 | Pendiente |
| [B73](https://www.busymac.com/docs/busycal/using-busycal-with-2do) | Sincronización | Interoperabilidad 2Do | 08 | Pendiente |
| [F15](https://flexibits.com/fantastical/help) | Mac | Bienvenida | 04 | Parcial · Asistente |
| [F16](https://flexibits.com/fantastical/help/getting-started) | Mac | Configuración inicial | 04 | Parcial · Modo local |
| [F17](https://flexibits.com/fantastical/help/account-key) | Servicio | Clave de cuenta | 13 | Parcial · Recuperación de cuenta de reservas con clave de un solo uso |
| [F18](https://flexibits.com/fantastical/help/customize-your-shortcut) | Mac | Atajo global | 06 | Parcial · Ajustes → Abrir miniagenda |
| [F19](https://flexibits.com/fantastical/help/calendar-views) | Mac | Vistas | 03 | Parcial · Incluye trimestre |
| [F20](https://flexibits.com/fantastical/help/calendar-sets) | Mac | Conjuntos | 07 | Parcial · Guardar vista, destinos y atajo, activar por ubicación |
| [F21](https://flexibits.com/fantastical/help/adding-events-and-tasks) | Mac | Alta | 05 | Parcial · Texto y formulario |
| [F22](https://flexibits.com/fantastical/help/forward-emails-to-fantastical) | Servicio | Reenvío de mensajes | 14 | Parcial · Extraer borradores del correo reenviado por entrada estándar |
| [F23](https://flexibits.com/fantastical/help/editing-events-and-tasks) | Mac | Edición | 03 | Parcial · Solo local |
| [F24](https://flexibits.com/fantastical/help/attachments) | Mac | Adjuntos | 03 | Parcial · Editor → Adjuntos → Exportar copia |
| [F25](https://flexibits.com/fantastical/help/invitations) | Mac | Invitaciones | 09 | Parcial · Revisar ICS, responder por EML y abrir correo para convocar, actualizar o cancelar |
| [F26](https://flexibits.com/fantastical/help/openings) | Web | Reserva web | 13 | Parcial · Plantillas de equipo, horarios por zona y reservas confirmadas en ICS |
| [F27](https://flexibits.com/fantastical/help/proposals) | Web | Propuestas | 13 | Parcial · Votos y decisión |
| [F28](https://flexibits.com/fantastical/help/rsvp) | Web | Asistencia | 13 | Parcial · Enlaces locales privados |
| [F29](https://flexibits.com/fantastical/help/webhooks) | Servicio | Webhooks | 14 | Parcial · Encolar una reserva y reintentar la entrega firmada con transporte simulado |
| [F30](https://flexibits.com/fantastical/help/fantastical-connector-mcp-for-claude) | Servicio | Conector remoto | 14 | Parcial · Revisar propuestas de MCP por HTTP en el Mac, probado en localhost |
| [F31](https://flexibits.com/fantastical/help/fantastical-mcp-server-in-app) | Mac | Asistente local | 14 | Parcial · Asistentes locales → Crear permiso |
| [F32](https://flexibits.com/fantastical/help/zapier-integration) | Servicio | Zapier | 14 | Parcial · Validar firma y deduplicación con entregas simuladas |
| [F33](https://flexibits.com/fantastical/help/notifications) | Mac | Notificaciones | 06 | Parcial · Probar autorización real |
| [F34](https://flexibits.com/fantastical/help/travel-time) | Mac | Salida | 10 | Parcial · Margen manual |
| [F35](https://flexibits.com/fantastical/help/conference-call-support) | Mac | Conferencias | 10 | Parcial · Abrir URL |
| [F36](https://flexibits.com/fantastical/help/zoom-integration) | Mac | Zoom | 10 | Parcial · token manual y respuestas simuladas |
| [F37](https://flexibits.com/fantastical/help/webex-integration) | Mac | Webex | 10 | Parcial · token manual y respuestas simuladas |
| [F38](https://flexibits.com/fantastical/help/microsoft-teams-integration) | Mac | Teams | 10 | Parcial · token manual y respuestas simuladas |
| [F39](https://flexibits.com/fantastical/help/settings) | Mac | Preferencias | 07 | Parcial · Archivo → Vista y aspecto |
| [F40](https://flexibits.com/fantastical/help/calendar-mirroring) | Mac | Reflejo | 09 | Parcial · Crear una regla de bloqueo y cancelar el original para retirar el reflejo local |
| [F41](https://flexibits.com/fantastical/help/focus-filters) | Extensión | Concentración | 12 | Parcial · Filtro de concentración registrado en Xcode, pendiente activación en el sistema |
| [F42](https://flexibits.com/fantastical/help/widgets-and-extensions) | Extensión | Extensiones | 12 | Parcial · App Group probado con el lector de widgets. Falta probar Compartir desde otra app |
| [F43](https://flexibits.com/fantastical/help/quick-notes) | Mac | Notas rápidas | 12 | Parcial · Enlazar la cita local seleccionada |
| [F44](https://flexibits.com/fantastical/help/printing) | Mac | Imprimir | 11 | Parcial · Lista |
| [F45](https://flexibits.com/fantastical/help/app-shortcuts) | Extensión | Atajos del sistema | 12 | Parcial · Consulta y búsqueda ejecutadas con datos temporales |
| [F46](https://flexibits.com/fantastical/help/keyboard-shortcuts) | Mac | Teclado | 12 | Parcial · Navegación |
| [F47](https://flexibits.com/fantastical/help/integration) | Mac | Integraciones externas | 12 | Parcial · Mapas y enlaces |

## Capacidades por origen

Cada fila describe la conexión indicada en ownCalendar. El guion indica que esa función no está implementada en esa conexión. Los datos de cuentas configuradas en macOS siguen la fila de EventKit. Crear una sala de Meet o Teams no habilita la sincronización de Google Calendar o Microsoft 365.

![CalDAV](images/caldav.png)

| Conexión | Lectura | Escritura | Series | Invitaciones | Delegación |
| --- | --- | --- | --- | --- | --- |
| EventKit · Calendario | ±365 días y vista actual | Citas sin invitados | Apariciones | Nombres | — |
| EventKit · Recordatorios | Con fecha, pendientes | — | — | — | — |
| ICS / webcal | VEVENT / VTODO | — | Reglas compatibles | Participantes | — |
| CalDAV | VEVENT / VTODO | — | Reglas compatibles | Participantes | — |
| Servidor propio · titular | Citas y tareas | Crear, editar y borrar | Reglas compatibles | Participantes | Roles revocables |
| Servidor propio · suscriptor | Según permiso | Solo título | Reglas compatibles | Participantes | Según permiso |
| Google Calendar y Tasks | Citas ±365 días y tareas | — | Apariciones | Participantes | — |
| Microsoft 365 y Outlook | Citas ±365 días y tareas | — | Apariciones | Participantes | Buzón compartido de lectura |
| Exchange | — | — | — | — | — |
| iCloud directo | — | — | — | — | — |
| Fruux | — | — | — | — | — |
| Todoist | Tareas activas | Crear, renombrar y completar | Próximo vencimiento | — | — |
| 2Do | — | — | — | — | — |
| Red local · descubrimiento | Servidores HTTPS | — | — | — | — |

| Conexión | Listas | Adjuntos | Privacidad | Alarmas | Metadatos |
| --- | --- | --- | --- | --- | --- |
| EventKit · Calendario | Por calendario | — | — | — | Origen y revisión |
| EventKit · Recordatorios | Por calendario | — | — | — | Origen y revisión |
| ICS / webcal | Una colección | Campo sin descargar | CLASS | Suprimidas | Campos sin interpretar |
| CalDAV | Una colección | Campo sin descargar | CLASS | Suprimidas | Campos sin interpretar |
| Servidor propio · titular | Una colección | Locales | Comparte datos privados | Datos del elemento | Datos del elemento |
| Servidor propio · suscriptor | Una colección | — | Sin citas privadas | Suprimidas | Datos del elemento |
| Google Calendar y Tasks | Listas y subtareas | — | Privadas en la agenda | — | Color de calendario y Meet |
| Microsoft 365 y Outlook | Listas de To Do | — | Privadas en la agenda | — | Salas y enlace de Teams |
| Exchange | — | — | — | — | — |
| iCloud directo | — | — | — | — | — |
| Fruux | — | — | — | — | — |
| Todoist | Proyectos y secciones | — | Privadas en la agenda | — | Etiquetas y prioridad |
| 2Do | — | — | — | — | — |
| Red local · descubrimiento | — | — | — | — | Nombre y puerto |

Las pruebas de ICS y CalDAV usan dos identificadores de cuenta por origen, una serie con excepción, un asistente, una tarea, un adjunto y un campo desconocido. Los servidores locales Radicale y Xandikos verifican la actualización por ETag. El servidor propio se prueba con tres sesiones de dos cuentas. Faltan pruebas con cuentas externas y otros dispositivos.

En Radicale y Xandikos, dos clientes con cachés independientes leen la misma colección de prueba. Uno se queda sin actualizar mientras se edita una serie y se elimina una tarea. Al volver a leer, ambos coinciden con una descarga completa, incluida la cita desplazada. Se comprueba que el fichero remoto no cambia. Si el servidor rechaza la revisión solicitada o devuelve un ETag distinto, se conserva la copia anterior. Faltan iCloud, Fruux y las pruebas entre dispositivos físicos.

## Pruebas comparativas con cuentas de ensayo

Usa dos cuentas ficticias, un calendario vacío y dos dispositivos. Ejecuta cada fila por separado en cada producto, primero con red y después sin red. Cuenta las acciones desde la vista inicial hasta la confirmación. Registra errores y cambios tras reconectar. No introduzcas datos personales, enlaces privados ni claves. Las condiciones esperadas son criterios de prueba. Aún no se han medido los resultados en ambas aplicaciones.

![Registro de prueba](images/test-log.png)

## Planificar la semana

| Prueba | Producto y enlace | Versión y plan | Entorno | Pasos | Comprobar | Resultado e incidencia | Estado |
|---|---|---|---|---|---|---|---|
| `W1-B` | [BusyCal](https://www.busymac.com/docs/busycal/70588-week-view#customizedays) | 2026.4.8 · Plan por verificar | Mac | Abrir Semana y elegir cinco días | Número de columnas y día inicial | — | Sin ejecutar |
| `W1-F` | [Fantastical](https://flexibits.com/fantastical/help/calendar-views) | Por verificar | Mac | Abrir Semana y elegir cinco días | Número de columnas y día inicial | — | Sin ejecutar |
| `W2-B` | [BusyCal](https://www.busymac.com/docs/busycal/70588-week-view#all-day-section) | 2026.4.8 · Plan por verificar | Mac | Crear una cita de día completo el martes | Solo ocupa el martes | — | Sin ejecutar |
| `W2-F` | [Fantastical](https://flexibits.com/fantastical/help/adding-events-and-tasks) | Por verificar | Mac | Crear una cita de día completo el martes | Solo ocupa el martes | — | Sin ejecutar |
| `W3-B` | [BusyCal](https://www.busymac.com/docs/busycal/70588-week-view#creating-overlapping-events) | 2026.4.8 · Plan por verificar | Mac | Añadir citas de 9 a 10 y de 9:30 a 11 | Ambas citas se pueden seleccionar | — | Sin ejecutar |
| `W3-F` | [Fantastical](https://flexibits.com/fantastical/help/adding-events-and-tasks) | Por verificar | Mac | Añadir citas de 9 a 10 y de 9:30 a 11 | Ambas citas se pueden seleccionar | — | Sin ejecutar |
| `W4-B` | [BusyCal](https://www.busymac.com/docs/busycal/70588-week-view#changing-event-times) | 2026.4.8 · Plan por verificar | Mac | Arrastrar la segunda cita al jueves | Dura 90 minutos y no se duplica | — | Sin ejecutar |
| `W4-F` | [Fantastical](https://flexibits.com/fantastical/help/editing-events-and-tasks) | Por verificar | Mac | Arrastrar la segunda cita al jueves | Dura 90 minutos y no se duplica | — | Sin ejecutar |
| `W5-B` | [BusyCal](https://www.busymac.com/docs/busycal/70588-week-view#multiple-time-zones) | 2026.4.8 · Plan por verificar | Mac | Mostrar Madrid y Nueva York en marzo | Diferencia horaria antes y después del cambio de hora | — | Sin ejecutar |
| `W5-F` | [Fantastical](https://flexibits.com/fantastical/help/settings) | Por verificar | Mac | Mostrar Madrid y Nueva York en marzo | Diferencia horaria antes y después del cambio de hora | — | Sin ejecutar |
| `W6-B` | [BusyCal](https://www.busymac.com/docs/busycal/70623-syncing-busycal-with-an-ios-device) | 2026.4.8 · Plan por verificar | Sincronización | Editar el jueves y consultar el segundo dispositivo | Una sola versión tras reconectar | — | Sin ejecutar |
| `W6-F` | [Fantastical](https://flexibits.com/fantastical/help/getting-started) | Por verificar | Sincronización | Editar el jueves y consultar el segundo dispositivo | Una sola versión tras reconectar | — | Sin ejecutar |

## Cambiar una invitación

| Prueba | Producto y enlace | Versión y plan | Entorno | Pasos | Comprobar | Resultado e incidencia | Estado |
|---|---|---|---|---|---|---|---|
| `I1-B` | [BusyCal](https://www.busymac.com/docs/busycal/70615-meetings-and-invitations#sending-meeting-invitations) | 2026.4.8 · Plan por verificar | Mac | Invitar a la segunda cuenta a una serie semanal | Una invitación con la serie correcta | — | Sin ejecutar |
| `I1-F` | [Fantastical](https://flexibits.com/fantastical/help/invitations) | Por verificar | Mac | Invitar a la segunda cuenta a una serie semanal | Una invitación con la serie correcta | — | Sin ejecutar |
| `I2-B` | [BusyCal](https://www.busymac.com/docs/busycal/70615-meetings-and-invitations#receiving-meeting-invitations) | 2026.4.8 · Plan por verificar | Mac | Aceptar desde la segunda cuenta | El organizador ve la respuesta | — | Sin ejecutar |
| `I2-F` | [Fantastical](https://flexibits.com/fantastical/help/invitations) | Por verificar | Mac | Aceptar desde la segunda cuenta | El organizador ve la respuesta | — | Sin ejecutar |
| `I3-B` | [BusyCal](https://www.busymac.com/docs/busycal/70596-repeating-events) | 2026.4.8 · Plan por verificar | Mac | Mover solo la segunda reunión una hora | Las demás fechas se conservan | — | Sin ejecutar |
| `I3-F` | [Fantastical](https://flexibits.com/fantastical/help/editing-events-and-tasks) | Por verificar | Mac | Mover solo la segunda reunión una hora | Las demás fechas se conservan | — | Sin ejecutar |
| `I4-B` | [BusyCal](https://www.busymac.com/docs/busycal/70615-meetings-and-invitations#propose-meeting-times) | 2026.4.8 · Plan por verificar | Mac | Proponer otra hora desde la cuenta invitada | El organizador puede revisar la propuesta | — | Sin ejecutar |
| `I4-F` | [Fantastical](https://flexibits.com/fantastical/help/invitations) | Por verificar | Mac | Proponer otra hora desde la cuenta invitada | El organizador puede revisar la propuesta | — | Sin ejecutar |
| `I5-B` | [BusyCal](https://www.busymac.com/docs/busycal/70615-meetings-and-invitations#cancelling-meetings) | 2026.4.8 · Plan por verificar | Sincronización | Cancelar la segunda reunión y volver a sincronizar | Se retira solo esa fecha en las dos cuentas | — | Sin ejecutar |
| `I5-F` | [Fantastical](https://flexibits.com/fantastical/help/invitations) | Por verificar | Sincronización | Cancelar la segunda reunión y volver a sincronizar | Se retira solo esa fecha en las dos cuentas | — | Sin ejecutar |

## Completar una tarea vencida

| Prueba | Producto y enlace | Versión y plan | Entorno | Pasos | Comprobar | Resultado e incidencia | Estado |
|---|---|---|---|---|---|---|---|
| `T1-B` | [BusyCal](https://www.busymac.com/docs/busycal/70594-tasks#creating-to-dos) | 2026.4.8 · Plan por verificar | Mac | Crear una tarea con vencimiento ayer | La lista indica el retraso | — | Sin ejecutar |
| `T1-F` | [Fantastical](https://flexibits.com/fantastical/help/adding-events-and-tasks) | Por verificar | Mac | Crear una tarea con vencimiento ayer | La lista indica el retraso | — | Sin ejecutar |
| `T2-B` | [BusyCal](https://www.busymac.com/docs/busycal/70594-tasks#show-to-dos-in-the-calendar) | 2026.4.8 · Plan por verificar | Mac | Mostrar la tarea en Semana y volver a la lista | Se conserva el vencimiento original | — | Sin ejecutar |
| `T2-F` | [Fantastical](https://flexibits.com/fantastical/help/calendar-views) | Por verificar | Mac | Mostrar la tarea en Semana y volver a la lista | Se conserva el vencimiento original | — | Sin ejecutar |
| `T3-B` | [BusyCal](https://www.busymac.com/docs/busycal/sub-tasks) | 2026.4.8 · Plan por verificar | Mac | Añadir una subtarea y completar la principal | Estado de la subtarea y aviso previo | — | Sin ejecutar |
| `T3-F` | [Fantastical](https://flexibits.com/fantastical/help/editing-events-and-tasks) | Por verificar | Mac | Añadir una subtarea y completar la principal | Estado de la subtarea y aviso previo | — | Sin ejecutar |
| `T4-B` | [BusyCal](https://www.busymac.com/docs/busycal/70594-tasks#repeating-to-dos) | 2026.4.8 · Plan por verificar | Mac | Repetir cada viernes y completar una vez | Una sola próxima fecha | — | Sin ejecutar |
| `T4-F` | [Fantastical](https://flexibits.com/fantastical/help/adding-events-and-tasks) | Por verificar | Mac | Repetir cada viernes y completar una vez | Una sola próxima fecha | — | Sin ejecutar |
| `T5-B` | [BusyCal](https://www.busymac.com/docs/busycal/114450-using-busycal-with-reminders) | 2026.4.8 · Plan por verificar | Sincronización | Reabrir la tarea desde el segundo dispositivo | Un solo elemento pendiente en los dos equipos | — | Sin ejecutar |
| `T5-F` | [Fantastical](https://flexibits.com/fantastical/help/getting-started) | Por verificar | Sincronización | Reabrir la tarea desde el segundo dispositivo | Un solo elemento pendiente en los dos equipos | — | Sin ejecutar |

## Reservar una cita

| Prueba | Producto y enlace | Versión y plan | Entorno | Pasos | Comprobar | Resultado e incidencia | Estado |
|---|---|---|---|---|---|---|---|
| `R1-B` | [BusyCal](https://www.busymac.com/docs/bookings/bookings-and-requests/) | 2026.4.8 · Plan por verificar | Web | Publicar dos huecos con aprobación manual | Solo se muestran los dos huecos | — | Sin ejecutar |
| `R1-F` | [Fantastical](https://flexibits.com/fantastical/help/openings) | Por verificar | Web | Publicar dos huecos con aprobación manual | Solo se muestran los dos huecos | — | Sin ejecutar |
| `R2-B` | [BusyCal](https://www.busymac.com/docs/bookings/bookings-and-requests/) | 2026.4.8 · Plan por verificar | Web | Abrir el enlace en otra zona horaria | La hora local representa el mismo instante | — | Sin ejecutar |
| `R2-F` | [Fantastical](https://flexibits.com/fantastical/help/openings) | Por verificar | Web | Abrir el enlace en otra zona horaria | La hora local representa el mismo instante | — | Sin ejecutar |
| `R3-B` | [BusyCal](https://www.busymac.com/docs/bookings/bookings-and-requests/) | 2026.4.8 · Plan por verificar | Web | Solicitar el mismo hueco desde dos sesiones | Nunca se confirman dos reservas simultáneas | — | Sin ejecutar |
| `R3-F` | [Fantastical](https://flexibits.com/fantastical/help/openings) | Por verificar | Web | Solicitar el mismo hueco desde dos sesiones | Nunca se confirman dos reservas simultáneas | — | Sin ejecutar |
| `R4-B` | [BusyCal](https://www.busymac.com/docs/bookings/bookings-and-requests/) | 2026.4.8 · Plan por verificar | Mac | Aprobar una solicitud y revisar el calendario | Una cita y una confirmación | — | Sin ejecutar |
| `R4-F` | [Fantastical](https://flexibits.com/fantastical/help/openings) | Por verificar | Mac | Aprobar una solicitud y revisar el calendario | Una cita y una confirmación | — | Sin ejecutar |
| `R5-B` | [BusyCal](https://www.busymac.com/docs/bookings/bookings-and-requests/) | 2026.4.8 · Plan por verificar | Web | Retirar la página y volver a abrir el enlace | No se admiten más solicitudes | — | Sin ejecutar |
| `R5-F` | [Fantastical](https://flexibits.com/fantastical/help/openings) | Por verificar | Web | Retirar la página y volver a abrir el enlace | No se admiten más solicitudes | — | Sin ejecutar |

## Widgets de macOS

| Prueba | Producto y enlace | Versión y plan | Entorno | Pasos | Comprobar | Resultado e incidencia | Estado |
|---|---|---|---|---|---|---|---|
| `G1-B` | [BusyCal](https://www.busymac.com/docs/busycal/145200-widgets#widget-sizes) | 2026.4.8 · Plan por verificar | Extensión | Añadir el widget de menor tamaño | Legibilidad del día y la hora | — | Sin ejecutar |
| `G1-F` | [Fantastical](https://flexibits.com/fantastical/help/widgets-and-extensions#widgets-and-extensions) | Por verificar | Extensión | Añadir el widget de menor tamaño | Legibilidad del día y la hora | — | Sin ejecutar |
| `G2-B` | [BusyCal](https://www.busymac.com/docs/busycal/145200-widgets#common-widget-options) | 2026.4.8 · Plan por verificar | Extensión | Elegir un conjunto con un solo calendario | Solo se muestran citas del conjunto | — | Sin ejecutar |
| `G2-F` | [Fantastical](https://flexibits.com/fantastical/help/widgets-and-extensions#widgets-and-extensions) | Por verificar | Extensión | Elegir un conjunto con un solo calendario | Solo se muestran citas del conjunto | — | Sin ejecutar |
| `G3-B` | [BusyCal](https://www.busymac.com/docs/busycal/145200-widgets#upcoming-widgets) | 2026.4.8 · Plan por verificar | Extensión | Crear una reunión y retrasarla una hora | Hora nueva y tiempo hasta la actualización | — | Sin ejecutar |
| `G3-F` | [Fantastical](https://flexibits.com/fantastical/help/widgets-and-extensions#widgets-and-extensions) | Por verificar | Extensión | Crear una reunión y retrasarla una hora | Hora nueva y tiempo hasta la actualización | — | Sin ejecutar |
| `G4-B` | [BusyCal](https://www.busymac.com/docs/busycal/145200-widgets#calendar-grid-widgets) | 2026.4.8 · Plan por verificar | Extensión | Seleccionar el último día de febrero de 2028 | Se abre el 29 de febrero | — | Sin ejecutar |
| `G4-F` | [Fantastical](https://flexibits.com/fantastical/help/widgets-and-extensions#widgets-and-extensions) | Por verificar | Extensión | Seleccionar el último día de febrero de 2028 | Se abre el 29 de febrero | — | Sin ejecutar |
| `G5-B` | [BusyCal](https://www.busymac.com/docs/busycal/145200-widgets#task-widgets) | 2026.4.8 · Plan por verificar | Extensión | Completar una tarea en la aplicación | La tarea sale de la lista de pendientes | — | Sin ejecutar |
| `G5-F` | [Fantastical](https://flexibits.com/fantastical/help/widgets-and-extensions#widgets-and-extensions) | Por verificar | Extensión | Completar una tarea en la aplicación | La tarea sale de la lista de pendientes | — | Sin ejecutar |
| `G6-B` | [BusyCal](https://www.busymac.com/docs/busycal/145200-widgets#common-widget-options) | 2026.4.8 · Plan por verificar | Extensión | Marcar una cita con título ficticio como privada | Visibilidad del título y destino al pulsar | — | Sin ejecutar |
| `G6-F` | [Fantastical](https://flexibits.com/fantastical/help/widgets-and-extensions#widgets-and-extensions) | Por verificar | Extensión | Marcar una cita con título ficticio como privada | Visibilidad del título y destino al pulsar | — | Sin ejecutar |
| `G7-B` | [BusyCal](https://www.busymac.com/docs/busycal/145200-widgets#4-interactive-widgets) | 2026.4.8 · Plan por verificar | Extensión | Crear una tarea desde el widget y cancelar | No se guarda ninguna tarea | — | Sin ejecutar |
| `G7-F` | [Fantastical](https://flexibits.com/fantastical/help/widgets-and-extensions#widgets-and-extensions) | Por verificar | Extensión | Crear una tarea desde el widget y cancelar | No se guarda ninguna tarea | — | Sin ejecutar |
| `G8-B` | [BusyCal](https://www.busymac.com/docs/busycal/145200-widgets#3-launch-busycal) | 2026.4.8 · Plan por verificar | Extensión | Cerrar la aplicación y volver a abrirla | Se conserva el filtro del widget | — | Sin ejecutar |
| `G8-F` | [Fantastical](https://flexibits.com/fantastical/help/widgets-and-extensions#widgets-and-extensions) | Por verificar | Extensión | Cerrar la aplicación y volver a abrirla | Se conserva el filtro del widget | — | Sin ejecutar |

## Delegación entre dos cuentas

| Prueba | Producto y enlace | Versión y plan | Entorno | Pasos | Comprobar | Resultado e incidencia | Estado |
|---|---|---|---|---|---|---|---|
| `D1-B` | [BusyCal](https://www.busymac.com/docs/busycal/77661-sharing-calendars#sharing-permissions) | 2026.4.8 · Plan por verificar | Sincronización | Compartir en modo lectura e intentar cambiar la hora desde la segunda cuenta | La hora original se conserva en ambos clientes | — | Sin ejecutar |
| `D1-F` | [Fantastical](https://flexibits.com/fantastical/help/settings#settings) | Por verificar | Sincronización | Compartir en modo lectura e intentar cambiar la hora desde la segunda cuenta | La hora original se conserva en ambos clientes | — | Sin ejecutar |
| `D2-B` | [BusyCal](https://www.busymac.com/docs/busycal/70636-using-busycal-with-google#google-calendar-sharing) | 2026.4.8 · Plan por verificar | Sincronización | Dar permiso de edición en Google y mover una sola repetición | El resto de la serie permanece intacto | — | Sin ejecutar |
| `D2-F` | [Fantastical](https://flexibits.com/fantastical/help/settings#settings) | Por verificar | Sincronización | Dar permiso de edición en Google y mover una sola repetición | El resto de la serie permanece intacto | — | Sin ejecutar |
| `D3-B` | [BusyCal](https://www.busymac.com/docs/busycal/70647-using-busycal-with-caldav#delegates) | 2026.4.8 · Plan por verificar | Sincronización | Aceptar una invitación como delegado de CalDAV | Identidad de quien responde y número de respuestas | — | Sin ejecutar |
| `D3-F` | [Fantastical](https://flexibits.com/fantastical/help/settings#settings) | Por verificar | Sincronización | Aceptar una invitación como delegado de CalDAV | Identidad de quien responde y número de respuestas | — | Sin ejecutar |
| `D4-B` | [BusyCal](https://www.busymac.com/docs/busycal/70642-using-busycal-with-exchange-office-365#sharing-secondary-calendars) | 2026.4.8 · Plan por verificar | Sincronización | Compartir solo un calendario secundario de Exchange | La otra cuenta no ve el calendario principal | — | Sin ejecutar |
| `D4-F` | [Fantastical](https://flexibits.com/fantastical/help/settings#settings) | Por verificar | Sincronización | Compartir solo un calendario secundario de Exchange | La otra cuenta no ve el calendario principal | — | Sin ejecutar |
| `D5-B` | [BusyCal](https://www.busymac.com/docs/busycal/77661-sharing-calendars#sharing-permissions) | 2026.4.8 · Plan por verificar | Sincronización | Revocar el acceso mientras el delegado edita sin conexión y reconectar | La edición pendiente no llega al propietario | — | Sin ejecutar |
| `D5-F` | [Fantastical](https://flexibits.com/fantastical/help/settings#settings) | Por verificar | Sincronización | Revocar el acceso mientras el delegado edita sin conexión y reconectar | La edición pendiente no llega al propietario | — | Sin ejecutar |

## Archivos adjuntos entre clientes

| Prueba | Producto y enlace | Versión y plan | Entorno | Pasos | Comprobar | Resultado e incidencia | Estado |
|---|---|---|---|---|---|---|---|
| `A1-B` | [BusyCal](https://www.busymac.com/docs/busycal/70630-using-busycal-with-icloud#travel-time-attachments) | 2026.4.8 · Plan por verificar | Sincronización | Añadir un PDF de prueba a una cita de iCloud con trayecto | Duración del trayecto tras sincronizar | — | Sin ejecutar |
| `A1-F` | [Fantastical](https://flexibits.com/fantastical/help/attachments#attachments) | Por verificar | Sincronización | Añadir un PDF de prueba a una cita de iCloud con trayecto | Duración del trayecto tras sincronizar | — | Sin ejecutar |
| `A2-B` | [BusyCal](https://www.busymac.com/docs/busycal/140983-using-busycal-with-office-365-microsoft-graph#attachments) | 2026.4.8 · Plan por verificar | Sincronización | Abrir una cita antigua de Microsoft 365 y descargar el adjunto | Comparar tamaño y SHA-256 con el original | — | Sin ejecutar |
| `A2-F` | [Fantastical](https://flexibits.com/fantastical/help/attachments#attachments) | Por verificar | Sincronización | Abrir una cita antigua de Microsoft 365 y descargar el adjunto | Comparar tamaño y SHA-256 con el original | — | Sin ejecutar |
| `A3-B` | [BusyCal](https://www.busymac.com/docs/busycal/140983-using-busycal-with-office-365-microsoft-graph#attachments) | 2026.4.8 · Plan por verificar | Sincronización | Previsualizar un archivo descargado sin conexión y guardar una copia | La copia se abre sin modificar el evento | — | Sin ejecutar |
| `A3-F` | [Fantastical](https://flexibits.com/fantastical/help/attachments#attachments) | Por verificar | Sincronización | Previsualizar un archivo descargado sin conexión y guardar una copia | La copia se abre sin modificar el evento | — | Sin ejecutar |
| `A4-B` | [BusyCal](https://www.busymac.com/docs/busycal/140983-using-busycal-with-office-365-microsoft-graph#attachments) | 2026.4.8 · Plan por verificar | Sincronización | Eliminar uno de dos adjuntos y actualizar el otro cliente | Se conserva únicamente el archivo elegido para mantener | — | Sin ejecutar |
| `A4-F` | [Fantastical](https://flexibits.com/fantastical/help/attachments#attachments) | Por verificar | Sincronización | Eliminar uno de dos adjuntos y actualizar el otro cliente | Se conserva únicamente el archivo elegido para mantener | — | Sin ejecutar |
