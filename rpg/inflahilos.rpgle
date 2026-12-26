**FREE
// Fiuu-Boom: repartir un trabajo entre hilos, y streams Flate grandes sin copiarlos.

// Hace ese trabajo en cuantos hilos, contando este, y los espera
dcl-proc enHilos;
  dcl-pi *n;
    trabajo pointer value;
    cuantos int(10) value;
    arg     pointer value;
  end-pi;
  dcl-s ids int(20) dim(64);
  dcl-s i   int(10);
  dcl-s hay int(10) inz(0);
  if cuadrillaToma(trabajo : arg : %min(cuantos : 64) - 1);
    haceObra(arg);
    cuadrillaDeja();
    return;
  endif;
  for i = 1 to %min(cuantos : 64);
    if hiloCrear(%addr(ids(i)) : trabajo : arg) <> 0;
      leave;
    endif;
    hay += 1;
  endfor;
  for i = 1 to hay;
    hiloEsperar(ids(i) : *null);
  endfor;
end-proc;

// Es un stream grande con solo /FlateDecode y sin cifrar? Deja en parms sus parametros
dcl-proc soloFlate;
  dcl-pi *n ind;
    dic   int(20) value;
    tam   int(20) value;
    parms int(20);
  end-pi;
  dcl-s f int(20);
  if tam < FP_MIN or ciStm <> CI_NADA;
    return *off;
  endif;
  f = dato(dic : '/Filter');
  parms = dato(dic : '/DecodeParms');
  if esLista(f);
    if elemento(f : 2) >= 0;
      return *off;
    endif;
    f = elemento(f : 1);
  endif;
  if esLista(parms);
    parms = elemento(parms : 1);
  endif;
  return esNombre(f : '/FlateDecode');
end-proc;

// Un stream grande con solo /FlateDecode y sin cifrar, directamente desde el fichero. *null si no es el caso
dcl-proc streamHilos;
  dcl-pi *n pointer;
    dic int(20) value;
    ini int(20) value;
    tam int(20);             // entra lo que ocupa; sale lo descomprimido, si va bien
    hueco1 int(20) value;   // bytes libres delante
  end-pi;
  dcl-s d int(20);
  dcl-s p pointer;
  dcl-s n int(20);
  if not soloFlate(dic : tam : d);
    return *null;
  endif;
  p = descomprimeHilos(pPdf + ini : tam : n : hueco1);
  if p = *null;
    return *null;
  endif;
  n = fPredice(p + hueco1 : n : d);
  if n < 0;
    libera(p);
    return *null;
  endif;
  tam = n;
  fJpeg = *off;
  jxHay = *off;
  return p;
end-proc;
