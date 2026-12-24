**FREE
// Fiuu-Boom: los pasos de una racha plegada (ver pliegue.rpgle), en un Mac con ARM64: siete instrucciones por paso y
// por cada ocho pixeles, sin pasar a 32 bits.
//
// Aqui R es 2**15 y solo divide a z*z, mas uno: x = (z*z + 1)/R + v*s + k mod p. sqrdmlah y sqrdmlsh suman y restan
// 2*a*b/2**16 con redondeo. Con m = (z*z + 1)/p mod 2**16, 2*z*z y 2*m*p acaban casi en los mismos 16 bits: los del
// segundo son los del primero mas dos, y con eso los dos redondeos dan justo (2*z*z + 2 - 2*m*p) / 2**16 (sin el
// uno, cuando la parte baja es la mitad exacta, sobraria una unidad). A v*s se le quita p por su cociente redondeado.
//
// Con v y z hasta 2.7*p, y k entre -0.91*p y 0.09*p (z*z no es negativo: se compensa de antemano): v*s deja menos de
// 0.67*p, m*p menos de p y z*z hasta 0.91*p mas, que en total no pasa de 2.7*p, con p hasta 4096.
dcl-c PG_ERRE 32768;
dcl-c PG_UNO  1;

dcl-proc pgAjusta;              // los numeros de los pasos ini + 1 a fin, como los quiere pgPasos; en ini esta p
  dcl-pi *n;
    ini int(10) value;
    fin int(10) value;
  end-pi;
  dcl-s ss  int(5) dim(1) based(pgS);
  dcl-s si  int(5) dim(1) based(pgSi);
  dcl-s kk  int(5) dim(1) based(pgK);
  dcl-s p   int(10);
  dcl-s k   int(10);
  dcl-s j   int(10);
  p = ss(ini);
  si(ini) = p16Inverso(p);
  for j = ini + 1 to fin;
    ss(j) = p16Centra(ss(j) : p);
    si(j) = %div(ss(j) * 65536 + %si(ss(j) < 0 : -p : p) : 2 * p);      // s/p * 2**15, redondeado
    k = p16Centra(kk(j) : p);
    kk(j) = k - %si(k > %div(p * 3 : 32) : p : 0);
  endfor;
end-proc;

dcl-proc pgOcho inline;
  dcl-pi *n ocho;
    v   ocho value;
    z   ocho value;
    s   int(5) value;
    si  int(5) value;
    k   ocho value;
    p   ocho value;
    inv ocho value;
    mas ocho value;             // inv otra vez: si el compilador lo sabe, gasta una instruccion mas
  end-pi;
  dcl-s x ocho;
  dcl-s m ocho;
  x = %neon('vqrdmlahq_s16' : k : z : z);
  m = %neon('vmlaq_s16' : mas : %neon('vmulq_s16' : z : z) : inv);
  x = %neon('vqrdmlshq_s16' : x : m : p);
  x = %neon('vmlaq_n_s16' : x : v : s);
  return %neon('vmlsq_s16' : x : %neon('vqrdmulhq_n_s16' : v : si) : p);
end-proc;

// Los pasos j a fin - 1, con n pixeles
dcl-proc pgPasos aparte;
  dcl-pi *n;
    pVe pointer value;
    pZe pointer value;
    n   int(10) value;
    j   int(10) value;
    fin int(10) value;
    p16 int(5) value;
    inv int(5) value;
  end-pi;
  dcl-s ss   int(5) dim(1) based(pgS);
  dcl-s si   int(5) dim(1) based(pgSi);
  dcl-s kk   int(5) dim(1) based(pgK);
  dcl-s v    ocho dim(1) based(pVe);
  dcl-s z    ocho dim(1) based(pZe);
  dcl-s i    int(10);
  dcl-s p    ocho;
  dcl-s r    ocho;
  dcl-s r2   ocho;
  dcl-s k1   ocho;
  dcl-s k2   ocho;
  dcl-s v1   ocho;
  dcl-s z1   ocho;
  dcl-s v2   ocho;
  dcl-s z2   ocho;
  dcl-s s1   int(5);
  dcl-s s2   int(5);
  dcl-s si1  int(5);
  dcl-s si2  int(5);
  p = %neon('vdupq_n_s16' : p16);
  r = %neon('vdupq_n_s16' : inv);
  r2 = %neon('vdupq_n_s16' : si(j - 1));
  n = %div(n : 8);
  dow j < fin - 1;                      // de dos en dos, sin pasar por la memoria, y 16 pixeles por vuelta
    s1 = ss(j);
    s2 = ss(j + 1);
    si1 = si(j);
    si2 = si(j + 1);
    k1 = %neon('vdupq_n_s16' : kk(j));
    k2 = %neon('vdupq_n_s16' : kk(j + 1));
    for i = 1 to n by 2;
      v1 = v(i);
      v2 = v(i + 1);
      z1 = z(i);
      z2 = z(i + 1);
      v1 = pgOcho(v1 : z1 : s1 : si1 : k1 : p : r : r2);
      v2 = pgOcho(v2 : z2 : s1 : si1 : k1 : p : r : r2);
      z1 = pgOcho(z1 : v1 : s2 : si2 : k2 : p : r : r2);
      z2 = pgOcho(z2 : v2 : s2 : si2 : k2 : p : r : r2);
      v(i) = v1;
      v(i + 1) = v2;
      z(i) = z1;
      z(i + 1) = z2;
    endfor;
    j += 2;
  enddo;
  if j < fin;
    k1 = %neon('vdupq_n_s16' : kk(j));
    for i = 1 to n;
      v1 = pgOcho(v(i) : z(i) : ss(j) : si(j) : k1 : p : r : r2);
      v(i) = z(i);
      z(i) = v1;
    endfor;
  endif;
end-proc;
