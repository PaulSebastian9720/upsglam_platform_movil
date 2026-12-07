"""Inicia sesión con las cuentas guardadas y deja los tokens en datos/tokens.json.

Uso (desde pruebas-rendimiento/): python scripts/iniciar_sesion.py
No crea ninguna cuenta. Los tokens duran una hora.
"""

import comun

if __name__ == "__main__":
    usuarios = comun.iniciar_sesiones()
    print(f"{len(usuarios)} sesiones disponibles; la primera vence {usuarios[0]['vence'][11:16]} UTC")
