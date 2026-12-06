-- Agrega el filtro "cromatica" (aberración cromática) al catálogo de filtros, que reemplaza a
-- Sobel como filtro público del servicio de GPU (docs/backend/servicio-gpu/filtros.md §1).
--
-- Sobel se queda en las tres restricciones: su kernel sigue usándose dentro de UPS, y los
-- procesamientos y publicaciones que ya existen con filtro "sobel" deben seguir siendo válidos.
-- Solo se agrega "cromatica" como valor nuevo; nada existente cambia de significado.

alter table public.procesamientos drop constraint procesamientos_filtro_check;
alter table public.procesamientos add constraint procesamientos_filtro_check
  check (filtro in ('media', 'nitidez', 'laplaciano', 'sobel', 'relieve', 'ups', 'cromatica'));

alter table public.publicaciones drop constraint publicaciones_filtro_check;
alter table public.publicaciones add constraint publicaciones_filtro_check
  check (filtro in ('media', 'nitidez', 'laplaciano', 'sobel', 'relieve', 'ups', 'cromatica'));

alter table public.kernels_lanzados drop constraint kernels_lanzados_kernel_check;
alter table public.kernels_lanzados add constraint kernels_lanzados_kernel_check
  check (kernel in ('convolucion_rgb', 'convolucion_gris', 'sobel', 'colorear_ups', 'cromatica'));
