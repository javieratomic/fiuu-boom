**FREE
// Memoria RV32 de un solo hart. Sv32 traduce 32 bits virtuales a 34
// fisicos. Solo se forma un indice de RAM tras comprobar el tramo entero.
dcl-c RV_MEM_BASE 2147483648;
dcl-c RV_MEM_I 0;
dcl-c RV_MEM_L 1;
dcl-c RV_MEM_S 2;
dcl-c RV_MEM_N 256;
dcl-s rvMemClave uns(20) dim(3 * RV_MEM_N);
dcl-s rvMemPagina int(20) dim(3 * RV_MEM_N);

dcl-proc rvTlbLimpia;
  dcl-s i int(10);
  for i = 1 to 3 * RV_MEM_N;
    rvMemClave(i) = 0;
  endfor;
end-proc;

dcl-proc rvMemCabe inline;
  dcl-pi *n ind;
    pa int(20) value;
    n  int(10) value;
  end-pi;
  return rvRam <> *null and pa >= RV_MEM_BASE and pa - RV_MEM_BASE + n <= rvTam;
end-proc;

// Lecturas y escrituras internas de RAM ya comprobada, en little endian.
dcl-proc rvMemDato inline;
  dcl-pi *n uns(10);
    pa int(20) value;
    n  int(10) value;
  end-pi;
  dcl-s m uns(3) dim(1) based(rvRam);
  dcl-s i int(20);
  dcl-s v uns(10);
  i = pa - RV_MEM_BASE;
  v = m(i + 1);
  if n >= 2;
    v += %shl(m(i + 2) : 8);
  endif;
  if n = 4;
    v += %shl(m(i + 3) : 16) + %shl(%uns(m(i + 4)) : 24);
  endif;
  return v;
end-proc;

dcl-proc rvMemPon inline;
  dcl-pi *n;
    pa int(20) value;
    n  int(10) value;
    v  uns(10) value;
  end-pi;
  dcl-s m uns(3) dim(1) based(rvRam);
  dcl-s i int(20);
  i = pa - RV_MEM_BASE;
  m(i + 1) = v;
  if n >= 2;
    m(i + 2) = %shr(v : 8);
  endif;
  if n = 4;
    m(i + 3) = %shr(v : 16);
    m(i + 4) = %shr(v : 24);
  endif;
end-proc;

// Una hoja en el primer nivel abarca 4 MiB. La TLB retiene solo
// los 4 KiB solicitados, tambien para esas hojas.
dcl-proc rvMemCamina;
  dcl-pi *n int(20);
    dir  uns(10) value;
    tipo int(10) value;
  end-pi;
  dcl-s tabla int(20);
  dcl-s pos   int(20);
  dcl-s pte   uns(10);
  dcl-s bits  uns(10);
  dcl-s nivel int(10);
  dcl-s base  int(20);
  tabla = %bitand(rvSatp : 4194303);
  for nivel = 1 downto 0;
    pos = tabla * 4096 + 4 * %bitand(%shr(dir : 12 + nivel * 10) : 1023);
    // Las tablas deben residir en RAM. Nunca se leen registros de E/S
    // mientras se busca la traduccion.
    if not rvMemCabe(pos : 4);
      rvFalta = %si(tipo = RV_MEM_I : 1 : 3 + tipo * 2);
      rvDirMal = dir;
      return -1;
    endif;
    pte = rvMemDato(pos : 4);
    if %bitand(pte : 1) = 0 or %bitand(pte : 6) = 4;
      leave;                      // V=0 o W sin R
    endif;
    if %bitand(pte : 10) = 0;
      if %bitand(pte : 208) <> 0;
        leave;                    // U, A y D reservados en una rama
      endif;
      tabla = %shr(pte : 10);
      iter;
    endif;
    if %bitand(pte : 16) = 0;
      if rvPriv = 0;
        leave;
      endif;
    elseif rvPriv = 1 and (tipo = RV_MEM_I or %bitand(rvEstado : 262144) = 0);
      leave;                      // SUM solo permite accesos de datos
    endif;
    if tipo = RV_MEM_I;
      if %bitand(pte : 8) = 0;
        leave;
      endif;
    elseif tipo = RV_MEM_S;
      if %bitand(pte : 4) = 0;
        leave;
      endif;
    elseif %bitand(pte : 2) = 0 and %bitand(rvEstado : 524288) = 0;
      leave;                      // una hoja solo X necesita MXR para leer
    endif;
    base = %shr(pte : 10);
    if nivel = 1;
      if %bitand(base : 1023) <> 0;
        leave;
      endif;
      base += %bitand(%shr(dir : 12) : 1023);
    endif;
    // A y D antes del acceso. No interviene otro hart ni se intercalan
    // dispositivos o interrupciones durante la traduccion.
    bits = %si(tipo = RV_MEM_S : 192 : 64);
    if %bitand(pte : bits) <> bits;
      rvMemPon(pos : 4 : %bitor(pte : bits));
    endif;
    return base * 4096;
  endfor;
  rvFalta = %si(tipo = RV_MEM_S : 15 : 12 + tipo);
  rvDirMal = dir;
  return -1;
end-proc;

dcl-proc rvMemDireccion inline;
  dcl-pi *n int(20);
    dir  uns(10) value;
    tipo int(10) value;
  end-pi;
  dcl-s i int(10);
  dcl-s clave uns(20);
  dcl-s base int(20);
  if rvSatp < 2147483648;
    return dir;
  endif;
  // Tres bancos para no reutilizar permisos de otra operacion. La clave
  // incorpora satp entero, VPN, privilegio, SUM y MXR. Nunca vale cero.
  i = tipo * RV_MEM_N + %bitand(%shr(dir : 12) : RV_MEM_N - 1) + 1;
  clave = rvSatp;
  clave = %shl(clave : 32) + %bitand(dir : 4294963200) + rvPriv + %bitand(%shr(rvEstado : 17) : 6);
  if rvMemClave(i) <> clave;
    base = rvMemCamina(dir : tipo);
    if base < 0;
      return -1;
    endif;
    rvMemClave(i) = clave;
    rvMemPagina(i) = base;
  endif;
  return rvMemPagina(i) + %bitand(dir : 4095);
end-proc;

dcl-proc rvMemCarga inline;
  dcl-pi *n uns(10);
    dir uns(10) value;
    bytes int(10) value;
    ejecuta ind value;
  end-pi;
  dcl-s pa int(20);
  dcl-s valor uns(10);
  pa = rvMemDireccion(dir : %si(ejecuta : RV_MEM_I : RV_MEM_L));
  if pa < 0;
    return 0;
  endif;
  if rvMemCabe(pa : bytes);
    return rvMemDato(pa : bytes);
  endif;
  if ejecuta;
    rvFalta = 1;
  else;
    valor = rvDispositivo(pa : bytes : *off : 0);
    if rvFalta < 0;
      // Un registro de E/S puede devolver la palabra completa. LBU y LHU
      // solo reciben el byte o la media palabra que han pedido.
      if bytes < 4;
        valor = %bitand(valor : %si(bytes = 1 : 255 : 65535));
      endif;
      return valor;
    endif;
  endif;
  rvDirMal = dir;
  return 0;
end-proc;

dcl-proc rvLee inline;
  dcl-pi *n uns(10);
    dir uns(10) value;
    bytes int(10) value;
    ejecuta ind value;
  end-pi;
  dcl-s bajo uns(10);
  dcl-s alto uns(10);
  if rvFalta >= 0;
    return 0;
  endif;
  if bytes <> 1 and bytes <> 2 and bytes <> 4;
    rvFalta = %si(ejecuta : 1 : 5);
    rvDirMal = dir;
    return 0;
  endif;
  if %bitand(dir : %si(ejecuta : 1 : bytes - 1)) <> 0;
    rvFalta = %si(ejecuta : 0 : 4);
    rvDirMal = dir;
    return 0;
  endif;
  // Con la extension C, una instruccion de 32 bits puede ocupar dos
  // paginas no contiguas. stval debe senalar la mitad que fallo.
  if ejecuta and bytes = 4 and %bitand(dir : 4095) = 4094;
    bajo = rvMemCarga(dir : 2 : *on);
    if rvFalta < 0;
      alto = rvMemCarga(dir + 2 : 2 : *on);
      if rvFalta < 0;
        return %bitor(bajo : %shl(alto : 16));
      endif;
    endif;
    return 0;
  endif;
  return rvMemCarga(dir : bytes : ejecuta);
end-proc;

dcl-proc rvEscribe inline;
  dcl-pi *n;
    dir uns(10) value;
    bytes int(10) value;
    valor uns(10) value;
  end-pi;
  dcl-s pa int(20);
  if rvFalta >= 0;
    return;
  endif;
  if bytes <> 1 and bytes <> 2 and bytes <> 4;
    rvFalta = 7;
    rvDirMal = dir;
    return;
  endif;
  if %bitand(dir : bytes - 1) <> 0;
    rvFalta = 6;
    rvDirMal = dir;
    return;
  endif;
  pa = rvMemDireccion(dir : RV_MEM_S);
  if pa < 0;
    return;
  endif;
  if rvMemCabe(pa : bytes);
    rvMemPon(pa : bytes : valor);
  else;
    rvDispositivo(pa : bytes : *on : valor);
    if rvFalta >= 0;
      rvDirMal = dir;
    endif;
  endif;
end-proc;

// Prevalidar LR/SC y AMO. No hay operaciones atomicas en E/S.
dcl-proc rvExiste;
  dcl-pi *n ind;
    dir uns(10) value;
    escritura ind value;
  end-pi;
  dcl-s pa int(20);
  if rvFalta >= 0;
    return *off;
  endif;
  if %bitand(dir : 3) <> 0;
    rvFalta = %si(escritura : 6 : 4);
  else;
    pa = rvMemDireccion(dir : %si(escritura : RV_MEM_S : RV_MEM_L));
    if pa < 0;
      return *off;
    endif;
    if rvMemCabe(pa : 4);
      return *on;
    endif;
    rvFalta = %si(escritura : 7 : 5);
  endif;
  rvDirMal = dir;
  return *off;
end-proc;
