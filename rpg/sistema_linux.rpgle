**FREE
dcl-c MAPAMIN   4194304;       // los ficheros mas pequenos se leen y ya esta
dcl-c MAPAEXTRA 17179869184;
dcl-c MP_ANONIMO 16418;        // MAP_PRIVATE + MAP_ANON + MAP_NORESERVE
/copy mapa_posix.rpgle

dcl-pr sysconf int(20) extproc('sysconf');
  cual int(10) value;
end-pr;
dcl-proc cuantosNucleos;
  dcl-pi *n int(10);
  end-pi;
  return sysconf(84);   // _SC_NPROCESSORS_ONLN en Linux
end-proc;

// Devuelve al sistema lo que sobra detras de los n primeros bytes de p, que salio de reserva()
dcl-proc sueltaSobra;
  dcl-pi *n pointer;
    p pointer value;
    n int(20) value;
  end-pi;
  dcl-s q pointer;
  q = amplia(p : n);
  return %si(q = *null : p : q);
end-proc;

// Fuente del sistema (Liberation, con las medidas de Arial, Times y Courier) para una familia (1 Arial,
// 2 Times, 3 Courier) y un estilo (0, 1 negrita, 2 cursiva, 3 las dos)
dcl-proc rutaFuente;
  dcl-pi *n pointer;
    familia int(10) value;
    estilo  int(10) value;
  end-pi;
  dcl-s r pointer dim(12);
  r(1) = '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf';
  r(2) = '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf';
  r(3) = '/usr/share/fonts/truetype/liberation/LiberationSans-Italic.ttf';
  r(4) = '/usr/share/fonts/truetype/liberation/LiberationSans-BoldItalic.ttf';
  r(5) = '/usr/share/fonts/truetype/liberation/LiberationSerif-Regular.ttf';
  r(6) = '/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf';
  r(7) = '/usr/share/fonts/truetype/liberation/LiberationSerif-Italic.ttf';
  r(8) = '/usr/share/fonts/truetype/liberation/LiberationSerif-BoldItalic.ttf';
  r(9) = '/usr/share/fonts/truetype/liberation/LiberationMono-Regular.ttf';
  r(10) = '/usr/share/fonts/truetype/liberation/LiberationMono-Bold.ttf';
  r(11) = '/usr/share/fonts/truetype/liberation/LiberationMono-Italic.ttf';
  r(12) = '/usr/share/fonts/truetype/liberation/LiberationMono-BoldItalic.ttf';
  return r((familia - 1) * 4 + estilo + 1);
end-proc;

// La Times de Linotype, con sus cuatro estilos en una coleccion; *null si el sistema no la trae
dcl-proc rutaTimes;
  dcl-pi *n pointer;
  end-pi;
  return *null;
end-proc;

// Fuente china, japonesa o coreana: candidata vez (desde 1) de una coleccion (1 GB1, 2 CNS1, 3 Japan1, 4 Korea1)
dcl-proc rutaCjk;
  dcl-pi *n pointer;
    col   int(10) value;
    serif ind value;
    negra ind value;
    vez   int(10) value;
  end-pi;
  if serif;
    if vez = 1;
      return '/usr/share/fonts/opentype/noto/NotoSerifCJK-Regular.ttc';
    endif;
    if vez = 2;
      return '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc';
    endif;
    if vez = 3;
      return '/usr/share/fonts/truetype/droid/DroidSansFallbackFull.ttf';
    endif;
    if vez = 4;
      return '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc';
    endif;
    return *null;
  endif;
  if vez = 1;
    return '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc';
  endif;
  if vez = 2;
    return '/usr/share/fonts/truetype/droid/DroidSansFallbackFull.ttf';
  endif;
  if vez = 3;
    return '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc';
  endif;
  return *null;
end-proc;

// Fuente de simbolos: 1 Symbol, 2 ZapfDingbats, 3 Wingdings, 4 Webdings. La primera (vez = 1) es la propia; las demas, por Unicode
dcl-proc rutaSimbolos;
  dcl-pi *n pointer;
    clase int(10) value;
    vez   int(10) value;
  end-pi;
  if clase = 1;
    if vez = 2;
      return '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';
    endif;
  endif;
  if clase = 2;
    if vez = 2;
      return '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';
    endif;
    if vez = 3;
      return '/usr/share/fonts/truetype/noto/NotoSansSymbols2-Regular.ttf';
    endif;
  endif;
  return *null;
end-proc;

// Familias corrientes: 1 Georgia, 2 Verdana, 3 Trebuchet, 4 Impact, 5 Arial Black, 6 Arial Narrow, 7 Comic Sans, 8 Tahoma.
// *null si no la hay; el estilo, como en rutaFuente
dcl-proc rutaFamilia;
  dcl-pi *n pointer;
    k      int(10) value;
    estilo int(10) value;
  end-pi;
  return *null;
end-proc;

dcl-c ES_ARM 1;              // elige entre dos formas de escribir la misma cuenta (primo16, orbita)
dcl-c RELOJ_CPU 2;          // CLOCK_PROCESS_CPUTIME_ID
dcl-c PILAHILO 8388608;      // pila de cada hilo
