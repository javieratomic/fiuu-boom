import unittest
from unittest.mock import patch

import numpy as np

from comparar_versiones import controles, medir, reproducida


class Comparacion(unittest.TestCase):
    def simular(self, base, rama, testigo=None):
        orden = []
        veces = {"base": 0, "rama": 0}

        def pasada(cmd, pdf, lado, pag, pre, dato):
            nombre, = cmd
            orden.append(nombre)
            lista = base if nombre == "base" else rama
            i = veces[nombre]
            veces[nombre] += 1
            color = lista[min(i, len(lista) - 1)]
            img = np.array(color, dtype=np.uint8).reshape(1, -1, 3)
            # El calentamiento y los controles adicionales no cuentan en las medianas.
            s = 1 if i in (1, 2) else 7
            dato.update(abrir=0, pagina=s, total=s, proceso=s)
            return s, s, img

        with patch("comparar.pasada", side_effect=pasada):
            caso = medir({"base": "base", "rama": "rama"}, "", "prueba", 1, 2, 42, 2, testigo)
        self.assertEqual(orden[:6], ["rama", "base", "base", "rama", "rama", "base"])
        self.assertEqual(orden[6:], ["base"] * caso["controles"])
        self.assertEqual(caso["medianas"]["total"], {"base": 1, "rama": 1})
        return caso

    def test_estable(self):
        a = [(0, 0, 0)]
        caso = self.simular(a, a)
        self.assertTrue(caso["iguales"])
        self.assertEqual(caso["controles"], 0)

    def test_cambio_de_un_nivel_falla_incluso_en_calentamiento(self):
        caso = self.simular([(0, 0, 0)], [(1, 0, 0), (0, 0, 0)])
        self.assertFalse(caso["rgb"]["valido"])
        self.assertEqual(caso["rgb"]["fuera"], 1)

    def test_solo_vale_el_mismo_canal_y_pixel(self):
        base = [(4, 4, 4, 4, 4, 4), (5, 4, 4, 4, 4, 4)]
        for color in [(4, 5, 4, 4, 4, 4), (4, 4, 4, 5, 4, 4)]:
            self.assertFalse(self.simular(base, [color])["rgb"]["valido"])

    def test_variacion_preexistente_en_la_base(self):
        caso = self.simular([(12, 0, 0)] * 3 + [(13, 0, 0)], [(13, 0, 0), (12, 0, 0)])
        self.assertEqual(caso["controles"], 1)
        self.assertFalse(caso["iguales"])
        self.assertTrue(caso["rgb"]["valido"])
        self.assertEqual(caso["rgb"]["canales_base"], 1)

    def test_no_interpolar_un_rango_grande(self):
        caso = self.simular([(10, 0, 0), (12, 0, 0)], [(11, 0, 0)])
        self.assertFalse(caso["rgb"]["valido"])

    def test_testigo_obligatorio(self):
        with self.assertRaisesRegex(RuntimeError, "mal trazo"):
            self.simular([(0, 0, 0)], [(0, 0, 0)], lambda img, semilla: "mal trazo")

    def test_control_historico_solo_para_imagenes_completas(self):
        rgb = {"valido": False, "salto_base": 1, "salto_conjunto": 1}
        huellas = {"base": ["a", "b"], "rama": ["b", "c"]}
        self.assertTrue(reproducida(rgb, huellas, {"a", "c"}))
        self.assertFalse(reproducida(rgb, huellas, {"a", "x"}))
        self.assertFalse(reproducida(rgb, huellas, {"c"}))
        self.assertFalse(reproducida(dict(rgb, salto_base=2), huellas, {"a", "c"}))
        self.assertFalse(reproducida(dict(rgb, salto_conjunto=2), huellas, {"a", "c"}))
        self.assertFalse(reproducida(dict(rgb, salto_base=0), huellas, {"a", "c"}))
        self.assertFalse(reproducida(rgb, dict(huellas, rama=["c"]), {"a", "c"}))

    @patch.dict("os.environ", {"BASE": "v", "ARENA_COMMIT": "r"})
    def test_no_mezclar_equipos_ni_versiones(self):
        import json
        from unittest.mock import Mock

        datos = dict(equipo="a", cpu="b", nucleos=2, semilla=4, lado=10)
        archivo = Mock()
        registro = dict(base="v", arena="r", muestras=[dict(datos, huellas={"pdf:1": ["x", "y"]})])
        archivo.read_text.return_value = json.dumps(registro)
        self.assertEqual(controles(archivo, datos), {"pdf:1": {"x", "y"}})
        for campo in datos:
            self.assertEqual(controles(archivo, dict(datos, **{campo: None})), {})
        for version in ("base", "arena"):
            archivo.read_text.return_value = json.dumps(dict(registro, **{version: "otra"}))
            self.assertEqual(controles(archivo, datos), {})


if __name__ == "__main__":
    unittest.main()
