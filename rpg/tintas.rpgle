**FREE
// Fiuu-Boom: de CMYK a pantalla, y los ultimos colores puestos.

// Tinta a pantalla: interpola entre 625 mezclas (de cuarto en cuarto de cada tinta) de una
// imprenta corriente. Los colores de la rejilla se han medido en lo que dibuja PDFium.
// En cada una de las 256 celdas de la rejilla el color es un polinomio de c, m, y, k (de grado uno en
// cada tinta): 16 coeficientes por canal, en el orden de los bits c m y k. Asi se evalua plegando a la
// mitad cuatro veces, con los cuatro canales (el cuarto sobra) a la par.
dcl-s tinta  float(4) dim(16384);       // celda (256) x coeficiente (16) x canal (4)
dcl-s tintaCMY float(4) dim(2048);      // sin negro: 64 celdas, 8 coeficientes
dcl-s tintaHay ind;

dcl-proc tintaPrepara;
  dcl-s pTab pointer;
  dcl-s tab  uns(3) dim(3750) based(pTab);
  dcl-s p    float(8) dim(16);
  dcl-s ce   int(10);
  dcl-s e    int(10);
  dcl-s k    int(10);
  dcl-s n    int(10);
  dcl-s b    int(10);
  dcl-s c    int(10);
  if tintaHay;
    return;
  endif;
  pTab = 'FFFFFFC7C8CA939598636366231F20FFFBCCC9C6A396937A636250211D11FFF79ACBC37A96915B6460391E1B01FFF461CBC0'
       + '4E968F38645F1D1B1B00FFF101CBBE01968D00635D00191A00F9CCDFC3A0B2927786624D58230C15FCC9B4C59F9092756B62'
       + '4C45210C03FDC689C69C6E927450614B2F1F0B00FEC459C79A46927230614A151C0A00FEC210C699089271006249001B0A00'
       + 'F499C2C0799B8F597361364B230007F6989DC1787E8F585C61363A220001F6977AC276609056455F3527200000F79551C275'
       + '3E90562A60340D1D0000F7931DC274149055006034001B0000F166A7BD4F858D3662601A3F1F0001F16687BE4F6C8D374E60'
       + '1A2E1D0000F1666ABD4E528D373A5E1B1D1C0000F26648BE4F388D37225E1C061B0000F36421BE4E168D37005E1D001B0000'
       + 'ED028CBA01708D00525F0031150000ED0372BB015A8B00405F0023150000EE1059BA07458B012F5D0014150000ED1A40BA0C'
       + '308A011B5D0000150000EE1D23BB10188B02025D0000170000B9E5FA92B6C76C8895465A640B1A22C0E2CA97B3A26E857947'
       + '5950081914C4DF9B9AB07C71835B48573A051801C7DC689CAF5471813B485521011800CADB2A9DAD20728010495500011700'
       + 'BBB7DA9593B06F6D84494659100517C0B6B3999190716C6B4946450E0607C3B48B998F6E716A514944310A0700C5B2609B8D'
       + '4B72693549441A030700C7B12D9C8C20726810494300010800BD8CBF96709A7052734A314B0D000BC08B9D986F7D71515C4A'
       + '303A0A0001C28A7B996E617150464A3028070000C38A57996D43714F2E493012050000C5892F9A6C20724F0E493000030000'
       + 'BD60A6964A847133634A163F020001C06089984A6C71344F4A1730010000C1606B984B5471343C4A1820010000C1604E984B'
       + '3B71342749190B010000C2602E9A4A1F71340B491A00010000BC1B8D9603707100524B0033010000BF1F75980C5C7100434B'
       + '0025010000BF235D9715487001314A0017010000BF264597183370021F490003010000C0262D981A1E6F0809490000010000'
       + '6CCFF656A5C43C7B932052640015227ACCC85FA3A1447A7824514F00151580CA9C66A17D47785C274F3B00150486C86F699E'
       + '574A7640294E250014008CC63E6D9E2F4C75202A4E060013007CA7D86386AE4964832B405800011984A6B16A858F4C636B2D'
       + '3F4500010A8AA48C6C836F4F62522E3E320001008DA3656F824F4F60382F3E1E00010090A23C71812E4F5F1B2F3D01000100'
       + '8781BD6B67984F4A72312B4B00000D8C819C6F677D514A5D322C3B0000018E807C716662524A47322C2A000000917F5B7365'
       + '47524930322C16000000937F3A73642A534917322C000000008E5BA6714784532F63351240010001915B8973476D55305135'
       + '1331010000935B6E73475654313E351622010000945C5274473E54312A341710000000945B36764727553113341700000000'
       + '90268F75127257005436003500000094287775175E570044360027000000942B60751C4B570634360019000000942D4A761F'
       + '37550A22350007000000962E33772023550D0E34000000000001BDF20197C2007193004A6300102302BAC601959E016F7700'
       + '4A50000E1702B89D02937D016E5D00493C000D062BB5721F915B016D43004827000B003AB54A269039086C2800480F000B00'
       + '1D99D6187BAB015B82003A5700011A3799B12A7A8E165B6A01394600010A43978D3179701D5A530139340001004A96693778'
       + '5322593B0139200001005095453C773524582302380A0001004978BD3960972645720B274B00000F51789C405F7D2A455D10'
       + '273B00000156777E425F642D454812282B00000059775F465E492E44331328190000005D7641485D302F441D142802000000'
       + '5A57A5484384322C63190E400000025F578A4B436D352D511A11320000006158704C4458352E3F1A13230000006457554D44'
       + '41352E2C1B151300000065573C4F442C352F191A1600000000652D91501A743B00561F0037000001682E79521E603A064620'
       + '002900000068306352204D3A0B3620001B00000069324C5322393A0F2520000B0000006A33365323263A10131E0000000000'
       + '00AEEF008BC000699100446200042400ABC5008A9E00677600444F00051700A99D00887E00665E00443C00040600A7760087'
       + '5E00654500432900040000A54F00854000652E004415000400008FD50073AB00548000345600001A008DB000728D00546900'
       + '354500000A008C8C007070005353003434000000008B6A006F5500533E003423000000008B4C006F3A00522800340F000000'
       + '0072BC00599600407100224B00000F00719C00597D00405C00233C00000101707F00596400404A00232C000000016F600158'
       + '4C00403500241B000000016F45015834003F220024070000000154A6014086002964000C4000000401548A02406E002B5100'
       + '0F33000000115471074159002C410011240000001A5457114143012C2E00131500000020543F15412F012C1C001201000000'
       + '2E309224207611065800003700000130327B252161150B4700002A00000034346426234F130F3800001C00000034354E2725'
       + '3C16112700000C000000363539292529161317010000000000';
  for ce = 0 to 255;
    for c = 0 to 2;
      for e = 0 to 15;                  // el color en las 16 esquinas de la celda
        n = 0;
        for k = 3 downto 0;
          n = n * 5 + %bitand(%shr(ce : 2 * k) : 3) + %bitand(%shr(e : k) : 1);
        endfor;
        n = (n * 3 + c) * 2;
        p(e + 1) = (hexa(tab(n + 1)) * 16 + hexa(tab(n + 2))) / 255.0;
      endfor;
      for k = 0 to 3;                   // y sus diferencias en cada tinta
        b = %shl(1 : k);
        for e = 0 to 15;
          if %bitand(e : b) <> 0;
            p(e + 1) = p(e + 1) - p(e - b + 1);
          endif;
        endfor;
      endfor;
      for e = 0 to 15;
        tinta(ce * 64 + e * 4 + c + 1) = p(e + 1);
      endfor;
    endfor;
  endfor;
  // En muchas fotos CMYK la cuarta tinta esta a cero. La cara K=0 de
  // la tabla cabe en 8 KiB y solo necesita la mitad de los coeficientes.
  for ce = 0 to 63;
    for e = 0 to 7;
      copia(%addr(tintaCMY) + ce * 128 + e * 16 : %addr(tinta) + ce * 1024 + e * 32 : 16);
    endfor;
  endfor;
  tintaHay = *on;
end-proc;

// Color (r g b y uno de relleno, en float(4)) en una celda, con lo que hay de cada tinta en ella (0 a 1)
dcl-proc tintaColor;
  dcl-pi *n;
    celda int(10) value;
    wc    float(4) value;
    wm    float(4) value;
    wy    float(4) value;
    wk    float(4) value;
    pR    pointer value;
  end-pi;
  dcl-s pP pointer;
  dcl-s p  float(4) dim(64) based(pP);
  dcl-s a  float(4) dim(32);
  dcl-s r  float(4) dim(4) based(pR);
  dcl-s i  int(10);
  pP = %addr(tinta) + celda * 256;
  for i = 1 to 32;
    a(i) = p(i) + wc * p(i + 32);
  endfor;
  for i = 1 to 16;
    a(i) = a(i) + wm * a(i + 16);
  endfor;
  for i = 1 to 8;
    a(i) = a(i) + wy * a(i + 8);
  endfor;
  for i = 1 to 4;
    r(i) = a(i) + wk * a(i + 4);
  endfor;
end-proc;

dcl-proc tintaSinNegro inline;
  dcl-pi *n;
    celda int(10) value;
    wc    float(4) value;
    wm    float(4) value;
    wy    float(4) value;
    pR    pointer value;
  end-pi;
  dcl-s pP pointer;
  dcl-s p  float(4) dim(32) based(pP);
  dcl-s a  float(4) dim(16);
  dcl-s r  float(4) dim(4) based(pR);
  dcl-s i  int(10);
  pP = %addr(tintaCMY) + celda * 128;
  for i = 1 to 16;
    a(i) = p(i) + wc * p(i + 16);
  endfor;
  for i = 1 to 8;
    a(i) = a(i) + wm * a(i + 8);
  endfor;
  for i = 1 to 4;
    r(i) = a(i) + wy * a(i + 4);
  endfor;
end-proc;

dcl-proc cmykUno;
  dcl-pi *n;
    pIn  pointer value;      // c, m, y, k separados TANDA numeros
    pRgb pointer value;
  end-pi;
  dcl-s ent  float(8) dim(1) based(pIn);
  dcl-s sal  float(8) dim(1) based(pRgb);
  dcl-s w    float(4) dim(4);
  dcl-s r    float(4) dim(4);
  dcl-s u    float(8);
  dcl-s k    int(10);
  dcl-s i    int(10);
  dcl-s ce   int(10) inz(0);
  if not tintaHay;
    tintaPrepara();
  endif;
  for k = 1 to 4;
    u = entre(ent((k - 1) * TANDA + 1) : 0 : 1) * 4;
    i = %min(%int(u) : 3);
    w(k) = u - i;
    ce = ce * 4 + i;
  endfor;
  tintaColor(ce : w(1) : w(2) : w(3) : w(4) : %addr(r));
  for k = 1 to 3;
    sal((k - 1) * TANDA + 1) = %min(%max(r(k) : 0) : 1);
  endfor;
end-proc;

// Una fila de n pixeles CMYK de 8 bits a RGB. pCel y pPes: celda y peso de cada valor de cada tinta.
dcl-proc cmykFila;
  dcl-pi *n;
    pF   pointer value;
    pCel pointer value;
    pPes pointer value;
    pR   pointer value;
    n    int(20) value;
  end-pi;
  dcl-s f   uns(3) dim(1) based(pF);
  dcl-s f4  uns(10) dim(1) based(pF);
  dcl-s cel int(10) dim(1024) based(pCel);
  dcl-s pes float(4) dim(1024) based(pPes);
  dcl-s r   uns(3) dim(1) based(pR);
  dcl-s c   float(4) dim(256);          // el color de cada uno de 64 pixeles, y luego en bytes
  dcl-s o   uns(3) dim(256);
  dcl-s x0  int(20);
  dcl-s x   int(20);
  dcl-s m   int(10);
  dcl-s i   int(10);
  dcl-s c1  int(10);
  dcl-s m1  int(10);
  dcl-s y1  int(10);
  dcl-s k1  int(10);
  dcl-s v   float(4);
  dcl-s e   int(10);
  tintaPrepara();
  for x0 = 0 to n - 1 by 64;
    m = %int(%min(64 : n - x0));
    for i = 0 to m - 1;
      x = x0 + i;
      if i > 0 and f4(x + 1) = f4(%max(x : 1));    // igual que el de al lado
        copia(%addr(c) + i * 16 : %addr(c) + i * 16 - 16 : 16);
        iter;
      endif;
      c1 = f(4 * x + 1) + 1;
      m1 = f(4 * x + 2) + 257;
      y1 = f(4 * x + 3) + 513;
      k1 = f(4 * x + 4) + 769;
      if pes(k1) = 0 and cel(k1) = 0;
        tintaSinNegro((cel(c1) * 4 + cel(m1)) * 4 + cel(y1) : pes(c1) : pes(m1) : pes(y1) : %addr(c) + i * 16);
      else;
        tintaColor(((cel(c1) * 4 + cel(m1)) * 4 + cel(y1)) * 4 + cel(k1) : pes(c1) : pes(m1) : pes(y1) : pes(k1) : %addr(c) + i * 16);
      endif;
    endfor;
    for i = 1 to 256;                   // al entero mas cercano, y la mitad hacia arriba, de varios en varios
      v = c(i) * 255;
      v = %min(%max(v : 0) : 255);
      e = %int(v);
      v = v - e;
      o(i) = e + %si(v >= 0.5 : 1 : 0);
    endfor;
    for i = 0 to m - 1;
      r(3 * (x0 + i) + 1) = o(4 * i + 1);
      r(3 * (x0 + i) + 2) = o(4 * i + 2);
      r(3 * (x0 + i) + 3) = o(4 * i + 3);
    endfor;
  endfor;
end-proc;

// ------------------------------------------------------------------ los ultimos colores
// Poner un color cuesta una funcion y una conversion; los documentos repiten unos pocos.
dcl-c MAXCOL 256;
dcl-c MAXCV  8;              // con mas componentes no se guardan

dcl-s cvEsp  int(20) dim(MAXCOL);       // espacio
dcl-s cvN    int(10) dim(MAXCOL);       // componentes; 0 = libre
dcl-s cvVal  float(8) dim(2048);        // MAXCV por color
dcl-s cvRgb  float(8) dim(768);
dcl-s pColor pointer;                   // sitio para convertir uno

dcl-proc colorSitio;
  dcl-pi *n int(10);
    e  int(20) value;
    pC pointer value;
    n  int(10) value;
  end-pi;
  dcl-s h int(20);
  h = resumen(pC : n * 8);
  h = %bitxor(h : e * 2654435761);
  return %int(%bitand(%bitxor(%shr(h : 13) : %shr(h : 40)) : MAXCOL - 1));
end-proc;

dcl-proc colorVisto;         // si esta guardado, lo copia a pRgb
  dcl-pi *n ind;
    e    int(20) value;
    pC   pointer value;
    n    int(10) value;
    pRgb pointer value;
  end-pi;
  dcl-s c uns(20) dim(1) based(pC);
  dcl-s p pointer;
  dcl-s v uns(20) dim(MAXCV) based(p);
  dcl-s s int(10);
  dcl-s i int(10);
  if n > MAXCV;
    return *off;
  endif;
  s = colorSitio(e : pC : n);
  if cvN(s + 1) <> n or cvEsp(s + 1) <> e;
    return *off;
  endif;
  p = %addr(cvVal) + s * MAXCV * 8;
  for i = 1 to n;
    if v(i) <> c(i);
      return *off;
    endif;
  endfor;
  copia(pRgb : %addr(cvRgb) + s * 24 : 24);
  return *on;
end-proc;

dcl-proc colorApunta;
  dcl-pi *n;
    e    int(20) value;
    pC   pointer value;
    n    int(10) value;
    pRgb pointer value;
  end-pi;
  dcl-s s int(10);
  if n > MAXCV or pError <> *null;
    return;
  endif;
  s = colorSitio(e : pC : n);
  cvEsp(s + 1) = e;
  cvN(s + 1) = n;
  copia(%addr(cvVal) + s * MAXCV * 8 : pC : n * 8);
  copia(%addr(cvRgb) + s * 24 : pRgb : 24);
end-proc;
