# Roadmap de NaturalGestion

Este roadmap es incremental. Cada etapa debe quedar documentada y probada antes de avanzar. No se migrarán datos reales ni se intervendrá Natural Claus durante el desarrollo.

## Etapa 0 — Base del proyecto
- [x] Crear repositorio privado e independiente.
- [x] Definir principios, alcance y separación respecto de Natural Claus.
- [x] Recibir ZIP fuente de referencia y realizar auditoría estática inicial.
- [x] Incorporar matriz estructural de datos, relaciones y migraciones SQLite.
- [ ] Documentar reglas comerciales y criterios de aceptación por módulo.
- [ ] Definir entornos de desarrollo, pruebas y producción.
- [ ] Establecer estrategia de ramas, revisiones y CI.

## Etapa 1 — Relevamiento funcional
- [x] Obtener el ZIP fuente vigente de Natural Claus (0.20.7, versionCode 38).
- [x] Crear matriz estructural de las 14 tablas y migraciones SQLite (esquema 14).
- [x] Identificar módulos, tablas principales y operaciones transaccionales.
- [x] Documentar columnas, tipos, nullabilidad, defaults, claves y relaciones lógicas SQLite.
- [ ] Completar el relevamiento de índices de consultas y reglas de integridad.
- [x] Documentar en detalle productos, precios, compras, costos y gastos.
- [x] Documentar en detalle stock, ventas, cobros, anulaciones y combos.
- [ ] Relevar importaciones, informes, catálogo y copias de seguridad.
- [x] Documentar reglas observadas del Club de Beneficios y sus discrepancias.
- [ ] Separar reglas reutilizables de detalles propios de Android.
- [x] Identificar riesgos de integridad y diferencias que NaturalGestion debe mejorar respecto de la app fuente.
- [ ] Definir criterios de equivalencia funcional y pruebas de regresión.

- [ ] Relevar y documentar importaciones, informes, catálogo y copias de seguridad.\n\n## Etapa 2 — Diseño SaaS
- [x] Elaborar propuesta inicial de modelo de datos multiempresa, multiusuario y multisucursal.
- [ ] Revisar y aprobar el modelo de datos con el usuario.
- [ ] Definir roles, permisos y pertenencia de usuarios a comercios.
- [ ] Diseñar aislamiento de datos y políticas de autorización.
- [ ] Definir autenticación, recuperación de cuenta y administración de sesiones.
- [x] Definir estructura inicial de sucursales y alcance de los datos por sucursal.
- [x] Documentar propuesta inicial de precios, costos, transferencias, cajas, permisos y trabajo offline.
- [ ] Validar las reglas operativas con el usuario.
- [ ] Definir suscripciones, planes y límites.
- [ ] Diseñar personalización de marca por comercio.

## Etapa 3 — Plataforma backend
- [ ] Crear esquema PostgreSQL y migraciones versionadas.
- [ ] Implementar autenticación y autorización.
- [ ] Implementar API y validaciones del lado servidor.
- [ ] Incorporar auditoría y pruebas de aislamiento entre comercios.
- [ ] Configurar almacenamiento privado de archivos.

## Etapa 4 — Aplicación web
- [ ] Acceso y selección de comercio.
- [ ] Usuarios, roles y configuración.
- [ ] Productos, categorías y precios.
- [ ] Compras y stock.
- [ ] Ventas, pedidos, clientes y cobros.
- [ ] Informes y Club de beneficios.

## Etapa 5 — Aplicación Android offline-first
- [ ] Persistencia local.
- [ ] Cola transaccional de operaciones pendientes.
- [ ] Sincronización idempotente y reintentos.
- [ ] Resolución explícita de conflictos.
- [ ] Indicadores de estado de sincronización.
- [ ] Pruebas con conectividad intermitente y uso prolongado sin conexión.

## Etapa 6 — Piloto controlado
- [ ] Preparar comercio de prueba.
- [ ] Importar datos de prueba y verificar totales.
- [ ] Probar roles, permisos, aislamiento y copias de seguridad.
- [ ] Validar ventas y stock offline/online.
- [ ] Ejecutar pruebas de aceptación con Natural Clau's como primer candidato, sin reemplazar su sistema actual.
- [ ] Definir plan de salida y reversión antes de cualquier migración real.

## Criterio para pasar de etapa
No se considera terminada una etapa por tener pantallas visibles. Deben existir pruebas, documentación, revisión de seguridad y aceptación de los flujos afectados.
