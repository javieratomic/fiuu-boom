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

// Devuelve al sistema lo que sobra detras de los n primeros bytes de p, que salio de reserva(). En macOS no se hace nada: lo que no
// se ha tocado no ocupa, y realloc puede copiarlo todo a otro sitio
dcl-proc sueltaSobra;
  dcl-pi *n pointer;
    p pointer value;
    n int(20) value;
  end-pi;
  return p;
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

// La Times de Linotype, con sus cuatro estilos en una coleccion; *null si el sistema no la trae
dcl-proc rutaTimes;
  dcl-pi *n pointer;
  end-pi;
  return '/System/Library/Fonts/Times.ttc';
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
  if col = 3 and serif;
    r(1) = '/System/Library/Fonts/ヒラギノ明朝 ProN.ttc';
    r(2) = '/System/Library/Fonts/ヒラギノ角ゴシック W3.ttc';
    r(3) = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
    r(4) = '/Library/Fonts/Arial Unicode.ttf';
  elseif col = 3 and negra;
    r(1) = '/System/Library/Fonts/ヒラギノ角ゴシック W6.ttc';
    r(2) = '/System/Library/Fonts/ヒラギノ角ゴシック W7.ttc';
    r(3) = '/System/Library/Fonts/ヒラギノ角ゴシック W3.ttc';
    r(4) = '/System/Library/Fonts/ヒラギノ明朝 ProN.ttc';
    r(5) = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
    r(6) = '/Library/Fonts/Arial Unicode.ttf';
  elseif col = 3;
    r(1) = '/System/Library/Fonts/ヒラギノ角ゴシック W3.ttc';
    r(2) = '/System/Library/Fonts/ヒラギノ角ゴシック W4.ttc';
    r(3) = '/System/Library/Fonts/ヒラギノ明朝 ProN.ttc';
    r(4) = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
    r(5) = '/Library/Fonts/Arial Unicode.ttf';
  elseif col = 4 and serif;
    r(1) = '/System/Library/Fonts/Supplemental/AppleMyungjo.ttf';
    r(2) = '/System/Library/Fonts/AppleSDGothicNeo.ttc';
    r(3) = '/System/Library/Fonts/Supplemental/AppleGothic.ttf';
    r(4) = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
    r(5) = '/Library/Fonts/Arial Unicode.ttf';
  elseif col = 4;
    r(1) = '/System/Library/Fonts/AppleSDGothicNeo.ttc';
    r(2) = '/System/Library/Fonts/Supplemental/AppleGothic.ttf';
    r(3) = '/System/Library/Fonts/Supplemental/AppleMyungjo.ttf';
    r(4) = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
    r(5) = '/Library/Fonts/Arial Unicode.ttf';
  elseif serif;
    r(1) = '/System/Library/Fonts/Supplemental/Songti.ttc';
    r(2) = '/System/Library/Fonts/STHeiti Light.ttc';
    r(3) = '/System/Library/Fonts/Hiragino Sans GB.ttc';
    r(4) = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
    r(5) = '/Library/Fonts/Arial Unicode.ttf';
  elseif negra;
    r(1) = '/System/Library/Fonts/STHeiti Medium.ttc';
    r(2) = '/System/Library/Fonts/Hiragino Sans GB.ttc';
    r(3) = '/System/Library/Fonts/STHeiti Light.ttc';
    r(4) = '/System/Library/Fonts/Supplemental/Songti.ttc';
    r(5) = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
    r(6) = '/Library/Fonts/Arial Unicode.ttf';
  else;
    r(1) = '/System/Library/Fonts/STHeiti Light.ttc';
    r(2) = '/System/Library/Fonts/Hiragino Sans GB.ttc';
    r(3) = '/System/Library/Fonts/Supplemental/Songti.ttc';
    r(4) = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
    r(5) = '/Library/Fonts/Arial Unicode.ttf';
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
  r(1) = '/System/Library/Fonts/Kohinoor.ttc'; // devanagari
  r(2) = '/System/Library/Fonts/Supplemental/Devanagari Sangam MN.ttc';
  r(3) = '/System/Library/Fonts/KohinoorBangla.ttc'; // bengali
  r(4) = '/System/Library/Fonts/Supplemental/Bangla Sangam MN.ttc';
  r(5) = '/System/Library/Fonts/MuktaMahee.ttc'; // gurmukhi
  r(6) = '/System/Library/Fonts/Supplemental/Gurmukhi Sangam MN.ttc';
  r(7) = '/System/Library/Fonts/KohinoorGujarati.ttc'; // gujarati
  r(8) = '/System/Library/Fonts/Supplemental/Gujarati Sangam MN.ttc';
  r(9) = '/System/Library/Fonts/NotoSansOriya.ttc'; // oriya
  r(10) = '/System/Library/Fonts/Supplemental/Oriya Sangam MN.ttc';
  r(11) = '/System/Library/Fonts/Supplemental/Tamil Sangam MN.ttc'; // tamil
  r(12) = '/System/Library/Fonts/Supplemental/Tamil MN.ttc';
  r(13) = '/System/Library/Fonts/KohinoorTelugu.ttc'; // telugu
  r(14) = '/System/Library/Fonts/Supplemental/Telugu Sangam MN.ttc';
  r(15) = '/System/Library/Fonts/NotoSansKannada.ttc'; // canares
  r(16) = '/System/Library/Fonts/Supplemental/Kannada Sangam MN.ttc';
  r(17) = '/System/Library/Fonts/Supplemental/Malayalam Sangam MN.ttc'; // malabar
  r(18) = '/System/Library/Fonts/Supplemental/Malayalam MN.ttc';
  r(19) = '/System/Library/Fonts/Supplemental/Sinhala Sangam MN.ttc'; // cingales
  r(20) = '/System/Library/Fonts/Supplemental/Sinhala MN.ttc';
  r(21) = '/System/Library/Fonts/ThonburiUI.ttc'; // tailandes
  r(22) = '/System/Library/Fonts/Thonburi.ttc';
  r(23) = '/System/Library/Fonts/Supplemental/Lao Sangam MN.ttf'; // lao
  r(24) = '/System/Library/Fonts/Supplemental/Lao MN.ttc';
  r(25) = '/System/Library/Fonts/Supplemental/Kailasa.ttc'; // tibetano
  r(27) = '/System/Library/Fonts/NotoSansMyanmar.ttc'; // birmano
  r(28) = '/System/Library/Fonts/Supplemental/Myanmar Sangam MN.ttc';
  r(29) = '/System/Library/Fonts/SFGeorgian.ttf'; // georgiano
  r(30) = '/System/Library/Fonts/HelveticaNeue.ttc';
  r(31) = '/System/Library/Fonts/SFArmenian.ttf'; // armenio
  r(32) = '/System/Library/Fonts/Supplemental/Mshtakan.ttc';
  r(33) = '/System/Library/Fonts/Supplemental/Kefa.ttc'; // etiope
  r(35) = '/System/Library/Fonts/Supplemental/Khmer Sangam MN.ttf'; // jemer
  r(36) = '/System/Library/Fonts/Supplemental/Khmer MN.ttc';
  r(37) = '/System/Library/Fonts/Supplemental/PlantagenetCherokee.ttf'; // cheroqui
  r(38) = '/System/Library/Fonts/Geneva.ttf';
  r(39) = '/System/Library/Fonts/Supplemental/EuphemiaCAS.ttc'; // silabas de Canada
  r(41) = '/System/Library/Fonts/Supplemental/NotoSansMongolian-Regular.ttf'; // mongol
  r(43) = '/System/Library/Fonts/Supplemental/Arial.ttf'; // hebreo
  r(44) = '/System/Library/Fonts/ArialHB.ttc';
  r(45) = '/System/Library/Fonts/Supplemental/Arial.ttf'; // arabe
  r(46) = '/System/Library/Fonts/GeezaPro.ttc';
  if negra;
    r(43) = '/System/Library/Fonts/Supplemental/Arial Bold.ttf';
    r(45) = '/System/Library/Fonts/Supplemental/Arial Bold.ttf';
  endif;
  c(1) = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
  c(2) = '/Library/Fonts/Arial Unicode.ttf';
  c(3) = '/System/Library/Fonts/Helvetica.ttc';
  c(4) = '/System/Library/Fonts/Geneva.ttf';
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
    r(1) = '/System/Library/Fonts/Courier.ttc';
    r(2) = '/System/Library/Fonts/Menlo.ttc';
    r(3) = '/System/Library/Fonts/Monaco.ttf';
    r(4) = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
    r(5) = '/Library/Fonts/Arial Unicode.ttf';
  elseif familia = 2;
    r(1) = '/System/Library/Fonts/Times.ttc';
    r(2) = '/System/Library/Fonts/Supplemental/Georgia.ttf';
    r(3) = '/System/Library/Fonts/Supplemental/Palatino.ttc';
    r(4) = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
    r(5) = '/Library/Fonts/Arial Unicode.ttf';
  else;
    r(1) = '/System/Library/Fonts/Helvetica.ttc';
    r(2) = '/System/Library/Fonts/HelveticaNeue.ttc';
    r(3) = '/System/Library/Fonts/Geneva.ttf';
    r(4) = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
    r(5) = '/Library/Fonts/Arial Unicode.ttf';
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
      return '/System/Library/Fonts/Symbol.ttf';
    endif;
    if vez = 2;
      return '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
    endif;
    if vez = 3;
      return '/System/Library/Fonts/Apple Symbols.ttf';
    endif;
    if vez = 4;
      return '/Library/Fonts/Arial Unicode.ttf';
    endif;
  endif;
  if clase = 2;
    if vez = 1;
      return '/System/Library/Fonts/ZapfDingbats.ttf';
    endif;
    if vez = 2;
      return '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
    endif;
    if vez = 3;
      return '/System/Library/Fonts/Apple Symbols.ttf';
    endif;
    if vez = 4;
      return '/Library/Fonts/Arial Unicode.ttf';
    endif;
  endif;
  if clase = 3;
    if vez = 1;
      return '/System/Library/Fonts/Supplemental/Wingdings.ttf';
    endif;
  endif;
  if clase = 4;
    if vez = 1;
      return '/System/Library/Fonts/Supplemental/Webdings.ttf';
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
  dcl-s r pointer dim(32);
  if k < 1 or k > 8;
    return *null;
  endif;
  r(1) = '/System/Library/Fonts/Supplemental/Georgia.ttf';
  r(2) = '/System/Library/Fonts/Supplemental/Georgia Bold.ttf';
  r(3) = '/System/Library/Fonts/Supplemental/Georgia Italic.ttf';
  r(4) = '/System/Library/Fonts/Supplemental/Georgia Bold Italic.ttf';
  r(5) = '/System/Library/Fonts/Supplemental/Verdana.ttf';
  r(6) = '/System/Library/Fonts/Supplemental/Verdana Bold.ttf';
  r(7) = '/System/Library/Fonts/Supplemental/Verdana Italic.ttf';
  r(8) = '/System/Library/Fonts/Supplemental/Verdana Bold Italic.ttf';
  r(9) = '/System/Library/Fonts/Supplemental/Trebuchet MS.ttf';
  r(10) = '/System/Library/Fonts/Supplemental/Trebuchet MS Bold.ttf';
  r(11) = '/System/Library/Fonts/Supplemental/Trebuchet MS Italic.ttf';
  r(12) = '/System/Library/Fonts/Supplemental/Trebuchet MS Bold Italic.ttf';
  r(13) = '/System/Library/Fonts/Supplemental/Impact.ttf';
  r(14) = '/System/Library/Fonts/Supplemental/Impact.ttf';
  r(15) = '/System/Library/Fonts/Supplemental/Impact.ttf';
  r(16) = '/System/Library/Fonts/Supplemental/Impact.ttf';
  r(17) = '/System/Library/Fonts/Supplemental/Arial Black.ttf';
  r(18) = '/System/Library/Fonts/Supplemental/Arial Black.ttf';
  r(19) = '/System/Library/Fonts/Supplemental/Arial Black.ttf';
  r(20) = '/System/Library/Fonts/Supplemental/Arial Black.ttf';
  r(21) = '/System/Library/Fonts/Supplemental/Arial Narrow.ttf';
  r(22) = '/System/Library/Fonts/Supplemental/Arial Narrow Bold.ttf';
  r(23) = '/System/Library/Fonts/Supplemental/Arial Narrow Italic.ttf';
  r(24) = '/System/Library/Fonts/Supplemental/Arial Narrow Bold Italic.ttf';
  r(25) = '/System/Library/Fonts/Supplemental/Comic Sans MS.ttf';
  r(26) = '/System/Library/Fonts/Supplemental/Comic Sans MS Bold.ttf';
  r(27) = '/System/Library/Fonts/Supplemental/Comic Sans MS.ttf';
  r(28) = '/System/Library/Fonts/Supplemental/Comic Sans MS Bold.ttf';
  r(29) = '/System/Library/Fonts/Supplemental/Tahoma.ttf';
  r(30) = '/System/Library/Fonts/Supplemental/Tahoma Bold.ttf';
  r(31) = '/System/Library/Fonts/Supplemental/Tahoma.ttf';
  r(32) = '/System/Library/Fonts/Supplemental/Tahoma Bold.ttf';
  return r((k - 1) * 4 + estilo + 1);
end-proc;

dcl-c ES_ARM 1;              // elige entre dos formas de escribir la misma cuenta (primo16, orbita)
dcl-c RELOJ_CPU 12;          // CLOCK_PROCESS_CPUTIME_ID
dcl-c PILAHILO 8388608;      // pila de cada hilo
