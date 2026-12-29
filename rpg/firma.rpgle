**FREE
// fiuufirma firma: pone en un PDF una firma con certificado (PAdES basico, ETSI.CAdES.detached), y la escribe en otro fichero.

dcl-pr faBorra int(10) extproc('remove');
  nombre pointer value;
end-pr;

dcl-s faQuieto ind;            // se esta escribiendo la salida: el vigia ya no corta
// Lo que se pide
dcl-s faMotivo pointer;        // en UTF-8, o *null
dcl-s faNMot   int(20);
dcl-s faLugar  pointer;
dcl-s faNLug   int(20);
dcl-s faPag    int(20) inz(1);
dcl-s faVisible ind;
dcl-s faCaja   int(20) dim(4); // en centesimas de punto, desde la esquina de abajo a la izquierda de la pagina tal como se ve
// Y lo que va saliendo
dcl-s faFecha  char(1) dim(48);          // D:20260131120000+01'00'
dcl-s faTexto  char(1) dim(48);          // 31-01-2026 12:00:00 +01:00
dcl-s faNombre int(20) dim(256);         // el del firmante, letra a letra
dcl-s faNNom   int(10);
dcl-s faRaros  ind;                      // con letras que la fuente no tiene
dcl-s faNPag   int(20);                  // la pagina: su objeto
dcl-s faGPag   int(20);
dcl-s faRaiz   int(20);                  // y el catalogo, y donde esta
dcl-s faPRaiz  int(20);
dcl-s faNueva  int(20);                  // numero del campo nuevo
dcl-s faGiro   int(10);                  // /Rotate de la pagina: 0, 90, 180 o 270
dcl-s faDonde  int(20) dim(4);           // y /Rect, en centesimas
dcl-s faSale   int(20);                  // bytes del fichero que sale

// ------------------------------------------------------------------ la hora y el nombre
dcl-proc faHora;               // la de aqui, con lo que va de ella a la de Greenwich
  dcl-pi *n ind;
  end-pi;
  dcl-s t int(10) dim(16);
  dcl-s d int(20);
  dcl-s s int(10);
  dcl-s a int(10);
  if not usHora(%addr(t) : caAhora);
    return *off;
  endif;
  a = t(6) + 1900;
  d = feSegundos(a : t(5) + 1 : t(4) : t(3) : t(2) : t(1)) - caAhora;
  if d < -86400 or d > 86400;
    return *off;
  endif;
  s = %si(d < 0 : 45 : 43);
  d = %div(%si(d < 0 : -d : d) + 30 : 60);
  compon(%addr(faFecha) : 'D:%04d%02d%02d%02d%02d%02d%c%02d''%02d''' : a : t(5) + 1 : t(4) : t(3) : t(2) : t(1) : s
         : %int(%div(d : 60)) : %int(%rem(d : 60)));
  compon(%addr(faTexto) : '%02d-%02d-%04d %02d:%02d:%02d %c%02d:%02d' : t(4) : t(5) + 1 : a : t(3) : t(2) : t(1) : s
         : %int(%div(d : 60)) : %int(%rem(d : 60)));
  return *on;
end-proc;

dcl-proc faQuien;              // el nombre del certificado k: su CN; si no tiene, su O
  dcl-pi *n;
    k int(10) value;
  end-pi;
  dcl-s p   pointer;
  dcl-s q   int(20);
  dcl-s fin int(20);
  dcl-s s   int(20);
  dcl-s sF  int(20);
  dcl-s a   int(20);
  dcl-s c   int(20);
  dcl-s t   int(10);
  dcl-s que int(10);
  dcl-s hay int(10) inz(0);
  p = x5P(k);
  faNNom = 0;
  if drPide(p : x5SuI(k) : x5SuF(k) : DR_LISTA) < 0;
    return;
  endif;
  q = drIni;
  fin = drFin;
  dow q >= 0 and q < fin;
    q = drPide(p : q : fin : DR_BOLSA);
    s = drIni;
    sF = drFin;
    dow q >= 0 and s >= 0 and s < sF;
      s = drPide(p : s : sF : DR_LISTA);
      if s < 0;
        leave;
      endif;
      c = drFin;
      a = drPide(p : drIni : c : DR_OID);
      que = %si(a < 0 : 0 : %si(drEs(p : drIni : drFin : '550403') : 2 : %si(drEs(p : drIni : drFin : '55040A') : 1 : 0)));
      if que <= hay;
        iter;
      endif;
      if drLee(p : a : c) < 0;
        iter;
      endif;
      hay = que;
      t = %si(drTag = 12 : JC_UTF8 : %si(drTag = 30 : JC_UTF16 : %si(drTag = 28 : JC_UTF32 : JC_LATIN)));
      a = drIni;
      c = drFin;
      faNNom = 0;
      dow a < c and faNNom < 256;
        faNNom += 1;
        faNombre(faNNom) = jsLee(p : a : c : t);
        if faNombre(faNNom) < 32 or faNombre(faNNom) >= 55296 and faNombre(faNNom) < 57344 or faNombre(faNNom) > 1114111;
          faNombre(faNNom) = 63;
        endif;
      enddo;
    enddo;
  enddo;
end-proc;

// ------------------------------------------------------------------ lo que se ve
dcl-s apY     int(20);         // la altura de la linea que se escribe, en centesimas
dcl-s apLineas int(10);

dcl-proc apWin;                // un caracter en WinAnsi, o -1
  dcl-pi *n int(10);
    c int(20) value;
  end-pi;
  dcl-s t pointer;
  dcl-s h uns(3) dim(1) based(t);
  dcl-s i int(10);
  if c >= 32 and c < 127 or c >= 160 and c < 256;
    return %int(c);
  endif;
  t = '20AC0000201A0192201E20262020202102C620300160203901520000017D0000'
    + '000020182019201C201D20222013201402DC21220161203A01530000017E0178';
  for i = 0 to 31;
    if c > 0 and c = ((hexa(h(4 * i + 1)) * 16 + hexa(h(4 * i + 2))) * 16 + hexa(h(4 * i + 3))) * 16 + hexa(h(4 * i + 4));
      return 128 + i;
    endif;
  endfor;
  return -1;
end-proc;

dcl-proc apAncho;              // lo que ocupa en Helvetica, en milesimas
  dcl-pi *n int(10);
    c int(10) value;
  end-pi;
  dcl-s t pointer;
  dcl-s n uns(3) dim(1) based(t);
  t = '027802780355055605560889066701910333033303890584027803330278027805560556055605560556055605560556'
    + '055605560278027805840584058405561015066706670722072206670611077807220278050006670556083307220778'
    + '066707780722066706110722066709440667066706110278027802780469055603330556055605000556055602780556'
    + '055602220222050002220833055605560556055603330500027805560500072205000500050003340260033405840000'
    + '055600000222055603331000055605560333100006670333100000000611000000000222022203330333035005561000'
    + '033310000500033309440000050006670278033305560556055605560260055603330737037005560584033307370333'
    + '040005840333033303330556053702780333033303650556083408340834061106670667066706670667066710000722'
    + '066706670667066702780278027802780722072207780778077807780778058407780722072207220722066706670611'
    + '055605560556055605560556088905000556055605560556027802780278027805560556055605560556055605560584'
    + '06110556055605560556050005560500';
  t += 4 * (c - 32);
  return ((n(1) - 48) * 10 + n(2) - 48) * 100 + (n(3) - 48) * 10 + n(4) - 48;
end-proc;

// Coloca n letras de WinAnsi en lineas de hasta ancho, con la letra de ese tamano, partiendo por los blancos si se puede. Con escribe, las
// pone en la salida; sin el, solo las cuenta en apLineas
dcl-proc apParrafo;
  dcl-pi *n;
    pT    pointer value;
    n     int(10) value;
    tam   int(20) value;
    x     int(20) value;
    ancho int(20) value;
    escribe ind value;
  end-pi;
  dcl-s t uns(3) dim(1) based(pT);
  dcl-s i int(10) inz(0);
  dcl-s j int(10);
  dcl-s corte int(10);
  dcl-s l int(20);
  dcl-s o char(1) dim(8);
  dow i < n;
    dow i < n and t(%min(i : n - 1) + 1) = 32;
      i += 1;
    enddo;
    if i >= n;
      return;
    endif;
    l = 0;
    j = i;
    corte = 0;
    dow j < n;
      if t(j + 1) = 32;
        corte = j;
      endif;
      l += apAncho(t(j + 1)) * tam;
      if l > ancho * 1000 and j > i;
        leave;
      endif;
      j += 1;
    enddo;
    if j < n and corte > i;
      j = corte;
    endif;
    apLineas += 1;
    if escribe;
      inPon('1 0 0 1 ');
      inCenti(x);
      inByte(32);
      inCenti(apY);
      inPon(' Tm (');
      dow i < j;
        i += 1;
        if t(i) = 40 or t(i) = 41 or t(i) = 92;
          inByte(92);
          inByte(t(i));
        elseif t(i) < 127;
          inByte(t(i));
        else;
          inByte(92);
          compon(%addr(o) : '%03o' : t(i));
          inPon(%addr(o));
        endif;
      enddo;
      inPon(') Tj');
      inByte(10);
      apY -= %div(tam * 6 : 5);
    endif;
    i = j;
  enddo;
end-proc;

// El aspecto de la firma: un marco, quien firma y cuando. giro es el de la pagina, que aqui se deshace. *null, o por que no se puede
dcl-proc apHaz;
  dcl-pi *n pointer;
    num  int(20) value;
    giro int(10) value;
  end-pi;
  dcl-s nom uns(3) dim(256);
  dcl-s i int(10);
  dcl-s c int(10);
  dcl-s w int(20);
  dcl-s h int(20);
  dcl-s m int(20);
  dcl-s tam int(20) inz(1200);
  dcl-s ini int(20);
  dcl-s lar int(20);
  dcl-s t char(1) dim(16);
  w = faCaja(3) - faCaja(1);
  h = faCaja(4) - faCaja(2);
  m = %max(150 : %min(400 : %div(%min(w : h) : 12)));
  for i = 1 to faNNom;
    c = apWin(faNombre(i));
    faRaros = faRaros or c < 0;
    nom(i) = %si(c < 0 : 63 : c);
  endfor;
  dow *on;                               // la letra mas grande con la que cabe todo
    apLineas = 0;
    apParrafo(%addr(faTexto) : 26 : tam : m : w - 2 * m : *off);
    i = apLineas;                        // la fecha, sin partir
    apParrafo('Firmado por' : 11 : tam : m : w - 2 * m : *off);
    apParrafo(%addr(nom) : faNNom : tam : m : w - 2 * m : *off);
    if i = 1 and apLineas * %div(tam * 6 : 5) <= h - 2 * m and w > 2 * m;
      leave;
    endif;
    tam -= 25;
    if tam < 300;
      return 'la caja es demasiado pequena para el nombre y la fecha';
    endif;
  enddo;
  if not inEmpieza(num : 0);
    return 'el PDF esta mal escrito';
  endif;
  inPon('<</Type/XObject/Subtype/Form/BBox[0 0 ');
  inCenti(w);
  inByte(32);
  inCenti(h);
  inPon(']/Matrix[');
  inPon(%si(giro = 90 : '0 1 -1 0' : %si(giro = 180 : '-1 0 0 -1' : %si(giro = 270 : '0 -1 1 0' : '1 0 0 1'))));
  inPon(' 0 0]/Resources<</Font<</F<</Type/Font/Subtype/Type1/BaseFont/Helvetica/Encoding/WinAnsiEncoding>>>>>>/Length ');
  lar = nIn;
  inPon('        >>stream');
  inByte(10);
  ini = nIn;
  inPon('q 0.5 G 0.5 w 0.25 0.25 ');
  inCenti(w - 50);
  inByte(32);
  inCenti(h - 50);
  inPon(' re S Q');
  inByte(10);
  inPon('BT 0 g /F ');
  inCenti(tam);
  inPon(' Tf');
  inByte(10);
  apY = h - m - %div(tam * 9 : 10);
  apParrafo('Firmado por' : 11 : tam : m : w - 2 * m : *on);
  apParrafo(%addr(nom) : faNNom : tam : m : w - 2 * m : *on);
  apParrafo(%addr(faTexto) : 26 : tam : m : w - 2 * m : *on);
  inPon('ET');
  if not inMal;
    compon(%addr(t) : '%lld' : nIn - ini);
    copia(pIn + lar : %addr(t) : largoC(%addr(t)));
  endif;
  inByte(10);
  inPon('endstream');
  inAcaba();
  return *null;
end-proc;

// /Rect: de la caja tal como se ve a las coordenadas de la pagina. *off si se sale de ella
dcl-proc faRect;
  dcl-pi *n ind;
    pR   pointer value;        // cuatro enteros, en centesimas
    giro int(10) value;
  end-pi;
  dcl-s r int(20) dim(4) based(pR);
  dcl-s a float(8) dim(4);
  dcl-s b float(8) dim(4);
  dcl-s c int(20) dim(4);
  dcl-s i int(10);
  dcl-s x float(8);
  dcl-s w int(20);
  dcl-s h int(20);
  if numeros(pgCaja : %addr(a) : 4) <> 4;
    a(1) = 0;
    a(2) = 0;
    a(3) = 612;
    a(4) = 792;
  endif;
  if numeros(pgCorte : %addr(b) : 4) <> 4;
    for i = 1 to 4;
      b(i) = a(i);
    endfor;
  endif;
  for i = 1 to 2;
    if a(i) > a(i + 2);
      x = a(i);
      a(i) = a(i + 2);
      a(i + 2) = x;
    endif;
    if b(i) > b(i + 2);
      x = b(i);
      b(i) = b(i + 2);
      b(i + 2) = x;
    endif;
    x = entre(cMayor(a(i) : b(i)) : -10000000 : 10000000);
    c(i) = cSuelo(x * 100 + 0.5);
    x = entre(%si(a(i + 2) < b(i + 2) : a(i + 2) : b(i + 2)) : -10000000 : 10000000);
    c(i + 2) = cSuelo(x * 100 + 0.5);
  endfor;
  w = c(3) - c(1);
  h = c(4) - c(2);
  if giro = 90 or giro = 270;
    w = c(4) - c(2);
    h = c(3) - c(1);
  endif;
  if faCaja(1) < 0 or faCaja(2) < 0 or faCaja(3) > w or faCaja(4) > h;
    return *off;
  endif;
  if giro = 90;
    r(1) = c(3) - faCaja(4);
    r(2) = c(2) + faCaja(1);
    r(3) = c(3) - faCaja(2);
    r(4) = c(2) + faCaja(3);
  elseif giro = 180;
    r(1) = c(3) - faCaja(3);
    r(2) = c(4) - faCaja(4);
    r(3) = c(3) - faCaja(1);
    r(4) = c(4) - faCaja(2);
  elseif giro = 270;
    r(1) = c(1) + faCaja(2);
    r(2) = c(4) - faCaja(3);
    r(3) = c(1) + faCaja(4);
    r(4) = c(4) - faCaja(1);
  else;
    r(1) = c(1) + faCaja(1);
    r(2) = c(2) + faCaja(2);
    r(3) = c(1) + faCaja(3);
    r(4) = c(2) + faCaja(4);
  endif;
  return *on;
end-proc;

// ------------------------------------------------------------------ mirar el PDF
dcl-proc faGen;                // la generacion de un objeto, de su cabecera; -1 si esta escrita de alguna manera rara
  dcl-pi *n int(20);
    num int(20) value;
  end-pi;
  dcl-s offs int(20) dim(MAXOBJ) based(pOffs);
  dcl-s q int(20);
  if objeto(num) < 0;
    return -1;
  endif;
  q = offs(num + 1);
  if q < 0;                              // en un object stream, que se ha puesto detras del fichero, es siempre la 0
    return %si(-q - 1 >= nFich : 0 : -1);
  endif;
  q -= 1;
  if pieza(pPdf : nPdf : q) <> T_NUMERO or pieza(pPdf : nPdf : q) <> T_NUMERO or not tkEnt or tkNum > 65535;
    return -1;
  endif;
  return tkNum;
end-proc;

dcl-proc faReescribe;          // empieza otra vez un objeto que ya estaba
  dcl-pi *n ind;
    num int(20) value;
  end-pi;
  dcl-s g int(20);
  g = faGen(num);
  return g >= 0 and inEmpieza(num : g);
end-proc;

// Deja cambiar el documento quien lo certifico? Lo mas estricto que diga alguna firma (ver fiPermiso)
dcl-proc faPermiso;
  dcl-pi *n int(10);
  end-pi;
  dcl-s i int(10);
  dcl-s p int(10) inz(0);
  dcl-s x int(10);
  nFir = 0;
  fiCampos(dato(dato(pRaiz : '/AcroForm') : '/Fields') : *off : 0);
  fiApunta(dato(dato(pRaiz : '/Perms') : '/DocMDP') : -1 : 3);
  for i = 1 to nFir;
    x = fiPermiso(fiDic(i));
    if x > 0;
      p = %si(p = 0 : x : %min(p : x));
    endif;
  endfor;
  return p;
end-proc;

dcl-proc faSueltos;            // tiene el PDF campos dibujados, sin ser de ningun formulario?
  dcl-pi *n ind;
  end-pi;
  dcl-s i int(20);
  dcl-s v int(20);
  if dato(dato(faPRaiz : '/AcroForm') : '/Fields') >= 0;
    return *off;
  endif;
  for i = 0 to rvTope(1);
    v = rvValor(1 : i);
    if v >= 0;
      if aqui1(v) = 60 and rvEsNombre(1 : rvClave(1 : v : '/Subtype') : '/Widget');
        return *on;
      endif;
    endif;
  endfor;
  return *off;
end-proc;

dcl-proc faNumero;             // el del nombre del campo nuevo: FirmaN, con N mayor que las que haya
  dcl-pi *n int(20);
  end-pi;
  dcl-s q int(20);
  dcl-s v int(20);
  dcl-s p pointer;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s n int(20);
  dcl-s i int(20);
  dcl-s j int(10);
  dcl-s c int(20);
  dcl-s como int(10);
  dcl-s mayor int(20) inz(0);
  dcl-s x int(20);
  dcl-s t pointer;
  dcl-s l uns(3) dim(1) based(t);
  t = 'Firma';
  q = dato(dato(pRaiz : '/AcroForm') : '/Fields');
  if not esLista(q);
    return 1;
  endif;
  pieza(pPdf : nPdf : q);
  dow *on;
    v = q;
    if pieza(pPdf : nPdf : v) = T_CIERRAL;
      return mayor + 1;
    endif;
    v = valor(q);
    if not saltaValor(q);
      return mayor + 1;
    endif;
    p = leeCadena(dato(v : '/T') : n);
    if p = *null;
      iter;
    endif;
    i = 0;
    como = JC_LATIN;
    if n >= 2;
      if b(1) = 254 and b(2) = 255;
        como = JC_UTF16;
        i = 2;
      elseif n >= 3 and b(1) = 239 and b(2) = 187;                     // PDF 2.0
        if b(3) = 191;
          como = JC_UTF8;
          i = 3;
        endif;
      endif;
    endif;
    j = 0;
    x = 0;
    dow i < n and j < 15;
      j += 1;
      c = jsLee(p : i : n : como);
      if j <= 5;
        if c <> l(j);
          j = 99;
        endif;
      elseif c >= 48 and c <= 57;
        x = x * 10 + c - 48;
      else;
        j = 99;
      endif;
    enddo;
    if j > 5 and j < 15;
      mayor = %max(mayor : x);
    endif;
    libera(p);
  enddo;
  return mayor + 1;
end-proc;

// ------------------------------------------------------------------ montarlo
dcl-proc faForma;              // el formulario de pos (-1, uno nuevo) con el campo nuevo. suelta, la lista de campos que va aparte, o -1
  dcl-pi *n ind;
    pos    int(20) value;
    campo  int(20) value;
    suelta int(20);
  end-pi;
  dcl-s f  int(20);
  dcl-s fP int(20);
  dcl-s mal ind inz(*off);
  suelta = -1;
  if pos < 0;
    inPon('<</Fields');
    inLista(-1 : campo);
    // con una letra de fabrica: sin ella, y habiendo formulario, PDFium deja de pintar las notas que no traen aspecto
    inPon('/SigFlags 3/DA(/Helv 0 Tf 0 g)/DR<</Font<</Helv<</Type/Font/Subtype/Type1/BaseFont/Helvetica/Encoding/WinAnsiEncoding>>>>>>>>');
    return *on;
  endif;
  f = inUna(pos : '/Fields' : mal);
  fP = -1;
  if f >= 0;
    fP = rvDe(1 : f);
    if fP >= 0 and esNulo(fP);
      fP = -1;
    endif;
  endif;
  if mal or fP >= 0 and not inEsLista(fP);
    return *off;
  endif;
  if fP >= 0;
    suelta = rvRef(1 : f);
  endif;
  if not inDic(pos : %si(suelta >= 0 : '/SigFlags ' : '/Fields /SigFlags '));
    return *off;
  endif;
  inPon('/SigFlags ');
  inEntero(%bitor(entero(rvDe(1 : inUna(pos : '/SigFlags' : mal)) : 0) : 3));
  if suelta < 0;
    inPon('/Fields');
    inLista(fP : campo);
  endif;
  inPon('>>');
  return not mal;
end-proc;

dcl-s faBr  int(20);           // en lo anadido, donde van los numeros de /ByteRange y donde empieza /Contents
dcl-s faCon int(20);
dcl-c FA_BR 64;

dcl-proc faMonta;              // todos los objetos. *null, o por que no
  dcl-pi *n pointer;
    pag   int(20) value;       // donde esta la pagina
    hueco int(20) value;       // bytes para la firma
  end-pi;
  dcl-s nS int(20);
  dcl-s nF int(20);
  dcl-s nA int(20);
  dcl-s nN int(20);
  dcl-s i  int(20);
  dcl-s f  int(20);
  dcl-s p  int(20);
  dcl-s n  int(20);
  dcl-s suelta int(20) inz(-1);
  dcl-s w  uns(3) dim(1040);
  dcl-s l  int(20) inz(0);
  dcl-s mal ind inz(*off);
  dcl-s que pointer;
  nS = inSig;
  nF = nS + 1;
  nA = nS + 2;
  inSig += %si(faVisible : 3 : 2);
  inEmpieza(nS : 0);
  inPon('<</Type/Sig/Filter/Adobe.PPKLite/SubFilter/ETSI.CAdES.detached/ByteRange[');
  faBr = nIn;
  for i = 1 to FA_BR;
    inByte(32);
  endfor;
  inPon(']/Contents');
  faCon = nIn;
  inByte(60);
  for i = 1 to %div(hueco : 32);         // hueco es multiplo de 32
    inPon('0000000000000000000000000000000000000000000000000000000000000000');
  endfor;
  inPon('>/M(');
  inPon(%addr(faFecha));
  inByte(41);
  for i = 1 to faNNom;
    l += u8Pon(%addr(w) + l : faNombre(i));
  endfor;
  if l > 0;
    inPon('/Name');
    inTexto(%addr(w) : l);
  endif;
  if faMotivo <> *null;
    inPon('/Reason');
    mal = not inTexto(faMotivo : faNMot);
  endif;
  if faLugar <> *null;
    inPon('/Location');
    mal = not inTexto(faLugar : faNLug) or mal;
  endif;
  if mal;
    return 'el motivo o el lugar no estan en UTF-8';
  endif;
  inPon('>>');
  inAcaba();

  // el campo, que es a la vez lo que se ve en la pagina: imprimible y bloqueado
  inEmpieza(nF : 0);
  inPon('<</Type/Annot/Subtype/Widget/FT/Sig/T(Firma');
  inEntero(faNueva);
  inPon(')/F 132/P ');
  inRef(faNPag : faGPag);
  inPon('/V ');
  inRef(nS : 0);
  inPon('/Rect[');
  for i = 1 to 4;
    if i > 1;
      inByte(32);
    endif;
    if faVisible;
      inCenti(faDonde(i));
    else;
      inByte(48);
    endif;
  endfor;
  inByte(93);
  if faVisible;
    inPon('/AP<</N ');
    inRef(nA : 0);
    inPon('>>');
  endif;
  inPon('>>');
  inAcaba();
  if faVisible;
    que = apHaz(nA : faGiro);
    if que <> *null;
      return que;
    endif;
  endif;

  // el formulario
  f = inUna(faPRaiz : '/AcroForm' : mal);
  p = -1;
  if f >= 0;
    p = rvDe(1 : f);
    if p >= 0 and esNulo(p);
      p = -1;
    endif;
  endif;
  n = %si(p >= 0 : rvRef(1 : f) : -1);
  if mal;
    return 'el catalogo del PDF esta mal escrito';
  endif;
  if n >= 0;
    if not faReescribe(n) or not faForma(p : nF : suelta);
      return 'el formulario del PDF esta mal escrito';
    endif;
    inAcaba();
  else;
    if p < 0;
      nN = inSig;
      inSig += 1;
      inEmpieza(nN : 0);
      faForma(-1 : nF : suelta);
      inAcaba();
    endif;
    if not faReescribe(faRaiz) or not inDic(faPRaiz : '/AcroForm ');
      return 'el catalogo del PDF esta mal escrito';
    endif;
    inPon('/AcroForm ');
    if p < 0;
      inRef(nN : 0);
    elseif not faForma(p : nF : suelta);
      return 'el formulario del PDF esta mal escrito';
    endif;
    inPon('>>');
    inAcaba();
  endif;
  if suelta >= 0;
    if not faReescribe(suelta);
      return 'el formulario del PDF esta mal escrito';
    endif;
    inLista(rvValor(1 : suelta) : nF);
    inAcaba();
  endif;

  // y las anotaciones de la pagina
  f = inUna(pag : '/Annots' : mal);
  p = -1;
  if f >= 0;
    p = rvDe(1 : f);
    if p >= 0 and esNulo(p);
      p = -1;
    endif;
  endif;
  if mal or p >= 0 and not inEsLista(p);
    return 'la pagina esta mal escrita';
  endif;
  n = %si(p >= 0 : rvRef(1 : f) : -1);
  if n >= 0 and rvDeEse = 1;             // una lista aparte, y solo de esta pagina
    if not faReescribe(n);
      return 'la pagina esta mal escrita';
    endif;
    inLista(p : nF);
  else;
    if not faReescribe(faNPag) or not inDic(pag : '/Annots ');
      return 'la pagina esta mal escrita';
    endif;
    inPon('/Annots');
    inLista(p : nF);
    inPon('>>');
  endif;
  inAcaba();
  return *null;
end-proc;

// ------------------------------------------------------------------ la orden
dcl-s faP12  pointer;          // el fichero del certificado, tal cual
dcl-s faNP12 int(20);

dcl-proc faHaz;                // todo menos escribir la salida: queda en pIn. *null, o por que no
  dcl-pi *n pointer;
    entrada pointer value;
    p12     pointer value;
  end-pi;
  dcl-s n     int(10);
  dcl-s i     int(20);
  dcl-s pag   int(20);
  dcl-s mal   ind inz(*off);
  dcl-s que   pointer;
  dcl-s hueco int(20);
  dcl-s cual  int(10);
  dcl-s cadena int(10);
  dcl-s e     uns(20) dim(32);
  dcl-s e2    uns(20) dim(32);
  dcl-s h     uns(3) dim(64);
  dcl-s t     char(1) dim(80);
  dcl-s cuadra ind;
  dcl-s x     int(10);
  faP12 = leeEntero(p12 : X5_FICH : faNP12);
  if faP12 = *null;
    return 'no se puede leer el fichero del certificado';
  endif;
  if not faHora();
    return 'el sistema no da la hora';
  endif;
  // el PDF
  n = abrePdf(entrada);
  if pPdf = *null or nFich < 1;
    return 'no se puede leer el PDF';
  endif;
  rvP(1) = pPdf;
  rvN(1) = nPdf;
  inCola = rvCola(1 : nFich);
  if ciStm <> CI_NADA or ciStr <> CI_NADA or reCola >= 0;
    return 'el PDF esta cifrado: no se firma';
  endif;
  if inCola >= 0;
    if inUna(inCola : '/Encrypt' : mal) >= 0;
      return 'el PDF esta cifrado: no se firma';
    endif;
  endif;
  if inCola < 0 or rehecho or not tbLista;
    return 'la tabla de objetos del PDF esta rota: habria que rehacerlo, y no solo anadirle la firma';
  endif;
  if n < 1;
    return 'no se encuentran las paginas del PDF';
  endif;
  if faPag > n or not buscaPagina(faPag);
    return 'el PDF no tiene esa pagina';
  endif;
  pag = pgPos;
  faGiro = %rem(%rem(entero(pgGiro : 0) : 360) + 360 : 360);
  if %rem(faGiro : 90) <> 0;
    faGiro = 0;
  endif;
  if faVisible and not faRect(%addr(faDonde) : faGiro);
    return 'la caja se sale de la pagina';
  endif;
  if rehecho or pError <> *null;
    return 'la tabla de objetos del PDF esta rota: habria que rehacerlo, y no solo anadirle la firma';
  endif;
  rvP(1) = pPdf;
  rvN(1) = nPdf;
  que = inPrepara(rvRef(1 : rvClave(1 : pag : '/Annots')));
  if que <> *null;
    return que;
  endif;
  if not buscaPagina(faPag) or rehecho;  // otra vez: de un object stream abierto a medias, ahora hay otra copia
    return 'la tabla de objetos del PDF esta rota: habria que rehacerlo, y no solo anadirle la firma';
  endif;
  pag = pgPos;
  if rvMienten > 0;
    fiAvisa('la tabla del PDF no dice bien donde esta algun objeto: hay lectores que la rehacen al abrirlo, y pueden dar la firma por mala');
  endif;
  faRaiz = rvRef(1 : inUna(inCola : '/Root' : mal));
  faPRaiz = rvValor(1 : faRaiz);
  faNPag = -1;
  for i = 0 to rvTope(1);
    if rvValor(1 : i) >= 0 and faNPag < 0;
      if objeto(i) = pag;
        faNPag = i;
      endif;
    endif;
  endfor;
  if mal or faPRaiz < 0 or faNPag < 0;
    return 'el catalogo o la pagina no estan donde deben';
  endif;
  faGPag = faGen(faNPag);
  n = faPermiso();
  if n = 1;
    return 'quien certifico el PDF no deja que se cambie nada, ni firmarlo: su firma dejaria de valer';
  elseif n > 1;
    fiAvisa('el PDF esta certificado, y deja firmar; pero hay lectores que no admiten un campo de firma nuevo');
  endif;
  if inUna(faPRaiz : '/Perms' : mal) >= 0;
    if dato(dato(faPRaiz : '/Perms') : '/UR3') >= 0 or dato(dato(faPRaiz : '/Perms') : '/UR') >= 0;
      fiAvisa('el PDF llevaba derechos de uso de Adobe Reader, que al cambiarlo dejan de valer');
    endif;
  endif;
  if dato(dato(faPRaiz : '/AcroForm') : '/XFA') >= 0;
    fiAvisa('el PDF lleva un formulario XFA: los lectores que lo usan pueden no ensenar la firma');
  endif;
  if faSueltos();
    fiAvisa('el PDF tiene campos que no son de ningun formulario; al firmarlo pasa a tener uno, y hay lectores que entonces los dibujan');
  endif;
  faNueva = faNumero();

  // la clave
  if not clPide();
    return 'la contrasena es demasiado larga o esta mal escrita';
  endif;
  que = p12Abre(faP12 : faNP12);
  if que = *null;
    que = p12Elige();
  endif;
  if que <> *null;
    return que;
  endif;
  olvida(%addr(clTexto) : 1032);
  olvida(%addr(p2Bmp) : 2064);
  paCadena(p2Quien);
  if not paHasta;
    fiAvisa('en el .p12 no viene la cadena de certificados entera, hasta su raiz');
  endif;
  faQuien(p2Quien);

  // el fichero, con el hueco de la firma
  hueco = %div(paTope(p2Quien) + 31 : 32) * 32;
  que = faMonta(pag : hueco);
  if que <> *null;
    return que;
  endif;
  if faRaros;
    fiAvisa('en la firma visible, alguna letra del nombre sale como ?: la fuente no la tiene');
  endif;
  cual = paResumen();
  rsEmpieza(%addr(e) : cual);
  rsMas(%addr(e) : pPdf : nFich);
  copia(%addr(e2) : %addr(e) : RS_BYTES);
  rsMas(%addr(e2) : %addr(faFecha) : 23);
  rsMas(%addr(e2) : pIn : nIn);
  rsAcaba(%addr(e2) : %addr(h));
  if not inTermina(%addr(h));
    return %si(inMal : 'no hay memoria' : 'el trailer del PDF esta mal escrito');
  endif;
  faSale = nFich + nIn;
  compon(%addr(t) : '0 %lld %lld %lld' : nFich + faCon : nFich + faCon + 2 + 2 * hueco : nIn - faCon - 2 - 2 * hueco);
  copia(pIn + faBr : %addr(t) : largoC(%addr(t)));
  rsMas(%addr(e) : pIn : faCon);
  rsMas(%addr(e) : pIn + faCon + 2 + 2 * hueco : nIn - faCon - 2 - 2 * hueco);
  rsAcaba(%addr(e) : %addr(h));

  // la firma, y se comprueba como la de cualquiera antes de darla
  pDw = reserva(hueco);
  nDw = hueco;
  if pDw = *null;
    return 'no hay memoria';
  endif;
  mal = not paFirma(%addr(h) : p2Quien);
  pvOlvida();
  if mal;
    return 'la cuenta de la firma no sale: la clave o el certificado estan mal';
  endif;
  cadena = paN;
  x = p2Quien;
  mal = not cmLee(pDw + iDw : nDw - iDw);
  if not mal;
    mal = cmMira(%addr(h) : cuadra) <> FI_BUENA or not cuadra or cmEss <> 1 or cmCerts <> cadena or cmHash <> cual;
    mal = mal or not drIgual(x5P(x) : x5Ini(x) : x5Fin(x) : x5P(cmQuien) : x5Ini(cmQuien) : x5Fin(cmQuien));
  endif;
  if mal;
    return 'la firma no pasa su propia comprobacion';
  endif;
  n = %int(nIn);
  nIn = faCon + 1;                       // en su sitio
  inHexa(pDw + iDw : nDw - iDw);
  nIn = n;
  return *null;
end-proc;

dcl-proc faGraba;              // el fichero nuevo: lo que habia y lo anadido. *off si no se puede, y no deja nada
  dcl-pi *n ind;
    ruta pointer value;
  end-pi;
  dcl-s f pointer;
  dcl-s i int(20) inz(0);
  dcl-s n int(20);
  dcl-s bien ind inz(*on);
  f = abreFich(ruta : 'wbx');            // x: si ya esta, falla
  if f = *null;
    return *off;
  endif;
  dow bien and i < nFich;
    n = %min(nFich - i : 16777216);
    bien = grabaFich(pPdf + i : 1 : n : f) = n;
    i += n;
  enddo;
  if bien;
    bien = grabaFich(pIn : 1 : nIn : f) = nIn;
  endif;
  bien = cierraFich(f) = 0 and bien;
  if not bien;
    faBorra(ruta);
  endif;
  return bien;
end-proc;

dcl-proc firma;                // devuelve el codigo de salida: 0, o 2 si no se ha firmado
  dcl-pi *n int(10);
    entrada pointer value;
    salida  pointer value;
    p12     pointer value;
  end-pi;
  dcl-s f   pointer;
  dcl-s que pointer;
  dcl-s k   int(10);
  dcl-s n   int(20);
  dcl-s p   pointer;
  dcl-s reloj2 int(20) dim(2);
  f = abreFich(salida : 'rb');
  if f <> *null;
    cierraFich(f);
    return fiError('el fichero de salida ya existe: no se escribe encima de nada');
  endif;
  reloj(0 : %addr(reloj2));
  caAhora = reloj2(1);
  que = faHaz(entrada : p12);
  pvOlvida();
  if que <> *null;
    p12Suelta();
    olvida(faP12 : faNP12);
    pvLimpia();
    return fiError(que);
  endif;
  jsPon('{"firmado":');
  p = usTexto(salida : n);
  jsCadenaU(p : %max(n : 0));
  jsPon(',"campo":"Firma');
  jsNum(faNueva);
  jsPon('","visible":');
  jsSi(faVisible);
  jsPon(',"formato":"ETSI.CAdES.detached","algoritmo":');
  jsFrase(%si(cmAlT = AL_RSA : 'RSA PKCS#1 v1.5 con SHA-256' : %si(cmHash = 256 : 'ECDSA P-256 con SHA-256' : 'ECDSA P-384 con SHA-384')));
  k = cmQuien;
  jsPon(',"firmante":{"sujeto":');
  x5Nombre(x5P(k) : x5SuI(k) : x5SuF(k));
  jsPon(',"emisor":');
  x5Nombre(x5P(k) : x5EmI(k) : x5EmF(k));
  jsPon(',"serie":"');
  jsHexa(x5P(k) : x5SeI(k) : %min(x5SeF(k) : x5SeI(k) + 64));
  jsPon('","desde":');
  jsFecha(x5Desde(k));
  jsPon(',"hasta":');
  jsFecha(x5Hasta(k));
  jsPon('},"certificados":');
  jsNum(cmCerts);
  jsPon(',"hora":{"puesta":');
  jsFecha(caAhora);
  jsPon(',"de":"el reloj de este equipo","probada":false},"firmas_de_antes":');
  jsNum(nFir);
  jsPon(',"bytes":');
  jsNum(faSale);
  jsPon(',"avisos":[');
  for k = 1 to fiNAv;
    if k > 1;
      jsByte(44);
    endif;
    jsFrase(fiAvisos(k));
  endfor;
  jsPon(']}');
  p12Suelta();
  olvida(faP12 : faNP12);
  pvLimpia();
  faQuieto = *on;
  if not faGraba(salida);
    return fiError('no se puede escribir el fichero de salida');
  endif;
  jsSale();
  return 0;
end-proc;

dcl-proc jsCadenaU;            // un texto en UTF-8, entre comillas
  dcl-pi *n;
    p pointer value;
    n int(20) value;
  end-pi;
  jsByte(34);
  jsTexto(p : 0 : n : JC_UTF8 : *off);
  jsByte(34);
end-proc;

dcl-proc faLeeCaja;            // X0,Y0,X1,Y1, en puntos, con decimales si se quiere. *off si no son cuatro numeros o no hacen una caja
  dcl-pi *n ind;
    p pointer value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s i int(10) inz(1);
  dcl-s k int(10);
  dcl-s v int(20);
  dcl-s d int(10);
  dcl-s n int(10);
  for k = 1 to 4;
    v = 0;
    d = -1;
    n = 0;
    dow b(i) >= 48 and b(i) <= 57 or b(i) = 46 and d < 0;
      if b(i) = 46;
        d = 0;
      elseif d < 2;                      // de la tercera cifra decimal, ni caso
        v = v * 10 + b(i) - 48;
        n += 1;
        d += %si(d >= 0 : 1 : 0);
      endif;
      if v > 1000000000;
        return *off;
      endif;
      i += 1;
    enddo;
    if n = 0 or b(i) <> %si(k < 4 : 44 : 0);
      return *off;
    endif;
    dow d < 2;
      v *= 10;
      d = %max(d : 0) + 1;
    enddo;
    faCaja(k) = v;
    i += 1;
  endfor;
  return faCaja(1) < faCaja(3) and faCaja(2) < faCaja(4);
end-proc;
