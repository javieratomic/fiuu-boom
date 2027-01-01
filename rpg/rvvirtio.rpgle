**FREE
// VirtIO MMIO 2 con anillos separados. Colas 1 y 2: entrada y salida de
// consola. Cola 3: disco en memoria. Todo el DMA usa direcciones fisicas.
dcl-c RVV_MAX 64;
dcl-c RVV_TRAMO 65536;
dcl-s rvVEstado uns(10) dim(2);
dcl-s rvVElige uns(10) dim(2);
dcl-s rvVSelD uns(10) dim(2);
dcl-s rvVSelC uns(10) dim(2);
dcl-s rvVActivas uns(10) dim(4);
dcl-s rvVNum int(10) dim(3);
dcl-s rvVLista ind dim(3);
dcl-s rvVIndice uns(5) dim(3);
dcl-s rvVDesc int(20) dim(3);
dcl-s rvVDisp int(20) dim(3);
dcl-s rvVUsados int(20) dim(3);

// Copia verificada de una cadena. Antes de escribir en la RAM hay que
// terminar de leer sus descriptores, aunque el invitado solape las zonas.
dcl-s rvVDir int(20) dim(RVV_MAX);
dcl-s rvVLong int(10) dim(RVV_MAX);
dcl-s rvVEscribe ind dim(RVV_MAX);
dcl-s rvVN int(10);

dcl-proc rvVCola;
  dcl-pi *n int(10);
    d int(10) value;
    sel uns(10) value;
  end-pi;
  if d = 1 and sel <= 1;
    return 1 + sel;
  elseif d = 2 and sel = 0;
    return 3;
  endif;
  return 0;
end-proc;

dcl-proc rvVValida;
  dcl-pi *n ind;
    q int(10) value;
  end-pi;
  dcl-s n int(10);
  n = rvVNum(q);
  return n > 0 and n <= RVV_MAX and %bitand(n : n - 1) = 0
     and %bitand(rvVDesc(q) : 15) = 0 and rvMemCabe(rvVDesc(q) : 16 * n)
     and %bitand(rvVDisp(q) : 1) = 0 and rvMemCabe(rvVDisp(q) : 4 + 2 * n)
     and %bitand(rvVUsados(q) : 3) = 0 and rvMemCabe(rvVUsados(q) : 4 + 8 * n);
end-proc;

dcl-proc rvVCadena;
  dcl-pi *n ind;
    q int(10) value;
    id int(10) value;
    quedan int(10);
  end-pi;
  dcl-s pos int(20);
  dcl-s tam uns(10);
  dcl-s flags uns(10);
  rvVN = 0;
  // Entre todas las cadenas de un aviso no caben mas de n descriptores.
  dow quedan > 0 and id < rvVNum(q);
    quedan -= 1;
    rvVN += 1;
    pos = rvVDesc(q) + 16 * id;
    if rvMemDato(pos + 4 : 4) <> 0;
      return *off;                       // parte alta de la direccion
    endif;
    rvVDir(rvVN) = rvMemDato(pos : 4);
    tam = rvMemDato(pos + 8 : 4);
    if tam = 0 or tam > RVV_TRAMO or not rvMemCabe(rvVDir(rvVN) : %int(tam));
      return *off;
    endif;
    rvVLong(rvVN) = %int(tam);
    flags = rvMemDato(pos + 12 : 2);
    if flags > 3;                        // NEXT y WRITE, sin indirectos
      return *off;
    endif;
    rvVEscribe(rvVN) = %bitand(flags : 2) <> 0;
    if %bitand(flags : 1) = 0;
      return *on;
    endif;
    id = rvMemDato(pos + 14 : 2);
  enddo;
  return *off;
end-proc;

// Bloques de 512 bytes. La cabecera, los datos y el estado de Linux
// ocupan descriptores distintos. Devuelve los bytes escritos al invitado.
dcl-proc rvVBloque;
  dcl-pi *n int(10);
  end-pi;
  dcl-s tipo uns(10);
  dcl-s pos int(20);
  dcl-s sector uns(10);
  dcl-s i int(10);
  dcl-s n int(10);
  dcl-s estado int(10) inz(2);           // operacion no admitida
  dcl-s total int(10) inz(1);
  if rvVN < 2 or rvVEscribe(1) or rvVLong(1) <> 16 or not rvVEscribe(rvVN) or rvVLong(rvVN) <> 1;
    return -1;
  endif;
  tipo = rvMemDato(rvVDir(1) : 4);
  if tipo = 0 or tipo = 1;
    for i = 2 to rvVN - 1;
      if rvVEscribe(i) <> (tipo = 0);
        return -1;
      endif;
      n += rvVLong(i);
    endfor;
    sector = rvMemDato(rvVDir(1) + 8 : 4);
    pos = sector;
    pos *= 512;
    estado = 1;                          // error de E/S
    if rvDisco <> *null and rvDiscoN <= 67108864 and rvMemDato(rvVDir(1) + 12 : 4) = 0
       and %bitand(n : 511) = 0 and pos + n <= rvDiscoN;
      for i = 2 to rvVN - 1;
        if tipo = 0;
          copia(rvRam + (rvVDir(i) - RV_MEM_BASE) : rvDisco + pos : rvVLong(i));
          total += rvVLong(i);
        else;
          copia(rvDisco + pos : rvRam + (rvVDir(i) - RV_MEM_BASE) : rvVLong(i));
        endif;
        pos += rvVLong(i);
      endfor;
      estado = 0;
    endif;
  elseif tipo = 4;
    estado = 0;                          // FLUSH: el disco ya esta en RAM
  endif;
  rvMemPon(rvVDir(rvVN) : 1 : estado);
  return total;
end-proc;

dcl-proc rvVTerminal;
  dcl-pi *n int(10);
    entrada ind value;
  end-pi;
  dcl-s i int(10);
  dcl-s j int(10);
  dcl-s c int(10);
  dcl-s n int(10);
  // Linux registra la consola antes de abrir el terminal del primer proceso.
  // Guardar la entrada de la tuberia hasta que pueda recibirla el usuario.
  if entrada and not rvUsuario;
    return 0;
  endif;
  for i = 1 to rvVN;
    if entrada <> rvVEscribe(i);
      return -1;
    endif;
  endfor;
  for i = 1 to rvVN;
    for j = 0 to rvVLong(i) - 1;
      if rvFin <> 0;
        return 0;
      endif;
      if entrada;
        c = rvLetra();
        if c < 0;
          return n;
        endif;
        rvMemPon(rvVDir(i) + j : 1 : c);
        n += 1;
      else;
        rvSalida(rvMemDato(rvVDir(i) + j : 1));
      endif;
    endfor;
  endfor;
  return n;
end-proc;

dcl-proc rvVProcesa;
  dcl-pi *n;
    d int(10) value;
    q int(10) value;
  end-pi;
  dcl-s quedan int(10);
  dcl-s pend int(10);
  dcl-s pos int(20);
  dcl-s id int(10);
  dcl-s n int(10);
  if rvFin <> 0 or q = 0 or not rvVLista(q) or %bitand(rvVEstado(d) : 132) <> 4;
    return;
  endif;
  if not rvVValida(q);
    rvFin = 3;
    return;
  endif;
  quedan = rvVNum(q);
  pend = %bitand(rvMemDato(rvVDisp(q) + 2 : 2) - rvVIndice(q) : 65535);
  if pend > quedan;
    rvFin = 3;
    return;
  endif;
  dow pend > 0;
    pos = %bitand(rvVIndice(q) : rvVNum(q) - 1);
    id = rvMemDato(rvVDisp(q) + 4 + pos * 2 : 2);
    if not rvVCadena(q : id : quedan);
      rvFin = 3;
      return;
    endif;
    if d = 2;
      n = rvVBloque();
    else;
      n = rvVTerminal(q = 1);
    endif;
    if n < 0;
      rvFin = 3;
      return;
    endif;
    if rvFin <> 0 or (q = 1 and n = 0);
      return;                           // conservar el buffer sin entrada
    endif;
    // El DMA tambien escribe en RAM entre LR y SC. Al publicar la
    // transferencia, invalidar por precaucion toda reserva del hart.
    rvReserva = 1;
    rvMemPon(rvVUsados(q) + 4 + pos * 8 : 4 : id);
    rvMemPon(rvVUsados(q) + 8 + pos * 8 : 4 : n);
    rvVIndice(q) += 1;
    rvMemPon(rvVUsados(q) + 2 : 2 : rvVIndice(q));
    rvIrq(d) = 1;
    pend -= 1;
  enddo;
end-proc;

dcl-proc rvConsola;
  rvVProcesa(1 : 1);
end-proc;

dcl-proc rvVirtio;
  dcl-pi *n uns(10);
    d int(10) value;
    desplazamiento int(10) value;
    bytes int(10) value;
    escribe ind value;
    valor uns(10) value;
  end-pi;
  dcl-s o int(10);
  dcl-s q int(10);
  dcl-s i int(10);
  dcl-s f uns(10);
  if d < 1 or d > 2 or rvFin <> 0;
    return 0;
  endif;
  o = desplazamiento;
  if o >= 256;
    if not escribe;
      if d = 1;
        if o = 256;
          return %si(bytes = 2 : 80 : 1638480);      // 80 x 25
        elseif o = 258;
          return 25;
        endif;
      elseif o = 256;
        return %div(rvDiscoN : 512);
      elseif o = 264;
        return RVV_TRAMO;
      elseif o = 268;
        return 16;
      endif;
    endif;
    return 0;
  endif;
  if bytes <> 4;
    return 0;
  endif;
  f = %si(d = 1 : 1 : 518);             // SIZE o SIZE_MAX, SEG_MAX y FLUSH
  q = rvVCola(d : rvVElige(d));
  if not escribe;
    if o = 0;
      return 1953655158;                // virt
    elseif o = 4;
      return 2;
    elseif o = 8;
      return %si(d = 1 : 3 : 2);
    elseif o = 12;
      return 1380992800;
    elseif o = 16;
      return %si(rvVSelD(d) = 0 : f : %si(rvVSelD(d) = 1 : 1 : 0));
    elseif o = 52;
      return %si(q = 0 : 0 : RVV_MAX);
    elseif o = 68 and q > 0;
      return rvVLista(q);
    elseif o = 96;
      return rvIrq(d);
    elseif o = 112;
      return rvVEstado(d);
    endif;
    return 0;
  endif;
  if o = 20;
    rvVSelD(d) = valor;
  elseif o = 36;
    rvVSelC(d) = valor;
  elseif o = 32 and rvVSelC(d) < 2;
    rvVActivas(2 * d - 1 + rvVSelC(d)) = valor;
  elseif o = 48;
    rvVElige(d) = valor;
  elseif o = 80;
    rvVProcesa(d : rvVCola(d : valor));  // QueueNotify elige la cola por su indice
  elseif o = 100;
    rvIrq(d) = %bitand(rvIrq(d) : %bitnot(valor));
  elseif o = 112;
    if valor = 0;
      rvVSelD(d) = 0;
      rvVSelC(d) = 0;
      rvVElige(d) = 0;
      rvVActivas(2 * d - 1) = 0;
      rvVActivas(2 * d) = 0;
      rvIrq(d) = 0;
      for i = rvVCola(d : 0) to %si(d = 1 : 2 : 3);
        rvVLista(i) = *off;
        rvVNum(i) = 0;
        rvVIndice(i) = 0;
        rvVDesc(i) = 0;
        rvVDisp(i) = 0;
        rvVUsados(i) = 0;
      endfor;
    elseif %bitand(valor : 8) <> 0 and (rvVActivas(2 * d) <> 1 or %bitand(rvVActivas(2 * d - 1) : %bitnot(f)) <> 0);
      valor = %bitand(valor : %bitnot(8));
    endif;
    rvVEstado(d) = valor;
  elseif q > 0;
    if o = 68;
      if valor = 0;
        rvVLista(q) = *off;
        rvVIndice(q) = 0;
      elseif not rvVValida(q);
        rvFin = 3;
      else;
        rvVLista(q) = *on;
      endif;
    elseif not rvVLista(q);
      if o = 56;
        rvVNum(q) = %si(valor <= RVV_MAX : %int(valor) : 0);
      elseif o = 128;
        rvVDesc(q) = valor;
      elseif o = 144;
        rvVDisp(q) = valor;
      elseif o = 160;
        rvVUsados(q) = valor;
      elseif (o = 132 or o = 148 or o = 164) and valor <> 0;
        rvFin = 3;                      // direcciones DMA de mas de 32 bits
      endif;
    endif;
  endif;
  return 0;
end-proc;
