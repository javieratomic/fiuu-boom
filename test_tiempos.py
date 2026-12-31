"""Criterio de repetición de medidas de propios(), sin compilar ni ejecutar el lector."""
import io
import math
import os
import sys
import unittest
from contextlib import redirect_stdout
from types import SimpleNamespace
from unittest.mock import patch

import numpy as np

import comparar
import sencillos as s


class Tiempos(unittest.TestCase):
    def medir(self, *valores, divisor=4):
        datos = iter(valores)

        def simula(ve):
            self.assertTrue(ve)
            k = next(datos)
            if isinstance(k, Exception):
                raise k
            return k

        salida = io.StringIO()
        with patch.object(s, "PRESTADA", divisor), redirect_stdout(salida):
            resultado = s.cociente_breve(simula, 3, True)
        self.assertEqual(list(datos), [])
        return resultado, salida.getvalue()

    def test_sin_repetir_fuera_de_ci_o_lejos_del_tope(self):
        self.assertEqual(self.medir(4, divisor=1), (4, ""))
        self.assertEqual(self.medir(8), (2, ""))

    def test_mediana_con_las_tres_pasadas_y_el_mismo_tope(self):
        k, salida = self.medir(16, 8, 12)
        self.assertEqual(k, 3)
        self.assertIn("[4.0, 2.0, 3.0]", salida)
        self.assertGreater(self.medir(11, 16, 20)[0], 3)

    def test_un_fallo_no_se_descarta_como_ruido(self):
        for fallo in (s.SinPagina("sin dibujo"), math.inf, math.nan):
            for previas in ((), (16,), (16, 8)):
                with self.subTest(fallo=fallo, previas=previas):
                    self.assertEqual(self.medir(*previas, fallo)[0], math.inf)


class Comparacion(unittest.TestCase):
    def test_fallo_en_pasada_intermedia(self):
        base = np.zeros((2, 2, 3), dtype=np.uint8)
        arena = SimpleNamespace(TESTIGOS={}, CON_UMBRAL_REF={"dibujo"}, UMBRALES_REF={}, UMBRAL_REF=4)
        generador = SimpleNamespace(lado_de=lambda semilla: 2)
        datos = [(1., 1., base), (1., 1., base + 10), (1., 1., base)]
        salida = io.StringIO()
        with patch.dict(sys.modules, arena=arena, generar=generador), patch.dict(os.environ, SIN_REF=""), \
                patch.object(sys, "argv", ["comparar.py", "dibujo", "1", "3", "lector=lector"]), \
                patch.object(comparar.mo, "MON", comparar.p.TMP), patch.object(comparar.mo, "LADO", 2), \
                patch.object(comparar.mo, "respuesta", return_value=base), patch.object(comparar.subprocess, "run"), \
                patch.object(comparar, "pasada", side_effect=datos), redirect_stdout(salida), \
                self.assertRaises(SystemExit) as fin:
            comparar.main()
        self.assertEqual(fin.exception.code, 1)
        self.assertIn("diferencia 10.00", salida.getvalue())


if __name__ == "__main__":
    unittest.main()
