"""Crea las cuentas de prueba UNA sola vez y las guarda en datos/cuentas.json.

Uso (desde pruebas-rendimiento/): python scripts/crear_cuentas.py
Se puede repetir sin riesgo: las cuentas que ya están en el archivo no se vuelven a crear.
Necesita SUPABASE_URL y SUPABASE_PUBLISHABLE_KEY en .env. La contraseña se genera sola
la primera vez (o se toma de PRUEBA_CLAVE, si está definida).
"""

import json
import os
import secrets
import string

import httpx

import comun

PRIMERA, CANTIDAD = 3, 48  # tester3 a tester50


def main() -> None:
    cuentas = comun.leer_cuentas() if comun.CUENTAS.exists() else []
    existentes = {c["correo"] for c in cuentas}
    # Se reutiliza la contraseña de la última cuenta guardada: si un intento anterior quedó a medias,
    # la cuenta que alcanzó a crearse tiene esa misma contraseña.
    clave = (cuentas[-1]["clave"] if cuentas else os.environ.get("PRUEBA_CLAVE")) or "Aa1!" + "".join(
        secrets.choice(string.ascii_letters + string.digits) for _ in range(16))
    nuevas = 0
    with httpx.Client(timeout=30) as cliente:
        for i in range(PRIMERA, PRIMERA + CANTIDAD):
            correo = f"tester{i}@example.com"
            if correo in existentes:
                continue
            cuenta = {"correo": correo, "usuario": f"tester{i:02d}", "clave": clave}
            if comun.entrar(cliente, cuenta).status_code != 200:
                alta = comun.auth(cliente, "signup", {
                    "email": correo, "password": clave,
                    "data": {"usuario": cuenta["usuario"], "nombre": f"Tester {i:02d}"}})
                if comun.entrar(cliente, cuenta).status_code != 200:
                    raise SystemExit(f"No se pudo crear {correo}: alta {comun.motivo(alta)}")
            cuentas.append(cuenta)
            comun.CUENTAS.write_text(json.dumps(cuentas, indent=2), encoding="utf-8")
            nuevas += 1
    print(f"{len(cuentas)} cuentas en datos/cuentas.json ({nuevas} añadidas ahora)")


if __name__ == "__main__":
    main()
