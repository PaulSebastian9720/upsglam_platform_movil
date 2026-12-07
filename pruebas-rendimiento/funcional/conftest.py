"""Preparación de las pruebas funcionales y registro de la evidencia.

Cada prueba anota entrada, pasos, resultado esperado y resultado obtenido (lo que pide el
enunciado). Al terminar se escriben resultados/funcional_<fecha>/evidencia.json y evidencia.md.
"""

import json
import sys
from datetime import datetime
from pathlib import Path

import httpx
import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
import comun  # noqa: E402

EVIDENCIA: list[dict] = []
ESTADOS: dict[str, str] = {}


@pytest.fixture(scope="session")
def usuarios():
    cuentas = comun.iniciar_sesiones()
    yield cuentas
    with httpx.Client(timeout=60) as c:
        comun.borrar_procesamientos(c, cuentas[:2])


@pytest.fixture(scope="session")
def cliente():
    with httpx.Client(timeout=180) as c:
        yield c


@pytest.fixture
def evidencia(request):
    def anotar(prueba, entrada, pasos, esperado, obtenido):
        EVIDENCIA.append({"nodo": request.node.nodeid, "prueba": prueba, "entrada": entrada,
                          "pasos": pasos, "esperado": esperado, "obtenido": obtenido,
                          "fecha": datetime.now().isoformat(timespec="seconds")})
    return anotar


def pytest_runtest_logreport(report):
    if report.when == "call" or report.outcome != "passed":
        ESTADOS[report.nodeid] = report.outcome


def pytest_sessionfinish(session):
    if not EVIDENCIA:
        return
    carpeta = comun.RAIZ / "resultados" / f"funcional_{datetime.now():%Y-%m-%d_%H%M}"
    carpeta.mkdir(parents=True, exist_ok=True)
    for fila in EVIDENCIA:
        fila["resultado"] = ESTADOS.get(fila["nodo"], "sin resultado")
    (carpeta / "evidencia.json").write_text(
        json.dumps(EVIDENCIA, indent=2, ensure_ascii=False), encoding="utf-8")
    columnas = ["prueba", "entrada", "pasos", "esperado", "obtenido", "resultado"]
    lineas = ["# Validación funcional", "", "| " + " | ".join(c.capitalize() for c in columnas) + " |",
              "|" + "---|" * len(columnas)]
    for fila in EVIDENCIA:
        lineas.append("| " + " | ".join(str(fila[c]).replace("|", "/").replace("\n", " ")
                                       for c in columnas) + " |")
    (carpeta / "evidencia.md").write_text("\n".join(lineas) + "\n", encoding="utf-8")
