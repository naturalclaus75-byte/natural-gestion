# Reglas de desarrollo seguro

## Separación de Natural Claus
- Este repositorio es independiente.
- No realizar commits, cambios de configuración ni ejecuciones de workflows en el repositorio de Natural Claus.
- No copiar secretos, keystores, tokens, archivos .env, ni bases reales.
- Natural Claus solo se utilizará como referencia funcional mediante material de desarrollo autorizado.

## Protección de datos
- Trabajar inicialmente con datos ficticios o anonimizados.
- No subir contraseñas, tokens, claves privadas, keystores ni archivos de entorno.
- Mantener secretos en el gestor seguro del entorno correspondiente.
- No incluir datos personales reales en pruebas o capturas.

## Calidad
- Toda regla de negocio debe tener pruebas automatizadas cuando sea viable.
- Las migraciones de base de datos deben ser versionadas y revisables.
- Los cambios de esquema deben contemplar compatibilidad y recuperación.
- Las operaciones financieras y de inventario deben ser transaccionales y auditables.
- Revisar aislamiento multiempresa en cada endpoint y consulta.

## Git
- Mantener main estable.
- Desarrollar funcionalidades en ramas específicas.
- Integrar mediante Pull Requests con descripción, pruebas y revisión.
- No usar force-push sobre ramas compartidas.
- Cada cambio debe indicar alcance, riesgos y cómo probarlo.

## Entrega
Una funcionalidad se considera terminada cuando:
1. Cumple los criterios funcionales acordados.
2. Tiene pruebas relevantes.
3. No rompe flujos existentes.
4. Respeta roles y aislamiento de comercios.
5. Está documentada.
6. Tiene procedimiento de migración o reversión cuando corresponde.
