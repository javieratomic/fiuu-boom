**FREE
// RV32C, incluidos los accesos a registros F y D. Todos los campos son
// sin signo para que los desplazamientos y la extension sean de 32 bits.

// Mueve n bits de op al lugar que ocupan en el inmediato o la instruccion.
dcl-proc rvcCampo inline;
  dcl-pi *n uns(10);
    op    uns(10) value;
    desde int(10) value;
    n     int(10) value;
    a     int(10) value;
  end-pi;
  return %shl(%bitand(%shr(op : desde) : %shl(1 : n) - 1) : a);
end-proc;

// Formato I, con el inmediato en complemento a dos.
dcl-proc rvcI inline;
  dcl-pi *n uns(10);
    cod uns(10) value;
    rd  uns(10) value;
    f3  uns(10) value;
    rs  uns(10) value;
    d   uns(10) value;
  end-pi;
  return cod + %shl(rd : 7) + %shl(f3 : 12) + %shl(rs : 15) + %shl(d : 20);
end-proc;

// Los cuadrantes 0 y 2 difieren solo en los registros y el desplazamiento.
dcl-proc rvcMem inline;
  dcl-pi *n uns(10);
    f    uns(10) value;
    reg  uns(10) value;
    base uns(10) value;
    d    uns(10) value;
  end-pi;
  dcl-s cod uns(10);
  dcl-s f3  uns(10);
  cod = %si(%bitand(f : 3) = 2 : 3 : 7);   // LOAD o LOAD-FP
  f3 = %si(%bitand(f : 3) = 1 : 3 : 2);    // 8 o 4 bytes
  if f < 4;
    return rvcI(cod : reg : f3 : base : d);
  endif;
  // STORE o STORE-FP, formato S. Los cinco bits bajos sustituyen a rd.
  return cod + 32 + rvcCampo(d : 0 : 5 : 7) + %shl(f3 : 12) + %shl(base : 15)
         + %shl(reg : 20) + rvcCampo(d : 5 : 7 : 25);
end-proc;

// Una instruccion comprimida en los 16 bits bajos de op. Cero indica
// codificacion ilegal o no incluida en RV32C. El llamante avanza dos
// bytes y usa PC+2 como direccion de retorno de C.JAL y C.JALR.
dcl-proc rvExpande;
  dcl-pi *n uns(10);
    op uns(10) value;
  end-pi;
  dcl-s q   uns(10);
  dcl-s f   uns(10);
  dcl-s rd  uns(10);
  dcl-s rs  uns(10);
  dcl-s a   uns(10);
  dcl-s b   uns(10);
  dcl-s s   uns(10);
  dcl-s d   uns(10);
  dcl-s k   uns(10);
  q = %bitand(op : 3);
  f = rvcCampo(op : 13 : 3 : 0);
  rd = rvcCampo(op : 7 : 5 : 0);
  rs = rvcCampo(op : 2 : 5 : 0);
  a = 8 + %bitand(rd : 7);               // rs1' o rd'
  b = 8 + %bitand(rs : 7);               // rs2' o rd'
  s = rvcCampo(op : 12 : 1 : 0);

  if q = 0;
    if f = 0;                            // C.ADDI4SPN
      d = rvcCampo(op : 7 : 4 : 6) + rvcCampo(op : 11 : 2 : 4)
          + rvcCampo(op : 5 : 1 : 3) + rvcCampo(op : 6 : 1 : 2);
      if d = 0;
        return 0;
      endif;
      return rvcI(19 : b : 0 : 2 : d);
    elseif f = 4;
      return 0;
    endif;
    d = rvcCampo(op : 10 : 3 : 3);
    if %bitand(f : 3) = 1;               // C.FLD, C.FSD
      d += rvcCampo(op : 5 : 2 : 6);
    else;                                // C.LW, C.SW, C.FLW, C.FSW
      d += rvcCampo(op : 5 : 1 : 6) + rvcCampo(op : 6 : 1 : 2);
    endif;
    return rvcMem(f : b : a : d);

  elseif q = 1;
    d = rs - %shl(s : 5);                // inmediato de 6 bits con signo
    if f = 0 or f = 2;                   // C.ADDI (incluye NOP y pistas), C.LI
      return rvcI(19 : rd : 0 : %si(f = 0 : rd : 0) : d);

    elseif f = 1 or f = 5;               // C.JAL y C.J, formato J
      d = rvcCampo(op : 8 : 1 : 10) + rvcCampo(op : 9 : 2 : 8)
          + rvcCampo(op : 6 : 1 : 7) + rvcCampo(op : 7 : 1 : 6)
          + rvcCampo(op : 2 : 1 : 5) + rvcCampo(op : 11 : 1 : 4)
          + rvcCampo(op : 3 : 3 : 1) - %shl(s : 11);
      return 111 + %si(f = 1 : 128 : 0) + rvcCampo(d : 20 : 1 : 31)
             + rvcCampo(d : 1 : 10 : 21) + rvcCampo(d : 11 : 1 : 20)
             + rvcCampo(d : 12 : 8 : 12);

    elseif f = 3;
      if d = 0;
        return 0;
      elseif rd <> 2;                    // C.LUI
        return 55 + %shl(rd : 7) + %shl(d : 12);
      endif;
      d = rvcCampo(op : 3 : 2 : 7) + rvcCampo(op : 5 : 1 : 6)
          + rvcCampo(op : 2 : 1 : 5) + rvcCampo(op : 6 : 1 : 4) - %shl(s : 9);
      return rvcI(19 : 2 : 0 : 2 : d);   // C.ADDI16SP

    elseif f = 4;
      k = rvcCampo(op : 10 : 2 : 0);
      if k = 2;                          // C.ANDI
        return rvcI(19 : a : 7 : a : d);
      elseif s <> 0;                     // desplazamientos de 6 bits o aritmetica RV64
        return 0;
      elseif k < 2;                      // C.SRLI, C.SRAI
        return rvcI(19 : a : 5 : a : rs + %shl(k : 10));
      endif;
      // C.SUB, C.XOR, C.OR, C.AND en formato R
      k = rvcCampo(op : 5 : 2 : 0);
      return 51 + %shl(a : 7) + %shl(a : 15) + %shl(b : 20)
             + %si(k = 0 : %shl(1 : 30) : %shl(%si(k = 1 : 4 : k + 4) : 12));

    else;                                // C.BEQZ, C.BNEZ en formato B
      d = rvcCampo(op : 5 : 2 : 6) + rvcCampo(op : 2 : 1 : 5)
          + rvcCampo(op : 10 : 2 : 3) + rvcCampo(op : 3 : 2 : 1) - %shl(s : 8);
      return 99 + %shl(a : 15) + %shl(%bitand(f : 1) : 12)
             + rvcCampo(d : 12 : 1 : 31) + rvcCampo(d : 5 : 6 : 25)
             + rvcCampo(d : 1 : 4 : 8) + rvcCampo(d : 11 : 1 : 7);
    endif;

  elseif q = 2;
    if f = 0;                            // C.SLLI
      if s <> 0;
        return 0;
      endif;
      return rvcI(19 : rd : 1 : rd : rs);
    elseif f = 4;
      if rs <> 0;                        // C.MV, C.ADD
        return 51 + %shl(rd : 7) + %shl(%si(s = 0 : 0 : rd) : 15) + %shl(rs : 20);
      elseif rd = 0;
        return %si(s = 0 : 0 : 1048691); // reservado o C.EBREAK
      endif;
      return rvcI(103 : s : 0 : rd : 0); // C.JR, C.JALR
    elseif f < 4;
      if f = 2 and rd = 0;               // C.LWSP no admite x0, las de coma flotante si admiten f0
        return 0;
      endif;
      d = %shl(s : 5);
      if f = 1;                          // C.FLDSP
        d += rvcCampo(op : 2 : 3 : 6) + rvcCampo(op : 5 : 2 : 3);
      else;                              // C.LWSP, C.FLWSP
        d += rvcCampo(op : 2 : 2 : 6) + rvcCampo(op : 4 : 3 : 2);
      endif;
      return rvcMem(f : rd : 2 : d);
    endif;
    if f = 5;                            // C.FSDSP
      d = rvcCampo(op : 7 : 3 : 6) + rvcCampo(op : 10 : 3 : 3);
    else;                                // C.SWSP, C.FSWSP
      d = rvcCampo(op : 7 : 2 : 6) + rvcCampo(op : 9 : 4 : 2);
    endif;
    return rvcMem(f : rs : 2 : d);
  endif;
  return 0;                              // la instruccion no es comprimida
end-proc;
