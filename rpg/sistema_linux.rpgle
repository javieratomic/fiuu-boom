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
  dcl-s r pointer dim(8);
  dcl-s i int(10);
  for i = 1 to 8;
    r(i) = *null;
  endfor;
  if serif and negra;
    r(1) = '/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc';
    r(2) = '/usr/share/fonts/opentype/noto/NotoSerifCJK-Regular.ttc';
    r(3) = '/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc';
    r(4) = '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc';
    r(5) = '/usr/share/fonts/truetype/droid/DroidSansFallbackFull.ttf';
    r(6) = '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc';
  elseif serif;
    r(1) = '/usr/share/fonts/opentype/noto/NotoSerifCJK-Regular.ttc';
    r(2) = '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc';
    r(3) = '/usr/share/fonts/truetype/droid/DroidSansFallbackFull.ttf';
    r(4) = '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc';
  elseif negra;
    r(1) = '/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc';
    r(2) = '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc';
    r(3) = '/usr/share/fonts/opentype/noto/NotoSerifCJK-Regular.ttc';
    r(4) = '/usr/share/fonts/truetype/droid/DroidSansFallbackFull.ttf';
    r(5) = '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc';
  else;
    r(1) = '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc';
    r(2) = '/usr/share/fonts/opentype/noto/NotoSerifCJK-Regular.ttc';
    r(3) = '/usr/share/fonts/truetype/droid/DroidSansFallbackFull.ttf';
    r(4) = '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc';
  endif;
  return r(vez);
end-proc;

// Fuente para una escritura que no esta en las de siempre (escritura(), en sinincrustar.rpgle): candidata vez. Puede no estar una y si
// la siguiente: *null no quiere decir que no haya mas
dcl-proc rutaEscritura;
  dcl-pi *n pointer;
    k     int(10) value;
    negra ind value;
    vez   int(10) value;
  end-pi;
  dcl-s r pointer dim(46);
  dcl-s c pointer dim(4);
  dcl-s i int(10);
  for i = 1 to 46;
    r(i) = *null;
  endfor;
  for i = 1 to 4;
    c(i) = *null;
  endfor;
  r(1) = '/usr/share/fonts/truetype/noto/NotoSansDevanagari-Regular.ttf'; // devanagari
  r(2) = '/usr/share/fonts/truetype/lohit-devanagari/Lohit-Devanagari.ttf';
  r(3) = '/usr/share/fonts/truetype/noto/NotoSansBengali-Regular.ttf'; // bengali
  r(4) = '/usr/share/fonts/truetype/lohit-bengali/Lohit-Bengali.ttf';
  r(5) = '/usr/share/fonts/truetype/noto/NotoSansGurmukhi-Regular.ttf'; // gurmukhi
  r(6) = '/usr/share/fonts/truetype/lohit-punjabi/Lohit-Gurmukhi.ttf';
  r(7) = '/usr/share/fonts/truetype/noto/NotoSansGujarati-Regular.ttf'; // gujarati
  r(8) = '/usr/share/fonts/truetype/lohit-gujarati/Lohit-Gujarati.ttf';
  r(9) = '/usr/share/fonts/truetype/noto/NotoSansOriya-Regular.ttf'; // oriya
  r(11) = '/usr/share/fonts/truetype/noto/NotoSansTamil-Regular.ttf'; // tamil
  r(12) = '/usr/share/fonts/truetype/lohit-tamil/Lohit-Tamil.ttf';
  r(13) = '/usr/share/fonts/truetype/noto/NotoSansTelugu-Regular.ttf'; // telugu
  r(14) = '/usr/share/fonts/truetype/lohit-telugu/Lohit-Telugu.ttf';
  r(15) = '/usr/share/fonts/truetype/noto/NotoSansKannada-Regular.ttf'; // canares
  r(16) = '/usr/share/fonts/truetype/lohit-kannada/Lohit-Kannada.ttf';
  r(17) = '/usr/share/fonts/truetype/noto/NotoSansMalayalam-Regular.ttf'; // malabar
  r(18) = '/usr/share/fonts/truetype/lohit-malayalam/Lohit-Malayalam.ttf';
  r(19) = '/usr/share/fonts/truetype/noto/NotoSansSinhala-Regular.ttf'; // cingales
  r(21) = '/usr/share/fonts/truetype/noto/NotoSansThai-Regular.ttf'; // tailandes
  r(23) = '/usr/share/fonts/truetype/noto/NotoSansLao-Regular.ttf'; // lao
  r(25) = '/usr/share/fonts/truetype/noto/NotoSerifTibetan-Regular.ttf'; // tibetano
  r(27) = '/usr/share/fonts/truetype/noto/NotoSansMyanmar-Regular.ttf'; // birmano
  r(29) = '/usr/share/fonts/truetype/noto/NotoSansGeorgian-Regular.ttf'; // georgiano
  r(31) = '/usr/share/fonts/truetype/noto/NotoSansArmenian-Regular.ttf'; // armenio
  r(33) = '/usr/share/fonts/truetype/noto/NotoSansEthiopic-Regular.ttf'; // etiope
  r(35) = '/usr/share/fonts/truetype/noto/NotoSansKhmer-Regular.ttf'; // jemer
  r(37) = '/usr/share/fonts/truetype/noto/NotoSansCherokee-Regular.ttf'; // cheroqui
  r(39) = '/usr/share/fonts/truetype/noto/NotoSansCanadianAboriginal-Regular.ttf'; // silabas de Canada
  r(41) = '/usr/share/fonts/truetype/noto/NotoSansMongolian-Regular.ttf'; // mongol
  r(43) = '/usr/share/fonts/truetype/noto/NotoSansHebrew-Regular.ttf'; // hebreo
  r(45) = '/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf'; // arabe
  if negra;
    r(1) = '/usr/share/fonts/truetype/noto/NotoSansDevanagari-Bold.ttf';
    r(3) = '/usr/share/fonts/truetype/noto/NotoSansBengali-Bold.ttf';
    r(5) = '/usr/share/fonts/truetype/noto/NotoSansGurmukhi-Bold.ttf';
    r(7) = '/usr/share/fonts/truetype/noto/NotoSansGujarati-Bold.ttf';
    r(9) = '/usr/share/fonts/truetype/noto/NotoSansOriya-Bold.ttf';
    r(11) = '/usr/share/fonts/truetype/noto/NotoSansTamil-Bold.ttf';
    r(13) = '/usr/share/fonts/truetype/noto/NotoSansTelugu-Bold.ttf';
    r(15) = '/usr/share/fonts/truetype/noto/NotoSansKannada-Bold.ttf';
    r(17) = '/usr/share/fonts/truetype/noto/NotoSansMalayalam-Bold.ttf';
    r(19) = '/usr/share/fonts/truetype/noto/NotoSansSinhala-Bold.ttf';
    r(21) = '/usr/share/fonts/truetype/noto/NotoSansThai-Bold.ttf';
    r(23) = '/usr/share/fonts/truetype/noto/NotoSansLao-Bold.ttf';
    r(27) = '/usr/share/fonts/truetype/noto/NotoSansMyanmar-Bold.ttf';
    r(29) = '/usr/share/fonts/truetype/noto/NotoSansGeorgian-Bold.ttf';
    r(31) = '/usr/share/fonts/truetype/noto/NotoSansArmenian-Bold.ttf';
    r(33) = '/usr/share/fonts/truetype/noto/NotoSansEthiopic-Bold.ttf';
    r(35) = '/usr/share/fonts/truetype/noto/NotoSansKhmer-Bold.ttf';
    r(37) = '/usr/share/fonts/truetype/noto/NotoSansCherokee-Bold.ttf';
    r(39) = '/usr/share/fonts/truetype/noto/NotoSansCanadianAboriginal-Bold.ttf';
    r(43) = '/usr/share/fonts/truetype/noto/NotoSansHebrew-Bold.ttf';
    r(45) = '/usr/share/fonts/truetype/noto/NotoSansArabic-Bold.ttf';
    r(25) = '/usr/share/fonts/truetype/noto/NotoSerifTibetan-Bold.ttf';
    r(2) = '/usr/share/fonts/truetype/noto/NotoSansDevanagari-Regular.ttf';
    r(4) = '/usr/share/fonts/truetype/noto/NotoSansBengali-Regular.ttf';
    r(6) = '/usr/share/fonts/truetype/noto/NotoSansGurmukhi-Regular.ttf';
    r(8) = '/usr/share/fonts/truetype/noto/NotoSansGujarati-Regular.ttf';
    r(10) = '/usr/share/fonts/truetype/noto/NotoSansOriya-Regular.ttf';
    r(12) = '/usr/share/fonts/truetype/noto/NotoSansTamil-Regular.ttf';
    r(14) = '/usr/share/fonts/truetype/noto/NotoSansTelugu-Regular.ttf';
    r(16) = '/usr/share/fonts/truetype/noto/NotoSansKannada-Regular.ttf';
    r(18) = '/usr/share/fonts/truetype/noto/NotoSansMalayalam-Regular.ttf';
    r(20) = '/usr/share/fonts/truetype/noto/NotoSansSinhala-Regular.ttf';
    r(22) = '/usr/share/fonts/truetype/noto/NotoSansThai-Regular.ttf';
    r(24) = '/usr/share/fonts/truetype/noto/NotoSansLao-Regular.ttf';
    r(28) = '/usr/share/fonts/truetype/noto/NotoSansMyanmar-Regular.ttf';
    r(30) = '/usr/share/fonts/truetype/noto/NotoSansGeorgian-Regular.ttf';
    r(32) = '/usr/share/fonts/truetype/noto/NotoSansArmenian-Regular.ttf';
    r(34) = '/usr/share/fonts/truetype/noto/NotoSansEthiopic-Regular.ttf';
    r(36) = '/usr/share/fonts/truetype/noto/NotoSansKhmer-Regular.ttf';
    r(38) = '/usr/share/fonts/truetype/noto/NotoSansCherokee-Regular.ttf';
    r(40) = '/usr/share/fonts/truetype/noto/NotoSansCanadianAboriginal-Regular.ttf';
    r(44) = '/usr/share/fonts/truetype/noto/NotoSansHebrew-Regular.ttf';
    r(46) = '/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf';
    r(26) = '/usr/share/fonts/truetype/noto/NotoSerifTibetan-Regular.ttf';
  endif;
  c(1) = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';
  c(2) = '/usr/share/fonts/truetype/freefont/FreeSans.ttf';
  c(3) = '/usr/share/fonts/truetype/freefont/FreeSerif.ttf';
  if vez > 6 or k < 1 or k > 23;
    return *null;
  elseif vez > 2;
    return c(vez - 2);
  endif;
  return r(2 * k - 2 + vez);
end-proc;

// Otra cualquiera para una familia de rutaFuente, si falta la suya: candidata vez, de 1 a 6
dcl-proc rutaReserva;
  dcl-pi *n pointer;
    familia int(10) value;
    vez     int(10) value;
  end-pi;
  dcl-s r pointer dim(8);
  dcl-s i int(10);
  for i = 1 to 8;
    r(i) = *null;
  endfor;
  if familia = 3;
    r(1) = '/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf';
    r(2) = '/usr/share/fonts/truetype/freefont/FreeMono.ttf';
    r(3) = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';
  elseif familia = 2;
    r(1) = '/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf';
    r(2) = '/usr/share/fonts/truetype/freefont/FreeSerif.ttf';
    r(3) = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';
  else;
    r(1) = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';
    r(2) = '/usr/share/fonts/truetype/freefont/FreeSans.ttf';
  endif;
  return r(vez);
end-proc;

// Fuente de simbolos: 1 Symbol, 2 ZapfDingbats, 3 Wingdings, 4 Webdings. La primera (vez = 1) es la propia; las demas, por Unicode
dcl-proc rutaSimbolos;
  dcl-pi *n pointer;
    clase int(10) value;
    vez   int(10) value;
  end-pi;
  if clase = 1;
    if vez = 1;
      return '/usr/share/fonts/opentype/urw-base35/StandardSymbolsPS.otf';
    endif;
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
  dcl-s r pointer dim(8);
  if k <> 9 and k <> 10;
    return *null;
  endif;
  // Helvetica y Times de PostScript, las cuatro variantes de fonts-urw-base35.
  r(1) = '/usr/share/fonts/opentype/urw-base35/NimbusSans-Regular.otf';
  r(2) = '/usr/share/fonts/opentype/urw-base35/NimbusSans-Bold.otf';
  r(3) = '/usr/share/fonts/opentype/urw-base35/NimbusSans-Italic.otf';
  r(4) = '/usr/share/fonts/opentype/urw-base35/NimbusSans-BoldItalic.otf';
  r(5) = '/usr/share/fonts/opentype/urw-base35/NimbusRoman-Regular.otf';
  r(6) = '/usr/share/fonts/opentype/urw-base35/NimbusRoman-Bold.otf';
  r(7) = '/usr/share/fonts/opentype/urw-base35/NimbusRoman-Italic.otf';
  r(8) = '/usr/share/fonts/opentype/urw-base35/NimbusRoman-BoldItalic.otf';
  return r((k - 9) * 4 + estilo + 1);
end-proc;

dcl-c ES_ARM 1;              // elige entre dos formas de escribir la misma cuenta (primo16, orbita)
dcl-c RELOJ_CPU 2;          // CLOCK_PROCESS_CPUTIME_ID
dcl-c PILAHILO 8388608;      // pila de cada hilo
