# Diccionario físico preliminar — catálogo global de monedas

**Entidad:** `currency_definitions` (G).  
**Estado:** especificación preliminar; no es DDL, migración ni implementación.  
**Fuentes cotejadas:** matriz maestra, modelo de datos inicial, matriz relacional, diccionario de catálogo/precios/costos y auditorías monetarias de inventario, devoluciones, reversiones, ajustes y transferencias.

## 1. Propósito y alcance

Catálogo global de códigos de moneda admitidos por NaturalGestion, con metadatos necesarios para validar importes y presentar valores. No representa saldos, cotizaciones, conversiones ni monedas propias de un comercio.

- Clave de negocio declarada: `code`, única globalmente.
- Alcance G: no lleva `business_id` ni `branch_id`.
- Debe ser administrada por plataforma mediante catálogo controlado y cambios auditados.
- Los comercios eligen una moneda funcional mediante `business_settings.functional_currency_code`; la configuración es tenant-scoped y el valor inicial ARS es el predeterminado para comercios argentinos.
- En v1 un comercio opera en una sola moneda funcional. No hay operaciones multimoneda dentro del comercio, conversiones ni diferencias de cambio.

## 2. Columnas lógicas candidatas

| Campo lógico | Tipo candidato | Estado / regla |
|---|---|---|
| `code` | CHAR(3) | Obligatorio; código ISO 4217; UNIQUE global. Confirmar tipo físico definitivo. |
| `name` | TEXT/VARCHAR | Nombre legible; obligatorio según catálogo oficial seleccionado. |
| `minor_unit` | SMALLINT | Escala habitual de fracción menor según fuente autoritativa; no asumir 2. |
| `is_active` | BOOLEAN | Propuesta para impedir nuevas selecciones sin invalidar referencias históricas. |
| `created_at`, `updated_at` | TIMESTAMPTZ | Metadatos de mantenimiento, si se confirma que el catálogo es mutable/versionado. |
| `source`, `source_version`, `effective_from` | Tipos por definir | Candidatos para procedencia y vigencia de los metadatos. No se aprueba todavía una tabla de versiones separada. |

La matriz solo confirma `UNIQUE(code)`, catálogo de códigos admitidos, escala y metadatos. Los demás campos son candidatos, no columnas aprobadas. Debe elegirse fuente oficial y política de actualización del catálogo antes de fijar tipos, nulabilidad y columnas.

## 3. Escala monetaria y redondeo: conceptos separados

No confundir:

1. **Escala de la moneda:** metadato del catálogo que describe la unidad fraccionaria habitual.
2. **Precisión interna de cálculo:** precisión decimal suficiente para precios/costos unitarios, prorrateos y cálculos intermedios; la matriz propone hasta 4 decimales para precios/costos unitarios como referencia inicial, sin truncamiento y ampliable.
3. **Escala del importe contabilizado:** definida por el dominio y la moneda, no por un NUMERIC universal de dos decimales.
4. **Redondeo comercial:** política confirmada de ARS a múltiplos de $0,50 para precios unitarios, renglones y totales, con empates hacia arriba; otras monedas según su escala habitual.
5. **Redondeo de valuación interna:** no hereda automáticamente el redondeo comercial de $0,50. Deben cerrarse precisión intermedia, escala final, momento y modo de empate, distribución determinista de residuos y reconciliación exacta.

La cantidad de decimales de una moneda no determina por sí sola la precisión de costos unitarios ni la de una tasa, porcentaje o cálculo intermedio. No fijar todavía `NUMERIC(p,s)` global para todos los importes.

## 4. Relaciones y validaciones

### 4.1 Relaciones globales

- `business_settings.functional_currency_code` debe referenciar `currency_definitions(code)`; la FK exacta se incorporará al diccionario físico de configuración del comercio y a su matriz relacional.
- `product_prices.currency_code`, `branch_product_prices.currency_code` y los historiales de precio referencian el catálogo global por código.
- La coincidencia de la moneda de precios con la moneda funcional del comercio se valida transaccionalmente al publicar la versión; no se resuelve con CHECK de fila.
- Los documentos y componentes comerciales/financieros conservan `currency_code` e importes snapshot. En v1 el código debe coincidir con la moneda funcional vigente al confirmar.
- Para cada relación nueva debe identificarse explícitamente la tabla/columna y comprobarse que la matriz maestra y el diccionario de esa entidad ya la contienen. No agregar una FK a entidades no verificadas por inferencia.

### 4.2 Claves

- PK técnica propuesta: `id` UUID, solo si se justifica para consistencia con referencias internas; la matriz actual solo declara UNIQUE(`code`), por lo que usar el código como PK también es alternativa a evaluar.
- Clave candidata obligatoria: UNIQUE(`code`) y destino de FK.
- Si se elige PK UUID, mantener UNIQUE(`code`) y usar `code` como clave de referencia estable de las tablas de negocio. No crear ambos identificadores sin una necesidad concreta.
- No admitir borrado físico de una moneda referenciada. La desactivación debe impedir nuevas selecciones sin cambiar el significado histórico.

La elección entre PK natural `code` y PK surrogate `id` queda abierta hasta cotejar el patrón de claves globales del modelo y el coste de cambiar códigos/metadata.

## 5. Cambio de moneda funcional

El cambio de moneda funcional es una operación excepcional de comercio, autorizada, auditada y con vigencia:

- Se conserva historial append-only de los períodos/cambios.
- No se reescriben ni reexpresan ventas, compras, pagos, caja, cuentas corrientes, precios publicados, costos ni snapshots históricos.
- La nueva moneda rige únicamente para operaciones confirmadas dentro de su vigencia.
- V1 no define conversión automática de saldos, deudas, créditos, stock valorizado ni precios. No habilitar cambio con saldos no resueltos hasta definir un procedimiento contable de transición.
- La fecha efectiva, corte transaccional, autorización y tratamiento de documentos abiertos deben definirse antes de implementar el cambio.

No asumir que la moneda funcional actual interpreta eventos de costo históricos. Las auditorías detectaron que `product_cost_events` y `negative_stock_cost_layers` no tienen todavía `currency_code` propio ni una referencia histórica inequívoca. Ese cierre corresponde a sus diccionarios/auditorías de dominio, no se resuelve agregando una moneda al catálogo.

## 6. Integridad, mutabilidad y RLS

- Lectura: catálogo global controlado, sin filtro tenant ficticio; puede exponerse una vista de solo lectura a runtime autenticado.
- Escritura: solo servicio/proceso de plataforma autorizado.
- UPDATE: no modificar silenciosamente el significado histórico de un código. Cambios de metadatos deben versionarse o conservar procedencia/vigencia y ser auditables.
- DELETE: denegado para monedas referenciadas; baja lógica/desactivación solo si se formaliza.
- FK desde tablas tenant conserva la referencia global, mientras que la autorización de la fila tenant sigue dependiendo de RLS del comercio.
- No permitir que una selección de moneda o un código enviado por cliente eluda la validación server-side de moneda funcional.

## 7. Pruebas de aceptación propuestas

- CUR-01: UNIQUE global rechaza códigos duplicados.
- CUR-02: rechaza códigos fuera del catálogo ISO admitido.
- CUR-03: metadatos de escala se validan contra fuente/versionado autoritativo.
- CUR-04: no se asume escala de dos decimales para todas las monedas.
- CUR-05: `business_settings.functional_currency_code` solo acepta código existente y habilitado.
- CUR-06: precio publicado referencia moneda existente y coincide con la moneda funcional en la transacción de publicación.
- CUR-07: excepción por sucursal y lista publicada no puede usar otra moneda.
- CUR-08: documentos confirmados conservan moneda snapshot y no cambian ante modificaciones posteriores del catálogo.
- CUR-09: v1 rechaza operación comercial en moneda distinta de la funcional.
- CUR-10: moneda referenciada no puede borrarse ni cambiar de código destruyendo referencias.
- CUR-11: usuario/rol runtime no puede modificar el catálogo global.
- CUR-12: cambio de moneda funcional requiere permiso/segregación, auditoría y vigencia.
- CUR-13: cambio no reexpresa automáticamente snapshots, saldos ni ledgers históricos.
- CUR-14: cálculo interno de costos no aplica automáticamente redondeo comercial ARS de $0,50.
- CUR-15: eventos/capas de costo históricos no se interpretan con moneda actual si no tienen snapshot inequívoco.
- CUR-16: escala de moneda, precisión intermedia y redondeo final se prueban por separado.

## 8. Bloqueos para cierre físico

1. Elegir fuente oficial del catálogo, versión, frecuencia de actualización y tratamiento de monedas obsoletas/no circulantes.
2. Resolver PK natural `code` vs. PK UUID + UNIQUE(`code`).
3. Cerrar columnas, tipos, nulabilidad, defaults y mutabilidad del catálogo.
4. Integrar FK explícita en `business_settings`, matriz relacional y diccionario de configuración.
5. Inventariar todas las columnas `currency_code` y cerrar sus FK globales, validación de moneda funcional y snapshots.
6. Cerrar `currency_code`/referencia histórica para `product_cost_events` y `negative_stock_cost_layers`.
7. Aprobar precisión intermedia, escalas por dominio, modo de empate y distribución de residuos para valuación, descuentos, impuestos, pagos y conciliación.
8. Definir procedimiento de cambio de moneda funcional con saldos y documentos abiertos.
9. Completar RLS/grants reales y pruebas PostgreSQL.

**Conclusión:** la función de `currency_definitions` y sus invariantes globales están suficientemente identificadas para una ficha preliminar, pero no para DDL. El catálogo no resuelve por sí mismo la contabilidad histórica, la precisión por dominio ni el cambio de moneda funcional. M06 continúa bloqueado.
