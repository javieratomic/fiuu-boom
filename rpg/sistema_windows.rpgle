**FREE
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

dcl-c ES_ARM 0;              // elige entre dos formas de escribir la misma cuenta (primo16, orbita)
dcl-c RELOJ_CPU 2;          // CLOCK_PROCESS_CPUTIME_ID
