**FREE
// Fiuu-Boom: sombreados de malla. Tipos 4 y 5 (triangulos de Gouraud) y 6 y 7 (parches de Coons
// y tensoriales). Se dibujan en una capa del tamano de la pagina, que luego se compone: solo lo tocado, que puede haber miles de
// mallas pequenas. Las de tipo 5 se guardan enteras (mallahilos.rpgle).

dcl-s mP      pointer;       // datos
dcl-s mN      int(20);       // en bits
dcl-s mPos    int(20);
dcl-s mCapa   pointer;
dcl-s mToca   pointer;       // lo tocado de cada fila de la capa (como en capaMarca), o *null si no se apunta
dcl-s mMat    float(8) dim(6);
dcl-s mX0     int(10);       // donde se pinta: lo demas de la capa no se va a ver
dcl-s mY0     int(10);
dcl-s mX1     int(10);
dcl-s mY1     int(10);
dcl-s mConFn  ind;           // el color es un numero para /Function
dcl-s mBc     int(10);       // bits por coordenada, componente y bandera
dcl-s mBk     int(10);
dcl-s mBf     int(10);
dcl-s mDec    float(8) dim(72);
dcl-s mComp   int(10);
dcl-s mEsp    int(20);
dcl-s pMcol   pointer;       // lote para convertir un color
dcl-s mTinta  int(10);       // si se interpola en su espacio y no en RGB, los componentes van de tres en tres: el primero de ahora, o 0
dcl-s mMez    int(10);       // cuantos se interpolan: los de cada vertice o, si trae un indice, los de la base de su paleta
dcl-s mPal    pointer;       // esa paleta, si la hay
dcl-s mPalTam int(20);
dcl-s mPalMax int(10);

dcl-proc mBits;
  dcl-pi *n uns(20);
    n int(10) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(mP);
  dcl-s v uns(20) inz(0);
  dcl-s k int(10);
  dcl-s o int(20);
  o = %shr(mPos : 3);
  if n > 0 and n <= 32 and o * 8 + 64 <= mN;     // de una vez, lo corriente
    for k = 1 to 8;
      v = %bitor(%shl(v : 8) : b(o + k));
    endfor;
    v = %shr(%shl(v : %int(%bitand(mPos : 7))) : 64 - n);
    mPos += n;
    return v;
  endif;
  dow n > 0;
    k = %min(n : 8 - %int(%rem(mPos : 8)));
    v = %shl(v : k);
    if mPos < mN;
      v += %bitand(%shr(b(%div(mPos : 8) + 1) : 8 - %rem(mPos : 8) - k) : %shl(1 : k) - 1);
    endif;
    mPos += k;
    n -= k;
  enddo;
  return v;
end-proc;

dcl-proc mNumero;            // un valor de n bits, llevado a su /Decode
  dcl-pi *n float(8);
    n int(10) value;
    i int(10) value;         // pareja de /Decode, desde 0
  end-pi;
  dcl-s m float(8);
  m = %shl(aEnt64(1) : n) - 1;
  return mDec(2 * i + 1) + mBits(n) * (mDec(2 * i + 2) - mDec(2 * i + 1)) / m;
end-proc;

dcl-proc mPunto;             // a pixeles
  dcl-pi *n;
    pP pointer value;        // x, y
  end-pi;
  dcl-s p float(8) dim(2) based(pP);
  dcl-s x float(8);
  dcl-s y float(8);
  x = mNumero(mBc : 0);
  y = mNumero(mBc : 1);
  p(1) = entre(x * mMat(1) + y * mMat(3) + mMat(5) : -1e7 : 1e7);
  p(2) = entre(x * mMat(2) + y * mMat(4) + mMat(6) : -1e7 : 1e7);
end-proc;

dcl-proc mColor;             // r g b, o el parametro de la funcion entre 0 y 1
  dcl-pi *n;
    pC pointer value;
  end-pi;
  dcl-s c float(8) dim(3) based(pC);
  dcl-s t float(8) dim(1) based(pMcol);
  dcl-s v float(8) dim(MAXCOMP);
  dcl-s pal uns(3) dim(1) based(mPal);
  dcl-s k int(10);
  dcl-s l int(10);
  if mConFn;
    c(1) = 0;
    v(1) = mNumero(mBk : 2);
    if mDec(6) <> mDec(5);
      c(1) = (v(1) - mDec(5)) / (mDec(6) - mDec(5));
    endif;
    return;
  endif;
  for k = 1 to mComp;
    v(k) = mNumero(mBk : 1 + k);
  endfor;
  if mTinta > 0;
    for k = 1 to 3;
      c(k) = 0;
      if mPal <> *null;
        l = %int(entre(v(1) : 0 : mPalMax)) * mMez + mTinta + k - 1;
        if mTinta + k - 1 <= mMez and l <= mPalTam;
          c(k) = pal(l) / 255.0;
        endif;
      elseif mTinta + k - 1 <= mMez;
        l = 2 * (mTinta + k);
        if mDec(l + 2) <> mDec(l + 1);
          c(k) = (v(mTinta + k - 1) - mDec(l + 1)) / (mDec(l + 2) - mDec(l + 1));
        endif;
      endif;
    endfor;
    return;
  endif;
  if mEsp = E_RGB;
    for k = 1 to 3;
      c(k) = entre(v(k) : 0 : 1);
    endfor;
    return;
  elseif mEsp = E_GRIS;
    for k = 1 to 3;
      c(k) = entre(v(1) : 0 : 1);
    endfor;
    return;
  endif;
  if colorVisto(mEsp : %addr(v) : mComp : pC);
    return;
  endif;
  for k = 1 to mComp;
    t((k - 1) * TANDA + 1) = v(k);
  endfor;
  lote = 1;                          // un solo color
  if aRgb(mEsp : pMcol : pMcol + MAXCOMP * BYTESV : 0);
    copiaColor(pMcol + MAXCOMP * BYTESV : pC);
    colorApunta(mEsp : %addr(v) : mComp : pC);
  endif;
  lote = TANDA;
end-proc;

dcl-proc mAlinea;
  mPos = %div(mPos + 7 : 8) * 8;
end-proc;

// Triangulo con los pixeles cuyo centro cae dentro; un lado compartido es de uno solo de los dos
dcl-proc triangulo;
  dcl-pi *n;
    pA pointer value;        // x y c1 c2 c3 cada vertice
    pB pointer value;
    pC pointer value;
    f0 int(10) value;        // solo en las filas [f0, f1)
    f1 int(10) value;
  end-pi;
  dcl-s a   float(8) dim(5) based(pA);
  dcl-s b   float(8) dim(5) based(pB);
  dcl-s c   float(8) dim(5) based(pC);
  dcl-s d   float(4) dim(1) based(mCapa);
  dcl-s tab float(8) dim(3072) based(pTabla);
  dcl-s y0  int(10);
  dcl-s y1  int(10);
  dcl-s x0  int(10);
  dcl-s x1  int(10);
  dcl-s y   int(10);
  dcl-s x   int(10);
  dcl-s k   int(10);
  dcl-s o   int(20);
  dcl-s cy  float(8);
  dcl-s l   float(8);
  dcl-s r   float(8);
  dcl-s det float(8);
  dcl-s gx  float(8) dim(3);
  dcl-s gy  float(8) dim(3);
  dcl-s v   float(8) dim(3);
  dcl-s nk  int(10) inz(3);
  dcl-s q   float(8);
  dcl-s i   int(10);
  dcl-s to  int(10) dim(1) based(mToca);
  dcl-s ax  float(8);
  dcl-s ay  float(8);
  dcl-s a3  float(8) dim(3);
  dcl-s dx  float(8);
  dcl-s dy  float(8);
  y0 = %int(entre(cTecho(%min(a(2) : %min(b(2) : c(2))) - 0.5) : f0 : f1));
  y1 = %int(entre(cTecho(%max(a(2) : %max(b(2) : c(2))) - 0.5) : f0 : f1));
  if y0 >= y1;
    return;
  endif;
  det = (b(1) - a(1)) * (c(2) - a(2)) - (c(1) - a(1)) * (b(2) - a(2));
  if not (%abs(det) > 1e-12);
    return;
  endif;
  if mConFn;
    nk = 1;
  endif;
  for k = 1 to nk;
    gx(k) = ((b(2 + k) - a(2 + k)) * (c(2) - a(2)) - (c(2 + k) - a(2 + k)) * (b(2) - a(2))) / det;
    gy(k) = ((c(2 + k) - a(2 + k)) * (b(1) - a(1)) - (b(2 + k) - a(2 + k)) * (c(1) - a(1))) / det;
  endfor;
  ax = a(1);                 // en variables: lo que se escribe en la capa no las cambia, y el compilador no lo sabe
  ay = a(2);
  for k = 1 to 3;
    a3(k) = a(2 + k);
  endfor;
  for y = y0 to y1 - 1;
    cy = y + 0.5;
    l = 1e30;
    r = -1e30;
    mCorte(pA : pB : cy : l : r);
    mCorte(pB : pC : cy : l : r);
    mCorte(pC : pA : cy : l : r);
    x0 = %int(entre(cTecho(l - 0.5) : mX0 : mX1));
    x1 = %int(entre(cTecho(r - 0.5) : mX0 : mX1));
    if mToca <> *null and x1 > x0;
      if to(2 * y + 2) <= to(2 * y + 1);
        to(2 * y + 1) = x0;
        to(2 * y + 2) = x1;
      else;
        to(2 * y + 1) = %min(to(2 * y + 1) : x0);
        to(2 * y + 2) = %max(to(2 * y + 2) : x1);
      endif;
    endif;
    dy = cy - ay;
    o = (aEnt64(y) * ancho + x0 - 1) * 4;
    for x = x0 to x1 - 1;
      dx = x + 0.5 - ax;
      for k = 1 to nk;
        v(k) = %min(%max(a3(k) + gx(k) * dx + gy(k) * dy : 0) : 1);
      endfor;
      o += 4;
      if nk = 1;
        q = v(1) * 1023;
        i = %min(%int(q) : 1022);
        q = q - i;
        for k = 1 to 3;
          v(k) = tab((k - 1) * TANDA + i + 1) * (1 - q) + tab((k - 1) * TANDA + i + 2) * q;
        endfor;
      endif;
      d(o + 1) = v(1);
      d(o + 2) = v(2);
      d(o + 3) = v(3);
      d(o + 4) = 1;
    endfor;
  endfor;
end-proc;

dcl-proc mCorte;             // corte de un lado con la linea cy
  dcl-pi *n;
    pA pointer value;
    pB pointer value;
    cy float(8) value;
    l  float(8);
    r  float(8);
  end-pi;
  dcl-s a float(8) dim(5) based(pA);
  dcl-s b float(8) dim(5) based(pB);
  dcl-s x float(8);
  // siempre de arriba abajo, para que los dos triangulos que comparten el lado den lo mismo
  if a(2) <= cy and b(2) > cy;
    x = a(1) + (cy - a(2)) * (b(1) - a(1)) / (b(2) - a(2));
  elseif b(2) <= cy and a(2) > cy;
    x = b(1) + (cy - b(2)) * (a(1) - b(1)) / (a(2) - b(2));
  else;
    return;
  endif;
  l = %min(l : x);
  r = %max(r : x);
end-proc;

dcl-proc mLibre;             // tipo 4
  dcl-s v   float(8) dim(15);         // tres vertices de 5
  dcl-s nue float(8) dim(5);
  dcl-s f   int(10);
  dcl-s n   int(10) inz(0);           // vertices reunidos del triangulo nuevo
  dcl-s hay ind inz(*off);
  dow mPos + mBf + 2 * mBc + mComp * mBk <= mN and pError = *null;
    f = %int(%bitand(mBits(mBf) : 3));
    mPunto(%addr(nue));
    mColor(%addr(nue) + 16);
    mAlinea();
    if n > 0 or f = 0 or not hay;
      copia(%addr(v) + n * 40 : %addr(nue) : 40);
      n += 1;
      if n < 3;
        iter;
      endif;
      n = 0;
      hay = *on;
    else;
      if f = 1;                       // comparte b y c
        copia(%addr(v) : %addr(v) + 40 : 40);
      endif;                          // f = 2: comparte a y c
      copia(%addr(v) + 40 : %addr(v) + 80 : 40);
      copia(%addr(v) + 80 : %addr(nue) : 40);
    endif;
    triangulo(%addr(v) : %addr(v) + 40 : %addr(v) + 80 : mY0 : mY1);
  enddo;
end-proc;

dcl-proc mReticula;          // tipo 5
  dcl-pi *n;
    col int(20) value;
  end-pi;
  dcl-s p1  pointer;
  dcl-s p2  pointer;
  dcl-s pT  pointer;
  dcl-s hay ind inz(*off);
  dcl-s i   int(20);
  if col < 2 or col > 10000000;
    falla('~malla con /VerticesPerRow no valido');
    return;
  endif;
  p1 = reservaCeros(col : 40);
  p2 = reservaCeros(col : 40);
  dow p1 <> *null and p2 <> *null and mPos + col * (2 * mBc + mComp * mBk) <= mN and pError = *null;
    for i = 0 to col - 1;
      mPunto(p2 + i * 40);
      mColor(p2 + i * 40 + 16);
      mAlinea();
    endfor;
    if hay;
      for i = 0 to col - 2;
        triangulo(p1 + i * 40 : p1 + i * 40 + 40 : p2 + i * 40 : mY0 : mY1);
        triangulo(p1 + i * 40 + 40 : p2 + i * 40 + 40 : p2 + i * 40 : mY0 : mY1);
      endfor;
    endif;
    hay = *on;
    pT = p1;
    p1 = p2;
    p2 = pT;
  enddo;
  libera(p1);
  libera(p2);
end-proc;

dcl-c MAXTROZOS 64;

// Un parche: 16 puntos p(fila, columna) y las esquinas c00 c03 c33 c30
// En cuantos trozos se parte un borde de un parche: 1, 2, 4... hasta 64, los que hagan falta para no apartarse un cuarto de pixel de la curva.
// Sale solo de sus cuatro puntos (el primero, y el paso de uno a otro), para que los dos parches que lo comparten lo partan igual: si no,
// entre las dos lineas quebradas asomaria el fondo
dcl-proc mBorde;
  dcl-pi *n int(10);
    pP    pointer value;
    desde int(10) value;
    paso  int(10) value;
  end-pi;
  dcl-s p float(8) dim(32) based(pP);
  dcl-s d float(8) inz(0);
  dcl-s x float(8);
  dcl-s y float(8);
  dcl-s j int(10);
  dcl-s k int(10);
  dcl-s n int(10) inz(1);
  for j = 0 to 1;
    k = (desde + j * paso) * 2;
    x = p(k + 1) + p(k + 4 * paso + 1) - 2 * p(k + 2 * paso + 1);
    y = p(k + 2) + p(k + 4 * paso + 2) - 2 * p(k + 2 * paso + 2);
    d = %max(d : x * x + y * y);
  endfor;
  d = %min(d : 1e12) * 9 - 0.001;        // (0,75 / 0,25) al cuadrado. Al reves sale lo mismo, salvo el ultimo bit
  dow n < MAXTROZOS and aEnt64(n) * n * n * n < d;
    n = n * 2;
  enddo;
  return n;
end-proc;

// El vertice t (de 0 a 1) de un borde partido en n trozos: en la recta de su trozo
dcl-proc mEnBorde;
  dcl-pi *n;
    pP    pointer value;
    desde int(10) value;
    paso  int(10) value;
    n     int(10) value;
    t     float(8) value;
    pV    pointer value;
  end-pi;
  dcl-s p float(8) dim(32) based(pP);
  dcl-s v float(8) dim(2) based(pV);
  dcl-s b float(8) dim(4);
  dcl-s i int(10);
  dcl-s j int(10);
  dcl-s k int(10);
  dcl-s w float(8);
  dcl-s x float(8);
  dcl-s y float(8);
  i = %min(%int(t * n) : n - 1);
  w = t * n - i;
  v(1) = 0;
  v(2) = 0;
  for j = 0 to 1;
    x = i + j;
    bernstein(x / n : %addr(b));
    x = 0;
    y = 0;
    for k = 0 to 3;
      x += b(k + 1) * p((desde + k * paso) * 2 + 1);
      y += b(k + 1) * p((desde + k * paso) * 2 + 2);
    endfor;
    v(1) += %si(j = 0 : 1 - w : w) * x;
    v(2) += %si(j = 0 : 1 - w : w) * y;
  endfor;
end-proc;

// Los parches leidos esperan aqui hasta que se juntan unos cuantos. Cada tira de filas
// los pinta todos en su orden, aunque se hayan preparado sus vertices en otro orden.
dcl-c MQ_MAX   4096;
dcl-c MQ_BYTES 368;          // 16 puntos, 4 colores y entre que filas cae
dcl-s pMq     pointer;
dcl-s mqN     int(10);
dcl-s mqPesa  int(20);       // lo que costara pintarlos, a ojo: pixeles y vertices
dcl-s mqTira  int(10);

// Las reticulas que sirven a varias tiras. Cada una lleva nu, nv y, por fila,
// los extremos en y seguidos de nv + 1 vertices de cinco numeros (x, y, c1, c2, c3).
dcl-c MQ_TOPE   8388608;     // bytes como mucho por lote
dcl-s pMqRed    pointer;
dcl-s mqCabe    int(10);
dcl-s mqUsado   int(10);
dcl-s mqRed     pointer dim(MQ_MAX);
dcl-s mqHacer   int(10) dim(MQ_MAX);
dcl-s mqPreparaRed ind;

dcl-proc mDosFilas;
  dcl-pi *n;
    pA pointer value;
    pB pointer value;
    nv int(10) value;
    aY int(10) value;
    zY int(10) value;
  end-pi;
  dcl-s j int(10);
  for j = 0 to nv - 1;
    triangulo(pA + j * 40 : pA + j * 40 + 40 : pB + j * 40 : aY : zY);
    triangulo(pA + j * 40 + 40 : pB + j * 40 + 40 : pB + j * 40 : aY : zY);
  endfor;
end-proc;

dcl-proc mPintaRed;
  dcl-pi *n;
    pR pointer value;
    aY int(10) value;
    zY int(10) value;
  end-pi;
  dcl-s n int(10) dim(2) based(pR);
  dcl-s pA pointer;
  dcl-s pB pointer;
  dcl-s a float(8) dim(2) based(pA);
  dcl-s b float(8) dim(2) based(pB);
  dcl-s i int(10);
  pA = pR + 8;
  for i = 1 to n(1);
    pB = pA + 16 + (n(2) + 1) * 40;
    if %max(a(2) : b(2)) >= aY and %min(a(1) : b(1)) <= zY;
      mDosFilas(pA + 16 : pB + 16 : n(2) : aY : zY);
    endif;
    pA = pB;
  endfor;
end-proc;

dcl-proc mParche;
  dcl-pi *n;
    pP pointer value;        // x e y de 16 puntos: 4 filas de 4
    pC pointer value;        // 4 colores de 3
    aY int(10) value;        // solo en las filas [aY, zY)
    zY int(10) value;
    guarda int(10) value;    // 0: pintar ya. Si no, preparar la reticula de ese parche
  end-pi;
  dcl-s p   float(8) dim(32) based(pP);
  dcl-s c   float(8) dim(12) based(pC);
  dcl-s f1  float(8) dim(325);        // dos filas de vertices (65 de 5)
  dcl-s f2  float(8) dim(325);
  dcl-s bu  float(8) dim(4);
  dcl-s bv  float(8) dim(260);        // los de cada columna: son los mismos en todas las filas
  dcl-s q   float(8) dim(32);         // los puntos, aqui
  dcl-s sx  float(8);
  dcl-s sy  float(8);
  dcl-s x0  float(8) inz(1e30);
  dcl-s x1  float(8) inz(-1e30);
  dcl-s y0  float(8) inz(1e30);
  dcl-s y1  float(8) inz(-1e30);
  dcl-s nu  int(10);                  // trozos de arriba abajo y de lado a lado
  dcl-s nv  int(10);
  dcl-s nb  int(10) dim(4);           // y los de cada borde: el primero, el ultimo, el de la izquierda y el de la derecha
  dcl-s lu  float(8) inz(0);
  dcl-s lv  float(8) inz(0);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s k   int(10);
  dcl-s l   int(10);
  dcl-s u   float(8);
  dcl-s v   float(8);
  dcl-s w   float(8);
  dcl-s pR  pointer inz(*null);
  dcl-s red int(10) dim(2) based(pR);
  dcl-s ext float(8) dim(2) based(pR);
  dcl-s tam int(10);
  for i = 0 to 15;
    x0 = %min(x0 : p(2 * i + 1));
    x1 = %max(x1 : p(2 * i + 1));
    y0 = %min(y0 : p(2 * i + 2));
    y1 = %max(y1 : p(2 * i + 2));
  endfor;
  if x1 < mX0 or y1 < aY or x0 > mX1 or y0 > zY;
    return;
  endif;
  nu = %int(entre(%max(x1 - x0 : y1 - y0) / 6 : 4 : MAXTROZOS));
  nv = nu;
  for i = 0 to 3;                     // una tira fina no hay que partirla a lo ancho en trozos de menos de dos pixeles
    u = 0;
    v = 0;
    for j = 0 to 2;
      k = (j * 4 + i) * 2;
      u += %sqrt((p(k + 9) - p(k + 1)) * (p(k + 9) - p(k + 1)) + (p(k + 10) - p(k + 2)) * (p(k + 10) - p(k + 2)));
      k = (i * 4 + j) * 2;
      v += %sqrt((p(k + 3) - p(k + 1)) * (p(k + 3) - p(k + 1)) + (p(k + 4) - p(k + 2)) * (p(k + 4) - p(k + 2)));
    endfor;
    lu = %max(lu : u);
    lv = %max(lv : v);
  endfor;
  nu = %min(nu : %max(4 : %int(%min(lu : 1e6) / 2) + 1));
  nv = %min(nv : %max(4 : %int(%min(lv : 1e6) / 2) + 1));
  nb(1) = mBorde(pP : 0 : 1);
  nb(2) = mBorde(pP : 12 : 1);
  nb(3) = mBorde(pP : 0 : 4);
  nb(4) = mBorde(pP : 3 : 4);
  k = %max(nb(3) : nb(4));             // los vertices de cada borde son tambien de la reticula
  nu = %max(1 : %div(nu + %div(k : 2) : k)) * k;
  k = %max(nb(1) : nb(2));
  nv = %max(1 : %div(nv + %div(k : 2) : k)) * k;
  if guarda > 0;
    tam = 8 + (nu + 1) * (16 + (nv + 1) * 40);
    cierreEcha(%addr(fiCierre));
    if tam <= mqCabe - mqUsado;
      pR = pMqRed + mqUsado;
      mqUsado += tam;
    endif;
    cierreQuita(%addr(fiCierre));
    if pR = *null;
      return;                 // no cabe: se pintara por la via de dos filas en cada tira
    endif;
    mqRed(guarda) = pR;
    red(1) = nu;
    red(2) = nv;
    pR += 8;
  endif;
  for j = 0 to nv;
    v = j;
    bernstein(v / nv : %addr(bv) + j * 32);
  endfor;
  copia(%addr(q) : pP : 256);
  for i = 0 to nu;
    u = i;
    bernstein(u / nu : %addr(bu));
    u = u / nu;
    for j = 0 to nv;
      v = j;
      v = v / nv;
      sx = 0;
      sy = 0;
      for k = 0 to 3;
        for l = 0 to 3;
          w = bu(k + 1) * bv(j * 4 + l + 1);
          sx += w * q((k * 4 + l) * 2 + 1);
          sy += w * q((k * 4 + l) * 2 + 2);
        endfor;
      endfor;
      f2(j * 5 + 1) = sx;
      f2(j * 5 + 2) = sy;
      if i = 0 or i = nu;
        k = %si(i = 0 : 1 : 2);
        if nb(k) <> nv;                  // si no, ya esta donde toca
          mEnBorde(pP : %si(i = 0 : 0 : 12) : 1 : nb(k) : v : %addr(f2) + j * 40);
        endif;
      elseif j = 0 or j = nv;
        k = %si(j = 0 : 3 : 4);
        if nb(k) <> nu;
          mEnBorde(pP : %si(j = 0 : 0 : 3) : 4 : nb(k) : u : %addr(f2) + j * 40);
        endif;
      endif;
      for k = 1 to 3;
        f2(j * 5 + 2 + k) = (1 - u) * ((1 - v) * c(k) + v * c(3 + k)) + u * ((1 - v) * c(9 + k) + v * c(6 + k));
      endfor;
    endfor;
    if guarda > 0;
      y0 = f2(2);
      y1 = y0;
      for j = 1 to nv;
        y0 = %min(y0 : f2(j * 5 + 2));
        y1 = %max(y1 : f2(j * 5 + 2));
      endfor;
      ext(1) = y0;
      ext(2) = y1;
      copia(pR + 16 : %addr(f2) : (nv + 1) * 40);
      pR += 16 + (nv + 1) * 40;
    else;
      if i > 0;
        mDosFilas(%addr(f1) : %addr(f2) : nv : aY : zY);
      endif;
      copia(%addr(f1) : %addr(f2) : (nv + 1) * 40);
    endif;
  endfor;
end-proc;

dcl-proc bernstein;
  dcl-pi *n;
    t  float(8) value;
    pB pointer value;
  end-pi;
  dcl-s b float(8) dim(4) based(pB);
  b(1) = (1 - t) * (1 - t) * (1 - t);
  b(2) = 3 * t * (1 - t) * (1 - t);
  b(3) = 3 * t * t * (1 - t);
  b(4) = t * t * t;
end-proc;

dcl-proc mParcheGuarda;
  dcl-pi *n;
    pP pointer value;
    pC pointer value;
  end-pi;
  dcl-s p  float(8) dim(32) based(pP);
  dcl-s previo pointer;
  dcl-s x0 float(8);
  dcl-s x1 float(8);
  dcl-s y0 float(8);
  dcl-s y1 float(8);
  dcl-s i  int(10);
  if pMq = *null;
    pMq = reserva(MQ_MAX * MQ_BYTES);
  endif;
  if pMq = *null;
    mParche(pP : pC : mY0 : mY1 : 0);
    return;
  endif;
  // La malla se compone al final. Con los mismos 16 puntos, el parche
  // siguiente sobrescribe exactamente los mismos pixeles de la capa.
  if mqN > 0;
    previo = pMq + aEnt64(mqN - 1) * MQ_BYTES;
    if compara(previo : pP : 256) = 0;
      copia(previo + 256 : pC : 96);
      return;
    endif;
  endif;
  x0 = p(1);
  x1 = p(1);
  y0 = p(2);
  y1 = p(2);
  for i = 1 to 15;
    x0 = %min(x0 : p(2 * i + 1));
    x1 = %max(x1 : p(2 * i + 1));
    y0 = %min(y0 : p(2 * i + 2));
    y1 = %max(y1 : p(2 * i + 2));
  endfor;
  if x1 < mX0 or y1 < mY0 or x0 > mX1 or y0 > mY1;
    return;
  endif;
  x0 = %max(x0 : mX0);
  y0 = %max(y0 : mY0);
  mqPesa += 2000 + %int(4 * (%min(x1 : mX1) - x0) * (%min(y1 : mY1) - y0));
  copia(pMq + aEnt64(mqN) * MQ_BYTES : pP : 256);
  copia(pMq + aEnt64(mqN) * MQ_BYTES + 256 : pC : 96);
  copia(pMq + aEnt64(mqN) * MQ_BYTES + 352 : %addr(y0) : 8);
  copia(pMq + aEnt64(mqN) * MQ_BYTES + 360 : %addr(y1) : 8);
  mqN += 1;
  if mqN = MQ_MAX;
    mParchesVuelca();
  endif;
end-proc;

dcl-proc mParchesVuelca;
  dcl-s t int(10);
  dcl-s i int(10);
  dcl-s n int(10) inz(0);
  dcl-s p pointer;
  dcl-s f float(8) dim(46) based(p);
  if mqN > 0 and mY1 > mY0;
    t = %min(32 : numHilos * 4);         // si es poco, o no hay mas hilos, este y de una vez
    mqTira = %si(mqPesa < 150000 or numHilos < 2 : mY1 - mY0 : %max(8 : %div(mY1 - mY0 + t - 1 : t)));
    if mqTira < mY1 - mY0;
      p = pMq;
      for i = 1 to mqN;
        mqRed(i) = *null;
        // Primera tira a la que llega el parche, y si pasa a la siguiente.
        t = %div(%int(f(45)) - mY0 : mqTira);
        if %min(f(46) : mY1) > mY0 + (t + 1) * mqTira + 0.5;
          n += 1;
          mqHacer(n) = i;
        endif;
        p += MQ_BYTES;
      endfor;
    endif;
    if n > 0;
      mqCabe = %min(MQ_TOPE : n * (8 + (MAXTROZOS + 1) * (16 + (MAXTROZOS + 1) * 40)));
      pMqRed = reserva(mqCabe);
      if pMqRed <> *null;
        mqUsado = 0;
        mqPreparaRed = *on;
        fiReparte(FI_PARCHE : n : 1 : mqPesa);
        mqPreparaRed = *off;       // termina el ultimo obrero antes de que las tiras lean las reticulas
      endif;
    endif;
    fiReparte(FI_PARCHE : %div(mY1 - mY0 + mqTira - 1 : mqTira) : 1 : mqPesa);
    libera(pMqRed);
    pMqRed = *null;
  endif;
  mqN = 0;
  mqPesa = 0;
end-proc;

dcl-proc mParchesTira;       // la tira t. Lo llama cada hilo de fiReparte
  dcl-pi *n;
    t int(20) value;
  end-pi;
  dcl-s p pointer;
  dcl-s f float(8) dim(46) based(p);
  dcl-s i int(10);
  dcl-s y int(10);
  dcl-s z int(10);
  if mqPreparaRed;
    i = mqHacer(t + 1);
    p = pMq + (i - 1) * MQ_BYTES;
    mParche(p : p + 256 : mY0 : mY1 : i);
    return;
  endif;
  y = mY0 + %int(t) * mqTira;
  z = %min(y + mqTira : mY1);
  p = pMq;
  for i = 1 to mqN;
    if f(45) <= z and f(46) >= y;
      if pMqRed <> *null and mqRed(i) <> *null;
        mPintaRed(mqRed(i) : y : z);
      else;
        mParche(p : p + 256 : y : z : 0);
      endif;
    endif;
    p += MQ_BYTES;
  endfor;
end-proc;

dcl-proc mParches;           // tipos 6 y 7
  dcl-pi *n;
    tensor ind value;
  end-pi;
  // orden en que vienen los puntos: borde y luego interior. fila * 4 + columna
  dcl-s ord  int(10) dim(16);
  dcl-s p    float(8) dim(32);
  dcl-s a    float(8) dim(32);        // el parche anterior
  dcl-s c    float(8) dim(12);
  dcl-s ca   float(8) dim(12);
  dcl-s f    int(10);
  dcl-s i    int(10);
  dcl-s d    int(10);
  dcl-s np   int(10);
  dcl-s hay  ind inz(*off);
  ord(1) = 0;
  ord(2) = 1;
  ord(3) = 2;
  ord(4) = 3;
  ord(5) = 7;
  ord(6) = 11;
  ord(7) = 15;
  ord(8) = 14;
  ord(9) = 13;
  ord(10) = 12;
  ord(11) = 8;
  ord(12) = 4;
  ord(13) = 5;
  ord(14) = 6;
  ord(15) = 10;
  ord(16) = 9;
  np = 12;
  if tensor;
    np = 16;
  endif;
  dow mPos + mBf + (np - 4) * 2 * mBc + 2 * mComp * mBk <= mN and pError = *null;
    f = %int(%bitand(mBits(mBf) : 3));
    if not hay;
      f = 0;
    endif;
    d = 0;
    if f > 0;                         // cuatro puntos y dos colores, del lado del anterior
      for i = 0 to 3;
        copia(%addr(p) + ord(i + 1) * 16 : %addr(a) + ord(%rem(3 * f + i : 12) + 1) * 16 : 16);
      endfor;
      copia(%addr(c) : %addr(ca) + f * 24 : 24);
      copia(%addr(c) + 24 : %addr(ca) + %rem(f + 1 : 4) * 24 : 24);
      d = 4;
    endif;
    for i = d to np - 1;
      mPunto(%addr(p) + ord(i + 1) * 16);
    endfor;
    for i = %div(d : 2) to 3;
      mColor(%addr(c) + i * 24);
    endfor;
    mAlinea();
    if not tensor;
      for i = 1 to 2;                 // los puntos interiores de Coons salen del borde
        p(5 * 2 + i) = (-4 * p(i) + 6 * (p(2 + i) + p(8 + i)) - 2 * (p(6 + i) + p(24 + i))
                        + 3 * (p(26 + i) + p(14 + i)) - p(30 + i)) / 9;
        p(6 * 2 + i) = (-4 * p(6 + i) + 6 * (p(4 + i) + p(14 + i)) - 2 * (p(i) + p(30 + i))
                        + 3 * (p(28 + i) + p(8 + i)) - p(24 + i)) / 9;
        p(9 * 2 + i) = (-4 * p(24 + i) + 6 * (p(26 + i) + p(16 + i)) - 2 * (p(30 + i) + p(i))
                        + 3 * (p(2 + i) + p(22 + i)) - p(6 + i)) / 9;
        p(10 * 2 + i) = (-4 * p(30 + i) + 6 * (p(28 + i) + p(22 + i)) - 2 * (p(24 + i) + p(6 + i))
                         + 3 * (p(4 + i) + p(16 + i)) - p(i)) / 9;
      endfor;
    endif;
    mParcheGuarda(%addr(p) : %addr(c));
    copia(%addr(a) : %addr(p) : 256);
    copia(%addr(ca) : %addr(c) : 96);
    hay = *on;
  enddo;
  mParchesVuelca();
end-proc;

// Lo que cae fuera de la /BBox de la malla se queda con el fondo (transparente, si no hay)
dcl-proc mallaCaja;
  dcl-pi *n;
    pCaja  pointer value;
    pFondo pointer value;        // r g b y alfa, en float(4)
  end-pi;
  dcl-s c   float(8) dim(4) based(pCaja);
  dcl-s inv float(8) dim(6);
  dcl-s u0  float(8);
  dcl-s u1  float(8);
  dcl-s v0  float(8);
  dcl-s v1  float(8);
  dcl-s u   float(8);
  dcl-s v   float(8);
  dcl-s x   int(10);
  dcl-s y   int(10);
  dcl-s a   int(10);
  dcl-s z   int(10);
  dcl-s p   pointer;
  if not invierte(%addr(mMat) : %addr(inv));
    return;                      // aplastada: no hay nada pintado
  endif;
  u0 = %min(c(1) : c(3));
  u1 = %max(c(1) : c(3));
  v0 = %min(c(2) : c(4));
  v1 = %max(c(2) : c(4));
  for y = mY0 to mY1 - 1;
    a = mX0;
    z = mX1;
    capaAcota(mCapa : y : a : z);
    p = mCapa + (aEnt64(y) * ancho + a) * 16;
    for x = a to z - 1;
      u = inv(1) * (x + 0.5) + inv(3) * (y + 0.5) + inv(5);
      v = inv(2) * (x + 0.5) + inv(4) * (y + 0.5) + inv(6);
      if not (u >= u0 and u <= u1 and v >= v0 and v <= v1);
        copia(p : pFondo : 16);
      endif;
      p = p + 16;
    endfor;
  endfor;
end-proc;

// El fondo de la malla: en todo lo que se ve, o solo donde no hay nada
dcl-proc mallaFondo;
  dcl-pi *n;
    pFondo pointer value;        // r g b y alfa, en float(4)
    huecos ind value;
  end-pi;
  dcl-s f   float(4) dim(4) based(pFondo);
  dcl-s pD  pointer;
  dcl-s d   float(4) dim(4) based(pD);
  dcl-s y   int(10);
  dcl-s i   int(20);
  for y = mY0 to mY1 - 1;
    capaMarca(mCapa : y : mX0 : mX1);
    for i = aEnt64(y) * ancho + mX0 to aEnt64(y) * ancho + mX1 - 1;
      pD = mCapa + i * 16;
      if not huecos or d(4) = 0;
        d(1) = f(1);
        d(2) = f(2);
        d(3) = f(3);
        d(4) = 1;
      endif;
    endfor;
  endfor;
end-proc;

// Los triangulos o los parches de los datos, en mCapa. *on si la han pintado los hilos y se puede guardar
dcl-proc mallaPinta;
  dcl-pi *n ind;
    tipo  int(10) value;
    tam   int(20) value;
    col   int(20) value;
  end-pi;
  mPos = 0;
  if tipo = 4;
    mLibre();
  elseif tipo = 5;
    if mallaHilos(mP : tam : col);
      return *on;
    endif;
    mReticula(col);
  else;
    mParches(tipo = 7);
  endif;
  return *off;
end-proc;

// ¿Hay que interpolar en el propio espacio? En los CIE (Lab, CalRGB e ICCBased) y en los de tintas, si (ISO 32000-2, 8.7.4.4). Los
// perfiles que dan lo mismo que sRGB ya son aqui E_RGB, y CalGray, E_GRIS: con esos y los demas de dispositivo se interpola en RGB
dcl-proc mSeMezcla;
  dcl-pi *n ind;
    e int(20) value;
  end-pi;
  return e >= 0 and not esIndexado(e);
end-proc;

// La malla de un espacio en el que se interpola: en cada pixel, sus componentes, y luego se pasa a color. De tres en tres, cada trio
// en su capa; el primero, en mCapa, donde acaba el color
dcl-proc mallaTintas;
  dcl-pi *n ind;
    tipo  int(10) value;
    tam   int(20) value;
    col   int(20) value;
    esp   int(20) value;               // el espacio en el que se interpola
  end-pi;
  dcl-s capas pointer dim(12);
  dcl-s esta  pointer;
  dcl-s toca  pointer;
  dcl-s donde int(20) dim(TANDA);
  dcl-s pD    pointer;
  dcl-s d     float(4) dim(4) based(pD);
  dcl-s t     float(8) dim(1) based(pLote);
  dcl-s tab   float(8) dim(3072) based(pTabla);
  dcl-s nT    int(10);
  dcl-s n     int(10) inz(0);
  dcl-s i     int(10);
  dcl-s k     int(10);
  dcl-s x     int(10);
  dcl-s y     int(10);
  dcl-s a     int(10);
  dcl-s z     int(10);
  dcl-s o     int(20);
  dcl-s bien  ind inz(*on);
  esta = mCapa;
  toca = mToca;
  nT = %div(mMez + 2 : 3);
  for k = 1 to nT;
    if k > 1;
      mCapa = nuevaCapa();
      mToca = *null;
    endif;
    capas(k) = mCapa;
    if mCapa = *null;
      bien = *off;
      leave;
    endif;
    mTinta = 3 * k - 2;
    mallaPinta(tipo : tam : col);
  endfor;
  mTinta = 0;
  mCapa = esta;
  mToca = toca;
  for y = mY0 to mY1;
    a = mX0;
    z = mX0;
    if y < mY1 and bien;
      z = mX1;
      capaAcota(mCapa : y : a : z);
    endif;
    x = a;
    dow x < z or (y = mY1 and n > 0 and bien);
      if x < z;
        o = (aEnt64(y) * ancho + x) * 16;
        x += 1;
        pD = esta + o;
        if d(4) <> 0;
          n += 1;
          donde(n) = o;
          for k = 1 to mMez;
            pD = capas(%div(k + 2 : 3)) + o;
            t((k - 1) * TANDA + n) = d(%rem(k - 1 : 3) + 1);
            if mPal = *null;
              t((k - 1) * TANDA + n) = mDec(2 * k + 3) + d(%rem(k - 1 : 3) + 1) * (mDec(2 * k + 4) - mDec(2 * k + 3));
            endif;
          endfor;
        endif;
      endif;
      if n = TANDA or (y = mY1 and n > 0);
        lote = n;
        if mPal <> *null;
          escalaLab(esp : pLote);
        endif;
        bien = aRgb(esp : pLote : pTabla : 0);
        lote = TANDA;
        for i = 1 to n;
          pD = esta + donde(i);
          d(1) = tab(i);
          d(2) = tab(TANDA + i);
          d(3) = tab(2 * TANDA + i);
        endfor;
        n = 0;
        if not bien;
          leave;
        endif;
      endif;
    enddo;
  endfor;
  for k = 2 to nT;
    libera(capas(k));
  endfor;
  return bien;
end-proc;

// Dibuja la malla en una capa nueva, o *null. pM: matriz a pixeles.
dcl-proc mallaCapa;
  dcl-pi *n pointer;
    sh       int(20) value;
    pM       pointer value;
    esPatron ind value;
    recursos int(20) value;
  end-pi;
  dcl-s tipo  int(10);
  dcl-s datos pointer;
  dcl-s tam   int(20);
  dcl-s t     float(8) dim(1) based(pLote);
  dcl-s i     int(20);
  dcl-s c     float(8) dim(MAXCOMP);
  dcl-s f     float(8) dim(3);
  dcl-s fo    float(4) dim(4);
  dcl-s col   int(20);
  dcl-s tintas ind;              // se interpolan varios componentes, y no el color
  dcl-s suelta ind;              // o uno solo: su tabla hace de /Function
  dcl-s esp   int(20);
  dcl-s guarda ind inz(*off);
  dcl-s n     int(10);
  tipo = entero(dato(sh : '/ShadingType') : 0);
  if pTabla = *null;
    pTabla = reserva(3 * BYTESV);
    pLote = reserva((MAXCOMP + 8) * BYTESV);
  endif;
  if pMcol = *null;
    pMcol = reserva((MAXCOMP + 3) * BYTESV);
  endif;
  if pTabla = *null or pLote = *null or pMcol = *null;
    falla('no hay memoria para un sombreado');
    return *null;
  endif;
  copia(%addr(mMat) : pM : 48);
  mEsp = espacio(dato(sh : '/ColorSpace') : recursos);
  mComp = espComp(mEsp);
  mCapa = mallaGuardada(sh : pM : esPatron);
  if mCapa <> *null;
    return mCapa;
  endif;
  mTinta = 0;
  mConFn = dato(sh : '/Function') >= 0;
  esp = mEsp;
  if not mConFn and esIndexado(mEsp);        // los indices no se interpolan: pasan a la base, y ahi, como si fuera el espacio
    esp = espacioBajo(mEsp : elemento(mEsp : 2));
  endif;
  mMez = espComp(esp);
  suelta = not mConFn and mComp = 1 and mSeMezcla(mEsp);
  tintas = not mConFn and not suelta and mMez >= 1 and aEnt64(%div(mMez + 2 : 3)) * ancho * alto * 16 <= CA_TODAS;
  if tintas;
    tintas = mSeMezcla(esp);
  endif;
  mConFn = mConFn or suelta;
  mBc = %int(entre(numero(dato(sh : '/BitsPerCoordinate') : 0) : 0 : 32));
  mBk = %int(entre(numero(dato(sh : '/BitsPerComponent') : 0) : 0 : 16));
  mBf = %int(entre(numero(dato(sh : '/BitsPerFlag') : 0) : 0 : 8));
  n = numeros(dato(sh : '/Decode') : %addr(mDec) : 72);
  if mBc < 1 or mBk < 1 or (mBf < 1 and tipo <> 5) or mComp < 1 or n < 4 + 2 * %si(mConFn : 1 : mComp);
    if mComp < 1;
      falla('~malla mal escrita');
    endif;                       // si no dice cuantos bits lleva cada cosa, o entre que valores va, no tiene ningun vertice
    return *null;
  endif;
  mToca = *null;
  if tipo = 5 or nCaViva >= MAXVIVA;
    mCapa = nuevaCapa();
  else;
    mCapa = capaDeGrupo();
    mToca = mCapa + aEnt64(ancho) * alto * 16;
  endif;
  if mCapa = *null;
    return *null;
  endif;
  mX0 = 0;
  mY0 = 0;
  mX1 = ancho;
  mY1 = alto;
  if tipo <> 5;                  // las de tipo 5 se guardan, y valen para otro recorte
    mX0 = %int(entre(cSuelo(g(G_REC + 1)) : 0 : ancho));
    mY0 = %int(entre(cSuelo(g(G_REC + 2)) : 0 : alto));
    mX1 = %int(entre(cTecho(g(G_REC + 3)) : mX0 : ancho));
    mY1 = %int(entre(cTecho(g(G_REC + 4)) : mY0 : alto));
  endif;
  n = numeros(dato(sh : '/Background') : %addr(c) : MAXCOMP);
  if esPatron and n = mComp and mEsp <> E_NADA;
    for i = 0 to n * TANDA - 1;
      t(i + 1) = c(%int(%div(i : TANDA)) + 1);
    endfor;
    if aRgb(mEsp : pLote : pTabla : 0);
      copiaColor(pTabla : %addr(f));
      for i = 1 to 3;
        fo(i) = f(i);
      endfor;
      fo(4) = 1;
      if not tintas;             // con ellas, al final
        mallaFondo(%addr(fo) : *off);
      endif;
    endif;
  endif;
  if mConFn;
    for i = 1 to TANDA;
      t(i) = mDec(5) + (i - 1) / 1023.0 * (mDec(6) - mDec(5));
    endfor;
    if suelta;
      n = %si(aRgb(mEsp : pLote : pTabla : 0) : 1 : 0);
    else;
      n = fnColor(dato(sh : '/Function') : pLote : pLote + BYTESV);
      if n >= mComp;
        n = %si(aRgb(mEsp : pLote + BYTESV : pTabla : 0) : n : 0);
      endif;
    endif;
    if n < mComp;
      falla('~funcion de malla no soportada');
      capaSuelta(mCapa);
      return *null;
    endif;
    mComp = 1;
  endif;
  datos = leeStream(sh : tam);
  if datos = *null;
    capaSuelta(mCapa);
    return *null;
  endif;
  mP = datos;
  mN = tam * 8;
  col = %si(tipo = 5 : entero(dato(sh : '/VerticesPerRow') : 0) : 0);
  if tintas and esp <> mEsp;
    mPalMax = %int(entre(numero(elemento(mEsp : 3) : 0) : 0 : 255));
    mPal = leeCadena(elemento(mEsp : 4) : mPalTam);
    if mPal = *null;
      mPal = leeStream(elemento(mEsp : 4) : mPalTam);
    endif;
    tintas = mPal <> *null;
  endif;
  if tintas;
    guarda = mallaTintas(tipo : tam : col : esp);
    libera(mPal);
    mPal = *null;
    if not guarda;
      libera(datos);
      capaSuelta(mCapa);
      return *null;
    endif;
    if fo(4) <> 0;
      mallaFondo(%addr(fo) : *on);
    endif;
    guarda = tipo = 5;           // cuesta mas que una corriente: si se repite, que no se haga otra vez
  else;
    guarda = mallaPinta(tipo : tam : col);
  endif;
  liberaLuego(datos : tam);
  if numeros(dato(sh : '/BBox') : %addr(c) : 4) = 4;
    mallaCaja(%addr(c) : %addr(fo));
  endif;
  if guarda;
    guardaMalla(mCapa : sh : pM : esPatron);
  endif;
  return mCapa;
end-proc;
