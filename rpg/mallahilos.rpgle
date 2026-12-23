**FREE
// Fiuu-Boom: mallas en reticula (tipo 5) grandes, entre todos los hilos, y composicion de capas por hilos.
// Con millones de triangulos menores que un pixel, casi ninguno toca el centro de uno. Cada hilo lleva los vertices
// de unas filas a pixeles, descarta de golpe las celdas que no rodean ningun centro y, de las demas, apunta en cada pixel
// el numero del triangulo, sin calcular su color. Los numeros siguen el orden de pintado, asi que
// gana el mayor de los que han apuntado los hilos, y solo de ese se calcula el color.

dcl-c MR_FILAS 16;           // filas de celdas que coge un hilo cada vez

dcl-s mrDatos  pointer;
dcl-s mrCol    int(20);      // vertices por fila
dcl-s mrFil    int(20);      // filas de vertices
dcl-s mrPaso   int(20);      // bytes por vertice
dcl-s mrA      float(8) dim(6);     // de los 16 bits de cada coordenada a pixeles
dcl-s mrCajas  pointer dim(64);     // los triangulos que apunta cada hilo
dcl-s mrEst    pointer;             // siguiente fila, siguiente hilo, mal
dcl-s mrCierre int(20) dim(16);

dcl-proc mrCoge;             // suma n al contador i y devuelve lo que habia
  dcl-pi *n int(20);
    i int(10) value;
    n int(20) value;
  end-pi;
  dcl-s est int(20) dim(8) based(mrEst);
  dcl-s v   int(20);
  cierreEcha(%addr(mrCierre));
  v = est(i);
  est(i) = v + n;
  cierreQuita(%addr(mrCierre));
  return v;
end-proc;

dcl-proc mrLimita;           // un NaN da el minimo
  dcl-pi *n float(8);
    v float(8) value;
  end-pi;
  v = %si(v > -10000000.0 : v : -10000000.0);
  return %si(v < 10000000.0 : v : 10000000.0);
end-proc;

// Vertices de una fila, a pixeles, con el primer centro de pixel a su derecha y por debajo
dcl-proc mrFila;
  dcl-pi *n;
    fila int(20) value;
    pX   pointer value;
    pY   pointer value;
    pI   pointer value;
    pJ   pointer value;
  end-pi;
  dcl-s pB pointer;
  dcl-s b  uns(3) dim(1) based(pB);
  dcl-s x  float(8) dim(1) based(pX);
  dcl-s y  float(8) dim(1) based(pY);
  dcl-s ix int(10) dim(1) based(pI);
  dcl-s iy int(10) dim(1) based(pJ);
  dcl-s i  int(20);
  dcl-s u  float(8);
  dcl-s v  float(8);
  dcl-s a1 float(8);
  dcl-s a2 float(8);
  dcl-s a3 float(8);
  dcl-s a4 float(8);
  dcl-s a5 float(8);
  dcl-s a6 float(8);
  dcl-s paso int(20);
  paso = mrPaso;
  pB = mrDatos + fila * mrCol * paso;
  a1 = mrA(1);
  a2 = mrA(2);
  a3 = mrA(3);
  a4 = mrA(4);
  a5 = mrA(5);
  a6 = mrA(6);
  for i = 1 to mrCol;
    u = b((i - 1) * paso + 1) * 256 + b((i - 1) * paso + 2);
    v = b((i - 1) * paso + 3) * 256 + b((i - 1) * paso + 4);
    x(i) = u * a1 + v * a3 + a5;
    y(i) = u * a2 + v * a4 + a6;
  endfor;
  for i = 1 to mrCol;
    x(i) = mrLimita(x(i));
    y(i) = mrLimita(y(i));
    ix(i) = %int(cTecho(x(i) - 0.5));
    iy(i) = %int(cTecho(y(i) - 0.5));
  endfor;
end-proc;

// Apunta el triangulo «num» en los pixeles cuyo centro cae dentro, con la misma regla que triangulo()
dcl-proc mrTriangulo;
  dcl-pi *n;
    ax  float(8) value;
    ay  float(8) value;
    bx  float(8) value;
    by1 float(8) value;
    cx1 float(8) value;
    cy1 float(8) value;
    y0  int(10) value;       // filas de pixeles que puede tocar
    y1  int(10) value;
    pM  pointer value;
    num uns(10) value;
  end-pi;
  dcl-s m  uns(10) dim(1) based(pM);
  dcl-s y  int(10);
  dcl-s x  int(10);
  dcl-s x0 int(10);
  dcl-s x1 int(10);
  dcl-s cy float(8);
  dcl-s l  float(8);
  dcl-s r  float(8);
  dcl-s v  float(8);
  dcl-s o  int(20);
  if not (%abs((bx - ax) * (cy1 - ay) - (cx1 - ax) * (by1 - ay)) > 1e-12);
    return;
  endif;
  for y = %max(y0 : 0) to %min(y1 : alto) - 1;
    cy = y + 0.5;
    l = 1e30;
    r = -1e30;
    if (ay <= cy) <> (by1 <= cy);
      v = %si(ay <= cy : ax + (cy - ay) * (bx - ax) / (by1 - ay) : bx + (cy - by1) * (ax - bx) / (ay - by1));
      l = %min(l : v);
      r = %max(r : v);
    endif;
    if (by1 <= cy) <> (cy1 <= cy);
      v = %si(by1 <= cy : bx + (cy - by1) * (cx1 - bx) / (cy1 - by1) : cx1 + (cy - cy1) * (bx - cx1) / (by1 - cy1));
      l = %min(l : v);
      r = %max(r : v);
    endif;
    if (cy1 <= cy) <> (ay <= cy);
      v = %si(cy1 <= cy : cx1 + (cy - cy1) * (ax - cx1) / (ay - cy1) : ax + (cy - ay) * (cx1 - ax) / (cy1 - ay));
      l = %min(l : v);
      r = %max(r : v);
    endif;
    x0 = %int(entre(cTecho(l - 0.5) : 0 : ancho));
    x1 = %int(entre(cTecho(r - 0.5) : 0 : ancho));
    o = y;
    o = o * ancho;
    for x = x0 + 1 to x1;
      m(o + x) = num;
    endfor;
  endfor;
end-proc;

dcl-proc mrPeon;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s p1   pointer;        // dos filas: x, y, y sus centros
  dcl-s p2   pointer;
  dcl-s pY1  pointer;
  dcl-s pY2  pointer;
  dcl-s pI1  pointer;
  dcl-s pI2  pointer;
  dcl-s pJ1  pointer;
  dcl-s pJ2  pointer;
  dcl-s pLis pointer;
  dcl-s est  int(20) dim(8) based(mrEst);
  dcl-s pV   pointer;
  dcl-s pT   pointer;
  dcl-s x1   float(8) dim(1) based(p1);
  dcl-s x2   float(8) dim(1) based(p2);
  dcl-s y1   float(8) dim(1) based(pY1);
  dcl-s y2   float(8) dim(1) based(pY2);
  dcl-s i1   int(10) dim(1) based(pI1);
  dcl-s i2   int(10) dim(1) based(pI2);
  dcl-s j1   int(10) dim(1) based(pJ1);
  dcl-s j2   int(10) dim(1) based(pJ2);
  dcl-s lis  int(10) dim(1) based(pLis);
  dcl-s pM   pointer;
  dcl-s tam  int(20);
  dcl-s f    int(20);
  dcl-s f0   int(20);
  dcl-s i    int(10);
  dcl-s k    int(10);
  dcl-s n    int(10);
  dcl-s col  int(10);
  dcl-s num  uns(20);
  dcl-s a    int(10);
  dcl-s b    int(10);
  col = %int(mrCol);
  tam = mrCol + 8;
  pV = reserva(tam * 52);
  f = ancho;
  pM = reservaCeros(f * alto : 4);
  mrCajas(%int(mrCoge(2 : 1)) + 1) = pM;
  if pV = *null or pM = *null;
    libera(pV);
    mrCoge(3 : 1);
    return *null;
  endif;
  p1 = pV;
  p2 = pV + tam * 24;
  pLis = pV + tam * 48;
  dow *on;
    f0 = mrCoge(1 : MR_FILAS);
    if f0 >= mrFil - 1;
      leave;
    endif;
    for f = f0 to %min(f0 + MR_FILAS : mrFil - 1);
      mrFila(f : p2 : p2 + tam * 8 : p2 + tam * 16 : p2 + tam * 20);
      if f > f0;
        pY1 = p1 + tam * 8;
        pY2 = p2 + tam * 8;
        pI1 = p1 + tam * 16;
        pI2 = p2 + tam * 16;
        pJ1 = p1 + tam * 20;
        pJ2 = p2 + tam * 20;
        // si los cuatro vertices caen entre los mismos centros, la celda no pinta nada
        n = 0;
        for i = 1 to col - 1;
          a = %bitor(%bitor(%bitxor(i1(i) : i1(i + 1)) : %bitxor(i1(i) : i2(i))) : %bitxor(i1(i) : i2(i + 1)));
          b = %bitor(%bitor(%bitxor(j1(i) : j1(i + 1)) : %bitxor(j1(i) : j2(i))) : %bitxor(j1(i) : j2(i + 1)));
          lis(n + 1) = i;
          n += %si(a <> 0 : %si(b <> 0 : 1 : 0) : 0);
        endfor;
        num = f - 1;
        num = num * (mrCol - 1);
        for k = 1 to n;
          i = lis(k);
          mrTriangulo(x1(i) : y1(i) : x1(i + 1) : y1(i + 1) : x2(i) : y2(i) :
                      %min(j1(i) : %min(j1(i + 1) : j2(i))) : %max(j1(i) : %max(j1(i + 1) : j2(i))) :
                      pM : (num + i) * 2 - 1);
          mrTriangulo(x1(i + 1) : y1(i + 1) : x2(i + 1) : y2(i + 1) : x2(i) : y2(i) :
                      %min(j1(i + 1) : %min(j2(i + 1) : j2(i))) : %max(j1(i + 1) : %max(j2(i + 1) : j2(i))) :
                      pM : (num + i) * 2);
        endfor;
      endif;
      pT = p1;
      p1 = p2;
      p2 = pT;
    endfor;
  enddo;
  libera(pV);
  return *null;
end-proc;

// Vertice de un triangulo que se ve: x, y y sus colores, como mPunto y mColor
dcl-proc mrVertice;
  dcl-pi *n;
    cual int(20) value;
    pV   pointer value;
    nk   int(10) value;
  end-pi;
  dcl-s pB pointer;
  dcl-s b  uns(3) dim(1) based(pB);
  dcl-s v  float(8) dim(5) based(pV);
  dcl-s u  float(8);
  dcl-s w  float(8);
  dcl-s k  int(10);
  pB = mrDatos + cual * mrPaso;
  u = b(1) * 256 + b(2);
  w = b(3) * 256 + b(4);
  v(1) = mrLimita(u * mrA(1) + w * mrA(3) + mrA(5));
  v(2) = mrLimita(u * mrA(2) + w * mrA(4) + mrA(6));
  for k = 1 to nk;
    if mBk = 8;
      u = b(4 + k) / 255;
    else;
      u = (b(3 + 2 * k) * 256 + b(4 + 2 * k)) / 65535;
    endif;
    if not mConFn;           // con funcion, el parametro va de 0 a 1 entre los extremos de /Decode
      u = entre(mDec(2 * k + 3) + u * (mDec(2 * k + 4) - mDec(2 * k + 3)) : 0 : 1);
    elseif mDec(6) = mDec(5);
      u = 0;
    endif;
    v(2 + k) = u;
  endfor;
end-proc;

dcl-proc mrColores;          // filas de pixeles: junta lo de los hilos y calcula los colores
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s pM  pointer;
  dcl-s pZ  pointer;
  dcl-s est int(20) dim(8) based(mrEst);
  dcl-s d   float(4) dim(1) based(mCapa);
  dcl-s tab float(8) dim(3072) based(pTabla);
  dcl-s m   uns(10) dim(1) based(pM);
  dcl-s z   uns(10) dim(1) based(pZ);
  dcl-s va  float(8) dim(5);
  dcl-s vb  float(8) dim(5);
  dcl-s vc  float(8) dim(5);
  dcl-s v   float(8) dim(3);
  dcl-s y   int(20);
  dcl-s x   int(10);
  dcl-s h   int(10);
  dcl-s k   int(10);
  dcl-s nk  int(10) inz(3);
  dcl-s i   int(10);
  dcl-s c   int(20);
  dcl-s o   int(20);
  dcl-s dx  float(8);
  dcl-s dy  float(8);
  dcl-s det float(8);
  dcl-s gx  float(8);
  dcl-s gy  float(8);
  dcl-s q   float(8);
  if mConFn or mEsp = E_GRIS;
    nk = 1;
  endif;
  dow *on;
    y = mrCoge(1 : 1);
    if y >= alto;
      leave;
    endif;
    pM = mrCajas(1) + y * ancho * 4;
    for h = 2 to %int(est(2));
      pZ = mrCajas(h) + y * ancho * 4;
      for x = 1 to ancho;
        m(x) = %max(m(x) : z(x));
      endfor;
    endfor;
    for x = 1 to ancho;
      if m(x) = 0;
        iter;
      endif;
      c = %shr(m(x) - 1 : 1);
      c = c + %div(c : mrCol - 1);     // primer vertice de la celda
      if %bitand(m(x) : 1) = 1;
        mrVertice(c : %addr(va) : nk);
        mrVertice(c + 1 : %addr(vb) : nk);
        mrVertice(c + mrCol : %addr(vc) : nk);
      else;
        mrVertice(c + 1 : %addr(va) : nk);
        mrVertice(c + mrCol + 1 : %addr(vb) : nk);
        mrVertice(c + mrCol : %addr(vc) : nk);
      endif;
      det = (vb(1) - va(1)) * (vc(2) - va(2)) - (vc(1) - va(1)) * (vb(2) - va(2));
      dx = x - 0.5 - va(1);
      dy = y + 0.5 - va(2);
      for k = 1 to nk;
        gx = ((vb(2 + k) - va(2 + k)) * (vc(2) - va(2)) - (vc(2 + k) - va(2 + k)) * (vb(2) - va(2))) / det;
        gy = ((vc(2 + k) - va(2 + k)) * (vb(1) - va(1)) - (vb(2 + k) - va(2 + k)) * (vc(1) - va(1))) / det;
        v(k) = entre(va(2 + k) + gx * dx + gy * dy : 0 : 1);
      endfor;
      if mConFn;
        q = v(1) * 1023;
        i = %min(%int(q) : 1022);
        q = q - i;
        for k = 1 to 3;
          v(k) = tab((k - 1) * TANDA + i + 1) * (1 - q) + tab((k - 1) * TANDA + i + 2) * q;
        endfor;
      elseif nk = 1;
        v(2) = v(1);
        v(3) = v(1);
      endif;
      o = (y * ancho + x - 1) * 4;
      d(o + 1) = v(1);
      d(o + 2) = v(2);
      d(o + 3) = v(3);
      d(o + 4) = 1;
    endfor;
  enddo;
  return *null;
end-proc;

// Dibuja en mCapa la reticula de «datos», si es grande y de coordenadas de 16 bits y colores RGB, grises o de funcion.
// *off si no es el caso (y hay que ir por mReticula).
dcl-proc mallaHilos;
  dcl-pi *n ind;
    datos pointer value;
    tam   int(20) value;
    col   int(20) value;
  end-pi;
  dcl-s est int(20) dim(8) based(mrEst);
  dcl-s i   int(10);
  dcl-s n   int(10);
  dcl-s ex  float(8);
  dcl-s ey  float(8);
  dcl-s bien ind;
  if mBc <> 16 or (mBk <> 8 and mBk <> 16) or col < 2 or col > 10000000
     or (not mConFn and mEsp <> E_RGB and mEsp <> E_GRIS);
    return *off;
  endif;
  mrPaso = 4 + mComp * %div(mBk : 8);
  mrCol = col;
  mrFil = %div(tam : col * mrPaso);
  if mrFil < 2 or (mrFil - 1) * (col - 1) < 50000 or (mrFil - 1) * (col - 1) > 2000000000;
    return *off;
  endif;
  mrDatos = datos;
  ex = (mDec(2) - mDec(1)) / 65535;
  ey = (mDec(4) - mDec(3)) / 65535;
  mrA(1) = ex * mMat(1);
  mrA(2) = ex * mMat(2);
  mrA(3) = ey * mMat(3);
  mrA(4) = ey * mMat(4);
  mrA(5) = mDec(1) * mMat(1) + mDec(3) * mMat(3) + mMat(5);
  mrA(6) = mDec(1) * mMat(2) + mDec(3) * mMat(4) + mMat(6);
  mrEst = reservaCeros(8 : 8);
  if mrEst = *null;
    return *off;
  endif;
  cierreInicia(%addr(mrCierre) : *null);
  n = %max(1 : %min(numHilos : 64));
  ex = ancho;
  n = %max(1 : %min(n : %int(268435456 / (ex * alto))));    // 1 GB de numeros, como mucho
  enHilos(%paddr(mrPeon) : n : mrEst);
  bien = est(3) = 0 and est(1) >= mrFil - 1;
  if bien;
    est(1) = 0;
    enHilos(%paddr(mrColores) : n : mrEst);
    bien = est(1) >= alto;
  endif;
  for i = 1 to %int(est(2));
    libera(mrCajas(i));
  endfor;
  libera(mrEst);
  mrEst = *null;
  return bien;
end-proc;

// ------------------------------------------------------------------ la ultima malla grande, por si se repite
dcl-s maCapa  pointer;
dcl-s maSh    int(20);
dcl-s maMat   float(8) dim(6);
dcl-s maPat   ind;
dcl-s maEsp   int(20);
dcl-s maAncho int(10);
dcl-s maAlto  int(10);

dcl-proc mallaGuardada;      // la capa, si es la misma malla con la misma matriz
  dcl-pi *n pointer;
    sh       int(20) value;
    pM       pointer value;
    esPatron ind value;
  end-pi;
  dcl-s m float(8) dim(6) based(pM);
  dcl-s i int(10);
  if maCapa = *null or maSh <> sh or maPat <> esPatron or maEsp <> mEsp or maAncho <> ancho or maAlto <> alto;
    return *null;
  endif;
  for i = 1 to 6;
    if maMat(i) <> m(i);
      return *null;
    endif;
  endfor;
  return maCapa;
end-proc;

dcl-proc guardaMalla;
  dcl-pi *n;
    capa     pointer value;
    sh       int(20) value;
    pM       pointer value;
    esPatron ind value;
  end-pi;
  libera(maCapa);
  maCapa = capa;
  maSh = sh;
  maPat = esPatron;
  maEsp = mEsp;
  maAncho = ancho;
  maAlto = alto;
  copia(%addr(maMat) : pM : 48);
end-proc;

dcl-proc sueltaCapa;         // la que esta guardada no se libera
  dcl-pi *n;
    capa pointer value;
  end-pi;
  if capa <> maCapa;
    libera(capa);
  endif;
end-proc;

// ------------------------------------------------------------------ componer una capa entera
dcl-proc chPeon;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s pO   pointer;
  dcl-s pD   pointer;
  dcl-s pR   pointer;
  dcl-s pM   pointer;
  dcl-s o    float(4) dim(1) based(pO);
  dcl-s d    float(4) dim(1) based(pD);
  dcl-s rec  uns(3) dim(1) based(pR);
  dcl-s mas  float(4) dim(1) based(pM);
  dcl-s b    float(8) dim(3);
  dcl-s s    float(8) dim(3);
  dcl-s c    float(8) dim(3);
  dcl-s y    int(20);
  dcl-s t    int(20);
  dcl-s x    int(10);
  dcl-s i    int(10);
  dcl-s k    int(10);
  dcl-s modo int(10);
  dcl-s f    float(8);
  dcl-s oa   float(8);
  dcl-s ab   float(8);
  modo = %int(g(G_FUSION));
  dow *on;
    y = mrCoge(1 : 1);
    if y >= g(G_REC + 4);
      leave;
    endif;
    t = y * ancho;
    pO = pFuCapa + t * 16;
    pD = pCapa + t * 16;
    pR = *null;
    if pRecorte(nivel) <> *null;
      pR = pRecorte(nivel) + t;
    endif;
    pM = *null;
    if pSuave(nivel) <> *null;
      pM = pSuave(nivel) + t * 4;
    endif;
    for x = %int(g(G_REC + 1)) + 1 to %int(g(G_REC + 3));
      i = (x - 1) * 4;
      oa = o(i + 4);
      f = fuAlfa;
      if pR <> *null;
        f = f * rec(x) / 255;
      endif;
      if pM <> *null;
        f = f * mas(x);
      endif;
      if f * oa <= 0;
        iter;
      endif;
      ab = d(i + 4);
      if modo > 0 and ab > 0;
        for k = 1 to 3;
          b(k) = d(i + k) / ab;
          s(k) = o(i + k) / oa;
        endfor;
        fundeTres(modo : %addr(b) : %addr(s) : %addr(c));
        f = f * oa;
        for k = 1 to 3;
          d(i + k) = d(i + k) * (1 - f) + f * ((1 - ab) * s(k) + ab * c(k));
        endfor;
      else;                            // o ya viene multiplicado por su alfa
        for k = 1 to 3;
          d(i + k) = d(i + k) * (1 - f * oa) + f * o(i + k);
        endfor;
        f = f * oa;
      endif;
      d(i + 4) = ab + f - ab * f;
    endfor;
  enddo;
  return *null;
end-proc;

// pintaTodo con otra capa como fuente, por hilos. *off si no compensa o no es el caso.
dcl-proc capaHilos;
  dcl-pi *n ind;
  end-pi;
  dcl-s est int(20) dim(8) based(mrEst);
  dcl-s i   int(10);
  dcl-s bien ind;
  if fuente <> F_CAPA or capaKo or oculto > 0 or numHilos < 2
     or (g(G_REC + 3) - g(G_REC + 1)) * (g(G_REC + 4) - g(G_REC + 2)) < %si(g(G_FUSION) = 0 : 900000 : 200000);
    return *off;
  endif;
  mrEst = reservaCeros(8 : 8);
  if mrEst = *null;
    return *off;
  endif;
  cierreInicia(%addr(mrCierre) : *null);
  est(1) = %int(g(G_REC + 2));
  enHilos(%paddr(chPeon) : %min(numHilos : 16) : mrEst);
  bien = est(1) >= g(G_REC + 4);       // si no se ha creado ningun hilo, nadie lo ha hecho
  libera(mrEst);
  mrEst = *null;
  return bien;
end-proc;
