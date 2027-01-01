**FREE
dcl-pr rvEntradaStd int(10) extproc('_read');
  fd int(10) value;
  p pointer value;
  n uns(10) value;
end-pr;
dcl-pr rvSalidaStd int(10) extproc('_write');
  fd int(10) value;
  p pointer value;
  n uns(10) value;
end-pr;
dcl-c MAPAMIN   4194304;       // los ficheros mas pequenos se leen y ya esta
dcl-c MAPAEXTRA 17179869184;

// ------------------------------------------------------------------ ficheros grandes sin copiarlos a memoria
dcl-pr wiAbre int(20) extproc('CreateFileA');
  ruta  pointer value;
  acceso uns(10) value;
  comparte uns(10) value;
  segur pointer value;
  como  uns(10) value;
  atrib uns(10) value;
  plant pointer value;
end-pr;
dcl-pr wiCierra int(10) extproc('CloseHandle');
  h     int(20) value;
end-pr;
dcl-pr wiTamano int(10) extproc('GetFileSizeEx');
  h     int(20) value;
  tam   pointer value;
end-pr;
dcl-pr wiMapa int(20) extproc('CreateFileMappingA');
  h     int(20) value;
  segur pointer value;
  prot  uns(10) value;
  alto  uns(10) value;
  bajo  uns(10) value;
  nombre pointer value;
end-pr;
dcl-pr wiVista pointer extproc('MapViewOfFileEx');
  h     int(20) value;
  acceso uns(10) value;
  alto  uns(10) value;
  bajo  uns(10) value;
  bytes int(20) value;
  donde pointer value;
end-pr;
dcl-pr wiSuelta int(10) extproc('UnmapViewOfFile');
  p     pointer value;
end-pr;
dcl-pr wiReserva pointer extproc('VirtualAlloc');
  p     pointer value;
  bytes int(20) value;
  modo  uns(10) value;
  prot  uns(10) value;
end-pr;
dcl-pr wiDevuelve int(10) extproc('VirtualFree');
  p     pointer value;
  bytes int(20) value;
  modo  uns(10) value;
end-pr;

// El fichero en memoria, con hueco detras para lo que se le anada (hasta MAPAEXTRA). *null si no se puede.
// Solo se mapean trozos enteros de 64 KB, de solo lectura; el resto se copia al hueco.
dcl-proc mapaAbre;
  dcl-pi *n pointer;
    ruta pointer value;
    tam  int(20);
    cap  int(20);
  end-pi;
  dcl-s f   int(20);
  dcl-s m   int(20) inz(0);
  dcl-s n   int(20) inz(0);
  dcl-s ent int(20);
  dcl-s p   pointer;
  dcl-s q   pointer;
  f = wiAbre(ruta : 2147483648 : 1 : *null : 3 : 0 : *null);
  if f = -1;
    return *null;
  endif;
  wiTamano(f : %addr(n));
  tam = n;
  if n >= MAPAMIN;
    m = wiMapa(f : *null : 2 : 0 : 0 : *null);
  endif;
  if m <> 0;
    ent = %shr(n : 16) * 65536;
    p = wiReserva(*null : ent + MAPAEXTRA : 8192 : 1);       // para saber donde hay hueco para todo seguido
    if p <> *null;
      wiDevuelve(p : 0 : 32768);
      p = wiVista(m : 4 : 0 : 0 : ent : p);
    endif;
    if p <> *null;
      cap = ent + 1048576;
      if wiReserva(p + ent : MAPAEXTRA : 8192 : 4) = *null or wiReserva(p + ent : 1048576 : 4096 : 4) = *null;
        wiSuelta(p);
        p = *null;
      elseif n > ent;
        q = wiVista(m : 4 : %shr(ent : 32) : %bitand(ent : 4294967295) : n - ent : *null);
        if q = *null;
          p = *null;
        else;
          copia(p + ent : q : n - ent);
          wiSuelta(q);
        endif;
      endif;
    endif;
    wiCierra(m);
  endif;
  wiCierra(f);
  return p;
end-proc;

// Copia n bytes del fichero mapeado en p, desde donde (en macOS y Linux los lee aparte: ver mapa_posix)
dcl-c MAPA_LEE 0;             // aqui es solo una copia: lo que se descomprime se lee del mapa (flatepar)
dcl-proc mapaLee;
  dcl-pi *n;
    p     pointer value;
    donde int(20) value;
    a     pointer value;
    n     int(20) value;
  end-pi;
  copia(a : p + donde : n);
end-proc;

// Sitio hasta el byte cap
dcl-proc mapaCrece;
  dcl-pi *n ind;
    p    pointer value;
    hay  int(20) value;
    cap  int(20) value;
  end-pi;
  return wiReserva(p + hay : cap - hay : 4096 : 4) <> *null;
end-proc;

dcl-pr cuantosNucleos int(10) extproc('pthread_num_processors_np');
end-pr;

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

// Fuente del sistema para una familia (1 Arial, 2 Times, 3 Courier) y un estilo (0, 1 negrita, 2 cursiva, 3 las dos)
dcl-proc rutaFuente;
  dcl-pi *n pointer;
    familia int(10) value;
    estilo  int(10) value;
  end-pi;
  dcl-s r pointer dim(12);
  r(1) = 'C:/Windows/Fonts/arial.ttf';
  r(2) = 'C:/Windows/Fonts/arialbd.ttf';
  r(3) = 'C:/Windows/Fonts/ariali.ttf';
  r(4) = 'C:/Windows/Fonts/arialbi.ttf';
  r(5) = 'C:/Windows/Fonts/times.ttf';
  r(6) = 'C:/Windows/Fonts/timesbd.ttf';
  r(7) = 'C:/Windows/Fonts/timesi.ttf';
  r(8) = 'C:/Windows/Fonts/timesbi.ttf';
  r(9) = 'C:/Windows/Fonts/cour.ttf';
  r(10) = 'C:/Windows/Fonts/courbd.ttf';
  r(11) = 'C:/Windows/Fonts/couri.ttf';
  r(12) = 'C:/Windows/Fonts/courbi.ttf';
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
  if col = 3 and serif and negra;
    r(1) = 'C:/Windows/Fonts/yumindb.ttf';
    r(2) = 'C:/Windows/Fonts/msmincho.ttc';
    r(3) = 'C:/Windows/Fonts/BIZ-UDMinchoM.ttc';
    r(4) = 'C:/Windows/Fonts/simsun.ttc';
    r(5) = 'C:/Windows/Fonts/YuGothB.ttc';
    r(6) = 'C:/Windows/Fonts/msgothic.ttc';
  elseif col = 3 and serif;
    r(1) = 'C:/Windows/Fonts/msmincho.ttc';
    r(2) = 'C:/Windows/Fonts/yumin.ttf';
    r(3) = 'C:/Windows/Fonts/BIZ-UDMinchoM.ttc';
    r(4) = 'C:/Windows/Fonts/simsun.ttc';
    r(5) = 'C:/Windows/Fonts/msgothic.ttc';
  elseif col = 3 and negra;
    r(1) = 'C:/Windows/Fonts/msgothic.ttc';     // engordada: la otra no es de paso fijo, y sus letras latinas se estirarian cada una a su manera
    r(2) = 'C:/Windows/Fonts/YuGothB.ttc';
    r(3) = 'C:/Windows/Fonts/meiryob.ttc';
  elseif col = 3;
    r(1) = 'C:/Windows/Fonts/msgothic.ttc';
    r(2) = 'C:/Windows/Fonts/YuGothR.ttc';
    r(3) = 'C:/Windows/Fonts/meiryo.ttc';
  elseif col = 4 and serif and negra;
    r(1) = 'C:/Windows/Fonts/batang.ttc';
    r(2) = 'C:/Windows/Fonts/malgunbd.ttf';
    r(3) = 'C:/Windows/Fonts/malgun.ttf';
    r(4) = 'C:/Windows/Fonts/gulim.ttc';
  elseif col = 4 and serif;
    r(1) = 'C:/Windows/Fonts/batang.ttc';
    r(2) = 'C:/Windows/Fonts/malgun.ttf';
    r(3) = 'C:/Windows/Fonts/gulim.ttc';
  elseif col = 4 and negra;
    r(1) = 'C:/Windows/Fonts/malgunbd.ttf';
    r(2) = 'C:/Windows/Fonts/malgun.ttf';
    r(3) = 'C:/Windows/Fonts/gulim.ttc';
  elseif col = 4;
    r(1) = 'C:/Windows/Fonts/malgun.ttf';
    r(2) = 'C:/Windows/Fonts/gulim.ttc';
  elseif col = 2 and serif;                      // sin MingLiU, antes la JhengHei: la SimSun dibuja los caracteres como en China
    r(1) = 'C:/Windows/Fonts/mingliu.ttc';
    r(2) = 'C:/Windows/Fonts/msjh.ttc';
    r(3) = 'C:/Windows/Fonts/simsun.ttc';
    if negra;
      r(2) = 'C:/Windows/Fonts/msjhbd.ttc';
      r(4) = 'C:/Windows/Fonts/msjh.ttc';
    endif;
  elseif col = 2 and negra;
    r(1) = 'C:/Windows/Fonts/msjhbd.ttc';
    r(2) = 'C:/Windows/Fonts/msjh.ttc';
    r(3) = 'C:/Windows/Fonts/simsun.ttc';
  elseif col = 2;
    r(1) = 'C:/Windows/Fonts/msjh.ttc';
    r(2) = 'C:/Windows/Fonts/simsun.ttc';
  elseif negra and not serif;
    r(1) = 'C:/Windows/Fonts/msyhbd.ttc';
    r(2) = 'C:/Windows/Fonts/simsun.ttc';
    r(3) = 'C:/Windows/Fonts/msyh.ttc';
  else;
    r(1) = 'C:/Windows/Fonts/simsun.ttc';
    r(2) = 'C:/Windows/Fonts/msyh.ttc';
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
  r(1) = 'C:/Windows/Fonts/Nirmala.ttc'; // devanagari
  r(2) = 'C:/Windows/Fonts/Nirmala.ttf';
  r(3) = 'C:/Windows/Fonts/Nirmala.ttc'; // bengali
  r(4) = 'C:/Windows/Fonts/Nirmala.ttf';
  r(5) = 'C:/Windows/Fonts/Nirmala.ttc'; // gurmukhi
  r(6) = 'C:/Windows/Fonts/Nirmala.ttf';
  r(7) = 'C:/Windows/Fonts/Nirmala.ttc'; // gujarati
  r(8) = 'C:/Windows/Fonts/Nirmala.ttf';
  r(9) = 'C:/Windows/Fonts/Nirmala.ttc'; // oriya
  r(10) = 'C:/Windows/Fonts/Nirmala.ttf';
  r(11) = 'C:/Windows/Fonts/Nirmala.ttc'; // tamil
  r(12) = 'C:/Windows/Fonts/Nirmala.ttf';
  r(13) = 'C:/Windows/Fonts/Nirmala.ttc'; // telugu
  r(14) = 'C:/Windows/Fonts/Nirmala.ttf';
  r(15) = 'C:/Windows/Fonts/Nirmala.ttc'; // canares
  r(16) = 'C:/Windows/Fonts/Nirmala.ttf';
  r(17) = 'C:/Windows/Fonts/Nirmala.ttc'; // malabar
  r(18) = 'C:/Windows/Fonts/Nirmala.ttf';
  r(19) = 'C:/Windows/Fonts/Nirmala.ttc'; // cingales
  r(20) = 'C:/Windows/Fonts/Nirmala.ttf';
  r(21) = 'C:/Windows/Fonts/LeelawUI.ttf'; // tailandes
  r(22) = 'C:/Windows/Fonts/tahoma.ttf';
  r(23) = 'C:/Windows/Fonts/LeelawUI.ttf'; // lao
  r(25) = 'C:/Windows/Fonts/himalaya.ttf'; // tibetano
  r(27) = 'C:/Windows/Fonts/mmrtext.ttf'; // birmano
  r(29) = 'C:/Windows/Fonts/sylfaen.ttf'; // georgiano
  r(30) = 'C:/Windows/Fonts/segoeui.ttf';
  r(31) = 'C:/Windows/Fonts/sylfaen.ttf'; // armenio
  r(32) = 'C:/Windows/Fonts/segoeui.ttf';
  r(33) = 'C:/Windows/Fonts/ebrima.ttf'; // etiope
  r(35) = 'C:/Windows/Fonts/LeelawUI.ttf'; // jemer
  r(37) = 'C:/Windows/Fonts/gadugi.ttf'; // cheroqui
  r(39) = 'C:/Windows/Fonts/gadugi.ttf'; // silabas de Canada
  r(41) = 'C:/Windows/Fonts/monbaiti.ttf'; // mongol
  r(43) = 'C:/Windows/Fonts/arial.ttf'; // hebreo
  r(44) = 'C:/Windows/Fonts/segoeui.ttf';
  r(45) = 'C:/Windows/Fonts/arial.ttf'; // arabe
  r(46) = 'C:/Windows/Fonts/segoeui.ttf';
  if negra;
    r(21) = 'C:/Windows/Fonts/LeelaUIb.ttf';
    r(23) = 'C:/Windows/Fonts/LeelaUIb.ttf';
    r(35) = 'C:/Windows/Fonts/LeelaUIb.ttf';
    r(27) = 'C:/Windows/Fonts/mmrtextb.ttf';
    r(29) = 'C:/Windows/Fonts/segoeuib.ttf';
    r(30) = 'C:/Windows/Fonts/sylfaen.ttf';
    r(31) = 'C:/Windows/Fonts/segoeuib.ttf';
    r(32) = 'C:/Windows/Fonts/sylfaen.ttf';
    r(33) = 'C:/Windows/Fonts/ebrimabd.ttf';
    r(37) = 'C:/Windows/Fonts/gadugib.ttf';
    r(39) = 'C:/Windows/Fonts/gadugib.ttf';
    r(43) = 'C:/Windows/Fonts/arialbd.ttf';
    r(45) = 'C:/Windows/Fonts/arialbd.ttf';
  endif;
  c(1) = 'C:/Windows/Fonts/segoeui.ttf';
  c(2) = 'C:/Windows/Fonts/seguihis.ttf';
  c(3) = 'C:/Windows/Fonts/micross.ttf';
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
    r(1) = 'C:/Windows/Fonts/consola.ttf';
    r(2) = 'C:/Windows/Fonts/lucon.ttf';
    r(3) = 'C:/Windows/Fonts/segoeui.ttf';
    r(4) = 'C:/Windows/Fonts/tahoma.ttf';
  else;
    r(1) = 'C:/Windows/Fonts/segoeui.ttf';
    r(2) = 'C:/Windows/Fonts/tahoma.ttf';
    r(3) = 'C:/Windows/Fonts/micross.ttf';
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
      return 'C:/Windows/Fonts/symbol.ttf';
    endif;
    if vez = 2;
      return 'C:/Windows/Fonts/seguisym.ttf';
    endif;
  endif;
  if clase = 2;
    if vez = 2;
      return 'C:/Windows/Fonts/seguisym.ttf';
    endif;
  endif;
  if clase = 3;
    if vez = 1;
      return 'C:/Windows/Fonts/wingding.ttf';
    endif;
  endif;
  if clase = 4;
    if vez = 1;
      return 'C:/Windows/Fonts/webdings.ttf';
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
  r(1) = 'C:/Windows/Fonts/georgia.ttf';
  r(2) = 'C:/Windows/Fonts/georgiab.ttf';
  r(3) = 'C:/Windows/Fonts/georgiai.ttf';
  r(4) = 'C:/Windows/Fonts/georgiaz.ttf';
  r(5) = 'C:/Windows/Fonts/verdana.ttf';
  r(6) = 'C:/Windows/Fonts/verdanab.ttf';
  r(7) = 'C:/Windows/Fonts/verdanai.ttf';
  r(8) = 'C:/Windows/Fonts/verdanaz.ttf';
  r(9) = 'C:/Windows/Fonts/trebuc.ttf';
  r(10) = 'C:/Windows/Fonts/trebucbd.ttf';
  r(11) = 'C:/Windows/Fonts/trebucit.ttf';
  r(12) = 'C:/Windows/Fonts/trebucbi.ttf';
  r(13) = 'C:/Windows/Fonts/impact.ttf';
  r(14) = 'C:/Windows/Fonts/impact.ttf';
  r(15) = 'C:/Windows/Fonts/impact.ttf';
  r(16) = 'C:/Windows/Fonts/impact.ttf';
  r(17) = 'C:/Windows/Fonts/ariblk.ttf';
  r(18) = 'C:/Windows/Fonts/ariblk.ttf';
  r(19) = 'C:/Windows/Fonts/ariblk.ttf';
  r(20) = 'C:/Windows/Fonts/ariblk.ttf';
  r(21) = 'C:/Windows/Fonts/ARIALN.TTF';
  r(22) = 'C:/Windows/Fonts/ARIALNB.TTF';
  r(23) = 'C:/Windows/Fonts/ARIALNI.TTF';
  r(24) = 'C:/Windows/Fonts/ARIALNBI.TTF';
  r(25) = 'C:/Windows/Fonts/comic.ttf';
  r(26) = 'C:/Windows/Fonts/comicbd.ttf';
  r(27) = 'C:/Windows/Fonts/comici.ttf';
  r(28) = 'C:/Windows/Fonts/comicz.ttf';
  r(29) = 'C:/Windows/Fonts/tahoma.ttf';
  r(30) = 'C:/Windows/Fonts/tahomabd.ttf';
  r(31) = 'C:/Windows/Fonts/tahoma.ttf';
  r(32) = 'C:/Windows/Fonts/tahomabd.ttf';
  return r((k - 1) * 4 + estilo + 1);
end-proc;

dcl-c ES_ARM 0;              // elige entre dos formas de escribir la misma cuenta (primo16, orbita)
dcl-c RELOJ_CPU 2;          // CLOCK_PROCESS_CPUTIME_ID
dcl-c PILAHILO 0;            // la del ejecutable, 16 MB: pthread de Windows no la reserva, la gasta
