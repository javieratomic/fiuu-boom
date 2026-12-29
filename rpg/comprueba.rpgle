**FREE
// fiuufirma comprueba: busca las firmas de un PDF, las mira una a una y escribe de cada una lo que se sabe, y lo que no.

dcl-c MAXFIR   64;             // firmas de un PDF
dcl-c FI_NODOS 100000;         // campos que se recorren
dcl-s nFir     int(10);
dcl-s fiDic    int(20) dim(MAXFIR);      // diccionario de la firma
dcl-s fiCampo  int(20) dim(MAXFIR);      // su campo, o -1
dcl-s fiClase  int(10) dim(MAXFIR);      // 1 de un campo, 2 derechos de uso, 3 no la nombra nadie
dcl-s fiOrden  int(20) dim(MAXFIR);      // hasta donde cubre
dcl-s fiAcaba  int(20) dim(MAXFIR);      // donde acaba su diccionario
dcl-s fiFirme  int(10) dim(MAXFIR);      // si esta integra (RE_...), sin contar lo de detras: se miran de la ultima a la primera
dcl-s fiCambios int(10) dim(MAXFIR);     // y que hay detras de ella (RV_...)
dcl-s fiSello  ind dim(MAXFIR);          // es un sello de tiempo
dcl-s fiDueno  int(20) dim(MAXFIR);      // al comparar, el campo nuevo que la lleva
dcl-s fiLinea  pointer dim(MAXFIR);      // lo que se dice de ella
dcl-s fiMalas  int(10);                  // raices que no se entienden
dcl-s fiMas    ind;                      // hay mas de las que caben
dcl-s fiNodos  int(10);
dcl-s fiAbre   ind;                      // el PDF se ha podido abrir
dcl-s fiAvisos pointer dim(16);
dcl-s fiNAv    int(10);

dcl-proc fiAvisa;
  dcl-pi *n;
    texto pointer value options(*string);
  end-pi;
  if fiNAv < 16;
    fiNAv += 1;
    fiAvisos(fiNAv) = texto;
  endif;
end-proc;

dcl-proc fiApunta;
  dcl-pi *n;
    dic   int(20) value;
    campo int(20) value;
    clase int(10) value;
  end-pi;
  dcl-s i int(10);
  dcl-s q int(20);
  q = dic;
  if dic < 0 or pieza(pPdf : nPdf : q) <> T_ABRED;
    return;
  endif;
  dic = tkIni;
  for i = 1 to nFir;
    if fiDic(i) = dic;
      return;
    endif;
  endfor;
  if nFir >= MAXFIR;
    fiMas = *on;
    return;
  endif;
  nFir += 1;
  fiDic(nFir) = dic;
  fiCampo(nFir) = campo;
  fiClase(nFir) = clase;
  rvP(1) = pPdf;
  rvN(1) = nPdf;
  rvClave(1 : dic : '/ByteRange');
  fiAcaba(nFir) = %si(rvCierra < 0 : dic + 65536 : rvCierra);
end-proc;

// Los campos de una lista, y los que cuelgan de ellos. ft dice si el de arriba ya es de firma
dcl-proc fiCampos;
  dcl-pi *n;
    lista int(20) value;
    ft    ind value;
    hondo int(10) value;
  end-pi;
  dcl-s c int(20);
  dcl-s q int(20);
  dcl-s f int(20);
  dcl-s sig ind;
  if hondo > 32 or not esLista(lista);
    return;
  endif;
  pieza(pPdf : nPdf : lista);
  dow fiNodos < FI_NODOS;
    q = lista;
    if pieza(pPdf : nPdf : q) = T_CIERRAL;
      return;
    endif;
    c = valor(lista);
    if not saltaValor(lista);
      return;
    endif;
    fiNodos += 1;
    if c < 0;
      iter;
    endif;
    f = dato(c : '/FT');
    sig = %si(f < 0 : ft : esNombre(f : '/Sig'));
    if sig;
      fiApunta(dato(c : '/V') : c : 1);
    endif;
    fiCampos(dato(c : '/Kids') : sig : hondo + 1);
  enddo;
  fiMas = *on;
end-proc;

// Los /ByteRange del fichero que no son de ninguna firma conocida: de un campo que se ha borrado, o de un PDF que no se abre
dcl-proc fiSueltas;
  dcl-s b uns(3) dim(1) based(pPdf);
  dcl-s i int(20) inz(0);
  dcl-s j int(20);
  dcl-s k int(10);
  dcl-s q int(20);
  dcl-s t int(10);
  dcl-s gasto int(20) inz(0);
  dcl-s suya ind;
  dow i + 10 <= nFich;
    if b(i + 1) <> 47 or b(i + 2) <> 66;
      i += 1;
      iter;
    endif;
    if iguales(pPdf + i : '/ByteRange' : 10) <> 0;
      i += 1;
      iter;
    endif;
    suya = *off;
    for k = 1 to nFir;
      suya = suya or fiDic(k) < i and fiAcaba(k) > i;
    endfor;
    if suya;
      i += 10;
      iter;
    endif;
    j = i - 3;                           // hacia atras, hasta el obj
    dow j >= 0 and (b(j + 1) <> 111 or not aqui(j : 'obj' : 3)) and gasto < 4 * nFich + 1000000;
      j -= 1;
      gasto += 1;
    enddo;
    if j >= 0 and gasto < 4 * nFich + 1000000;
      q = j + 3;
      if pieza(pPdf : nPdf : q) = T_ABRED;
        j = tkIni;
        t = T_NOMBRE;
        dow q <= i and t = T_NOMBRE;     // tiene que ser una de sus claves
          t = pieza(pPdf : nPdf : q);
          if t = T_NOMBRE;
            if tkIni = i;
              fiApunta(j : -1 : 3);
              leave;
            endif;
            q = rvSalta(1 : q);
            if q < 0;
              leave;
            endif;
            gasto += q - tkIni;
          endif;
        enddo;
      endif;
    endif;
    i += 10;
  enddo;
end-proc;

// ------------------------------------------------------------------ lo que revisiones pregunta de las demas firmas
dcl-proc fiEstrena;            // se empieza otra comparacion
  dcl-s i int(10);
  for i = 1 to MAXFIR;
    fiDueno(i) = 0;
  endfor;
end-proc;

// Que firma es la de pos, si cubre mas de lo que se compara (rvLargo) y no lo estaba ya; 0 si ninguna. Es de un solo campo
dcl-proc fiPosterior;
  dcl-pi *n int(10);
    pos   int(20) value;
    campo int(20) value;
  end-pi;
  dcl-s i int(10);
  dcl-s q int(20);
  q = pos;
  if pos < 0 or pieza(pPdf : nPdf : q) <> T_ABRED;
    return 0;
  endif;
  pos = tkIni;
  for i = 1 to nFir;
    if fiDic(i) = pos and pos >= rvLargo and fiOrden(i) > rvLargo;
      if fiDueno(i) <> 0 and fiDueno(i) <> campo + 1;
        return 0;
      endif;
      fiDueno(i) = campo + 1;
      return i;
    endif;
  endfor;
  return 0;
end-proc;

// Hay una firma buena que cubre mas, y detras de ella cambios que pueden alterar lo que se ve?
dcl-proc fiDespues;
  dcl-pi *n ind;
    largo int(20) value;
  end-pi;
  dcl-s i int(10);
  for i = 1 to nFir;
    if fiOrden(i) > largo and fiFirme(i) = RE_BIEN and fiCambios(i) >= RV_CAMBIA;
      return *on;
    endif;
  endfor;
  return *off;
end-proc;

// Lo que esa firma deja cambiar despues, si certifica el documento (DocMDP): 1 nada; 2 rellenar y firmar; 3, tambien anotar. 0, no lo certifica
dcl-proc fiPermiso;
  dcl-pi *n int(10);
    dic int(20) value;
  end-pi;
  dcl-s l int(20);
  dcl-s e int(20);
  dcl-s j int(10);
  dcl-s x int(10);
  dcl-s p int(10) inz(0);
  l = dato(dic : '/Reference');
  if not esLista(l);
    return 0;
  endif;
  for j = 1 to 16;
    e = elemento(l : j);
    if e < 0;
      leave;
    endif;
    if esNombre(dato(e : '/TransformMethod') : '/DocMDP');
      x = entero(dato(dato(e : '/TransformParams') : '/P') : 2);
      x = %si(x < 1 or x > 3 : 2 : x);   // lo que no se entiende, lo de fabrica
      p = %si(p = 0 : x : %min(p : x));
    endif;
  endfor;
  return p;
end-proc;

dcl-s fiR int(20) dim(4);      // el /ByteRange de la que se mira
dcl-proc fiRango;              // *off si no son cuatro enteros puestos ahi mismo
  dcl-pi *n ind;
    dic int(20) value;
  end-pi;
  dcl-s q int(20);
  dcl-s i int(10);
  for i = 1 to 4;
    fiR(i) = 0;
  endfor;
  q = rvClave(1 : dic : '/ByteRange');
  if q < 0 or rvVeces <> 1;
    return *off;
  endif;
  if pieza(pPdf : nPdf : q) <> T_ABREL;
    return *off;
  endif;
  for i = 1 to 4;
    if pieza(pPdf : nPdf : q) <> T_NUMERO or not tkEnt or tkNum < 0;
      return *off;
    endif;
    fiR(i) = tkNum;
  endfor;
  return pieza(pPdf : nPdf : q) = T_CIERRAL;
end-proc;

dcl-proc fiTexto;              // un texto del diccionario de la firma, ya sin escapes; hay que soltarlo. *null si no esta
  dcl-pi *n pointer;
    dic   int(20) value;
    clave pointer value options(*string);
    n     int(20);
  end-pi;
  n = 0;
  return leeCadena(dato(dic : clave) : n);
end-proc;

dcl-proc fiDatoTexto;          // ,"nombre":"..."
  dcl-pi *n;
    dic    int(20) value;
    clave  pointer value options(*string);
    nombre pointer value options(*string);
  end-pi;
  dcl-s p pointer;
  dcl-s n int(20);
  p = fiTexto(dic : clave : n);
  if p = *null and dato(dic : clave) < 0;
    return;
  endif;
  jsPon(',"');
  jsPon(nombre);
  jsPon('":');
  jsCadena(p : n);
  libera(p);
end-proc;

dcl-proc fiNombreCampo;        // el nombre entero de un campo: los de sus padres, con puntos
  dcl-pi *n;
    campo int(20) value;
  end-pi;
  dcl-s c int(20) dim(32);
  dcl-s n int(10) inz(0);
  dcl-s i int(10);
  dcl-s p pointer;
  dcl-s l int(20);
  dcl-s b uns(3) dim(1) based(p);
  dcl-s como int(10);
  dcl-s puesto ind inz(*off);
  dow campo >= 0 and n < 32;
    n += 1;
    c(n) = campo;
    campo = dato(campo : '/Parent');
  enddo;
  jsByte(34);
  for i = n downto 1;
    p = fiTexto(c(i) : '/T' : l);
    if p <> *null;
      if puesto;
        jsByte(46);
      endif;
      puesto = *on;
      como = JC_PDF;
      if l >= 2;
        if b(1) = 254 and b(2) = 255;
          como = JC_UTF16;
        elseif l >= 3 and b(1) = 239 and b(2) = 187;
          if b(3) = 191;
            como = JC_UTF8;
          endif;
        endif;
      endif;
      jsTexto(p : %si(como = JC_UTF16 : 2 : %si(como = JC_UTF8 : 3 : 0)) : l : como : *off);
      libera(p);
    endif;
  endfor;
  jsByte(34);
end-proc;

dcl-proc fiResume;             // el resumen de lo que cubre /ByteRange
  dcl-pi *n;
    cual int(10) value;
    pSal pointer value;
  end-pi;
  dcl-s e uns(20) dim(32);
  rsEmpieza(%addr(e) : cual);
  rsMas(%addr(e) : pPdf + fiR(1) : fiR(2));
  rsMas(%addr(e) : pPdf + fiR(3) : fiR(4));
  rsAcaba(%addr(e) : pSal);
end-proc;

dcl-proc nombreResumen;
  dcl-pi *n pointer;
    cual int(10) value;
  end-pi;
  return %si(cual = 1 : 'SHA-1' : %si(cual = 256 : 'SHA-256' : %si(cual = 384 : 'SHA-384' : %si(cual = 512 : 'SHA-512' : *null))));
end-proc;

dcl-c FO_PKCS7 1;              // formatos
dcl-c FO_CADES 2;
dcl-c FO_SHA1  3;
dcl-c FO_SELLO 4;

dcl-c RE_BIEN 0;               // lo que se dice de cada firma, y del fichero
dcl-c RE_MAL  1;
dcl-c RE_NOSE 2;

// Mira la firma i y escribe su linea
dcl-proc fiMira;
  dcl-pi *n int(10);
    i      int(10) value;
    raices int(10) value;      // cuantas ha dado el usuario; -1 si no ha dado
  end-pi;
  dcl-s b    uns(3) dim(1) based(pPdf);
  dcl-s dic  int(20);
  dcl-s q    int(20);
  dcl-s cI   int(20) inz(-1);  // /Contents, con sus < >
  dcl-s cF   int(20) inz(-1);
  dcl-s coI  int(20) inz(-1);  // lo mismo, y lo que mide
  dcl-s coN  int(20) inz(0);
  dcl-s dF   int(20);          // donde acaba el diccionario
  dcl-s pC   pointer inz(*null);
  dcl-s nC   int(20);
  dcl-s c    uns(3) dim(1) based(pC);
  dcl-s h    uns(3) dim(64);
  dcl-s h2   uns(3) dim(64);
  dcl-s fo   int(10) inz(0);
  dcl-s mal  pointer inz(*null);         // por que no esta integra
  dcl-s nose pointer inz(*null);         // o por que no se sabe
  dcl-s cuadra int(10) inz(FI_NOSE);     // el resumen
  dcl-s buena  int(10) inz(FI_NOSE);     // y la firma
  dcl-s si   ind;
  dcl-s rango ind;
  dcl-s hasta int(20);
  dcl-s todo ind;
  dcl-s hora int(20) inz(FE_NADA);
  dcl-s zona ind;
  dcl-s deM  ind inz(*off);
  dcl-s k    int(10);
  dcl-s x    int(10);
  dcl-s n    int(20);
  dcl-s p    pointer;
  dcl-s r    int(10);
  dcl-s integra int(10);       // solo la firma y lo que cubre; r cuenta ademas lo de detras y la cadena
  dcl-s deja   int(10);        // lo que deja cambiar, si certifica el documento
  dcl-s cumple int(10) inz(FI_NOSE);     // y si se ha cumplido
  dic = fiDic(i);
  fiNAv = 0;
  cmQuien = 0;
  cmHash = 0;
  cmAlT = AL_NADA;
  cmHora = FE_NADA;
  nX5 = %max(raices : 0);
  // lo que cubre: [0 a b c], y fuera solo el /Contents de este mismo diccionario
  rango = fiRango(dic);
  hasta = 0;
  if not rango;
    mal = '/ByteRange no son cuatro enteros';
  elseif fiR(1) <> 0;
    mal = '/ByteRange no empieza en 0';
  elseif fiR(2) = 0 or fiR(3) <= fiR(2) or fiR(3) > nFich or fiR(4) > nFich - fiR(3);
    mal = 'los trozos de /ByteRange se pisan o se salen del fichero';
  endif;
  rango = mal = *null;
  if rango;
    hasta = fiR(3) + fiR(4);
  endif;
  q = rvClave(1 : dic : '/Contents');
  dF = rvCierra;
  if q < 0 or rvVeces <> 1;
    mal = %si(mal = *null : 'falta /Contents, o esta repetido' : mal);
  elseif pieza(pPdf : nPdf : q) <> T_CADENA;
    mal = %si(mal = *null : '/Contents no es una cadena' : mal);
  else;
    cI = tkIni;
    cF = tkFin;
    coI = cI;
    coN = cF - cI;
    pC = decodeCadena(pPdf : cI : cF : nC);
  endif;
  if mal = *null;
    if cI + 1 = fiR(2) and cF - 1 = fiR(3);
      cI += 1;                           // fuera, solo las cifras: cubre mas de lo que manda la norma, y no menos
      cF -= 1;
      fiAvisa('/ByteRange cubre tambien los < > de /Contents: raro, pero no deja nada fuera');
    endif;
    if cI <> fiR(2) or cF <> fiR(3) or b(coI + 1) <> 60;
      mal = 'lo que /ByteRange deja fuera no es justo el /Contents de esta firma';
    elseif dF < 0 or dF > hasta;
      mal = 'el diccionario de la firma no esta entero dentro de lo firmado';
    else;
      for n = coI + 1 to coI + coN - 2;
        if hexa(b(n + 1)) < 0 and not esBlanco(b(n + 1));
          mal = 'en el hueco de /Contents hay algo mas que hexadecimal';
          leave;
        endif;
      endfor;
    endif;
  endif;
  todo = mal = *null and hasta = nFich;
  // el formato, y la firma
  q = dato(dic : '/SubFilter');
  if esNombre(q : '/adbe.pkcs7.detached');
    fo = FO_PKCS7;
  elseif esNombre(q : '/ETSI.CAdES.detached');
    fo = FO_CADES;
  elseif esNombre(q : '/adbe.pkcs7.sha1');
    fo = FO_SHA1;
  elseif esNombre(q : '/ETSI.RFC3161');
    fo = FO_SELLO;
  else;
    nose = 'formato de firma que no se sabe comprobar';
  endif;
  if fo > 0 and pC <> *null;
    if not cmLee(pC : nC);
      mal = %si(mal = *null : cmMal : mal);
    elseif cmQuien = 0;
      nose = 'el certificado del firmante no viene en la firma, o no se entiende';
    elseif rsTam(cmHash) = 0;
      nose = %si(cmHash = -5 : 'el resumen es MD5, que ya no prueba nada: no se comprueba' : 'algoritmo de resumen que no se conoce');
    endif;
    if cmMal = *null and rango and rsTam(cmHash) > 0;
      si = *off;
      if fo = FO_PKCS7 or fo = FO_CADES;
        if pCmCon <> *null;
          mal = %si(mal = *null : 'la firma lleva dentro otro contenido: no es sobre este fichero' : mal);
        elseif cmClase <> 1;
          mal = %si(mal = *null : 'la firma no es sobre datos corrientes' : mal);
        else;
          fiResume(cmHash : %addr(h));
          buena = cmMira(%addr(h) : si);
          cuadra = %si(si : FI_BUENA : FI_MALA);
          if cmAtI < 0 and buena = FI_NOSE;
            cuadra = FI_NOSE;
          endif;
        endif;
      elseif pCmCon = *null;
        mal = %si(mal = *null : 'falta el resumen que este formato lleva dentro' : mal);
      else;
        // lo que se firma es lo de dentro, y es lo de dentro lo que resume el fichero
        rsDe(cmHash : pCmCon : nCmCon : %addr(h));
        buena = cmMira(%addr(h) : si);
        cuadra = %si(si : FI_BUENA : FI_MALA);
        if cmAtI < 0 and buena = FI_NOSE;
          cuadra = FI_NOSE;
        endif;
        if fo = FO_SHA1;
          fiResume(1 : %addr(h2));
          if cmClase <> 1 or not drIgual(pCmCon : 0 : nCmCon : %addr(h2) : 0 : 20);
            cuadra = FI_MALA;
          endif;
        elseif cmClase <> 2 or not tsLee();
          cuadra = FI_NOSE;
          mal = %si(mal = *null : 'el sello de tiempo esta mal escrito' : mal);
        elseif rsTam(tsHash) = 0;
          cuadra = FI_NOSE;
          nose = 'algoritmo de resumen que no se conoce';
        else;
          fiResume(tsHash : %addr(h2));
          if not drIgual(pCmCon : tsI : tsF : %addr(h2) : 0 : rsTam(tsHash));
            cuadra = FI_MALA;
          endif;
        endif;
      endif;
      if cuadra = FI_MALA;
        mal = %si(mal = *null : 'el resumen no coincide: lo firmado ha cambiado' : mal);
      endif;
      if buena = FI_MALA;
        mal = %si(mal = *null : 'la firma no es de la clave de ese certificado' : mal);
      elseif buena = FI_NOSE;
        nose = %si(nose = *null : 'algoritmo de firma o clave que no se sabe comprobar' : nose);
      endif;
      if cmQuien > 0;
        if x5Ajeno(cmQuien);
          mal = %si(mal = *null : 'el certificado del firmante no lleva la firma de su emisor: esta alterado' : mal);
        endif;
      endif;
      if cmEss = 2;
        mal = %si(mal = *null : 'la firma dice ser de otro certificado (signing-certificate)' : mal);
      endif;
    endif;
  endif;
  r = %si(mal <> *null : RE_MAL : %si(nose <> *null or buena <> FI_BUENA or cuadra <> FI_BUENA : RE_NOSE : RE_BIEN));

  integra = r;
  fiFirme(i) = integra;
  fiSello(i) = fo = FO_SELLO;

  // la hora
  p = fiTexto(dic : '/M' : n);
  if p <> *null;
    hora = fePdf(p : n : zona);
    deM = hora <> FE_NADA;
    if deM and not zona;
      fiAvisa('/M no dice su zona horaria: se toma por UTC');
    endif;
    libera(p);
  endif;
  if fo = FO_SELLO and cmMal = *null and cuadra <> FI_NOSE;
    hora = tsHora;
  elseif hora = FE_NADA;
    hora = cmHora;
  elseif cmHora <> FE_NADA;
    n = hora - cmHora;
    if n > 300 or n < -300;
      fiAvisa('/M y la hora de dentro de la firma (signing-time) no son la misma');
    endif;
  endif;

  caMejor = CA_NADA;
  if raices >= 0 and cmQuien > 0;
    caHora = hora;
    caPara = %si(fo = FO_SELLO : 2 : 1);
    caBusca(cmQuien);
  endif;

  jsPon('{"firma":');
  jsNum(i);
  jsPon(',"de":');
  jsNum(nFir);
  jsPon(',"clase":');
  jsFrase(%si(fiClase(i) = 2 : 'derechos de uso de Adobe Reader, no una firma de nadie' : %si(fo = FO_SELLO : 'sello de tiempo' : 'firma')));
  jsPon(',"campo":');
  if fiCampo(i) >= 0;
    fiNombreCampo(fiCampo(i));
  else;
    jsPon('null');
  endif;
  if fiClase(i) = 3;
    fiAvisa('ningun campo del documento usa esta firma');
  endif;
  jsPon(',"formato":');
  if q >= 0 and pieza(pPdf : nPdf : q) = T_NOMBRE;
    jsByte(34);
    jsTexto(pPdf : tkIni + 1 : tkFin : JC_LATIN : *off);
    jsByte(34);
  else;
    jsPon('null');
  endif;
  jsPon(',"integra":');
  jsPon(%si(r = RE_BIEN : 'true' : %si(r = RE_MAL : 'false' : 'null')));
  jsPon(',"motivo":');
  jsFrase(%si(mal <> *null : mal : nose));

  jsPon(',"resumen":{"algoritmo":');
  jsFrase(nombreResumen(cmHash));
  jsPon(',"coincide":');
  fiTres(cuadra);
  jsPon('},"firma_del_certificado":{"algoritmo":');
  if cmAlT = AL_NADA;
    jsPon('null');
  else;
    jsByte(34);
    jsPon(%si(cmAlT = AL_RSA : 'RSA PKCS#1 v1.5' : %si(cmAlT = AL_PSS : 'RSA PSS' : 'ECDSA')));
    if cmQuien > 0;
      k = x5Clase(cmQuien);
      if k = 1 or k = 4;
        x = rsaBits(x5P(cmQuien) + x5NI(cmQuien) : x5NF(cmQuien) - x5NI(cmQuien) : x5P(cmQuien) + x5EI(cmQuien) : x5EF(cmQuien) - x5EI(cmQuien));
        jsPon(', ');
        jsNum(x);
        jsPon(' bits');
        if x < 2048;
          fiAvisa('clave RSA de menos de 2048 bits: debil');
        endif;
      elseif k = 2 or k = 3;
        jsPon(%si(k = 2 : ', P-256' : ', P-384'));
      endif;
    endif;
    jsByte(34);
  endif;
  jsPon(',"buena":');
  fiTres(buena);
  jsPon('},"firmante":');
  if cmQuien = 0;
    jsPon('null');
  else;
    k = cmQuien;
    jsPon('{"identidad":');              // lo que sigue lo dice el certificado, y sin una raiz detras lo puede escribir cualquiera
    jsFrase(%si(caMejor = CA_BUENA : 'la garantiza una de las raices dadas' : 'sin comprobar'));
    jsPon(',"sujeto":');
    x5Nombre(x5P(k) : x5SuI(k) : x5SuF(k));
    jsPon(',"emisor":');
    x5Nombre(x5P(k) : x5EmI(k) : x5EmF(k));
    jsPon(',"serie":"');
    jsHexa(x5P(k) : x5SeI(k) : %min(x5SeF(k) : x5SeI(k) + 64));
    jsPon('","desde":');
    jsFecha(x5Desde(k));
    jsPon(',"hasta":');
    jsFecha(x5Hasta(k));
    jsPon('}');
  endif;
  jsPon(',"hora":{"declarada":');
  jsFecha(hora);
  jsPon(',"de":');
  if hora = FE_NADA;
    jsPon('null');
  else;
    jsFrase(%si(fo = FO_SELLO and cmMal = *null and cuadra <> FI_NOSE : 'el sello de tiempo' : %si(deM : '/M' : 'signing-time')));
  endif;
  jsPon(',"probada":false,"en_fechas_del_certificado":');
  if hora = FE_NADA or cmQuien = 0;
    jsPon('null');
  else;
    si = hora >= x5Desde(cmQuien) and hora <= x5Hasta(cmQuien);
    jsSi(si);
    if not si;
      fiAvisa('a la hora que declara, el certificado no estaba en sus fechas');
    endif;
  endif;

  // lo que cubre, y lo que hay detras
  jsPon('},"cubre":{"todo":');
  jsSi(todo);
  jsPon(',"bytes":');
  jsNum(hasta);
  jsPon(',"fichero":');
  jsNum(nFich);
  jsPon('},"detras":');
  rvAspecto = *off;
  if not rango;
    rvQue = RV_NOSE;
    jsFrase('sin comprobar');
  else;
    if fiAbre or hasta = nFich;
      rvCompara(hasta);
      dic = fiDic(i);
    else;
      rvQue = RV_NOSE;
      rvAvisos = 0;
      rvAnota(RV_NOSE : 'el PDF no se puede abrir' : -1);
    endif;
    jsFrase(%si(rvQue = RV_NADA : 'nada' : %si(rvQue = RV_IGUAL : 'bytes que no cambian ningun objeto' : %si(rvQue = RV_DATOS :
            'datos para comprobar firmas o metadatos' : %si(rvQue = RV_FIRMA : 'otra firma' : %si(rvQue = RV_CAMBIA :
            'una actualizacion que puede cambiar lo que se ve' : 'cambios que no se han podido comparar'))))));
    if rvQue >= RV_CAMBIA and r = RE_BIEN;
      r = RE_MAL;                        // la firma sigue siendo de lo que era, pero lo que se ve quiza no es lo firmado
    endif;
    if rvAspecto;
      fiAvisa('un campo de firma puesto despues pinta algo en una pagina, y puede tapar lo que se firmo aqui: hay que mirarlo');
    endif;
    if rvAvisos > 0;
      jsPon(',"cambios":[');
      for k = 1 to rvAvisos;
        if k > 1;
          jsByte(44);
        endif;
        jsByte(34);
        jsPon(rvAviso(k));
        if rvAvObj(k) >= 0;
          jsPon(' (objeto ');
          jsNum(rvAvObj(k));
          jsPon(')');
        endif;
        jsByte(34);
      endfor;
      jsPon(']');
    endif;
    jsPon(',"detras_pinta":');
    jsSi(rvAspecto);
  endif;
  fiCambios(i) = rvQue;

  // si certifica el documento, lo que dejaba cambiar. Los datos para comprobar firmas y los sellos de tiempo no cuentan (ISO 32000-2, tabla 257)
  deja = fiPermiso(dic);
  if deja > 0;
    if rvQue < RV_NOSE;
      if rvQue < RV_CAMBIA and rvAvisos = 0 and (deja > 1 or not rvPersona);
        cumple = FI_BUENA;
      elseif deja = 1;
        cumple = FI_MALA;
      endif;
    endif;
    jsPon(',"certifica":{"deja_cambiar":');
    jsFrase(%si(deja = 1 : 'nada' : %si(deja = 2 : 'rellenar y firmar' : 'rellenar, firmar y anotar')));
    jsPon(',"cumplido":');
    fiTres(cumple);
    jsPon('}');
    if cumple = FI_MALA and r = RE_BIEN;
      r = RE_MAL;
    endif;
  endif;

  // la cadena
  jsPon(',"cadena":{"estado":');
  if raices < 0;
    jsPon('"sin comprobar","por_que":"no se han dado raices (--raices)"');
  elseif cmQuien = 0;
    jsPon('"sin comprobar","por_que":"no hay certificado del firmante"');
  else;
    if caMejor = CA_BUENA;
      jsPon('"llega a una de las raices dadas"');
    elseif caMejor = CA_FECHA;
      jsPon('"no","por_que":"llega a una de las raices dadas, pero hoy algun certificado esta fuera de sus fechas');
      jsPon(%si(caEntonces : '; a la hora declarada, que nadie garantiza, estaban todos en fecha"' : '"'));
    elseif caMejor = CA_MALA;
      jsPon('"no","por_que":"llega a una de las raices dadas, pero por certificados que no sirven para eso o con condiciones que no se entienden"');
    elseif caMejor = CA_NOSE;
      jsPon('"sin comprobar","por_que":"no llega a ninguna de las raices dadas con los algoritmos que se conocen"');
    else;
      jsPon('"no","por_que":"no llega a ninguna de las raices dadas"');
    endif;
    if caLargo > 0;
      jsPon(',"certificados":');
      jsNum(caLargo);
    endif;
    if caMejor <> CA_BUENA and r = RE_BIEN;
      r = %si(caMejor = CA_NOSE : RE_NOSE : RE_MAL);
    endif;
    if fiMalas > 0;
      fiAvisa('en el fichero de raices hay certificados que no se entienden, y no cuentan');
    endif;
    if caDebil;
      fiAvisa('algun certificado de la cadena va firmado con SHA-1: debil');
    endif;
    if caCorta;
      fiAvisa('algun emisor de la cadena tiene una clave RSA de menos de 2048 bits: debil');
    endif;
  endif;
  jsPon('},"revocacion":"sin comprobar"');
  fiDatoTexto(dic : '/Name' : 'nombre_declarado');
  fiDatoTexto(dic : '/Reason' : 'motivo_declarado');
  fiDatoTexto(dic : '/Location' : 'lugar_declarado');

  if cmHash = 1 or fo = FO_SHA1 or fo = FO_SELLO and tsHash = 1;
    fiAvisa('resumen SHA-1: debil, se pueden fabricar dos ficheros con el mismo');
  endif;
  if cmMal = *null and fo > 0 and pC <> *null;
    if fo = FO_CADES and cmEss = 0;
      fiAvisa('falta signing-certificate, que este formato pide');
    elseif cmEss = 3;
      fiAvisa('signing-certificate usa un resumen que no se conoce: sin comprobar');
    endif;
    if fo = FO_CADES and cmHora <> FE_NADA;
      fiAvisa('lleva signing-time, que PAdES no admite');
    endif;
    if cmSello;
      fiAvisa('trae un sello de tiempo, que no se ha comprobado');
    endif;
    if cmIlegibles > 0;
      fiAvisa('trae certificados que no se entienden');
    endif;
    if cmQuien > 0;
      if not x5Sirve(cmQuien : %si(fo = FO_SELLO : 2 : 1));
        fiAvisa('el certificado dice ser para otros usos (extKeyUsage)');
      endif;
    endif;
  endif;
  jsPon(',"avisos":[');
  for k = 1 to fiNAv;
    if k > 1;
      jsByte(44);
    endif;
    jsFrase(fiAvisos(k));
  endfor;
  jsPon('],"dictamen":');                // lo de arriba, en una frase, y sin decir mas de lo que se ha mirado
  if mal <> *null;
    jsFrase('la firma no esta integra');
  elseif integra <> RE_BIEN;
    jsFrase('no se ha podido comprobar');
  elseif cumple = FI_MALA;
    jsFrase('lo que se firmo esta integro, pero quien firmo certifico que no se cambiara nada mas, y despues se ha cambiado');
  elseif rvQue = RV_CAMBIA;
    jsFrase('lo que se firmo esta integro, pero despues se ha anadido algo que puede cambiar lo que se ve');
  elseif rvQue = RV_NOSE;
    jsFrase('lo que se firmo esta integro, pero despues hay cambios que no se entienden');
  else;
    jsByte(34);
    if raices < 0;
      jsPon('integra; no se ha comprobado de quien es');
    elseif caMejor <> CA_BUENA;
      jsPon('integra, pero no se puede asegurar de quien es');
    else;
      jsPon('integra, y de quien dice el certificado segun las raices dadas; sin mirar si esta revocado ni probar la hora');
    endif;
    if rvAspecto;
      jsPon('. Pero la firma de detras pinta algo que puede tapar lo que se firmo aqui: hay que mirarlo');
    endif;
    jsByte(34);
  endif;
  jsPon('}');
  fiLinea(i) = jsQuita();
  cmSuelta();
  libera(pC);
  return r;
end-proc;

dcl-proc fiTres;               // si, no o no se sabe
  dcl-pi *n;
    x int(10) value;
  end-pi;
  jsPon(%si(x = FI_BUENA : 'true' : %si(x = FI_MALA : 'false' : 'null')));
end-proc;

dcl-proc fiError;
  dcl-pi *n int(10);
    motivo pointer value options(*string);
  end-pi;
  if pJs <> *null;
    nJs = 0;
  endif;
  jsPon('{"error":"');
  jsPon(motivo);
  jsPon('"}');
  jsSale();
  return RE_NOSE;
end-proc;

dcl-proc comprueba;            // la orden entera. Devuelve el codigo de salida
  dcl-pi *n int(10);
    ruta   pointer value;
    raices pointer value;      // el PEM, o *null
  end-pi;
  dcl-s p  pointer;
  dcl-s n  int(20);
  dcl-s nR int(10) inz(-1);
  dcl-s i  int(10);
  dcl-s j  int(10);
  dcl-s k  int(10);
  dcl-s x  int(20);
  dcl-s hay int(10) dim(3);
  dcl-s f  int(20);
  if raices <> *null;
    p = leeEntero(raices : X5_FICH : n);
    if p = *null;
      return fiError('no se puede leer el fichero de raices');
    endif;
    nR = x5Pem(p : n : fiMalas);
    if nR = 0;
      return fiError('en el fichero de raices no hay ningun certificado que se entienda');
    endif;
    if nR > X5_MAX - X5_FIRMA;
      return fiError('demasiadas raices');
    endif;
  endif;
  reloj(0 : %addr(ahora));
  caAhora = ahora(1);
  fiAbre = abrePdf(ruta) > 0;
  if pPdf = *null or nFich < 1;
    return fiError('no se puede leer el fichero');
  endif;
  if pRaiz >= 0 and pError <> *null and ciStm = CI_NADA;
    fiAbre = dato(pRaiz : '/Type') >= 0 and reCola < 0;   // sin paginas, o con ellas rotas: las firmas se miran igual
  endif;
  pError = *null;
  rvP(1) = pPdf;
  rvN(1) = nPdf;
  if fiAbre;
    f = dato(pRaiz : '/AcroForm');
    fiCampos(dato(f : '/Fields') : *off : 0);
    x = dato(pRaiz : '/Perms');
    fiApunta(dato(x : '/DocMDP') : -1 : 3);
    fiApunta(dato(x : '/UR3') : -1 : 2);
    fiApunta(dato(x : '/UR') : -1 : 2);
  endif;
  pError = *null;
  rvP(1) = pPdf;
  rvN(1) = nPdf;
  fiSueltas();
  if nFir = 0;
    return fiError('el fichero no tiene ninguna firma');
  endif;
  for i = 1 to nFir;                     // por orden de lo que cubren: la primera que se hizo, delante
    fiOrden(i) = 0;
    if fiRango(fiDic(i));
      fiOrden(i) = fiR(3) + fiR(4);
    endif;
    for j = i downto 2;
      if fiOrden(j) >= fiOrden(j - 1);
        leave;
      endif;
      fiCambia(%addr(fiOrden) + 8 * (j - 1));
      fiCambia(%addr(fiDic) + 8 * (j - 1));
      fiCambia(%addr(fiCampo) + 8 * (j - 1));
      k = fiClase(j);
      fiClase(j) = fiClase(j - 1);
      fiClase(j - 1) = k;
    endfor;
  endfor;
  for i = 1 to 3;
    hay(i) = 0;
  endfor;
  for i = 1 to nFir;
    fiFirme(i) = RE_NOSE;
    fiCambios(i) = RV_NOSE;
  endfor;
  for i = nFir downto 1;                 // cada una pregunta por las que tiene detras
    rvP(1) = pPdf;
    rvN(1) = nPdf;
    k = fiMira(i : nR);
    pError = *null;
    hay(k + 1) += 1;
  endfor;
  for i = 1 to nFir;
    jsDa(fiLinea(i));
  endfor;
  if fiMas;
    return fiError('hay mas firmas o campos de los que se miran');
  endif;
  return %si(hay(RE_MAL + 1) > 0 : RE_MAL : %si(hay(RE_NOSE + 1) > 0 : RE_NOSE : RE_BIEN));
end-proc;

dcl-s ahora int(20) dim(2);

dcl-proc fiCambia;             // un entero, por el de delante
  dcl-pi *n;
    p pointer value;
  end-pi;
  dcl-s a int(20) dim(1) based(p);
  dcl-s x int(20);
  x = a(1);
  copia(p : p - 8 : 8);
  copia(p - 8 : %addr(x) : 8);
end-proc;
