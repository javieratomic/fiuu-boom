**FREE
// Fiuu-Boom: un objeto de texto que se transparenta. Con /TK true, que es lo normal, todo lo que hay entre BT y ET es una sola cosa:
// donde dos letras se pisan solo cuenta la ultima, como en un grupo knockout sin aislar (ISO 32000-2, 9.3.8).
//
// Las letras lisas del mismo color y con el mismo estado se juntan en un camino, y pisarse no se nota. Si al llegar a ET es lo unico
// que hay, se pinta sin mas. Si no (otro color, otra opacidad, un borde, una Type 3), el objeto va a una capa knockout, que
// se compone al acabar.

dcl-c G_SUELTAS 35;          // en el estado: 1 si cada letra va por su cuenta (/TK false)

dcl-s txEn    ind;           // entre BT y ET
dcl-s txTodo  ind;           // alguna letra se transparenta, o un gs que viene: cuentan tambien las opacas
dcl-s txX     pointer;       // el camino que se va juntando, y su estado
dcl-s txY     pointer;
dcl-s txM     pointer;
dcl-s txN     int(20);
dcl-s txCab   int(20);
dcl-s txG     float(8) dim(NE);
dcl-s txLado  int(10);       // hacia donde giran sus contornos
dcl-s txCapa  pointer;       // la del objeto, o *null
dcl-s txP     pointer dim(5);          // lo que habia al empezarla: capa, forma, fondo y de quien; y el fondo que hay que soltar
dcl-s txKo    ind;
dcl-s txSuma  ind;
dcl-s txHay   ind;           // y ya se ha buscado su fondo

dcl-c TX_JUNTOS 524288;      // puntos de un camino: con mas, a la capa
// Un camino con miles de letras tarda bastante mas que ellas por separado, asi que si ninguna pisa a otra se pinta por tandas. De
// cada letra, donde empieza en el camino y su caja; y para mirarlo, una rejilla de la pagina con las que tocan cada cuadro
dcl-c TX_LETRAS 16384;
dcl-c TX_TANDA  48;
dcl-c TX_CUADRO 32;          // pixeles
dcl-s txIni   int(10) dim(TX_LETRAS);
dcl-s txLe    int(10);       // letras apuntadas, o -1 si no caben
dcl-s txCaja  float(4) dim(65536);     // x0 y0 x1 y1 de cada una
dcl-s txSig   int(10) dim(65536);      // de cada letra, la anterior de sus cuadros: hasta cuatro
dcl-s txRej   int(10) dim(65536);

// Con este estado, lo de dentro de un objeto de texto se junta? borde: tambien se traza
dcl-proc txVale;
  dcl-pi *n ind;
    relleno ind value;
    borde   ind value;
  end-pi;
  if not txEn or oculto > 0 or g(G_SUELTAS) = 1 or (txCapa = *null and capaKo and not capaSuma);
    return *off;
  endif;
  if g(G_FUSION) <> 0 or pSuave(nivel) <> *null or (relleno and g(G_RELL + C_ALFA) < 1) or (borde and g(G_TRAZ + C_ALFA) < 1);
    txTodo = *on;                      // y lo que siga, aunque sea opaco
  endif;
  return txTodo;
end-proc;

// Hay algun gs que transparente entre pos y el ET? El primer ET, BT o el final de lo leido
dcl-proc txMira;
  dcl-pi *n ind;
    pBuf     pointer value;
    tam      int(20) value;
    pos      int(20) value;
    recursos int(20) value;
  end-pi;
  dcl-s b  uns(3) dim(1) based(pBuf);
  dcl-s i  int(20);
  dcl-s j  int(20);
  dcl-s v  int(20);
  if usaFusion(recursos : 0) = UF_NO;
    if not usaOpacidad(recursos);
      return *off;
    endif;
  endif;
  i = pos + 1;                         // b(i) es la primera de las dos letras
  dow i < tam;
    if b(i + 1) = 84 and (b(i) = 69 or b(i) = 66);         // ET, BT
      if esBlanco(b(i - 1)) or esDelim(b(i - 1));
        return *off;
      endif;
    elseif b(i) = 103 and b(i + 1) = 115 and esBlanco(b(i - 1));       // gs
      j = i - 1;
      dow j > pos and esBlanco(b(j));
        j -= 1;
      enddo;
      v = j;                                 // donde acaba el nombre
      dow j > pos and b(j) <> 47 and v - j < 250;
        j -= 1;
      enddo;
      if b(j) = 47;
        v = recurso(recursos : '/ExtGState' : pBuf : j - 1 : v);
        if v >= 0;
          if numero(dato(v : '/ca') : 1) < 1 or numero(dato(v : '/CA') : 1) < 1 or modoFusion(dato(v : '/BM')) <> 0
             or (dato(v : '/SMask') >= 0 and not esNombre(dato(v : '/SMask') : '/None'));
            return *on;
          endif;
        endif;
      endif;
    endif;
    i += 1;
  enddo;
  return *off;
end-proc;

// La letra del camino que hay: donde va a empezar y lo que ocupa
dcl-proc txApunta;
  dcl-s cx float(8) dim(1) based(pCx);
  dcl-s cy float(8) dim(1) based(pCy);
  dcl-s i  int(10);
  dcl-s x0 float(8);
  dcl-s y0 float(8);
  dcl-s x1 float(8);
  dcl-s y1 float(8);
  if txN = 0;
    txLe = 0;
  endif;
  if txLe < 0 or nCam < 1;
    return;
  elseif txLe = TX_LETRAS;
    txLe = -1;
    return;
  endif;
  x0 = cx(1);
  x1 = x0;
  y0 = cy(1);
  y1 = y0;
  for i = 2 to nCam;
    x0 = %min(x0 : cx(i));
    x1 = %max(x1 : cx(i));
    y0 = %min(y0 : cy(i));
    y1 = %max(y1 : cy(i));
  endfor;
  txLe += 1;
  txIni(txLe) = %int(txN);
  txCaja(4 * txLe - 3) = x0;
  txCaja(4 * txLe - 2) = y0;
  txCaja(4 * txLe - 1) = x1;
  txCaja(4 * txLe) = y1;
end-proc;

// Sitio para n puntos en el camino
dcl-proc txSitio;
  dcl-pi *n ind;
    n int(10) value;
  end-pi;
  dcl-s p pointer;
  if n <= capCam;
    return *on;
  endif;
  p = amplia(pCx : aEnt64(n) * 16);
  pCx = %si(p = *null : pCx : p);
  if p <> *null;
    p = amplia(pCy : aEnt64(n) * 16);
    pCy = %si(p = *null : pCy : p);
  endif;
  if p <> *null;
    p = amplia(pCm : aEnt64(n) * 2);
    pCm = %si(p = *null : pCm : p);
  endif;
  if p <> *null;
    capCam = n * 2;
  endif;
  return p <> *null;
end-proc;

// Ninguna letra pisa a otra? Solo con letras pequenas, que toquen cuatro cuadros como mucho
dcl-proc txSueltas;
  dcl-pi *n ind;
  end-pi;
  dcl-s i  int(10);
  dcl-s j  int(10);
  dcl-s k  int(10);
  dcl-s q  int(10);
  dcl-s x  int(10);
  dcl-s y  int(10);
  dcl-s a  int(10);
  dcl-s b  int(10);
  if txLe <= 2 * TX_TANDA;
    return *off;
  endif;
  a = %div(ancho : TX_CUADRO) + 1;
  b = %div(alto : TX_CUADRO) + 1;
  if aEnt64(a) * b > 65536;
    return *off;
  endif;
  llena(%addr(txRej) : 0 : aEnt64(a) * b * 4);
  for i = 1 to txLe;
    if not (txCaja(4 * i - 1) - txCaja(4 * i - 3) < TX_CUADRO and txCaja(4 * i) - txCaja(4 * i - 2) < TX_CUADRO);
      return *off;
    endif;
    for k = 0 to 3;
      txSig(4 * i - 3 + k) = 0;
      x = %int(entre(txCaja(4 * i - 3 + %bitand(k : 1) * 2) : 0 : ancho - 1));
      y = %int(entre(txCaja(4 * i - 2 + %bitand(k : 2)) : 0 : alto - 1));
      q = %div(y : TX_CUADRO) * a + %div(x : TX_CUADRO) + 1;
      j = txRej(q);
      if %div(j - 1 : 4) + 1 = i and j > 0;      // ese cuadro ya lo ha apuntado
        iter;
      endif;
      txSig(4 * i - 3 + k) = j;
      txRej(q) = 4 * i - 3 + k;
      dow j > 0;
        b = %div(j - 1 : 4) + 1;
        if txCaja(4 * i - 3) < txCaja(4 * b - 1) and txCaja(4 * b - 3) < txCaja(4 * i - 1)
           and txCaja(4 * i - 2) < txCaja(4 * b) and txCaja(4 * b - 2) < txCaja(4 * i);
          return *off;
        endif;
        j = txSig(j);
      enddo;
    endfor;
  endfor;
  return *on;
end-proc;

// El camino que hay, con lo juntado. *off si no cabe
dcl-proc txJunta;
  dcl-pi *n ind;
  end-pi;
  dcl-s p1 pointer;
  dcl-s p2 pointer;
  dcl-s p3 pointer;
  if txN + nCam > txCab;
    p1 = amplia(txX : (txN + nCam) * 16);
    txX = %si(p1 = *null : txX : p1);
    p2 = amplia(txY : (txN + nCam) * 16);
    txY = %si(p2 = *null : txY : p2);
    p3 = amplia(txM : (txN + nCam) * 2);
    txM = %si(p3 = *null : txM : p3);
    if p1 = *null or p2 = *null or p3 = *null;
      return *off;
    endif;
    txCab = (txN + nCam) * 2;
  endif;
  txApunta();
  copia(txX + txN * 8 : pCx : nCam * 8);
  copia(txY + txN * 8 : pCy : nCam * 8);
  copia(txM + txN : pCm : nCam);
  txN += nCam;
  return *on;
end-proc;

// Pinta el camino de una letra, o de varias, que txVale dice que se juntan
dcl-proc txLetra;
  dcl-pi *n;
    modo     int(10) value;          // 0 relleno, 1 borde, 2 los dos
    lado     int(10) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s i int(10);
  dcl-s igual ind inz(*on);
  if modo = 0 and g(G_AIS) = 0;        // con /AIS la opacidad es forma, y lo de debajo no se quita del todo
    if txN > 0;
      igual = lado = txLado and txN < TX_JUNTOS;
      for i = 1 to 46;                 // la matriz, el recorte, la fusion, /AIS y el relleno
        if (i <= 10 or i = G_FUSION or i = G_AIS or i >= G_RELL) and g(i) <> txG(i);
          igual = *off;
        endif;
      endfor;
      if not igual;
        txVuelca(*off : recursos : prof);
      endif;
    endif;
    if txN = 0;
      copia(%addr(txG) : %addr(g) : 512);
      txLado = lado;
    endif;
    if txJunta();
      return;
    endif;
    falla('no hay memoria para un texto');
    return;
  endif;
  txVuelca(*off : recursos : prof);
  if txAbre(recursos);
    txPinta(%si(modo <> 1 : 3 : 0) : modo <> 0 : recursos : prof);
  endif;
end-proc;

// Pinta el camino en la capa del objeto. El recorte, al componerla: que no pase dos veces por el
dcl-proc txPinta;
  dcl-pi *n;
    rellena  int(10) value;
    traza    ind value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s p pointer;
  p = pRecorte(nivel);
  if txCapa <> *null;
    pRecorte(nivel) = *null;
  endif;
  pintaCamino(rellena : traza : recursos : prof);
  if txCapa <> *null;
    pRecorte(nivel) = p;
  endif;
end-proc;

// Pinta lo juntado, con el estado de entonces. fin: el objeto se acaba, y si no ha hecho falta capa va donde todo
dcl-proc txVuelca;
  dcl-pi *n;
    fin      ind value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s a   pointer dim(3);
  dcl-s n   int(20);
  dcl-s cap int(20);
  dcl-s oc  int(10);
  dcl-s e   float(8) dim(NE);
  dcl-s todo pointer dim(3);
  dcl-s cuantos int(10);
  dcl-s capTodo int(20);
  dcl-s n2  int(10);
  dcl-s nLe int(10);
  dcl-s i   int(10);
  dcl-s k   int(10);
  if txN = 0;
    return;
  endif;
  n = nCam;
  cap = capCam;
  a(1) = pCx;
  a(2) = pCy;
  a(3) = pCm;
  oc = oculto;
  copia(%addr(e) : %addr(g) : 512);
  copia(%addr(g) : %addr(txG) : 512);
  oculto = 0;
  pCx = txX;
  pCy = txY;
  pCm = txM;
  todo(1) = pCx;
  todo(2) = pCy;
  todo(3) = pCm;
  cuantos = %int(txN);
  capTodo = txCab;
  nCam = txN;
  capCam = txCab;
  txX = *null;                         // un mosaico puede llevar su texto
  txY = *null;
  txM = *null;
  txN = 0;
  txCab = 0;
  if fin and txCapa = *null and g(G_RELL + C_PAT) < 0 and txSueltas();
    nLe = txLe;
    pCx = *null;                       // cada tanda, en un camino suyo: quien pinta puede querer mas sitio
    pCy = *null;
    pCm = *null;
    capCam = 0;
    for i = 1 to nLe by TX_TANDA;
      k = txIni(i);
      n2 = %si(i + TX_TANDA > nLe : cuantos : txIni(%min(i + TX_TANDA : nLe))) - k;
      nCam = 0;
      if not txSitio(n2);
        falla('no hay memoria para un texto');
        leave;
      endif;
      copia(pCx : todo(1) + aEnt64(k) * 8 : aEnt64(n2) * 8);
      copia(pCy : todo(2) + aEnt64(k) * 8 : aEnt64(n2) * 8);
      copia(pCm : todo(3) + k : n2);
      nCam = n2;
      pintaCamino(3 : *off : recursos : prof);
    endfor;
    libera(pCx);
    libera(pCy);
    libera(pCm);
    pCx = todo(1);
    pCy = todo(2);
    pCm = todo(3);
    capCam = %int(capTodo);
  elseif fin or txAbre(recursos);
    txPinta(3 : *off : recursos : prof);
  endif;
  if txX = *null;                      // se queda para el siguiente
    txX = pCx;
    txY = pCy;
    txM = pCm;
    txCab = capCam;
  else;
    libera(pCx);
    libera(pCy);
    libera(pCm);
  endif;
  pCx = a(1);
  pCy = a(2);
  pCm = a(3);
  nCam = n;
  capCam = cap;
  oculto = oc;
  copia(%addr(g) : %addr(e) : 512);
end-proc;

// Que haya capa para el objeto
dcl-proc txAbre;
  dcl-pi *n ind;
    recursos int(20) value;
  end-pi;
  dcl-s capa   pointer;
  dcl-s forma  pointer inz(*null);
  if txCapa <> *null;
    txFondo(recursos);
    return *on;
  endif;
  if apuntando;
    noApto = *on;
    return *off;
  endif;
  franjasVuelca();
  gcVuelca();
  capa = capaDeGrupo();
  if capa = *null;
    return *off;
  endif;
  if capaKo;
    forma = formaNueva();
  endif;
  txP(1) = pCapa;
  txP(2) = pForma;
  txP(3) = pFondo;
  txP(4) = fondoPara;
  txP(5) = *null;
  txKo = capaKo;
  txSuma = capaSuma;
  pCapa = capa;
  capaKo = *on;
  capaSuma = *off;
  pForma = forma;
  txCapa = capa;
  txHay = *off;
  txFondo(recursos);
  return *on;
end-proc;

// Lo que hay debajo del objeto. Dentro de un grupo no aislado es una copia de la pagina entera: solo si algo se funde, o
// si es una Type 3, que lleva dentro cualquier cosa
dcl-proc txFondo;
  dcl-pi *n;
    recursos int(20) value;
  end-pi;
  dcl-s capa   pointer;
  dcl-s forma  pointer;
  dcl-s propio ind inz(*off);
  dcl-s f      int(10);
  if txHay;
    return;
  endif;
  if g(G_FUSION) = 0;
    f = %int(g(G_TF));
    if f < 1;
      return;
    elseif foTipo(f) <> FU_T3 and g(G_RELL + C_PAT) < 0 and g(G_TRAZ + C_PAT) < 0;
      return;
    elseif usaFusion(recursos : 0) = UF_NO;
      return;
    endif;
  endif;
  txHay = *on;
  franjasVuelca();
  gcVuelca();
  capa = pCapa;
  forma = pForma;
  pCapa = txP(1);                      // como si se empezara ahora: lo de debajo no ha cambiado
  pForma = txP(2);
  capaKo = txKo;
  capaSuma = txSuma;
  colaAparta(g(G_REC + 1) : g(G_REC + 2) : g(G_REC + 3) : g(G_REC + 4));
  fondoDentro(capa : propio);
  colaJunta();
  if propio;
    txP(5) = pFondo;
  endif;
  pCapa = capa;
  pForma = forma;
  capaKo = *on;
  capaSuma = *off;
end-proc;

// Se acaba el objeto, o viene algo que no es suyo
dcl-proc txCierra;
  dcl-pi *n;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s capa  pointer;
  dcl-s forma pointer;
  dcl-s oc    int(10);
  txVuelca(*on : recursos : prof);
  if txCapa = *null;
    return;
  endif;
  franjasVuelca();
  gcVuelca();
  capa = txCapa;
  forma = pForma;
  txCapa = *null;
  pCapa = txP(1);
  pForma = txP(2);
  pFondo = txP(3);
  fondoPara = txP(4);
  libera(txP(5));
  capaKo = txKo;
  capaSuma = txSuma;
  oc = oculto;
  oculto = 0;
  if apila();
    pSuave(nivel) = *null;
    g(G_FUSION) = 0;
    g(G_AIS) = 0;
    fuente = F_CAPA;
    pFuCapa = capa;
    pFuForma = forma;
    fuAlfa = 1;
    pintaTodo();
    desapila();
  endif;
  oculto = oc;
  pFuCapa = *null;
  pFuForma = *null;
  libera(forma);
  capaSuelta(capa);
end-proc;

// Lo que puede ir entre BT y ET sin cerrar el objeto
dcl-proc txSigue;
  dcl-pi *n ind;
    cl int(20) value;
  end-pi;
  return cl = c_Tmayj or cl = c_TmayJmay or cl = c_comilla or cl = c_comillas or cl = c_Tmayd or cl = c_TmayDmay or cl = c_Tmaym
         or cl = c_Tmayast or cl = c_Tmayc or cl = c_Tmayw or cl = c_Tmayz or cl = c_TmayLmay or cl = c_Tmayf or cl = c_Tmayr
         or cl = c_Tmays or cl = c_g or cl = c_Gmay or cl = c_rg or cl = c_RmayGmay or cl = c_k or cl = c_Kmay or cl = c_cs
         or cl = c_CmaySmay or cl = c_sc or cl = c_scn or cl = c_SmayCmay or cl = c_SmayCmayNmay or cl = c_gs or cl = c_w
         or cl = c_Jmay or cl = c_j or cl = c_Mmay or cl = c_d or cl = c_ri or cl = c_i or cl = c_BmayMmayCmay or cl = c_BmayDmayCmay
         or cl = c_EmayMmayCmay or cl = c_MmayPmay or cl = c_DmayPmay;
end-proc;
