# Revisión física relacional — sincronización, colas, workers y consistencia offline

**Estado:** revisión documental completada sobre el modelo vigente. No es DDL, código ni implementación.  
**Inventario:** se mantienen las 193 entidades existentes; la revisión profundiza las cuatro estructuras de sincronización ya inventariadas.

## Alcance y documentos revisados

Se contrastaron README, roadmap, arquitectura, reglas operativas, modelo de datos, seguridad/autenticación/RLS, matrices de entidades, relaciones, permisos e inventario RLS, y los diccionarios/revisiones de ventas, cobros, cajas, inventario, pedidos, reservas, Club, SaaS y continuidad. La revisión respeta el alcance offline ya confirmado para la primera versión y no lo amplía.

## Hallazgos principales

1. **El modelo tenía entidades nombradas pero sin contrato físico completo.** `business_device_registrations`, `device_sync_cursors`, `sync_operations` y `sync_conflicts` aparecían en matrices, sin columnas, constraints, índices y transiciones suficientes. Se completa su especificación en el diccionario vinculado.
2. **La idempotencia requería alcance más estricto.** UNIQUE tenant+key sola no evita colisiones entre dispositivos ni permite auditar identidad local. Se precisa tenant+registro de dispositivo+clave; también unicidad por client_operation_id y secuencia local. Misma clave con distinto hash es conflicto de protocolo.
3. **No estaba separada la autoridad del cursor.** El cursor de descarga y el ACK de aplicación del cliente son posiciones distintas. El cursor es opaco, server-issued y no puede avanzar antes de aplicar/confirmar el lote localmente.
4. **Faltaba contrato de recuperación de cursor.** Cursor vencido, incompatible o corrupto requiere snapshot completo, sin eliminar la outbox ni repetir efectos comerciales.
5. **El orden entre dispositivos no es global.** La secuencia local preserva dependencias de un dispositivo, pero no establece precedencia temporal entre equipos. La concurrencia de stock, caja, crédito y Club debe resolverse en el dominio mediante transacciones, locks y constraints.
6. **Timeout después de commit es caso crítico.** El servidor debe persistir resultado idempotente en la misma transacción que los efectos de dominio. Reintento devuelve la misma respuesta, sin recrear venta/cobro/movimiento.
7. **Faltaba definir dependencias del lote.** Un cobro depende de su venta aceptada; las dependencias fallidas bloquean operaciones hijas. El lote responde por comando y no es una transacción global gigante.
8. **El payload del cliente no es contexto de seguridad.** Tenant, usuario, membresía, sucursal, permisos, estado SaaS y actor se resuelven de sesión y registros server-side. Nunca aceptar esos campos como autoridad.
9. **La revocación debía abarcar dispositivo y registro tenant.** El registro de dispositivo en un comercio es revocable independientemente de la identidad global; el cliente no puede renovar grants/cursors ni reactivar su registro.
10. **La ventana de 72 horas necesitaba regla técnica completa.** Se ancla a última confirmación válida del servidor. Reloj local, secuencia y firma del grant no prueban por sí solos tiempo absoluto. Operaciones dudosas ante suspensión quedan en revisión.
11. **Las reglas por dominio estaban dispersas.** Se consolidan: precio snapshot inmutable; stock desde ledger y política de stock negativo; caja solo con sesión previamente abierta online; cierre offline pendiente bloquea nueva apertura; cobro depende de venta válida.
12. **El alcance offline se debe proteger por allowlist.** Compras, transferencias, ajustes, canjes Club, reservas, entregas y producción no se incorporan a la primera versión offline por inferencia; se rechazan como comandos no habilitados.
13. **Errores técnicos y rechazos comerciales deben distinguirse.** Timeout, indisponibilidad y deadlock son retryables; permiso revocado, versión incompatible o comando no permitido tienen respuesta explícita y no se marcan como éxito.
14. **Faltaba la estrategia de concurrencia de workers.** Claim/lease, heartbeat, expiración y recuperación tras caída impiden doble procesamiento; la idempotencia de dominio sigue siendo obligatoria aunque haya lease.
15. **La restauración de SQLite local puede resucitar credenciales/cola antigua.** Revalidar dispositivo, versión de credencial y estado SaaS; restaurar un backup no revoca ni reactiva por sí solo. Los comandos ya aceptados deben recuperar resultado por clave.
16. **RLS no reemplaza autorización de sucursal.** Cursor, operaciones y conflictos requieren tenant isolation, vínculo al dispositivo y validación de alcance de sucursal por comando.
17. **Faltaban límites antiabuso.** Se especifican límites de payload, lote, frecuencia, streams allowlist, JSON, tasa y retención; valores concretos quedan pendientes de dimensionamiento.
18. **Observabilidad incompleta.** Se definen métricas de antigüedad de cola, latencia, reintentos, conflictos, cursor expirado, secuencia anómala y versión incompatible.
19. **Retención debe preservar anti-replay.** Purga de payload no puede eliminar la clave/hash/tombstone mientras pueda ocurrir un reintento o sea necesaria auditoría.
20. **Faltan pruebas reales de caída y concurrencia.** El diccionario incluye 40 casos de aceptación, pero no se ejecutaron pruebas PostgreSQL, SQLite, workers ni dispositivos.

## Criterios de cierre documental

- Se crea diccionario físico de las cuatro entidades existentes, sin altas.
- Se diferencia pull, push, ACK, cursor, secuencia local, clave idempotente y resultado terminal.
- Se especifican conflictos por dominio, ventana offline, revocaciones, dependencias y recuperación.
- Se vinculan reglas de seguridad, RLS, roles y continuidad.
- Se agregan 40 casos de aceptación y pendientes técnicos previos a DDL.

## Límites y pendientes

No se eligió librería SQLite/cifrado, proveedor backend, protocolo de transporte, algoritmo de cursor, parámetros de backoff, cuotas, retención final, SLA ni evidencia temporal atestada. No se generó SQL, migración, API, Android, worker ni cola real. No se ejecutaron pruebas automatizadas ni de carga. No se modificó Natural Claus.

El siguiente cierre debe abordar la consolidación de contratos de dominio y pruebas de concurrencia, antes de autorizar DDL y desarrollo.
