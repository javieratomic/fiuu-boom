**FREE
// Fiuu-Boom: trabajos de imagen por filas, repartidos entre hilos. Los hilos solo leen lo que deja
// quien los llama y cada uno escribe sus filas.

dcl-c FI_COSENO 1;           // transformada inversa de un componente de JPEG, por filas de bloques
dcl-c FI_COLOR  2;           // juntar los componentes de un JPEG
dcl-c FI_CMYK   3;           // imagen CMYK de 8 bits a RGB
dcl-c FI_JPX    4;           // trozos de una tesela de JPEG 2000 (jpx.rpgle)
dcl-c FI_ICC    5;           // imagen de 8 bits con su perfil (icc.rpgle)
dcl-c FI_JPG    6;           // trozos del barrido de un JPEG (jpegpar.rpgle)
dcl-c FI_PRED   7;           // quitar el predictor PNG (filtros.rpgle)
dcl-c FI_INDICE 8;           // imagen de un componente por su tabla de colores (imagenes.rpgle)
dcl-c FI_LINEAL 9;           // y de tres, cada uno por la suya
dcl-c FI_MATRIZ 10;          // imagen de 8 bits con un perfil de matriz y curvas (icc.rpgle)
dcl-c FI_MATTE  11;          // quitar /Matte de una imagen (imagenes.rpgle)
dcl-c FI_LAB    12;          // imagen Lab de 8 bits (imagenes.rpgle)
dcl-c FI_PARCHE 13;          // tiras de los parches de una malla (malla.rpgle)
dcl-c FI_HILOS  8;

dcl-s fiCual   int(10);
dcl-s fiCierre int(20) dim(16);
dcl-s fiSig    int(20);      // siguiente fila sin repartir
dcl-s fiFin    int(20);
dcl-s fiGrano  int(20);
dcl-s fiMal    ind;          // a algun hilo le ha faltado memoria
dcl-s fiDatos  pointer;      // y lo que necesita cada trabajo
dcl-s fiA      pointer;
dcl-s fiB      pointer;
dcl-s fiFila   int(20);
dcl-s fiComp   int(10);
dcl-s fiAncho  int(20);
dcl-s fiPaso   int(10);
dcl-s fiCambia ind;

// Hace las filas [0, n); pesa: cuentas que cuesta todo, para no crear hilos por poca cosa
dcl-proc fiReparte;
  dcl-pi *n ind;
    cual  int(10) value;
    n     int(20) value;
    grano int(20) value;
    pesa  int(20) value;
  end-pi;
  fiCual = cual;
  fiSig = 0;
  fiFin = n;
  fiGrano = grano;
  fiMal = *off;
  cierreInicia(%addr(fiCierre) : *null);
  if pesa < 150000;
    fiObrero(*null);
  else;                      // los hilos que ya hay: crear otros cuesta mas que muchas imagenes
    enHilos(%paddr(fiObrero) : %int(%min(%min(numHilos : MAXREPARTO) : %div(pesa : 150000) + 1)) : *null);
  endif;
  return not fiMal;
end-proc;

dcl-proc fiObrero;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s y0 int(20);
  dcl-s y1 int(20);
  dcl-s y  int(20);
  dow *on;
    cierreEcha(%addr(fiCierre));
    y0 = fiSig;
    fiSig += fiGrano;
    cierreQuita(%addr(fiCierre));
    if y0 >= fiFin;
      return *null;
    endif;
    y1 = %min(y0 + fiGrano : fiFin);
    if fiCual = FI_COSENO;
      jFilasCoseno(fiComp : y0 : y1);
    elseif fiCual = FI_COLOR;
      if not jFilasColor(y0 : y1 : fiCambia);
        fiMal = *on;
      endif;
    elseif fiCual = FI_JPG;
      jpTrabaja(y0 : y1);
    elseif fiCual = FI_PRED;
      fpFilas(y0 * FI_GRUPO : y1 * FI_GRUPO);
    elseif fiCual = FI_INDICE;
      for y = y0 to y1 - 1;
        imIndices(fiDatos + y * fiFila : fiComp : fiA : fiB + y * fiAncho * fiPaso : fiAncho : fiPaso);
      endfor;
    elseif fiCual = FI_LINEAL;
      for y = y0 to y1 - 1;
        imLineal(fiDatos + y * fiFila : fiA : fiB + y * fiAncho * 3 : fiAncho);
      endfor;
    elseif fiCual = FI_LAB;
      for y = y0 to y1 - 1;
        imLabFila(fiDatos + y * fiFila : fiA : fiB + y * fiAncho * 3 : fiAncho);
      endfor;
    elseif fiCual = FI_MATRIZ;
      for y = y0 to y1 - 1;
        icFilaMat(fiDatos + y * fiFila : fiB + y * fiAncho * 3 : fiAncho);
      endfor;
    elseif fiCual = FI_MATTE;
      imMatteFilas(y0 : y1);
    elseif fiCual = FI_PARCHE;
      for y = y0 to y1 - 1;
        mParchesTira(y);
      endfor;
    elseif fiCual = FI_JPX;
      jxTrabaja(y0 : y1);
    elseif fiCual = FI_ICC;
      for y = y0 to y1 - 1;
        icFila(fiDatos + y * fiFila : pImRgb + y * imW * 3 : fiComp);
      endfor;
    else;
      for y = y0 to y1 - 1;
        cmykFila(fiDatos + y * fiFila : fiA : fiB : pImRgb + y * imW * 3 : imW);
      endfor;
    endif;
  enddo;
  return *null;
end-proc;
