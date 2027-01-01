**FREE
dcl-pr rvEntradaStd int(20) extproc('read');
  fd int(10) value;
  p pointer value;
  n int(20) value;
end-pr;
dcl-pr rvSalidaStd int(20) extproc('write');
  fd int(10) value;
  p pointer value;
  n int(20) value;
end-pr;
// Fiuu-Boom: ficheros grandes sin copiarlos a memoria (mmap). Lo comparten macOS y Linux.
dcl-pr mpAbre int(10) extproc('open');
  ruta  pointer value;
  modo  int(10) value;
end-pr;
dcl-pr mpCierra int(10) extproc('close');
  fd    int(10) value;
end-pr;
dcl-pr mpBusca int(20) extproc('lseek');
  fd    int(10) value;
  donde int(20) value;
  desde int(10) value;
end-pr;
dcl-pr mpMapea int(20) extproc('mmap');
  dir   pointer value;
  bytes int(20) value;
  prot  int(10) value;
  modo  int(10) value;
  fd    int(10) value;
  donde int(20) value;
end-pr;
dcl-pr mpSuelta int(10) extproc('munmap');
  dir   pointer value;
  bytes int(20) value;
end-pr;

dcl-pr mpLee int(20) extproc('pread');
  fd    int(10) value;
  a     pointer value;
  bytes int(20) value;
  donde int(20) value;
end-pr;
dcl-s mpFich int(10) inz(-1); // el primer fichero mapeado sigue abierto, para mapaLee
dcl-s pMpDe  pointer;         // y donde esta

// El fichero en memoria, con hueco detras para lo que se le anada (hasta MAPAEXTRA). *null si no se puede.
// Solo se mapean trozos enteros de 64 KB, de solo lectura; el resto se copia al hueco.
dcl-proc mapaAbre;
  dcl-pi *n pointer;
    ruta pointer value;
    tam  int(20);
    cap  int(20);
  end-pi;
  dcl-s fd  int(10);
  dcl-s v   int(20);
  dcl-s ent int(20);
  dcl-s p   pointer;
  dcl-s q   pointer;
  dcl-s bien ind inz(*off);
  fd = mpAbre(ruta : 0);
  if fd < 0;
    return *null;
  endif;
  tam = mpBusca(fd : 0 : 2);
  if tam >= MAPAMIN;
    ent = %shr(tam : 16) * 65536;
    cap = ent + MAPAEXTRA;
    v = mpMapea(*null : cap : 3 : MP_ANONIMO : -1 : 0);
    if v <> -1;
      copia(%addr(p) : %addr(v) : 8);
      bien = mpMapea(p : ent : 1 : 18 : fd : 0) = v;       // MAP_PRIVATE + MAP_FIXED
      if bien and tam > ent;
        v = mpMapea(*null : tam - ent : 1 : 2 : fd : ent);
        bien = v <> -1;
        if bien;
          copia(%addr(q) : %addr(v) : 8);
          copia(p + ent : q : tam - ent);
          mpSuelta(q : tam - ent);
        endif;
      endif;
      if not bien;
        mpSuelta(p : cap);
      endif;
    endif;
  endif;
  if bien and pMpDe = *null;
    mpFich = fd;
    pMpDe = p;
  else;
    mpCierra(fd);
  endif;
  if bien;
    return p;
  endif;
  return *null;
end-proc;

// Copia n bytes del fichero mapeado en p, desde donde. Lo que se lee de corrido una sola vez sale mejor asi que tocando
// el mapa: cada pagina nueva es una parada en el sistema, y con todos los hilos a la vez se estorban.
dcl-c MAPA_LEE 1;             // compensa tambien para lo que se descomprime (flatepar)
dcl-proc mapaLee;
  dcl-pi *n;
    p     pointer value;
    donde int(20) value;
    a     pointer value;
    n     int(20) value;
  end-pi;
  if p <> pMpDe or p = *null or mpLee(mpFich : a : n : donde) <> n;
    copia(a : p + donde : n);
  endif;
end-proc;

// Sitio hasta el byte cap: ya esta reservado, y el sistema lo da segun se usa
dcl-proc mapaCrece;
  dcl-pi *n ind;
    p    pointer value;
    hay  int(20) value;
    cap  int(20) value;
  end-pi;
  return cap <= hay;
end-proc;
