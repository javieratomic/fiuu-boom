**FREE
dcl-c MAPAMIN   4194304;       // los ficheros mas pequenos se leen y ya esta
dcl-c MAPAEXTRA 17179869184;
dcl-c MP_ANONIMO 4162;        // MAP_PRIVATE + MAP_ANON + MAP_NORESERVE
/copy mapa_posix.rpgle

dcl-pr sysconf int(20) extproc('sysconf');
  cual int(10) value;
end-pr;
dcl-proc cuantosNucleos;
  dcl-pi *n int(10);
  end-pi;
  return sysconf(58);   // _SC_NPROCESSORS_ONLN en macOS
end-proc;

// Fuente del sistema para una familia (1 Arial, 2 Times, 3 Courier) y un estilo (0, 1 negrita, 2 cursiva, 3 las dos)
dcl-proc rutaFuente;
  dcl-pi *n pointer;
    familia int(10) value;
    estilo  int(10) value;
  end-pi;
  dcl-s r pointer dim(12);
  r(1) = '/System/Library/Fonts/Supplemental/Arial.ttf';
  r(2) = '/System/Library/Fonts/Supplemental/Arial Bold.ttf';
  r(3) = '/System/Library/Fonts/Supplemental/Arial Italic.ttf';
  r(4) = '/System/Library/Fonts/Supplemental/Arial Bold Italic.ttf';
  r(5) = '/System/Library/Fonts/Supplemental/Times New Roman.ttf';
  r(6) = '/System/Library/Fonts/Supplemental/Times New Roman Bold.ttf';
  r(7) = '/System/Library/Fonts/Supplemental/Times New Roman Italic.ttf';
  r(8) = '/System/Library/Fonts/Supplemental/Times New Roman Bold Italic.ttf';
  r(9) = '/System/Library/Fonts/Supplemental/Courier New.ttf';
  r(10) = '/System/Library/Fonts/Supplemental/Courier New Bold.ttf';
  r(11) = '/System/Library/Fonts/Supplemental/Courier New Italic.ttf';
  r(12) = '/System/Library/Fonts/Supplemental/Courier New Bold Italic.ttf';
  return r((familia - 1) * 4 + estilo + 1);
end-proc;

dcl-c ES_ARM 1;              // elige entre dos formas de escribir la misma cuenta (primo16, orbita)
dcl-c RELOJ_CPU 12;          // CLOCK_PROCESS_CPUTIME_ID
