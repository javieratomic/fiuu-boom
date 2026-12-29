**FREE
// fiuufirma: de una contrasena a una clave (PBKDF2, RFC 8018, y la de RFC 7292, apendice B), y los cifrados que aun llevan muchos .p12:
// DES triple (SP 800-67) y RC2 (RFC 2268). Solo descifran. Van por tablas, como el AES de cifra.rpgle: es para abrir el fichero de la
// clave en el equipo de su dueno, no delante de otro.

dcl-c PB_VUELTAS 100000000;    // de una derivacion, como mucho; antes la para el vigia

dcl-proc pbkdf2;
  dcl-pi *n;
    cual int(10) value;        // el resumen de HMAC
    pC   pointer value;
    nC   int(20) value;
    pS   pointer value;
    nS   int(20) value;
    vueltas int(20) value;
    pSal pointer value;
    n    int(10) value;
  end-pi;
  dcl-s base uns(20) dim(64);  // el HMAC, con la contrasena ya metida: se copia en cada vuelta
  dcl-s e uns(20) dim(64);
  dcl-s u uns(20) dim(8);
  dcl-s t uns(20) dim(8);
  dcl-s c uns(3) dim(4);
  dcl-s k int(10) inz(0);
  dcl-s i int(20);
  dcl-s j int(10);
  dcl-s h int(10);
  h = rsTam(cual);
  hmEmpieza(%addr(base) : cual : pC : nC);
  dow n > 0;
    k += 1;
    c(3) = %bitand(%shr(k : 8) : 255);
    c(4) = %bitand(k : 255);
    copia(%addr(e) : %addr(base) : 2 * RS_BYTES);
    rsMas(%addr(e) : pS : nS);
    rsMas(%addr(e) : %addr(c) : 4);
    hmAcaba(%addr(e) : %addr(u));
    copia(%addr(t) : %addr(u) : 64);
    for i = 2 to vueltas;
      copia(%addr(e) : %addr(base) : 2 * RS_BYTES);
      rsMas(%addr(e) : %addr(u) : h);
      hmAcaba(%addr(e) : %addr(u));
      for j = 1 to 8;
        t(j) = %bitxor(t(j) : u(j));
      endfor;
    endfor;
    copia(pSal : %addr(t) : %min(n : h));
    pSal += h;
    n -= h;
  enddo;
  olvida(%addr(base) : 2 * RS_BYTES);
  olvida(%addr(u) : 64);
  olvida(%addr(t) : 64);
end-proc;

// La de PKCS#12: id 1 da una clave, 2 un vector inicial y 3 la clave del MAC. La contrasena, en UTF-16 y con su cero detras. *off si la
// sal o la contrasena son desmedidas
dcl-proc kdf12;
  dcl-pi *n ind;
    cual int(10) value;
    id   int(10) value;
    pC   pointer value;
    nC   int(20) value;
    pS   pointer value;
    nS   int(20) value;
    vueltas int(20) value;
    pSal pointer value;
    n    int(10) value;
  end-pi;
  dcl-s d uns(3) dim(128);
  dcl-s l uns(3) dim(8192);    // la sal y la contrasena, repetidas hasta llenar bloques
  dcl-s a uns(3) dim(64);
  dcl-s e uns(20) dim(32);
  dcl-s s uns(3) dim(1) based(pS);
  dcl-s c uns(3) dim(1) based(pC);
  dcl-s u int(10);
  dcl-s v int(10);
  dcl-s dS int(20);
  dcl-s dC int(20);
  dcl-s i int(20);
  dcl-s j int(20);
  dcl-s x int(10);
  u = rsTam(cual);
  v = rsBloque(cual);
  dS = v * %div(nS + v - 1 : v);
  dC = v * %div(nC + v - 1 : v);
  if u = 0 or nS < 0 or nC < 0 or dS > 4096 or dC > 4096;
    return *off;
  endif;
  for i = 1 to v;
    d(i) = id;
  endfor;
  for i = 1 to dS;
    l(i) = s(%rem(i - 1 : nS) + 1);
  endfor;
  for i = 1 to dC;
    l(dS + i) = c(%rem(i - 1 : nC) + 1);
  endfor;
  dow n > 0;
    rsEmpieza(%addr(e) : cual);
    rsMas(%addr(e) : %addr(d) : v);
    rsMas(%addr(e) : %addr(l) : dS + dC);
    rsAcaba(%addr(e) : %addr(a));
    for i = 2 to vueltas;
      rsDe(cual : %addr(a) : u : %addr(a));
    endfor;
    copia(pSal : %addr(a) : %min(n : u));
    pSal += u;
    n -= u;
    if n > 0;
      for j = 0 to dS + dC - v by v;     // cada bloque, mas a repetido, mas 1
        x = 1;
        for i = v downto 1;
          x = x + l(j + i) + a(%rem(i - 1 : u) + 1);
          l(j + i) = %bitand(x : 255);
          x = %shr(x : 8);
        endfor;
      endfor;
    endif;
  enddo;
  olvida(%addr(l) : 8192);
  olvida(%addr(a) : 64);
  return *on;
end-proc;

// ------------------------------------------------------------------ DES
dcl-s dsHay ind;
dcl-s dsPi  uns(3) dim(64);    // permutaciones: de que bit sale cada uno, contando desde 1 por el de mas peso
dcl-s dsPf  uns(3) dim(64);
dcl-s dsP1  uns(3) dim(56);
dcl-s dsP2  uns(3) dim(48);
dcl-s dsSp  uns(10) dim(512);  // las ocho cajas S, con la permutacion P ya hecha
dcl-s dsK   uns(20) dim(48);   // tres claves, de 16 rondas de 48 bits

dcl-proc dsLee;                // una permutacion, escrita con dos cifras por bit
  dcl-pi *n;
    pT    pointer value;
    n     int(10) value;
    texto pointer value options(*string);
  end-pi;
  dcl-s t uns(3) dim(1) based(pT);
  dcl-s c uns(3) dim(1) based(texto);
  dcl-s i int(10);
  for i = 1 to n;
    t(i) = (c(2 * i - 1) - 48) * 10 + c(2 * i) - 48;
  endfor;
end-proc;

dcl-proc dsCambia;             // x, de nX bits, por esa permutacion
  dcl-pi *n uns(20);
    x  uns(20) value;
    nX int(10) value;
    pT pointer value;
    n  int(10) value;
  end-pi;
  dcl-s t uns(3) dim(1) based(pT);
  dcl-s r uns(20) inz(0);
  dcl-s i int(10);
  for i = 1 to n;
    r = %bitor(%shl(r : 1) : %bitand(%shr(x : nX - t(i)) : 1));
  endfor;
  return r;
end-proc;

dcl-proc dsPrepara;
  dcl-s p  uns(3) dim(32);
  dcl-s pS pointer;
  dcl-s s  uns(3) dim(1) based(pS);
  dcl-s i  int(10);
  dcl-s j  int(10);
  dcl-s f  int(10);
  dcl-s x  uns(20);
  if dsHay;
    return;
  endif;
  dsHay = *on;
  dsLee(%addr(dsPi) : 64 : '585042342618100260524436282012046254463830221406645648403224160857494133251709015951433527191103'
                         + '61534537292113056355473931231507');
  for i = 1 to 64;             // la del final es la contraria
    dsPf(dsPi(i)) = i;
  endfor;
  dsLee(%addr(dsP1) : 56 : '5749413325170901585042342618100259514335271911036052443663554739312315076254463830221406'
                         + '615345372921130528201204');
  dsLee(%addr(dsP2) : 48 : '141711240105032815062110231912042608160727201302415231374755304051453348444939563453464250362932');
  dsLee(%addr(p) : 32 : '1607202129122817011523260518311002082414322703091913300622110425');
  pS = 'E4D12FB83A6C59070F74E2D1A6CB953841E8D62BFC973A50FC8249175B3EA06D'
     + 'F18E6B34972DC05A3D47F28EC01A69B50E7BA4D158C6932FD8A13F42B67C05E9'
     + 'A09E63F51DC7B428D709346A285ECBF1D6498F30B12C5AE71AD069874FE3B52C'
     + '7DE3069A1285BC4FD8B56F03472C1AE9A690CB7DF13E52843F06A1D8945BC72E'
     + '2C417AB6853FD0E9EB2C47D150FA3986421BAD78F9C5630EB8C71E2D6F09A453'
     + 'C1AF92680D34E75BAF427C9561DE0B389EF528C3704A1DB6432C95FABE17608D'
     + '4B2EF08D3C975A61D0B7491AE35C2F8614BDC37EAF6805926BD814A7950FE23C'
     + 'D2846FB1A93E50C71FD8A374C56B0E927B419CE206ADF35821E74A8DFC90356B';
  for i = 0 to 7;
    for j = 0 to 63;           // j, los seis bits que entran: el primero y el ultimo eligen la fila
      f = %bitor(%bitand(j : 32) : %shl(%bitand(j : 1) : 4)) + %bitand(%shr(j : 1) : 15);
      x = hexa(s(64 * i + f + 1));
      dsSp(64 * i + j + 1) = dsCambia(%shl(x : 28 - 4 * i) : 32 : %addr(p) : 32);
    endfor;
  endfor;
end-proc;

dcl-proc dsClave;              // una de las tres claves de ocho bytes, a dsK
  dcl-pi *n;
    cual int(10) value;
    pK   pointer value;
  end-pi;
  dcl-s x uns(20);
  dcl-s c uns(10);
  dcl-s d uns(10);
  dcl-s i int(10);
  dcl-s n int(10);
  x = dsCambia(grande8(pK) : 64 : %addr(dsP1) : 56);
  c = %shr(x : 28);
  d = %bitand(x : 268435455);
  for i = 1 to 16;
    n = %si(i <= 2 or i = 9 or i = 16 : 1 : 2);
    c = %bitand(%bitor(%shl(c : n) : %shr(c : 28 - n)) : 268435455);
    d = %bitand(%bitor(%shl(d : n) : %shr(d : 28 - n)) : 268435455);
    x = c;
    x = %bitor(%shl(x : 28) : d);
    dsK(16 * (cual - 1) + i) = dsCambia(x : 56 : %addr(dsP2) : 48);
  endfor;
end-proc;

dcl-proc dsRondas;             // las 16 de una clave, sobre las dos mitades ya permutadas; al reves descifra
  dcl-pi *n uns(20);
    x    uns(20) value;
    cual int(10) value;
    reves ind value;
  end-pi;
  dcl-s l uns(10);
  dcl-s r uns(10);
  dcl-s f uns(10);
  dcl-s k uns(20);
  dcl-s i int(10);
  dcl-s j int(10);
  l = %shr(x : 32);
  r = %bitand(x : GN_32);
  for i = 1 to 16;
    k = dsK(16 * (cual - 1) + %si(reves : 17 - i : i));
    f = 0;
    for j = 0 to 7;
      f = %bitxor(f : dsSp(64 * j + %int(%bitxor(%shr(rota32(r : %bitand(4 * j + 31 : 31)) : 26) : %bitand(%shr(k : 42 - 6 * j) : 63))) + 1));
    endfor;
    f = %bitxor(f : l);
    l = r;
    r = f;
  endfor;
  x = r;                       // al final, las mitades quedan cambiadas
  return %bitor(%shl(x : 32) : l);
end-proc;

dcl-proc des3Descifra;         // CBC, en su sitio. n multiplo de 8; la clave, 24 bytes (o 16, si solo hay dos)
  dcl-pi *n;
    pK  pointer value;
    nK  int(10) value;
    pIv pointer value;
    p   pointer value;
    n   int(20) value;
  end-pi;
  dcl-s b  uns(3) dim(1) based(p);
  dcl-s iv uns(20);
  dcl-s c  uns(20);
  dcl-s x  uns(20);
  dcl-s i  int(20);
  dcl-s j  int(10);
  dsPrepara();
  dsClave(1 : pK);
  dsClave(2 : pK + 8);
  dsClave(3 : %si(nK = 24 : pK + 16 : pK));
  iv = grande8(pIv);
  for i = 0 to n - 8 by 8;
    c = grande8(p + i);
    x = dsCambia(c : 64 : %addr(dsPi) : 64);
    x = dsRondas(dsRondas(dsRondas(x : 3 : *on) : 2 : *off) : 1 : *on);
    x = %bitxor(dsCambia(x : 64 : %addr(dsPf) : 64) : iv);
    iv = c;
    for j = 1 to 8;
      b(i + j) = %bitand(%shr(x : 64 - 8 * j) : 255);
    endfor;
  endfor;
  olvida(%addr(dsK) : 384);
end-proc;

// ------------------------------------------------------------------ RC2
dcl-proc rc2Descifra;          // CBC, en su sitio, con una clave de nK bytes que valen por 8 * nK bits
  dcl-pi *n;
    pK  pointer value;
    nK  int(10) value;
    pIv pointer value;
    p   pointer value;
    n   int(20) value;
  end-pi;
  dcl-s pi pointer;
  dcl-s t  uns(3) dim(256);
  dcl-s h  uns(3) dim(1) based(pi);
  dcl-s kb uns(3) dim(1) based(pK);
  dcl-s b  uns(3) dim(1) based(p);
  dcl-s l  uns(3) dim(128);
  dcl-s k  uns(5) dim(64);
  dcl-s r  uns(5) dim(4);
  dcl-s iv uns(3) dim(8);
  dcl-s c  uns(3) dim(8);
  dcl-s i  int(20);
  dcl-s j  int(10);
  dcl-s v  int(10);
  dcl-s a  int(10);
  dcl-s x  int(10);
  dcl-s s  int(10);
  pi = 'D978F9C419DDB5ED28E9FD794AA0D89DC67E37832B76538E624C6488448BFBA2'
     + '179A59F587B34F1361456D8D09817D32BD8F40EB86B77B0BF09521225C6B4E82'
     + '54D66593CE60B21C7356C014A78CF1DC1275CA1F3BBEE4D1423DD430A33CB626'
     + '6FBF0EDA4669075727F21D9BBC944303F811C7F690EF3EE706C3D52FC8661ED7'
     + '08E8EADE8052EEF784AA72AC354D6A2A961AD2715A1549744B9FD05E0418A4EC'
     + 'C2E0416E0F51CBCC2491AF50A1F47039997C3A8523B8B47AFC02365B25559731'
     + '2D5DFA98E38A92AE05DF2910676CBAC9D300E6CFE19EA82C6316013F58E289A9'
     + '0D38341BAB33FFB0BB480C5FB9B1CD2EC5F3DB47E5A59C770AA62068FE7FC1AD';
  for j = 1 to 256;
    t(j) = hexa(h(2 * j - 1)) * 16 + hexa(h(2 * j));
  endfor;
  for j = 1 to nK;
    l(j) = kb(j);
  endfor;
  for j = nK + 1 to 128;
    l(j) = t(%bitand(l(j - 1) + l(j - nK) : 255) + 1);
  endfor;
  l(129 - nK) = t(l(129 - nK) + 1);
  for j = 128 - nK downto 1;
    l(j) = t(%bitxor(l(j + 1) : l(j + nK)) + 1);
  endfor;
  for j = 1 to 64;
    k(j) = l(2 * j - 1) + 256 * l(2 * j);
  endfor;
  copia(%addr(iv) : pIv : 8);
  for i = 0 to n - 8 by 8;
    copia(%addr(c) : p + i : 8);
    for j = 1 to 4;
      r(j) = c(2 * j - 1) + 256 * c(2 * j);
    endfor;
    x = 64;
    for v = 1 to 16;
      for j = 4 downto 1;
        s = %si(j = 1 : 1 : %si(j = 2 : 2 : %si(j = 3 : 3 : 5)));
        a = r(j);
        a = %bitand(%bitor(%shr(a : s) : %shl(a : 16 - s)) : 65535);
        r(j) = %bitand(a - k(x) - %bitand(r(%bitand(j + 2 : 3) + 1) : r(%bitand(j + 1 : 3) + 1))
                       - %bitand(%bitnot(r(%bitand(j + 2 : 3) + 1)) : r(%bitand(j : 3) + 1)) : 65535);
        x -= 1;
      endfor;
      if v = 5 or v = 11;
        for j = 4 downto 1;
          r(j) = %bitand(r(j) - k(%bitand(r(%bitand(j + 2 : 3) + 1) : 63) + 1) : 65535);
        endfor;
      endif;
    endfor;
    for j = 1 to 4;
      b(i + 2 * j - 1) = %bitxor(%bitand(r(j) : 255) : iv(2 * j - 1));
      b(i + 2 * j) = %bitxor(%shr(r(j) : 8) : iv(2 * j));
    endfor;
    copia(%addr(iv) : %addr(c) : 8);
  endfor;
  olvida(%addr(l) : 128);
  olvida(%addr(k) : 128);
end-proc;
