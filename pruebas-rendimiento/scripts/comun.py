"""Configuración y llamadas compartidas por las pruebas funcionales y el orquestador."""

import json
import os
import subprocess
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from pathlib import Path

import httpx

RAIZ = Path(__file__).resolve().parent.parent
REPO = RAIZ.parent
IMAGENES = RAIZ / "datos" / "imagenes"
CUENTAS = RAIZ / "datos" / "cuentas.json"
TOKENS = RAIZ / "datos" / "tokens.json"
COMPOSE = ["docker", "compose", "-f", str(REPO / "infra" / "docker-compose.yml")]


def cargar_env() -> None:
    archivo = RAIZ / ".env"
    if archivo.exists():
        for linea in archivo.read_text(encoding="utf-8-sig").splitlines():
            if "=" in linea and not linea.lstrip().startswith("#"):
                nombre, valor = linea.split("=", 1)
                os.environ.setdefault(nombre.strip(), valor.strip())


cargar_env()
API = os.environ.get("API_URL", "http://localhost:8080").rstrip("/")
GPU = os.environ.get("GPU_URL_LOCAL", "http://127.0.0.1:8000")


def auth(cliente: httpx.Client, ruta: str, cuerpo: dict) -> httpx.Response:
    """Llama a Supabase Auth. Si responde 429 (límite por IP), espera y reintenta."""
    base = os.environ["SUPABASE_URL"].rstrip("/")
    for _ in range(40):
        r = cliente.post(f"{base}/auth/v1/{ruta}", json=cuerpo,
                         headers={"apikey": os.environ["SUPABASE_PUBLISHABLE_KEY"]})
        if r.status_code != 429:
            break
        print("  Supabase limita los inicios de sesión (429); espero 20 s", flush=True)
        time.sleep(20)
    return r


def motivo(r: httpx.Response) -> str:
    """Código de error sin el cuerpo, que puede contener tokens."""
    try:
        return f"{r.status_code} {r.json().get('error_code', '')}"
    except ValueError:
        return str(r.status_code)


def entrar(cliente: httpx.Client, cuenta: dict) -> httpx.Response:
    return auth(cliente, "token?grant_type=password",
                {"email": cuenta["correo"], "password": cuenta["clave"]})


def leer_cuentas() -> list[dict]:
    if not CUENTAS.exists():
        raise SystemExit("No hay cuentas: ejecute primero python scripts/crear_cuentas.py")
    return json.loads(CUENTAS.read_text(encoding="utf-8"))


def iniciar_sesiones(forzar: bool = False) -> list[dict]:
    """Tokens de las cuentas guardadas. Solo renueva los que vencen en menos de 35 minutos."""
    guardados = {}
    if not forzar and TOKENS.exists():
        guardados = {u["correo"]: u for u in json.loads(TOKENS.read_text(encoding="utf-8"))}
    limite = datetime.now(timezone.utc) + timedelta(minutes=35)
    usuarios = []
    with httpx.Client(timeout=30) as cliente:
        for cuenta in leer_cuentas():
            previo = guardados.get(cuenta["correo"])
            if previo and datetime.fromisoformat(previo["vence"]) > limite:
                usuarios.append(previo)
                continue
            r = entrar(cliente, cuenta)
            if r.status_code != 200:
                raise SystemExit(f"{cuenta['correo']}: {motivo(r)}")
            sesion = r.json()
            vence = datetime.now(timezone.utc) + timedelta(seconds=int(sesion["expires_in"]))
            usuarios.append({"correo": cuenta["correo"], "usuario": cuenta["usuario"],
                             "id": sesion["user"]["id"], "token": sesion["access_token"],
                             "vence": vence.isoformat()})
    TOKENS.write_text(json.dumps(usuarios, indent=2), encoding="utf-8")
    return usuarios


def cab(usuario: dict) -> dict:
    return {"Authorization": f"Bearer {usuario['token']}"}


def procesar(cliente: httpx.Client, usuario: dict, datos: bytes, nombre="foto.webp",
             filtro: str | None = "media", **parametros) -> httpx.Response:
    campos = dict(parametros)
    if filtro is not None:
        campos["filtro"] = filtro
    return cliente.post(f"{API}/api/procesamientos", headers=cab(usuario),
                        files={"imagen": (nombre, datos, "image/webp")}, data=campos)


def compose(*argumentos: str) -> str:
    hecho = subprocess.run(COMPOSE + list(argumentos), capture_output=True, text=True,
                           encoding="utf-8", errors="replace", check=True)
    return hecho.stdout


def borrar_procesamientos(cliente: httpx.Client, usuarios: list[dict]) -> int:
    """Borra el historial de las cuentas de prueba para no llenar Storage."""
    def vaciar(usuario: dict) -> int:
        borrados = 0
        while True:
            pagina = cliente.get(f"{API}/api/historial", headers=cab(usuario)).json()
            hechos = 0
            for elemento in pagina.get("elementos", []):
                r = cliente.delete(f"{API}/api/procesamientos/{elemento['id']}", headers=cab(usuario))
                hechos += r.status_code == 204
            borrados += hechos
            if not hechos:
                return borrados

    # Una cuenta por hilo: tras una prueba de carga hay cientos de procesamientos.
    with ThreadPoolExecutor(8) as hilos:
        return sum(hilos.map(vaciar, usuarios))
