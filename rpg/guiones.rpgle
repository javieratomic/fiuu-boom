**FREE
// Fiuu-Boom: guiones mas finos que el muestreo y guiones fuera de la pagina.

dcl-s ciclo float(8) inz(1);   // parte del trazo que tapan los guiones, si van promediados

// Si el periodo de los guiones, ya en pixeles, no llega a la distancia entre dos lineas de muestreo,
// dibujarlos uno a uno no aporta nada: el trazo entero con la cobertura media exacta es lo mismo.
// Devuelve esa cobertura, o -1 si hay que dibujar los guiones.
dcl-proc cicloGuion;
  dcl-pi *n float(8);
  end-pi;
  dcl-s cx    float(8) dim(1) based(pCx);
  dcl-s cy    float(8) dim(1) based(pCy);
  dcl-s cm    uns(3) dim(1) based(pCm);
  dcl-s nd    int(10);
  dcl-s i     int(20);
  dcl-s k     int(10);
  dcl-s j     int(10);
  dcl-s total float(8) inz(0);
  dcl-s largo float(8) inz(0);
  dcl-s suma  float(8) inz(0);
  dcl-s det   float(8);
  dcl-s f     float(8);
  dcl-s esc   float(8);
  dcl-s m     float(8);
  dcl-s t     float(8);
  dcl-s dx    float(8);
  dcl-s dy    float(8);
  nd = %int(g(G_NGUION));
  if nd = 0;
    return -1;
  endif;
  for i = 1 to nd;
    total += g(G_GUION + i);
  endfor;
  if %rem(nd : 2) = 1;
    total *= 2;                      // con un numero impar, guiones y huecos se turnan
  endif;
  det = %abs(g(1) * g(4) - g(2) * g(3));
  f = g(1) * g(1) + g(2) * g(2) + g(3) * g(3) + g(4) * g(4);
  esc = %sqrt((f + %sqrt(%max(f * f - 4 * det * det : 0.0))) / 2);   // lo mas que estira la matriz
  if not (total > 0 and total * esc < INVSUB);
    return -1;
  endif;
  for i = 2 to nCam;
    if cm(i) <> 1;
      dx = cx(i) - cx(i - 1);
      dy = cy(i) - cy(i - 1);
      largo += %sqrt(dx * dx + dy * dy);
    endif;
  endfor;
  if largo < 64 * total;             // cuatro guiones: importa donde caen
    return -1;
  endif;
  // Los remates alargan cada guion: el cuadrado, medio grosor por punta; el redondo, segun la distancia al eje
  m = g(G_GROSOR) / 2;
  if m * %sqrt(det) < 0.00001 and det > 0;
    m = 0.5 / %sqrt(det);
  endif;
  for j = 1 to 64;
    t = 0;
    if g(G_REMATE) = 1;
      t = (j - 0.5) / 64;
      t = 2 * m * %sqrt(1 - t * t);
    elseif g(G_REMATE) = 2;
      t = 2 * m;
    endif;
    for i = 1 to nd * (1 + %rem(nd : 2));
      k = %rem(i - 1 : nd) + 1;
      if %rem(i : 2) = 1;
        suma += g(G_GUION + k);
      else;
        suma += %min(t : g(G_GUION + k));
      endif;
    endfor;
  endfor;
  return %min(suma / (64 * total) : 1.0);
end-proc;

// Tramo [t0, t1] de una recta (punto y direccion unitaria de usuario) que puede tocar el recorte
dcl-proc tramoVisible;
  dcl-pi *n;
    x  float(8) value;
    y  float(8) value;
    ux float(8) value;
    uy float(8) value;
    l  float(8) value;
    t0 float(8);
    t1 float(8);
  end-pi;
  dcl-s p   float(8);
  dcl-s d   float(8);
  dcl-s a   float(8);
  dcl-s b   float(8);
  dcl-s mar float(8);
  dcl-s i   int(10);
  t0 = 0;
  t1 = l;
  mar = 2 + 1.5 * medio * %max(%abs(g(1)) + %abs(g(3)) : %abs(g(2)) + %abs(g(4)));
  for i = 1 to 2;
    p = x * g(i) + y * g(i + 2) + g(i + 4);
    d = ux * g(i) + uy * g(i + 2);
    a = g(G_REC + i) - mar - p;
    b = g(G_REC + i + 2) + mar - p;
    if %abs(d) < 1e-12;
      if a > 0 or b < 0;
        t1 = 0;
      endif;
    elseif d > 0;
      t0 = %max(t0 : a / d);
      t1 = %min(t1 : b / d);
    else;
      t0 = %max(t0 : b / d);
      t1 = %min(t1 : a / d);
    endif;
  endfor;
  if t1 < t0;
    t0 = l;
    t1 = l;
  endif;
end-proc;
