**FREE
// Fiuu-Boom: reparto de filas entre hilos. Cada trabajo deja sus datos en globales, que los hilos
// solo leen, y pide tandas de filas con siguienteFila hasta que se acaban.

dcl-c MAXREPARTO 16;
dcl-s rpCierre int(20) dim(16);
dcl-s rpListo  ind;
dcl-s rpSig    int(10);      // primera fila sin dar
dcl-s rpFin    int(10);
dcl-s rpGrano  int(10);

dcl-proc siguienteFila;      // primera fila de una tanda de rpGrano, o -1
  dcl-pi *n int(10);
  end-pi;
  dcl-s f int(10);
  cierreEcha(%addr(rpCierre));
  f = rpSig;
  rpSig += rpGrano;
  if f >= rpFin;
    f = -1;
    rpSig = rpFin;
  endif;
  cierreQuita(%addr(rpCierre));
  return f;
end-proc;

// Los hilos se crean la primera vez que hacen falta y luego esperan al siguiente trabajo: muchos
// trabajos duran menos que crearlos. Quien reparte no espera a los que aun no han despertado.
dcl-pr condInicia int(10) extproc('pthread_cond_init');
  c      pointer value;
  atrib  pointer value;
end-pr;
dcl-pr condEspera int(10) extproc('pthread_cond_wait');
  c      pointer value;
  m      pointer value;
end-pr;
dcl-pr condAvisa int(10) extproc('pthread_cond_signal');
  c      pointer value;
end-pr;
dcl-pr condAvisaTodos int(10) extproc('pthread_cond_broadcast');
  c      pointer value;
end-pr;

dcl-s rpTurno  int(20) dim(16);      // cierre de lo que sigue
dcl-s rpSale   int(20) dim(16);      // hay plazas
dcl-s rpVuelve int(20) dim(16);      // han acabado todos
dcl-s rpObrero pointer;              // el trabajo
dcl-pr haceObra pointer extproc(rpObrero);
  arg    pointer value;
end-pr;
dcl-s rpArg    pointer;              // y lo que se le pasa
dcl-s rpPlazas int(10);              // cuantos hilos mas pueden entrar en el
dcl-s rpDentro int(10);              // y cuantos estan
dcl-s rpHilos  int(10);              // hilos creados
dcl-s rpOcupada ind;                 // alguien la esta usando
dcl-s rpMio    ind;                  // la tiene lanzaObreros

dcl-proc cuadrilla;                  // hilo: hace un trabajo tras otro
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  cierreEcha(%addr(rpTurno));
  dow *on;
    dow rpPlazas <= 0;
      condEspera(%addr(rpSale) : %addr(rpTurno));
    enddo;
    rpPlazas -= 1;
    rpDentro += 1;
    cierreQuita(%addr(rpTurno));
    haceObra(rpArg);
    cierreEcha(%addr(rpTurno));
    rpDentro -= 1;
    if rpDentro = 0;
      condAvisa(%addr(rpVuelve));
    endif;
  enddo;
  return *null;
end-proc;
dcl-proc rpEstrena;
  if not rpListo;
    cierreInicia(%addr(rpCierre) : *null);
    cierreInicia(%addr(rpTurno) : *null);
    condInicia(%addr(rpSale) : *null);
    condInicia(%addr(rpVuelve) : *null);
    rpListo = *on;
  endif;
end-proc;

dcl-proc cuadrillaCrea;              // que haya n hilos, si se puede. El programa crea los suyos al arrancar
  dcl-pi *n;
    n int(10) value;
  end-pi;
  dcl-s id int(20);
  dow rpHilos < n;
    if hiloCrear(%addr(id) : %paddr(cuadrilla) : *null) <> 0;
      leave;
    endif;
    rpHilos += 1;
  enddo;
end-proc;

// Pone a hacer el trabajo a n hilos de la cuadrilla, sin contar el que llama. *off si ya tiene otro: la puede pedir mas de un
// hilo (el capataz de los recortes, por ejemplo).
dcl-proc cuadrillaToma;
  dcl-pi *n ind;
    trabajo pointer value;
    arg     pointer value;
    n       int(10) value;
  end-pi;
  cierreEcha(%addr(rpTurno));
  if rpOcupada;
    cierreQuita(%addr(rpTurno));
    return *off;
  endif;
  rpOcupada = *on;
  rpObrero = trabajo;
  rpArg = arg;
  cuadrillaCrea(n);
  rpPlazas = %min(n : rpHilos);
  n = rpPlazas;
  cierreQuita(%addr(rpTurno));
  if n * 2 > rpHilos;
    condAvisaTodos(%addr(rpSale));
  else;                              // que no se despierten todos para nada
    dow n > 0;
      condAvisa(%addr(rpSale));
      n -= 1;
    enddo;
  endif;
  return *on;
end-proc;

// Espera a que acaben; el trabajo ya esta dado: quien no ha entrado ya no hace falta
dcl-proc cuadrillaDeja;
  cierreEcha(%addr(rpTurno));
  rpPlazas = 0;
  dow rpDentro > 0;
    condEspera(%addr(rpVuelve) : %addr(rpTurno));
  enddo;
  rpOcupada = *off;
  cierreQuita(%addr(rpTurno));
end-proc;

// Empieza a repartir [ini, fin) entre n hilos, contando el que llama, que hace despues lo mismo que
// los otros (obrero(*null)) y acaba con esperaObreros().
dcl-proc lanzaObreros;
  dcl-pi *n;
    obrero pointer value;
    ini    int(10) value;
    fin    int(10) value;
    grano  int(10) value;
    n      int(10) value;
  end-pi;
  if pCapa = liCapa;           // si no, se trabaja en la de un grupo
    colaVuelca();
  endif;
  rpEstrena();
  rpSig = ini;
  rpFin = fin;
  rpGrano = %max(1 : grano);
  n = %min(%min(n : numHilos) : MAXREPARTO) - 1;
  rpMio = *off;
  if n > 0;
    rpMio = cuadrillaToma(obrero : *null : n);
  endif;
end-proc;

dcl-proc esperaObreros;
  if rpMio;
    cuadrillaDeja();
    rpMio = *off;
  endif;
end-proc;
