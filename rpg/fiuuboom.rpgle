**FREE
// Fiuu-Boom: lector de PDF en RPG IV para PDF Arena.
//   fiuuboom FICHERO.pdf LADO_PX PREFIJO PAGINA [PAGINA...]
ctl-opt main(main);

/copy base.rpgle
/copy sistema_$SO.rpgle
/copy flate.rpgle
/copy flatepar.rpgle
/copy inflahilos.rpgle
/copy infla.rpgle
/copy pdf.rpgle
/copy filtros.rpgle
/copy brotlidic.rpgle
/copy brotli.rpgle
/copy xref.rpgle
/copy arbol.rpgle
/copy cifra.rpgle
/copy tablas.rpgle
/copy codecs.rpgle
/copy jbig2.rpgle
/copy filas.rpgle
/copy jpeg.rpgle
/copy jpegpar.rpgle
/copy jpx.rpgle
/copy ps.rpgle
/copy suelto.rpgle
/copy trozos.rpgle
/copy primo16.rpgle
/copy pliegue.rpgle
/copy pasos_$SO.rpgle
/copy bucle.rpgle
/copy orbita.rpgle
/copy ciclos.rpgle
/copy operadores.rpgle
/copy grafico.rpgle
/copy aplaza.rpgle
/copy raster.rpgle
/copy finas.rpgle
/copy recortes.rpgle
/copy guiones.rpgle
/copy lienzo.rpgle
/copy pinta.rpgle
/copy tintas.rpgle
/copy camino.rpgle
/copy tandas.rpgle
/copy color.rpgle
/copy icc.rpgle
/copy grafica.rpgle
/copy metal_$SO.rpgle
/copy sombra.rpgle
/copy malla.rpgle
/copy mallahilos.rpgle
/copy imagen.rpgle
/copy imagenes.rpgle
/copy directa.rpgle
/copy rendijas.rpgle
/copy gigante.rpgle
/copy nombres.rpgle
/copy fuentes.rpgle
/copy pistas.rpgle
/copy letras.rpgle
/copy texto.rpgle
/copy objtexto.rpgle
/copy cmaps.rpgle
/copy sinincrustar.rpgle
/copy masa.rpgle
/copy reparto.rpgle
/copy cola.rpgle
/copy capas.rpgle
/copy tiras.rpgle
/copy losas.rpgle
/copy celdilla.rpgle
/copy grupos.rpgle
/copy puntos.rpgle
/copy teselas.rpgle
/copy menudo.rpgle
/copy sinap.rpgle
/copy enlinea.rpgle
/copy pagina.rpgle
/copy rvlinux.rpgle

dcl-s linea char(1) dim(4096);

dcl-proc cuenta;            // escribe lo compuesto en «linea», ya
  di(%addr(linea));
  vacia(*null);
end-proc;

dcl-proc sinVirgulilla;      // el error, sin la marca de los que se perdonan
  dcl-pi *n pointer;
    p pointer value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  if p <> *null;
    if b(1) = 126;
      return p + 1;
    endif;
  endif;
  return p;
end-proc;

dcl-proc grabaPpm;
  dcl-pi *n ind;
    prefijo pointer value;
    n       int(10) value;
  end-pi;
  dcl-s fich pointer;
  dcl-s tam  int(20);
  dcl-s cab  int(10);
  dcl-s bien ind;
  compon(%addr(linea) : '%.3000s_p%d.ppm' : prefijo : n);
  fich = abreFich(%addr(linea) : 'wb');
  if fich = *null;
    return *off;
  endif;
  cab = compon(%addr(linea) : 'P6 %d %d 255 ' : ancho : alto);
  tam = ancho;
  tam = tam * alto * 3;
  bien = grabaFich(%addr(linea) : 1 : cab : fich) = cab and grabaFich(pImagen : 1 : tam : fich) = tam;
  return cierraFich(fich) = 0 and bien;
end-proc;

// Un PDF hecho con mala idea puede pedir mas trabajo del que cabe en la vida de nadie (formularios que se usan diez veces
// dentro de otros que se usan diez veces...). Un hilo que duerme mira el reloj, y si se tarda demasiado acaba con un error.
// Tiene que haber trabajado de verdad: en una maquina muy cargada se espera lo que haga falta.
dcl-c VG_RELOJ 35.0;
dcl-c VG_CPU   15.0;
dcl-s vgDesde float(8);
dcl-s vgCpu   float(8);
dcl-s vgPag   int(10);       // la pagina que se dibuja, o 0 al abrir
dcl-s vgCierre int(20) dim(16);      // de los tres

dcl-proc vgEmpieza;
  dcl-pi *n;
    pag   int(10) value;
    desde float(8) value;
    cpu   float(8) value;
  end-pi;
  cierreEcha(%addr(vgCierre));
  vgDesde = desde;
  vgCpu = cpu;
  vgPag = pag;
  cierreQuita(%addr(vgCierre));
end-proc;

dcl-proc vigia;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s aviso char(1) dim(200);
  dow *on;
    duerme(500000);
    cierreEcha(%addr(vgCierre));
    if segundos() - vgDesde > VG_RELOJ and segundosCpu() - vgCpu > VG_CPU;
      if vgPag = 0;
        di('{"paso":"abrir","error":"se tarda demasiado"}');
      else;
        compon(%addr(aviso) : '{"paso":"pagina","n":%d,"error":"se tarda demasiado"}' : vgPag);
        di(%addr(aviso));
      endif;
      vacia(*null);
      acaba(1);
    endif;
    cierreQuita(%addr(vgCierre));
  enddo;
  return *null;
end-proc;

dcl-proc main;
  dcl-pi *n int(10);
    argc int(10) value;
    argv pointer value;
  end-pi;
  dcl-s args    pointer dim(1) based(argv);
  dcl-s t0      float(8);
  dcl-s t1      float(8);
  dcl-s paginas int(10);
  dcl-s lado    int(10);
  dcl-s i       int(10);
  dcl-s n       int(10);
  dcl-s mal     int(10) inz(0);
  dcl-s id      int(20);
  if argc >= 2 and (rvCompara(args(2) : '--linux') = 0 or rvCompara(args(2) : '--linux-ventana') = 0);
    return rvLinux(argc : argv);
  endif;
  if argc < 5;
    di('uso: fiuuboom FICHERO.pdf LADO_PX PREFIJO PAGINA [PAGINA...]');
    return 2;
  endif;
  di('{"paso":"motor","nombre":"Fiuu-Boom","version":"0.12.0-dev"}');
  vacia(*null);
  lado = aEntero(args(3));
  if lado < 1 or lado > 20000;
    di('{"paso":"abrir","error":"lado no valido"}');
    return 2;
  endif;
  t0 = segundos();                       // preparar las tablas y los hilos cuenta en el tiempo de abrir
  numHilos = cuantosNucleos();
  rpEstrena();
  fzPrepara();
  piPrepara();
  psPrepara();
  cierreInicia(%addr(vgCierre) : *null);
  vgEmpieza(0 : t0 : 0);
  hiloCrear(%addr(id) : %paddr(vigia) : *null);

  cuadrillaCrea(%min(numHilos : MAXREPARTO) - 1);
  paginas = abrePdf(args(2));
  t1 = segundos();
  if pError <> *null or paginas < 1;
    pError = sinVirgulilla(pError);
    compon(%addr(linea) : '{"paso":"abrir","error":"%s"}' : pError);
    cuenta();
    return 1;
  endif;
  compon(%addr(linea) : '{"paso":"abrir","s":%.6f,"paginas":%d}' : t1 - t0 : paginas);
  cuenta();

  for i = 5 to argc;
    n = aEntero(args(i));
    pError = *null;
    pAviso = *null;
    if i > 5;
      vgEmpieza(n : segundos() : segundosCpu());
    else;
      vgEmpieza(n : vgDesde : vgCpu);    // el de la primera se cuenta desde abrir
    endif;
    t0 = segundos();
    if n < 1 or n > paginas;
      falla('esa pagina no existe');
    else;
      dibuja(n : lado);
    endif;
    t1 = segundos();
    if pError = *null;
      if not grabaPpm(args(4) : n);
        falla('no se puede escribir el PPM');
      endif;
    endif;
    if pError <> *null;
      mal = 1;
      pError = sinVirgulilla(pError);
      compon(%addr(linea) : '{"paso":"pagina","n":%d,"error":"%s"}' : n : pError);
    else;
      compon(%addr(linea) : '{"paso":"pagina","n":%d,"s":%.6f,"pt":[%.3f,%.3f],"px":[%d,%d]'
             : n : t1 - t0 : ptAncho : ptAlto : ancho : alto);
      if pAviso <> *null;
        compon(%addr(linea) + largoC(%addr(linea)) : ',"aviso":"%s"' : pAviso);
      endif;
      compon(%addr(linea) + largoC(%addr(linea)) : '}');
    endif;
    cuenta();
    pImagen = *null;
  endfor;
  if grHubo;
    vacia(*null);
    acaba(mal);              // la grafica puede seguir a lo suyo: no se la espera
  endif;
  return mal;
end-proc;
