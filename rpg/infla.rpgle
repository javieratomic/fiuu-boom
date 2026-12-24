**FREE
// Fiuu-Boom: un stream Flate entero, con la memoria de trabajo de quien llama: cada hilo puede llevar la suya.

dcl-c IN_ZONA 53760;          // zona de trabajo: el estado de flate.rpgle (FZ_BYTES)

// Descomprime el stream zlib de n bytes en *pS, que crece hasta max. En cuenta queda lo que se
// ha podido leer. *off si los datos estan rotos o no cabe. pT: zona de trabajo.
dcl-proc inflaEn;
  dcl-pi *n ind;
    p      pointer value;
    n      int(20) value;
    pT     pointer value;
    pS     pointer;
    cap    int(20);
    max    int(20) value;
    cuenta int(20);
  end-pi;
  dcl-s e  int(20) dim(64) based(pT);
  dcl-s ep pointer dim(64) based(pT);
  cuenta = 0;
  if not fzZlib(p : n);
    return *off;
  endif;
  fzEstrena(pT : p : n : 16);
  ep(FZ_SAL) = pS;
  e(FZ_TOPE) = cap - FZ_MARGEN;
  dow *on;
    fzSigue(pT);
    cuenta = e(FZ_TAM);
    if e(FZ_EST) >= 3;
      return e(FZ_EST) = 3 and cuenta <= max;
    elseif cuenta > e(FZ_TOPE);
      if not inCrece(pS : cap : cuenta : max);
        return *off;
      endif;
      ep(FZ_SAL) = pS;
      e(FZ_TOPE) = cap - FZ_MARGEN;
    endif;
  enddo;
  return *off;
end-proc;

dcl-proc inCrece;
  dcl-pi *n ind;
    pS   pointer;
    cap  int(20);
    pide int(20) value;
    max  int(20) value;
  end-pi;
  dcl-s c int(20);
  dcl-s q pointer;
  if pide > max;
    return *off;
  endif;
  c = %min(pide * 2 : max) + 1000;
  q = amplia(pS : c);
  if q = *null;
    return *off;
  endif;
  pS = q;
  cap = c;
  return *on;
end-proc;
