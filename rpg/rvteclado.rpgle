**FREE
// Teclado de la consola. Dibujo y clic usan los mismos rectangulos.
// Los modificadores afectan a la tecla siguiente y se pueden desmarcar.
dcl-s rvTeclaMay ind;
dcl-s rvTeclaCtrl ind;

dcl-proc rvPulsa;
  dcl-pi *n;
    c int(10) value;
  end-pi;
  if c = 256;
    rvTeclaMay = not rvTeclaMay;
    return;
  elseif c = 257;
    rvTeclaCtrl = not rvTeclaCtrl;
    return;
  endif;
  if c < 0;                         // secuencia CSI, seguida de su letra
    rvEncola(27);
    rvEncola(91);
    rvEncola(-c);
    if c = -51;                     // Supr: ESC [ 3 ~
      rvEncola(126);
    endif;
  else;
    if rvTeclaCtrl;
      if (c >= 97 and c <= 122) or (c >= 64 and c <= 95) or c = 32;
        c = %bitand(c : 31);
      elseif c = 63;
        c = 127;
      endif;
    endif;
    rvEncola(c);
  endif;
  rvTeclaMay = *off;
  rvTeclaCtrl = *off;
end-proc;

dcl-proc rvTeclaZona;
  dcl-pi *n;
    x int(10) value;
    y int(10) value;
    izq int(10) value;
    alto int(10) value;
    ancho int(10) value;
    texto pointer value options(*string);
    tipo int(10) value;
    c int(10) value;
  end-pi;
  if x < 0;
    rvBoton(izq : alto : ancho : texto : tipo);
  elseif x >= izq and x < izq + ancho and y >= alto and y < alto + 28;
    rvPulsa(c);
  endif;
end-proc;

dcl-proc rvTeclaFila;
  dcl-pi *n;
    x int(10) value;
    y int(10) value;
    izq int(10) value;
    alto int(10) value;
    min pointer value options(*string);
    may pointer value options(*string);
  end-pi;
  dcl-s p pointer;
  dcl-s fila uns(3) dim(1) based(p);
  dcl-s letra uns(3) dim(2);
  dcl-s i int(10);
  p = %si(rvTeclaMay : may : min);
  letra(2) = 0;
  for i = 1 to largoC(p);
    letra(1) = fila(i);
    rvTeclaZona(x : y : izq : alto : 50 : %addr(letra) : 0 : letra(1));
    izq += 55;
  endfor;
end-proc;

dcl-proc rvTeclasVista;
  dcl-pi *n;
    x int(10) value;
    y int(10) value;
  end-pi;
  rvTeclaZona(x : y : 28 : 553 : 50 : 'Esc' : 1 : 27);
  rvTeclaFila(x : y : 83 : 553 : '`1234567890-=' : '~!@#$%^&*()_+');
  rvTeclaZona(x : y : 798 : 553 : 94 : 'Retroceso' : 1 : 127);

  rvTeclaZona(x : y : 28 : 586 : 75 : 'Tab' : 1 : 9);
  rvTeclaFila(x : y : 108 : 586 : 'qwertyuiop[]\' : 'QWERTYUIOP{}|');
  rvTeclaZona(x : y : 823 : 586 : 69 : 'Inicio' : 1 : -72);

  rvTeclaZona(x : y : 28 : 619 : 105 : 'Ctrl' : %si(rvTeclaCtrl : 3 : 1) : 257);
  rvTeclaFila(x : y : 138 : 619 : 'asdfghjkl;''' : 'ASDFGHJKL:"');
  rvTeclaZona(x : y : 743 : 619 : 149 : 'Intro' : 2 : 13);

  rvTeclaZona(x : y : 28 : 652 : 132 : 'Mayus' : %si(rvTeclaMay : 3 : 1) : 256);
  rvTeclaFila(x : y : 165 : 652 : 'zxcvbnm,./' : 'ZXCVBNM<>?');
  rvTeclaZona(x : y : 715 : 652 : 86 : 'Arriba' : 1 : -65);
  rvTeclaZona(x : y : 806 : 652 : 86 : 'Fin' : 1 : -70);

  rvTeclaZona(x : y : 28 : 685 : 96 : 'Ctrl+C' : 1 : 3);
  rvTeclaZona(x : y : 129 : 685 : 96 : 'Ctrl+D' : 1 : 4);
  rvTeclaZona(x : y : 230 : 685 : 298 : 'Espacio' : 0 : 32);
  rvTeclaZona(x : y : 533 : 685 : 86 : 'Supr' : 1 : -51);
  rvTeclaZona(x : y : 624 : 685 : 86 : 'Izq' : 1 : -68);
  rvTeclaZona(x : y : 715 : 685 : 86 : 'Abajo' : 1 : -66);
  rvTeclaZona(x : y : 806 : 685 : 86 : 'Der' : 1 : -67);
end-proc;
