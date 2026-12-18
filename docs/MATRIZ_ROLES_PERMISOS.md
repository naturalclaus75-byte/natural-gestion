# Matriz inicial de roles y permisos — NaturalGestion

**Estado:** propuesta de diseño para revisión y formalización. No es una configuración implementada ni DDL.  
**Alcance:** permisos por comercio, con alcance de sucursal y validación obligatoria en servidor.

## 1. Principios obligatorios

1. La identidad autentica a una persona; la membresía determina su pertenencia a un comercio.
2. Los roles son plantillas de permisos. Un usuario puede tener uno o más roles dentro de una membresía.
3. Los permisos efectivos son la unión de los permisos de todos los roles vigentes asignados a la membresía, limitada por su alcance de sucursales; no existe denegación implícita entre roles.
4. Cada operación exige permiso para la acción concreta. Consultar, crear, editar, anular, aprobar, exportar y administrar son acciones distintas.
5. El alcance puede ser todas las sucursales o una selección explícita. No se amplía por el hecho de pertenecer al comercio.
6. Las operaciones sensibles se validan en el servidor, incluso si se iniciaron desde Android offline. Si al sincronizar el permiso ya no está vigente, no se aplican automáticamente.
7. No se conceden permisos por ocultar o mostrar controles de interfaz. La API y la base de datos deben aplicar controles equivalentes.
8. La asignación, revocación y modificación de roles, permisos y alcance se registra en auditoría.
9. Ningún rol operativo puede modificar o eliminar registros históricos inmutables ni eludir controles de aislamiento entre comercios.
10. La concesión de permisos especiales no altera límites, políticas ni reglas comerciales: autoriza únicamente la acción puntual prevista.

## 2. Roles plantilla

Los siguientes roles son perfiles iniciales. Cada comercio podrá asignarlos a sus membresías y limitar su alcance a sucursales. Los permisos especiales no se heredan implícitamente por ocupar un cargo o por tener acceso administrativo general.

| Rol | Finalidad | Alcance habitual |
|---|---|---|
| Propietario | Control integral del comercio y su configuración, usuarios y suscripción | Todas las sucursales |
| Administrador | Administración cotidiana del comercio y supervisión operativa | Todas o sucursales asignadas |
| Encargado | Coordinación y control operativo | Una o varias sucursales asignadas |
| Vendedor/cajero | Atención comercial, ventas y cobros | Sucursales asignadas |
| Operador de stock | Compras, recepción e inventario | Sucursales asignadas |
| Consulta | Lectura de información habilitada | Sucursales asignadas |

La tabla es una plantilla de partida, no una asignación automática a usuarios. Los permisos efectivos deberán quedar explícitos en el catálogo de roles y sus asignaciones. La única asignación de sistema es `titular_operativo`, reservada a la membresía que ejerce titularidad vigente; no es el rol Propietario ni puede asignarse manualmente.

## 3. Catálogo de permisos por dominio

Cada permiso tendrá un código estable, descripción, dominio, acción y, cuando corresponda, condición de autorización especial. El catálogo normativo de códigos es [CATALOGO_ATOMICO_PERMISOS.md](CATALOGO_ATOMICO_PERMISOS.md); las categorías siguientes describen su cobertura funcional y no crean alias adicionales.

| Dominio | Permisos diferenciados mínimos |
|---|---|
| Comercio y sucursales | consultar; crear/editar sucursales; activar/desactivar; administrar configuración general |
| Usuarios y membresías | consultar; invitar; activar/suspender/revocar membresías; asignar/revocar roles; modificar alcance |
| Roles y permisos | consultar; administrar plantillas y asignaciones; conceder permisos especiales |
| Productos y catálogo | consultar; crear; editar; activar/desactivar; administrar categorías, unidades y presentaciones |
| Precios y costos | consultar; modificar precios; consultar costos; modificar política de costos; autorizar cambios sensibles |
| Clientes y proveedores | consultar; crear; editar; desactivar; consultar datos de contacto |
| Ventas y pedidos | consultar; crear; editar según estado; confirmar; cancelar/anular; autorizar puntualmente excepción por límite; autorizar puntualmente venta con deuda vencida |
| Cobros y créditos | consultar; registrar cobros; aplicar cobros; administrar créditos/anticipos; aplicar créditos; revertir cobros/aplicaciones mediante procedimiento autorizado |
| Cuenta corriente | consultar detalle y saldos; consultar deuda consolidada; administrar límites/plazos/gracia; registrar promesas; modificar promesas; cancelar promesas; consultar/exportar estado de cuenta |
| Compras y recepciones | consultar; crear; editar según estado; confirmar; recibir; devolver; anular mediante reversión |
| Stock e inventario | consultar; contar; ajustar; aprobar ajustes; transferir; despachar; recibir transferencias |
| Caja y gastos | consultar; abrir/cerrar; registrar ingreso/retiro manual; arquear; revisar diferencias; aprobar ajustes; transferir efectivo/fondos; administrar cuentas/medios; administrar y pagar gastos; conciliar liquidaciones; solicitar/aprobar reapertura; exportar |
| Club de Beneficios | consultar socios/saldo/movimientos; administrar reglas y recompensas; alta/activación/baja lógica de socios; acreditar manualmente con permiso especial; canjear online; revertir canjes/puntos; consultar próximos vencimientos; exportar historial autorizado |
| Informes y exportaciones | consultar cada informe/código; consultar datos consolidados; exportar por informe y formato; descargar artefactos; acceder a columnas sensibles (costos/márgenes, datos personales, cuenta corriente, fondos, Club y auditoría) según permiso específico |
| Importaciones | preparar; validar; confirmar importación |
| Catálogo público | configurar; publicar/despublicar; consultar pedidos recibidos; aceptar/rechazar; preparar/entregar |
| Notificaciones | consultar; configurar preferencias/canales; aprobar envíos; administrar destinatarios |
| Grupos de notificación | consultar; crear/editar/desactivar grupos; agregar/quitar integrantes; consultar historial de asignaciones. No concede permisos ni amplía sucursales |
| Auditoría y seguridad | consultar auditoría; consultar accesos sensibles; exportar auditoría; consultar/revisar alertas; atender alertas críticas; administrar políticas/versiones/etapas; administrar destinatarios principales y de respaldo; consultar/resolver incidencias críticas de configuración; consultar alertas preventivas |
| Suscripción | consultar estado; administrar plan/pago; cancelar suscripción; exportar datos del comercio |
| Archivos y backups | consultar/descargar archivos autorizados; solicitar backup/restauración; autorizar restauración; ejecutar restauración |

Los permisos de lectura de información sensible (clientes, contactos, cuenta corriente, costos, movimientos financieros y auditoría) se controlan expresamente. El permiso de auditoría no concede acceso operativo a los datos subyacentes.

## 4. Permisos especiales y autorizaciones puntuales

Estos permisos deben ser independientes y explícitos, no derivados automáticamente de permisos generales:

- Autorizar una venta a crédito que alcance o supere el límite efectivo del cliente (permiso especial específico).
- Autorizar una venta a crédito cuando exista deuda vencida en cualquier sucursal del comercio (permiso especial específico, independiente del anterior).
- Administrar la política general de crédito y los overrides particulares de límite/plazo/gracia; no implica autorizar excepciones puntuales.
- Registrar, modificar y cancelar promesas de pago con permisos independientes; modificación y cancelación son permisos especiales separados.
- Aprobar ajustes de inventario que superen umbrales configurados.
- Registrar ingresos y retiros manuales con motivo; aprobar movimientos que superen umbrales configurados.
- Revisar diferencias de arqueo y aprobar ajustes compensatorios; el arqueo por sí solo nunca modifica saldos.
- Despachar y recibir transferencias físicas entre cajas; la recepción requiere permiso sobre la sucursal/caja destino.
- Administrar cuentas de fondos y transferir fondos; el alcance comercio requiere permiso consolidado.
- Acreditar puntos manualmente requiere permiso especial independiente, motivo obligatorio, sucursal de origen y auditoría; no habilita editar el saldo.
- Confirmar canjes requiere permiso de operación Club en la sucursal activa; los canjes son online-only en v1.
- Revertir un canje requiere permiso atómico específico, distinto de operar/canjear, motivo y referencia al canje, débito y consumos originales; no habilita alterar el ledger. La restauración solo se aplica al mismo lote original vigente. Reversión de beneficio físico exige recepción/aceptación; beneficios digitales emitidos/activados/consumidos no admiten reversión ordinaria. Los predicados y grants siguen pendientes.
- Administrar reglas del programa y recompensas es un permiso de comercio, separado de operar canjes en sucursal.
- Consultar historial consolidado de socios y movimientos requiere permiso Club consolidado; el acceso a saldo no concede automáticamente acceso al historial de otras sucursales.
 
### Códigos canónicos del Club

Los códigos definitivos están centralizados en `CATALOGO_ATOMICO_PERMISOS.md`: `club.read`, `club.read_consolidated`, `club.membership.manage`, `club.program.manage`, `club.rewards.manage`, `club.earn.manual`, `club.redeem`, `club.redeem.cancel`, `club.points.adjust`, `club.history.export` y `club.audit.read`. No se admiten alias como `club.adjust`. No conceden permisos entre sí ni sustituyen validaciones de tenant, sucursal, estado, saldo, entrega o suscripción.

- Confirmar depósitos/retiros entre caja y cuenta, y conciliar liquidaciones de operadores.
- Administrar medios de pago del comercio y habilitaciones por sucursal.
- Reabrir una sesión de caja cerrada mediante permiso especial independiente, motivo y auditoría.
- Autorizar cambios sensibles de costos o políticas.
- Registrar, modificar y cancelar promesas de pago, cada acción con permiso propio.
- Atender alertas críticas.
- Administrar políticas, versiones, etapas, intervalos y destinatarios de escalamiento requiere permisos independientes de consulta y atención.
- Consultar o resolver incidencias críticas por ausencia de destinatarios finales se limita al propietario y administradores autorizados.
- Consultar alertas preventivas no concede administración de la política ni atención de alertas críticas.
- Revisar una alerta no equivale a atenderla; notificación, lectura o entrega no reemplazan la acción explícita autorizada.
- Autorizar restauraciones selectivas de datos.
- Aprobar individualmente envíos de estados de cuenta y recordatorios por WhatsApp.

Una excepción comercial se autoriza para una operación concreta, queda vinculada a ella y se audita. No cambia la configuración general ni concede permiso permanente. Las acciones que requieren autorización online no podrán considerarse aprobadas por un dispositivo offline.

### Precisiones de permisos para informes

- El permiso de consulta se evalúa por código/familia de informe y no concede exportación.
- La exportación y la descarga son acciones diferenciadas; cada una requiere autorización específica vigente.
- El alcance consolidado exige permiso explícito y autorización sobre todas las sucursales incluidas.
- Las columnas de costos, márgenes, datos de contacto, cuenta corriente, fondos, Club y auditoría requieren permisos de lectura sensibles del dominio correspondiente; el permiso general de informes no los sustituye.
- El permiso de auditoría no concede acceso a los documentos comerciales subyacentes.

## 5. Separación entre consulta, exportación y administración

- Consultar una pantalla no implica poder exportar su contenido.
- Consultar una cuenta corriente no implica poder registrar cobros, créditos o promesas.
- Consultar auditoría no implica poder modificar políticas ni atender alertas.
- Consultar stock no implica poder ajustarlo o transferirlo.
- Consultar caja no implica poder abrirla, mover fondos o cerrarla.
- Administrar usuarios no implica poder concederse permisos a sí mismo ni elevar su propio rol.
- El acceso consolidado entre sucursales requiere alcance explícito sobre todas las sucursales involucradas.

## 6. Controles de administración de permisos

- Solo una autoridad habilitada podrá asignar o revocar roles y alcances.
- Un usuario no podrá aprobar su propia elevación de privilegios.
- Los cambios tendrán actor, fecha/hora de servidor, comercio, membresía afectada, valores anteriores/nuevos y motivo cuando corresponda.
- La revocación tendrá efecto en nuevas solicitudes inmediatamente después de confirmarse en servidor. Las operaciones offline pendientes se revalidarán al sincronizar.
- No se eliminarán asignaciones históricas de auditoría; se conservarán sus períodos de vigencia.
- El backend resolverá permisos efectivos en cada operación sensible. Se podrá usar caché solo si tiene invalidación segura ante cambios y revocaciones.
- RLS impedirá acceso entre comercios, pero no sustituirá la evaluación de permisos de negocio ni el alcance de sucursal.

## 7. Matriz de referencia para roles iniciales

La siguiente orientación define el perfil funcional esperado, sujeto a completar el catálogo técnico de permisos. “Según permiso” significa que no se concede por el rol de forma implícita.

| Función | Propietario | Administrador | Encargado | Vendedor/cajero | Operador stock | Consulta |
|---|---|---|---|---|---|---|
| Configuración general y suscripción | Sí | Según permiso | No | No | No | No |
| Usuarios, roles y permisos | Sí | Según permiso | No | No | No | No |
| Ventas y pedidos | Sí | Sí | Sí | Sí | Según permiso | Lectura |
| Cobros y cuenta corriente | Sí | Sí | Según permiso | Según permiso | No | Lectura autorizada |
| Compras y recepciones | Sí | Sí | Según permiso | No | Sí | Lectura |
| Ajustes y transferencias de stock | Sí | Según permiso | Según permiso | No | Según permiso | Lectura |
| Caja, arqueos y cierres | Sí | Según permiso | Según permiso | Según permiso | No | Lectura |
| Club de Beneficios | Sí | Según permiso | Según permiso | Según permiso | No | Lectura autorizada |
| Informes y exportaciones | Sí | Según permiso | Según permiso | Según permiso | Según permiso | Según permiso |
| Auditoría y seguridad | Sí, sin alterar registros | Según permiso | Según permiso | No | No | Según permiso |
| Restauración de datos | Solicitud/aprobación según procedimiento | Según permiso | No | No | No | No |

Esta tabla no reemplaza permisos atómicos ni permite inferir autorizaciones especiales. Las asignaciones efectivas se almacenan y evalúan a nivel de membresía.

## 8. Decisiones de gobierno cerradas y pendientes técnicos antes del DDL

Quedan cerradas documentalmente las decisiones 1, 2, 4, 5 y 7: en v1 no hay permisos directos permanentes a membresías; se admiten roles personalizados; el catálogo canónico está en `CATALOGO_ATOMICO_PERMISOS.md`; los permisos de varios roles se combinan por unión; y la delegación de permisos especiales se restringe según autoridad y marca de delegabilidad. El gobierno de titularidad y recuperación se desarrolla en `REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md`.

Continúan pendientes antes del DDL:
1. Completar el mapeo de códigos a filas de `permissions`, incluyendo `is_special`, `is_delegable`, ámbito y segregación requerida.
2. Implementar el servicio transaccional de asignación/delegación/revocación y sus controles de autoridad.
3. Implementar y validar la asignación inicial de permisos de las plantillas Administrador, Encargado, Vendedor/cajero, Operador de stock y Consulta según `MATRIZ_PERMISOS_INICIALES_PLANTILLAS.md`; no se infiere por el nombre del rol.
4. Especificar políticas/grants SQL y pruebas RLS/anti-escalamiento por tenant y sucursal.
5. Ejecutar pruebas de roles múltiples, revocación, delegación, autoelevación, concurrencia y rollback.

No se generará DDL definitivo hasta cerrar los pendientes técnicos y verificar consistencia con todos los módulos.


## 9. Gobierno del rol Propietario

Cada comercio tendrá un único titular principal activo, aunque puede contar con varios administradores. La titularidad se registra mediante una relación explícita e histórica; no se infiere del rol Administrador ni se concede como una asignación ordinaria. El rol Propietario queda reservado al titular y no puede duplicarse manualmente en otras membresías.

La titularidad no se transfiere editando roles. La transferencia voluntaria requiere autenticación reciente del titular actual y aceptación autenticada del destinatario. El cambio se ejecuta transaccionalmente, sin dos titulares activos ni intervalo sin titular. El anterior conserva solo los roles que el nuevo titular le asigne.

No se podrá revocar la membresía titular mientras mantenga titularidad ni dejar al comercio sin titular mediante una operación ordinaria. La recuperación excepcional exige verificación reforzada, revisión independiente, notificación y auditoría. El detalle está en `docs/IDENTIDAD_TITULARIDAD_Y_RECUPERACION.md`.

## 10. Invitaciones, recuperación y sesiones

Las invitaciones no conceden acceso hasta su aceptación autenticada. Utilizan token de un solo uso almacenado como hash, vencimiento y revocación. El invitante debe conservar autoridad al momento de la aceptación. La recuperación de identidad no reactiva membresías revocadas ni permisos retirados.

Las acciones de titularidad, recuperación excepcional y administración de roles requieren conexión y confirmación del servidor, autenticación reciente y MFA cuando esté disponible. Sesiones y dispositivos deben poder consultarse y revocarse. El soporte no puede leer datos comerciales ni cambiar titularidad fuera del procedimiento formal.

Los cambios de identidad, membresía, roles, alcance, sesiones, dispositivos y titularidad se registran en auditoría append-only.


**Especificación física de cajas y fondos:** [DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md](DICCIONARIO_FISICO_CAJAS_FONDOS_ARQUEOS.md).


## 7. Permisos de suscripción SaaS y separación de plataforma

Se incorporan permisos atómicos, sujetos a la separación entre identidad/roles de plataforma y membresías comerciales:

- Consultar estado, plan y períodos de la propia suscripción.
- Consultar facturas y pagos SaaS propios.
- Descargar documentos de facturación SaaS propios.
- Solicitar cambio de plan cuando la política contractual lo permita.
- Solicitar cancelación y retirar una solicitud antes de su fecha efectiva.
- Administrar instrucciones/medios de pago SaaS propios, sin acceso a secretos del proveedor.
- Exportar datos propios durante suspensión o cancelación, respetando alcance y permisos de lectura/exportación.
- Consultar estado de retención y exportaciones propias.
- Acceso excepcional de soporte a datos comerciales: permiso separado, temporal, just-in-time, motivo obligatorio y auditoría de cada lectura/acción.
- En plataforma: administrar catálogo/versions de planes, contratos, facturas, conciliación, suspensión/reactivación y retención; permisos separados de solicitar, autorizar y ejecutar restauración de infraestructura.

El propietario del comercio no puede cambiar su estado contractual, confirmar un pago ni asignarse privilegios de plataforma. Administrar la suscripción no concede acceso a datos comerciales. Los roles de plataforma no se representan como roles tenant ni heredan permisos comerciales. La consulta de facturación SaaS no concede exportación general del tenant, y el permiso de exportación no concede operación comercial durante suspensión/cancelación.

La suspensión por impago tras siete días corridos de gracia y la cancelación al fin del período abonado se aplican en servidor. Durante suspensión y postcancelación solo se permiten lectura/exportación autorizadas y acciones contractuales necesarias. La retención postcancelación es de 90 días, sujeta a obligaciones legales. Detalle: [diccionario físico de suscripciones y continuidad](DICCIONARIO_FISICO_SUSCRIPCIONES_FACTURACION_SAAS_CONTINUIDAD.md).


## 11. Cierre relacional del gobierno de permisos

La aplicación física de roles, permisos, asignaciones, alcance de sucursal, titularidad, invitaciones y sesiones se complementa con [REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md](REVISION_FISICA_RELACIONAL_IDENTIDAD_TENANCY_GOBIERNO.md). Se mantiene la regla de que Propietario deriva de titularidad y no es un rol asignable. Toda asignación/revocación de rol o permiso debe ser tenant-safe, impedir autoelevación, conservar evento append-only y ejecutarse en una transacción. Las membresías revocadas no recuperan roles ni alcances al reingresar.

## 11. Permisos atómicos de auditoría, alertas y notificaciones

La revisión [`REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`](`REVISION_FISICA_RELACIONAL_AUDITORIA_SEGURIDAD_ALERTAS_NOTIFICACIONES.md`) exige mantener separados estos permisos: consultar auditoría; consultar accesos sensibles; exportar auditoría; consultar alertas; revisar alertas; atender alertas críticas; administrar políticas/versiones/etapas; administrar asignaciones y grupos; consultar/resolver incidencias críticas de configuración; consultar alertas preventivas y administrar su configuración.

Reglas de no equivalencia:
- Consultar auditoría no habilita acceso al recurso comercial subyacente.
- Consultar alertas no habilita revisar ni atender.
- Revisar no equivale a atender; solo la atención explícita autorizada detiene escalamiento.
- Atender alertas no habilita administrar políticas ni destinatarios.
- Administrar grupos no concede permisos de negocio, sucursales ni acceso a datos.
- Preferencias personales no habilitan consultar canales/direcciones de otros usuarios.

Los permisos se deben asignar por alcance tenant/sucursal y probar con casos negativos. Los códigos definitivos y las autoridades de concesión siguen sujetos al cierre del catálogo atómico. Esta sección no implementa permisos.

## 12. Precisión de permisos para impresión de informes

La revisión [REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md](REVISION_FISICA_RELACIONAL_ARCHIVOS_INFORMES_EXPORTACIONES.md) confirma que imprimir un informe desde la interfaz no debe convertirse en una vía para eludir el permiso de exportación. La acción de impresión requiere el permiso de exportación correspondiente al informe y formato de presentación, además de los permisos vigentes para columnas sensibles y alcance de sucursales. Consultar el informe en pantalla no concede impresión, exportación ni descarga. La descarga conserva un permiso separado y vuelve a validar autorización vigente. No se agrega un permiso general que permita imprimir datos sensibles por fuera del dominio.


## 13. Precisión de permisos para pedidos, reservas, entregas y producción

La revisión [REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md](REVISION_FISICA_RELACIONAL_PEDIDOS_RESERVAS_CATALOGO_ENTREGAS_PRODUCCION.md) exige separar, como mínimo, las siguientes acciones atómicas, todas sujetas al tenant y al alcance de sucursal:

- Catálogo: consultar configuración; activar/desactivar; publicar/despublicar productos; administrar medios editoriales.
- Pedidos: consultar bandeja general o por sucursal; consultar detalle/contacto; cambiar estado; aceptar; rechazar; cancelar; asignar/reasignar sucursal.
- Atención parcial: crear propuesta; modificar antes de enviar; enviar propuesta; registrar/consultar respuesta del cliente.
- Reservas: crear al aceptar; consultar; renovar con confirmación del cliente; liberar; ejecutar expiración por servicio; consumir al entregar. La expiración automática no es un permiso operativo de usuario.
- Entregas: preparar; registrar entrega parcial; confirmar entrega; cancelar remanente; convertir entrega en venta.
- Envío: administrar modalidades, zonas y tarifas; consultar cargos; aprobar excepciones de tarifa; asignar cargos entre entregas/ventas.
- Recetas y combos: consultar; crear/versionar; publicar versión; desactivar; administrar componentes.
- Producción: consultar órdenes; crear/editar borrador; confirmar ejecución; registrar consumos, mermas y salidas; revertir mediante compensación.
- Acceso público: no es un permiso de panel. Los endpoints públicos solo permiten las operaciones expresamente expuestas y no conceden acceso a registros internos.

Consultar pedidos no concede permiso para ver datos personales completos; consultar una entrega no concede convertirla en venta; administrar catálogo no concede producir; y el permiso de producción no concede modificar recetas ni costos. La conversión de entrega en venta requiere los permisos de entrega y venta que correspondan y se valida transaccionalmente. Las acciones de reserva/entrega no pueden superar la sucursal autorizada ni el estado del pedido.

Los códigos definitivos, la asignación por rol plantilla y las excepciones autorizables siguen pendientes de cierre del catálogo atómico. No se implementaron permisos.


## 11. Permisos atómicos — catálogo online, pedidos, reservas, entregas y producción

La autorización debe separar, como mínimo, las siguientes acciones. La asignación a roles plantilla no es automática y siempre queda limitada por sucursal cuando corresponda.

| Dominio | Permisos atómicos propuestos |
|---|---|
| Catálogo público | consultar configuración; administrar configuración; publicar/despublicar productos; administrar medios; habilitar/deshabilitar pedidos |
| Pedidos | consultar pedidos; consultar contacto/domicilio; aceptar; rechazar; modificar borrador; proponer entrega parcial; cancelar; reasignar sucursal |
| Propuestas | crear propuesta; consultar; aceptar/rechazar respuesta de cliente mediante canal público validado; expirar/sustituir por worker |
| Reservas | consultar; crear; renovar; consumir; liberar; autorizar excepción de reserva; consultar eventos |
| Entregas | consultar; preparar; despachar; confirmar entrega; cancelar borrador; registrar incidencia; convertir entrega confirmada en venta |
| Envíos | consultar tarifas/cargos; administrar tarifas; confirmar cargo; consultar asignaciones; generar/conciliar asignación |
| Recetas | consultar; crear; editar borrador; publicar versión; retirar versión |
| Producción | consultar; crear orden; editar borrador; confirmar lote; revertir lote; consultar costos/mermas |
| Combos | consultar; crear/editar borrador; publicar versión; retirar versión; administrar modo de stock |

Controles:
- Consultar datos de contacto/domicilio requiere permiso específico adicional a consultar pedidos.
- Aceptar/rechazar pedido, aprobar propuesta, reservar, confirmar entrega y confirmar producción son acciones distintas.
- Convertir una entrega en venta no permite omitir permisos de venta, crédito, inventario, caja o Club que correspondan.
- La administración de tarifa no concede permiso para asignar o cobrar un cargo; consultar cargo no concede permiso de exportar datos sensibles.
- La respuesta del cliente en el portal no equivale a una acción de usuario interno ni concede permisos de membresía.
- El worker puede ejecutar solo transiciones técnicas predeterminadas y auditadas; no hereda permisos generales de administrador.


## 12. Permisos atómicos de dispositivos y resolución de sincronización

Se agregan al catálogo de permisos propuestos, sin asignarlos automáticamente a roles:

- consultar dispositivos propios;
- registrar/vincular dispositivo a comercio;
- cambiar alcance de sucursales de dispositivo;
- revocar dispositivo o credencial de sincronización;
- consultar estado y resultado de operaciones sincronizadas;
- consultar conflictos de sincronización;
- resolver conflicto comercial por dominio;
- reintentar/reprocesar operación técnica fallida, solo mediante servicio y sin duplicar efectos.

La revocación de dispositivo, la resolución de conflicto comercial y el reintento técnico son acciones distintas. Un usuario no puede forzar aceptación de una operación rechazada por permisos, suscripción o integridad. La resolución requiere alcance de sucursal y permiso del dominio afectado; si afecta venta/cobro/caja/stock se mantienen además sus permisos respectivos.


## Permisos atómicos del Club — cierre documental

La categoría funcional Club de Beneficios se descompone en permisos independientes, asignables por membresía y alcance:

- `club.read`: consultar ficha, saldo e historial de movimientos dentro del alcance autorizado.
- `club.read_consolidated`: consultar movimientos/saldos consolidados de todas las sucursales autorizadas del comercio.
- `club.membership.manage`: alta, activación, suspensión, reactivación y baja lógica.
- `club.program.manage`: configurar y activar/desactivar el programa y sus reglas.
- `club.rewards.manage`: crear, modificar e inactivar recompensas.
- `club.earn.manual`: acreditar puntos manualmente; motivo obligatorio.
- `club.redeem`: confirmar canje online en la sucursal autorizada.
- `club.redeem.cancel`: cancelar/revertir canje conforme al estado de entrega; no implica permiso de acreditar manualmente.
- `club.points.adjust`: ajuste compensatorio de puntos, con motivo y auditoría; no edita saldo.
- `club.history.export`: exportar historial dentro del alcance; exportación auditada.
- `club.audit.read`: consultar eventos técnicos/administrativos del Club sin conceder escritura operativa.

La autorización de reversión y ajuste puede requerir aprobación separada conforme a segregación de funciones y umbrales definidos en el catálogo general de autorizaciones. Ningún permiso concede acceso a otras sucursales por sí solo. Propietario/administrador no recibe excepciones implícitas a los controles transaccionales; sus permisos deben estar asignados explícitamente. Runtime no escribe directamente ledger, lotes, consumos ni eventos confirmados.


## 14. Catálogo canónico, roles múltiples y delegación — cierre documental

La fuente única de códigos es [CATALOGO_ATOMICO_PERMISOS.md](CATALOGO_ATOMICO_PERMISOS.md). En v1 los permisos se conceden mediante roles vigentes; no hay concesiones directas permanentes a membresías. La membresía titular recibe únicamente el rol de sistema reservado `titular_operativo`, no un rol asignable denominado Propietario. Una membresía con varios roles recibe la unión de sus permisos. El alcance de sucursales de la membresía se aplica como restricción independiente y no se amplía por combinar roles.

Se permiten roles personalizados tenant-scoped. Un actor solo puede conceder capacidades dentro de su autoridad de delegación; para permisos especiales se exige además autoridad de delegación especial y que el permiso sea delegable. Ningún actor puede autoelevarse ni conceder a otro autoridad superior a la que puede delegar. El Propietario deriva de titularidad y recibe en onboarding una asignación explícita del conjunto comercial inicial, nunca permisos de plataforma.

Las excepciones comerciales se registran por operación, con motivo, actor, autorizador distinto cuando corresponda, caducidad/uso único e idempotencia. No constituyen grants permanentes ni omiten controles no relacionados.

La matriz no asigna automáticamente permisos a las plantillas no propietarias. Esa distribución se aprobará expresamente antes de la configuración inicial. La implementación del catálogo, servicio de autorización, RLS y pruebas sigue pendiente.


## 15. Distribución inicial concreta de permisos por plantilla

La distribución documental de permisos para Administrador, Encargado, Vendedor/cajero, Operador de stock y Consulta queda especificada en [MATRIZ_PERMISOS_INICIALES_PLANTILLAS.md](MATRIZ_PERMISOS_INICIALES_PLANTILLAS.md). Esta matriz complementa la presente referencia funcional y el catálogo atómico; no reemplaza sus códigos ni las restricciones de sucursal, delegación, segregación, suscripción y RLS.

Los conjuntos propuestos son de privilegio mínimo, no se asignan automáticamente y no incluyen permisos especiales, de seguridad, restauración o plataforma. El Propietario continúa derivándose de titularidad y se materializa mediante el rol reservado de sistema `titular_operativo`.


## 16. Clasificación técnica de los códigos

Los flags `is_special`, `is_delegable`, el ámbito y la política de segregación propuestos para los 200 códigos concretos se encuentran en [MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md](MATRIZ_TECNICA_CLASIFICACION_PERMISOS.md). La matriz es normativa documental: no concede permisos, no reemplaza la autoridad del delegante ni las restricciones de alcance, y no habilita permisos especiales por pertenecer a una plantilla. Los códigos `platform.*` permanecen fuera del catálogo tenant.


## 14. Permisos separados de aprobación para reversos

`sales.cancel` y `supplier_payments.reverse` habilitan la solicitud/ejecución del efecto compensatorio según su definición canónica. Los nuevos permisos `sales.cancel.approve` y `supplier_payments.reverse.approve` habilitan exclusivamente la aprobación previa cuando la política exige segundo actor; no permiten ejecutar la operación ni modifican el documento original.

Estos dos permisos son especiales, de alcance `branch`, delegables solo por autoridad especial explícita y no incluidos por defecto en plantillas iniciales. La asignación debe recaer en una membresía distinta del solicitante y ejecutor; el servicio valida alcance sobre la sucursal y la versión/regla de política vigente. La posesión del permiso de ejecución no otorga aprobación, y la aprobación no otorga ejecución. Los permisos quedan definidos documentalmente; no se han materializado grants ni RLS.
