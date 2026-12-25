**FREE
// Fiuu-Boom: un stream Flate entero, con la memoria de trabajo de quien llama: cada hilo puede llevar la suya.

dcl-c IN_ZONA 53760;          // zona de trabajo: el estado de flate.rpgle (FZ_BYTES)

// Mas sitio en *pS, sin pasar de max. *off si no lo hay
dcl-proc inCrece;
  dcl-pi *n ind;
    pS   pointer;
    cap  int(20);
    pide int(20) value;
    max  int(20) value;
  end-pi;
  dcl-s c int(20);
  dcl-s q pointer;
  if pide > max;
    return *off;
  endif;
  c = %min(pide * 2 : max) + 1000;
  q = amplia(pS : c);
  if q = *null;
    return *off;
  endif;
  pS = q;
  cap = c;
  return *on;
end-proc;
