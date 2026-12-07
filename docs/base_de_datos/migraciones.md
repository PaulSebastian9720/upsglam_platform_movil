# Migraciones

El esquema, las políticas y los buckets están definidos en los archivos de
[`infra/supabase/migrations/`](../../infra/supabase/migrations/). Son la fuente de verdad: si
este documento y el SQL no coinciden, manda el SQL.

## Archivos, en orden

| Archivo | Qué crea o cambia |
|---|---|
| [`20261126120000_esquema.sql`](../../infra/supabase/migrations/20261126120000_esquema.sql) | Tipo `estado_procesamiento`, función `marcar_actualizado`, las ocho tablas de `public`, sus restricciones e índices |
| [`20261126120100_perfil_al_registrarse.sql`](../../infra/supabase/migrations/20261126120100_perfil_al_registrarse.sql) | Trigger sobre `auth.users` que crea el perfil al registrarse |
| [`20261126120200_politicas_rls.sql`](../../infra/supabase/migrations/20261126120200_politicas_rls.sql) | Activa RLS en las ocho tablas, crea las funciones de visibilidad y las políticas |
| [`20261126120300_storage.sql`](../../infra/supabase/migrations/20261126120300_storage.sql) | Crea los tres buckets y las políticas de lectura sobre `storage.objects` |
| [`20261206000000_filtro_cromatica.sql`](../../infra/supabase/migrations/20261206000000_filtro_cromatica.sql) | Añade `cromatica` a los filtros y a los kernels permitidos |

La quinta migración cambia tres restricciones existentes. Agrega `cromatica` a
`procesamientos_filtro_check`, `publicaciones_filtro_check` y `kernels_lanzados_kernel_check`.
Sobel se mantiene en las tres, porque su kernel sigue usándose dentro de UPS y las filas
existentes con ese filtro deben seguir siendo válidas.

## Cómo se aplican

Las migraciones son para un proyecto nuevo. Ejecutar una migración dos veces falla, porque
las tablas y los tipos ya existen. Para un proyecto que ya tiene las primeras migraciones,
basta con aplicar las que vienen después.

### Con psql

Desde `infra/supabase/`, con el host del session pooler y el usuario del proyecto tomados del
botón *Connect* del panel (la contraseña se pide al conectar):

```bash
psql "host=HOST port=5432 dbname=postgres user=postgres.REF sslmode=require" \
  -v ON_ERROR_STOP=1 --single-transaction \
  -f migrations/20261126120000_esquema.sql \
  -f migrations/20261126120100_perfil_al_registrarse.sql \
  -f migrations/20261126120200_politicas_rls.sql \
  -f migrations/20261126120300_storage.sql \
  -f migrations/20261206000000_filtro_cromatica.sql
```

`--single-transaction` aplica todos los archivos en una sola transacción: si uno falla, no se
aplica ninguno. Con `ON_ERROR_STOP=1`, psql se detiene en el primer error.

### Con el SQL Editor del panel

Ejecutar cada archivo, en el orden de la tabla, pegando su contenido completo. A diferencia de
psql, aquí no hay transacción conjunta: si un archivo falla a la mitad, revisar qué quedó
aplicado antes de continuar.

### Con la Supabase CLI

```bash
supabase link --project-ref REF --workdir infra
supabase db push --workdir infra
```

La CLI registra qué migraciones están aplicadas y aplica solo las que faltan. psql y el SQL
Editor no dejan ese registro, así que en un proyecto migrado con ellos no conviene mezclarlos
con la CLI sin revisar antes su estado.

## Cambios posteriores

Los cambios nuevos van en un archivo nuevo, con una fecha y hora posteriores a las del último
(formato `AAAAMMDDHHMMSS_descripcion.sql`). Los archivos ya aplicados no se editan: si cambian,
el proyecto y el repositorio dejan de coincidir.

## Lo que las migraciones no hacen

Algunas configuraciones no están en SQL y se hacen en el panel de Supabase: el proyecto, las
claves, el correo y la contraseña de Auth. Están descritas en
[configuracion.md](configuracion.md).

Tampoco hay datos de ejemplo: las migraciones solo crean la estructura y los buckets.
