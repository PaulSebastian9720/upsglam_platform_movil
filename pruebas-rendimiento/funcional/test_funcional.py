"""Pruebas funcionales contra la plataforma real (API, Supabase y servicio de GPU).

Cubren la tabla "Validación funcional" del enunciado salvo el recorrido desde la APK, que es manual.
Uso (desde pruebas-rendimiento/, con Docker Compose levantado): python -m pytest funcional -v
"""

import hashlib
import io
import json
import os
import queue
import threading
import time
from concurrent.futures import ThreadPoolExecutor

import httpx
import pytest
from PIL import Image

import comun
from comun import API, cab, compose, procesar

FILTROS = ["media", "nitidez", "laplaciano", "relieve", "cromatica", "ups"]


def foto(nombre: str) -> bytes:
    return (comun.IMAGENES / nombre).read_bytes()


def sintetica(ancho: int, alto: int) -> bytes:
    salida = io.BytesIO()
    Image.new("RGB", (ancho, alto), (90, 120, 150)).save(salida, "WEBP")
    return salida.getvalue()


def huella(cliente, url: str) -> str:
    r = cliente.get(url)
    assert r.status_code == 200
    return hashlib.sha256(r.content).hexdigest()


def lineas_gpu() -> list[str]:
    return compose("logs", "--no-log-prefix", "gpu").splitlines()


def salud_gpu() -> str:
    """Estado de la GPU tal como lo informa el backend, que es lo que ve la aplicación."""
    return httpx.get(f"{API}/api/salud", timeout=15).json().get("gpu", "")


def esperar_gpu(segundos=120) -> None:
    limite = time.time() + segundos
    while time.time() < limite:
        try:
            if salud_gpu() != "no_disponible":
                return
        except httpx.HTTPError:
            pass
        time.sleep(2)
    raise AssertionError("el servicio de GPU no volvió a estar disponible")


@pytest.mark.parametrize("filtro", FILTROS)
def test_filtro_uso_de_gpu_historial_y_metricas(filtro, usuarios, cliente, evidencia):
    a, b = usuarios[0], usuarios[1]
    datos = foto("foto_propia_1200x900.webp")
    r = procesar(cliente, a, datos, filtro=filtro)
    assert r.status_code == 201, r.text
    cuerpo = r.json()
    resultado = cliente.get(cuerpo["resultadoUrl"])
    imagen = Image.open(io.BytesIO(resultado.content))
    pid = cuerpo["id"]
    m = cliente.get(f"{API}/api/procesamientos/{pid}/metricas", headers=cab(a)).json()
    registro = [x for x in lineas_gpu() if m["gpuSolicitudId"] in x]
    historial = cliente.get(f"{API}/api/historial", headers=cab(a)).json()["elementos"]
    ajeno = cliente.get(f"{API}/api/procesamientos/{pid}", headers=cab(b)).status_code
    kernels = ", ".join(f"{k['kernel']} bloque={k['bloque']} grid={k['grid']} hilos={k['hilos']} "
                        f"{k['ms']} ms" for k in m["kernels"])
    evidencia(f"Filtro {filtro}, uso real de GPU, historial y métricas",
              "foto 1200x900, parámetros por defecto",
              "procesar, descargar, consultar métricas, historial y registro del servicio",
              "201, JPEG 1200x900, kernels propios registrados con el mismo id, solo visible para su dueño",
              f"201, {imagen.format} {imagen.size}, id {m['gpuSolicitudId']}: {kernels}; "
              f"registro: {registro[0] if registro else 'NO ENCONTRADO'}; otro usuario: {ajeno}")
    assert cuerpo["estado"] == "lista"
    assert imagen.format == "JPEG" and imagen.size == (1200, 900)
    assert resultado.content != datos
    assert m["kernels"] and m["msKernel"] > 0
    for k in m["kernels"]:
        assert k["hilos"] == k["bloque"][0] * k["bloque"][1] * k["grid"][0] * k["grid"][1]
    assert m["hilosLanzados"] == sum(k["hilos"] for k in m["kernels"])
    assert registro and filtro in registro[0] and "1200x900" in registro[0]
    assert pid in [e["id"] for e in historial]
    assert ajeno == 404


def test_flujo_completo_por_api(usuarios, cliente, evidencia):
    a, b = usuarios[0], usuarios[1]
    p = procesar(cliente, a, foto("foto_propia_500x375.webp"), filtro="ups").json()
    pub = cliente.post(f"{API}/api/publicaciones", headers=cab(a),
                       json={"procesamientoId": p["id"], "texto": "prueba automática", "privada": False})
    assert pub.status_code == 201, pub.text
    pid = pub.json()["id"]
    try:
        feed = cliente.get(f"{API}/api/publicaciones", headers=cab(b)).json()["elementos"]
        visto = pid in [e["id"] for e in feed]
        evidencia("Flujo completo (por API; desde la APK es manual)", "foto 500x375, filtro ups",
                  "iniciar sesión, procesar, publicar, consultar el feed con otra cuenta",
                  "201 y la publicación aparece en el feed", f"{pub.status_code}, en el feed: {visto}")
        assert visto
    finally:
        cliente.delete(f"{API}/api/publicaciones/{pid}", headers=cab(a))


def test_aislamiento_con_solicitudes_simultaneas(usuarios, cliente, evidencia):
    a, b = usuarios[0], usuarios[1]
    entradas = {a["id"]: foto("foto_propia_vertical_1200x900.webp"), b["id"]: foto("paisaje_1200x900.webp")}

    def enviar(u):
        with httpx.Client(timeout=180) as c:
            r = procesar(c, u, entradas[u["id"]])
            assert r.status_code == 201, r.text
            return r.json()["id"], huella(c, r.json()["resultadoUrl"]), r.json()["resultadoClave"]

    referencia = {u["id"]: enviar(u)[1] for u in (a, b)}
    assert referencia[a["id"]] != referencia[b["id"]]
    rondas, correctos, cruzados = 10, 0, 0
    with ThreadPoolExecutor(2) as hilos:
        for _ in range(rondas):
            for u, otro, (pid, h, clave) in zip((a, b), (b, a), hilos.map(enviar, (a, b))):
                ajeno = cliente.get(f"{API}/api/procesamientos/{pid}", headers=cab(otro)).status_code
                correctos += h == referencia[u["id"]] and u["id"] in clave
                cruzados += ajeno != 404
    evidencia("Aislamiento", "dos cuentas, dos fotos distintas, media",
              f"{rondas} rondas de dos solicitudes simultáneas; comparar hash y acceso cruzado",
              f"{rondas * 2} resultados propios y 0 accesos cruzados",
              f"{correctos} resultados propios, {cruzados} accesos cruzados")
    assert correctos == rondas * 2 and cruzados == 0


CASOS_INVALIDOS = [
    ("archivo que no es imagen", lambda: (comun.RAIZ / "datos" / "invalida.txt").read_bytes(), {}, 415, "formato_no_admitido"),
    ("archivo de 26 MB", lambda: b"RIFF\x00\x00\x00\x00WEBP" + os.urandom(26 * 2**20), {}, 413, "archivo_muy_grande"),
    ("imagen 9000x6750", lambda: foto("paisaje_9000x6750.webp"), {}, 413, "pixeles_excedidos"),
    ("imagen 12001x64", lambda: sintetica(12001, 64), {}, 413, "lado_excedido"),
    ("imagen 84x63", lambda: sintetica(84, 63), {}, 422, "imagen_muy_pequena"),
    ("filtro desconocido", lambda: foto("foto_propia_500x375.webp"), {"filtro": "sobel"}, 422, "parametro_invalido"),
    ("nivel no permitido", lambda: foto("foto_propia_500x375.webp"), {"nivel": "x"}, 422, "parametro_invalido"),
    ("intensidad fuera de rango", lambda: foto("foto_propia_500x375.webp"), {"filtro": "nitidez", "intensidad": "99"}, 422, "parametro_invalido"),
    ("sin filtro", lambda: foto("foto_propia_500x375.webp"), {"filtro": None}, 400, "cuerpo_invalido"),
]


@pytest.mark.parametrize("caso,datos,campos,estado,codigo", CASOS_INVALIDOS, ids=[c[0] for c in CASOS_INVALIDOS])
def test_entrada_invalida_y_continuidad(caso, datos, campos, estado, codigo, usuarios, cliente, evidencia):
    a = usuarios[0]
    r = procesar(cliente, a, datos(), **campos)
    despues = procesar(cliente, a, foto("foto_propia_500x375.webp"))
    evidencia("Entradas inválidas", caso, "enviar y después enviar una solicitud válida",
              f"{estado} {codigo}; después 201",
              f"{r.status_code} {r.json().get('codigo')} «{r.json().get('detail')}»; después {despues.status_code}")
    assert (r.status_code, r.json().get("codigo")) == (estado, codigo)
    assert despues.status_code == 201


def test_solicitud_grande(usuarios, cliente, evidencia):
    r = procesar(cliente, usuarios[0], foto("paisaje_6000x4500.webp"))
    sigue = salud_gpu()
    evidencia("Imagen representativa grande", "6000x4500 (27 Mpx), media", "una solicitud",
              "201 (o error de memoria) y el servicio sigue activo",
              f"{r.status_code} {r.json().get('codigo', r.json().get('estado'))}; gpu en /api/salud: {sigue}")
    assert r.status_code in (201, 503), r.text
    assert sigue != "no_disponible"


def test_permisos_sobre_publicaciones_e_imagenes(usuarios, cliente, evidencia):
    a, b = usuarios[0], usuarios[1]
    p = procesar(cliente, a, foto("foto_propia_500x375.webp")).json()
    pub = cliente.post(f"{API}/api/publicaciones", headers=cab(a),
                       json={"procesamientoId": p["id"], "privada": False}).json()
    url_pub = f"{API}/api/publicaciones/{pub['id']}"
    try:
        editar = cliente.patch(url_pub, headers=cab(b), json={"texto": "ajeno"}).status_code
        borrar = cliente.delete(url_pub, headers=cab(b)).status_code
        borrar_proc = cliente.delete(f"{API}/api/procesamientos/{p['id']}", headers=cab(b)).status_code
        supabase = os.environ["SUPABASE_URL"].rstrip("/")
        cabeceras = {**cab(b), "apikey": os.environ["SUPABASE_PUBLISHABLE_KEY"]}
        clave = p["originalClave"]
        leer = cliente.get(f"{supabase}/storage/v1/object/authenticated/{clave}", headers=cabeceras).status_code
        sobrescribir = cliente.post(f"{supabase}/storage/v1/object/{clave}", content=b"x",
                                    headers={**cabeceras, "content-type": "image/webp", "x-upsert": "true"}).status_code
        eliminar = cliente.delete(f"{supabase}/storage/v1/object/{clave}", headers=cabeceras).status_code
        actual = cliente.get(f"{API}/api/procesamientos/{p['id']}", headers=cab(a)).json()
        intacto = cliente.get(actual["originalUrl"]).content == foto("foto_propia_500x375.webp")
        cliente.patch(url_pub, headers=cab(a), json={"privada": True})
        privada = cliente.get(url_pub, headers=cab(b)).status_code
        evidencia("Permisos", "cuenta B contra la publicación, el procesamiento y el original de A",
                  "editar, borrar, leer, sobrescribir y eliminar con el token de B",
                  "403/404 o rechazo de Storage; el original de A no cambia; privada: 404",
                  f"editar {editar}, borrar {borrar}, borrar procesamiento {borrar_proc}, Storage leer {leer}, "
                  f"sobrescribir {sobrescribir}, eliminar {eliminar}; original intacto: {intacto}; privada {privada}")
        assert editar == 403 and borrar == 403 and borrar_proc == 404
        assert leer >= 400 and sobrescribir >= 400
        assert intacto and privada == 404
    finally:
        cliente.delete(url_pub, headers=cab(a))


class Sesion(threading.Thread):
    """Una sesión conectada a /api/eventos que acumula los eventos que recibe."""

    def __init__(self, usuario):
        super().__init__(daemon=True)
        self.usuario, self.eventos, self.lista = usuario, queue.Queue(), threading.Event()

    def run(self):
        try:
            with httpx.stream("GET", f"{API}/api/eventos", timeout=40,
                              headers={**cab(self.usuario), "Accept": "text/event-stream"}) as r:
                nombre = None
                for linea in r.iter_lines():
                    if linea.startswith(":"):
                        self.lista.set()
                    elif linea.startswith("event:"):
                        nombre = linea[6:].strip()
                    elif linea.startswith("data:"):
                        self.eventos.put((nombre, json.loads(linea[5:])))
        except httpx.HTTPError:
            pass

    def esperar(self, nombre, publicacion, segundos=8):
        limite = time.time() + segundos
        while time.time() < limite:
            try:
                recibido, datos = self.eventos.get(timeout=0.5)
            except queue.Empty:
                continue
            if recibido == nombre and datos["publicacionId"] == publicacion:
                return datos
        return None


def test_likes_y_comentarios_en_tiempo_real_entre_dos_sesiones(usuarios, cliente, evidencia):
    a, b = usuarios[0], usuarios[1]
    p = procesar(cliente, a, foto("foto_propia_500x375.webp")).json()
    pub = cliente.post(f"{API}/api/publicaciones", headers=cab(a),
                       json={"procesamientoId": p["id"], "privada": False}).json()["id"]
    url = f"{API}/api/publicaciones/{pub}"
    try:
        sesion = Sesion(a)
        sesion.start()
        assert sesion.lista.wait(10)
        inicio = time.time()
        assert cliente.put(f"{url}/me-gusta", headers=cab(b)).status_code == 200
        gusta = sesion.esperar("me_gusta", pub)
        com = cliente.post(f"{url}/comentarios", headers=cab(b), json={"texto": "hola"})
        assert com.status_code == 201
        nuevo = sesion.esperar("comentario_nuevo", pub)
        assert cliente.delete(f"{API}/api/comentarios/{com.json()['id']}", headers=cab(b)).status_code == 204
        quitado = sesion.esperar("comentario_eliminado", pub)
        evidencia("Likes y comentarios en tiempo real", "sesión de A escuchando; B actúa",
                  "me gusta, comentar y borrar el comentario",
                  "A recibe me_gusta, comentario_nuevo y comentario_eliminado sin recargar",
                  f"me_gusta={gusta and gusta['meGusta']}, comentario_nuevo={bool(nuevo)}, "
                  f"comentario_eliminado={bool(quitado)}, en {time.time() - inicio:.1f} s")
        assert gusta and gusta["meGusta"] == 1 and nuevo and quitado
    finally:
        cliente.delete(url, headers=cab(a))


def test_recuperacion_tras_detener_la_gpu(usuarios, cliente, evidencia):
    a = usuarios[0]
    datos = foto("foto_propia_500x375.webp")
    compose("stop", "gpu")
    try:
        fallida = procesar(cliente, a, datos)
        pid = fallida.json().get("procesamientoId")
        registro = cliente.get(f"{API}/api/procesamientos/{pid}", headers=cab(a)).json()
        metricas = cliente.get(f"{API}/api/procesamientos/{pid}/metricas", headers=cab(a)).json()
    finally:
        compose("start", "gpu")
        esperar_gpu()
    despues = procesar(cliente, a, datos)
    evidencia("Recuperación", "foto 500x375", "detener el contenedor gpu, enviar, iniciarlo y enviar",
              "503 registrado como fallo sin métricas inventadas; después 201",
              f"{fallida.status_code} {fallida.json().get('codigo')}, estado {registro.get('estado')}, "
              f"msKernel {metricas.get('msKernel')}; después {despues.status_code}")
    assert fallida.status_code == 503 and registro["estado"] == "fallo"
    assert metricas["msKernel"] is None and not metricas["kernels"]
    assert despues.status_code == 201


def test_sin_gpu_no_se_sustituye_por_cpu(usuarios, cliente, evidencia):
    a = usuarios[0]
    datos = foto("foto_propia_500x375.webp")
    sin_gpu = str(comun.RAIZ / "funcional" / "docker-compose.sin-gpu.yml")
    compose("-f", sin_gpu, "up", "-d", "--no-deps", "--force-recreate", "gpu")
    try:
        time.sleep(8)
        r = procesar(cliente, a, datos)
        salud = salud_gpu()
        pid = r.json().get("procesamientoId")
        registro = cliente.get(f"{API}/api/procesamientos/{pid}", headers=cab(a)).json()
        metricas = cliente.get(f"{API}/api/procesamientos/{pid}/metricas", headers=cab(a)).json()
    finally:
        compose("up", "-d", "--no-deps", "--force-recreate", "gpu")
        esperar_gpu()
    evidencia("Falta de GPU", "contenedor gpu sin tarjeta visible (CUDA_VISIBLE_DEVICES vacío)",
              "enviar una foto a la API del backend y consultar historial, métricas y salud",
              "503 gpu_no_disponible, fallo sin métricas, sin resultado calculado en CPU",
              f"{r.status_code} {r.json().get('codigo')}, estado {registro.get('estado')}, "
              f"resultado {registro.get('resultadoUrl')}, msKernel {metricas.get('msKernel')}, salud gpu: {salud}")
    assert r.status_code == 503 and r.json()["codigo"] == "gpu_no_disponible"
    assert registro["estado"] == "fallo" and registro["resultadoUrl"] is None
    assert metricas["msKernel"] is None
    assert salud == "no_disponible"
