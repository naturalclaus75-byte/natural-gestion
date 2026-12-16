# Arquitectura inicial

## Objetivo
Construir una plataforma SaaS multiempresa con web y Android complementarios. Android debe permitir trabajar offline y sincronizar operaciones de manera segura.

Esta es una arquitectura objetivo inicial, no una descripción de componentes ya implementados. Las decisiones finales se tomarán después de auditar el proyecto fuente de Natural Claus y validar requisitos operativos.

## Componentes

### Aplicación web
- React + TypeScript como dirección inicial.
- Interfaz adaptable a escritorio y móvil.
- Acceso a servicios mediante API autenticada.
- No debe conectarse directamente a la base de datos con credenciales privilegiadas.

### Aplicación Android
- Kotlin.
- Base local SQLite o alternativa compatible con la estrategia Android elegida.
- Repositorios que separen persistencia local y acceso remoto.
- Cola local de operaciones pendientes (outbox).
- Sincronización reintentable, observable e idempotente.

### Backend y datos
- PostgreSQL como base relacional central.
- Autenticación centralizada.
- API para operaciones de negocio.
- Autorización en servidor y políticas de aislamiento multiempresa.
- Almacenamiento de archivos privado y segmentado por comercio.

## Multiempresa y seguridad
Toda entidad comercial perteneciente a un comercio deberá quedar asociada a un identificador de comercio (business_id) o a una relación equivalente justificada.

Reglas obligatorias:
1. El servidor determina qué comercios puede operar el usuario a partir de sus membresías verificadas.
2. Nunca confiar en un business_id enviado por el cliente sin validar la membresía y el permiso.
3. Aplicar aislamiento en cada lectura y escritura, incluyendo informes, archivos y procesos en segundo plano.
4. Probar explícitamente que un usuario de un comercio no puede leer ni modificar datos de otro.
5. Registrar acciones sensibles y cambios administrativos.

## Usuarios y permisos
Modelo inicial de roles, sujeto a validación:
- Propietario: administración integral del comercio, usuarios y suscripción.
- Administrador: gestión operativa y configuración autorizada.
- Vendedor: ventas, pedidos y clientes.
- Encargado de stock: productos, compras y movimientos de inventario.
- Consulta: lectura e informes.

Los permisos deberán poder asignarse por comercio. Un mismo usuario podrá pertenecer a más de un comercio y tener permisos diferentes en cada uno.

## Sincronización Android
La sincronización se basará en operaciones, no en reemplazar saldos absolutos.

Cada operación pendiente deberá incluir, como mínimo:
- Identificador único generado en el dispositivo.
- Comercio y usuario de contexto, validados nuevamente en servidor.
- Tipo de operación y entidad afectada.
- Datos necesarios para procesarla.
- Fecha local de creación y versión/esquema del evento.
- Estado, intentos y último error técnico.

Controles:
- Idempotencia: repetir una solicitud no debe duplicar ventas, pagos ni movimientos.
- Orden: preservar dependencias entre operaciones relacionadas.
- Reintentos: temporizados y seguros.
- Conflictos: reglas explícitas por entidad; no resolver silenciosamente.
- Trazabilidad: conservar identificadores de operación y respuesta del servidor.

Ventas, compras, pagos, ajustes y movimientos de stock deben registrarse como eventos/movimientos auditables. Los saldos y existencias se derivan de esos movimientos o se actualizan mediante transacciones consistentes.

## Copias de seguridad y recuperación
Antes de operar con datos reales se definirán:
- Frecuencia y retención de copias.
- Cifrado y control de acceso.
- Procedimiento probado de restauración.
- Objetivos de recuperación (RPO/RTO).
- Auditoría de restauraciones.

## Migración desde Natural Claus
No se copiará código ni se conectará NaturalGestion a la base productiva de Natural Claus sin una decisión explícita y un plan revisado.

Primero se auditará el ZIP fuente vigente y se documentarán:
- Tablas, columnas, claves y relaciones SQLite.
- Migraciones de base de datos.
- Reglas de negocio y cálculos.
- Flujos de compras, ventas, precios, stock, clientes e informes.
- Club de beneficios.
- Backup y restauración.

Después se diseñará una correspondencia SQLite a PostgreSQL, con importación de prueba, conteos, conciliación de totales y plan de reversión.

## Decisiones pendientes
- Proveedor definitivo de backend y autenticación.
- Estrategia exacta de API.
- Motor y librerías de persistencia Android.
- Manejo de imágenes y documentos.
- Política de conflictos por entidad.
- Planes, facturación y medios de pago.
- Requisitos legales, fiscales y de privacidad según jurisdicción.

## Suscripciones y aplicación del estado del servicio

La plataforma deberá contar con un servicio central de suscripciones por comercio. El estado de la suscripción será una condición de autorización adicional a la identidad, membresía, rol y permisos del usuario.

Comportamiento funcional confirmado:

- Suscripción mensual con fecha de vencimiento por comercio.
- Período de gracia de 7 días desde el vencimiento impago, con avisos al administrador y operación normal durante ese período.
- Al finalizar la gracia sin pago regularizado, suspensión del comercio: se deniegan nuevas escrituras y operaciones comerciales, pero se mantiene consulta de solo lectura y exportación de sus propios datos.
- La regularización reactiva el comercio sin eliminar ni alterar su información histórica.
- El estado de un tenant no debe afectar la disponibilidad ni los datos de otros tenants.

La validación del estado deberá realizarse en servidor y aplicarse de forma uniforme a API y aplicaciones cliente. La interfaz podrá reflejar el estado, pero no será el mecanismo de seguridad. La suspensión también deberá contemplar Android offline: las operaciones pendientes no podrán descartarse ni aceptarse automáticamente sin una política de conciliación definida; esa política se especificará antes de habilitar el control en producción.

La pasarela/proveedor de pagos, reintentos de cobro, catálogo de planes, límites, cancelación y cierre definitivo de cuentas quedan pendientes de definición. Este apartado describe arquitectura objetivo y reglas acordadas, no componentes implementados.

