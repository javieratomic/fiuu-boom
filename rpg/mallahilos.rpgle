**FREE
// Fiuu-Boom: mallas en reticula (tipo 5) grandes, entre todos los hilos, y composicion de capas por hilos.
// Con millones de triangulos menores que un pixel, casi todos acaban tapados por otros. La reticula se parte en parches
// de 16 x 16 celdas y se apunta la caja de cada uno. Luego cada hilo coge un cuadro de 64 x 64 pixeles y
// lo pinta del ultimo parche al primero, solo donde aun no hay nada: cuando se llena, ha acabado. De
// cada pixel se guarda el numero del triangulo, y solo de los que se ven se calcula el color.

// Soltar cientos de MB cuesta decenas de milisegundos. Lo grande que ya no hace falta espera a la pagina siguiente,
// que muchas veces no la hay: entonces lo suelta el sistema al acabar.
dcl-c LU_TOPE  1073741824;   // bytes que pueden esperar
dcl-s luego    pointer dim(32);
dcl-s luN      int(10);
dcl-s luTam    int(20);

dcl-proc liberaLuego;
  dcl-pi *n;
    p   pointer value;
    tam int(20) value;
  end-pi;
  if p = *null;
    return;
  elseif luN >= 32 or tam > LU_TOPE - luTam;
    libera(p);
    return;
  endif;
  luN += 1;
  luego(luN) = p;
  luTam += tam;
end-proc;

dcl-proc liberaPendiente;
  dow luN > 0;
    libera(luego(luN));
    luN -= 1;
  enddo;
  luTam = 0;
end-proc;

dcl-c MR_LADO  16;           // celdas por lado de un parche
dcl-c MR_VERT  17;           // y vertices
dcl-c MR_CUAD  64;           // pixeles por lado de un cuadro

dcl-s mrDatos  pointer;
dcl-s mrCol    int(20);      // vertices por fila
dcl-s mrFil    int(20);      // filas de vertices
dcl-s mrPaso   int(20);      // bytes por vertice
dcl-s mrA      float(8) dim(6);     // de los 16 bits de cada coordenada a pixeles
dcl-s mrPF     int(20);      // filas de parches
dcl-s mrPC     int(20);      // y parches por fila
dcl-s mrCajas  pointer;      // cajas de los parches (pixeles x0 y0 x1 y1, sin llegar a los ultimos) y, detras, de sus filas
dcl-s mrEst    pointer;             // siguiente trabajo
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

// Primer pixel con el centro en v o mas alla
dcl-proc mrCentro;
  dcl-pi *n int(10);
    v float(8) value;
  end-pi;
  return %int(cTecho(mrLimita(v) - 0.5));
end-proc;

// Cajas de los parches de cada fila, con los extremos de sus coordenadas sin convertir
dcl-proc mrMide;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s pB  pointer;
  dcl-s pC  pointer;
  dcl-s b   uns(3) dim(4) based(pB);
  dcl-s caj int(10) dim(1) based(mrCajas);
  dcl-s r   int(10) dim(4) based(pC);
  dcl-s f   int(20);
  dcl-s k   int(20);
  dcl-s i   int(20);
  dcl-s j   int(20);
  dcl-s o   int(20);
  dcl-s c   int(10);
  dcl-s u   int(10);
  dcl-s v   int(10);
  dcl-s u0  int(10);
  dcl-s u1  int(10);
  dcl-s v0  int(10);
  dcl-s v1  int(10);
  dcl-s x0  float(8);
  dcl-s y0  float(8);
  dcl-s fx0 int(10);
  dcl-s fy0 int(10);
  dcl-s fx1 int(10);
  dcl-s fy1 int(10);
  dow *on;
    f = mrCoge(1 : 1);
    if f >= mrPF;
      leave;
    endif;
    fx0 = ancho;
    fy0 = alto;
    fx1 = 0;
    fy1 = 0;
    for i = f * MR_LADO to %min((f + 1) * MR_LADO : mrFil - 1);
      pB = mrDatos + i * mrCol * mrPaso;
      for k = 0 to mrPC - 1;
        pC = mrCajas + (f * mrPC + k) * 16;
        u0 = 65535;
        v0 = 65535;
        u1 = 0;
        v1 = 0;
        if i > f * MR_LADO;
          u0 = r(1);
          v0 = r(2);
          u1 = r(3);
          v1 = r(4);
        endif;
        for j = 0 to %min(MR_LADO : mrCol - 1 - k * MR_LADO);
          u = b(1) * 256 + b(2);
          v = b(3) * 256 + b(4);
          u0 = %min(u0 : u);
          u1 = %max(u1 : u);
          v0 = %min(v0 : v);
          v1 = %max(v1 : v);
          pB += mrPaso;
        endfor;
        pB -= mrPaso;                    // el ultimo vertice es el primero del siguiente
        r(1) = u0;
        r(2) = v0;
        r(3) = u1;
        r(4) = v1;
      endfor;
    endfor;
    for k = 0 to mrPC - 1;
      pC = mrCajas + (f * mrPC + k) * 16;
      u0 = r(1);
      v0 = r(2);
      u1 = r(3);
      v1 = r(4);
      // la caja en pixeles de la caja en coordenadas, y un poco mas por el redondeo
      o = (f * mrPC + k) * 4;
      for c = 0 to 1;
        x0 = %min(u0 * mrA(1 + c) : u1 * mrA(1 + c)) + %min(v0 * mrA(3 + c) : v1 * mrA(3 + c)) + mrA(5 + c);
        y0 = %max(u0 * mrA(1 + c) : u1 * mrA(1 + c)) + %max(v0 * mrA(3 + c) : v1 * mrA(3 + c)) + mrA(5 + c);
        caj(o + 1 + c) = mrCentro(x0 - 0.001);
        caj(o + 3 + c) = mrCentro(y0 + 0.001);
      endfor;
      fx0 = %min(fx0 : caj(o + 1));
      fy0 = %min(fy0 : caj(o + 2));
      fx1 = %max(fx1 : caj(o + 3));
      fy1 = %max(fy1 : caj(o + 4));
    endfor;
    o = (mrPF * mrPC + f) * 4;
    caj(o + 1) = fx0;
    caj(o + 2) = fy0;
    caj(o + 3) = fx1;
    caj(o + 4) = fy1;
  enddo;
  return *null;
end-proc;

// Los pixeles [a, z) de una fila de un cuadro que empieza en x0, un bit cada uno
dcl-proc mrBits;
  dcl-pi *n uns(20);
    a  int(10) value;
    z  int(10) value;
    x0 int(10) value;
  end-pi;
  dcl-s u uns(20) inz(0);
  a = %max(a - x0 : 0);
  z = %min(z - x0 : MR_CUAD);
  if z <= a;
    return 0;
  endif;
  return %shl(%shr(%bitnot(u) : 64 - (z - a)) : a);
end-proc;

// Donde corta el lado ab a la linea cy, o 1e8. Siempre de arriba abajo, como mCorte
dcl-proc mrCorte;
  dcl-pi *n float(8);
    ax   float(8) value;
    ay   float(8) value;
    bx   float(8) value;
    by1  float(8) value;
    cy   float(8) value;
  end-pi;
  dcl-s px1 float(8);
  dcl-s py1 float(8);
  dcl-s v   float(8);
  px1 = %si(ay <= cy : ax : bx);
  py1 = %si(ay <= cy : ay : by1);
  v = px1 + (cy - py1) * (%si(ay <= cy : bx : ax) - px1) / (%si(ay <= cy : by1 : ay) - py1);
  return %si((ay <= cy) <> (by1 <= cy) : v : 1e8);
end-proc;

// Pixeles de la linea cy, de los de un cuadro, cuyo centro cae en el triangulo, con la misma regla que triangulo()
dcl-proc mrTriangulo;
  dcl-pi *n uns(20);
    ax  float(8) value;
    ay  float(8) value;
    bx  float(8) value;
    by1 float(8) value;
    cx1 float(8) value;
    cy1 float(8) value;
    cy  float(8) value;
    x0  int(10) value;
  end-pi;
  dcl-s v1 float(8);
  dcl-s v2 float(8);
  dcl-s v3 float(8);
  dcl-s l float(8);
  dcl-s r float(8);
  if not (%abs((bx - ax) * (cy1 - ay) - (cx1 - ax) * (by1 - ay)) > 1e-12);
    return 0;
  endif;
  v1 = mrCorte(ax : ay : bx : by1 : cy);
  v2 = mrCorte(bx : by1 : cx1 : cy1 : cy);
  v3 = mrCorte(cx1 : cy1 : ax : ay : cy);
  l = %min(v1 : v2);
  l = %min(l : v3);
  r = %max(%si(v1 < 1e8 : v1 : -1e8) : %si(v2 < 1e8 : v2 : -1e8));
  r = %max(r : %si(v3 < 1e8 : v3 : -1e8));
  return mrBits(%int(cTecho(l - 0.5)) : %int(cTecho(r - 0.5)) : x0);
end-proc;

// Un parche sobre un cuadro, menos los pixeles de pL, que ya son de otra fila de parches: apunta los triangulos en pM y
// los pixeles que toca en pN. Los numeros van por filas de celdas, y un parche tiene varias: con los demas de
// su fila de parches gana el mayor.
dcl-proc mrParche;
  dcl-pi *n;
    f  int(20) value;        // fila y columna de parches
    k  int(20) value;
    x0 int(10) value;        // el cuadro
    y0 int(10) value;
    y1 int(10) value;
    pM pointer value;
    pL pointer value;
    pN pointer value;
  end-pi;
  dcl-s x   float(8) dim(289);
  dcl-s y   float(8) dim(289);
  dcl-s ix  int(10) dim(289);
  dcl-s iy  int(10) dim(289);
  dcl-s m   uns(10) dim(4096) based(pM);
  dcl-s l   uns(20) dim(64) based(pL);
  dcl-s n   uns(20) dim(64) based(pN);
  dcl-s t   uns(20) dim(64);             // los que ya no hay que mirar
  dcl-s pB  pointer;
  dcl-s b   uns(3) dim(4) based(pB);
  dcl-s nf  int(10);
  dcl-s nk  int(10);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s o   int(10);
  dcl-s q   int(10);
  dcl-s a   int(10);
  dcl-s z   int(10);
  dcl-s u   float(8);
  dcl-s v   float(8);
  dcl-s w   uns(20);
  dcl-s w1  uns(20);
  dcl-s w2  uns(20);
  dcl-s cy  float(8);
  dcl-s num uns(20);
  dcl-s c   int(10);
  copia(%addr(t) : pL : 512);
  nf = %int(%min(MR_LADO : mrFil - 1 - f * MR_LADO));
  nk = %int(%min(MR_LADO : mrCol - 1 - k * MR_LADO));
  for i = 0 to nf;
    pB = mrDatos + ((f * MR_LADO + i) * mrCol + k * MR_LADO) * mrPaso;
    o = i * MR_VERT + 1;
    for j = o to o + nk;
      u = b(1) * 256 + b(2);
      v = b(3) * 256 + b(4);
      x(j) = mrLimita(u * mrA(1) + v * mrA(3) + mrA(5));
      y(j) = mrLimita(u * mrA(2) + v * mrA(4) + mrA(6));
      ix(j) = %int(cTecho(x(j) - 0.5));
      iy(j) = %int(cTecho(y(j) - 0.5));
      pB += mrPaso;
    endfor;
  endfor;
  for i = nf - 1 downto 0;
    for j = nk - 1 downto 0;
      o = i * MR_VERT + j + 1;
      a = %max(%min(%min(iy(o) : iy(o + 1)) : %min(iy(o + MR_VERT) : iy(o + MR_VERT + 1))) : y0);
      z = %min(%max(%max(iy(o) : iy(o + 1)) : %max(iy(o + MR_VERT) : iy(o + MR_VERT + 1))) : y1);
      if a >= z;
        iter;
      endif;
      w = mrBits(%min(%min(ix(o) : ix(o + 1)) : %min(ix(o + MR_VERT) : ix(o + MR_VERT + 1))) :
                 %max(%max(ix(o) : ix(o + 1)) : %max(ix(o + MR_VERT) : ix(o + MR_VERT + 1))) : x0);
      for q = a to z - 1;
        w1 = %bitand(w : %bitnot(t(q - y0 + 1)));
        if w1 = 0;                       // los que podria tocar ya estan
          iter;
        endif;
        cy = q + 0.5;
        w2 = %bitand(w1 : mrTriangulo(x(o + 1) : y(o + 1) : x(o + MR_VERT + 1) : y(o + MR_VERT + 1) :
                                      x(o + MR_VERT) : y(o + MR_VERT) : cy : x0));
        w1 = %bitand(%bitand(w1 : %bitnot(w2)) : mrTriangulo(x(o) : y(o) : x(o + 1) : y(o + 1) :
                                                             x(o + MR_VERT) : y(o + MR_VERT) : cy : x0));
        num = ((f * MR_LADO + i) * (mrCol - 1) + k * MR_LADO + j) * 2 + 1;
        c = (q - y0) * MR_CUAD + 1;
        w1 = %bitor(w1 : w2);
        t(q - y0 + 1) = %bitor(t(q - y0 + 1) : w1);
        n(q - y0 + 1) = %bitor(n(q - y0 + 1) : w1);
        dow w1 <> 0;
          if %bitand(w1 : 1) <> 0;
            m(c) = %max(m(c) : num + %bitand(w2 : 1));
          endif;
          w1 = %shr(w1 : 1);
          w2 = %shr(w2 : 1);
          c += 1;
        enddo;
      endfor;
    endfor;
  endfor;
end-proc;

dcl-proc mrPeon;             // cuadros enteros
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s caj int(10) dim(1) based(mrCajas);
  dcl-s m   uns(10) dim(4096);
  dcl-s l   uns(20) dim(64);             // los pixeles que ya estan
  dcl-s nue uns(20) dim(64);             // y los de la fila de parches de ahora
  dcl-s todo uns(20);
  dcl-s n   int(20);
  dcl-s nx  int(20);
  dcl-s x0  int(10);
  dcl-s y0  int(10);
  dcl-s x1  int(10);
  dcl-s y1  int(10);
  dcl-s f   int(20);
  dcl-s k   int(20);
  dcl-s o   int(20);
  dcl-s q   int(10);
  dcl-s w   uns(20);
  dcl-s falta uns(20);
  nx = %div(ancho + MR_CUAD - 1 : MR_CUAD);
  dow *on;
    n = mrCoge(1 : 1);
    if n >= nx * %div(alto + MR_CUAD - 1 : MR_CUAD);
      leave;
    endif;
    x0 = %int(%rem(n : nx)) * MR_CUAD;
    y0 = %int(%div(n : nx)) * MR_CUAD;
    x1 = %min(x0 + MR_CUAD : ancho);
    y1 = %min(y0 + MR_CUAD : alto);
    todo = mrBits(x0 : x1 : x0);
    for q = 1 to MR_CUAD;
      l(q) = 0;
      nue(q) = 0;
    endfor;
    for q = 1 to MR_CUAD * MR_CUAD;
      m(q) = 0;
    endfor;
    falta = 1;
    for f = mrPF - 1 downto 0;
      o = (mrPF * mrPC + f) * 4;
      if caj(o + 1) >= x1 or caj(o + 2) >= y1 or caj(o + 3) <= x0 or caj(o + 4) <= y0;
        iter;
      endif;
      for k = mrPC - 1 downto 0;
        o = (f * mrPC + k) * 4;
        if caj(o + 1) >= x1 or caj(o + 2) >= y1 or caj(o + 3) <= x0 or caj(o + 4) <= y0;
          iter;
        endif;
        w = mrBits(caj(o + 1) : caj(o + 3) : x0);
        falta = 0;
        for q = %max(caj(o + 2) : y0) - y0 + 1 to %min(caj(o + 4) : y1) - y0;
          falta = %bitor(falta : %bitand(w : %bitnot(l(q))));
        endfor;
        if falta <> 0;
          mrParche(f : k : x0 : y0 : y1 : %addr(m) : %addr(l) : %addr(nue));
        endif;
      endfor;
      falta = 0;                         // esta lleno?
      for q = 1 to y1 - y0;
        l(q) = %bitor(l(q) : nue(q));
        falta = %bitor(falta : %bitand(todo : %bitnot(l(q))));
      endfor;
      if falta = 0;
        leave;
      endif;
    endfor;
    mrColores(%addr(m) : x0 : y0 : x1 : y1);
  enddo;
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

dcl-proc mrColores;          // los colores de un cuadro
  dcl-pi *n;
    pM pointer value;
    x0 int(10) value;
    y0 int(10) value;
    x1 int(10) value;
    y1 int(10) value;
  end-pi;
  dcl-s d   float(4) dim(1) based(mCapa);
  dcl-s tab float(8) dim(3072) based(pTabla);
  dcl-s m   uns(10) dim(4096) based(pM);
  dcl-s va  float(8) dim(5);
  dcl-s vb  float(8) dim(5);
  dcl-s vc  float(8) dim(5);
  dcl-s v   float(8) dim(3);
  dcl-s y   int(20);
  dcl-s x   int(10);
  dcl-s k   int(10);
  dcl-s nk  int(10) inz(3);
  dcl-s i   int(10);
  dcl-s c   int(20);
  dcl-s o   int(20);
  dcl-s num uns(10);
  dcl-s dx  float(8);
  dcl-s dy  float(8);
  dcl-s det float(8);
  dcl-s pb1 float(8);        // cuanto pesan los vertices b y c
  dcl-s pc1 float(8);
  dcl-s q   float(8);
  if mConFn or mEsp = E_GRIS;
    nk = 1;
  endif;
  for y = y0 to y1 - 1;
    for x = x0 to x1 - 1;
      num = m((y - y0) * MR_CUAD + x - x0 + 1);
      if num = 0;
        iter;
      endif;
      c = %shr(num - 1 : 1);
      c = c + %div(c : mrCol - 1);     // primer vertice de la celda
      if %bitand(num : 1) = 1;
        mrVertice(c : %addr(va) : nk);
        mrVertice(c + 1 : %addr(vb) : nk);
      else;
        mrVertice(c + 1 : %addr(va) : nk);
        mrVertice(c + mrCol + 1 : %addr(vb) : nk);
      endif;
      mrVertice(c + mrCol : %addr(vc) : nk);
      det = (vb(1) - va(1)) * (vc(2) - va(2)) - (vc(1) - va(1)) * (vb(2) - va(2));
      dx = x + 0.5 - va(1);
      dy = y + 0.5 - va(2);
      pb1 = (dx * (vc(2) - va(2)) - dy * (vc(1) - va(1))) / det;
      pc1 = (dy * (vb(1) - va(1)) - dx * (vb(2) - va(2))) / det;
      for k = 1 to nk;
        v(k) = entre(va(2 + k) + pb1 * (vb(2 + k) - va(2 + k)) + pc1 * (vc(2 + k) - va(2 + k)) : 0 : 1);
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
      o = (y * ancho + x) * 4;
      d(o + 1) = v(1);
      d(o + 2) = v(2);
      d(o + 3) = v(3);
      d(o + 4) = 1;
    endfor;
  endfor;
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
  mrPF = %div(mrFil - 1 + MR_LADO - 1 : MR_LADO);
  mrPC = %div(col - 1 + MR_LADO - 1 : MR_LADO);
  mrCajas = reserva((mrPC + 1) * mrPF * 16);
  bien = mrCajas <> *null;
  if bien;
    n = %max(1 : %min(numHilos : 64));
    enHilos(%paddr(mrMide) : n : mrEst);
    bien = est(1) >= mrPF;
  endif;
  if bien;
    est(1) = 0;
    enHilos(%paddr(mrPeon) : n : mrEst);
    n = %div(ancho + MR_CUAD - 1 : MR_CUAD) * %div(alto + MR_CUAD - 1 : MR_CUAD);
    bien = est(1) >= n;
  endif;
  libera(mrCajas);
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
