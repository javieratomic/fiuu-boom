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
/copy xref.rpgle
/copy arbol.rpgle
/copy cifra.rpgle
/copy tablas.rpgle
/copy codecs.rpgle
/copy jbig2.rpgle
/copy filas.rpgle
/copy jpeg.rpgle
/copy jpx.rpgle
/copy ps.rpgle
/copy primo16.rpgle
/copy pliegue.rpgle
/copy bucle.rpgle
/copy orbita.rpgle
/copy ciclos.rpgle
/copy operadores.rpgle
/copy grafico.rpgle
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
/copy sombra.rpgle
/copy malla.rpgle
/copy mallahilos.rpgle
/copy imagen.rpgle
/copy imagenes.rpgle
/copy directa.rpgle
/copy gigante.rpgle
/copy nombres.rpgle
/copy fuentes.rpgle
/copy letras.rpgle
/copy texto.rpgle
/copy cmaps.rpgle
/copy sinincrustar.rpgle
/copy masa.rpgle
/copy reparto.rpgle
/copy capas.rpgle
/copy tiras.rpgle
/copy losas.rpgle
/copy grupos.rpgle
/copy teselas.rpgle
/copy menudo.rpgle
/copy pagina.rpgle

dcl-s linea char(1) dim(4096);

dcl-proc cuenta;            // escribe lo compuesto en «linea», ya
  di(%addr(linea));
  vacia(*null);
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
  if argc < 5;
    di('uso: fiuuboom FICHERO.pdf LADO_PX PREFIJO PAGINA [PAGINA...]');
    return 2;
  endif;
  di('{"paso":"motor","nombre":"Fiuu-Boom","version":"0.1.0"}');
  vacia(*null);
  lado = aEntero(args(3));
  if lado < 1 or lado > 20000;
    di('{"paso":"abrir","error":"lado no valido"}');
    return 2;
  endif;
  numHilos = cuantosNucleos();
  rpEstrena();
  psPrepara();

  t0 = segundos();
  paginas = abrePdf(args(2));
  t1 = segundos();
  if pError <> *null or paginas < 1;
    compon(%addr(linea) : '{"paso":"abrir","error":"%s"}' : pError);
    cuenta();
    return 1;
  endif;
  compon(%addr(linea) : '{"paso":"abrir","s":%.6f,"paginas":%d}' : t1 - t0 : paginas);
  cuenta();

  for i = 5 to argc;
    n = aEntero(args(i));
    pError = *null;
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
      compon(%addr(linea) : '{"paso":"pagina","n":%d,"error":"%s"}' : n : pError);
    else;
      compon(%addr(linea) : '{"paso":"pagina","n":%d,"s":%.6f,"pt":[%.3f,%.3f],"px":[%d,%d]}'
             : n : t1 - t0 : ptAncho : ptAlto : ancho : alto);
    endif;
    cuenta();
    libera(pImagen);
    pImagen = *null;
  endfor;
  return mal;
end-proc;
