"""Pruebas de la batería con ARENA y numpy, sin ejecutar lectores ni descargar PDF."""
import json
from pathlib import Path
import subprocess
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

import numpy as np

import bateria
import contraste
import regresiones


class Seleccion(unittest.TestCase):
    def test_perfiles_anidados_y_tamano(self):
        with tempfile.TemporaryDirectory() as carpeta, patch.object(bateria, "ARENA", Path(carpeta)):
            ruta = Path(carpeta)
            medir = ruta / "medir"
            medir.mkdir()
            nombres = list(bateria.FIJOS) + [f"caso{i}" for i in range(51 - len(bateria.FIJOS))]
            datos = {"paginas": {n: {} for n in nombres}}
            (medir / "reales_corpus.json").write_text(json.dumps(datos), encoding="utf-8")
            (ruta / "extra.pdf").touch()
            web = {"id": "123", "sha256": "abc"}
            lista = medir / "internet_lista.json"
            lista.write_text(json.dumps({"pdfs": [web]}), encoding="utf-8")
            args = SimpleNamespace(pdfjs=ruta, internet=ruta, semilla=1701)
            previos = {"pdfjs/" + n for n in bateria.FIJOS}
            for args.perfil, args.esperados in zip(bateria.PERFILES, (50, 51, 53)):
                casos = bateria.lote(args)
                self.assertEqual(len(casos), args.esperados)
                actuales = {c[1] for c in casos}
                self.assertLess(previos, actuales)
                previos = actuales
            self.assertTrue({"pdfjs/extra", "web/123"} <= actuales)
            args.esperados = 54
            with self.assertRaisesRegex(ValueError, "se esperaban 54"):
                bateria.lote(args)
            lista.write_text(json.dumps({"pdfs": [web, web]}), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "repetidos"):
                bateria.lote(args)


class Comparacion(unittest.TestCase):
    def test_contraste_adicional_exige_los_dos_votos(self):
        blanco = np.full((32, 32, 3), 255, np.uint8)
        negro = np.zeros_like(blanco)
        jueces = {j: Mock(return_value=blanco) for j in ("mupdf", "poppler")}
        with patch.dict(contraste.JUECES, jueces):
            verifica = regresiones.contraste_adicional
            self.assertIsNone(verifica("ejemplo.pdf", blanco, False))
            self.assertIsNotNone(verifica("ejemplo.pdf", negro, False))
            with patch.object(regresiones.fino, "se_parecen", return_value=False):
                self.assertIn("detalle", verifica("ejemplo.pdf", blanco, True))
            jueces["mupdf"].return_value = negro
            self.assertIsNotNone(verifica("ejemplo.pdf", blanco, False))
            jueces["poppler"].side_effect = TimeoutError("sin voto")
            with self.assertRaises(TimeoutError):
                verifica("ejemplo.pdf", blanco, False)

    def test_fijos_exigen_acierto_incluso_si_fallaba_la_base(self):
        nombre = "pdfjs/" + bateria.FIJOS[0]
        for estado in ("mal", "sin consenso", "detalle", "error", "bien"):
            tabla = bateria.resumen([dict(nombre=nombre, estado=estado, base=estado)])
            self.assertEqual(tabla["fijos_sin_validar"], [] if estado == "bien" else [nombre])

    def test_juez_aislado_que_muere_o_se_agota(self):
        blanco = np.full((16, 16, 3), 255, np.uint8)
        for fallo in (SimpleNamespace(returncode=-5), subprocess.TimeoutExpired("juez", 25)):
            otros = {n: Mock(return_value=blanco) for n in ("mupdf", "poppler")}
            with self.subTest(fallo=fallo), tempfile.TemporaryDirectory() as carpeta, \
                    patch.dict(contraste.JUECES, otros), patch.object(subprocess, "run", side_effect=[fallo]):
                panel = contraste.Panel(Path("prueba.pdf"), 1, 16, Path(carpeta))
                r = panel.resultado(blanco)
                self.assertEqual(r["estado"], "bien")
                self.assertEqual(r["jueces"], ["mupdf", "poppler"])
                self.assertEqual(list(r["fallos"]), ["pdfium"])

    def test_grupo(self):
        with patch.object(contraste.reales, "coinciden", side_effect=lambda a, b: abs(a - b) <= 1):
            grupo = lambda *xs: contraste._grupo({str(i): (x, None) for i, x in enumerate(xs)})
            self.assertEqual(grupo(0, 0, 0), ["0", "1", "2"])
            self.assertEqual(grupo(0, 1, 2), ["0", "1"])  # dos parejas posibles
            self.assertEqual(grupo(0, 3, 3), ["1", "2"])
            self.assertEqual(grupo(0, 3, 6), [])
            self.assertEqual(grupo(0), [])

    def test_mismos_jueces_y_fallos_separados(self):
        blanco = np.full((16, 16, 3), 255, np.uint8)
        negro = np.zeros_like(blanco)
        motores = {j: Mock(return_value=blanco) for j in contraste.JUECES}
        motores["poppler"].side_effect = RuntimeError("no pudo dibujar")
        with patch.dict(contraste.JUECES, motores):
            panel = contraste.Panel(Path("prueba.pdf"), 1, 16, Path("."), detalle=False)
            r = panel.resultado(negro)
            r.update(nombre="prueba", base=panel.juzgar(blanco))
        self.assertEqual((r["estado"], r["base"]), ("mal", "bien"))
        for motor in motores.values():
            motor.assert_called_once()
        tabla = bateria.resumen([r])
        self.assertEqual(tabla["votos"], {"mupdf": 1, "pdfium": 1, "poppler": 0})
        self.assertEqual(tabla["fallos_jueces"]["poppler"], 1)
        self.assertEqual(tabla["consenso"], {"tres": 0, "dos": 1, "sin": 0})

    def test_regresiones(self):
        for base, actual, retrocede in (
            ("bien", "detalle", True), ("bien", "mal", True), ("detalle", "mal", True),
            ("mal", "detalle", False), ("detalle", "detalle", False), ("mal", "mal", False),
            ("bien", "sin consenso", False), ("sin consenso", "mal", False),
            ("sin consenso", "error", True), ("error", "error", False),
        ):
            with self.subTest(base=base, actual=actual):
                self.assertEqual(bateria.retrocede(dict(base=base, estado=actual)), retrocede)
        tabla = bateria.resumen([dict(nombre="a", estado="incompleto"),
                                 dict(nombre="b", estado="sin consenso", base="sin consenso", identico=False, jueces=[])])
        self.assertEqual(tabla["regresiones"], [])
        self.assertEqual(tabla["incompletos"], ["a"])
        self.assertEqual(tabla["cambios_sin_consenso"], ["b"])


if __name__ == "__main__":
    unittest.main()
