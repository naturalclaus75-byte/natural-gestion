# Identidad, titularidad y recuperación de cuentas

**Estado:** propuesta funcional. No es DDL ni implementación.

## Identidad y membresía

Una identidad global puede pertenecer a varios comercios. Cada relación se representa mediante una membresía independiente, con estado, roles y alcance de sucursales propios. Recuperar la identidad no reactiva membresías suspendidas/revocadas ni restaura permisos retirados. La autenticación se delega a un proveedor seguro; no se almacenan contraseñas en texto plano.

## Titularidad

Cada comercio tendrá un único titular principal activo y podrá tener varios administradores. La titularidad se registra explícitamente con historial y no se infiere por quién creó la cuenta, paga la suscripción o tiene rol Administrador. El rol Propietario queda reservado al titular y no puede asignarse como un rol ordinario duplicable.

## Invitaciones

Las invitaciones identifican comercio, destinatario, roles y sucursales propuestos, invitante y vencimiento. Utilizan token aleatorio de un solo uso, almacenado como hash. No conceden acceso hasta que la persona destinataria autentique su identidad y acepte. El servidor vuelve a validar vigencia y autoridad del invitante; los reintentos son idempotentes.

## Recuperación de identidad y comercio

La recuperación normal se realiza con el proveedor de identidad. Si se pierde acceso al proveedor, se requiere verificación reforzada. La recuperación de identidad no transfiere titularidad.

Si el titular no está disponible o no puede recuperar su identidad, se abre un expediente excepcional con verificación reforzada de la persona solicitante, evidencia de autoridad sobre el comercio, revisión independiente, notificación y auditoría. Soporte no obtiene acceso comercial ni puede adjudicar titularidad informalmente.

## Transferencia voluntaria

Requiere autenticación reciente del titular actual y aceptación expresa del destinatario autenticado. Se ejecuta en una transacción que cierra la vigencia anterior y abre la nueva, sin dos titulares activos ni intervalo sin titular. El anterior conserva únicamente los roles que el nuevo titular le asigne.

## Protección y auditoría

No se podrá revocar la membresía del titular mientras conserve la titularidad ni dejar un comercio sin titular mediante una operación ordinaria. También se protegerá la revocación del último administrador operativo.

Se registran invitaciones, cambios de membresía/roles, recuperaciones, transferencias, sesiones y dispositivos con timestamp de servidor, actor, resultado y motivo. No se registran contraseñas, tokens ni secretos. Las acciones de titularidad, recuperación excepcional y administración de permisos requieren conexión y confirmación del servidor; Android offline no puede ejecutarlas.

## Entidades lógicas y pendientes

El modelo físico deberá contemplar titularidad con vigencia, invitaciones, transferencias, expedientes excepcionales, sesiones, dispositivos y contactos verificados. Antes del DDL se definirán proveedor de identidad/MFA, vencimientos, período de espera, evidencia admisible, roles de soporte, restricciones, RLS y pruebas de concurrencia.

Esta especificación no implica autenticación, sesiones, invitaciones ni transferencias implementadas.
