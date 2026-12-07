# Historial de bases del Dockerfile

Copia de versiones anteriores del `Dockerfile` del servicio GPU, conservadas como referencia
cuando cambia la tarjeta de la máquina de desarrollo. El `Dockerfile` activo vive en la raíz
de `upsglam_gpu_service/` y siempre apunta a la GPU que se esté usando en ese momento; estas
copias no se usan para compilar nada.

## Dockerfile.mx230-ubuntu24.04

Versión con la base `devel`/`base` de Ubuntu 24.04 activa, usada mientras la máquina de
desarrollo tenía una **NVIDIA GeForce MX230**:

- Arquitectura: Pascal, capacidad de cómputo 6.1.
- CUDA de la imagen: 12.9.1 (CUDA 13 no admite Pascal).
- Base del sistema: `nvidia/cuda:12.9.1-devel-ubuntu24.04` / `nvidia/cuda:12.9.1-base-ubuntu24.04`.
- Python de Ubuntu 24.04: 3.12 nativo, sin PPA.

Se dejó de usar al reemplazar esa máquina por una con **RTX 5050** (Blackwell, capacidad
12.0), que usa en cambio la base de Ubuntu 22.04 (con PPA deadsnakes para Python 3.12).

El compilador de kernels (`src/gpu/compilador.py`) no distingue entre estas GPU: usa NVRTC y
recibe la capacidad de cómputo en tiempo de ejecución
(`motor.py`: `compilar_ptx(self.dispositivo.compute_capability())`), así que el mismo código
compila para la MX230 o para la RTX 5050 sin cambios.
