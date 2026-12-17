# ownCalendar para macOS

Construir una agenda nativa que permita planificar una semana, gestionar tareas y coordinar reuniones desde el Mac. El usuario podrá empezar sin registrarse, conservar una copia portable y elegir qué cuentas conecta. Los servicios públicos serán opcionales.

## Estado de implementación

![Calendarios por color en la vista mensual](docs/images/month.png)

La app se compila con Swift Package Manager y se empaqueta en `.build/ownCalendar.app`. Véanse [ejecución y límites](GUIDE.es.md) y [matriz comparativa](docs/paridad.md). Las casillas marcadas indican implementación en el alcance señalado abajo. Una casilla abierta puede tener código parcial. No se ha cerrado ninguna entrega completa.

| Fases | Implementado o comprobado | Verificación o desarrollo pendiente |
|---|---|---|
| 00–02 | CI de macOS verificada en GitHub Actions. SQLite con índices, cola, borradores y revisiones, captura, motor de fechas, ICS y casos de prueba | Comparación de productos, proveedores de escritura, compatibilidad RFC completa |
| 03–06 | Seis vistas, editor, plantillas, tareas, asistente EventKit de lectura, agenda de menú y avisos múltiples | Interacción exhaustiva, permisos reales, escrituras remotas y ciclo de vida de avisos |
| 07–10 | Informe por cliente, etiqueta y calendario, huecos, suscripciones, conciliación por carpeta, mapa y previsión opcional | Impresión física, servidor ICS real, conectores directos, reuniones y tráfico real |
| 11–12 | Archivo verificado, instantáneas rotativas, restauración de ausentes o total | Recuperación en otro Mac, extensiones y accesibilidad completa |
| 13 | Páginas de prueba locales. RSVP privado con exportación administrativa. Se prueban simultaneidad, formularios y votación | Servicio público, integración en vivo y entrega de correo |
| 14–15 | MCP local y HTTP, pruebas automatizadas, DMG universal firmado y notarizado, actualización manual, guía sin conexión y revisión de secretos | Automatización externa, beta y despliegue gradual |

**Alcance de las integraciones** — La bandeja procesa archivos iTIP de un evento desde la agenda y el panel de avisos. El editor abre el servicio de correo con el ICS o exporta EML. El usuario confirma en correo. Se prueba la actualización selectiva de una aparición y la cancelación de otra sin contactar a destinatarios reales. El receptor de correo utiliza una tubería local del servidor de correo y revisión JSON. El conector de Zapier genera una clave de deduplicación y valida firmas con entregas simuladas. Faltan pruebas con SMTP y Zapier reales. Véanse los pasos en [GUIDE.es.md](GUIDE.es.md).

**Evidencia local** — 218 comprobaciones Swift, 53 pruebas de servicio y un recorrido nativo por seis vistas, avance semanal en Agenda continua, conservación de selección, apertura del editor, alta, deshacer, rehacer y dos ventanas independientes con inspector y barras configurables. Mac arm64 con macOS 27.3. Se ha probado la generación de solicitudes condicionales y la eliminación de alarmas remotas con datos sintéticos. Se importaron también 386 eventos de seis archivos ICS públicos descargados sin credenciales. No se ha comprobado el Llavero con credenciales reales, la entrega de notificaciones, la impresión física ni la sincronización simultánea con un servicio externo. El análisis original parte de documentación pública.

Las configuraciones Debug y Release del esquema compartido OwnCalendar se han compilado con Xcode 27.3 y firmado localmente en arm64. La prueba nativa también valida el PDF paginado con títulos privados ocultos. La previsión y las estimaciones de viaje usan datos simulados en las pruebas. Se verifican el margen, el adelanto del aviso por tráfico, la deduplicación y el cambio de destino. Contactos, Mapas, Llavero y los atajos globales requieren validación interactiva. El intercambio por carpeta prueba conciliación sin conectar a proveedores. Se probaron tres sesiones Swift contra el servidor propio por HTTP local, con aviso de cambios, alta idempotente, modificación y borrado. SQLite confirmó cinco cambios. Se prueban aparte la cola persistente, el cursor transaccional, los conflictos y la reconstrucción. La lectura CalDAV se ha probado con dos servidores locales. Sigue pendiente la escritura directa en calendarios externos. La agrupación visual y las preferencias se aplican según la vista. Véanse [privacidad](docs/privacidad.md) y [migración](GUIDE.es.md#Migración-desde-Calendario-BusyCal-o-Fantastical).

La suscripción es de solo lectura. Cada actualización compara la colección completa y reutiliza las citas y tareas cuyo ETag coincide. Si falla la descarga de un elemento, se conserva la última copia válida. Reconstruir caché vuelve a descargar la colección. Se ha probado con Radicale y Xandikos locales. Quedan pendientes iCloud y Fruux.

Todoist permite consultar tareas, crear, renombrar y completar desde el panel. Las pruebas simulan un conflicto, una respuesta perdida, el cambio de cuenta y la siguiente fecha de una serie. Falta validar con una cuenta real.

Videollamadas con tokens manuales. Las pruebas simulan los cuatro proveedores, la caducidad del token y la pérdida de respuesta. Falta validar con cuentas reales.

La revisión mensual comprueba los 105 artículos de los manuales y las seis suscripciones públicas, y ensaya la recuperación de la agenda y del servicio. Una regresión reproduce el fallo real al abrir copias SQLite en modo WAL sin archivos auxiliares. El ensayo entre el código de almacenamiento de 14de6ce y la versión actual incluye una escritura interrumpida por límite de archivo y la vuelta a la copia anterior. Falta la beta con usuarios y el seguimiento en producción. La prueba en un volumen temporal de 64 MiB reprodujo un disco lleno. Tras liberar espacio se conservaron la revisión, el borrador y el identificador de la operación pendiente.

Antes de publicar una versión etiquetada, GitHub compara los dos manuales con la última revisión y genera una hoja de pruebas temporal. Si cambia un capítulo, la jerarquía de apartados o el destino de un enlace de sección, la publicación se detiene. La ejecución manual de macOS preview en main permite ensayar esta comprobación. Los recorridos en ambas aplicaciones requieren cuentas de prueba.

La prueba de ventanas en macOS 27.3 recorrió dos pantallas, comprobó la miniagenda en pantalla completa y alternó el modo sin Dock. Al salir y volver a abrir la app con la restauración de macOS activada, dos ventanas recuperaron sus fechas, vistas, ajuste del inspector, identificadores de barra, tamaños y posiciones. En macOS 26 con Apple Silicon se verificó la entrada y salida de pantalla completa. En Split View se comprobó que las dos ventanas y la miniagenda permanecían visibles en el mismo espacio activo de 1920 × 1080 puntos.

El perfil cifrado viajó de un Mac arm64 con macOS 26.7.3 a un Mac Intel con macOS 15.8.3 y de vuelta. Ambos descargaron la misma suscripción pública y utilizaron la misma cuenta de prueba de ownCalendar. Se trasladó el historial de la cuenta entre servidores locales con claves independientes. El ensayo verificó preferencias, plantillas, filtros, conjuntos y anotaciones. Las referencias a contactos permanecieron en cada Mac. No se usaron cuentas personales ni una carpeta de iCloud.

`swift run WidgetChecks --preview`

![Widgets](docs/images/widgets.png)

**Conjuntos y widgets** — La ubicación requiere permiso y se puede anular por ventana. Se comprobaron coordenadas simuladas, prioridades, atajos, etiquetas, seis acciones, el filtro de concentración y la revocación del acceso a la agenda. Quedan la ubicación real, los comandos de voz, el índice personal y los cambios de concentración desde Ajustes.

La app firmada publicó una instantánea de prueba en el App Group. Otro proceso aislado, con el perfil y el código del proveedor de widgets, comprobó los filtros por conjunto y calendario, las rutas de las acciones y la cita privada sin título original ni identificador. Se renderizaron las cinco vistas de SwiftUI. Falta revisar la galería de WidgetKit en el escritorio.

Gatekeeper aceptó el DMG y la app 0.2.0. La prueba de actualización entre las compilaciones firmadas 0.1.0 y 0.2.0 conservó las dos ventanas al avanzar y al volver atrás. No comprueba la migración de datos reales.

**Avances parciales** — Xcode enlaza los seis módulos de CalendarCore. Se verificaron los identificadores, las firmas y el sandbox de la app y las extensiones. El servicio local prueba aprobaciones y borradores de correo. Las suscripciones ICS permiten pausar, reintentar y reconstruir la caché. Los enlaces se revisan antes de editar. Los webhooks tienen cola, firma, reintentos e historial. Quedan Zapier en vivo y los cambios de la agenda del Mac.

## Cómo ejecutar el plan

| Entrega | Fases necesarias | Prueba decisiva |
|---|---|---|
| Prototipo local | 00–03 | Crear una serie, mover una aparición y recuperarla al reiniciar sin red |
| MVP privado | 04–06 sobre el prototipo | Usar una semana real con Calendario y Recordatorios de macOS, captura rápida y avisos |
| Beta profesional | 07–11 | Coordinar reuniones entre cuentas, buscar, imprimir y recuperar datos |
| Candidato de escritorio | 12 y 14 sobre la beta | Trabajar desde la barra de menús, widgets y automatizaciones con permisos limitados |
| Servicios opcionales | 13 tras 08–10 | Reservar, votar y confirmar desde un navegador sin instalar la app |
| Lanzamiento y mantenimiento | 15 para cada canal | Instalar en un Mac limpio, actualizar y recuperar el estado anterior |

Las fases indican el orden recomendado. Se puede iniciar 07 al cerrar 03 y 12 al cerrar 06. Aplicar las pruebas de 15 desde el primer cambio. Para declarar cobertura completa deben cerrarse también los servicios opcionales y los conectores avanzados.

Cada casilla se convierte en una incidencia. Registrar responsable, dependencias, pruebas, versión de macOS y evidencia. Si un proveedor impide una función, documentar la limitación visible y mantener abierta la diferencia de cobertura.

## Referencias y trazabilidad

| Referencia oficial | Funciones que contrastar | Fases |
|---|---|---|
| [Guía de BusyCal para Mac e índice de capítulos](https://www.busymac.com/docs/busycal/70585-getting-started-with-busycal-for-mac/) | Vistas, tipos de evento, tareas, cuentas, disponibilidad, archivos e integraciones | 01–12, 14 |
| [Ventana de BusyCal](https://www.busymac.com/docs/busycal/70586-the-busycal-window/) y [preferencias](https://www.busymac.com/docs/busycal/70607-preferences/) | Paneles, edición, apariencia, avisos y comportamiento | 03–06, 11–12 |
| [Filtros inteligentes de BusyCal](https://www.busymac.com/docs/busycal/70612-smart-filters/) | Selección de calendarios y reglas de visualización | 07 |
| [BusyCal Bookings](https://www.busymac.com/docs/bookings/bookings-and-requests/) | Solicitudes, aprobación, bandeja y reprogramación | 13 |
| [Fantastical para Mac](https://flexibits.com/fantastical/help) y [catálogo](https://flexibits.com/fantastical) | Agenda continua, trimestre, conferencias, extensiones y colaboración | 03–14 |
| [Ajustes de Fantastical](https://flexibits.com/fantastical/help/settings) y [captura y plantillas](https://flexibits.com/fantastical/help/adding-events-and-tasks) | Rangos variables, delegación, duplicados, entrada rápida | 03–08, 12 |
| [Openings](https://flexibits.com/fantastical/help/openings), [Proposals](https://flexibits.com/fantastical/help/proposals) y [RSVP](https://flexibits.com/fantastical/help/rsvp) | Reservas, sondeos y asistencia por enlace | 13 |

## 00 · Fijar alcance y preparar el proyecto

Base técnica del prototipo · SwiftUI para ventanas y ajustes, AppKit para la tabla cronológica, teclado y origen de arrastre. El destino de compilación es macOS 14.0. El ejecutable Release incluye arm64 y x86_64. Se verificó la ejecución en arm64 con macOS 27.3. La semana densa registró 512,9 MiB de pico y 0,039 % de un núcleo en reposo al repetir la medición. Se ejecutaron las seis vistas y dos recorridos de accesibilidad en un Mac Intel con macOS 15.8.3. Falta probar macOS 14.

- [ ] Crear docs/paridad.md con una fila por capítulo de ambos índices y subfunción observable. Anotar producto, versión, plan, enlace, pasos, resultado, incidencia y estado. Distinguir app de Mac, web, extensión y sincronización con otros dispositivos. Repetir la revisión antes de publicar.
- [ ] Con cuentas de prueba, reproducir en ambas apps la planificación semanal, una invitación modificada, una tarea vencida y una reserva. Medir pasos, errores y funcionamiento sin red. Diseñar flujos e iconos propios.
- [x] Validar como punto de partida macOS 14+, Swift, SwiftUI para ventanas y ajustes, AppKit para cuadrículas, teclado y arrastre. Probar rendimiento y accesibilidad con una semana densa antes de fijar la versión mínima y las arquitecturas.
- [x] Crear proyecto Xcode, esquema compartido, configuraciones Debug/Release, identificadores, sandbox y paquetes Domain, Storage, Sync, Providers, CalendarUI y Automation. Separar app, widgets y futuros servicios web.
- [x] Configurar CI en macOS con compilación limpia, pruebas unitarias y de interfaz, formato y detección de secretos. Inyectar reloj, zona, idioma, red y almacén. Generar datos sintéticos reproducibles.

**Salida** — Un clon limpio abre una ventana con datos de prueba y ejecuta la misma batería en local y CI sin credenciales.

## 01 · Modelo, persistencia y recuperación

- [x] Definir cuenta, colección, evento, tarea, aparición, excepción, participante, recurso, alarma, etiqueta, adjunto, ubicación y conferencia. Separar propiedades compartidas de anotaciones privadas, colores y elementos ocultos.
- [x] Asignar ID local estable. Mapear proveedor, cuenta, colección, ID remoto, UID iCalendar, RECURRENCE-ID original y revisión. Mantener la identidad al mover una aparición. No deduplicar por título.
- [x] Implementar SQLite con migraciones transaccionales, claves externas, índices por fecha y colección, búsqueda FTS y consultas por intervalo. Serializar escrituras y publicar cambios incrementales a las ventanas.
- [x] Guardar borrador, operación pendiente e historial en una transacción. Registrar eliminaciones hasta confirmar la sincronización. Definir deshacer y rehacer locales y operaciones compensatorias para cambios ya enviados.
- [x] Implementar copia consistente antes de migrar, comprobación de integridad, restauración en ubicación temporal y modo de recuperación de solo lectura. Guardar credenciales en Keychain y excluirlas de copias y diagnósticos.

**Salida** — Interrumpir una escritura y una migración. Reabrir sin perder el último estado confirmado ni duplicar operaciones.

## 02 · Tiempo, recurrencias e intercambio

**Avance del motor** — Se prueban semanas alternas con dos inicios de semana, ordinales, selección del primer y último laborable, límites inclusivos, excepciones y caché por regla y rango. VTIMEZONE admite zonas del sistema, alias X-LIC-LOCATION, desplazamientos fijos y transiciones personalizadas. GUIDE.es.md detalla los límites de expansión y las variantes de RFC 5545 aún no admitidas.

- [x] Separar fecha civil, hora flotante e instante con zona IANA. Usar intervalos con fin exclusivo. Admitir zonas distintas de salida y llegada, eventos nocturnos, varios días y días completos sin conversión accidental a UTC.
- [x] Implementar o integrar un motor compatible con [iCalendar, RFC 5545](https://www.rfc-editor.org/rfc/rfc5545). Cubrir RRULE, RDATE, EXDATE, DTSTART, COUNT, UNTIL, BYDAY, BYSETPOS, WKST y VTIMEZONE. Limitar expansión al rango visible con caché invalidable.
- [x] Editar o eliminar esta aparición, toda la serie o desde aquí. Dividir la serie cuando proceda, recalcular límites y conservar excepciones, asistentes y alarmas. Previsualizar pérdidas si el destino no admite la operación.
- [x] Leer y escribir ICS con VEVENT, VTODO, VALARM, caracteres escapados, líneas plegadas y campos desconocidos conservados. Aislar entradas inválidas y limitar tamaño, profundidad y recurrencias. No enviar invitaciones al importar.
- [x] Crear pruebas de ida y vuelta con último viernes, día 31, 29 de febrero, horas inexistentes y repetidas en Madrid, viaje Madrid–Nueva York y excepción trasladada fuera del intervalo consultado.

**Salida** — Comparar las apariciones de dos años con resultados esperados independientes. Reimportar dos veces el mismo archivo sin duplicar la serie.

## 03 · Agenda y edición local

- [x] Diseñar barra lateral plegable con cuentas, grupos, colores, visibilidad individual o exclusiva, minicalendario y listas. Añadir barra de herramientas configurable, inspector acoplado o flotante y varias ventanas con estado independiente.
- [x] Construir día, semana y mes con carril de día completo, línea de hora actual, solapamientos, eventos que cruzan medianoche, indicadores de desbordamiento y expansión de celdas. Añadir agenda cronológica junto a una tira de días navegable.
- [x] Implementar hoy, ir a fecha, selector de fecha y hora, avance por periodo, desplazamiento continuo, zoom y conservación de selección al cambiar de vista. Resolver teclado, trackpad y foco de VoiceOver.
- [x] Crear por doble clic o selección de intervalo. Mover, redimensionar, copiar con modificador, cortar, pegar, duplicar y borrar. Admitir selección múltiple, menús contextuales, edición directa y cancelación con Escape.
- [x] Editar título, calendario, fecha, duración, zona, disponibilidad, privacidad, estado, ubicación, URL, notas con enlaces, etiquetas, color, iconos, gráficos y alertas. Añadir notas diarias y adhesivas locales con exportación explícita.
- [x] Adjuntar archivos, fotos y enlaces mediante selector o arrastre. Mostrar vista previa y distinguir copia local, referencia con permiso persistente y adjunto remoto. Avisar antes de compartir archivos privados.

**Salida** — Crear y modificar una semana completa sin ratón. Comprobar que dos ventanas reflejan cada cambio y que deshacer restaura fechas y selección.

## 04 · Calendario y Recordatorios del Mac

- [x] Crear asistente con modo local, conexión a cuentas del sistema mediante EventKit y apertura de ICS. Pedir permisos al activar cada integración. Resolver acceso parcial, denegación, revocación y reconexión.
- [x] Definir contrato por adaptador para enumerar colecciones, leer cambios, guardar, eliminar y declarar capacidades por colección. Desactivar acciones no admitidas con explicación. Mostrar origen y última actualización.
- [x] Importar calendarios y listas del sistema por ventanas temporales. Observar cambios externos, reconciliar identificadores tras resincronizar y evitar dos rutas de escritura para la misma cuenta.
- [x] Elegir calendario y lista predeterminados. Crear, renombrar, recolorear y eliminar colecciones cuando sea posible. Confirmar alcance de borrado y distinguir ocultar, desconectar y eliminar del servidor.
- [ ] Verificar en un Mac real con iCloud y otra cuenta configurada en el sistema. Comprobar cambios desde Calendario, Recordatorios y un segundo dispositivo.

La prueba de interfaz simula tres orígenes con el mismo nombre de colección. Comprueba la actualización del inspector, las fechas de lectura independientes y la pérdida de acceso a Calendario sin perder Recordatorios ni Google. La prueba con permisos reales y dos dispositivos sigue pendiente.

**Salida** — Crear en ownCalendar, modificar fuera y borrar desde el Mac. Cada elemento aparece una vez. Revocar acceso deja disponible el contenido local independiente.

## 05 · Tareas y captura rápida

- [x] Implementar bandeja, listas, secciones, subtareas, prioridad, progreso, inicio, vencimiento con o sin hora, recordatorios, notas, enlaces, etiquetas, orden manual y tareas sin fecha.
- [x] Mostrar tareas junto a eventos o en panel separado. Arrastrar para programar, asignar duración, convertir evento en tarea y viceversa, pegar líneas como tareas y revisar los campos que se perderían.
- [x] Filtrar pendientes, hoy, próximas, vencidas y completadas. Permitir arrastre automático de pendientes a hoy conservando vencimiento original. Repetir desde fecha prevista o desde finalización. Reabrir sin generar copias.
- [x] Crear analizador local en español e inglés con sugerencias de contactos, ubicaciones y entradas previas. Detectar tipo, fechas relativas, intervalos, zona, repetición, alarma, calendario y lista. Ampliar idiomas según la matriz de paridad.
- [x] Mostrar interpretación editable mientras se escribe. Resaltar ambigüedades y ofrecer formulario manual. Guardar plantillas de eventos y tareas con fechas relativas, asistentes y alertas. Poder borrar el historial de sugerencias.

**Salida** — Con reloj fijo probar «Dentista el próximo martes de 9 a 10 en Madrid» y «Llamar a Ana cada dos viernes». Cambiar la fecha antes de guardar y verificar el resultado tras sincronizar.

## 06 · Avisos y acceso inmediato

- [x] Programar avisos múltiples absolutos o relativos al inicio y fin, incluidos días completos, cumpleaños y tareas. Definir valores por cuenta y tipo, sonido y contenido privado en pantalla bloqueada.
- [x] Ofrecer notificaciones del sistema y ventana propia de alarmas pendientes con posponer por intervalo o hasta una fecha, descartar, abrir, completar y entrar en reunión. Añadir silencio temporal y horario de descanso.
- [x] Elegir un responsable de avisos por origen. Reconciliar al editar, cancelar, despertar, cambiar zona o reiniciar. Explicar cómo evitar avisos paralelos de otras aplicaciones.
- [x] Crear miniagenda en la barra de menús con fecha, próxima cita, cuenta atrás, búsqueda, alta rápida y enlace de reunión. Añadir atajo global configurable, ventana separable, inicio de sesión opcional y comportamiento explícito al cerrar o salir.

**Salida MVP** — Probar sin red, con el Mac dormido y con avisos denegados. Una cita cancelada no avisa y una alarma pospuesta sobrevive al reinicio.

## 07 · Vistas avanzadas, filtros y análisis

- [x] Añadir trimestre, año con densidad de ocupación y lista tabular con columnas, agrupación, ordenación y totales. Permitir navegar del año al día y volver al mismo punto.
- [x] Configurar días por semana, semanas por mes y trimestre, inicio fijo o móvil, fines de semana, horario laboral, horas visibles, números de semana con inicio personalizado, formatos regionales y segunda escala horaria.
- [x] Personalizar tipografía, densidad, temas claro, oscuro y mixto, colores, icono del Dock con fecha, horas finales, insignias, rechazados y elementos ocultos. Combinar coincidencias visuales conservando acceso a cada original.
- [x] Buscar por texto, fecha, cuenta, tipo, participante, ubicación, notas, etiqueta y estado. Admitir operadores todas, alguna y ninguna, búsquedas guardadas y navegación al resultado. Encontrar y reemplazar con vista previa, exclusión de solo lectura y deshacer.
- [x] Crear conjuntos de calendarios con vista, filtros, valores predeterminados y atajo. Activar por ubicación o modo de concentración con permiso, prioridad y anulación manual. Añadir reglas de etiquetado automático con simulación.
- [x] Calcular tiempo por calendario, cliente o etiqueta. Diferenciar suma de duraciones y tiempo ocupado sin solapamientos. Configurar exclusión de viajes y días completos. Exportar desglose CSV e imprimir el informe.

**Salida** — Dos citas de 9 a 10 y de 9:30 a 10:30 suman 120 minutos y ocupan 90. Cambiar de conjunto actualiza vistas, búsqueda y totales sin alterar datos.

## 08 · Sincronización directa y proveedores

- [x] Implementar ciclo por cuenta con descarga inicial paginada, cursor incremental, cola persistente de cambios, reintentos con espera creciente, límites de cuota y renovación de permisos. Confirmar cursor y datos en la misma transacción.
- [x] Comparar base, edición local y revisión remota. Fusionar campos independientes. Para conflictos del mismo campo o borrado frente a edición, mostrar ambas versiones y permitir conservar copia. Tras una respuesta perdida consultar el servidor antes de reintentar un alta.
- [x] Crear pantalla de estado con pendientes, errores por elemento, reintento, pausa, sincronización manual y reconstrucción de caché conservando cambios sin enviar. Implementar notificaciones remotas cuando proceda y sondeo de respaldo.
- [ ] Para cada fila siguiente registrar soporte real de lectura, escritura, series, invitaciones, delegación, listas, adjuntos, privacidad, alarmas y metadatos. Probar con dos clientes y cuentas de ensayo. No sobrescribir campos desconocidos.

| Conector pendiente | Implementación y prueba |
|---|---|
| Google Calendar y Tasks | Lectura OAuth, cambios, calendarios compartidos, color, Meet, listas y subtareas. OAuth, calendario principal, lectura incremental y listas probados con una cuenta real mediante los clientes Swift. Pendientes interfaz real, calendarios compartidos, Meet y subtareas. Caducidad de cursor simulada |
| Microsoft 365 y Outlook | Microsoft Graph de lectura, cambios delta, buzón delegado, salas, Teams y To Do. OAuth, lectura del calendario principal y actualización delta verificados con una cuenta personal mediante los clientes Swift. Pendientes la interfaz con cuenta real, cuentas organizativas, buzones delegados, salas y To Do |
| Exchange empresarial | Identificar instalaciones y métodos de acceso compatibles. Probar servidor local y documentar diferencias frente a Graph |
| iCloud directo, CalDAV, Fruux y servidores propios | Descubrimiento, colecciones, ETag, cambios incrementales o comparación completa, VEVENT y VTODO. Probar contra dos servidores distintos |
| Todoist | Proyectos, secciones, etiquetas, prioridades, recurrencias y finalización. Verificar cambios en ambos sentidos |
| 2Do y otros clientes de tareas | Comprobar interoperabilidad mediante almacén común, subtareas y propiedades extendidas. Conservar datos exclusivos del cliente |
| Suscripciones ICS y webcal | Solo lectura, actualización condicional, frecuencia, autenticación, supresión de alarmas externas y baja sin afectar al origen |
| Red local | Bonjour opcional, autenticación y reconexión tras perder la respuesta de escritura en un Mac. Pendiente comprobar dos equipos sin Internet |

En Radicale y Xandikos, dos clientes con cachés independientes leen la misma colección de prueba. Uno se queda sin actualizar mientras se edita una serie y se elimina una tarea. Al volver a leer, ambos coinciden con una descarga completa, incluida la cita desplazada. Se comprueba que el fichero remoto no cambia. Si el servidor rechaza la revisión solicitada o devuelve un ETag distinto, se conserva la copia anterior. Faltan iCloud, Fruux y las pruebas entre dispositivos físicos.

- [x] Sincronizar opcionalmente preferencias, plantillas, filtros y metadatos privados entre Macs mediante almacén separado y versionado. Probar con otro dispositivo que consuma las mismas cuentas y suscripciones.

**Salida** — Ejecutar por conector alta, edición concurrente, pérdida de red, reinicio, borrado remoto y resincronización completa. Comparar objetos y excepciones en los dos extremos. Publicar las diferencias observadas.

## 09 · Reuniones, disponibilidad y calendarios compartidos

- [x] Integrar contactos del sistema y enlaces a BusyContacts cuando sea viable. Autocompletar grupos, identidades y alias. Asociar citas a una persona y consultar su historial sin enviar la libreta al servidor.
- [x] Implementar organizador, asistentes obligatorios y opcionales, recursos, salas, respuestas y comentarios. Diferenciar guardar borrador, enviar, actualizar solo a afectados y cancelar. Usar transporte del proveedor o iTIP/iMIP con deduplicación por UID, secuencia y aparición.
- [x] Unificar invitaciones, respuestas, cambios, propuestas de nueva hora y cancelaciones en una bandeja. Aceptar, rechazar o marcar provisionalmente desde agenda y aviso. Procesar mensajes antiguos sin revertir cambios nuevos.
- [x] Visualizar libre/ocupado por persona, huso y sala. Buscar huecos comunes según duración, jornada, descansos y viajes. Distinguir disponibilidad desconocida de libre.
- [x] Compartir, publicar, suscribir y delegar calendarios con niveles de acceso, revocación y prueba desde la cuenta receptora. Respetar eventos privados y permisos heredados.
- [x] Crear bloqueos manuales y reglas de reflejo automático entre calendarios. Elegir destino, filtros, márgenes y campos visibles. Usar «Ocupado» por defecto, sin asistentes, enlaces ni notas. Vincular origen y copia, evitar ciclos y limpiar copias al cancelar.

**Salida** — Organizar una serie con sala, cambiar solo una fecha y cancelar otra. Verificar respuestas, disponibilidad y copias privadas desde ambas cuentas sin reenviar invitaciones.

## 10 · Contexto, desplazamientos y videollamadas

- [x] Detectar enlaces y códigos de acceso en ubicación, notas y campos de conferencia. Ofrecer unirse, copiar enlace o llamar desde vista, menú y aviso. Probar Zoom, Meet, Teams, Webex y enlaces personalizados.
- [x] Conectar cuentas de videollamadas independientes del calendario. Crear, modificar y cancelar reuniones en Zoom, Teams, Webex y Meet según permisos. Configurar cuenta predeterminada, enlace fijo y opciones por plantilla. Recuperar fallos parciales sin crear dos salas. Contratos simulados con los cuatro proveedores. Falta validar con cuentas reales.
- [x] Añadir autocompletado de lugares, favoritos, mapa, corrección de coordenadas, apertura de ruta y selección de origen desde cita anterior, ubicación actual o dirección fija.
- [x] Calcular viaje andando, en coche o transporte público cuando esté disponible. Permitir duración manual, mostrar el bloque en agenda y avisar cuándo salir con margen y actualización de tráfico.
- [x] Ofrecer previsión por día y lugar, temperatura, precipitación, salida y puesta del sol y fases lunares. Mostrar antigüedad de caché y permitir desactivar consultas externas.
- [x] Añadir festivos por región, deportes y otros calendarios de interés, cumpleaños y aniversarios de Contactos, edades opcionales y avisos. Resolver coincidencias entre fuentes.

**Salida** — Cambiar de lugar una reunión híbrida y comprobar ruta, hora de salida, disponibilidad y enlace. Repetir sin ubicación ni conexión con duración manual.

## 11 · Migración, impresión y mantenimiento de datos

- [x] Guiar la migración desde Apple Calendar, BusyCal y Fantastical. Reconectar cuentas existentes antes de importar archivos locales. Mostrar recuentos, duplicados, destinos y propiedades sin equivalencia. Documentar cómo reconstruir filtros y plantillas sin formato portable.
- [x] Importar, exportar y fusionar calendarios y listas con simulación, informe por elemento y reversión. Exportar ICS por rango o colección, tablas CSV y archivo propio versionado con adjuntos y preferencias.
- [x] Imprimir día, semana, mes, año, agenda, tareas y selección con vista previa, rango, orientación, escala, saltos de página, ocultación de detalles y salida PDF.
- [x] Programar copias rotativas, restauración selectiva y recuperación completa. Separar restaurar localmente de propagar cambios remotos. Archivar eventos antiguos y tareas completadas sin cortar series activas.
- [x] Separar restablecer ajustes, reconstruir índices, retirar cuenta y borrar datos locales. Indicar consecuencias, ofrecer copia y verificar operaciones pendientes antes de continuar.

**Salida beta** — Migrar un conjunto con archivos y cuentas superpuestas. Restaurarlo en otro perfil y comparar recuentos, zonas, adjuntos y excepciones. Ninguna restauración envía invitaciones automáticamente.

## 12 · Integración nativa del Mac

- [x] Crear widgets de fecha, mes, agenda, próxima reunión y tareas con selección de conjunto y acciones rápidas. Compartir una instantánea mínima mediante App Group y ocultar información sensible.
- [x] Añadir extensión de compartir desde Mail, Safari y Finder, servicios de texto seleccionado, arrastre de mensajes, enlaces persistentes, integración con Notas rápidas y apertura de ICS y webcal.
- [x] Implementar App Intents para Siri, Atajos, Spotlight y filtros de concentración. Permitir consultar agenda, ir a fecha, crear, buscar, completar y cambiar de conjunto. Respetar exclusiones de indexación.
- [x] Publicar catálogo de atajos de teclado, comandos de menú, esquema de URL validado, diccionario AppleScript y extensión de Raycast. Reutilizar los mismos comandos de dominio y confirmar cambios externos sensibles.
- [x] Probar pantalla completa, Split View, varias pantallas, restauración de ventanas, modo sin Dock y cambio de espacio con la miniagenda abierta.

**Salida** — Desde otra app convertir un correo en tarea, abrirla desde el widget y completarla con Atajos. Probar intento de acceso tras desconectar la cuenta.

## 13 · Servicios web opcionales de coordinación

- [x] Diseñar API, almacenamiento relacional, trabajadores de sincronización, cola de correo y web accesible. Separar cuentas y organizaciones, permisos, sesiones, recuperación por clave, exportación y borrado. Documentar qué datos salen del Mac.
- [ ] Elegir fuentes de disponibilidad con acceso remoto autorizado. Para calendarios exclusivamente locales mostrar última actualización y suspender reservas automáticas si los datos caducan. Probar con el Mac apagado. Verificados por HTTP el cierre del publicador, la caducidad en tiempo real y la reanudación. Tras terminar el trabajo de macOS, Linux restauró una copia de reservas, mostró la última actualización y rechazó una petición caducada. Se probó por separado la disponibilidad de Radicale y Xandikos. Faltan una cuenta real de Google y la prueba física.
- [x] Crear perfil y páginas públicas o privadas por plantilla con URL revocable, descripción, marca, duración, zona del visitante, ubicación o vídeo, preguntas, cupo, anfitriones, calendario destino y calendarios que bloquean.
- [x] Calcular huecos por franjas semanales, excepciones, vacaciones, antelación mínima, horizonte, intervalos, márgenes y máximo diario. Exponer únicamente horas disponibles.
- [x] Reservar provisionalmente en una transacción, volver a comprobar ocupación y confirmar con clave idempotente. Ante conflicto externo liberar el hueco y ofrecer alternativas. Reconciliar fallos entre calendario, sala y correo.
- [x] Admitir aprobación automática o manual desde bandeja, panel web y enlace de correo. Incluir aceptar, rechazar, caducar, cancelar y reprogramar, mensajes personalizados, recordatorios y dirección de respuesta.
- [x] Implementar sondeos de fechas con varias opciones, bloqueos tentativos, enlace individual, votos, plazo y selección manual o automática. Confirmar una opción y liberar las demás.
- [x] Implementar RSVP por enlace para eventos ya fechados con respuestas modificables, acompañantes, límite de plazas, visibilidad de invitados y exportación de asistencia.
- [x] Añadir gestión de equipos, plantillas compartidas, permisos administrativos y límites de uso. Probar aislamiento entre organizaciones y revocación de enlaces.

**Salida** — Dos visitantes intentan reservar la última plaza a la vez. Solo uno recibe confirmación. Repetir con cambio horario, aprobación tardía, proveedor caído y reintento del mismo correo.

## 14 · Automatización y asistentes

- [x] Recibir correos reenviados a una dirección privada revocable. Extraer eventos y tareas, reconocer ICS y adjuntos, deduplicar mensajes y ofrecer revisión de borradores. Definir retención y borrado de originales.
- [x] Publicar webhooks firmados para altas, cambios, cancelaciones y reservas. Añadir entregas con reintento, historial, identificador estable y conector de Zapier con pruebas de duplicados.
- [x] Implementar servidor MCP local y, si se habilita 13, conector remoto autorizado para asistentes. Exponer búsqueda, huecos, lectura y borradores. Seleccionar calendarios permitidos, separar lectura y escritura y confirmar envíos y borrados.
- [x] Tratar contenido de correos, invitaciones y notas como datos. Probar que texto recibido no ejecuta acciones. Mostrar historial de accesos y permitir revocar cada integración.

**Salida** — Procesar dos veces el mismo mensaje y obtener un borrador. Verificar que un cliente de solo lectura no modifica datos ni ve calendarios excluidos.

## 15 · Validación, lanzamiento y operación

- [x] Automatizar pruebas unitarias del dominio, contratos por proveedor con respuestas anonimizadas, migraciones desde cada versión, pruebas de interfaz y recorridos completos. Separar simulación, compilación y ejecución real en el informe.
- [ ] Probar versión mínima y última estable de macOS en cada arquitectura anunciada. Incluir suspensión, cambio de zona, disco lleno, red intermitente, reloj desajustado, revocación de permisos y actualización con cola pendiente.
- [x] Medir con Instruments en un Mac de referencia documentado. Objetivos iniciales para 100 000 elementos y 20 calendarios: apertura local en menos de 2 s y búsqueda y cambio de semana por debajo de 200 ms en percentil 95 con caché caliente. Registrar memoria, consumo en reposo y regresiones. [Mediciones y límites](docs/rendimiento.md).
- [x] Revisar VoiceOver, teclado completo, contraste, tamaño de texto, reducción de movimiento, diferenciación sin color, español e inglés, formatos de 12 y 24 horas y semanas con distintos días de inicio.
- [x] Revisar permisos mínimos, aislamiento de cuentas, copias, eliminación de datos y registros sin contenido personal. Preparar política de privacidad, licencias y atribuciones de terceros. Activar métricas opcionales solo con consentimiento.
- [x] Decidir distribución directa, Mac App Store o ambas. Validar firma, sandbox, permisos de extensiones, notarización para distribución directa y actualización firmada. Si hay planes de pago, probar caducidad, restauración de compras y acceso a exportación.
- [ ] Preparar guía de inicio, tutorial de migración, tabla pública de capacidades, ayuda sin conexión, diagnóstico exportable revisable y canal de soporte. Ejecutar beta con usuarios de ambos productos.
- [ ] Ensayar instalación limpia, actualización desde beta y recuperación tras migración fallida. Publicar por etapas, vigilar cierres, retrasos de sincronización y errores de reservas. Definir responsable y procedimiento de retirada de una versión.
- [x] Revisar mensualmente cambios de proveedores y diferencias de paridad. Convertir incidencias reales en pruebas de regresión y ensayar periódicamente la restauración de copias locales y del servicio.

**Criterio de publicación** — Registrar versión, equipo, resultados y limitaciones conocidas. Bloquear la entrega afectada ante pérdida de datos, exposición de información privada, invitaciones involuntarias o duplicados reproducibles. Anunciar únicamente funciones verificadas en la plataforma y cuenta correspondientes.
