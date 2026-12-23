**FREE
dcl-pr cuantosNucleos int(10) extproc('pthread_num_processors_np');
end-pr;

// Fuente del sistema para una familia (1 Arial, 2 Times, 3 Courier) y un estilo (0, 1 negrita, 2 cursiva, 3 las dos)
dcl-proc rutaFuente;
  dcl-pi *n pointer;
    familia int(10) value;
    estilo  int(10) value;
  end-pi;
  dcl-s r pointer dim(12);
  r(1) = 'C:/Windows/Fonts/arial.ttf';
  r(2) = 'C:/Windows/Fonts/arialbd.ttf';
  r(3) = 'C:/Windows/Fonts/ariali.ttf';
  r(4) = 'C:/Windows/Fonts/arialbi.ttf';
  r(5) = 'C:/Windows/Fonts/times.ttf';
  r(6) = 'C:/Windows/Fonts/timesbd.ttf';
  r(7) = 'C:/Windows/Fonts/timesi.ttf';
  r(8) = 'C:/Windows/Fonts/timesbi.ttf';
  r(9) = 'C:/Windows/Fonts/cour.ttf';
  r(10) = 'C:/Windows/Fonts/courbd.ttf';
  r(11) = 'C:/Windows/Fonts/couri.ttf';
  r(12) = 'C:/Windows/Fonts/courbi.ttf';
  return r((familia - 1) * 4 + estilo + 1);
end-proc;

dcl-c ES_ARM 0;              // elige entre dos formas de escribir la misma cuenta (primo16, orbita)
