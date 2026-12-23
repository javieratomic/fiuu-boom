**FREE
// Fiuu-Boom: trazos seguidos. Una curva trazada son muchos tramos que casi no giran: en lugar de un
// rectangulo por tramo y otra pieza por union, van todos en una sola tira, con los dos lados doblados
// por el inglete. Cubre justo lo mismo con la cuarta parte de aristas.

dcl-s tiLx float(8);         // por donde va cada lado de la tira
dcl-s tiLy float(8);
dcl-s tiRx float(8);
dcl-s tiRy float(8);

dcl-proc tiraEmpieza;
  dcl-pi *n;
    x  float(8) value;
    y  float(8) value;
    ux float(8) value;
    uy float(8) value;
  end-pi;
  tiLx = x - uy * medio;
  tiLy = y + ux * medio;
  tiRx = x + uy * medio;
  tiRy = y - ux * medio;
  arista(tiLx : tiLy : tiRx : tiRy);
end-proc;

dcl-proc tiraSigue;          // hasta (x, y), con el lado izquierdo a (nx, ny) de ahi
  dcl-pi *n;
    x  float(8) value;
    y  float(8) value;
    nx float(8) value;
    ny float(8) value;
  end-pi;
  arista(tiRx : tiRy : x - nx : y - ny);
  arista(x + nx : y + ny : tiLx : tiLy);
  tiLx = x + nx;
  tiLy = y + ny;
  tiRx = x - nx;
  tiRy = y - ny;
end-proc;

dcl-proc tiraAcaba;
  dcl-pi *n;
    x  float(8) value;
    y  float(8) value;
    ux float(8) value;
    uy float(8) value;
  end-pi;
  tiraSigue(x : y : -uy * medio : ux * medio);
  arista(tiRx : tiRy : tiLx : tiLy);
end-proc;

// Un subcamino [a, b] sin guiones: lo mismo que trazaSub
dcl-proc trazaTira;
  dcl-pi *n;
    a      int(20) value;
    b      int(20) value;
    cierra ind value;
  end-pi;
  dcl-s cx   float(8) dim(1) based(pCx);
  dcl-s cy   float(8) dim(1) based(pCy);
  dcl-s hay  ind inz(*off);
  dcl-s inglete ind;             // un giro pequeno acaba en inglete
  dcl-s ux   float(8);
  dcl-s uy   float(8);
  dcl-s l    float(8);
  dcl-s ax   float(8);           // direccion y largo del tramo anterior
  dcl-s ay   float(8);
  dcl-s la   float(8);
  dcl-s ox   float(8);           // direccion del primero
  dcl-s oy   float(8);
  dcl-s px1  float(8);
  dcl-s py1  float(8);
  dcl-s x    float(8);
  dcl-s y    float(8);
  dcl-s cos1 float(8);
  dcl-s f    float(8);
  dcl-s i    int(20);
  inglete = g(G_UNION) = 1 or (g(G_UNION) = 0 and 0.975 * g(G_INGLETE) * g(G_INGLETE) >= 1);
  for i = a + 1 to b;
    x = cx(i - 1);
    y = cy(i - 1);
    ux = cx(i) - x;
    uy = cy(i) - y;
    l = %sqrt(ux * ux + uy * uy);
    if not (l > 0);
      iter;
    endif;
    ux = ux / l;
    uy = uy / l;
    if not hay;
      hay = *on;
      px1 = x;
      py1 = y;
      ox = ux;
      oy = uy;
      if not cierra;
        remate(x : y : -ux : -uy);
      endif;
      tiraEmpieza(x : y : ux : uy);
    else;
      cos1 = ax * ux + ay * uy;
      f = medio / (1 + cos1);
      // los dos lados se cortan dentro de los dos tramos
      if inglete and cos1 >= 0.95 and %abs(ax * uy - ay * ux) * f * 2 <= %min(l : la);
        tiraSigue(x : y : -(ay + uy) * f : (ax + ux) * f);
      else;
        tiraAcaba(x : y : ax : ay);
        une(x : y : ax : ay : ux : uy);
        tiraEmpieza(x : y : ux : uy);
      endif;
    endif;
    ax = ux;
    ay = uy;
    la = l;
  endfor;
  if not hay;                        // longitud cero: solo se ve con remate redondo
    if g(G_REMATE) = 1;
      redondel(cx(a) : cy(a));
    endif;
    return;
  endif;
  tiraAcaba(cx(b) : cy(b) : ax : ay);
  if cierra;
    une(px1 : py1 : ax : ay : ox : oy);
  else;
    remate(cx(b) : cy(b) : ax : ay);
  endif;
end-proc;

// Los n puntos de una vuelta entera, para redondel
dcl-s vuN   int(10);
dcl-s vuCos float(8) dim(256);
dcl-s vuSen float(8) dim(256);

dcl-proc vueltaDe;
  dcl-pi *n;
    n int(10) value;             // 208 como mucho
  end-pi;
  dcl-s i int(10);
  if n = vuN;
    return;
  endif;
  vuN = n;
  for i = 1 to n;
    vuCos(i) = cCoseno(6.283185307179586 * i / n);
    vuSen(i) = cSeno(6.283185307179586 * i / n);
  endfor;
end-proc;
