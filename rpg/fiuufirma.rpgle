**FREE
// fiuufirma: firmas con certificado en un PDF.
//   fiuufirma comprueba FICHERO.pdf [--raices ANCLAS.pem]
//   fiuufirma firma ENTRADA.pdf SALIDA.pdf CERTIFICADO.p12 [--motivo T] [--lugar T] [--pagina N --caja X0,Y0,X1,Y1]
ctl-opt main(main);

/copy base.rpgle
/copy sistema_$SO.rpgle
/copy flate.rpgle
/copy inflahilos.rpgle
/copy infla.rpgle
/copy pdf.rpgle
/copy filtros.rpgle
/copy brotlidic.rpgle
/copy brotli.rpgle
/copy xref.rpgle
/copy arbol.rpgle
/copy cifra.rpgle
/copy tablas.rpgle
/copy sinpintar.rpgle
/copy grandes.rpgle
/copy resumen.rpgle
/copy rsa.rpgle
/copy curvas.rpgle
/copy der.rpgle
/copy json.rpgle
/copy x509.rpgle
/copy cms.rpgle
/copy revisiones.rpgle
/copy anadido.rpgle
/copy comprueba.rpgle
/copy pbe.rpgle
/copy privada.rpgle
/copy usuario_$SO.rpgle
/copy pkcs12.rpgle
/copy pades.rpgle
/copy incremental.rpgle
/copy firma.rpgle

dcl-c VI_CPU 60.0;             // segundos de trabajo, como mucho

dcl-proc vigia;                // un PDF hecho con mala idea puede pedir mas trabajo del que cabe en la vida de nadie
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dow segundosCpu() < VI_CPU;
    duerme(250000);
    if faQuieto;
      return *null;
    endif;
  enddo;
  di('{"error":"se tarda demasiado"}');
  vacia(*null);
  acaba(2);
  return *null;
end-proc;

dcl-proc ayuda;
  di('fiuufirma: firmas con certificado en un PDF');
  di('');
  di('  fiuufirma comprueba FICHERO.pdf [--raices ANCLAS.pem]');
  di('  fiuufirma firma ENTRADA.pdf SALIDA.pdf CERTIFICADO.p12 [--motivo T] [--lugar T] [--pagina N --caja X0,Y0,X1,Y1]');
  di('');
  di('comprueba:');
  di('Escribe una linea JSON por firma. Acaba con 0 si todas estan integras y detras de cada una no hay mas que otras firmas buenas,');
  di('datos para comprobarlas o metadatos; con 1 si alguna no, o si quien certifico el documento no dejaba cambiarlo; con 2 si no se ha podido');
  di('comprobar o no hay ninguna. Con --raices, ademas, el certificado de quien firma tiene que llegar a una de ellas, con todos en');
  di('fecha hoy. Ojo: una firma de detras puede verse, y tapar lo que firmo la de delante. Eso acaba con 0, y se dice en "detras_pinta",');
  di('en los avisos y en el dictamen: hay que mirarlo.');
  di('No mira si los certificados estan revocados: haria falta preguntar en la red. La hora es la que declara quien firma.');
  di('');
  di('firma: PAdES basico (ETSI.CAdES.detached), con RSA o con las curvas P-256 y P-384. Acaba con 0 si ha firmado, y con 2 si no.');
  di('La contrasena del .p12 sale de la variable FIUU_CLAVE; si no esta, se pide (o es la primera linea de la entrada). Nunca en la orden.');
  di('La firma es invisible, salvo con --pagina y --caja: en puntos, desde la esquina de abajo a la izquierda, tal como se ve la pagina.');
  di('No cambia ENTRADA ni escribe encima de nada. Los PDF cifrados no los firma. La hora es la de este equipo, sin sello de tiempo.');
  di('El DNI electronico y las demas tarjetas quedan fuera: hace falta el certificado en un fichero.');
end-proc;

dcl-proc esOrden;
  dcl-pi *n ind;
    a     pointer value;
    texto pointer value options(*string);
  end-pi;
  return largoC(a) = largoC(texto) and iguales(a : texto : largoC(texto)) = 0;
end-proc;

dcl-proc esPagina;             // el numero de una pagina, desde 1 y solo con cifras; 0 si no lo es
  dcl-pi *n int(20);
    p pointer value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s i int(10) inz(1);
  dcl-s n int(20) inz(0);
  dow b(i) >= 48 and b(i) <= 57 and i < 11;
    n = n * 10 + b(i) - 48;
    i += 1;
  enddo;
  return %si(b(i) <> 0 : 0 : n);
end-proc;

dcl-proc ordenFirma;
  dcl-pi *n int(10);
    argc int(10) value;
    argv pointer value;
  end-pi;
  dcl-s args pointer dim(1) based(argv);
  dcl-s f    pointer dim(3);
  dcl-s n    int(10) inz(0);
  dcl-s i    int(10) inz(3);
  dcl-s b    uns(3) dim(1) based(args(i));
  dcl-s caja ind inz(*off);
  dcl-s pag  ind inz(*off);
  dow i <= argc;
    if b(1) = 45 and b(2) = 45;
      if i = argc;
        return fiError('falta algo detras de la ultima opcion, o no se conoce. La contrasena no se da aqui: por FIUU_CLAVE o por la entrada');
      endif;
      if esOrden(args(i) : '--motivo') and faMotivo = *null;
        faMotivo = usTexto(args(i + 1) : faNMot);
      elseif esOrden(args(i) : '--lugar') and faLugar = *null;
        faLugar = usTexto(args(i + 1) : faNLug);
      elseif esOrden(args(i) : '--pagina') and not pag;
        faPag = esPagina(args(i + 1));
        pag = *on;
      elseif esOrden(args(i) : '--caja') and not caja;
        caja = *on;
        if not faLeeCaja(args(i + 1));
          return fiError('la caja son cuatro numeros con comas, X0,Y0,X1,Y1, con X0 < X1 e Y0 < Y1');
        endif;
      else;
        return fiError('opcion que no se conoce o repetida. La contrasena no se da aqui: por FIUU_CLAVE o por la entrada');
      endif;
      i += 2;
      iter;
    endif;
    n += 1;
    if n > 3;
      return fiError('sobran ficheros');
    endif;
    f(n) = args(i);
    i += 1;
  enddo;
  if n < 3;
    return fiError('hacen falta el PDF, el fichero de salida y el .p12');
  endif;
  if caja <> pag or faPag < 1;
    return fiError('--pagina, que es un numero desde 1, y --caja van juntas');
  endif;
  if faNMot < 0 or faNLug < 0 or faNMot > 4000 or faNLug > 4000;
    return fiError('el motivo o el lugar son demasiado largos o estan mal escritos');
  endif;
  faVisible = caja;
  return firma(f(1) : f(2) : f(3));
end-proc;

dcl-proc main;
  dcl-pi *n int(10);
    argc int(10) value;
    argv pointer value;
  end-pi;
  dcl-s args pointer dim(1) based(argv);
  dcl-s id   int(20);
  dcl-s i    int(10);
  dcl-s fich pointer inz(*null);
  dcl-s raices pointer inz(*null);
  if argc < 3;
    ayuda();
    return 2;
  endif;
  if not usOrden();
    return fiError('la orden lleva letras que este Windows no sabe pasar a un programa: hace falta Windows 10 1903 o posterior');
  endif;
  fzPrepara();
  piPrepara();
  cvPrepara();
  if esOrden(args(2) : 'firma');
    hiloCrear(%addr(id) : %paddr(vigia) : *null);
    return ordenFirma(argc : argv);
  endif;
  if not esOrden(args(2) : 'comprueba');
    ayuda();
    return 2;
  endif;
  i = 3;
  dow i <= argc;
    if esOrden(args(i) : '--raices') and i < argc and raices = *null;
      i += 1;
      raices = args(i);
    elseif fich = *null;
      fich = args(i);
    else;
      ayuda();
      return 2;
    endif;
    i += 1;
  enddo;
  if fich = *null;
    ayuda();
    return 2;
  endif;
  hiloCrear(%addr(id) : %paddr(vigia) : *null);
  return comprueba(fich : raices);
end-proc;
