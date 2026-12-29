**FREE
// Fiuu-Boom: imagenes de menos de un pixel de alto o de ancho, una detras de otra. Hay quien parte las suyas en tiras asi, y cada
// tira en trozos si por medio no hay nada.
// Cada una tapa un trozo del pixel, y todos distintos: lo tapado se suma. Mezclandolas como si cada una cayera sobre todo el
// pixel, entre tiras asomaria el fondo. Aqui se recuerda lo que las anteriores han dejado en cada pixel, y la siguiente
// se pone de modo que salga
//     fondo x (1 - lo tapado entre todas) + suma de (lo que tapa cada una x su color)
// que no destine, no engorda por fuera y sigue siendo la media de las tiras. Si algo pinta el pixel entre medias, se empieza
// de nuevo: se sabe porque ya no esta como se dejo.

dcl-c RJ_FINA   1.0;                   // menos de estos pixeles
dcl-c RJ_CAMPOS 11;                    // de cada pixel: tira, fila (o columna), tapado, color sumado (3), como quedo (4), tapado por esa tira
dcl-s rjVa    ind;                     // se esta pintando una
dcl-s rjPie   ind;                     // va de pie: fina de ancho
dcl-s rjTurno int(10);                 // las tiras que van
dcl-s rjIni   int(10);                 // la primera de las que no se pisan
dcl-s rjPaso  int(10);                 // hacia donde van: 1, -1, o 0 si aun no se sabe
dcl-s rjCapa  pointer;                 // donde se pinto la ultima,
dcl-s rjDe    float(8);                // y de donde a donde va su tira, en pixeles
dcl-s rjA     float(8);
dcl-s pRj     pointer;                 // cuatro filas (o columnas) de pixeles
dcl-s rjLado  int(10);

// Antes de rasterizar una imagen: es de estas? sigue a la anterior?
dcl-proc rjEmpieza;
  dcl-s c     float(8) dim(4);
  dcl-s an    float(8);
  dcl-s al    float(8);
  dcl-s tol   float(8);
  dcl-s pie   ind;
  dcl-s paso  int(10);
  rjVa = *off;
  if g(G_FUSION) <> 0 or capaKo or apuntando or oculto > 0
     or not ((g(2) = 0 and g(3) = 0) or (g(1) = 0 and g(4) = 0));
    return;
  endif;
  c(1) = g(5) + %min(0 : g(1) + g(3));
  c(2) = g(6) + %min(0 : g(2) + g(4));
  c(3) = g(5) + %max(0 : g(1) + g(3));
  c(4) = g(6) + %max(0 : g(2) + g(4));
  an = c(3) - c(1);
  al = c(4) - c(2);
  if not (%min(an : al) < RJ_FINA);
    return;
  endif;
  pie = an < al;
  if rjLado < %max(ancho : alto);
    libera(pRj);
    rjLado = %max(ancho : alto);
    pRj = reservaCeros(aEnt64(rjLado) * 4 * RJ_CAMPOS : 4);
    rjCapa = *null;
    if pRj = *null;                    // se pinta como cualquier otra
      rjLado = 0;
      return;
    endif;
  endif;
  tol = %min(0.1 : %min(an : al) / 4);
  if pie;                              // de donde a donde, a lo fino
    c(2) = c(1);
    c(4) = c(3);
  endif;
  if rjCapa <> pCapa or pie <> rjPie;
    paso = 0;
  elseif %abs(c(2) - rjDe) < tol and %abs(c(4) - rjA) < tol;
    paso = 2;                          // otro trozo de la misma tira
  else;                                // otra tira, sin pisar la anterior
    paso = %si(c(2) > rjA - tol : 1 : %si(c(4) < rjDe + tol : -1 : 0));
  endif;
  if paso <> 2;
    rjTurno += 1;
    rjDe = c(2);
    rjA = c(4);
    if paso = 0 or paso = -rjPaso;     // desde el principio
      rjIni = rjTurno;
      paso = 0;
    endif;
    rjPaso = paso;
  endif;
  rjPie = pie;
  rjCapa = pCapa;
  rjVa = *on;
end-proc;

// Mezcla los pixeles [a, z) de la fila y: pD, la fila de la capa; pP, lo que pesa cada uno; el color, en pFila
dcl-proc rjMezcla;
  dcl-pi *n;
    y  int(10) value;
    a  int(10) value;
    z  int(10) value;
    pD pointer value;
    pP pointer value;
  end-pi;
  dcl-s d   float(4) dim(1) based(pD);
  dcl-s p   float(4) dim(1) based(pP);
  dcl-s fil float(4) dim(1) based(pFila);
  dcl-s pE  pointer;
  dcl-s e   float(4) dim(RJ_CAMPOS) based(pE);
  dcl-s n   int(10) dim(2) based(pE);
  dcl-s x   int(10);
  dcl-s k   int(10);
  dcl-s fino int(10);                  // la fila, o la columna si va de pie
  dcl-s w   float(4);
  dcl-s f   float(4);
  dcl-s hay float(4);                  // lo que han tapado las anteriores
  dcl-s c   float(4);
  dcl-s vale ind;
  dcl-s ya   float(4);                  // lo que ya ha tapado esta tira
  for x = a to z - 1;
    w = p(x + 1) * fil(4 * x + 4);
    if w <= 0;
      iter;
    endif;
    fino = %si(rjPie : x : y);
    pE = pRj + (aEnt64(%bitand(fino : 3)) * rjLado + %si(rjPie : y : x)) * RJ_CAMPOS * 4;
    vale = n(1) >= rjIni and n(2) = fino and e(3) < 0.999;
    for k = 1 to 4;
      vale = vale and %abs(e(6 + k) - d(4 * x + k)) < 0.003;       // la capa puede haber pasado por bytes
    endfor;
    ya = 0;
    if vale and n(1) = rjTurno;          // otro trozo: si no caben los dos, es que se pisan
      ya = e(11);
      vale = ya + w < 0.01 + %min(rjA : fino + 1) - %max(rjDe : fino);
    endif;
    if not vale;
      ya = 0;
      for k = 3 to 6;
        e(k) = 0;
      endfor;
    endif;
    hay = e(3);
    f = 1;
    if hay + w < 0.999;
      f = w / (1 - hay);
    endif;
    w = %min(w : 1 - hay);
    for k = 1 to 3;
      c = fil(4 * x + k);
      d(4 * x + k) = d(4 * x + k) * (1 - f) + (e(3 + k) + (1 - hay) * c) * f;
      e(3 + k) = e(3 + k) + w * c;
      e(6 + k) = d(4 * x + k);
    endfor;
    d(4 * x + 4) = d(4 * x + 4) * (1 - f) + f;
    e(10) = d(4 * x + 4);
    e(3) = hay + w;
    e(11) = ya + w;
    n(1) = rjTurno;
    n(2) = fino;
  endfor;
end-proc;
