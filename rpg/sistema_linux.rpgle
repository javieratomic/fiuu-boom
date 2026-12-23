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

dcl-c ES_ARM 1;              // elige entre dos formas de escribir la misma cuenta (primo16, orbita)
dcl-c RELOJ_CPU 2;          // CLOCK_PROCESS_CPUTIME_ID
