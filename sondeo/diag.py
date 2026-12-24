"""diag.py DESTINO [dice] [frena] [sin] [roto] : copia rpg/ y la cambia para probar"""
import shutil, sys, os
d = sys.argv[1]; q = sys.argv[2:]
shutil.rmtree(d, ignore_errors=True); os.makedirs(d)
shutil.copytree("rpg", d + "/rpg"); shutil.copy("rpgc.py", d); shutil.copy("compila.sh", d)
def cambia(f, *pares):
    p = f"{d}/rpg/{f}"; s = open(p, encoding="utf8").read()
    for a, b in pares:
        assert s.count(a) == 1, (f, s.count(a), a)
        s = s.replace(a, b)
    open(p, "w", encoding="utf8", newline="").write(s)
if "sin" in q: cambia("metal_macos.rpgle", ("dcl-c HAY_GRAFICA 1;", "dcl-c HAY_GRAFICA 0;"))
if "roto" in q: cambia("metal_macos.rpgle", ("'MTLCreateSystemDefaultDevice'", "'MTLCreateNoExiste'"))
if "falla" in q: cambia("metal_macos.rpgle", (") = 4;      // MTL", ") = 99;      // MTL"))
if "cuelga" in q: cambia("grafica.rpgle", ("    bien = gpEspera(toca) and bien;", "    dow n < 0 or n >= 0;\n      duerme(100000);\n    enddo;"))
if "frena" in q: cambia("sombra.rpgle", ("    if base >= numPix;\n      leave;\n    endif;\n    nT = 0;", "    if base >= numPix;\n      leave;\n    endif;\n    if grVive;\n      duerme(400000);\n    endif;\n    nT = 0;"))
if "dice" in q:
    cambia("grafica.rpgle",
      ("dcl-c GR_CABEZA 8192;", """dcl-c GR_CABEZA 8192;
dcl-s dcT0 float(8);
dcl-s dcN  int(20);
dcl-proc dcDi;
  dcl-pi *n;
    t pointer value;
    n int(20) value;
  end-pi;
  dcl-s b char(1) dim(200);
  compon(%addr(b) : '# %.4f %s %lld' : segundos() - dcT0 : t : n);
  di(%addr(b));
end-proc;"""),
      ("  bien = gpAbre();\n", "  bien = gpAbre();\n  dcDi('abierta' : %si(bien : 1 : 0));\n"),
      ("    bien = grTablas();\n", "    bien = grTablas();\n    dcDi('tablas' : %si(bien : 1 : 0));\n"),
      ("    bien = gpEspera(toca) and bien;\n", "    bien = gpEspera(toca) and bien;\n    dcDi('vuelve' : grCuan(toca));\n"),
      ("      bien = grDespues(grBase(toca) : n : gpPixeles(toca) : pV);\n", "      bien = grDespues(grBase(toca) : n : gpPixeles(toca) : pV);\n      dcN += n;\n      dcDi('pasado' : n);\n"),
      ("          bien = gpManda(sig : n);\n", "          bien = gpManda(sig : n);\n          dcDi('manda' : n);\n"))
    cambia("metal_macos.rpgle", *[(a, a + f"  dcDi('{n}' : 0);\n") for a, n in [
      ("  gpDev = gpAparato();\n", "aparato"), ("  gpCola = gp0(gpDev : gpMsg('newCommandQueue'));\n", "cola"),
      ("  gpSinNada();                          // lo que Metal deje a medias se suelta al acabar el proceso\n", "bibliotecas"),
      ("  p = gp3(gpDev : gpMsg('newLibraryWithSource:options:error:') : cad : *null : *null);\n", "programa"),
      ("  gpObra = gp2(gpDev : gpMsg('newComputePipelineStateWithFunction:error:') : p : *null);\n", "obra")]])
    cambia("sombra.rpgle", ("  datos = leeStream(shFn : tam);\n  if datos = *null;", "  dcT0 = segundos();\n  datos = leeStream(shFn : tam);\n  dcDi('inflado' : tam);\n  if datos = *null;"),
      ("  tablaPrepara();\n  grLanza();\n", "  tablaPrepara();\n  dcDi('listo' : nRondas);\n  grLanza();\n"),
      ("  grAcaba();\n  libera(pTaCol);", "  grAcaba();\n  dcDi('fin; pixeles de la grafica' : dcN);\n  libera(pTaCol);"))
