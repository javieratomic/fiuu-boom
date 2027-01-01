**FREE
// RISC-V de 32 bits, un hart. Las direcciones del invitado nunca son punteros del proceso.
dcl-c RV_BASE 2147483648;       // RAM 0x80000000
dcl-c RV_NUCLEO 2151677952;     // 0x80400000, alineado a 4 MiB
dcl-c RV_FDT 2214592512;        // 0x84000000
dcl-c RV_IPI 2;
dcl-c RV_TIMER 32;
dcl-c RV_EXT 512;
dcl-s rvRam pointer;
dcl-s rvTam int(20);
dcl-s rvDisco pointer;
dcl-s rvDiscoN int(20);
dcl-s rvX uns(10) dim(32);      // x0 es rvX(1), a0 es rvX(11)
dcl-s rvPc uns(10);
dcl-s rvPriv int(10);
dcl-s rvEstado uns(10);
dcl-s rvSatp uns(10);
dcl-s rvFcsr uns(10);
dcl-s rvVector uns(10);
dcl-s rvScratch uns(10);
dcl-s rvEpc uns(10);
dcl-s rvCausa uns(10);
dcl-s rvValor uns(10);
dcl-s rvIe uns(10);
dcl-s rvIp uns(10);
dcl-s rvContadores uns(10) inz(7);
dcl-s rvReserva uns(10) inz(1);   // LR/SC: una direccion impar invalida la reserva
dcl-s rvFalta int(10) inz(-1);
dcl-s rvDirMal uns(10);
dcl-s rvPasos uns(20);
dcl-s rvTiempo uns(20);
dcl-s rvAlarma uns(20);
dcl-s rvIrq uns(10) dim(2);
dcl-s rvFin int(10);
dcl-s rvDormido ind;
dcl-s rvUsuario ind;
dcl-s rvVentana ind;

// Controlador de interrupciones con un contexto S. Una IRQ por dispositivo.
dcl-s rvPrioridad uns(10) dim(2);
dcl-s rvUmbral uns(10);
dcl-s rvHabilita uns(10);
dcl-s rvServicio uns(10);

dcl-proc rvPendientes;
  dcl-pi *n uns(10);
  end-pi;
  dcl-s p uns(10);
  if rvIrq(1) <> 0;
    p = 2;
  endif;
  if rvIrq(2) <> 0;
    p += 4;
  endif;
  return %bitand(p : %bitnot(rvServicio));
end-proc;

dcl-proc rvReclama;
  dcl-pi *n int(10);
    umbral uns(10) value;
  end-pi;
  dcl-s p uns(10);
  dcl-s d int(10);
  dcl-s k int(10);
  p = %bitand(rvPendientes() : rvHabilita);
  for d = 1 to 2;
    if %bitand(p : %shl(1 : d)) <> 0 and rvPrioridad(d) > umbral;
      k = d;
      umbral = rvPrioridad(d);
    endif;
  endfor;
  return k;
end-proc;

dcl-proc rvDispositivo;
  dcl-pi *n uns(10);
    pa int(20) value;
    bytes int(10) value;
    escribe ind value;
    v uns(10) value;
  end-pi;
  dcl-s o int(10);
  dcl-s k int(10);
  if pa >= 268439552 and pa < 268447744;
    o = %int(pa - 268439552);
    return rvVirtio(1 + %div(o : 4096) : %rem(o : 4096) : bytes : escribe : v);
  elseif pa >= 201326592 and pa < 205520896 and bytes = 4;
    o = %int(pa - 201326592);
    if o = 4 or o = 8;
      k = %div(o : 4);
      if escribe;
        rvPrioridad(k) = %bitand(v : 7);
      endif;
      return rvPrioridad(k);
    elseif o = 4096;
      return rvPendientes();
    elseif o = 8192;
      if escribe;
        rvHabilita = %bitand(v : 6);
      endif;
      return rvHabilita;
    elseif o = 2097152;
      if escribe;
        rvUmbral = %bitand(v : 7);
      endif;
      return rvUmbral;
    elseif o = 2097156;
      if escribe;
        if v = 1 or v = 2;
          rvServicio = %bitand(rvServicio : %bitnot(%shl(1 : v)));
        endif;
      else;
        k = rvReclama(0);
        if k > 0;
          rvServicio = %bitor(rvServicio : %shl(1 : k));
        endif;
        return k;
      endif;
    endif;
    return 0;
  endif;
  rvFalta = %si(escribe : 7 : 5);
  return 0;
end-proc;
