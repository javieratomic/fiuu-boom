**FREE
// Fiuu-Boom: el texto de una funcion PostScript larga y de rondas, leido entre todos los hilos.
//
// Se corta por espacios y cada trozo lo lee psCorre, que apunta sus pasos a la altura de su texto: hay sitio, porque
// un paso ocupa al menos dos letras. Luego se pasan juntos a otro sitio, tambien entre todos. Si un trozo se para antes de su final (una llave, un
// comentario, algo raro), hasta ahi vale lo leido, y sigue psCompila.

dcl-c TZ_MINIMO 200000;         // letras para que compense
dcl-c TZ_TROZOS 32;

dcl-s tzPide  ind;              // se puede; si luego no salen rondas, se vuelve a leer sin esto, que apunta las lineas
dcl-s tzHecho ind;
dcl-s tzBuf   pointer;
dcl-s tzIni   int(20) dim(33);  // donde empieza cada trozo
dcl-s tzPos   int(20) dim(32);  // hasta donde se ha leido
dcl-s tzPasos int(10) dim(32);  // y el ultimo paso apuntado
dcl-s tzVa    int(10) dim(33);  // donde va cada trozo al juntarlos
dcl-s tzOp    pointer;          // y a que programa
dcl-s tzVal   pointer;

// Parece larga y de rondas? Se ve por los modulos que hay en un trozo cualquiera
dcl-proc tzParece;
  dcl-pi *n ind;
    pBuf pointer value;
    n    int(20) value;
  end-pi;
  dcl-s b   uns(3) dim(1) based(pBuf);
  dcl-s i   int(20);
  dcl-s hay int(10) inz(0);
  if n < TZ_MINIMO;
    return *off;
  endif;
  for i = %div(n : 2) to %div(n : 2) + 2000;
    if (b(i) = 109 and b(i + 1) = 111 and b(i + 2) = 100) or (b(i) = 97 and b(i + 1) = 110 and b(i + 2) = 100);
      hay += 1;
    endif;
  endfor;
  return hay >= 20;
end-proc;

dcl-proc tzLee;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s k int(10);
  k = siguienteFila();
  dow k >= 0;
    tzPos(k + 1) = tzIni(k + 1);
    tzPasos(k + 1) = tzIni(k + 1);
    psCorre(tzBuf : tzIni(k + 2) + 24 : tzPos(k + 1) : *off : tzPasos(k + 1));
    k = siguienteFila();
  enddo;
  return *null;
end-proc;

dcl-proc tzJunta;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s k int(10);
  dcl-s n int(20);
  k = siguienteFila();
  dow k >= 0;
    n = tzVa(k + 2) - tzVa(k + 1);
    copia(tzOp + tzVa(k + 1) * 4 : pOp + tzIni(k + 1) * 4 : n * 4);
    copia(tzVal + tzVa(k + 1) * 8 : pVal + tzIni(k + 1) * 8 : n * 8);
    k = siguienteFila();
  enddo;
  return *null;
end-proc;

// Lee desde pos lo que pueda, y deja pos y nOps donde haya llegado
dcl-proc psTrozos;
  dcl-pi *n;
    pBuf pointer value;
    n    int(20) value;
    pos  int(20);
  end-pi;
  dcl-s b  uns(3) dim(1) based(pBuf);
  dcl-s k  int(10);
  dcl-s i  int(20);
  dcl-s ini int(20);
  tzHecho = *off;
  if not tzPide or numHilos < 2 or not tzParece(pBuf : n);
    return;
  endif;
  tzHecho = *on;
  tzBuf = pBuf;
  ini = pos;
  tzIni(1) = ini;
  for k = 1 to TZ_TROZOS;
    i = %max(tzIni(k) : ini + %div((n - 100 - ini) * k : TZ_TROZOS));
    dow i < n - 100 and b(i + 1) <> 32 and b(i + 1) <> 10 and b(i + 1) <> 13;
      i += 1;
    enddo;
    tzIni(k + 1) = i;
  endfor;
  lanzaObreros(%paddr(tzLee) : 0 : TZ_TROZOS : 1 : numHilos);
  tzLee(*null);
  esperaObreros();
  tzOp = reserva((n + 4) * 4);
  tzVal = reserva((n + 4) * 8);
  if tzOp = *null or tzVal = *null;
    libera(tzOp);
    libera(tzVal);
    return;                             // sin prisa, pues
  endif;
  tzVa(1) = nOps;                       // delante no hay nada: esto es lo primero que se lee
  k = 0;
  dow k < TZ_TROZOS;
    k += 1;
    tzVa(k + 1) = tzVa(k) + tzPasos(k) - tzIni(k);
    if tzPos(k) < tzIni(k + 1);
      leave;
    endif;
  enddo;
  lanzaObreros(%paddr(tzJunta) : 0 : k : 1 : numHilos);
  tzJunta(*null);
  esperaObreros();
  libera(pOp);
  libera(pVal);
  pOp = tzOp;
  pVal = tzVal;
  nOps = tzVa(k + 1);
  pos = tzPos(k);
end-proc;
