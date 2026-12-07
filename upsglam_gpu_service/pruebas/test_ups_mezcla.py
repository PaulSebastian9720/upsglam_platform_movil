"""Regla de mezcla del filtro UPS en una imagen de tres píxeles.

    .venv/bin/python -m pytest pruebas/test_ups_mezcla.py

Regla (docs/backend/servicio-gpu/filtros.md, §3 UPS; kernel colorear_ups en src/gpu/kernels.py):
el gris del píxel elige el fondo entre el azul #013871 (oscuro) y el amarillo #FFC72C (claro);
los bordes de Sobel pintan encima el color contrario al fondo, con peso min(sobel / 255 * fuerza, 1)
y fuerza 0,4.
"""

import sys
from pathlib import Path

import numpy as np
import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "src"))

import filtros  # noqa: E402
from utils import imagen as util_imagen  # noqa: E402
from gpu.motor import MotorGpu  # noqa: E402
from modelos import Medidas  # noqa: E402

AZUL = np.array([1, 56, 113], dtype=np.float64)        # #013871
AMARILLO = np.array([255, 199, 44], dtype=np.float64)  # #FFC72C
OSCURO = AZUL.astype(np.uint8)
CLARO = AMARILLO.astype(np.uint8)
# Píxel de borde: la mezcla de 0,4 entre el oscuro y el claro.
BORDE = np.rint(AZUL + 0.4 * (AMARILLO - AZUL)).astype(np.uint8)


@pytest.fixture(scope="module")
def gpu():
    motor = MotorGpu()
    yield motor
    motor.cerrar()


def sobel_ambas(gris):
    # Sobel con bordes repetidos, como clamp() en el kernel sobel.
    g = gris.astype(np.float64)
    p = np.pad(g, 1, mode="edge")
    gx = (p[:-2, 2:] + 2 * p[1:-1, 2:] + p[2:, 2:]) - (p[:-2, :-2] + 2 * p[1:-1, :-2] + p[2:, :-2])
    gy = (p[2:, :-2] + 2 * p[2:, 1:-1] + p[2:, 2:]) - (p[:-2, :-2] + 2 * p[:-2, 1:-1] + p[:-2, 2:])
    return np.sqrt(gx ** 2 + gy ** 2)


def esperado_ups(imagen):
    gris = util_imagen.a_gris(imagen)
    t = gris.astype(np.float64)[..., None] / 255
    peso = np.minimum(sobel_ambas(gris)[..., None] / 255 * filtros.FUERZA_BORDES_UPS, 1)
    fondo = AZUL + t * (AMARILLO - AZUL)
    borde = np.where(t < 0.5, AMARILLO, AZUL)
    return np.clip(np.rint(fondo + peso * (borde - fondo)), 0, 255).astype(np.uint8)


def test_mezcla_oscuro_borde_claro(gpu):
    imagen = np.array([[OSCURO, BORDE, CLARO]], dtype=np.uint8)  # 1 fila x 3 píxeles
    salida = filtros.aplicar(filtros.Pasos(gpu), "ups", imagen, {}, Medidas())
    esperado = esperado_ups(imagen)
    assert salida.shape == esperado.shape, f"forma {salida.shape} != {esperado.shape}"
    diferencia = int(np.abs(salida.astype(int) - esperado.astype(int)).max())
    assert diferencia <= 1, f"dif. máx {diferencia}: salida {salida.tolist()}, esperado {esperado.tolist()}"
