"""Punto 3: cuánto aguanta este equipo, para fijar los límites con datos.

  python medir_recursos.py gpu          tamaños de imagen en el servicio de GPU
  python medir_recursos.py etapas       tiempo de cada etapa del servicio de GPU
  python medir_recursos.py concurrencia usuarios simultáneos por el backend, con dos configuraciones

Deja los CSV en resultados/recursos_<fecha>/.
"""

import argparse
import csv
import io
import os
import statistics
import subprocess
import sys
import threading
import time
from datetime import datetime
from pathlib import Path

import httpx
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent / "scripts"))
import comun  # noqa: E402

CARPETA = comun.RAIZ / "resultados" / f"recursos_{datetime.now():%Y-%m-%d_%H%M}"
TAMANOS = [(1200, 900), (2560, 1920), (4000, 3000), (6000, 4500), (8000, 6000), (8160, 6120)]
CONFIGURACIONES = [{"MAX_COLA": "4", "DB_POOL_MAX": "5"}, {"MAX_COLA": "8", "DB_POOL_MAX": "10"}]
USUARIOS_SIMULTANEOS = [4, 8, 16]
SEGUNDOS = 40


def guardar(nombre: str, filas: list[dict]) -> None:
    CARPETA.mkdir(parents=True, exist_ok=True)
    with (CARPETA / nombre).open("w", newline="", encoding="utf-8") as f:
        escritor = csv.DictWriter(f, fieldnames=list(filas[0]))
        escritor.writeheader()
        escritor.writerows(filas)
    print("guardado", CARPETA / nombre)


def memoria_gpu() -> int:
    r = subprocess.run(["nvidia-smi", "--query-gpu=memory.used", "--format=csv,noheader,nounits"],
                       capture_output=True, text=True)
    return int(r.stdout.split()[0])


def medir_gpu() -> None:
    Image.MAX_IMAGE_PIXELS = None
    base = Image.open(comun.IMAGENES / "paisaje_9000x6750.webp").convert("RGB")
    filas = []
    with httpx.Client(timeout=180) as c:
        for ancho, alto in TAMANOS:
            salida = io.BytesIO()
            base.resize((ancho, alto)).save(salida, "JPEG", quality=85)
            for filtro in ["media", "nitidez", "laplaciano", "relieve", "cromatica", "ups"]:
                pico, fin = [memoria_gpu()], threading.Event()

                def vigilar():
                    while not fin.wait(0.05):
                        pico.append(memoria_gpu())

                hilo = threading.Thread(target=vigilar)
                hilo.start()
                inicio = time.perf_counter()
                r = c.post(f"{comun.GPU}/api/procesar", data={"filtro": filtro},
                           files={"imagen": ("f.jpg", salida.getvalue(), "image/jpeg")})
                total = (time.perf_counter() - inicio) * 1000
                fin.set()
                hilo.join()
                cuerpo = r.json()
                m = cuerpo.get("metricas") or {}
                filas.append({"ancho": ancho, "alto": alto, "megapixeles": round(ancho * alto / 1e6, 1),
                              "filtro": filtro, "http": r.status_code, "error": cuerpo.get("error") or "",
                              "ms_kernel": m.get("ms_kernel", ""), "ms_total": round(total, 1),
                              "memoria_gpu_pico_mib": max(pico)})
                print(filas[-1], flush=True)
    guardar("gpu_tamanos.csv", filas)


# Tiempo de cada etapa dentro del servicio: 5 envíos de calentamiento que se descartan y 5
# repeticiones; se guardan la mediana y el rango (máximo menos mínimo).
VARIANTES = [("media", "nivel", ["bajo", "medio", "fuerte"]),
             ("nitidez", "intensidad", ["0.5", "1", "2"]),
             ("laplaciano", "intensidad", ["3", "6", "10"]),
             ("relieve", "intensidad", ["0.5", "1", "2"]),
             ("cromatica", "variante", ["horizontal", "vertical", "extremo"]),
             ("ups", None, [""])]


def repetir(c, jpeg: bytes, datos: dict) -> dict:
    muestras = []
    for n in range(10):
        r = c.post(f"{comun.GPU}/api/procesar", data=datos, files={"imagen": ("f.jpg", jpeg, "image/jpeg")})
        r.raise_for_status()
        if n < 5:
            continue
        m, t = r.json()["metricas"], r.json()["tiempos_ms"]
        muestras.append({"decodificacion": t["decodificacion"], "cola": t["cola"],
                         "cpu_gpu": m["ms_cpu_gpu"], "kernel": m["ms_kernel"], "gpu_cpu": m["ms_gpu_cpu"],
                         "pasos_cpu": t["gpu"] - m["ms_cpu_gpu"] - m["ms_kernel"] - m["ms_gpu_cpu"],
                         "codificacion": t["codificacion"], "total": t["total"]})
    fila = {k: round(statistics.median(x[k] for x in muestras), 3) for k in muestras[0]}
    for k in muestras[0]:
        fila[k + "_rango"] = round(max(x[k] for x in muestras) - min(x[k] for x in muestras), 3)
    return fila


def medir_etapas() -> None:
    base = Image.open(comun.IMAGENES / "paisaje_6000x4500.webp").convert("RGB")
    por_tamano, por_variante = [], []
    with httpx.Client(timeout=180) as c:
        for ancho, alto in [(1200, 900), (2560, 1920), (6000, 4500)]:
            salida = io.BytesIO()
            base.resize((ancho, alto)).save(salida, "JPEG", quality=85)
            for filtro, parametro, valores in VARIANTES:
                fila = repetir(c, salida.getvalue(), {"filtro": filtro})
                por_tamano.append({"ancho": ancho, "alto": alto, "filtro": filtro, **fila})
                if ancho == 2560:
                    for v in valores:
                        datos = {"filtro": filtro} | ({parametro: v} if parametro else {})
                        por_variante.append({"filtro": filtro, "valor": v, **repetir(c, salida.getvalue(), datos)})
                print(ancho, filtro, flush=True)
    guardar("gpu_etapas.csv", por_tamano)
    guardar("gpu_variantes.csv", por_variante)


def levantar(configuracion: dict) -> None:
    subprocess.run(comun.COMPOSE + ["up", "-d", "gpu", "backend"], check=True,
                   env={**os.environ, **configuracion}, capture_output=True)
    for _ in range(90):
        try:
            salud = httpx.get(f"{comun.API}/api/salud", timeout=5).json()
            if salud.get("estado") == "ok" and salud.get("gpu") == "ok":
                return
        except (httpx.HTTPError, ValueError):
            pass
        time.sleep(2)
    raise SystemExit("la plataforma no arrancó")


def percentil95(valores: list[float]) -> float:
    return statistics.quantiles(valores, n=20, method="inclusive")[-1] if len(valores) > 1 else valores[0]


def medir_concurrencia() -> None:
    usuarios = comun.iniciar_sesiones()
    datos = (comun.IMAGENES / "foto_propia_1200x900.webp").read_bytes()
    filas = []
    try:
        for configuracion in CONFIGURACIONES:
            levantar(configuracion)
            with httpx.Client(timeout=180) as c:  # calentamiento, fuera de la medida
                for _ in range(3):
                    comun.procesar(c, usuarios[0], datos, nivel="fuerte")
            for cantidad in USUARIOS_SIMULTANEOS:
                hechas, hasta = [], time.time() + SEGUNDOS

                def trabajar(usuario):
                    with httpx.Client(timeout=180) as c:
                        while time.time() < hasta:
                            inicio = time.perf_counter()
                            try:
                                estado = comun.procesar(c, usuario, datos, nivel="fuerte").status_code
                            except httpx.HTTPError:
                                estado = 0
                            hechas.append((estado, (time.perf_counter() - inicio) * 1000))

                comienzo = time.time()
                hilos = [threading.Thread(target=trabajar, args=(u,)) for u in usuarios[:cantidad]]
                for h in hilos:
                    h.start()
                for h in hilos:
                    h.join()
                ventana = time.time() - comienzo
                ok = [ms for estado, ms in hechas if estado == 201]
                filas.append({**configuracion, "usuarios": cantidad, "ventana_s": round(ventana, 1),
                              "solicitudes": len(hechas), "exitos": len(ok),
                              "rechazos_429": sum(e == 429 for e, _ in hechas),
                              "otros_errores": sum(e not in (201, 429) for e, _ in hechas),
                              "exitos_por_s": round(len(ok) / ventana, 2),
                              "mediana_ms": round(statistics.median(ok)) if ok else "",
                              "p95_ms": round(percentil95(ok)) if ok else ""})
                print(filas[-1], flush=True)
            guardar("concurrencia.csv", filas)
            with httpx.Client(timeout=60) as c:
                print("borrados:", comun.borrar_procesamientos(c, usuarios))
    finally:
        levantar({})


if __name__ == "__main__":
    argumentos = argparse.ArgumentParser()
    argumentos.add_argument("que", choices=["gpu", "etapas", "concurrencia"])
    {"gpu": medir_gpu, "etapas": medir_etapas, "concurrencia": medir_concurrencia}[argumentos.parse_args().que]()
