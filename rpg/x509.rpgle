**FREE
// fiuufirma: certificados X.509 (RFC 5280): lectura, firmas de unos sobre otros y cadena hasta una de las raices que da el usuario.

dcl-c X5_MAX 768;              // certificados a la vez, entre los de la firma y las raices
dcl-c X5_FIRMA 64;             // los de la firma

// Algoritmos de firma
dcl-c AL_NADA  0;
dcl-c AL_RSA   1;              // PKCS#1 v1.5
dcl-c AL_PSS   2;
dcl-c AL_ECDSA 3;
dcl-s alTipo int(10);          // el ultimo leido con alLee
dcl-s alHash int(10);          // su resumen; 0 si no lo dice
dcl-s alMg   int(10);          // y, en PSS, el de MGF1 y el largo de la sal
dcl-s alSal  int(10);

dcl-s nX5     int(10);
dcl-s x5P     pointer dim(X5_MAX);       // el buffer donde esta, y desde aqui todo son posiciones en el
dcl-s x5Ini   int(20) dim(X5_MAX);
dcl-s x5Fin   int(20) dim(X5_MAX);
dcl-s x5TbI   int(20) dim(X5_MAX);       // lo firmado
dcl-s x5TbF   int(20) dim(X5_MAX);
dcl-s x5SeI   int(20) dim(X5_MAX);       // numero de serie
dcl-s x5SeF   int(20) dim(X5_MAX);
dcl-s x5EmI   int(20) dim(X5_MAX);       // emisor y sujeto, con su cabecera
dcl-s x5EmF   int(20) dim(X5_MAX);
dcl-s x5SuI   int(20) dim(X5_MAX);
dcl-s x5SuF   int(20) dim(X5_MAX);
dcl-s x5Desde int(20) dim(X5_MAX);
dcl-s x5Hasta int(20) dim(X5_MAX);
dcl-s x5AlT   int(10) dim(X5_MAX);       // con que va firmado
dcl-s x5AlH   int(10) dim(X5_MAX);
dcl-s x5AlM   int(10) dim(X5_MAX);
dcl-s x5AlS   int(10) dim(X5_MAX);
dcl-s x5FiI   int(20) dim(X5_MAX);       // y la firma
dcl-s x5FiF   int(20) dim(X5_MAX);
dcl-s x5Clase int(10) dim(X5_MAX);       // su clave: 0 no se sabe usar, 1 RSA, 2 P-256, 3 P-384, 4 RSA solo para PSS
dcl-s x5NI    int(20) dim(X5_MAX);       // modulo, o el punto
dcl-s x5NF    int(20) dim(X5_MAX);
dcl-s x5EI    int(20) dim(X5_MAX);
dcl-s x5EF    int(20) dim(X5_MAX);
dcl-s x5PsH   int(10) dim(X5_MAX);       // y si es solo para PSS y lo dice, con que resumen
dcl-s x5Ca    int(10) dim(X5_MAX);       // -1 no lo dice, 0 no puede firmar certificados, 1 si
dcl-s x5Tope  int(10) dim(X5_MAX);       // cuantos intermedios puede haber debajo; -1, los que sean
dcl-s x5Uso   int(10) dim(X5_MAX);       // keyUsage, con el primer bit en el 1; -1 si no lo dice
dcl-s x5Para  int(10) dim(X5_MAX);       // extKeyUsage: -1 no lo dice, 0 para otras cosas, 1 firmar documentos, 2 sellos de tiempo, 3 los dos
dcl-s x5SkI   int(20) dim(X5_MAX);       // identificador de su clave y de la de quien lo firma (0, 0 si no estan)
dcl-s x5SkF   int(20) dim(X5_MAX);
dcl-s x5AkI   int(20) dim(X5_MAX);
dcl-s x5AkF   int(20) dim(X5_MAX);
dcl-s x5Raro  ind dim(X5_MAX);           // tiene algo critico que aqui no se entiende
dcl-s x5Raiz  ind dim(X5_MAX);           // la ha dado el usuario

dcl-proc alResumen;            // que resumen es el OID recien leido; negativo si no se conoce
  dcl-pi *n int(10);
    p pointer value;
  end-pi;
  if drTag <> DR_OID;
    return -1;
  endif;
  if drEs(p : drIni : drFin : '608648016503040201');
    return 256;
  elseif drEs(p : drIni : drFin : '608648016503040202');
    return 384;
  elseif drEs(p : drIni : drFin : '608648016503040203');
    return 512;
  elseif drEs(p : drIni : drFin : '2B0E03021A');
    return 1;
  elseif drEs(p : drIni : drFin : '2A864886F70D0205');      // MD5: se dice, y no se hace
    return -5;
  endif;
  return -1;
end-proc;

// Un AlgorithmIdentifier de resumen, entero entre ini y fin
dcl-proc alDigest;
  dcl-pi *n int(10);
    p   pointer value;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  if drPide(p : ini : fin : DR_LISTA) < 0;
    return -1;
  endif;
  ini = drIni;
  fin = drFin;
  drPide(p : ini : fin : DR_OID);
  return alResumen(p);
end-proc;

dcl-proc alPss;                // los parametros de PSS, entre ini y fin
  dcl-pi *n ind;
    p   pointer value;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s q  int(20);
  dcl-s i  int(20);
  dcl-s f  int(20);
  dcl-s t  int(10);
  dcl-s ultimo int(10) inz(159);
  alHash = 1;
  alMg = 1;
  alSal = 20;
  q = ini;
  dow q < fin;
    q = drLee(p : q : fin);
    if q < 0 or drTag <= ultimo or drTag > 163;
      return *off;
    endif;
    t = drTag;
    ultimo = t;
    i = drIni;
    f = drFin;
    if t = 160;
      alHash = alDigest(p : i : f);
    elseif t = 161;
      if drPide(p : i : f : DR_LISTA) < 0;
        return *off;
      endif;
      f = drFin;
      i = drPide(p : drIni : f : DR_OID);
      if i < 0;
        return *off;
      endif;
      if not drEs(p : drIni : drFin : '2A864886F70D010108');
        return *off;
      endif;
      alMg = alDigest(p : i : f);
    else;
      if drPide(p : i : f : DR_ENTERO) < 0;
        return *off;
      endif;
      i = drCorto(p : drIni : drFin);
      if t = 162;
        if i < 0 or i > RSA_MAX;
          return *off;
        endif;
        alSal = i;
      elseif i <> 1;
        return *off;
      endif;
    endif;
  enddo;
  return alHash > 0 and alMg > 0;
end-proc;

// Un AlgorithmIdentifier de firma, a alTipo y los demas. Lo que no se conoce sale AL_NADA
dcl-proc alLee;
  dcl-pi *n;
    p   pointer value;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s q int(20);
  dcl-s o int(20);
  dcl-s u int(10);
  dcl-s b uns(3) dim(1) based(p);
  alTipo = AL_NADA;
  alHash = 0;
  alMg = 0;
  alSal = 0;
  if drPide(p : ini : fin : DR_LISTA) < 0;
    return;
  endif;
  fin = drFin;
  q = drPide(p : drIni : fin : DR_OID);
  if q < 0;
    return;
  endif;
  o = drIni;
  if drFin - o = 9 and drEs(p : o : o + 8 : '2A864886F70D0101');
    u = b(o + 9);
    if u = 10;
      if drPide(p : q : fin : DR_LISTA) >= 0;
        if alPss(p : drIni : drFin);
          alTipo = AL_PSS;
        endif;
      endif;
    elseif u = 1 or u = 5 or u = 11 or u = 12 or u = 13;
      alTipo = AL_RSA;
      alHash = %si(u = 1 : 0 : %si(u = 5 : 1 : %si(u = 11 : 256 : %si(u = 12 : 384 : 512))));
    endif;
  elseif drEs(p : o : drFin : '2B0E03021D');            // sha1WithRSA, el de antes
    alTipo = AL_RSA;
    alHash = 1;
  elseif drEs(p : o : drFin : '2A8648CE3D0201');        // solo dice que la clave es de curva eliptica
    alTipo = AL_ECDSA;
  elseif drEs(p : o : drFin : '2A8648CE3D0401');
    alTipo = AL_ECDSA;
    alHash = 1;
  elseif drFin - o = 8 and drEs(p : o : o + 7 : '2A8648CE3D0403');
    u = b(o + 8);
    if u >= 2 and u <= 4;
      alTipo = AL_ECDSA;
      alHash = %si(u = 2 : 256 : %si(u = 3 : 384 : 512));
    endif;
  endif;
end-proc;

dcl-proc x5Clave;              // SubjectPublicKeyInfo, entre ini y fin
  dcl-pi *n ind;
    k   int(10) value;
    p   pointer value;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s q  int(20);
  dcl-s a  int(20);
  dcl-s aF int(20);
  dcl-s i  int(20);
  dcl-s f  int(20);
  dcl-s c  int(10) inz(0);
  q = drPide(p : ini : fin : DR_LISTA);
  if q < 0;
    return *off;
  endif;
  a = drIni;
  aF = drFin;
  if drPide(p : q : fin : DR_BITS) <> fin or drFin - drIni < 2;
    return *off;
  endif;
  if b(drIni + 1) <> 0;
    return *off;
  endif;
  i = drIni + 1;
  f = drFin;
  q = drPide(p : a : aF : DR_OID);
  if q < 0;
    return *off;
  endif;
  if drEs(p : drIni : drFin : '2A864886F70D010101');
    c = 1;
  elseif drEs(p : drIni : drFin : '2A864886F70D01010A');
    c = 4;
    if q < aF and drMira(p : q : aF) <> DR_NULO;
      if drPide(p : q : aF : DR_LISTA) < 0;
        return *off;
      endif;
      if not alPss(p : drIni : drFin);
        return *on;                      // clave que no se sabe usar
      endif;
      x5PsH(k) = alHash;
    endif;
  elseif drEs(p : drIni : drFin : '2A8648CE3D0201');
    if drPide(p : q : aF : DR_OID) >= 0;
      if drEs(p : drIni : drFin : '2A8648CE3D030107');
        c = 2;
      elseif drEs(p : drIni : drFin : '2B81040022');
        c = 3;
      endif;
    endif;
  endif;
  if c = 0;
    return *on;
  endif;
  if (c = 2 or c = 3) and (b(i + 1) = 6 or b(i + 1) = 7);
    return *on;                          // la forma hibrida, que RFC 5480 no admite, y otros si: no se sabe usar
  endif;
  if c = 2 or c = 3;
    x5NI(k) = i;
    x5NF(k) = f;
    x5Clase(k) = c;
    return *on;
  endif;
  if drPide(p : i : f : DR_LISTA) <> f;
    return *off;
  endif;
  f = drFin;
  q = drPide(p : drIni : f : DR_ENTERO);
  if q < 0;
    return *off;
  endif;
  x5NF(k) = drFin;
  x5NI(k) = drNatural(p : drIni : drFin);
  if x5NI(k) < 0 or drPide(p : q : f : DR_ENTERO) <> f;
    return *off;
  endif;
  x5EF(k) = drFin;
  x5EI(k) = drNatural(p : drIni : drFin);
  if x5EI(k) < 0;
    return *off;
  endif;
  if rsaBits(p + x5NI(k) : x5NF(k) - x5NI(k) : p + x5EI(k) : x5EF(k) - x5EI(k)) > 0;
    x5Clase(k) = c;
  endif;
  return *on;
end-proc;

// Una extension: su OID en [oI, oF) y su valor en [ini, fin). *off si esta mal escrita
dcl-proc x5Exten;
  dcl-pi *n ind;
    k    int(10) value;
    p    pointer value;
    oI   int(20) value;
    oF   int(20) value;
    crit ind value;
    ini  int(20) value;
    fin  int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s q int(20);
  dcl-s f int(20);
  dcl-s u int(10) inz(0);
  if oF - oI = 3 and drEs(p : oI : oI + 2 : '551D');
    u = b(oI + 3);
  endif;
  if u = 19;                             // basicConstraints
    if x5Ca(k) >= 0 or drPide(p : ini : fin : DR_LISTA) <> fin;
      return *off;
    endif;
    x5Ca(k) = 0;
    q = drIni;
    f = drFin;
    if drMira(p : q : f) = 1;
      q = drLee(p : q : f);
      if q < 0 or drFin - drIni <> 1;
        return *off;
      endif;
      x5Ca(k) = %si(b(drIni + 1) <> 0 : 1 : 0);
    endif;
    if q < f;
      if drPide(p : q : f : DR_ENTERO) <> f;
        return *off;
      endif;
      q = drCorto(p : drIni : drFin);
      if q < 0;
        return *off;
      endif;
      x5Tope(k) = %int(%min(q : 1000));
    endif;
  elseif u = 15;                         // keyUsage
    if x5Uso(k) >= 0 or drPide(p : ini : fin : DR_BITS) <> fin or drFin - drIni < 1;
      return *off;
    endif;
    x5Uso(k) = 0;
    for f = 0 to 8;                      // del primero, que es el de mas peso
      if drIni + 1 + %div(f : 8) < drFin;
        if %bitand(b(drIni + 2 + %div(f : 8)) : %shr(128 : %rem(f : 8))) <> 0;
          x5Uso(k) = %bitor(x5Uso(k) : %shl(1 : f));
        endif;
      endif;
    endfor;
  elseif u = 37;                         // extKeyUsage
    if x5Para(k) >= 0 or drPide(p : ini : fin : DR_LISTA) <> fin;
      return *off;
    endif;
    x5Para(k) = 0;
    q = drIni;
    f = drFin;
    dow q < f;
      q = drPide(p : q : f : DR_OID);
      if q < 0;
        return *off;
      endif;
      if drEs(p : drIni : drFin : '551D2500');                       // cualquiera
        x5Para(k) = 3;
      elseif drEs(p : drIni : drFin : '2B06010505070302')            // cliente, codigo, correo y documentos
         or drEs(p : drIni : drFin : '2B06010505070303') or drEs(p : drIni : drFin : '2B06010505070304')
         or drEs(p : drIni : drFin : '2B06010505070324') or drEs(p : drIni : drFin : '2A864886F72F010105')    // Adobe
         or drEs(p : drIni : drFin : '2B0601040182370A030C');        // Microsoft
        x5Para(k) = %bitor(x5Para(k) : 1);
      elseif drEs(p : drIni : drFin : '2B06010505070308');
        x5Para(k) = %bitor(x5Para(k) : 2);
      endif;
    enddo;
  elseif u = 14;                         // identificador de su clave
    if x5SkF(k) > 0 or drPide(p : ini : fin : DR_OCTETOS) <> fin;
      return *off;
    endif;
    x5SkI(k) = drIni;
    x5SkF(k) = drFin;
  elseif u = 35;                         // y de la de su emisor
    if x5AkF(k) > 0 or drPide(p : ini : fin : DR_LISTA) <> fin;
      return *off;
    endif;
    f = drFin;
    if drMira(p : drIni : f) = 128;
      if drLee(p : drIni : f) < 0;
        return *off;
      endif;
      x5AkI(k) = drIni;
      x5AkF(k) = drFin;
    endif;
  elseif u = 30;                         // nameConstraints: no se miran, asi que no se da por buena, sea critica o no
    x5Raro(k) = *on;
  elseif crit and u <> 32 and u <> 17 and u <> 18 and u <> 31 and not drEs(p : oI : oF : '2B06010505070103');
    x5Raro(k) = *on;                     // se conocen las politicas, los otros nombres, las listas de revocacion y qcStatements
  endif;
  return *on;
end-proc;

// Lee el certificado que hay en [ini, fin) de p y lo apunta. Devuelve su numero, o 0. p tiene que seguir en su sitio
dcl-proc x5Lee;
  dcl-pi *n int(10);
    p   pointer value;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s b  uns(3) dim(1) based(p);
  dcl-s k  int(10);
  dcl-s q  int(20);
  dcl-s f  int(20);
  dcl-s t  int(20);
  dcl-s tF int(20);
  dcl-s aI int(20);
  dcl-s aF int(20);
  dcl-s eF int(20);
  dcl-s oI int(20);
  dcl-s oF int(20);
  dcl-s x  int(20);
  dcl-s crit ind;
  dcl-s suelto ind;
  if nX5 >= X5_MAX;
    return 0;
  endif;
  k = nX5 + 1;
  suelto = drSuelto;
  drSuelto = *off;
  x5P(k) = p;
  x5Ini(k) = ini;
  x5Fin(k) = fin;
  x5Clase(k) = 0;
  x5PsH(k) = 0;
  x5Ca(k) = -1;
  x5Tope(k) = -1;
  x5Uso(k) = -1;
  x5Para(k) = -1;
  x5SkI(k) = 0;
  x5SkF(k) = 0;
  x5AkI(k) = 0;
  x5AkF(k) = 0;
  x5NI(k) = 0;
  x5NF(k) = 0;
  x5EI(k) = 0;
  x5EF(k) = 0;
  x5Raro(k) = *off;
  x5Raiz(k) = *off;
  if drPide(p : ini : fin : DR_LISTA) <> fin;
    return 0;
  endif;
  f = drFin;
  x5TbI(k) = drIni;
  q = drPide(p : drIni : f : DR_LISTA);
  if q < 0;
    return 0;
  endif;
  x5TbF(k) = q;
  t = drIni;
  tF = drFin;
  aI = q;                                // el algoritmo de fuera, y detras la firma
  q = drPide(p : q : f : DR_LISTA);
  if q < 0;
    return 0;
  endif;
  aF = q;
  if drPide(p : q : f : DR_BITS) <> f or drFin - drIni < 2;
    return 0;
  endif;
  if b(drIni + 1) <> 0;
    return 0;
  endif;
  x5FiI(k) = drIni + 1;
  x5FiF(k) = drFin;
  alLee(p : aI : aF);
  x5AlT(k) = alTipo;
  x5AlH(k) = alHash;
  x5AlM(k) = alMg;
  x5AlS(k) = alSal;
  if alTipo <> AL_NADA and alHash = 0;
    x5AlT(k) = AL_NADA;
  endif;
  // lo de dentro
  if drMira(p : t : tF) = 160;
    t = drLee(p : t : tF);
  endif;
  t = drPide(p : t : tF : DR_ENTERO);
  if t < 0 or drFin = drIni;
    return 0;
  endif;
  x5SeI(k) = drIni;
  x5SeF(k) = drFin;
  q = t;
  t = drPide(p : t : tF : DR_LISTA);
  if t < 0 or not drIgual(p : q : t : p : aI : aF);       // el algoritmo, dentro y fuera, ha de ser el mismo
    return 0;
  endif;
  x5EmI(k) = t;
  t = drPide(p : t : tF : DR_LISTA);
  x5EmF(k) = t;
  if t < 0;
    return 0;
  endif;
  t = drPide(p : t : tF : DR_LISTA);     // validez
  if t < 0;
    return 0;
  endif;
  eF = drFin;
  q = drLee(p : drIni : eF);
  x5Desde(k) = drFecha(p);
  if q < 0;
    return 0;
  endif;
  q = drLee(p : q : eF);
  x5Hasta(k) = drFecha(p);
  if q <> eF or x5Desde(k) = FE_NADA or x5Hasta(k) = FE_NADA;
    return 0;
  endif;
  x5SuI(k) = t;
  t = drPide(p : t : tF : DR_LISTA);
  x5SuF(k) = t;
  if t < 0;
    return 0;
  endif;
  t = drPide(p : t : tF : DR_LISTA);
  if t < 0;
    return 0;
  endif;
  if not x5Clave(k : p : drIni : drFin);
    return 0;
  endif;
  for x = 1 to 2;                        // identificadores antiguos
    if drMira(p : t : tF) = 128 + x;
      t = drLee(p : t : tF);
    endif;
  endfor;
  if drMira(p : t : tF) = 163;
    t = drLee(p : t : tF);
    if t < 0;
      return 0;
    endif;
    eF = drFin;
    if drPide(p : drIni : eF : DR_LISTA) <> eF;
      return 0;
    endif;
    q = drIni;
    eF = drFin;
    dow q < eF;
      q = drPide(p : q : eF : DR_LISTA);
      if q < 0;
        return 0;
      endif;
      f = drFin;
      x = drPide(p : drIni : f : DR_OID);
      if x < 0;
        return 0;
      endif;
      oI = drIni;
      oF = drFin;
      crit = *off;
      if drMira(p : x : f) = 1;
        x = drLee(p : x : f);
        if x < 0 or drFin - drIni <> 1;
          return 0;
        endif;
        crit = b(drIni + 1) <> 0;
      endif;
      if drPide(p : x : f : DR_OCTETOS) <> f;
        return 0;
      endif;
      if not x5Exten(k : p : oI : oF : crit : drIni : drFin);
        return 0;
      endif;
    enddo;
  endif;
  if t <> tF or drSuelto;                // sobra algo, o no es DER
    return 0;
  endif;
  drSuelto = suelto;
  nX5 = k;
  return k;
end-proc;

dcl-proc x5Sirve;              // deja el extKeyUsage del certificado k usarlo para eso? 1 firmar documentos, 2 sellos de tiempo
  dcl-pi *n ind;
    k    int(10) value;
    para int(10) value;
  end-pi;
  return x5Para(k) < 0 or %bitand(%max(x5Para(k) : 0) : para) <> 0;
end-proc;

dcl-c FI_BUENA 1;
dcl-c FI_MALA  0;
dcl-c FI_NOSE  -1;             // con un algoritmo o una clave que no se manejan

// Es [pS, nS) la firma de ese resumen con la clave del certificado k?
dcl-proc x5Mira;
  dcl-pi *n int(10);
    k    int(10) value;
    tipo int(10) value;
    cual int(10) value;
    mg   int(10) value;
    sal  int(10) value;
    pH   pointer value;
    pS   pointer value;
    nS   int(20) value;
  end-pi;
  dcl-s pN pointer;
  dcl-s nN int(20);
  dcl-s pE pointer;
  dcl-s nE int(20);
  dcl-s c  int(10);
  dcl-s q  uns(10) dim(36);
  dcl-s r  int(20);
  dcl-s rF int(20);
  dcl-s s  int(20);
  dcl-s t  int(20);
  c = x5Clase(k);
  pN = x5P(k) + x5NI(k);
  nN = x5NF(k) - x5NI(k);
  pE = x5P(k) + x5EI(k);
  nE = x5EF(k) - x5EI(k);
  if c = 0 or rsTam(cual) = 0;
    return FI_NOSE;
  endif;
  if tipo = AL_RSA and c = 1;
    return %si(rsaMira(cual : pH : pN : nN : pE : nE : pS : nS) : FI_BUENA : FI_MALA);
  elseif tipo = AL_PSS and (c = 1 or c = 4);
    if x5PsH(k) > 0 and x5PsH(k) <> cual;
      return FI_MALA;                    // la clave es solo para otro resumen
    endif;
    return %si(rsaMiraPss(cual : mg : sal : pH : pN : nN : pE : nE : pS : nS) : FI_BUENA : FI_MALA);
  elseif tipo = AL_ECDSA and (c = 2 or c = 3);
    if not cvPunto(c - 1 : %addr(q) : pN : nN);
      return FI_MALA;
    endif;
    if drPide(pS : 0 : nS : DR_LISTA) <> nS;
      return FI_MALA;
    endif;
    nS = drFin;
    t = drPide(pS : drIni : nS : DR_ENTERO);
    if t < 0;
      return FI_MALA;
    endif;
    rF = drFin;
    r = drNatural(pS : drIni : drFin);
    if drPide(pS : t : nS : DR_ENTERO) <> nS;
      return FI_MALA;
    endif;
    s = drNatural(pS : drIni : drFin);
    if r < 0 or s < 0;
      return FI_MALA;
    endif;
    return %si(ecdsaMira(c - 1 : %addr(q) : pH : rsTam(cual) : pS + r : rF - r : pS + s : drFin - s) : FI_BUENA : FI_MALA);
  elseif tipo = AL_NADA;
    return FI_NOSE;
  endif;
  return FI_MALA;                        // una firma de RSA con clave de curva, por ejemplo
end-proc;

// Firmo el certificado j al k?
dcl-proc x5Firmado;
  dcl-pi *n int(10);
    k int(10) value;
    j int(10) value;
  end-pi;
  dcl-s h uns(3) dim(64);
  if x5AlT(k) = AL_NADA;
    return FI_NOSE;
  endif;
  rsDe(x5AlH(k) : x5P(k) + x5TbI(k) : x5TbF(k) - x5TbI(k) : %addr(h));
  return x5Mira(j : x5AlT(k) : x5AlH(k) : x5AlM(k) : x5AlS(k) : %addr(h) : x5P(k) + x5FiI(k) : x5FiF(k) - x5FiI(k));
end-proc;

// Esta aqui quien dice el certificado k que lo ha firmado, y no es verdad? Tiene que ser esa clave, por su identificador: con el mismo
// nombre puede haber varias. Si no esta, no se sabe
dcl-proc x5Ajeno;
  dcl-pi *n ind;
    k int(10) value;
  end-pi;
  dcl-s j int(10);
  dcl-s r int(10);
  dcl-s malas int(10) inz(0);
  for j = 1 to nX5;
    if drIgual(x5P(k) : x5EmI(k) : x5EmF(k) : x5P(j) : x5SuI(j) : x5SuF(j));
      r = x5Firmado(k : j);
      if r <> FI_MALA or malas > 8;
        return *off;
      endif;
      if x5AkF(k) > 0 and x5SkF(j) > 0 and drIgual(x5P(k) : x5AkI(k) : x5AkF(k) : x5P(j) : x5SkI(j) : x5SkF(j));
        malas += 1;
      endif;
    endif;
  endfor;
  return malas > 0;
end-proc;

// ------------------------------------------------------------------ la cadena
dcl-c CA_HONDO 10;             // certificados de una cadena
dcl-c CA_PRUEBAS 200;          // firmas que se miran buscandola
dcl-c CA_NADA   0;             // no llega a ninguna raiz de las dadas
dcl-c CA_NOSE   1;             // no llega, pero hay algo por el camino que no se sabe comprobar
dcl-c CA_MALA   2;             // llega, y alguno no podia firmar al siguiente
dcl-c CA_FECHA  3;             // llega, y hoy alguno esta fuera de sus fechas
dcl-c CA_BUENA  4;
dcl-s caPor   int(10) dim(CA_HONDO);     // por donde va
dcl-s caMejor int(10);
dcl-s caVeces int(10);
dcl-s caAhora int(20);         // segundos desde 1970
dcl-s caHora  int(20);         // la que declara la firma, o FE_NADA
dcl-s caEntonces ind;          // a esa hora estaban todos en fecha (en la mejor)
dcl-s caDebil ind;             // y alguno va firmado con SHA-1
dcl-s caCorta ind;             // y algun emisor tiene una clave RSA corta
dcl-s caLargo int(10);         // y cuantos son
dcl-s caPara  int(10);         // para que ha de servir el primero: 1 firmar documentos, 2 sellos de tiempo

dcl-proc caValora;             // la cadena de n que hay en caPor, que acaba en una raiz
  dcl-pi *n;
    n int(10) value;
  end-pi;
  dcl-s i int(10);
  dcl-s k int(10);
  dcl-s r int(10) inz(CA_BUENA);
  dcl-s hoy ind inz(*on);
  dcl-s antes ind inz(*on);
  dcl-s debil ind inz(*off);
  dcl-s corta ind inz(*off);
  dcl-s bajo int(10) inz(0);             // intermedios por debajo, sin contar los que se firman a si mismos
  for i = 1 to n;
    k = caPor(i);
    hoy = hoy and caAhora >= x5Desde(k) and caAhora <= x5Hasta(k);
    antes = antes and caHora >= x5Desde(k) and caHora <= x5Hasta(k);
    if i < n;
      debil = debil or x5AlH(k) = 1;
    endif;
    if x5Raro(k) or not x5Sirve(k : caPara);                      // el extKeyUsage de un emisor limita a los que tiene debajo
      r = CA_MALA;
    endif;
    if i = 1;
      if x5Uso(k) >= 0 and %bitand(x5Uso(k) : 3) = 0;             // digitalSignature o nonRepudiation
        r = CA_MALA;
      endif;
      if caPara = 2 and x5Para(k) <> 2;
        r = CA_MALA;
      endif;
    else;
      if x5Clase(k) = 1 or x5Clase(k) = 4;
        corta = corta or rsaBits(x5P(k) + x5NI(k) : x5NF(k) - x5NI(k) : x5P(k) + x5EI(k) : x5EF(k) - x5EI(k)) < 2048;
      endif;
      if x5Ca(k) = 0 or x5Ca(k) < 0 and not x5Raiz(k);
        r = CA_MALA;
      endif;
      if x5Uso(k) >= 0 and %bitand(x5Uso(k) : 32) = 0;            // keyCertSign
        r = CA_MALA;
      endif;
      if x5Tope(k) >= 0 and bajo > x5Tope(k);
        r = CA_MALA;
      endif;
      if not drIgual(x5P(k) : x5EmI(k) : x5EmF(k) : x5P(k) : x5SuI(k) : x5SuF(k));
        bajo += 1;
      endif;
    endif;
  endfor;
  if r = CA_BUENA and not hoy;
    r = CA_FECHA;
  endif;
  if r > caMejor or r = CA_FECHA and caMejor = CA_FECHA and antes and not caEntonces;
    caMejor = r;
    caEntonces = antes and caHora <> FE_NADA;
    caDebil = debil;
    caCorta = corta;
    caLargo = n;
  endif;
end-proc;

dcl-proc caSube;               // sigue desde el ultimo de los n que hay
  dcl-pi *n;
    n int(10) value;
  end-pi;
  dcl-s k int(10);
  dcl-s j int(10);
  dcl-s i int(10);
  dcl-s r int(10);
  dcl-s esta ind;
  k = caPor(n);
  for j = 1 to nX5;                      // esta entre las raices? Vale el mismo certificado, byte a byte
    if x5Raiz(j);
      if drIgual(x5P(k) : x5Ini(k) : x5Fin(k) : x5P(j) : x5Ini(j) : x5Fin(j));
        caPor(n) = j;
        caValora(n);
        caPor(n) = k;
        return;
      endif;
    endif;
  endfor;
  if n >= CA_HONDO;
    return;
  endif;
  for j = 1 to nX5;                      // las raices van delante: primero ellas
    if caMejor = CA_BUENA;
      return;
    endif;
    if not drIgual(x5P(k) : x5EmI(k) : x5EmF(k) : x5P(j) : x5SuI(j) : x5SuF(j));
      iter;
    endif;
    if x5AkF(k) > 0 and x5SkF(j) > 0;
      if not drIgual(x5P(k) : x5AkI(k) : x5AkF(k) : x5P(j) : x5SkI(j) : x5SkF(j));
        iter;
      endif;
    endif;
    esta = *off;
    for i = 1 to n;
      esta = esta or caPor(i) = j;
    endfor;
    if esta;
      iter;
    endif;
    caVeces += 1;
    if caVeces > CA_PRUEBAS;
      caMejor = %max(caMejor : CA_NOSE);
      return;
    endif;
    r = x5Firmado(k : j);
    if r = FI_NOSE;
      caMejor = %max(caMejor : CA_NOSE);
    endif;
    if r = FI_BUENA;
      caPor(n + 1) = j;
      caSube(n + 1);
    endif;
  endfor;
end-proc;

dcl-proc caBusca;              // la mejor cadena del certificado k. Deja lo que ha salido en caMejor y companeros
  dcl-pi *n;
    k int(10) value;
  end-pi;
  caMejor = CA_NADA;
  caVeces = 0;
  caEntonces = *off;
  caDebil = *off;
  caCorta = *off;
  caLargo = 0;
  caPor(1) = k;
  caSube(1);
end-proc;

// ------------------------------------------------------------------ raices, en PEM
dcl-proc base64;               // lo que vale esa letra; -1 si no es
  dcl-pi *n int(10);
    c int(10) value;
  end-pi;
  if c >= 65 and c <= 90;
    return c - 65;
  elseif c >= 97 and c <= 122;
    return c - 71;
  elseif c >= 48 and c <= 57;
    return c + 4;
  elseif c = 43;
    return 62;
  elseif c = 47;
    return 63;
  endif;
  return -1;
end-proc;

dcl-c X5_FICH 16777216;        // un fichero de raices no pasa de aqui

// Un fichero entero, en memoria. *null si no se puede o es demasiado grande
dcl-proc leeEntero;
  dcl-pi *n pointer;
    ruta pointer value;
    tope int(20) value;
    n    int(20);
  end-pi;
  dcl-s f pointer;
  dcl-s p pointer;
  n = 0;
  f = abreFich(ruta : 'rb');
  if f = *null;
    return *null;
  endif;
  p = reserva(tope + 1);
  if p <> *null;
    n = leeFich(p : 1 : tope + 1 : f);
    if n > tope;
      libera(p);
      p = *null;
    endif;
  endif;
  cierraFich(f);
  return p;
end-proc;

// Cada certificado del PEM, a la lista, como raiz. Se decodifica encima de si mismo, y ahi se queda. Devuelve cuantos hay; los que no se
// entienden se cuentan en malos
dcl-proc x5Pem;
  dcl-pi *n int(10);
    p     pointer value;
    n     int(20) value;
    malos int(10);
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s i int(20) inz(0);
  dcl-s o int(20);
  dcl-s ini int(20);
  dcl-s v uns(10);
  dcl-s bits int(10);
  dcl-s c int(10);
  dcl-s hay int(10) inz(0);
  dcl-s dentro ind;
  malos = 0;
  dow i + 27 <= n;
    if b(i + 1) <> 45;
      i += 1;
      iter;
    endif;
    if iguales(p + i : '-----BEGIN CERTIFICATE-----' : 27) <> 0;
      i += 1;
      iter;
    endif;
    ini = i;
    o = i;
    i += 27;
    v = 0;
    bits = 0;
    dentro = *on;
    dow dentro and i < n;
      c = base64(b(i + 1));
      if c >= 0;
        v = %bitand(v * 64 + c : 65535);
        bits += 6;
        if bits >= 8;
          bits -= 8;
          b(o + 1) = %bitand(%shr(v : bits) : 255);
          o += 1;
        endif;
        i += 1;
      elseif b(i + 1) = 45;
        dentro = *off;
      else;
        i += 1;
      endif;
    enddo;
    c = x5Lee(p : ini : o);
    if c = 0;
      malos += 1;
    else;
      x5Raiz(c) = *on;
      hay += 1;
    endif;
  enddo;
  return hay;
end-proc;

// ------------------------------------------------------------------ nombres, para la salida
dcl-proc x5Atributo;           // el nombre corto de un tipo de atributo, o sus numeros
  dcl-pi *n;
    p   pointer value;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s t pointer inz(*null);
  dcl-s u int(10);
  dcl-s v int(20);
  dcl-s primero ind inz(*on);
  if fin - ini = 3 and drEs(p : ini : ini + 2 : '5504');
    u = b(ini + 3);
    t = %si(u = 3 : 'CN' : %si(u = 4 : 'SN' : %si(u = 5 : 'serialNumber' : %si(u = 6 : 'C' : %si(u = 7 : 'L' : %si(u = 8 : 'ST' : *null))))));
    if t = *null;
      t = %si(u = 9 : 'street' : %si(u = 10 : 'O' : %si(u = 11 : 'OU' : %si(u = 12 : 'title' : %si(u = 42 : 'GN'
          : %si(u = 97 : 'organizationIdentifier' : *null))))));
    endif;
  elseif drEs(p : ini : fin : '2A864886F70D010901');
    t = 'emailAddress';
  elseif drEs(p : ini : fin : '0992268993F22C640119');
    t = 'DC';
  elseif drEs(p : ini : fin : '0992268993F22C640101');
    t = 'UID';
  endif;
  if t <> *null;
    jsPon(t);
    return;
  endif;
  if fin - ini > 64 or fin <= ini;
    jsPon('?');
    return;
  endif;
  v = 0;
  dow ini < fin;
    if v > 72057594037927935;
      jsPon('?');
      return;
    endif;
    v = v * 128 + %bitand(b(ini + 1) : 127);
    if b(ini + 1) < 128;
      if primero;
        u = %int(%min(%div(v : 40) : 2));
        jsNum(u);
        v -= 40 * u;
        primero = *off;
      endif;
      jsByte(46);
      jsNum(v);
      v = 0;
    endif;
    ini += 1;
  enddo;
end-proc;

// Un Name entre ini y fin (con su cabecera), como texto JSON: atributos en el orden en que vienen. Con solo, unicamente el CN
dcl-proc x5Nombre;
  dcl-pi *n;
    p    pointer value;
    ini  int(20) value;
    fin  int(20) value;
  end-pi;
  dcl-s q  int(20);
  dcl-s s  int(20);
  dcl-s sF int(20);
  dcl-s a  int(20);
  dcl-s aF int(20);
  dcl-s t  int(10);
  dcl-s n  int(10) inz(0);
  jsByte(34);
  if drPide(p : ini : fin : DR_LISTA) >= 0;
    q = drIni;
    fin = drFin;
    dow q < fin and n < 100;
      q = drPide(p : q : fin : DR_BOLSA);
      if q < 0;
        jsPon('?');
        leave;
      endif;
      s = drIni;
      sF = drFin;
      if n > 0;
        jsPon(', ');
      endif;
      ini = s;
      dow s < sF and n < 100;
        if s > ini;
          jsPon('+');
        endif;
        n += 1;
        s = drPide(p : s : sF : DR_LISTA);
        if s < 0;
          jsPon('?');
          leave;
        endif;
        aF = drFin;
        a = drPide(p : drIni : aF : DR_OID);
        if a < 0;
          jsPon('?');
          leave;
        endif;
        x5Atributo(p : drIni : drFin);
        jsByte(61);
        if drLee(p : a : aF) < 0;
          jsPon('?');
          leave;
        endif;
        t = drTag;
        if t = 12;
          jsTexto(p : drIni : drFin : JC_UTF8 : *on);
        elseif t = 30;
          jsTexto(p : drIni : drFin : JC_UTF16 : *on);
        elseif t = 28;
          jsTexto(p : drIni : drFin : JC_UTF32 : *on);
        elseif t = 18 or t = 19 or t = 20 or t = 22 or t = 26;
          jsTexto(p : drIni : drFin : JC_LATIN : *on);
        else;
          jsByte(35);
          jsHexa(p : drIni : %min(drFin : drIni + 256));
        endif;
      enddo;
    enddo;
  endif;
  jsByte(34);
end-proc;
