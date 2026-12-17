# Inicio de sesión en ownCalendar para macOS

El responsable de distribución registra los clientes una vez. Los usuarios eligen su cuenta en el navegador. La app usa PKCE y un puerto local temporal. Google solicita access_type=offline y consentimiento. Microsoft solicita offline_access. El Llavero guarda el permiso de renovación por cuenta hasta desconectarla. Si el proveedor revoca el permiso, vuelve a iniciar sesión. Ambos conectores son de lectura.

## Google

1. En [Google Cloud](https://console.cloud.google.com/) selecciona el proyecto de ownCalendar o crea uno. Habilita [Calendar API](https://console.cloud.google.com/apis/library/calendar-json.googleapis.com) y [Tasks API](https://console.cloud.google.com/apis/library/tasks.googleapis.com) en el mismo proyecto.
2. En [Google Auth Platform](https://console.cloud.google.com/auth/overview) inicia la configuración. Indica ownCalendar, correo de asistencia, público externo y correo de contacto. En Público añade las cuentas de prueba mientras esté en pruebas.
3. En Acceso a datos añade `https://www.googleapis.com/auth/calendar.readonly` y `https://www.googleapis.com/auth/tasks.readonly`. La app solo solicita el segundo si eliges tareas.
4. En [Clientes](https://console.cloud.google.com/auth/clients) crea una aplicación de escritorio llamada ownCalendar macOS. Guarda el ID y el secreto de escritorio. No hace falta registrar un puerto fijo.
5. Antes de abrirlo al público, completa la información de marca, dominio, página principal y política de privacidad. Publica en producción y tramita la verificación de los permisos sensibles que solicite Google, con justificación y demostración del flujo.

Consulta [OAuth de escritorio](https://developers.google.com/identity/protocols/oauth2/native-app) y [consentimiento](https://developers.google.com/workspace/guides/configure-oauth-consent).

## Microsoft

1. En [Microsoft Entra](https://entra.microsoft.com/) elige el directorio, Registros de aplicaciones y Nuevo registro. Nombre ownCalendar. Admite cuentas de cualquier directorio organizativo y cuentas personales Microsoft.
2. En Autenticación añade la plataforma Aplicaciones móviles y de escritorio con la URI exacta `http://localhost`. Guarda los cambios. La app usa el navegador del sistema y el punto de conexión common.
3. En Permisos de API elige Microsoft Graph y permisos delegados. Configura User.Read y Calendars.Read. Para calendarios compartidos añade Calendars.Read.Shared, para To Do Tasks.Read y para salas Place.Read.All. Las políticas del directorio pueden exigir aprobación administrativa. Prueba las salas con una cuenta de organización.
4. En Información general copia el ID de aplicación (cliente). No crees un secreto de Microsoft.

Consulta [configuración de escritorio](https://learn.microsoft.com/en-us/entra/identity-platform/scenario-desktop-app-configuration).

## Compilación y prueba

1. En GitHub abre Settings → Secrets and variables → Actions. Crea dos variables de repositorio, `OWNCAL_GOOGLE_ID` y `OWNCAL_MICROSOFT_ID`, con los ID de cliente. Crea un secreto de repositorio `OWNCAL_GOOGLE_DESKTOP_SECRET` con el valor de escritorio de Google.
2. Este último valor se puede extraer de la app distribuida. Usa exclusivamente un cliente de escritorio dedicado. Nunca uses un secreto web, una clave privada ni tokens de usuario. Mantén el JSON fuera del repositorio.
3. Para compilar localmente exporta esas tres variables en la terminal y ejecuta `OWNCAL_REQUIRE_OAUTH=1 scripts/xcode.sh`. El resultado queda en `.build/Xcode/Build/Products/Release/OwnCalendar.app`. Abrir directamente el proyecto con el plist base deja ambos proveedores sin configurar. En GitHub, el flujo macOS preview exige ambos clientes al publicar una versión.
4. Comprueba en Calendarios el inicio de sesión de cada proveedor, primero sin tareas y después con ellas. Verifica una cita conocida, actualización, cancelación y desconexión. Prueba por separado un buzón compartido y salas con permisos. Comprueba también que una cuenta externa autorizada puede iniciar sesión antes de distribuir.
