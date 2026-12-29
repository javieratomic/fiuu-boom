**FREE
// fiuufirma: la linea JSON que se esta escribiendo. Los textos salen en UTF-8; lo que podria enganar a quien lee (caracteres de
// control, o los que dan la vuelta al texto) sale escapado.

dcl-c JS_TOPE 67108864;        // una linea no pasa de aqui
dcl-s pJs  pointer;
dcl-s nJs  int(20);
dcl-s cJs  int(20);
dcl-s jsMal ind;               // no ha cabido

dcl-proc jsByte;
  dcl-pi *n;
    c int(10) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(pJs);
  dcl-s p pointer;
  if nJs + 2 > cJs;
    p = *null;
    if cJs < JS_TOPE;
      p = amplia(pJs : 2 * cJs + 4096);
    endif;
    if p = *null;
      jsMal = *on;
      return;
    endif;
    pJs = p;
    cJs = 2 * cJs + 4096;
  endif;
  nJs += 1;
  b(nJs) = c;
end-proc;

dcl-proc jsPon;                // tal cual
  dcl-pi *n;
    texto pointer value options(*string);
  end-pi;
  dcl-s b uns(3) dim(1) based(texto);
  dcl-s i int(20) inz(1);
  dow b(i) <> 0;
    jsByte(b(i));
    i += 1;
  enddo;
end-proc;

dcl-proc jsNum;
  dcl-pi *n;
    n int(20) value;
  end-pi;
  dcl-s t char(1) dim(32);
  compon(%addr(t) : '%lld' : n);
  jsPon(%addr(t));
end-proc;

dcl-proc jsHexa;               // bytes, en hexadecimal
  dcl-pi *n;
    p   pointer value;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s c int(10);
  dcl-s k int(10);
  dow ini < fin;
    for k = 1 to 2;
      c = %si(k = 1 : %shr(b(ini + 1) : 4) : %bitand(b(ini + 1) : 15));
      jsByte(c + %si(c < 10 : 48 : 55));
    endfor;
    ini += 1;
  enddo;
end-proc;

dcl-proc jsCar;                // un caracter Unicode, dentro de unas comillas
  dcl-pi *n;
    c int(20) value;
  end-pi;
  dcl-s t char(1) dim(16);
  if c < 0 or c > 1114111 or c >= 55296 and c <= 57343;
    c = 65533;
  endif;
  if c = 34 or c = 92;
    jsByte(92);
    jsByte(%int(c));
  elseif c < 32 or c >= 127 and c < 160 or c >= 8203 and c <= 8207 or c >= 8232 and c <= 8238 or c >= 8294 and c <= 8297 or c = 65279;
    compon(%addr(t) : '\u%04x' : %int(c));
    jsPon(%addr(t));
  elseif c < 128;
    jsByte(%int(c));
  elseif c < 2048;
    jsByte(%int(192 + %shr(c : 6)));
    jsByte(%int(128 + %bitand(c : 63)));
  elseif c < 65536;
    jsByte(%int(224 + %shr(c : 12)));
    jsByte(%int(128 + %bitand(%shr(c : 6) : 63)));
    jsByte(%int(128 + %bitand(c : 63)));
  else;
    jsByte(%int(240 + %shr(c : 18)));
    jsByte(%int(128 + %bitand(%shr(c : 12) : 63)));
    jsByte(%int(128 + %bitand(%shr(c : 6) : 63)));
    jsByte(%int(128 + %bitand(c : 63)));
  endif;
end-proc;

dcl-c JC_LATIN 1;
dcl-c JC_UTF8  2;
dcl-c JC_UTF16 3;              // el byte de mas peso, delante
dcl-c JC_UTF32 4;
dcl-c JC_PDF   5;              // PDFDocEncoding
dcl-c JS_LARGO 2000;           // de un texto ajeno, como mucho, estos caracteres

// El caracter que empieza en pos, que se corre detras. -1 si esta mal escrito
dcl-proc jsLee;
  dcl-pi *n int(20);
    p     pointer value;
    pos   int(20);
    fin   int(20) value;
    como  int(10) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s c int(20);
  dcl-s d int(20);
  dcl-s n int(10);
  dcl-s min int(20);
  c = b(pos + 1);
  if como = JC_UTF16;
    if fin - pos < 2;
      pos = fin;
      return -1;
    endif;
    c = c * 256 + b(pos + 2);
    pos += 2;
    if c >= 55296 and c < 56320 and fin - pos >= 2;
      d = b(pos + 1) * 256 + b(pos + 2);
      if d >= 56320 and d < 57344;
        pos += 2;
        return 65536 + (c - 55296) * 1024 + d - 56320;
      endif;
    endif;
    return c;
  elseif como = JC_UTF32;
    if fin - pos < 4;
      pos = fin;
      return -1;
    endif;
    c = ((c * 256 + b(pos + 2)) * 256 + b(pos + 3)) * 256 + b(pos + 4);
    pos += 4;
    return c;
  endif;
  pos += 1;
  if como = JC_PDF and c >= 24 and c <= 173;
    return pdfDoc(%int(c));
  endif;
  if como <> JC_UTF8 or c < 128;
    return c;
  endif;
  if c < 194 or c > 244;
    return -1;
  endif;
  n = %si(c < 224 : 1 : %si(c < 240 : 2 : 3));
  min = %si(n = 1 : 128 : %si(n = 2 : 2048 : 65536));
  c = %bitand(c : %si(n = 1 : 31 : %si(n = 2 : 15 : 7)));
  dow n > 0;
    if pos >= fin;
      return -1;
    endif;
    d = b(pos + 1);
    if %bitand(d : 192) <> 128;
      return -1;
    endif;
    c = c * 64 + %bitand(d : 63);
    pos += 1;
    n -= 1;
  enddo;
  return %si(c < min : -1 : c);
end-proc;

dcl-s pdDoc int(10) dim(41);   // de 0x18 a 0x1F, y de 0x80 a 0xA0
dcl-proc pdfDoc;
  dcl-pi *n int(20);
    c int(10) value;
  end-pi;
  dcl-s t pointer;
  dcl-s h uns(3) dim(1) based(t);
  dcl-s i int(10);
  if pdDoc(1) = 0;
    t = '02D802C702C602D902DD02DB02DA02DC' + '20222020202120262014201301922044' + '2039203A22122030201E201C201D2018'
      + '2019201A2122FB01FB02014101520160' + '0178017D0131014201530161017EFFFD20AC';
    for i = 0 to 40;
      pdDoc(i + 1) = ((hexa(h(4 * i + 1)) * 16 + hexa(h(4 * i + 2))) * 16 + hexa(h(4 * i + 3))) * 16 + hexa(h(4 * i + 4));
    endfor;
  endif;
  if c >= 24 and c < 32;
    return pdDoc(c - 23);
  elseif c >= 128 and c <= 160;
    return pdDoc(c - 119);
  endif;
  return c;
end-proc;

dcl-proc jsTexto;              // un trozo de texto, sin las comillas. Con dn, se escapa como en un nombre (RFC 4514)
  dcl-pi *n;
    p    pointer value;
    ini  int(20) value;
    fin  int(20) value;
    como int(10) value;
    dn   ind value;
  end-pi;
  dcl-s c int(20);
  dcl-s n int(20) inz(0);
  dow ini < fin;
    c = jsLee(p : ini : fin : como);
    if dn and (c = 44 or c = 43 or c = 34 or c = 92 or c = 60 or c = 62 or c = 59 or c = 61);
      jsCar(92);
    endif;
    jsCar(c);
    n += 1;
    if n >= JS_LARGO and ini < fin;
      jsPon('...');
      return;
    endif;
  enddo;
end-proc;

dcl-proc jsCadena;             // una cadena de texto del PDF, entre comillas
  dcl-pi *n;
    p pointer value;
    n int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s como int(10) inz(JC_PDF);
  dcl-s i int(20) inz(0);
  if n >= 2;
    if b(1) = 254 and b(2) = 255;
      como = JC_UTF16;
      i = 2;
    elseif n >= 3 and b(1) = 239 and b(2) = 187;
      if b(3) = 191;
        como = JC_UTF8;
        i = 3;
      endif;
    endif;
  endif;
  jsByte(34);
  jsTexto(p : i : n : como : *off);
  jsByte(34);
end-proc;

dcl-proc jsFecha;              // entre comillas, en UTC; o null
  dcl-pi *n;
    s int(20) value;
  end-pi;
  dcl-s t  char(1) dim(48);
  dcl-s d  int(20);
  dcl-s e  int(20);
  dcl-s x  int(20);
  dcl-s a  int(20);
  dcl-s m  int(20);
  dcl-s r  int(20);
  if s = FE_NADA;
    jsPon('null');
    return;
  endif;
  s += 62135596800;                      // desde el ano 1: nunca negativo
  d = %div(s : 86400) + 306;             // dias desde el 1 de marzo del ano 0
  r = %rem(s : 86400);
  e = %div(d : 146097);
  x = d - e * 146097;
  a = %div(x - %div(x : 1460) + %div(x : 36524) - %div(x : 146096) : 365);
  x = x - (365 * a + %div(a : 4) - %div(a : 100));
  m = %div(5 * x + 2 : 153);
  d = x - %div(153 * m + 2 : 5) + 1;
  a += e * 400;
  if m < 10;
    m += 3;
  else;
    m -= 9;
    a += 1;
  endif;
  compon(%addr(t) : '"%04d-%02d-%02dT%02d:%02d:%02dZ"' : %int(a) : %int(m) : %int(d) : %int(%div(r : 3600))
         : %int(%rem(%div(r : 60) : 60)) : %int(%rem(r : 60)));
  jsPon(%addr(t));
end-proc;

dcl-proc jsSi;                 // true o false
  dcl-pi *n;
    x ind value;
  end-pi;
  jsPon(%si(x : 'true' : 'false'));
end-proc;

dcl-proc jsFrase;              // un texto nuestro, entre comillas; o null
  dcl-pi *n;
    texto pointer value options(*string);
  end-pi;
  if texto = *null;
    jsPon('null');
    return;
  endif;
  jsByte(34);
  jsPon(texto);
  jsByte(34);
end-proc;

dcl-proc jsQuita;              // se lleva la linea, para mas tarde (jsDa), y empieza otra. *null si no ha cabido
  dcl-pi *n pointer;
  end-pi;
  dcl-s b uns(3) dim(1) based(pJs);
  dcl-s p pointer;
  p = pJs;
  if p <> *null;
    b(nJs + 1) = 0;
  endif;
  if jsMal;
    libera(p);
    p = *null;
  endif;
  pJs = *null;
  nJs = 0;
  cJs = 0;
  jsMal = *off;
  return p;
end-proc;

dcl-proc jsDa;                 // escribe una linea de jsQuita, y la suelta
  dcl-pi *n;
    p pointer value;
  end-pi;
  if p = *null;
    di('{"error":"no cabe la respuesta"}');
  else;
    di(p);
  endif;
  vacia(*null);
  libera(p);
end-proc;

dcl-proc jsSale;               // escribe la linea y empieza otra
  dcl-s b uns(3) dim(1) based(pJs);
  if jsMal or pJs = *null;
    di('{"error":"no cabe la respuesta"}');
  else;
    b(nJs + 1) = 0;
    di(pJs);
  endif;
  vacia(*null);
  nJs = 0;
  jsMal = *off;
end-proc;
