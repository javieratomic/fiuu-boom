**FREE
// Fiuu-Boom: la rutina de ciclos.rpgle para la forma $F del mapa cuadratico (se copia una vez por forma).
  if %bitand(obForma(s) : 7) = $F;
    if n < 0;
      coEmpieza($F : igual : pX : pY : pNx : pNy : pB : obK(s) : obLim(s) : -n);
    elseif obTr(s) > 0;
      coGiraTr($F : obTr(s) = 1 : igual : pX : pY : pB + CO_CX : pB + CO_CY : pB + CO_GX : pB + CO_GY : pNx : pNy
               : pB + CO_VE : pB + CO_MA : obK(s) : obLim(s) : ka : kb : sg : sg * obTrU(s) - 0.0002 : n : nV);
    else;
      coGira($F : ANCHOB : igual : pX : pY : pB + CO_CX : pB + CO_CY : pB + CO_GX : pNx : pNy : pB + CO_VE : pB + CO_MA
             : obK(s) : obLim(s) : n : 0 : enteros);
      coGira($F : 8 : igual : pX : pY : pB + CO_CX : pB + CO_CY : pB + CO_GX : pNx : pNy : pB + CO_VE : pB + CO_MA
             : obK(s) : obLim(s) : n : enteros : nV);
    endif;
    return;
  endif;
