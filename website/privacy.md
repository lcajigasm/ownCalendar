# Política de privacidad de ownCalendar

Luis Cajigas · 17 de diciembre de 2026 · [dev@cajigas.es](mailto:dev@cajigas.es)

En el Mac puedes usar la agenda local sin registrarte. Las citas, tareas, notas, borradores y revisiones se guardan en el Mac. Los widgets y la extensión de compartir utilizan un contenedor compartido. La app no incluye publicidad, seguimiento entre aplicaciones, analítica ni envío automático de informes de fallos. El desarrollador no recibe una copia de tu agenda por usar la aplicación.

## Google Calendar y Google Tasks en el Mac

Cuando eliges **Iniciar sesión con Google**, ownCalendar solicita acceso de solo lectura a Google Calendar para identificar el calendario principal, mostrar los calendarios disponibles y actualizar los que selecciones. La app consulta identificadores, nombres, colores y permisos de los calendarios. Para mostrar las citas lee títulos, horarios, zonas horarias, notas, ubicaciones, invitados, disponibilidad y enlaces de eventos y reuniones. Si activas Google Tasks, consulta también tus listas, tareas pendientes, notas, fechas y relaciones entre tareas y subtareas. Puedes usar Calendar sin activar Tasks.

El conector se comunica directamente con Google mediante HTTPS. El token de acceso y la copia de lectura se mantienen en memoria hasta que desconectes la cuenta o cierres la app. Para recuperar las cuentas de Google y Microsoft al abrir la app, el Llavero de este Mac guarda los tokens de renovación, los identificadores de cuenta y buzón, los calendarios seleccionados, su visibilidad y las opciones de lectura. La app solo envía cada token a su proveedor para renovar el acceso. Si el proveedor retira el permiso, debes volver a autorizarlo. El conector no envía estos datos al desarrollador ni los utiliza para publicidad o entrenamiento de modelos. Si copias o compartes información por tu cuenta, las copias pueden permanecer en el destino que elijas.

Pulsa **Desconectar** para retirar la cuenta de la vista y eliminar sus datos del Llavero. Esto no borra los originales de Google. Para revocar el acceso abre las [conexiones de tu cuenta de Google](https://myaccount.google.com/connections), selecciona ownCalendar y elimina la conexión.

El uso y la transferencia de información recibida de las API de Google se rigen por la [Política de Datos del Usuario de los Servicios de las API de Google](https://developers.google.com/terms/api-services-user-data-policy), incluidos los requisitos de uso limitado.

## iPhone y iPad

Puedes usar la agenda local sin conectar cuentas. Las citas de «En este dispositivo» se guardan en un archivo protegido en el contenedor de la app. Elimina las citas desde su editor. Las copias del dispositivo pueden conservar datos. Al activar Calendarios se guarda tu preferencia de conexión y se leen las citas del sistema. Al crear, modificar o eliminar una cita en Calendario, el sistema transmite el cambio al proveedor elegido y puede hacerlo visible a otros miembros del calendario. Desconectar retira la vista de esas cuentas sin borrar sus eventos. Puedes retirar el permiso en Ajustes.

Al utilizar **Copiar a Calendario** desde el Mac, iPhone o iPad se prepara una copia de la aparición elegida con título, fechas, lugar y notas. Solo se envía al calendario seleccionado cuando guardas. La cita local y la copia pueden editarse de forma independiente.

## Apple TV

La agenda familiar consulta el enlace ICS que introduzcas con una conexión HTTPS directa. El servidor elegido recibe el enlace y la dirección IP del dispositivo. Guardamos el enlace en el Llavero del Apple TV y procesamos las citas en memoria. Se consulta al conectar, al volver a la app y cada 15 minutos en primer plano. El modo de ejemplo utiliza datos ficticios. El desarrollador no recibe la agenda ni el enlace.

Cualquiera que use el televisor puede ver los horarios y activar los títulos. Las citas marcadas como privadas muestran «Ocupado». Usa un calendario dedicado. Desconectar elimina el enlace del Llavero y retira los eventos de la pantalla. Revoca el enlace en el proveedor si ya no quieres que se utilice.

## Permisos y comunicaciones en Mac

- Al conectar las cuentas de macOS se leen eventos y recordatorios. Se guarda la preferencia de conexión en este Mac. Al crear, modificar o eliminar una cita en Calendario, EventKit entrega el cambio a macOS para sincronizarlo con la cuenta elegida. El proveedor y quienes tengan acceso al calendario pueden ver los datos, incluidos títulos, fechas, notas y lugares. Desconectar retira esos datos de la vista y desactiva la reconexión sin deshacer cambios ya guardados. Contactos permite buscar asistentes y fechas. Los datos que añadas a citas locales pueden quedar guardados.
- Si activas funciones de ubicación, se utiliza tu posición para rutas o conjuntos de calendarios. Mapas de Apple recibe las búsquedas y los trayectos solicitados. Open-Meteo recibe coordenadas para la previsión.
- Si conectas servicios externos, los proveedores elegidos reciben las solicitudes, credenciales y datos necesarios para esas funciones. Por ejemplo, Google y Microsoft gestionan autorizaciones y consultas, y un proveedor de videollamadas puede recibir el título y horario. Algunas credenciales se conservan en el Llavero.
- Al compartir, sincronizar, publicar disponibilidad o habilitar asistentes, los destinatarios y servidores elegidos pueden obtener horarios, contenido de eventos o archivos. Revisa los permisos y las condiciones de cada proveedor. La búsqueda de servidores utiliza la red local.

Consulta el [detalle por función y destino](es/privacy.html), incluidas las copias, cachés e integraciones opcionales.

## Conservación y control en Mac

Puedes retirar permisos en Ajustes del Sistema → Privacidad y seguridad. Desconecta servicios y revoca las autorizaciones también en el proveedor. Borrar una cita o vaciar la agenda puede conservar revisiones y copias. Para retirar los datos locales por completo, revisa también los contenedores de la app y sus extensiones, el Llavero, las exportaciones y las copias de seguridad. Antes de eliminar archivos, solicita ayuda si tienes dudas. Los datos compartidos siguen sujetos a las políticas del destinatario.

Si escribes a soporte, se recibe tu dirección y el contenido que envíes para atender la consulta. Para solicitar acceso, corrección o eliminación de esa correspondencia, o ayuda para borrar datos, [contacta con soporte](support.html).
