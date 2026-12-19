# Auditoría de cobertura cruzada: mapa, matriz maestra, relaciones y RLS

**Fecha:** 19 de diciembre de 2026  
**Rama:** `main`  
**Estado:** auditoría documental de cobertura y consistencia; no es validación de esquema PostgreSQL.

## 1. Alcance

Se cotejaron:
- `MAPA_CORRESPONDENCIA_ENTIDADES_MODELO_INICIAL_VS_FISICO_ACTUAL_2026-12-19.md`
- `MATRIZ_ENTIDADES_POSTGRESQL.md`
- `INVENTARIO_FISICO_Y_PERFILES_RLS.md`
- `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md`
- `MATRIZ_POLITICAS_RLS.md`
- `AUDITORIA_CRUZADA_INTEGRAL_DICCIONARIOS_MATRICES.md`
- `AUDITORIA_PENDIENTES_REALES_DICCIONARIOS_FISICOS_2026-12-18.md`
- Diccionarios físicos por dominio y documentos específicos enlazados desde esas matrices.

La revisión es de contenido versionado. No consultó una base real ni ejecutó SQL.

## 2. Conteo vigente y contradicciones históricas

El corte vigente que declaran los documentos maestros es **202 entidades**:
- La matriz maestra declara 202 en sus actualizaciones más recientes.
- El inventario físico/RLS declara 202.
- La matriz relacional registra el aumento 193 → 201 → 202 y declara 202 como total vigente.
- La auditoría cruzada integral también incorpora una nota final que fija 202.

Se encontraron referencias históricas que pueden inducir a error si se leen fuera de contexto:
1. La auditoría cruzada conserva en sus secciones originales el corte 193; su actualización posterior aclara que es histórico y fija 202.
2. La matriz maestra conserva párrafos de cortes previos 193/200/201, seguidos de notas posteriores que elevan el total a 202.
3. La matriz relacional conserva cortes anteriores 193 y 201, pero también explicita la progresión hasta 202.
4. La auditoría de pendientes reales todavía propone una cobertura columna por columna de **201** entidades, aunque su propio documento reconoce que el total vigente es 202.

**Corrección necesaria:** las cifras antiguas deben conservarse como evidencia histórica, pero toda tarea vigente debe usar 202 como denominador. El plan de cobertura de columnas debe decir 202, no 201. No se debe borrar la historia de los cortes anteriores.

## 3. Cobertura comparada

| Artefacto | Qué cubre | Resultado documental | Brecha |
|---|---|---|---|
| Matriz maestra | Inventario conceptual de entidades y dominios | Declara 202 entidades vigentes | Algunos párrafos internos reflejan cortes históricos; requiere etiquetado temporal consistente |
| Inventario físico/RLS | Entidades, ámbito y perfiles de acceso | Declara 202 y contiene perfiles agrupados por dominio | No equivale a una política SQL individual por tabla; las reglas agrupadas necesitan descomposición al implementar |
| Matriz relacional | FK, claves candidatas, restricciones y reglas de integridad | Reconoce las altas hasta 202 y documenta relaciones por lotes/dominios | No debe interpretarse como manifiesto completo de columnas/FK/UNIQUE/CHECK ya cerrado; hay pendientes explícitos |
| Matriz de políticas RLS | Comportamiento SELECT/INSERT/UPDATE/DELETE por grupos de entidades | Cubre los dominios y excepciones técnicas principales | Es una matriz de comportamiento agrupada, no un manifiesto exhaustivo de políticas por tabla/operación/rol |
| Mapa histórico→actual | Correspondencia de entidades del modelo inicial | Cubre los conceptos históricos principales y señala splits/reemplazos | No es un inventario exhaustivo de las 202 entidades actuales; las entidades nuevas se describen por familias y no todas fila por fila |
| Diccionarios físicos | Columnas, tipos, nulabilidad, claves y reglas por dominio | Hay diccionarios para los dominios principales | Persisten pendientes físicos y decisiones no aprobadas indicados en las auditorías de dominio |

## 4. Hallazgos concretos del mapa histórico

### 4.1 Correspondencias que deben permanecer como parciales

No convertir en equivalencias 1:1 hasta cerrar el destino físico exacto:
- `business_branding` y su relación con archivos privados.
- `pricing_rules` y el versionado de reglas de precio.
- `loyalty_tiers` y `loyalty_promotions` frente a reglas/categorías versionadas del Club.
- Contadores de uso SaaS y su medición.
- `files` frente a `stored_files`, ejecuciones y exportaciones: hay que distinguir metadatos del objeto, propietario tipado y artefacto.
- Gastos y asignaciones de costo: evitar que el mismo gasto se contabilice en caja y costo de adquisición más de una vez.

Estas filas del mapa están correctamente marcadas parciales/pendientes; deben seguir así hasta que el diccionario maestro correspondiente cierre entidades, claves y reglas.

### 4.2 Correspondencias 1:N que requieren control de cardinalidad

En la futura migración, una fila inicial puede producir varias filas actuales o eventos:
- `inventory_movements` → movimiento físico + evento(s) de costo y, cuando corresponda, regularización/capa negativa.
- `payments` → pago/cobro + componentes + aplicaciones + movimientos de caja/fondos.
- `customer_account_entries` → obligaciones, ledger de crédito, aplicaciones y eventos.
- `loyalty_point_transactions` → ledger + lotes + consumos + expiraciones/compensaciones.
- `sync_operations` → comando, resultado, conflicto, ACK/cursor; outbox externo es separado.
- `sales` y `purchase_documents` → documentos comerciales, obligaciones, recepciones/entregas y efectos físicos separados.

El mapa ya identifica estas divisiones conceptuales. Falta una tabla de transformación por entidad/renglón para una migración real; no crearla con valores inferidos.

## 5. Brechas entre inventario y matrices

1. **Conteo:** 202 es el denominador vigente. La auditoría de pendientes reales debe corregir el paso que dice 201.
2. **Matriz relacional:** su alcance es relaciones y restricciones, no debe exigirse una FK para cada entidad. Las entidades raíz/globales sin padre comercial pueden no tener FK saliente.
3. **RLS:** los perfiles agrupados son útiles para diseño, pero el cierre ejecutable deberá enumerar tabla, rol, operación, USING/WITH CHECK, grants, funciones y pruebas. La GUC personalizada no es una frontera de autenticación ante SQL arbitrario.
4. **Claves compuestas:** cada relación tenant-scoped debe apuntar a una clave candidata que incluya el tenant; para entidades B también debe comprobar sucursal y, donde aplique, producto/documento.
5. **Altas tipadas:** las nuevas entidades hasta el total 202 deben aparecer coherentemente en matriz maestra, inventario RLS, matriz relacional y diccionario físico. Los cambios históricos de conteo deben mantener fecha y motivo.
6. **Nombres y sinónimos:** no equiparar nombres solo por semejanza. Ejemplos: `clients` vs. `customers`; `stored_files` vs. `files`; `subscription_plans` vs. `plans`. La correspondencia requiere identidad semántica, alcance y cardinalidad.
7. **Polimorfismo:** no reintroducir `source_type/source_id` genéricos donde el contrato actual exige fuentes tipadas.
8. **Entidades técnicas:** outbox, cursores, conflictos, notificaciones, ejecuciones y artefactos no son equivalentes directos de las entidades comerciales iniciales.

## 6. Acciones correctivas documentales

- [x] Establecer 202 como denominador vigente de la auditoría.
- [x] Distinguir conteos históricos 193/200/201 del corte actual.
- [x] Confirmar que el mapa histórico es una matriz de correspondencia, no un catálogo exhaustivo de las 202 entidades.
- [x] Corregir en `AUDITORIA_PENDIENTES_REALES_DICCIONARIOS_FISICOS_2026-12-18.md` la referencia de 201 a 202 en el plan de cobertura.
- [x] Construir el [manifiesto de cobertura de las 202 entidades](MANIFIESTO_COBERTURA_202_ENTIDADES_2026-12-19.md), con diccionario/sección, matriz maestra, perfil RLS, matriz RLS, relaciones/FK, PK/UNIQUE y estado de índices/constraints.
- [ ] Marcar explícitamente N/A cuando una entidad no requiera FK saliente o RLS tenant (por ejemplo, catálogo global), con justificación.
- [ ] Descomponer los perfiles RLS agrupados en una matriz ejecutable por tabla, rol y operación.
- [ ] Completar correspondencia física de las entidades marcadas parciales en §4.1 antes de diseñar migración.

## 7. Dictamen

La cobertura documental es consistente en su inventario global vigente de **202 entidades** entre matriz maestra e inventario RLS, y la matriz relacional reconoce el mismo total tras las altas documentadas. Sin embargo, esa coincidencia de conteos no prueba cobertura de cada columna, FK, constraint, índice ni política SQL. La matriz RLS está agrupada por dominios y el mapa histórico no pretende enumerar una por una todas las entidades nuevas.

El manifiesto entidad por entidad ya fue creado. El siguiente entregable necesario es cerrar sus brechas: diccionarios ausentes/agrupados, filas relacionales faltantes, políticas RLS por tabla/operación e índices/constraints exhaustivos.

**No se generó DDL, no se modificó PostgreSQL, no se migraron datos y no se ejecutaron pruebas. M06 permanece bloqueado.**


## 8. Resultado del manifiesto de cobertura — 19/12/2026

Se generó [MANIFIESTO_COBERTURA_202_ENTIDADES_2026-12-19.md](MANIFIESTO_COBERTURA_202_ENTIDADES_2026-12-19.md) y se verificó que contiene exactamente 202 filas de entidades, sin duplicados.

| Control | Resultado |
|---|---:|
| Matriz maestra e inventario RLS | 202/202 |
| Diccionario con encabezado específico | 164 |
| Mención agrupada/contextual en diccionario | 33 |
| Sin referencia en diccionarios físicos | 5 |
| Fila propia en matriz relacional | 153 |
| Mención contextual sin fila propia | 39 |
| Sin mención en matriz relacional | 10 |
| Fila individual en matriz de políticas RLS | 13 |
| Reglas agrupadas sin fila individual | 189 |

Las cinco entidades sin referencia en los diccionarios son `branch_settings`, `import_runs`, `import_rows`, `notification_preferences` y `security_alert_prevention_events`. `currency_definitions` sí aparece como mención contextual en el diccionario de catálogo/precios/costos, pero no tiene sección propia.

La matriz relacional no menciona nueve entidades de alertas de seguridad y tampoco `currency_definitions`. Las 39 entidades con mención contextual deben revisarse para decidir si requieren fila FK propia o N/A justificado. No convertir la ausencia de fila en N/A automático.

La matriz de políticas RLS individualiza 13 entidades; las otras 189 solo quedan bajo reglas de familia/transversales, aunque el inventario RLS sí tiene perfil individual para las 202. Antes del DDL se debe descomponer la matriz por entidad, operación y rol.

La cifra corregida de diccionarios es **33 agrupadas/contextuales y 5 sin referencia**; `currency_definitions` se cuenta como contextual, no como ausente.

**El manifiesto es documental. No acredita columnas completas, constraints implementadas, índices desplegados ni pruebas. M06 permanece bloqueado.**
