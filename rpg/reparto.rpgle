**FREE
// Fiuu-Boom: reparto de filas entre hilos. Cada trabajo deja sus datos en globales, que los hilos
// solo leen, y pide tandas de filas con siguienteFila hasta que se acaban.

dcl-c MAXREPARTO 16;
dcl-s rpCierre int(20) dim(16);
dcl-s rpListo  ind;
dcl-s rpSig    int(10);      // primera fila sin dar
dcl-s rpFin    int(10);
dcl-s rpGrano  int(10);

dcl-proc siguienteFila;      // primera fila de una tanda de rpGrano, o -1
  dcl-pi *n int(10);
  end-pi;
  dcl-s f int(10);
  cierreEcha(%addr(rpCierre));
  f = rpSig;
  rpSig += rpGrano;
  if f >= rpFin;
    f = -1;
    rpSig = rpFin;
  endif;
  cierreQuita(%addr(rpCierre));
  return f;
end-proc;

// Empieza a repartir [ini, fin) lanzando n - 1 hilos con «obrero». Quien llama hace despues lo
// mismo en su hilo (obrero(*null)) y acaba con esperaObreros().
dcl-s rpIds int(20) dim(MAXREPARTO);
dcl-s rpHay int(10);

dcl-proc lanzaObreros;
  dcl-pi *n;
    obrero pointer value;
    ini    int(10) value;
    fin    int(10) value;
    grano  int(10) value;
    n      int(10) value;
  end-pi;
  dcl-s i int(10);
  if not rpListo;
    cierreInicia(%addr(rpCierre) : *null);
    rpListo = *on;
  endif;
  rpSig = ini;
  rpFin = fin;
  rpGrano = %max(1 : grano);
  rpHay = 0;
  n = %min(%min(n : numHilos) : MAXREPARTO);
  for i = 2 to n;
    if hiloCrear(%addr(rpIds(rpHay + 1)) : *null : obrero : *null) <> 0;
      leave;
    endif;
    rpHay += 1;
  endfor;
end-proc;

dcl-proc esperaObreros;
  dcl-s i int(10);
  for i = 1 to rpHay;
    hiloEsperar(rpIds(i) : *null);
  endfor;
  rpHay = 0;
end-proc;
