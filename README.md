# NaturalGestion

Plataforma de gestión comercial para dietéticas y comercios de productos naturales.

## Objetivo

Desarrollar un sistema SaaS independiente de Natural Claus, con aplicación web y aplicación Android complementarias. Android deberá poder operar sin conexión y sincronizar los cambios cuando vuelva a tener conectividad.

Natural Claus continuará siendo un producto independiente, estable y en funcionamiento. Este repositorio no modifica ni comparte su código de producción, configuración, secretos ni procesos de compilación.

## Principios del proyecto

- **Independencia:** desarrollo, repositorio, configuración y despliegues propios.
- **Multiempresa:** cada comercio tendrá sus propios datos y configuración.
- **Multiusuario:** varios usuarios por comercio, con roles y permisos.
- **Offline-first en Android:** operaciones locales y sincronización confiable.
- **Seguridad:** aislamiento de datos entre comercios y control de acceso en el servidor.
- **Trazabilidad:** operaciones comerciales registradas como movimientos auditables.
- **Migración gradual:** tomar Natural Claus como referencia funcional; no migrar datos ni reemplazar la aplicación actual hasta completar pruebas y validaciones.

## Alcance funcional previsto

- Productos, categorías, unidades, costos y listas de precios.
- Compras, proveedores y movimientos de stock.
- Ventas, pedidos, clientes, cobros y cuentas corrientes.
- Informes e historial de precios.
- Club de beneficios, socios, puntos y movimientos.
- Usuarios, roles, permisos y sucursales.
- Personalización de marca por comercio.
- Suscripciones y administración SaaS.

El alcance se implementará por etapas. La lista anterior expresa objetivos, no funcionalidades ya terminadas.

## Arquitectura objetivo

La arquitectura se definirá y documentará antes de implementar módulos de negocio. La dirección inicial contempla:

- Web: TypeScript y React.
- Android: Kotlin, con persistencia local y cola de sincronización.
- Backend: PostgreSQL administrado, autenticación y API segura.
- Archivos: almacenamiento privado con permisos por comercio.

La selección definitiva de servicios, librerías y versiones se registrará en las decisiones técnicas del proyecto.

## Estado

**Etapa inicial: definición y diseño.** Todavía no hay módulos funcionales implementados.

Consultar [el roadmap](docs/ROADMAP.md), [la arquitectura inicial](docs/ARQUITECTURA.md) y [las reglas de trabajo](docs/REGLAS_DE_DESARROLLO.md).
