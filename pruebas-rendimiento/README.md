# Pruebas de rendimiento y funcionales del servidor

Estas pruebas hablan directamente con el backend (Spring Boot), con el servicio de GPU y con
Supabase. No usan la app Flutter. Todos los comandos se corren desde esta carpeta
(`pruebas-rendimiento\`) salvo que se indique otra cosa.

## 1. Requisitos

- Docker Desktop encendido, con soporte de GPU para el servicio `gpu`.
- Python 3.11 o superior. Las pruebas usan su propio entorno virtual, `pruebas-rendimiento\.venv`,
  que no se sube a git. Créalo una sola vez desde `pruebas-rendimiento`:

  ```
  python -m venv .venv
  .venv\Scripts\python.exe -m pip install httpx pytest pillow
  ```

  De aquí en adelante, los comandos de Python de este README se corren con
  `.venv\Scripts\python.exe` (o con el entorno activado con `.venv\Scripts\Activate.ps1`).
  No uses el entorno `upsglam-gpu-service`: es el del servicio de GPU y no sirve para estas pruebas.
- k6 instalado. El script busca `k6` en el PATH y, si no lo encuentra, en
  `C:\Program Files\k6\k6.exe`.
- `infra\supabase\.env` con `SUPABASE_URL` y `SUPABASE_PUBLISHABLE_KEY`. El backend lo lee
  con `env_file` y los scripts usan los mismos valores. No se versiona: pide el archivo al
  equipo, no lo copies de otro lado.
- `pruebas-rendimiento\.env` con estas líneas (los valores que pongas aquí no se versionan):

  ```
  API_URL=http://localhost:8080
  SUPABASE_URL=<la misma URL de infra\supabase\.env>
  SUPABASE_PUBLISHABLE_KEY=<la misma clave publicable>
  ```

  `API_URL` apunta al backend. En esta PC, con el backend y las pruebas juntos, usa
  `API_URL=http://localhost:8080`. Solo si las pruebas corren desde otra PC, usa
  `http://<IP de la PC del backend>:8080` (la IP se consulta con `ipconfig`).

## 2. Levantar el backend y el servicio de GPU

Desde la raíz del repositorio (`upsglam_platform_movil`):

```
docker compose -f infra/docker-compose.yml up -d --build
```

Comprueba que los dos servicios responden:

```
curl http://localhost:8080/api/salud
curl http://127.0.0.1:8000/api/salud
```

Si la GPU no responde, revisa `docker compose -f infra/docker-compose.yml logs gpu`.

## 3. Cuentas de prueba (solo la primera vez)

Desde la raíz del repositorio:

```
cd pruebas-rendimiento
.venv\Scripts\python.exe scripts/crear_cuentas.py
```

`iniciar_sesion.py` es opcional: sirve para renovar los tokens a mano y ver cuántas sesiones quedan.
Las pruebas renuevan los tokens solas cuando faltan 35 minutos o menos.

```
.venv\Scripts\python.exe scripts/iniciar_sesion.py
```

- `crear_cuentas.py` crea las cuentas y las guarda en `datos\cuentas.json`. Puedes repetirlo
  sin riesgo: las cuentas que ya existen no se vuelven a crear.
- `iniciar_sesion.py` renueva los tokens en `datos\tokens.json`. Los tokens duran una hora.
  Los escenarios y las pruebas los renuevan solos cuando faltan 35 minutos o menos.

Estos dos archivos contienen credenciales. No se suben a git.

## 4. Pruebas funcionales (pytest)

```
.venv\Scripts\python.exe -m pytest funcional
```

Notas:
- La prueba de GPU sin tarjeta reinicia el servicio `gpu` con `CUDA_VISIBLE_DEVICES` vacío y
  luego lo vuelve a levantar. Por eso necesita Docker encendido.
- Al terminar escribe la evidencia en `resultados\funcional_<fecha>\evidencia.md` y
  `evidencia.json`.

Para correr una sola prueba, usa `-k`, por ejemplo: `.venv\Scripts\python.exe -m pytest funcional -k Aislamiento`.

## 5. Escenarios de rendimiento (k6)

```
.venv\Scripts\python.exe lanzar.py calentamiento carga
.venv\Scripts\python.exe lanzar.py estres recuperacion
.venv\Scripts\python.exe lanzar.py carga --corto
```

- Cada escenario queda en `resultados\<fecha>_<escenario>\`.
- `--corto` usa etapas de pocos segundos. Sirve para comprobar que todo funciona antes de una
  corrida completa.
- Los escenarios se corren en orden. Entre corridas, espera a que la cola de la GPU vuelva a
  cero (`lanzar.py` lo revisa solo).
- Lo que no es de la app, como los datos de la prueba, se borra al terminar.

Las corridas largas miden el servidor en esta PC. k6 debe correr en la misma PC que el
backend, para que la red no se mezcle con la medición.

## 6. Dónde queda la evidencia

- `resultados\` contiene una carpeta por corrida con `resumen.json`, `puntos.csv`,
  `recursos.csv` y `metricas_gpu.csv`.
- `puntos.csv` y los `.log` no se suben a git (están en `.gitignore`).

## 7. Problemas frecuentes

- `Faltan variables` o error de `SUPABASE_URL`: revisa que `pruebas-rendimiento\.env` tenga
  las dos variables de Supabase.
- Responde 429 de Supabase: el script espera 20 segundos y reintenta. Si sigue, espera unos minutos.
- `connection refused` en `localhost:8080`: el backend no está encendido. Revisa el paso 2.
- Desde otra PC no conecta: usa la IP actual de la PC del backend y comprueba que el puerto 8080
  responda desde esa otra PC.
