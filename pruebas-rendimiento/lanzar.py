"""Lanza escenarios k6 y guarda la evidencia de cada uno.

Uso (desde pruebas-rendimiento/, con Docker Compose levantado):
  python lanzar.py calentamiento carga           calentamiento y una corrida de carga
  python lanzar.py estres recuperacion           seguidos, sin pausa entre ambos
  python lanzar.py carga --corto                 ensayo con etapas de pocos segundos

Cada escenario queda en resultados/<fecha>_<escenario>/ con: entorno.txt, configuracion.json,
iteraciones.jsonl, puntos.csv, resumen.json, recursos.csv, metricas_gpu.csv, resumen_etapas.csv y
los registros de los dos servicios. Las métricas se recogen al terminar todos los escenarios y
después se borran los procesamientos creados.
"""

import argparse
import csv
import hashlib
import json
import os
import platform
import shutil
import statistics
import subprocess
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from pathlib import Path

import httpx

sys.path.insert(0, str(Path(__file__).resolve().parent / "scripts"))
import comun  # noqa: E402

RAIZ = comun.RAIZ
IMAGEN = "foto_propia_1200x900.webp"
REFERENCIAS = RAIZ / "datos" / "referencias.json"
K6 = shutil.which("k6") or r"C:\Program Files\k6\k6.exe"
CORTO = {"calentamiento": {"SEGUNDOS": "10"}, "carga": {"SEGUNDOS": "20", "PAUSA": "5"},
         "estres": {"SEGUNDOS": "20", "RAMPA": "5"}, "recuperacion": {"SEGUNDOS": "20"}}
# Duración medida de cada etapa en la corrida completa (en estrés incluye los 20 s de rampa).
SEGUNDOS = {"calentamiento": 60, "carga": 180, "estres": 140, "recuperacion": 180}


def salida(*orden: str) -> str:
    try:
        r = subprocess.run(orden, capture_output=True, text=True, encoding="utf-8",
                           errors="replace", timeout=90)
        return (r.stdout + r.stderr).strip()
    except (OSError, subprocess.TimeoutExpired) as error:
        return f"no disponible: {error}"


def powershell(orden: str) -> str:
    return salida("powershell", "-NoProfile", "-Command", orden)


def entorno() -> str:
    partes = {
        "Sistema operativo": platform.platform(),
        "CPU": powershell("(Get-CimInstance Win32_Processor).Name"),
        "RAM (GB)": powershell("[math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory/1GB,1)"),
        "GPU, controlador y memoria": salida("nvidia-smi", "--query-gpu=name,driver_version,memory.total",
                                             "--format=csv"),
        "CUDA admitida por el controlador": next((x for x in salida("nvidia-smi").splitlines() if "CUDA" in x), ""),
        "Docker": salida("docker", "version", "--format", "cliente {{.Client.Version}}, servidor {{.Server.Version}}"),
        "Docker Compose": salida("docker", "compose", "version"),
        "Python y PyCUDA (contenedor gpu)": salida(
            *comun.COMPOSE, "exec", "-T", "gpu", "python", "-c",
            "import sys,pycuda;print(sys.version.split()[0], pycuda.VERSION_TEXT)"),
        "Java (contenedor backend)": salida(*comun.COMPOSE, "exec", "-T", "backend", "java", "-version"),
        "k6": salida(K6, "version"),
        "Salud de la GPU, cola y límites": salida("curl", "-s", f"{comun.GPU}/api/salud"),
        "Generador de carga y red": f"k6 en el mismo equipo que el servidor ({comun.API}); Supabase remoto por Internet",
    }
    return "".join(f"## {k}\n{v}\n\n" for k, v in partes.items())


def demora(url: str, **opciones) -> str:
    """Milisegundos que tarda en responder una dirección, con conexión nueva; vacío si no responde."""
    inicio = time.perf_counter()
    try:
        httpx.get(url, timeout=15, **opciones)
    except httpx.HTTPError:
        return ""
    return str(round((time.perf_counter() - inicio) * 1000))


class Muestreo(threading.Thread):
    """Cada 5 s: GPU, contenedores, CPU, cola, y demora de Supabase, de un sitio ajeno y del backend.

    El sitio ajeno permite separar un problema de la conexión a Internet de uno de Supabase.
    """

    def __init__(self, archivo: Path):
        super().__init__(daemon=True)
        self.archivo, self.fin = archivo, threading.Event()

    def run(self):
        with self.archivo.open("w", newline="", encoding="utf-8") as f:
            escritor = csv.writer(f)
            escritor.writerow(["instante", "gpu_uso_pct", "gpu_memoria_mib", "cpu_equipo_pct",
                               "cola_pendientes", "cola_rechazadas",
                               "ms_supabase", "ms_sitio_ajeno", "ms_salud_backend", "contenedores"])
            while not self.fin.wait(5):
                gpu = salida("nvidia-smi", "--query-gpu=utilization.gpu,memory.used",
                             "--format=csv,noheader,nounits").split(",")
                try:
                    cola = httpx.get(f"{comun.GPU}/api/salud", timeout=3).json()["cola"]
                except (httpx.HTTPError, ValueError, KeyError):
                    cola = {}
                escritor.writerow([
                    datetime.now().isoformat(timespec="seconds"), gpu[0].strip(), gpu[-1].strip(),
                    powershell("(Get-CimInstance Win32_Processor).LoadPercentage"),
                    cola.get("pendientes", ""), cola.get("rechazadas", ""),
                    demora(os.environ["SUPABASE_URL"].rstrip("/") + "/auth/v1/health",
                           headers={"apikey": os.environ["SUPABASE_PUBLISHABLE_KEY"]}),
                    demora("https://www.gstatic.com/generate_204"),
                    demora(f"{comun.API}/api/salud"),
                    salida("docker", "stats", "--no-stream", "--format",
                           "{{.Name}} cpu={{.CPUPerc}} mem={{.MemUsage}}").replace("\n", "; ")])
                f.flush()


def preparar_referencia(cliente: httpx.Client, usuario: dict) -> None:
    """Guarda una vez el resultado contra el que se comparan todos los de las pruebas de carga."""
    if REFERENCIAS.exists():
        return
    r = comun.procesar(cliente, usuario, (comun.IMAGENES / IMAGEN).read_bytes(), IMAGEN, nivel="fuerte")
    r.raise_for_status()
    contenido = cliente.get(r.json()["resultadoUrl"]).content
    (RAIZ / "datos" / "referencia_resultado.jpg").write_bytes(contenido)
    REFERENCIAS.write_text(json.dumps({IMAGEN: hashlib.sha256(contenido).hexdigest()}, indent=2), encoding="utf-8")


def correr(nombre: str, corto: bool) -> dict:
    comun.iniciar_sesiones()
    # Capacidad con la que está corriendo la plataforma; se registra para comparar corridas.
    pool = salida(*comun.COMPOSE, "exec", "-T", "backend", "printenv", "DB_POOL_MAX")
    cola = salida(*comun.COMPOSE, "exec", "-T", "gpu", "printenv", "MAX_COLA")
    base = (f"{datetime.now():%Y-%m-%d_%H%M%S}_{nombre}_pool{pool}"
            f"{'_ensayo' if corto else ''}")
    carpeta = RAIZ / "resultados" / base
    carpeta.mkdir(parents=True)
    ajustes = CORTO[nombre] if corto else {}
    segundos = int(ajustes["SEGUNDOS"]) + int(ajustes.get("RAMPA", 0)) if corto else SEGUNDOS[nombre]
    (carpeta / "entorno.txt").write_text(entorno(), encoding="utf-8")
    (carpeta / "configuracion.json").write_text(json.dumps(
        {"escenario": nombre, "ensayo_corto": corto, "segundos_por_etapa": segundos, "imagen": IMAGEN,
         "filtro": "media", "nivel": "fuerte",
         "db_pool_max": pool, "max_cola": cola}, indent=2), encoding="utf-8")
    orden = [K6, "run", "--quiet", "--log-format", "raw",
             f"--console-output={carpeta / 'iteraciones.jsonl'}",
             "--summary-export", str(carpeta / "resumen.json"),
             "--out", f"csv={carpeta / 'puntos.csv'}", "-e", f"API_URL={comun.API}"]
    for clave, valor in ajustes.items():
        orden += ["-e", f"{clave}={valor}"]
    muestreo = Muestreo(carpeta / "recursos.csv")
    muestreo.start()
    desde = datetime.now().astimezone().isoformat()
    print(f"== {base} ==", flush=True)
    codigo = subprocess.run(orden + [str(RAIZ / "escenarios" / f"{nombre}.js")],
                            capture_output=True).returncode
    hasta = datetime.now().astimezone().isoformat()
    muestreo.fin.set()
    muestreo.join(30)
    # 99: k6 marcó o detuvo la prueba por un umbral (criterio de parada del estrés).
    (carpeta / "codigo_k6.txt").write_text(str(codigo), encoding="utf-8")
    if codigo not in (0, 99):
        raise SystemExit(f"k6 terminó con código {codigo}")
    return {"carpeta": carpeta, "desde": desde, "hasta": hasta, "segundos": segundos}


def guardar_csv(archivo: Path, filas: list[dict]) -> None:
    with archivo.open("w", newline="", encoding="utf-8") as f:
        escritor = csv.DictWriter(f, fieldnames=list(filas[0]))
        escritor.writeheader()
        escritor.writerows(filas)


def percentil95(valores: list[float]) -> float:
    return statistics.quantiles(valores, n=20, method="inclusive")[-1] if len(valores) > 1 else valores[0]


def recoger(corrida: dict, cliente: httpx.Client) -> None:
    """Métricas de GPU por solicitud, cruce con el registro del servicio y resumen por etapa."""
    carpeta = corrida["carpeta"]
    usuarios = {u["usuario"]: u for u in comun.iniciar_sesiones()}
    rango = ["logs", "--no-log-prefix", "--since", corrida["desde"], "--until", corrida["hasta"]]
    registro = comun.compose(*rango, "gpu")
    (carpeta / "servicio_gpu.log").write_text(registro, encoding="utf-8")
    (carpeta / "backend.log").write_text(comun.compose(*rango, "backend"), encoding="utf-8")
    texto = (carpeta / "iteraciones.jsonl").read_text(encoding="utf-8")
    filas = [json.loads(x) for x in texto.splitlines() if x.startswith("{")]
    if not filas:
        raise SystemExit(f"sin iteraciones en {carpeta}")

    def metricas_de(fila: dict) -> dict | None:
        r = cliente.get(f"{comun.API}/api/procesamientos/{fila['id']}/metricas",
                        headers=comun.cab(usuarios[fila["usuario"]]))
        if r.status_code != 200:
            return None
        m = r.json()
        t = m.get("tiemposServicio") or {}
        return {"procesamientoId": fila["id"], "gpuSolicitudId": m["gpuSolicitudId"], "etapa": fila["etapa"],
                "usuario": fila["usuario"], "estado": m["estado"], "hilos": m["hilosLanzados"],
                "msKernel": m["msKernel"], "msCpuGpu": m["msCpuGpu"], "msGpuCpu": m["msGpuCpu"],
                "msCola": t.get("cola"), "msGpuServicio": t.get("gpu"), "msTotalServicio": m["msTotalServicio"],
                "msTotalApi": m["msTotalApi"], "msCompletoCliente": fila.get("ms_completo"),
                "en_registro_gpu": bool(m["gpuSolicitudId"]) and m["gpuSolicitudId"] in registro}

    with ThreadPoolExecutor(8) as hilos:
        metricas = [m for m in hilos.map(metricas_de, [f for f in filas if f.get("id")]) if m]
    if metricas:
        guardar_csv(carpeta / "metricas_gpu.csv", metricas)

    resumen = []
    for etapa in dict.fromkeys(f["etapa"] for f in filas):
        grupo = [f for f in filas if f["etapa"] == etapa]
        tiempos = [f["ms_completo"] for f in grupo if f["resultado"] == "exito"]
        gpu = [m for m in metricas if m["etapa"] == etapa and m["estado"] == "lista"]

        def mediana(campo):
            return round(statistics.median(m[campo] for m in gpu), 2) if gpu else ""

        resumen.append({
            "etapa": etapa, "ventana_s": corrida["segundos"], "solicitudes": len(grupo), "exitos": len(tiempos),
            "rechazos_429": sum(f["resultado"] == "rechazo" for f in grupo),
            "errores": sum(f["resultado"] == "error" for f in grupo),
            "exitos_por_s": round(len(tiempos) / corrida["segundos"], 3),
            "mediana_ms": round(statistics.median(tiempos)) if tiempos else "",
            "p95_ms": round(percentil95(tiempos)) if tiempos else "",
            "no_corresponde": sum(f.get("hash_ok") is False or f.get("usuario_ok") is False for f in grupo),
            "ms_kernel": mediana("msKernel"), "ms_cola_gpu": mediana("msCola"),
            "ms_servicio_gpu": mediana("msTotalServicio"), "ms_backend": mediana("msTotalApi"),
            "gpu_cruzadas": f"{sum(m['en_registro_gpu'] for m in gpu)}/{len(gpu)}",
        })
    guardar_csv(carpeta / "resumen_etapas.csv", resumen)
    print(carpeta.name)
    for fila in resumen:
        print("  ", fila, flush=True)


def main() -> None:
    opciones = argparse.ArgumentParser(description="Lanza escenarios k6")
    opciones.add_argument("escenarios", nargs="+", choices=list(SEGUNDOS))
    opciones.add_argument("--corto", action="store_true")
    opciones.add_argument("--pausa", type=int, default=60, help="segundos entre escenarios")
    args = opciones.parse_args()
    with httpx.Client(timeout=180) as cliente:
        preparar_referencia(cliente, comun.iniciar_sesiones()[0])
        corridas = []
        for i, nombre in enumerate(args.escenarios):
            corridas.append(correr(nombre, args.corto))
            # Entre estrés y recuperación no hay pausa; entre el resto, --pausa.
            if i + 1 < len(args.escenarios) and nombre != "estres":
                time.sleep(5 if args.corto else args.pausa)
        for corrida in corridas:
            recoger(corrida, cliente)
        time.sleep(2)
        print("procesamientos borrados:", comun.borrar_procesamientos(cliente, comun.iniciar_sesiones()))


if __name__ == "__main__":
    main()
